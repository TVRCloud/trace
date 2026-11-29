import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/rewards_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/rewards.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'reward_labels.dart';

/// Categories a card often pays extra on, offered as chips.
const rewardCategories = [
  'dining',
  'groceries',
  'fuel',
  'travel',
  'shopping',
  'entertainment',
  'bills',
  'subscriptions',
];

/// Set up or change a card's rewards. Returns true when the rule changed
/// (saved or removed), so the card can refresh.
Future<bool?> showRewardsSheet(
  BuildContext context, {
  required String accountId,
  required String cardName,
  RewardRule? rule,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) =>
      RewardsSheet(accountId: accountId, cardName: cardName, rule: rule),
);

class _CatRow {
  _CatRow(this.category, String rate)
    : controller = TextEditingController(text: rate);
  final String category;
  final TextEditingController controller;
}

class RewardsSheet extends ConsumerStatefulWidget {
  const RewardsSheet({
    super.key,
    required this.accountId,
    required this.cardName,
    this.rule,
  });
  final String accountId;
  final String cardName;
  final RewardRule? rule;

  @override
  ConsumerState<RewardsSheet> createState() => _RewardsSheetState();
}

class _RewardsSheetState extends ConsumerState<RewardsSheet> {
  late RewardKind _kind = widget.rule?.kind ?? RewardKind.cashback;
  late final TextEditingController _base = TextEditingController(
    text: widget.rule == null ? '' : trimRate(widget.rule!.baseRate),
  );
  late final TextEditingController _cap = TextEditingController(
    text: _capText(widget.rule),
  );
  late final TextEditingController _pointValue = TextEditingController(
    text: widget.rule?.pointValue == null
        ? ''
        : paiseToInput(widget.rule!.pointValue!),
  );
  late final List<_CatRow> _rows = [
    for (final r in widget.rule?.categoryRates ?? const <CategoryRate>[])
      _CatRow(r.category, trimRate(r.rate)),
  ];
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;
  String _key = newIdempotencyKey();

  /// One key for removing the rule: a retry after a lost answer reuses it, so the server answers from the first
  /// call instead of 404 on a rule that is already gone.
  final String _removeKey = newIdempotencyKey();
  String? _keyFor;

  bool get _editing => widget.rule != null;
  bool get _busy => _phase != SavePhase.idle;
  bool get _points => _kind == RewardKind.points;

  static String _capText(RewardRule? r) {
    if (r?.cap == null) return '';
    return r!.isPoints ? '${r.cap}' : paiseToInput(r.cap!);
  }

  @override
  void initState() {
    super.initState();
    _base.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _base.dispose();
    _cap.dispose();
    _pointValue.dispose();
    for (final r in _rows) {
      r.controller.dispose();
    }
    super.dispose();
  }

  /// The rule the form describes, or the first problem as a sentence.
  (RewardRule?, String?) _build() {
    final base = parseRate(_base.text, _kind);
    if (base == null) {
      return (
        null,
        _points
            ? 'Enter the points earned per ${currencySymbol(baseCurrencyCode)}100, up to 1000, like 4'
            : 'Enter the cashback as a percent, up to 100, like 2',
      );
    }
    final rates = <CategoryRate>[];
    for (final r in _rows) {
      final v = parseRate(r.controller.text, _kind);
      if (v == null) {
        return (null, 'Check the rate for ${categoryLabel(r.category)}');
      }
      rates.add(CategoryRate(category: r.category, rate: v));
    }
    int? cap;
    if (_cap.text.trim().isNotEmpty) {
      cap = _points ? parsePoints(_cap.text) : parseRupeesToPaise(_cap.text);
      if (cap == null) {
        return (
          null,
          _points
              ? 'Enter the cap as a whole number of points, like 1000'
              : 'Enter the cap in ${baseCurrencyWord()}, like 500',
        );
      }
    }
    int? pointValue;
    if (_points && _pointValue.text.trim().isNotEmpty) {
      pointValue = parseRupeesToPaise(_pointValue.text);
      if (pointValue == null) {
        return (null, 'Enter what one point is worth in ${baseCurrencyWord()}, like 0.25');
      }
    }
    return (
      RewardRule(
        kind: _kind,
        baseRate: base,
        categoryRates: rates,
        cap: cap,
        pointValue: pointValue,
      ),
      null,
    );
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
      _shake++;
    });
  }

  Future<void> _finish() async {
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  String _messageFor(Object e) {
    if (isOldServer(e)) {
      return 'This server is too old to save rewards. Update the server first.';
    }
    if (e is ApiException) {
      if (e.code == 'CONFLICT') {
        return 'That save clashed with an earlier one. Try again.';
      }
      return e.plainMessage;
    }
    return 'Something went wrong. Try again.';
  }

  Future<void> _save() async {
    final (rule, problem) = _build();
    if (rule == null) {
      _fail(problem!);
      return;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    // One key per save: a retry of the same form reuses it, a changed form
    // gets a new one (the server rejects a key reused with another body).
    final signature = rule.toJson().toString();
    if (_keyFor != null && _keyFor != signature) _key = newIdempotencyKey();
    _keyFor = signature;
    try {
      await ref
          .read(rewardsApiProvider)
          .saveRule(widget.accountId, rule, idempotencyKey: _key);
      if (mounted) await _finish();
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
    }
  }

  /// Removing is undoable: Undo puts the same rule back.
  Future<void> _remove() async {
    final old = widget.rule!;
    final api = ref.read(rewardsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.accountId;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    // One key for this removal's Undo, so pressing it twice or retrying never saves the rule twice.
    final undoKey = newIdempotencyKey();
    try {
      await api.removeRule(id, idempotencyKey: _removeKey);
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
      return;
    }
    Haptics.success();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Rewards removed from ${widget.cardName}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            messenger.hideCurrentSnackBar();
            try {
              await api.saveRule(id, old, idempotencyKey: undoKey);
              Haptics.success();
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    "Couldn't bring the rewards back. Set them up again.",
                  ),
                ),
              );
            }
            container.invalidate(cardRewardsProvider(id));
            container.invalidate(rewardsOverviewProvider);
          },
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  void _addCategory(String category) {
    Haptics.select();
    setState(() {
      _rows.add(_CatRow(category, ''));
      _error = null;
    });
  }

  void _removeCategory(_CatRow row) {
    Haptics.select();
    setState(() {
      _rows.remove(row);
    });
    row.controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final base = parseRate(_base.text, _kind);
    final example = base == null ? null : exampleEarned(_kind, base, 1000000);
    final unused = [
      for (final s in rewardCategories)
        if (!_rows.any((r) => r.category == s)) s,
    ];
    final decimal = [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Rewards',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.m,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.cardName,
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    SegmentedPills<RewardKind>(
                      values: RewardKind.values,
                      labelOf: (k) =>
                          k == RewardKind.cashback ? 'Cashback' : 'Points',
                      selected: _kind,
                      onChanged: _busy
                          ? (_) {}
                          : (k) => setState(() {
                              _kind = k;
                              _error = null;
                            }),
                    ),
                    const SizedBox(height: AppSpace.l),
                    // The rate is the point of the sheet: big, first.
                    Semantics(
                      label: _points
                          ? 'Points earned per 100 ${baseCurrencyWord()}'
                          : 'Cashback percent',
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            IntrinsicWidth(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minWidth: 56),
                                child: TextField(
                                  key: const ValueKey('reward-base'),
                                  controller: _base,
                                  enabled: !_busy,
                                  autofocus: !_editing,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: decimal,
                                  textAlign: TextAlign.center,
                                  style: displayMoney(context, size: 48),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    hintText: '0',
                                    hintStyle: displayMoney(
                                      context,
                                      size: 48,
                                      color: c.ink3.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  onChanged: (_) =>
                                      setState(() => _error = null),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            ExcludeSemantics(
                              child: Text(
                                _points ? 'points per ${currencySymbol(baseCurrencyCode)}100' : '% back',
                                style: moneyStyle(
                                  context,
                                  size: 20,
                                  color: c.ink3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    // What the rate means in money, as it is typed.
                    Pop(
                      value: example ?? 'none',
                      child: Text(
                        example == null
                            ? 'Spend ${formatRupees(1000000)} and see what it earns'
                            : (_points
                                  ? 'Spend ${formatRupees(1000000)}, earn ${pointsLabel(example)}'
                                  : 'Spend ${formatRupees(1000000)}, earn ${formatRupees(example.toInt())}'),
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    Text('Extra on some categories', style: t.titleSmall),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Optional. A higher rate for spending in a category.',
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.s),
                    for (final row in _rows)
                      Padding(
                        key: ValueKey('rate-${row.category}'),
                        padding: const EdgeInsets.only(bottom: AppSpace.s),
                        child: Row(
                          children: [
                            CategoryTile(category: row.category, size: 40),
                            const SizedBox(width: AppSpace.m),
                            Expanded(
                              child: Text(
                                categoryLabel(row.category),
                                style: t.titleSmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
                              width: 104,
                              child: TextField(
                                controller: row.controller,
                                enabled: !_busy,
                                autofocus: row.controller.text.isEmpty,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: decimal,
                                textAlign: TextAlign.end,
                                decoration: InputDecoration(
                                  labelText: _points ? 'Points' : 'Percent',
                                  suffixText: _points ? '' : '%',
                                  fillColor: c.bg,
                                ),
                                onChanged: (_) => setState(() => _error = null),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove ${categoryLabel(row.category)}',
                              onPressed: _busy
                                  ? null
                                  : () => _removeCategory(row),
                              icon: const Icon(LucideIcons.x, size: 18),
                            ),
                          ],
                        ),
                      ),
                    if (unused.isNotEmpty)
                      Wrap(
                        spacing: AppSpace.s,
                        runSpacing: AppSpace.s,
                        children: [
                          for (final s in unused)
                            ActionChip(
                              key: ValueKey('add-$s'),
                              avatar: const Icon(LucideIcons.plus, size: 16),
                              label: Text(categoryLabel(s)),
                              onPressed: _busy ? null : () => _addCategory(s),
                            ),
                        ],
                      ),
                    const SizedBox(height: AppSpace.l),
                    TextField(
                      key: const ValueKey('reward-cap'),
                      controller: _cap,
                      enabled: !_busy,
                      keyboardType: TextInputType.numberWithOptions(
                        decimal: !_points,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(_points ? r'[\d,]' : r'[\d.,]'),
                        ),
                      ],
                      decoration: InputDecoration(
                        labelText: _points
                            ? 'Cap per cycle (points)'
                            : 'Cap per cycle (${currencySymbol(baseCurrencyCode).trim()})',
                        helperText:
                            'Optional. The most it pays in one billing cycle.',
                        fillColor: c.bg,
                      ),
                      onChanged: (_) => setState(() => _error = null),
                    ),
                    if (_points) ...[
                      const SizedBox(height: AppSpace.m),
                      TextField(
                        key: const ValueKey('reward-point-value'),
                        controller: _pointValue,
                        enabled: !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: decimal,
                        decoration: InputDecoration(
                          labelText: 'Value of one point (${currencySymbol(baseCurrencyCode).trim()})',
                          helperText:
                              'Optional. Left empty, a point counts as ${currencySymbol(baseCurrencyCode)}0.25.',
                          fillColor: c.bg,
                        ),
                        onChanged: (_) => setState(() => _error = null),
                      ),
                    ],
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(
                                  message: _error!,
                                  icon: Icons.error_outline_rounded,
                                  warn: true,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ProgressButton(
                  label: _editing ? 'Save rewards' : 'Set up rewards',
                  phase: _phase,
                  onPressed: _save,
                ),
                if (_editing) ...[
                  const SizedBox(height: AppSpace.xs),
                  TextButton(
                    onPressed: _busy ? null : _remove,
                    style: TextButton.styleFrom(foregroundColor: c.expense),
                    child: const Text('Remove rewards'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/txn_extras_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/txn_extras.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../activity/txn_sheet_parts.dart';

/// Whether [lines] can be sent for a purchase of [total] paise: 2 to 20
/// lines, each with a category and a positive amount, adding up exactly.
bool splitIsValid(List<SplitLine> lines, int total) {
  if (lines.length < minSplitLines || lines.length > maxSplitLines) return false;
  var sum = 0;
  for (final l in lines) {
    if (l.category.trim().isEmpty || l.amount <= 0) return false;
    sum += l.amount;
  }
  return sum == total;
}

/// [total] shared out over [count] lines, the leftover paise on the first
/// lines (100.00 over 3 is 33.34, 33.33, 33.33).
List<int> equalShares(int total, int count) {
  if (count <= 0) return const [];
  final base = total ~/ count;
  final extra = total % count;
  return [for (var i = 0; i < count; i++) base + (i < extra ? 1 : 0)];
}

/// Opens the split editor for a purchase of [total] paise. [initial] is the
/// current lines (the editor adds blank ones to reach two). Returns the
/// lines (null when dismissed). With [save] the Save button runs the request
/// itself, stays open on a failure and shows the text [save] returns (null
/// means saved).
Future<List<SplitLine>?> showSplitEditor(
  BuildContext context, {
  required int total,
  required List<SplitLine> initial,
  Future<String?> Function(List<SplitLine>)? save,
  String? firstCategory,
}) => showAppSheet<List<SplitLine>>(
  context,
  guardDiscard: true,
  builder: (_) => SplitEditorSheet(total: total, initial: initial, save: save, firstCategory: firstCategory),
);

class _Line {
  _Line({this.category = '', String amount = '', this.description, this.id}) : amount = TextEditingController(text: amount);
  String category;
  final TextEditingController amount;
  final String? description;
  final String? id;

  int? get paise => parseRupeesToPaise(amount.text);
}

class SplitEditorSheet extends ConsumerStatefulWidget {
  const SplitEditorSheet({super.key, required this.total, required this.initial, this.save, this.firstCategory});
  final int total;
  final List<SplitLine> initial;
  final Future<String?> Function(List<SplitLine>)? save;
  final String? firstCategory;

  @override
  ConsumerState<SplitEditorSheet> createState() => _SplitEditorSheetState();
}

class _SplitEditorSheetState extends ConsumerState<SplitEditorSheet> {
  late final List<_Line> _lines;
  SubmitPhase _phase = SubmitPhase.idle;
  String? _error;

  bool get _busy => _phase != SubmitPhase.idle;

  @override
  void initState() {
    super.initState();
    _lines = [
      for (final l in widget.initial)
        _Line(category: l.category, amount: paiseToInput(l.amount), description: l.description, id: l.id),
    ];
    if (_lines.isEmpty) {
      _lines.add(_Line(category: widget.firstCategory ?? '', amount: paiseToInput(widget.total)));
    }
    while (_lines.length < minSplitLines) {
      _lines.add(_Line());
    }
    for (final l in _lines) {
      l.amount.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.amount.dispose();
    }
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, true);
    setState(() => _error = null);
  }

  List<SplitLine> get _result => [
    for (final l in _lines)
      SplitLine(category: l.category, amount: l.paise ?? 0, description: l.description, id: l.id),
  ];

  int get _sum => _lines.fold(0, (s, l) => s + (l.paise ?? 0));
  int get _left => widget.total - _sum;
  bool get _valid => splitIsValid(_result, widget.total);

  void _add() {
    if (_lines.length >= maxSplitLines || _busy) return;
    Haptics.select();
    final line = _Line(amount: _left > 0 ? paiseToInput(_left) : '')..amount.addListener(_onChange);
    setState(() => _lines.add(line));
    SheetDiscardGuard.setDirty(context, true);
  }

  void _remove(int i) {
    if (_lines.length <= minSplitLines || _busy) return;
    Haptics.select();
    final gone = _lines.removeAt(i);
    gone.amount.dispose();
    setState(() {});
    SheetDiscardGuard.setDirty(context, true);
  }

  void _equally() {
    Haptics.select();
    final shares = equalShares(widget.total, _lines.length);
    for (var i = 0; i < _lines.length; i++) {
      _lines[i].amount.text = paiseToInput(shares[i]);
    }
  }

  Future<void> _pickCategory(_Line line) async {
    final picked = await showAppSheet<String>(
      context,
      builder: (_) => _CategorySheet(initial: line.category),
    );
    if (picked == null || !mounted) return;
    setState(() => line.category = picked);
    SheetDiscardGuard.setDirty(context, true);
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final lines = _result;
    final save = widget.save;
    if (save == null) {
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(lines);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
    });
    final err = await save(lines);
    if (!mounted) return;
    if (err != null) {
      Haptics.warn();
      setState(() {
        _phase = SubmitPhase.idle;
        _error = err;
      });
      return;
    }
    Haptics.success();
    SheetDiscardGuard.setDirty(context, false);
    setState(() => _phase = SubmitPhase.done);
    await Future<void>.delayed(doneHold(context));
    if (mounted) Navigator.of(context).pop(lines);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final left = _left;
    final balanced = left == 0 && _lines.every((l) => (l.paise ?? 0) > 0);
    final over = left < 0;
    final tone = over ? c.expense : (balanced ? c.income : c.ink);
    final status = over
        ? '${money(-left)} over'
        : left == 0
        ? (balanced ? 'Adds up' : 'Fill in every line')
        : '${money(left)} left';
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    return Column(
      children: [
        SheetHeader(
          title: 'Split',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            actions: [
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              SheetPrimaryButton(
                label: widget.save == null ? 'Use this split' : 'Save split',
                busyLabel: 'Saving…',
                phase: _phase,
                onPressed: _valid ? _save : null,
              ),
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                MergeSemantics(
                  child: Column(
                    children: [
                      Text('Total ${money(widget.total)}', style: t.bodyMedium, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpace.xs),
                      Semantics(
                        liveRegion: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: Motion.of(context, Motion.base),
                            style: displayMoney(context, size: 36, color: tone),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (balanced) ...[
                                  Icon(LucideIcons.check, size: 30, color: tone),
                                  const SizedBox(width: 8),
                                ],
                                Text(status),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.l),
                for (final (i, line) in _lines.indexed) ...[
                  _LineRow(
                    key: ObjectKey(line),
                    index: i,
                    line: line,
                    enabled: !_busy,
                    stacked: large,
                    onCategory: () => _pickCategory(line),
                    onRemove: _lines.length > minSplitLines ? () => _remove(i) : null,
                  ),
                  const SizedBox(height: AppSpace.s),
                ],
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.s,
                  runSpacing: AppSpace.s,
                  children: [
                    InfoChip(
                      icon: LucideIcons.plus,
                      label: 'Add line',
                      onTap: _busy || _lines.length >= maxSplitLines ? null : _add,
                    ),
                    InfoChip(icon: LucideIcons.equal, label: 'Split equally', onTap: _busy ? null : _equally),
                  ],
                ),
                if (_lines.length >= maxSplitLines)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s),
                    child: Text('Up to $maxSplitLines lines.', style: t.bodySmall?.copyWith(color: c.ink3)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.index,
    required this.line,
    required this.enabled,
    required this.stacked,
    required this.onCategory,
    required this.onRemove,
  });
  final int index;
  final _Line line;
  final bool enabled;
  final bool stacked;
  final VoidCallback onCategory;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final has = line.category.trim().isNotEmpty;
    final cat = Semantics(
      button: true,
      label: has ? 'Line ${index + 1} category, ${categoryLabel(line.category)}. Change' : 'Line ${index + 1}, choose a category',
      excludeSemantics: true,
      onTap: enabled ? onCategory : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                Haptics.select();
                onCategory();
              }
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
          child: Row(
            children: [
              CategoryTile(category: has ? line.category : 'other', size: AppSizes.tileSm),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Text(
                  has ? categoryLabel(line.category) : 'Choose category',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(color: has ? c.ink : c.ink3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final amount = TextField(
      controller: line.amount,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      textAlign: TextAlign.end,
      textInputAction: TextInputAction.done,
      style: moneyStyle(context, size: 17, weight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: '0.00',
        // The base currency's own symbol, the same source as every other amount.
        prefixText: '${currencySymbol(baseCurrencyCode).trim()} ',
        semanticCounterText: 'Line ${index + 1} amount',
      ),
    );
    final remove = onRemove == null
        ? const SizedBox.shrink()
        : IconButton(
            tooltip: 'Remove line ${index + 1}',
            constraints: const BoxConstraints(minWidth: AppSizes.tapTarget, minHeight: AppSizes.tapTarget),
            onPressed: enabled ? onRemove : null,
            icon: Icon(LucideIcons.trash2, size: 18, color: c.ink2),
          );
    return DecoratedBox(
      decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.m, AppSpace.xs, AppSpace.xs, AppSpace.xs),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [Expanded(child: cat), remove]),
                  amount,
                  const SizedBox(height: AppSpace.xs),
                ],
              )
            : Row(
                children: [
                  Expanded(flex: 6, child: cat),
                  const SizedBox(width: AppSpace.s),
                  Expanded(flex: 4, child: amount),
                  remove,
                ],
              ),
      ),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.initial});
  final String initial;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _ctrl = TextEditingController(text: widget.initial)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _ctrl.text.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Category',
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
          trailing: SheetAction('Done', strong: true, onPressed: ok ? () => Navigator.of(context).pop(_ctrl.text.trim()) : null),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
            ),
            children: [CategoryGrid(options: expenseCategories, controller: _ctrl)],
          ),
        ),
      ],
    );
  }
}

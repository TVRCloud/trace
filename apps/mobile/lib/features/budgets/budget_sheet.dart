import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/budgets.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Categories offered as tiles when adding a budget.
const budgetCategories = [
  'food',
  'groceries',
  'shopping',
  'transport',
  'fuel',
  'travel',
  'entertainment',
  'subscriptions',
  'bills',
  'rent',
  'health',
  'education',
];

/// Add a budget for [month] (when [budget] is null) or edit one. Returns true
/// when something changed, so the list can refresh.
Future<bool?> showBudgetSheet(
  BuildContext context, {
  required DateTime month,
  Budget? budget,
  Set<String> taken = const {},
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => BudgetSheet(month: month, budget: budget, taken: taken),
);

class BudgetSheet extends ConsumerStatefulWidget {
  const BudgetSheet({
    super.key,
    required this.month,
    this.budget,
    this.taken = const {},
  });
  final DateTime month;
  final Budget? budget;

  /// Categories that already have a budget this month (lower case).
  final Set<String> taken;

  @override
  ConsumerState<BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<BudgetSheet> {
  late final TextEditingController _category = TextEditingController(
    text: widget.budget?.category ?? '',
  );
  late final TextEditingController _limit = TextEditingController(
    text: widget.budget == null ? '' : paiseToInput(widget.budget!.limitAmount),
  );
  final _limitFocus = FocusNode();
  late double _alertAt = (widget.budget?.alertAt ?? 80).toDouble();
  late bool _active = widget.budget?.isActive ?? true;
  late bool _rollover = widget.budget?.rollover ?? false;
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;

  /// One key per action: a retry of the same save reuses it so it is applied
  /// once, a changed form gets a new one (the server rejects a key reused with
  /// a different body).
  String _key = newIdempotencyKey();
  String? _keyFor;

  bool get _editing => widget.budget != null;
  bool get _busy => _phase != SavePhase.idle;

  @override
  void initState() {
    super.initState();
    _limit.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _category.dispose();
    _limit.dispose();
    _limitFocus.dispose();
    super.dispose();
  }

  String? _validate() {
    final category = _category.text.trim();
    if (!_editing) {
      if (category.isEmpty) return 'Pick or type a category';
      if (widget.taken.contains(category.toLowerCase())) {
        return 'There is already a $category budget this month';
      }
    }
    if (parseRupeesToPaise(_limit.text) == null) {
      return 'Enter an amount greater than 0, like 5000';
    }
    return null;
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
      _shake++;
    });
  }

  /// Show the check on the button for a beat, then close.
  Future<void> _finish() async {
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _fail(problem);
      return;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    final api = ref.read(budgetsApiProvider);
    final limit = parseRupeesToPaise(_limit.text)!;
    final signature =
        '${_category.text.trim().toLowerCase()}|$limit|${_alertAt.round()}|$_active|$_rollover';
    if (_keyFor != null && _keyFor != signature) _key = newIdempotencyKey();
    _keyFor = signature;
    try {
      if (_editing) {
        await api.update(
          widget.budget!.id,
          limitAmount: limit,
          alertAt: _alertAt.round(),
          isActive: _active,
          rollover: _rollover,
          idempotencyKey: _key,
        );
      } else {
        await api.create(
          category: _category.text.trim().toLowerCase(),
          year: widget.month.year,
          month: widget.month.month,
          limitAmount: limit,
          alertAt: _alertAt.round(),
          rollover: _rollover,
          idempotencyKey: _key,
        );
      }
      if (mounted) await _finish();
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
    }
  }

  String _messageFor(Object e) {
    if (isOldServer(e)) {
      return 'This server is too old to change budgets. Update the server first.';
    }
    if (e is ApiException) {
      if (e.code == 'CONFLICT') {
        return 'There is already a budget for that category this month.';
      }
      return e.userMessage;
    }
    return 'Something went wrong. Try again.';
  }

  /// Deleting is undoable: the server restores a deleted budget when the
  /// same category is added again, so there is no "are you sure" step.
  Future<void> _delete() async {
    final b = widget.budget!;
    final api = ref.read(budgetsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final month = widget.month;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      await api.delete(b.id, idempotencyKey: newIdempotencyKey());
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
      return;
    }
    Haptics.success();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${categoryLabel(b.category)} budget deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _undoDelete(b, month, api, container, messenger),
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  static Future<void> _undoDelete(
    Budget b,
    DateTime month,
    BudgetsApi api,
    ProviderContainer container,
    ScaffoldMessengerState messenger,
  ) async {
    try {
      final back = await api.create(
        category: b.category,
        year: month.year,
        month: month.month,
        limitAmount: b.limitAmount,
        alertAt: b.alertAt,
        rollover: b.rollover,
        idempotencyKey: newIdempotencyKey(),
      );
      if (!b.isActive) {
        await api.update(
          back.id,
          isActive: false,
          idempotencyKey: newIdempotencyKey(),
        );
      }
      Haptics.success();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text("Couldn't bring the budget back. Add it again."),
        ),
      );
    }
    container.invalidate(budgetsProvider);
  }

  void _pick(String category) {
    Haptics.select();
    setState(() {
      _category.text = category;
      _error = null;
    });
    // The next thing to give is the amount.
    if (_limit.text.isEmpty) _limitFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final suggestions = [
      for (final s in budgetCategories)
        if (!widget.taken.contains(s)) s,
    ];
    final typed = _category.text.trim().toLowerCase();
    final category = _editing ? widget.budget!.category : typed;
    final limitPaise = parseRupeesToPaise(_limit.text);
    final alert = _alertAt.round();
    final monthLabel = DateFormat('MMMM yyyy').format(widget.month);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing
                ? 'Edit ${categoryLabel(widget.budget!.category)}'
                : 'New budget',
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
                    // The figure is the point of the sheet, so it comes first.
                    Column(
                      children: [
                        AnimatedSwitcher(
                          duration: Motion.of(context, Motion.base),
                          switchInCurve: Motion.settle,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: ScaleTransition(
                              scale: Tween(begin: 0.8, end: 1.0).animate(a),
                              child: child,
                            ),
                          ),
                          child: category.isEmpty
                              ? Container(
                                  key: const ValueKey('none'),
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      56 * 0.32,
                                    ),
                                    color: c.ink.withValues(alpha: 0.07),
                                  ),
                                  child: Icon(
                                    Icons.donut_large_rounded,
                                    color: c.ink3,
                                  ),
                                )
                              : CategoryTile(
                                  key: ValueKey(category),
                                  category: category,
                                  size: 56,
                                ),
                        ),
                        const SizedBox(height: AppSpace.s),
                        Text(
                          category.isEmpty
                              ? 'Choose a category'
                              : categoryLabel(category),
                          style: t.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        if (_editing)
                          Text(
                            'The category cannot change',
                            style: t.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        const SizedBox(height: AppSpace.m),
                        HeroAmountField(
                          fieldKey: const ValueKey('budget-limit'),
                          controller: _limit,
                          focusNode: _limitFocus,
                          semanticLabel: 'Monthly limit',
                          enabled: !_busy,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[\d.,]'),
                            ),
                          ],
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Monthly limit for $monthLabel',
                          style: t.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                    if (!_editing) ...[
                      const SizedBox(height: AppSpace.l),
                      _CategoryGrid(
                        categories: suggestions,
                        selected: typed,
                        enabled: !_busy,
                        onPick: _pick,
                      ),
                      const SizedBox(height: AppSpace.m),
                      TextField(
                        controller: _category,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          labelText: 'Category',
                          hintText: 'Or type your own',
                          fillColor: c.bg,
                        ),
                        onChanged: (_) => setState(() => _error = null),
                      ),
                    ],
                    const SizedBox(height: AppSpace.l),
                    _Well(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              LiveRing(
                                value: alert / 100,
                                color: RowColors.amber,
                                size: 64,
                                child: Text(
                                  '$alert%',
                                  style: moneyStyle(
                                    context,
                                    size: 15,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpace.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Warn me at $alert% of the limit',
                                      style: t.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      limitPaise == null
                                          ? 'You get a nudge before the budget runs out.'
                                          : 'That is ${formatPaise((limitPaise * alert / 100).round())} of ${formatPaise(limitPaise)}.',
                                      style: t.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: _alertAt,
                            min: 50,
                            max: 100,
                            divisions: 10,
                            label: '$alert%',
                            semanticFormatterCallback: (v) =>
                                '${v.round()} percent',
                            onChanged: _busy
                                ? null
                                : (v) {
                                    if (v.round() != alert) Haptics.select();
                                    setState(() => _alertAt = v);
                                  },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      children: [
                        ListRow(
                          title: 'Carry over what is left',
                          subtitle:
                              'Unspent money from last month raises this limit',
                          trailing: Switch(
                            value: _rollover,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _rollover = v),
                          ),
                        ),
                        if (_editing)
                          ListRow(
                            title: 'Active',
                            subtitle: 'Off pauses alerts for this budget',
                            trailing: Switch(
                              value: _active,
                              onChanged: _busy
                                  ? null
                                  : (v) => setState(() => _active = v),
                            ),
                          ),
                      ],
                    ),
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
                  label: _editing ? 'Save' : 'Add budget',
                  phase: _phase,
                  onPressed: _save,
                ),
                if (_editing) ...[
                  const SizedBox(height: AppSpace.xs),
                  TextButton(
                    onPressed: _busy ? null : _delete,
                    style: TextButton.styleFrom(foregroundColor: c.expense),
                    child: const Text('Delete budget'),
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

/// A recessed panel inside a sheet: the page colour on the sheet colour, so
/// grouped controls read as one object without a border.
class _Well extends StatelessWidget {
  const _Well({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.bg,
      borderRadius: BorderRadius.circular(AppRadii.row),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.gutter,
        AppSpace.gutter,
        AppSpace.xs,
      ),
      child: child,
    ),
  );
}

/// Four-across grid of category tiles. The chosen one lifts and gets a ring;
/// the press answers on touch-down.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.selected,
    required this.enabled,
    required this.onPick,
  });
  final List<String> categories;
  final String selected;
  final bool enabled;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AppSpace.s;
        final w = (box.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: AppSpace.m,
          children: [
            for (final s in categories)
              SizedBox(
                key: ValueKey('cat-$s'),
                width: w,
                child: Semantics(
                  button: true,
                  selected: s == selected,
                  label: categoryLabel(s),
                  excludeSemantics: true,
                  onTap: enabled ? () => onPick(s) : null,
                  child: Pressable(
                    scale: 0.92,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? () => onPick(s) : null,
                      child: Column(
                        children: [
                          AnimatedScale(
                            scale: s == selected ? 1.08 : 1,
                            duration: Motion.of(context, Motion.base),
                            curve: Motion.settle,
                            child: AnimatedContainer(
                              duration: Motion.of(context, Motion.base),
                              curve: Motion.settle,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  52 * 0.32 + 3,
                                ),
                                border: Border.all(
                                  color: s == selected
                                      ? c.ink
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: CategoryTile(category: s, size: 46),
                            ),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              categoryLabel(s),
                              style: t.bodySmall?.copyWith(
                                color: s == selected ? c.ink : c.ink2,
                                fontWeight: s == selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

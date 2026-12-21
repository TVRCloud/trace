import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart';
import '../../core/api/models.dart' show Category, CategoryX;
import '../../core/api/uuid.dart';
import '../../core/budgets.dart';
import '../../core/category_style.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/offline/drafts.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/sheet_draft.dart';
import '../../core/offline/save_runner.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/restore_draft_notice.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheet_surface.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Category words other screens still offer as tiles (envelopes, rules); budgets themselves offer the person's own.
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
/// when something changed, so the list can refresh. [draft] and [pendingId] reopen a save that was kept for later and
/// refused ("Couldn't save, tap to fix"): the values come back, and the waiting entry leaves the list once this saves.
Future<bool?> showBudgetSheet(
  BuildContext context, {
  required DateTime month,
  Budget? budget,
  Set<String> taken = const {},
  Map<String, Object?>? draft,
  String? pendingId,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => BudgetSheet(month: month, budget: budget, taken: taken, draft: draft, pendingId: pendingId),
);

/// "Couldn't save, tap to fix" on a kept budget save: the sheet opens again with what was typed, in the month it was
/// made for. False when the budget it edited can no longer be found.
Future<bool> reopenBudgetDraft(BuildContext context, PendingWrite item) async {
  final draft = item.draft;
  if (draft == null) return false;
  final year = draft['year'];
  final monthNo = draft['month'];
  if (year is! int || monthNo is! int) return false;
  final month = DateTime(year, monthNo);
  final container = ProviderScope.containerOf(context, listen: false);
  Budget? base;
  final editId = draft['editId'];
  final all = await container.read(budgetsProvider(month).future);
  if (editId is String) {
    base = all.where((x) => x.id == editId).firstOrNull;
    if (base == null) return false;
  }
  if (!context.mounted) return false;
  await showBudgetSheet(
    context,
    month: month,
    budget: base,
    taken: {for (final b in all) b.category.toLowerCase()},
    draft: draft,
    pendingId: item.id,
  );
  return true;
}

class BudgetSheet extends ConsumerStatefulWidget {
  const BudgetSheet({super.key, required this.month, this.budget, this.taken = const {}, this.draft, this.pendingId});
  final DateTime month;
  final Budget? budget;

  /// Values to start from (a refused pending save being fixed).
  final Map<String, Object?>? draft;

  /// The pending entry this sheet replaces: removed once saved or kept again.
  final String? pendingId;

  /// Categories that already have a budget this month (lower case).
  final Set<String> taken;

  @override
  ConsumerState<BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends ConsumerState<BudgetSheet> {
  /// The chosen category's name (a tile of the person's own expense categories).
  late String _categoryName = widget.budget?.category ?? '';
  late final TextEditingController _limit = TextEditingController(
    text: widget.budget == null ? '' : paiseToInput(widget.budget!.amount),
  );
  final _limitFocus = FocusNode();
  late double _alertAt = (widget.budget?.alertPercent ?? 80).toDouble();
  late bool _active = widget.budget?.active ?? true;
  late bool _rollover = widget.budget?.rollover ?? false;
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;

  /// The new budget's id, made once per sheet: a retry of the same save returns the same budget, never a second.
  String _budgetId = newUuidV7();

  /// Kept from initState: `ref` must not be used in dispose.
  late final DraftStore _drafts;
  late final SheetDraft _draft;

  /// A draft from before (an app kill): "Restore unsaved entry?".
  Map<String, Object?>? _restorable;

  String get _draftName =>
      _editing ? 'budget.edit.${widget.budget!.id}' : 'budget.new.${widget.month.year}-${widget.month.month}';

  /// What the sheet holds, for a draft or a pending save.
  Map<String, Object?> _draftValues() => {
    'category': _categoryName,
    'limit': _limit.text,
    'alertAt': _alertAt.round(),
    'active': _active,
    'rollover': _rollover,
    'year': widget.month.year,
    'month': widget.month.month,
    if (!_editing) 'id': _budgetId,
    // Which budget an edit was made on, so "tap to fix" can open the same one.
    if (_editing) 'editId': widget.budget!.id,
  };

  void _applyDraft(Map<String, Object?> v) {
    if (!_editing) _categoryName = v['category'] as String? ?? '';
    _limit.text = v['limit'] as String? ?? '';
    final alert = v['alertAt'];
    if (alert is num) _alertAt = alert.toDouble().clamp(50, 100);
    _active = v['active'] != false;
    _rollover = v['rollover'] == true;
    final id = v['id'];
    if (!_editing && id is String && id.isNotEmpty) _budgetId = id;
  }

  void _restoreDraft() {
    final v = _restorable;
    if (v == null) return;
    setState(() {
      _applyDraft(v);
      _restorable = null;
    });
  }

  void _dropDraft() {
    setState(() => _restorable = null);
    _draft.drop();
  }

  /// Kept in step with the sheet (debounced in the store) once something was typed.
  void _keepDraft() {
    if (_busy || _restorable != null) return;
    final b = widget.budget;
    final dirty = _editing
        ? (parseRupeesToPaise(_limit.text) != b!.amount ||
              _alertAt.round() != (b.alertPercent) ||
              _active != b.active ||
              _rollover != b.rollover)
        : _limit.text.isNotEmpty || _categoryName.trim().isNotEmpty;
    _draft.keep(_draftValues(), dirty: dirty);
  }

  /// A refused pending save was fixed here (saved, or kept again as a new entry): the old entry leaves the list.
  void _replaceWaiting() {
    final id = widget.pendingId;
    if (id != null) unawaited(ref.read(pendingWritesProvider.notifier).remove(id));
  }

  /// Over 3 seconds into a save: "Weak connection, still saving…".
  bool _slow = false;

  /// A save that could not reach the server: "Save when connection is back".
  SaveOffline<Object?>? _offline;

  /// One write through the shared save helper (ticket 56). True when it went through; otherwise the sheet says why
  /// and its button is usable again.
  Future<bool> _write(Future<void> Function() call, {bool queueable = false, bool deleting = false}) async {
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    var ok = false;
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await call();
          return null;
        },
        deleting: deleting,
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return false;
      switch (result) {
        case Saved<Object?>():
          ok = true;
          // Budgets show on Plan and Home too: one refresh of all of them.
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.budgets]));
        case SaveOffline<Object?>():
          if (queueable) {
            Haptics.warn();
            setState(() => _offline = result);
          } else {
            _fail("Couldn't reach the server. Check your connection and try again.");
          }
        case SaveConflict<Object?>():
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.budgets]));
          _fail('Changed on another device. Close this and open it again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          _fail(_messageFor(error));
      }
      return ok;
    } finally {
      if (mounted && !ok) {
        setState(() {
          if (_phase == SavePhase.busy) _phase = SavePhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'budget',
      label: '${_categoryName.trim().isEmpty ? 'Budget' : '${_categoryName.trim()} budget'} ${formatPaise(parseRupeesToPaise(_limit.text) ?? 0)}',
      writes: offline.writes,
      draft: _draftValues(),
    );
    if (!mounted) return;
    _replaceWaiting();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  bool get _editing => widget.budget != null;
  bool get _busy => _phase != SavePhase.idle;

  @override
  void initState() {
    super.initState();
    _drafts = ref.read(draftStoreProvider);
    _draft = SheetDraft(_drafts, _draftName);
    final draft = widget.draft;
    if (draft != null) {
      _applyDraft(draft);
    } else {
      // A draft left by an app kill: offered, never applied on its own.
      _draft.found().then((v) {
        if (mounted && v != null) setState(() => _restorable = v);
      });
    }
    _limit.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    // Closed on purpose (saved, cancelled, kept for later): nothing to restore. An app kill never gets here.
    _draft.drop();
    _limit.dispose();
    _limitFocus.dispose();
    super.dispose();
  }

  /// What is missing before the button can be used: one short line, null when the form can be sent (audit H16). A
  /// category that already has a budget is not offered, so it is the only check left for [_validate] on tap.
  String? get _missing {
    if (!_editing && _categoryName.trim().isEmpty) return 'Choose a category to add it.';
    if (parseRupeesToPaise(_limit.text) == null) return 'Enter a limit to ${_editing ? 'save' : 'add'} it.';
    return null;
  }

  String? _validate() {
    final category = _categoryName.trim();
    if (!_editing) {
      if (category.isEmpty) return 'Pick a category';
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
    _replaceWaiting();
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 420)));
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _fail(problem);
      return;
    }
    final api = ref.read(budgetsApiProvider);
    final limit = parseRupeesToPaise(_limit.text)!;
    final bool saved;
    if (_editing) {
      saved = await _write(
        () => api.update(
          widget.budget!.id,
          amount: limit,
          alertPercent: _alertAt.round(),
          active: _active,
          rollover: _rollover,
          baseUpdatedAt: widget.budget!.updatedAt,
        ),
        queueable: true,
      );
    } else {
        final id = ref
            .read(categoriesProvider)
            .value
            ?.where((c) => c.kind == 'expense' && c.name.toLowerCase() == _categoryName.trim().toLowerCase())
            .firstOrNull
            ?.id;
        if (id == null) {
          _fail('Pick a category');
          return;
        }
        saved = await _write(
          () => api.create(
            id: _budgetId,
            categoryId: id,
            year: widget.month.year,
            month: widget.month.month,
            amount: limit,
            alertPercent: _alertAt.round(),
            rollover: _rollover,
            active: _active,
          ),
          queueable: true,
        );
      }
    if (saved && mounted) await _finish();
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

  /// Deleting is undoable: creating the budget again with its id restores it, so there is no "are you sure" step.
  Future<void> _delete() async {
    final b = widget.budget!;
    final api = ref.read(budgetsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final month = widget.month;
    // A repeated delete that finds it already gone counts as done.
    if (!await _write(() => api.delete(b.id), deleting: true)) return;
    Haptics.success();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${categoryLabel(b.category)} budget deleted'),
        action: SnackBarAction(label: 'Undo', onPressed: () => _undoDelete(b, month, api, container, messenger)),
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
      await api.restore(b);
      Haptics.success();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't bring the budget back. Add it again.")));
    }
    unawaited(container.read(realtimeDispatcherProvider).afterWrite(const [Resource.budgets]));
  }

  void _pick(String category) {
    Haptics.select();
    setState(() {
      _categoryName = category;
      _error = null;
    });
    // The next thing to give is the amount.
    if (_limit.text.isEmpty) _limitFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    _keepDraft();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final suggestions = [
      for (final cat in ref.watch(categoriesProvider).value ?? const <Category>[])
        if (cat.kind == 'expense' && !cat.isArchived && !widget.taken.contains(cat.name.toLowerCase())) cat.name,
    ];
    final typed = _categoryName.trim();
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
            title: _editing ? 'Edit ${categoryLabel(widget.budget!.category)}' : 'New budget',
            leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).pop(false)),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  0,
                  AppSpace.gutter,
                  // The scroll fades into the pinned bar: leave room so the last control clears the fade.
                  MediaQuery.textScalerOf(context).scale(1) > 1.3 ? AppSpace.xl : AppSpace.m,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_restorable != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.m),
                        child: RestoreDraftNotice(onRestore: _restoreDraft, onDiscard: _dropDraft),
                      ),
                    // The figure is the point of the sheet, so it comes first.
                    Column(
                      children: [
                        AnimatedSwitcher(
                          duration: Motion.of(context, Motion.base),
                          switchInCurve: Motion.settle,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: ScaleTransition(scale: Tween(begin: 0.8, end: 1.0).animate(a), child: child),
                          ),
                          child: category.isEmpty
                              ? Container(
                                  key: const ValueKey('none'),
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(56 * 0.32),
                                    color: c.ink.withValues(alpha: 0.07),
                                  ),
                                  child: Icon(LucideIcons.chartPie, color: c.ink3),
                                )
                              : CategoryTile(key: ValueKey(category), category: category, size: 56, scales: false),
                        ),
                        const SizedBox(height: AppSpace.s),
                        Text(
                          category.isEmpty ? 'Choose a category' : categoryLabel(category),
                          style: t.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        if (_editing)
                          Text('The category cannot change', style: t.bodySmall, textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.m),
                        HeroAmountField(
                          fieldKey: const ValueKey('budget-limit'),
                          controller: _limit,
                          focusNode: _limitFocus,
                          semanticLabel: 'Monthly limit',
                          enabled: !_busy,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text('Monthly limit for $monthLabel', style: t.bodySmall, textAlign: TextAlign.center),
                      ],
                    ),
                    if (!_editing) ...[
                      const SizedBox(height: AppSpace.l),
                      _CategoryGrid(categories: suggestions, selected: typed, enabled: !_busy, onPick: _pick),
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
                                child: Text('$alert%', style: moneyFor(context, MoneySize.row)),
                              ),
                              const SizedBox(width: AppSpace.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Warn me at $alert% of the limit', style: t.titleSmall),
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
                            semanticFormatterCallback: (v) => '${v.round()} percent',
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
                          subtitle: 'Unspent money from last month raises this limit',
                          trailing: Switch(
                            value: _rollover,
                            onChanged: _busy ? null : (v) => setState(() => _rollover = v),
                          ),
                        ),
                        if (_editing)
                          ListRow(
                            title: 'Active',
                            subtitle: 'Off pauses alerts for this budget',
                            trailing: Switch(
                              value: _active,
                              onChanged: _busy ? null : (v) => setState(() => _active = v),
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
                                child: InlineMessage(message: _error!, icon: LucideIcons.circleAlert, warn: true),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_slow && _busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(message: 'Weak connection, still saving…', icon: LucideIcons.cloud),
                  ),
                if (_offline != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(
                      key: const Key('saveOffline'),
                      icon: LucideIcons.cloudOff,
                      message: "You're offline. What you typed is still here.",
                      action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
                    ),
                  ),
                // One line says what is missing; the slot is always two lines tall ([HelperLineSlot]), so the button never jumps.
                HelperLineSlot(
                  key: const Key('budgetMissingSlot'),
                  textKey: const Key('budgetMissing'),
                  text: _busy || _offline != null ? null : _missing,
                ),
                ProgressButton(
                  label: _offline != null ? 'Try again' : (_editing ? 'Save' : 'Add budget'),
                  phase: _phase,
                  onPressed: _offline == null && _missing != null ? null : _save,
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

/// A group inside a sheet in the same surface as the other groups (`card2`, with the hairline in dark: audit H17), so
/// "Warn me" reads as one object like the rows below it.
class _Well extends StatelessWidget {
  const _Well({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Card2GroupScope.wrap(
    context,
    DecoratedBox(
    decoration: ShapeDecoration(
      color: SheetSurfaceScope.groupColor(context) ?? context.colors.card2,
      shape: SheetSurfaceScope.groupShape(context) ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.row)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.gutter, AppSpace.gutter, AppSpace.xs),
      child: child,
    ),
  ),
  );
}

/// Four-across grid of category tiles. The chosen one lifts and gets a ring;
/// the press answers on touch-down.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.categories, required this.selected, required this.enabled, required this.onPick});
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
                                borderRadius: BorderRadius.circular(52 * 0.32 + 3),
                                border: Border.all(color: s == selected ? c.ink : Colors.transparent, width: 2),
                              ),
                              child: CategoryTile(category: s, size: 46, scales: false),
                            ),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              categoryLabel(s),
                              style: t.bodySmall?.copyWith(
                                color: s == selected ? c.ink : c.ink2,
                                fontWeight: s == selected ? FontWeight.w600 : FontWeight.w400,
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

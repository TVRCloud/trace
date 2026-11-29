import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/envelopes_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/category_style.dart';
import '../../core/envelopes.dart';
import '../../core/money.dart';
import '../../core/providers.dart' show balanceHiddenProvider;
import '../budgets/budget_sheet.dart' show budgetCategories;
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// Amount typed in a field: a positive figure, or zero (an envelope or income set to nothing). Null when it is
/// not an amount in the base currency.
int? parseAssigned(String input) {
  final p = parseRupeesToPaise(input);
  if (p != null) return p;
  final s = input.trim().replaceAll(',', '');
  return RegExp(r'^0+(\.0{1,2})?$').hasMatch(s) ? 0 : null;
}

/// An amount for display, as dots when the person hides balances.
String _amt(int paise, bool hidden) => hidden ? '••••' : formatPaise(paise);

final _amountFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
];

/// The words for a failed write: the envelope codes first, then the shared copy.
String envelopeFailure(Object e) {
  if (e is MoveInFlight) {
    return 'Another move is still being sent. Try again in a moment.';
  }
  final special = envelopeErrorMessage(e);
  if (special != null) return special;
  if (e is ApiException) return e.plainMessage;
  return 'Something went wrong. Try again.';
}

/// What every envelope sheet shares: a save button that spins then checks, and an error line. Every save sends a
/// fresh Idempotency-Key (assign, remove and income set values outright, so repeating one is harmless); only a
/// move keeps a key between tries (see `MoveKeys`).
mixin _SheetSave<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  SavePhase phase = SavePhase.idle;
  String? error;
  int shake = 0;

  bool get busy => phase != SavePhase.idle;

  void fail(String message) {
    Haptics.warn();
    setState(() {
      phase = SavePhase.idle;
      error = message;
      shake++;
    });
  }

  /// A save with a fresh key.
  Future<void> submit(Future<void> Function(String key) write) =>
      runSave(() => write(newIdempotencyKey()));

  /// The spinner, the check, the error and the reload of the plan around one write.
  Future<void> runSave(
    Future<void> Function() action, {
    String? Function(Object error)? onError,
  }) async {
    if (busy) return; // a second tap while the first is in flight
    setState(() {
      phase = SavePhase.busy;
      error = null;
    });
    final container = ProviderScope.containerOf(context);
    try {
      await action();
      // The sheet may have been swiped away while this was in flight: the plan still changed.
      container.invalidate(envelopesProvider);
    } catch (e) {
      // The plan this sheet was made from is out of date: load it again.
      if (e is ApiException && e.errorCode == 'ENVELOPE_NOT_FOUND') {
        container.invalidate(envelopesProvider);
      }
      if (mounted) {
        fail(onError?.call(e) ?? envelopeFailure(e));
      }
      return;
    }
    if (!mounted) return;
    Haptics.success();
    setState(() => phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget errorLine({Widget? extra}) => AnimatedSize(
    duration: Motion.of(context, Motion.base),
    child: error == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Column(
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: context.colors.expense),
                  ),
                ),
                ?extra,
              ],
            ),
          ),
  );

  Widget footer(
    String label,
    VoidCallback? onPressed, {
    String doneLabel = 'Saved',
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.gutter,
      AppSpace.s,
      AppSpace.gutter,
      AppSpace.m,
    ),
    child: ProgressButton(
      label: label,
      phase: phase,
      onPressed: onPressed,
      doneLabel: doneLabel,
    ),
  );
}

String _monthLabel(String month) {
  final d = DateTime.tryParse('$month-01');
  return d == null ? month : DateFormat('MMMM yyyy').format(d);
}

// ---- Assign: add or edit one envelope ---------------------------------------------------------------------------

/// Add an envelope (when [envelope] is null and [category] is null, the person picks the category) or change what
/// one holds. Returns true when something changed.
Future<bool?> showEnvelopeSheet(
  BuildContext context, {
  required EnvelopePlan plan,
  Envelope? envelope,
  String? category,
  int? suggestedAmount,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => EnvelopeSheet(
    plan: plan,
    envelope: envelope,
    category: category,
    suggestedAmount: suggestedAmount,
  ),
);

class EnvelopeSheet extends ConsumerStatefulWidget {
  const EnvelopeSheet({
    super.key,
    required this.plan,
    this.envelope,
    this.category,
    this.suggestedAmount,
  });
  final EnvelopePlan plan;
  final Envelope? envelope;
  final String? category;
  final int? suggestedAmount;

  @override
  ConsumerState<EnvelopeSheet> createState() => _EnvelopeSheetState();
}

class _EnvelopeSheetState extends ConsumerState<EnvelopeSheet> with _SheetSave {
  late final _category = TextEditingController(
    text: widget.envelope?.category ?? widget.category ?? '',
  );
  late final _amount = TextEditingController(
    text: widget.envelope != null
        ? paiseToInput(widget.envelope!.assigned)
        : (widget.suggestedAmount != null && widget.suggestedAmount! > 0
              ? paiseToInput(widget.suggestedAmount!)
              : ''),
  );
  final _focus = FocusNode();

  bool get _editing => widget.envelope != null;
  bool get _categoryFixed => _editing || widget.category != null;

  @override
  void dispose() {
    _category.dispose();
    _amount.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? _validate() {
    final category = _category.text.trim();
    if (!_editing && widget.plan.full) {
      return 'A month can have ${EnvelopePlan.maxEnvelopes} envelopes at most.';
    }
    if (!_categoryFixed) {
      if (category.isEmpty) return 'Pick or type a category';
      if (widget.plan.taken.contains(category)) {
        return 'There is already a $category envelope this month';
      }
    }
    if (parseAssigned(_amount.text) == null) {
      return 'Enter an amount, like 5000';
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      fail(problem);
      return;
    }
    // The server only trims: the category is the envelope's id and spending is matched on the exact string.
    final category = _category.text.trim();
    final value = parseAssigned(_amount.text)!;
    final api = ref.read(envelopesApiProvider);
    await submit((key) async {
      await api.assign(
        month: widget.plan.month,
        assign: {category: value},
        idempotencyKey: key,
      );
    });
  }

  Future<void> _remove() async {
    final api = ref.read(envelopesApiProvider);
    await submit((key) async {
      await api.assign(
        month: widget.plan.month,
        remove: [widget.envelope!.category],
        idempotencyKey: key,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final typed = _category.text.trim();
    final category = typed;
    // Categories the person already uses come first (their budgets), then the common ones.
    final choices = <String>{
      for (final s in widget.plan.suggested) s.category,
      ...budgetCategories,
    }.where((s) => !widget.plan.taken.contains(s)).toList();
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing
                ? 'Edit ${categoryLabel(widget.envelope!.category)}'
                : 'New envelope',
            leading: SheetAction(
              'Cancel',
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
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
                    Column(
                      children: [
                        if (category.isNotEmpty)
                          CategoryTile(category: category, size: 56),
                        if (category.isNotEmpty)
                          const SizedBox(height: AppSpace.s),
                        Text(
                          category.isEmpty
                              ? 'Choose a category'
                              : categoryLabel(category),
                          style: t.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpace.m),
                        HeroAmountField(
                          fieldKey: const ValueKey('envelope-amount'),
                          controller: _amount,
                          focusNode: _focus,
                          semanticLabel: 'Amount in the envelope',
                          enabled: !busy,
                          inputFormatters: _amountFormatters,
                          onChanged: (_) => setState(() => error = null),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Set aside for ${_monthLabel(widget.plan.month)}',
                          style: t.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                        if (_editing && widget.envelope!.spent > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpace.xs),
                            child: Text(
                              '${_amt(widget.envelope!.spent, ref.watch(balanceHiddenProvider))} already spent from it',
                              style: t.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    ),
                    if (!_categoryFixed) ...[
                      const SizedBox(height: AppSpace.l),
                      Wrap(
                        spacing: AppSpace.s,
                        runSpacing: AppSpace.s,
                        children: [
                          for (final s in choices)
                            ChoicePill(
                              label: categoryLabel(s),
                              selected: typed == s,
                              onTap: busy
                                  ? null
                                  : () {
                                      Haptics.select();
                                      setState(() {
                                        _category.text = s;
                                        error = null;
                                      });
                                      if (_amount.text.isEmpty) {
                                        _focus.requestFocus();
                                      }
                                    },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.m),
                      TextField(
                        controller: _category,
                        textCapitalization: TextCapitalization.sentences,
                        enabled: !busy,
                        decoration: InputDecoration(
                          labelText: 'Category',
                          hintText: 'Or type your own',
                          fillColor: c.bg,
                        ),
                        onChanged: (_) => setState(() => error = null),
                      ),
                    ],
                    errorLine(),
                    if (_editing) ...[
                      const SizedBox(height: AppSpace.m),
                      TextButton(
                        onPressed: busy ? null : _remove,
                        style: TextButton.styleFrom(foregroundColor: c.expense),
                        child: const Text('Remove envelope'),
                      ),
                      Text(
                        'Its money goes back to Unassigned. Spending stays in your ledger.',
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          footer(_editing ? 'Save' : 'Add envelope', busy ? null : _save),
        ],
      ),
    );
  }
}

/// A selectable pill. The selection is a check and a border as well as a colour.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
  });
  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: detail == null ? label : '$label, $detail',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.base),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.m,
              vertical: AppSpace.s,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              color: selected
                  ? c.primary.withValues(alpha: 0.12)
                  : c.ink.withValues(alpha: 0.06),
              border: Border.all(
                color: selected ? c.primary : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 16, color: c.primary),
                  const SizedBox(width: AppSpace.xs),
                ],
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: t.bodyMedium?.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (detail != null) Text(detail!, style: t.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Income ------------------------------------------------------------------------------------------------------

Future<bool?> showIncomeSheet(
  BuildContext context, {
  required EnvelopePlan plan,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => IncomeSheet(plan: plan),
);

class IncomeSheet extends ConsumerStatefulWidget {
  const IncomeSheet({super.key, required this.plan});
  final EnvelopePlan plan;

  @override
  ConsumerState<IncomeSheet> createState() => _IncomeSheetState();
}

class _IncomeSheetState extends ConsumerState<IncomeSheet> with _SheetSave {
  late final _amount = TextEditingController(
    text: widget.plan.income > 0 ? paiseToInput(widget.plan.income) : '',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = parseAssigned(_amount.text);
    if (value == null) {
      fail('Enter an amount, like 50000');
      return;
    }
    final api = ref.read(envelopesApiProvider);
    await submit((key) async {
      await api.assign(
        month: widget.plan.month,
        income: value,
        idempotencyKey: key,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Income to assign',
            leading: SheetAction(
              'Cancel',
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          Flexible(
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
                  HeroAmountField(
                    fieldKey: const ValueKey('income-amount'),
                    controller: _amount,
                    semanticLabel: 'Income for the month',
                    enabled: !busy,
                    inputFormatters: _amountFormatters,
                    onChanged: (_) => setState(() => error = null),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'What you plan to give a job in ${_monthLabel(widget.plan.month)}. It does not have to match what lands in your accounts.',
                    style: t.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  errorLine(),
                ],
              ),
            ),
          ),
          footer('Save income', busy ? null : _save),
        ],
      ),
    );
  }
}

// ---- Move money --------------------------------------------------------------------------------------------------

Future<bool?> showMoveSheet(
  BuildContext context, {
  required EnvelopePlan plan,
  String? from,
}) => showAppSheet<bool>(
  context,
  detents: false,
  // While a move is being sent the sheet cannot be closed (its own PopScope), so no swipe either.
  guardDiscard: true,
  builder: (_) => MoveSheet(plan: plan, from: from),
);

class MoveSheet extends ConsumerStatefulWidget {
  const MoveSheet({super.key, required this.plan, this.from});
  final EnvelopePlan plan;
  final String? from;

  @override
  ConsumerState<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends ConsumerState<MoveSheet> with _SheetSave {
  final _amount = TextEditingController();
  late final EnvelopePlan _plan = widget.plan;
  late String? _from =
      widget.from != null && widget.plan.envelope(widget.from!) != null
      ? widget.from
      : null;
  String? _to;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  bool get _hidden => ref.read(balanceHiddenProvider);

  Envelope? get _source => _from == null ? null : _plan.envelope(_from!);

  String? _validate() {
    if (_from == null) return 'Pick the envelope to take money from';
    if (_to == null) return 'Pick the envelope to give it to';
    final amount = parseRupeesToPaise(_amount.text);
    if (amount == null) return 'Enter an amount greater than 0';
    if (amount > _source!.assigned) {
      return _hidden
          ? 'That is more than is in ${categoryLabel(_from!)}'
          : 'Only ${formatPaise(_source!.assigned)} is in ${categoryLabel(_from!)}';
    }
    return null;
  }

  Future<bool> _confirmOverdraw(
    Envelope from,
    int amount,
  ) => confirmDestructive(
    context,
    title: 'Move anyway?',
    body: _hidden
        ? '${categoryLabel(from.category)} does not have that much left after spending. Moving it leaves it overspent.'
        : '${categoryLabel(from.category)} has ${formatPaise(from.left)} left after spending. Moving ${formatPaise(amount)} leaves it overspent.',
    action: 'Move anyway',
  );

  bool _saving = false;

  /// The last try ended without an answer that says whether the move happened.
  bool _uncertain = false;

  Future<void> _save() async {
    // A second tap while the question or the request is open does nothing.
    if (busy || _saving) return;
    _saving = true;
    try {
      await _saveMove();
    } finally {
      _saving = false;
    }
  }

  String _sig(String from, String to, int amount, bool overdraw) =>
      MoveKeys.signature(
        month: _plan.month,
        from: from,
        to: to,
        amount: amount,
        overdraw: overdraw,
      );

  Future<void> _saveMove() async {
    _uncertain = false;
    final problem = _validate();
    if (problem != null) {
      fail(problem);
      return;
    }
    final from = _source!;
    final to = _to!;
    final amount = parseRupeesToPaise(_amount.text)!;
    final api = ref.read(envelopesApiProvider);
    final keys = ref.read(moveKeysProvider);
    final month = _plan.month;
    // A move that was already sent keeps the overdraw flag it was first sent with, whatever the plan says now:
    // the same key must always mean the same request. The flag is worked out from the plan only for a new move.
    final sent = keys.pendingOverdraw(
      month: month,
      from: from.category,
      to: to,
      amount: amount,
    );
    var overdraw = sent ?? false;
    if (sent == null && amount > from.left) {
      if (!await _confirmOverdraw(from, amount)) return;
      overdraw = true;
    }
    if (!mounted) return;
    await runSave(
      () async {
        try {
          await keys.run(
            _sig(from.category, to, amount, overdraw),
            (key) => api.move(
              month: month,
              from: from.category,
              to: to,
              amount: amount,
              allowOverdraw: overdraw,
              idempotencyKey: key,
            ),
          );
        } on ApiException catch (e) {
          // Only a refusal of the plain move leads to the overdraw question (the server's view of "left" can
          // differ from ours when spending landed meanwhile). The refusal has ended the plain key.
          if (e.errorCode != 'INSUFFICIENT' ||
              overdraw ||
              !mounted ||
              !await _confirmOverdraw(from, amount)) {
            rethrow;
          }
          // The retry is its own write (overdraw on) with its own key, kept until it settles.
          await keys.run(
            _sig(from.category, to, amount, true),
            (retryKey) => api.move(
              month: month,
              from: from.category,
              to: to,
              amount: amount,
              allowOverdraw: true,
              idempotencyKey: retryKey,
            ),
          );
        }
      },
      onError: (e) {
        _uncertain = isUncertainOutcome(e);
        return _uncertain ? uncertainMoveMessage : null;
      },
    );
  }

  /// After an uncertain try: the only way on is to look. The same move is never sent with a new key from here;
  /// changing the amount or an envelope makes a different move.
  Widget? _uncertainActions(BuildContext context) {
    if (!_uncertain) return null;
    return TextButton(
      onPressed: () => Navigator.of(context).pop(true),
      child: const Text('Check the plan'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final envelopes = _plan.envelopes;
    final src = _source;
    final hidden = ref.watch(balanceHiddenProvider);
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: 'Move money',
              leading: SheetAction(
                'Cancel',
                onPressed: busy ? null : () => Navigator.of(context).pop(false),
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
                      HeroAmountField(
                        fieldKey: const ValueKey('move-amount'),
                        controller: _amount,
                        semanticLabel: 'Amount to move',
                        enabled: !busy,
                        inputFormatters: _amountFormatters,
                        onChanged: (_) => setState(() {
                          error = null;
                          _uncertain = false;
                        }),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        src == null
                            ? 'Choose where it comes from and where it goes.'
                            : hidden
                            ? 'Moving from ${categoryLabel(src.category)}'
                            : '${formatPaise(src.assigned)} in ${categoryLabel(src.category)}, ${formatPaise(src.left)} left after spending',
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpace.l),
                      Semantics(
                        header: true,
                        child: Text('From', style: t.titleSmall),
                      ),
                      const SizedBox(height: AppSpace.s),
                      Wrap(
                        spacing: AppSpace.s,
                        runSpacing: AppSpace.s,
                        children: [
                          for (final e in envelopes)
                            ChoicePill(
                              label: categoryLabel(e.category),
                              detail: '${_amt(e.assigned, hidden)} set aside',
                              selected: _from == e.category,
                              onTap: busy
                                  ? null
                                  : () {
                                      Haptics.select();
                                      setState(() {
                                        _from = e.category;
                                        _uncertain = false;
                                        if (_to == e.category) _to = null;
                                        error = null;
                                      });
                                    },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.l),
                      Semantics(
                        header: true,
                        child: Text('To', style: t.titleSmall),
                      ),
                      const SizedBox(height: AppSpace.s),
                      Wrap(
                        spacing: AppSpace.s,
                        runSpacing: AppSpace.s,
                        children: [
                          for (final e in envelopes)
                            if (e.category != _from)
                              ChoicePill(
                                label: categoryLabel(e.category),
                                selected: _to == e.category,
                                onTap: busy
                                    ? null
                                    : () {
                                        Haptics.select();
                                        setState(() {
                                          _to = e.category;
                                          _uncertain = false;
                                          error = null;
                                        });
                                      },
                              ),
                        ],
                      ),
                      errorLine(extra: _uncertainActions(context)),
                    ],
                  ),
                ),
              ),
            ),
            // After an uncertain try the only way on is to look: Check the plan, or change the move.
            footer(
              'Move',
              busy || _uncertain ? null : _save,
              doneLabel: 'Moved',
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Settings ----------------------------------------------------------------------------------------------------

Future<bool?> showEnvelopeSettingsSheet(
  BuildContext context, {
  required bool enabled,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => EnvelopeSettingsSheet(enabled: enabled),
);

class EnvelopeSettingsSheet extends ConsumerStatefulWidget {
  const EnvelopeSettingsSheet({super.key, required this.enabled});
  final bool enabled;

  @override
  ConsumerState<EnvelopeSettingsSheet> createState() =>
      _EnvelopeSettingsSheetState();
}

class _EnvelopeSettingsSheetState extends ConsumerState<EnvelopeSettingsSheet> {
  late bool _on = widget.enabled;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  Future<void> _set(bool value) async {
    if (_busy) return;
    final api = ref.read(envelopesApiProvider);
    final container = ProviderScope.containerOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await api.setEnabled(value, idempotencyKey: newIdempotencyKey());
    } catch (e) {
      if (mounted) {
        Haptics.warn();
        setState(() {
          _busy = false;
          _error = envelopeFailure(e);
        });
      }
      return;
    }
    container.invalidate(envelopesProvider);
    if (!mounted) return;
    Haptics.select();
    setState(() {
      _busy = false;
      _on = value;
      _changed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Envelope mode',
            leading: SheetAction(
              'Done',
              strong: true,
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pop(_changed),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Use envelopes', style: t.titleSmall),
                      ),
                      Switch(value: _on, onChanged: _busy ? null : _set),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.s),
                Text(
                  'Envelopes are zero-based budgeting. Each month you write down your income, then split it into envelopes, one per category, until nothing is left unassigned. '
                  'Spending in a category comes out of its envelope, and you can move money between envelopes when plans change.',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: AppSpace.s),
                Text(
                  'Your budgets keep working as they do now. Turning envelopes off hides them here and on the web, and keeps your plans for when you turn them on again.',
                  style: t.bodySmall,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.m),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: t.bodySmall?.copyWith(color: c.expense),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/loans_api.dart';
import '../../core/api/models.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/loans.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../goals/goal_sheets.dart' show amountInput;
import 'loan_style.dart';

/// Add a loan, or edit [loan]. Returns the saved loan, or null if closed.
Future<Loan?> showLoanForm(BuildContext context, {Loan? loan}) =>
    showAppSheet<Loan>(
      context,
      detents: false,
      builder: (_) => LoanFormSheet(loan: loan),
    );

/// Record a payment toward [loan]. Returns the server's answer, or null if closed.
Future<RepaymentResult?> showRepaymentSheet(BuildContext context, Loan loan) =>
    showAppSheet<RepaymentResult>(
      context,
      detents: false,
      builder: (_) => RepaymentSheet(loan: loan),
    );

String _errorText(Object e) {
  if (e is! ApiException) return "Couldn't save. Try again.";
  if (isOldServer(e)) {
    return "This server can't save loans from the app yet. Update the server.";
  }
  return e.userMessage;
}

/// The account row shared by both sheets: pick an account, or none.
Future<({bool picked, Account? account})> _pickAccount(
  BuildContext context,
  WidgetRef ref,
  String? selectedId,
  String title,
) async {
  List<Account> accounts;
  try {
    accounts = await ref.read(accountsProvider.future);
  } catch (_) {
    accounts = const [];
  }
  if (!context.mounted) return (picked: false, account: null);
  final choice = await showAccountPicker(
    context,
    accounts: accounts,
    selectedId: selectedId,
    allowAll: true,
    allLabel: 'None, just track the loan',
    title: title,
  );
  if (choice == null) return (picked: false, account: null);
  final account = accounts.where((a) => a.id == choice.id).firstOrNull;
  return (picked: true, account: account);
}

class LoanFormSheet extends ConsumerStatefulWidget {
  const LoanFormSheet({super.key, this.loan});
  final Loan? loan;

  @override
  ConsumerState<LoanFormSheet> createState() => _LoanFormSheetState();
}

class _LoanFormSheetState extends ConsumerState<LoanFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.loan?.counterparty ?? '',
  );
  final _amount = TextEditingController();
  late final TextEditingController _rate = TextEditingController(
    text: widget.loan == null || widget.loan!.interestRate == 0
        ? ''
        : _rateText(widget.loan!.interestRate),
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.loan?.description ?? '',
  );
  final _amountFocus = FocusNode();
  LoanDirection _direction = LoanDirection.lent;
  late DateTime _start = widget.loan?.startDate ?? DateTime.now();
  late DateTime? _due = widget.loan?.dueDate;
  Account? _account;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a
  /// dropped connection is applied once.
  final Map<String, String> _keys = {};

  bool get _editing => widget.loan != null;
  bool get _busy => _phase != SavePhase.idle;
  LoanDirection get _dir => widget.loan?.direction ?? _direction;
  int? get _principal => parseRupeesToPaise(_amount.text);
  double? get _rateValue => double.tryParse(_rate.text.trim());
  bool get _rateOk =>
      _rate.text.trim().isEmpty ||
      (_rateValue != null && _rateValue! >= 0 && _rateValue! <= 100);
  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 100 &&
      _rateOk &&
      (_editing || _principal != null);

  static String _rateText(double r) =>
      r == r.roundToDouble() ? r.toInt().toString() : r.toString();

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _amount, _rate, _note]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    for (final c in [_name, _amount, _rate, _note]) {
      c.dispose();
    }
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year - 20),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _pickDue() async {
    final first = DateTime(_start.year, _start.month, _start.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _due != null && !_due!.isBefore(first)
          ? _due!
          : first.add(const Duration(days: 30)),
      firstDate: first,
      lastDate: DateTime(first.year + 30),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _pickAccountRow() async {
    final r = await _pickAccount(
      context,
      ref,
      _account?.id,
      'Record in account',
    );
    if (r.picked && mounted) setState(() => _account = r.account);
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final notifier = ref.read(loansProvider.notifier);
      final Loan saved;
      if (_editing) {
        final l = widget.loan!;
        final rate = _rateValue ?? 0;
        final note = _note.text.trim();
        final changes = <String, Object?>{
          if (name != l.counterparty) 'counterparty': name,
          if (_due != null && _due != l.dueDate)
            'dueDate': _due!.toIso8601String(),
          if (rate != l.interestRate) 'rate': rate,
          if (note != (l.description ?? '')) 'note': note,
        };
        if (changes.isEmpty) {
          if (mounted) Navigator.of(context).pop(l);
          return;
        }
        final key = _keys.putIfAbsent(
          jsonEncode([l.id, changes]),
          newIdempotencyKey,
        );
        saved = await notifier.edit(
          l.id,
          counterparty: changes['counterparty'] as String?,
          dueDate: changes.containsKey('dueDate') ? _due : null,
          interestRate: changes['rate'] as double?,
          description: changes['note'] as String?,
          key: key,
        );
      } else {
        final principal = _principal!;
        final key = _keys.putIfAbsent(
          jsonEncode([
            _direction.wire,
            name,
            principal,
            _start.toIso8601String(),
            _due?.toIso8601String(),
            _rateValue,
            _account?.id,
          ]),
          newIdempotencyKey,
        );
        saved = await notifier.create(
          direction: _direction,
          counterparty: name,
          principal: principal,
          startDate: _start,
          dueDate: _due,
          interestRate: _rateValue,
          accountId: _account?.id,
          key: key,
        );
      }
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      // Let the check land before the sheet goes.
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final dir = _dir;
    final name = _name.text.trim();
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit loan' : 'New loan',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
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
                    if (!_editing) ...[
                      SegmentedPills<LoanDirection>(
                        values: LoanDirection.values,
                        labelOf: directionLabel,
                        selected: _direction,
                        onChanged: _busy
                            ? (_) {}
                            : (d) => setState(() => _direction = d),
                      ),
                      const SizedBox(height: AppSpace.l),
                    ],
                    // The avatar follows the name as it is typed.
                    Center(
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.base),
                        switchInCurve: Motion.settle,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(
                            scale: Tween(begin: 0.8, end: 1.0).animate(a),
                            child: child,
                          ),
                        ),
                        child: InitialsAvatar(
                          key: ValueKey(
                            name.isEmpty
                                ? '?'
                                : InitialsAvatar.initialsOf(name),
                          ),
                          name: name.isEmpty ? '?' : name,
                          size: 64,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Name',
                      child: TextField(
                        key: const ValueKey('loan-name'),
                        controller: _name,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: _editing
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onSubmitted: (_) {
                          if (!_editing) _amountFocus.requestFocus();
                        },
                        maxLength: 100,
                        textAlign: TextAlign.center,
                        style: t.titleLarge,
                        decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          counterText: '',
                          hintText: dir == LoanDirection.lent
                              ? 'Who did you lend to?'
                              : 'Who did you borrow from?',
                          hintStyle: t.titleLarge?.copyWith(
                            color: c.ink3.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    if (_editing) ...[
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatPaise(widget.loan!.principal),
                            style: displayMoney(
                              context,
                              size: 40,
                              color: c.ink2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        "${directionLabel(dir)} amount. It can't be changed here: delete the loan and add it again to correct it.",
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      HeroAmountField(
                        fieldKey: const ValueKey('loan-amount'),
                        controller: _amount,
                        focusNode: _amountFocus,
                        semanticLabel: 'Amount',
                        enabled: !_busy,
                        inputFormatters: [amountInput],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        dir == LoanDirection.lent
                            ? 'Amount lent'
                            : 'Amount borrowed',
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: AppSpace.l),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      footer: _editing && widget.loan!.dueDate != null
                          ? 'A due date can be changed here but not removed. Remove it on the web.'
                          : (!_editing && _account != null
                                ? (dir == LoanDirection.lent
                                      ? 'The amount leaves ${_account!.name} now.'
                                      : 'The amount lands in ${_account!.name} now.')
                                : null),
                      children: [
                        if (!_editing)
                          ListRow(
                            title: 'Date',
                            value: loanDate.format(_start),
                            chevron: true,
                            onTap: _busy ? null : _pickStart,
                          ),
                        ListRow(
                          title: 'Due date',
                          value: _due == null ? 'None' : loanDate.format(_due!),
                          chevron: true,
                          onTap: _busy ? null : _pickDue,
                        ),
                        if (!_editing)
                          ListRow(
                            title: 'Record in account',
                            value: _account?.name ?? 'None',
                            chevron: true,
                            onTap: _busy ? null : _pickAccountRow,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      key: const ValueKey('loan-rate'),
                      controller: _rate,
                      enabled: !_busy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Interest, % a year (optional)',
                        errorText: _rateOk
                            ? null
                            : 'Enter a number from 0 to 100',
                      ),
                    ),
                    if (_editing) ...[
                      const SizedBox(height: AppSpace.m),
                      TextField(
                        key: const ValueKey('loan-note'),
                        controller: _note,
                        enabled: !_busy,
                        maxLines: 3,
                        minLines: 1,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                        ),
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
                                  warn: true,
                                  message: _error!,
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
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: _editing
                    ? 'Save'
                    : (dir == LoanDirection.lent
                          ? 'Add loan you gave'
                          : 'Add loan you took'),
                doneLabel: _editing ? 'Saved' : 'Loan added',
                phase: _phase,
                onPressed: _valid ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RepaymentSheet extends ConsumerStatefulWidget {
  const RepaymentSheet({super.key, required this.loan});
  final Loan loan;

  @override
  ConsumerState<RepaymentSheet> createState() => _RepaymentSheetState();
}

class _RepaymentSheetState extends ConsumerState<RepaymentSheet> {
  String _text = '';
  DateTime _date = DateTime.now();
  Account? _account;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;
  final Map<String, String> _keys = {};

  Loan get _loan => widget.loan;
  int? get _paise => parseRupeesToPaise(_text);
  bool get _busy => _phase != SavePhase.idle;

  void _key(String k) {
    final next = applyKeypad(_text, k);
    setState(() {
      _text = next;
      _error = null;
    });
  }

  void _full() {
    Haptics.select();
    setState(() {
      _text = paiseToInput(_loan.owed);
      _error = null;
    });
  }

  /// The typed figure with Indian digit grouping, keeping a trailing dot.
  String get _shown {
    if (_text.isEmpty) return '0';
    return groupTypedAmount(_text);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(
        _loan.startDate.year,
        _loan.startDate.month,
        _loan.startDate.day,
      ),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickAccountRow() async {
    final r = await _pickAccount(
      context,
      ref,
      _account?.id,
      'Record in account',
    );
    if (r.picked && mounted) setState(() => _account = r.account);
  }

  Future<void> _save() async {
    final paise = _paise;
    if (paise == null || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent(
        jsonEncode([
          _loan.id,
          _loan.remaining,
          paise,
          _date.toIso8601String(),
          _account?.id,
        ]),
        newIdempotencyKey,
      );
      final result = await ref
          .read(loansProvider.notifier)
          .repay(
            _loan,
            amount: paise,
            date: _date,
            accountId: _account?.id,
            key: key,
          );
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _loan;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final paise = _paise;
    final left = paise == null ? l.owed : (l.owed - paise).clamp(0, l.owed);
    final settles = paise != null && paise >= l.owed;
    final over = paise != null && paise > l.owed;
    final progress = l.principal <= 0
        ? 0.0
        : (l.principal - left) / l.principal;
    final tint = loanColor(l.direction);
    final verb = l.isLent ? 'Received' : 'Paid';
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: l.isLent
                ? 'Repayment from ${l.counterparty}'
                : 'Repayment to ${l.counterparty}',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.s,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The ring closes as the amount is typed: the effect of the
                    // payment is shown before it is committed.
                    Center(
                      child: EasedRing(
                        value: progress,
                        color: tint,
                        size: 88,
                        stroke: 7,
                        child: ExcludeSemantics(
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.2,
                            child: Text(
                              '${(progress * 100).floor()}%',
                              style: t.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      '${formatPaise(l.owed)} left of ${formatPaise(l.principal)}',
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Amount',
                      value: _text.isEmpty ? '0' : _text,
                      liveRegion: true,
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              currencySymbol(baseCurrencyCode),
                              style: moneyStyle(
                                context,
                                size: 32,
                                color: c.ink3,
                              ),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Text(
                              _shown,
                              key: const ValueKey('amount'),
                              style: displayMoney(
                                context,
                                size: 48,
                                color: _text.isEmpty
                                    ? c.ink3.withValues(alpha: 0.55)
                                    : c.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      child: Text(
                        paise == null
                            ? 'Enter an amount, or settle it in one go.'
                            : over
                            ? "That is more than the ${formatPaise(l.owed)} left."
                            : settles
                            ? 'This settles the loan.'
                            : '${formatPaise(left)} will be left.',
                        key: ValueKey(
                          paise == null ? 0 : (over ? 3 : (settles ? 1 : 2)),
                        ),
                        style: t.bodyMedium?.copyWith(
                          color: settles && !over ? c.ink : c.ink2,
                          fontWeight: settles && !over ? FontWeight.w600 : null,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Center(
                      child: Pressable(
                        child: ActionChip(
                          label: Text(
                            '${l.isLent ? 'Received' : 'Paid'} in full, ${formatRupees(l.owed)}',
                          ),
                          onPressed: _busy ? null : _full,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      footer: _account == null
                          ? null
                          : (l.isLent
                                ? 'Adds this to ${_account!.name} as money received.'
                                : 'Takes this out of ${_account!.name}.'),
                      children: [
                        ListRow(
                          title: '$verb on',
                          value: loanDate.format(_date),
                          chevron: true,
                          onTap: _busy ? null : _pickDate,
                        ),
                        ListRow(
                          title: 'Record in account',
                          value: _account?.name ?? 'None',
                          chevron: true,
                          onTap: _busy ? null : _pickAccountRow,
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
                                  warn: true,
                                  message: _error!,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    AmountKeypad(onKey: _key, enabled: !_busy),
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
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: paise == null
                    ? 'Add repayment'
                    : 'Add ${formatPaise(paise)}',
                doneLabel: settles ? 'Settled' : 'Added',
                phase: _phase,
                onPressed: paise != null && !over ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

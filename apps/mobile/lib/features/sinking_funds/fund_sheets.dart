import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/sinking_funds_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/sinking_funds.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../goals/goal_sheets.dart' show amountInput;
import 'fund_look.dart';

/// Add a fund, or edit [fund]. Returns the saved fund, or null if closed.
Future<SinkingFund?> showFundForm(BuildContext context, {SinkingFund? fund}) =>
    showAppSheet<SinkingFund>(
      context,
      detents: false,
      builder: (_) => FundFormSheet(fund: fund),
    );

/// Put money in [fund], or take it out. Returns the updated fund, or null.
Future<SinkingFund?> showFundMoneySheet(
  BuildContext context,
  SinkingFund fund, {
  bool takeOut = false,
}) => showAppSheet<SinkingFund>(
  context,
  detents: false,
  builder: (_) => FundMoneySheet(fund: fund, takeOut: takeOut),
);

/// What a fund's ring is drawn in once it is full, else the app accent.
Color fundRingColor(BuildContext context, bool done) =>
    done ? RowColors.yellow : context.colors.hero;

String _errorText(ApiException e) => e.status == 404 && e.code != 'NOT_FOUND'
    ? "This server can't save funds from the app yet. Update the server."
    : e.plainMessage;

const _somethingWentWrong = 'Something went wrong. Try again.';

/// Adding or taking out money. A validation answer is the fund limit only when the numbers here say so: a fund
/// emptied or changed on another device fails the same way, and then the fund on screen is out of date.
String _moneyErrorText(ApiException e, {required bool overLimit}) {
  if (e.code != 'VALIDATION_ERROR') return _errorText(e);
  return overLimit
      ? 'That is more than a fund can hold. Try a smaller amount.'
      : "That didn't go through. Refresh the fund and check the amount.";
}

class FundFormSheet extends ConsumerStatefulWidget {
  const FundFormSheet({super.key, this.fund});
  final SinkingFund? fund;

  @override
  ConsumerState<FundFormSheet> createState() => _FundFormSheetState();
}

class _FundFormSheetState extends ConsumerState<FundFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.fund?.name ?? '',
  );
  late final TextEditingController _target = TextEditingController(
    text: widget.fund == null ? '' : paiseToInput(widget.fund!.targetAmount),
  );
  late final TextEditingController _monthly = TextEditingController(
    text: widget.fund?.monthlyAmount == null
        ? ''
        : paiseToInput(widget.fund!.monthlyAmount!),
  );
  final _targetFocus = FocusNode();
  late String _icon = widget.fund?.icon ?? fundIcons.first;
  late DateTime? _date = widget.fund?.dueDate;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a
  /// dropped connection is applied once.
  final Map<String, String> _keys = {};

  bool get _editing => widget.fund != null;
  bool get _busy => _phase != SavePhase.idle;
  int? get _targetPaise => parseRupeesToPaise(_target.text);
  int? get _monthlyPaise => parseRupeesToPaise(_monthly.text);
  bool get _monthlyOk => _monthly.text.trim().isEmpty || _monthlyPaise != null;
  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 100 &&
      _targetPaise != null &&
      _date != null &&
      _monthlyOk;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _target.addListener(_changed);
    _monthly.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _monthly.dispose();
    _targetFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year + 1, now.month, now.day),
      // A fund whose due date has passed is edited with that date as the first choice: the picker asserts when the
      // initial date is before the first.
      firstDate: current != null && current.isBefore(today) ? current : today,
      lastDate: DateTime(now.year + 30),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    final target = _targetPaise!;
    final due = _date!;
    final monthly = _monthly.text.trim().isEmpty ? null : _monthlyPaise;
    final clearMonthly =
        _editing && monthly == null && widget.fund!.monthlyAmount != null;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final notifier = ref.read(sinkingFundsProvider.notifier);
      final key = _keys.putIfAbsent(
        jsonEncode([
          widget.fund?.id,
          name,
          target,
          due.toIso8601String(),
          monthly,
          _icon,
        ]),
        newIdempotencyKey,
      );
      final saved = _editing
          ? await notifier.edit(
              widget.fund!.id,
              name: name,
              targetAmount: target,
              dueDate: due,
              monthlyAmount: monthly,
              clearMonthly: clearMonthly,
              icon: _icon,
              key: key,
            )
          : await notifier.create(
              name: name,
              targetAmount: target,
              dueDate: due,
              monthlyAmount: monthly,
              icon: _icon,
              key: key,
            );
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
    } catch (_) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _somethingWentWrong;
      });
    }
  }

  /// A saved or suggested amount, masked while balances are hidden (what the person types stays visible).
  String _money(int paise) => ref.watch(balanceHiddenProvider) ? '••••' : fundMoney(paise);

  /// Under the monthly field: what setting aside would take, as a hint.
  String? _hint() {
    final target = _targetPaise;
    final due = _date;
    if (target == null || due == null) return null;
    final left = target - (widget.fund?.savedAmount ?? 0);
    if (left <= 0) return 'This fund is already full.';
    final each = previewMonthly(left, DateTime.now(), due);
    return 'About ${_money(each)} a month to be ready by then.';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final target = _targetPaise;
    final saved = widget.fund?.savedAmount ?? 0;
    final progress = target == null || target == 0 ? 0.0 : saved / target;
    final hint = _hint();
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit fund' : 'New fund',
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
                    Center(
                      child: EasedRing(
                        value: progress,
                        color: fundRingColor(context, progress >= 1),
                        size: 96,
                        stroke: 7,
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.base),
                          switchInCurve: Motion.settle,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: ScaleTransition(
                              scale: Tween(begin: 0.7, end: 1.0).animate(a),
                              child: child,
                            ),
                          ),
                          child: ExcludeSemantics(
                            key: ValueKey(_icon),
                            child: Text(
                              _icon,
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(fontSize: 38),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Name',
                      child: TextField(
                        key: const ValueKey('fund-name'),
                        controller: _name,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _targetFocus.requestFocus(),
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
                          hintText: 'What is it for?',
                          hintStyle: t.titleLarge?.copyWith(
                            color: c.ink3.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    HeroAmountField(
                      fieldKey: const ValueKey('fund-target'),
                      controller: _target,
                      focusNode: _targetFocus,
                      semanticLabel: 'Amount needed',
                      enabled: !_busy,
                      inputFormatters: [amountInput],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Amount needed',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.l),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 5 * 48 + 4 * AppSpace.s,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AppSpace.s,
                          runSpacing: AppSpace.s,
                          children: [
                            for (final i in fundIcons)
                              _IconChoice(
                                icon: i,
                                selected: i == _icon,
                                enabled: !_busy,
                                onTap: () {
                                  if (i == _icon) return;
                                  Haptics.select();
                                  setState(() => _icon = i);
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: 'Due date',
                          value: _date == null
                              ? 'Pick a date'
                              : DateFormat('d MMM yyyy').format(_date!),
                          chevron: true,
                          onTap: _busy ? null : _pickDate,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Monthly amount, optional',
                      child: TextField(
                        key: const ValueKey('fund-monthly'),
                        controller: _monthly,
                        enabled: !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [amountInput],
                        decoration: InputDecoration(
                          labelText: 'Set aside each month (optional)',
                          prefixText: '${currencySymbol(baseCurrencyCode).trim()} ',
                          helperText: hint,
                          helperMaxLines: 2,
                          errorText: _monthlyOk
                              ? null
                              : 'Enter an amount, or leave it empty.',
                        ),
                      ),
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
                label: _editing ? 'Save' : 'Add fund',
                doneLabel: _editing ? 'Saved' : 'Fund added',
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

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });
  final String icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Use $icon',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: AnimatedScale(
            scale: selected ? 1.1 : 1,
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.card2,
                border: Border.all(
                  color: selected ? c.ink : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Text(
                icon,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Money into a fund or out of it. A keypad, a ring that shows what the
/// amount does before it is committed, and one button that says which way.
class FundMoneySheet extends ConsumerStatefulWidget {
  const FundMoneySheet({super.key, required this.fund, this.takeOut = false});
  final SinkingFund fund;
  final bool takeOut;

  @override
  ConsumerState<FundMoneySheet> createState() => _FundMoneySheetState();
}

class _FundMoneySheetState extends ConsumerState<FundMoneySheet> {
  late bool _out = widget.takeOut;
  String _text = '';
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;
  final Map<String, String> _keys = {};

  int? get _paise => parseRupeesToPaise(_text);
  bool get _busy => _phase != SavePhase.idle;

  /// More than the fund holds cannot come out.
  bool get _tooMuch => _out && (_paise ?? 0) > widget.fund.savedAmount;
  bool get _canSave => _paise != null && !_tooMuch;

  void _key(String k) {
    final next = applyKeypad(_text, k);
    setState(() {
      _text = next;
      _error = null;
    });
  }

  void _quick(int rupees) {
    Haptics.select();
    setState(() {
      _text = paiseToInput((_paise ?? 0) + rupees * 100);
      _error = null;
    });
  }

  /// The typed figure with Indian digit grouping, keeping a trailing dot.
  String get _shown {
    if (_text.isEmpty) return '0';
    return groupTypedAmount(_text);
  }

  Future<void> _save() async {
    final paise = _paise;
    if (paise == null || _busy || _tooMuch) return;
    final signed = _out ? -paise : paise;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent(
        '${widget.fund.savedAmount}:$signed',
        newIdempotencyKey,
      );
      final saved = await ref
          .read(sinkingFundsProvider.notifier)
          .contribute(widget.fund, signed, key: key);
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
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
        _error = _moneyErrorText(
          e,
          overLimit: !_out && widget.fund.savedAmount + paise > maxFundPaise,
        );
      });
    } catch (_) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _somethingWentWrong;
      });
    }
  }

  /// A saved or remaining amount, masked while balances are hidden (the amount being typed stays visible).
  String _money(int paise) => ref.watch(balanceHiddenProvider) ? '••••' : fundMoney(paise);

  @override
  Widget build(BuildContext context) {
    final f = widget.fund;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final paise = _paise;
    final delta = paise == null ? 0 : (_out ? -paise : paise);
    final after = (f.savedAmount + delta).clamp(0, maxFundPaise);
    final fills = paise != null && !_out && after >= f.targetAmount;
    final progress = f.targetAmount <= 0 ? 0.0 : after / f.targetAmount;
    final line = _tooMuch
        ? 'You only have ${_money(f.savedAmount)} in this fund.'
        : paise == null
        ? (_out
              ? 'Enter how much to take out.'
              : 'Enter an amount or tap a shortcut.')
        : fills
        ? 'This fills the fund.'
        : _out
        ? '${_money(after)} will be left in the fund.'
        : 'You will have ${_money(after)}, ${_money(f.targetAmount - after)} to go.';
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: f.name,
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
                    Center(
                      child: SegmentedPills<bool>(
                        values: const [false, true],
                        labelOf: (v) => v ? 'Take out' : 'Add',
                        selected: _out,
                        onChanged: _busy
                            ? (_) {}
                            : (v) => setState(() {
                                _out = v;
                                _error = null;
                              }),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Center(
                      child: EasedRing(
                        value: progress,
                        color: fundRingColor(context, fills || f.done),
                        size: 88,
                        stroke: 7,
                        child: ExcludeSemantics(
                          child: Text(
                            f.icon ?? '🎯',
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 34),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      '${_money(f.savedAmount)} of ${_money(f.targetAmount)} saved',
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: _out ? 'Amount to take out' : 'Amount to add',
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
                                    : (_tooMuch ? c.expense : c.ink),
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
                        line,
                        key: ValueKey(line),
                        style: t.bodyMedium?.copyWith(
                          color: _tooMuch
                              ? c.expense
                              : (fills ? c.ink : c.ink2),
                          fontWeight: fills || _tooMuch
                              ? FontWeight.w600
                              : null,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      children: [
                        for (final r in const [500, 1000, 5000])
                          Pressable(
                            child: ActionChip(
                              label: Text(
                                '${_out ? '' : '+ '}${formatRupees(r * 100)}',
                              ),
                              onPressed: _busy ? null : () => _quick(r),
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
                    ? (_out ? 'Take out' : 'Add')
                    : '${_out ? 'Take out' : 'Add'} ${fundMoney(paise)}',
                doneLabel: _out ? 'Taken out' : 'Added',
                phase: _phase,
                onPressed: _canSave ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

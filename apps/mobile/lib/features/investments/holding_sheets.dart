import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/holdings_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/holdings.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../goals/goal_sheets.dart' show amountInput;
import 'holding_card.dart';
import 'holdings_look.dart';

/// What the person chose in a holding's sheet; the screen then opens the next sheet or asks to confirm.
enum HoldingAction { value, edit, archive }

/// The warning that the same money must not be tracked twice: as an Investment account, or as a manual asset of
/// kind Investment (Net worth > Added by you), and as a holding. One copy, used on the screen and in the add sheet.
const doubleCountCopy =
    'Already tracking this money as an Investment account, or as an asset you added with the kind Investment? Do not add it here too, or it is counted twice in your net worth.';

/// Opens [holding]: its figures, its recent values and the actions. Returns the action chosen, or null.
Future<HoldingAction?> showHoldingDetail(BuildContext context, Holding holding) =>
    showAppSheet<HoldingAction>(context, detents: false, builder: (_) => HoldingDetailSheet(holding: holding));

/// Add a holding, or edit [holding]. Returns the saved holding, or null if closed.
Future<Holding?> showHoldingForm(BuildContext context, {Holding? holding}) =>
    showAppSheet<Holding>(context, detents: false, builder: (_) => HoldingFormSheet(holding: holding));

/// Set what [holding] is worth now. Returns the updated holding, or null.
Future<Holding?> showHoldingValueSheet(BuildContext context, Holding holding) =>
    showAppSheet<Holding>(context, detents: false, builder: (_) => HoldingValueSheet(holding: holding));

/// A typed amount of base currency: zero counts (a holding worth nothing for now), and it stays under the
/// server's limit. Null for anything else.
int? parseHoldingMoney(String input) {
  final s = input.trim();
  if (s.isEmpty) return null;
  final v = parseRupeesToPaise(s) ?? (RegExp(r'^0+(\.0{1,2})?$').hasMatch(s.replaceAll(',', '')) ? 0 : null);
  return v != null && v <= maxHoldingMinor ? v : null;
}

/// "7.1" or "7.25" to basis points (710, 725); 0 is a deposit that earns nothing. Null for more than 100% or more than two decimals.
int? parseRateBps(String input) {
  final m = RegExp(r'^(\d{1,3})(?:\.(\d{1,2}))?$').firstMatch(input.trim());
  if (m == null) return null;
  final bps = int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '').padRight(2, '0'));
  return bps <= 10000 ? bps : null;
}

class _DecimalInput extends TextInputFormatter {
  _DecimalInput(int whole, int places) : _shape = RegExp('^\\d{0,$whole}(\\.\\d{0,$places})?\$');
  final RegExp _shape;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final cleaned = newValue.text.replaceAll(',', '');
    if (!_shape.hasMatch(cleaned)) return oldValue;
    return cleaned == newValue.text
        ? newValue
        : newValue.copyWith(
            text: cleaned,
            selection: TextSelection.collapsed(offset: cleaned.length),
          );
  }
}

final _unitsInput = _DecimalInput(10, 6); // up to 1,000,000,000 (validUnits holds the exact limit)
final _priceInput = _DecimalInput(9, 4);
final _rateInput = _DecimalInput(3, 2);

InputDecoration _filled(BuildContext context, String label, {String? hint, String? helper}) => InputDecoration(
  filled: true,
  fillColor: context.colors.ink.withValues(alpha: 0.07),
  labelText: label,
  hintText: hint,
  helperText: helper,
  helperMaxLines: 3,
  counterText: '',
);

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final v = Text(
      value,
      style: t.bodyMedium?.copyWith(color: context.colors.ink),
      textAlign: stacked ? TextAlign.start : TextAlign.end,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + 2),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.bodySmall),
                v,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.bodyMedium),
                const SizedBox(width: AppSpace.m),
                Expanded(child: v),
              ],
            ),
    );
  }
}

/// One holding opened: the worth, the gain, what it is made of, the values set by hand, and what can be done.
class HoldingDetailSheet extends ConsumerWidget {
  const HoldingDetailSheet({super.key, required this.holding});
  final Holding holding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final hidden = ref.watch(balanceHiddenProvider);
    // The list may have moved on since the card was tapped (a refresh, another device).
    final h = ref.watch(holdingsProvider).value?.holdings.where((x) => x.id == holding.id).firstOrNull ?? holding;
    final history = ref.watch(holdingDetailProvider(h.id));
    String money(int m) => shownMoney(m, hidden);
    final fd = h.fd;
    final sip = h.sip;
    final points = history.value?.history ?? const <HoldingValuePoint>[];
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: h.name,
            leading: SheetAction('Close', onPressed: () => Navigator.of(context).pop()),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      holdingSubtitle(h, hidden: hidden),
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.s),
                    Semantics(
                      container: true,
                      label:
                          'Worth ${hidden ? 'amount hidden' : spokenPaise(h.value)}, gain ${gainSpoken(h.gain, h.gainPercent, hidden: hidden)}',
                      child: ExcludeSemantics(
                        child: Column(
                          children: [
                            Text(money(h.value), style: displayMoney(context, size: 40), textAlign: TextAlign.center),
                            const SizedBox(height: AppSpace.xs),
                            Center(
                              child: GainText(gain: h.gain, percent: h.gainPercent, hidden: hidden, size: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    if (fd != null) ...[
                      _Fact('Principal', money(fd.principal)),
                      _Fact('Interest rate', '${rateLabel(fd.rateBps)} a year'),
                      _Fact('Interest so far', money(fd.accrued)),
                      _Fact('Value at maturity', money(fd.maturityValue)),
                      _Fact('Started', holdingDate(fd.startDay)),
                      _Fact('Matures', '${holdingDate(fd.maturityDay)}, ${maturityLine(fd).toLowerCase()}'),
                    ] else ...[
                      _Fact('Invested', money(h.invested)),
                      if (h.units != null) _Fact('Units', hidden ? '••••' : trimUnits(h.units!)),
                      if (h.valueUpdatedAt != null) _Fact('Value set', relativeTime(h.valueUpdatedAt!)),
                    ],
                    if (sip != null) _Fact('SIP', sipLine(sip, hidden: hidden).replaceFirst('SIP ', '')),
                    if (h.note != null) _Fact('Note', h.note!),
                    if (points.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.m),
                      Text('Recent values', style: t.titleSmall),
                      const SizedBox(height: AppSpace.xs),
                      for (final p in points.take(5))
                        _Fact(p.at == null ? 'Set by you' : holdingDate(p.at!), money(p.value)),
                    ],
                    const SizedBox(height: AppSpace.l),
                    if (!h.isDeposit) ...[
                      FilledButton(
                        key: const ValueKey('holding-update-value'),
                        onPressed: () => Navigator.of(context).pop(HoldingAction.value),
                        child: const Text('Update value'),
                      ),
                      const SizedBox(height: AppSpace.s),
                    ],
                    OutlinedButton(
                      key: const ValueKey('holding-edit'),
                      onPressed: () => Navigator.of(context).pop(HoldingAction.edit),
                      child: const Text('Edit'),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Center(
                      child: TextButton.icon(
                        key: const ValueKey('holding-archive'),
                        onPressed: () => Navigator.of(context).pop(HoldingAction.archive),
                        style: TextButton.styleFrom(
                          foregroundColor: c.expense,
                          minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
                        ),
                        icon: const Icon(LucideIcons.archive, size: 18),
                        label: const Text('Archive'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A kind as a chip with its icon; the chosen one is filled.
class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind, required this.selected, required this.onTap});
  final HoldingKind kind;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: kind.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.settle,
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
            decoration: BoxDecoration(
              color: selected ? c.primary : c.ink.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(holdingIcon(kind), size: 18, color: selected ? c.onPrimary : c.ink2),
                const SizedBox(width: AppSpace.s),
                Flexible(
                  child: Text(
                    kind.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(color: selected ? c.onPrimary : c.ink, fontWeight: FontWeight.w600),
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

/// A date shown as a field; tapping opens the picker.
class _DateField extends StatelessWidget {
  const _DateField({required this.fieldKey, required this.label, required this.value, required this.onTap});
  final Key fieldKey;
  final String label;
  final DateTime? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Semantics(
      button: true,
      label: '$label, ${value == null ? 'not set' : holdingDate(value!)}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: fieldKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: InputDecorator(
          decoration: _filled(context, label).copyWith(suffixIcon: Icon(LucideIcons.calendar, size: 18, color: c.ink2)),
          child: Text(
            value == null ? 'Choose a date' : holdingDate(value!),
            style: t.bodyLarge?.copyWith(color: value == null ? c.ink3 : c.ink),
          ),
        ),
      ),
    );
  }
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Add an investment, or edit one. The kind comes first because it changes the form: a fixed deposit has a
/// principal, a rate and two dates and works its own value out; anything else has an amount invested, optional
/// units and current value, and an optional monthly SIP reminder. Editing sends only what changed.
class HoldingFormSheet extends ConsumerStatefulWidget {
  const HoldingFormSheet({super.key, this.holding});
  final Holding? holding;

  @override
  ConsumerState<HoldingFormSheet> createState() => _HoldingFormSheetState();
}

class _HoldingFormSheetState extends ConsumerState<HoldingFormSheet> {
  Holding? get _h => widget.holding;

  /// Editing while balances are hidden: the stored amounts are never drawn in a field. They stay empty with dots for
  /// a hint, and an amount left empty means "unchanged". Read once when the sheet opens.
  late final bool _masked = _h != null && ref.read(balanceHiddenProvider);

  late final _amount = TextEditingController(
    text: _h == null || _masked ? '' : paiseToInput(_h!.fd?.principal ?? _h!.invested),
  );
  late final _name = TextEditingController(text: _h?.name ?? '');
  late final _units = TextEditingController(text: _h?.units == null || _masked ? '' : trimUnits(_h!.units!));
  final _current = TextEditingController();
  late final _note = TextEditingController(text: _h?.note ?? '');
  late final _rate = TextEditingController(text: _h?.fd == null ? '' : rateLabel(_h!.fd!.rateBps).replaceAll('%', ''));
  late final _sipAmount = TextEditingController(text: _h?.sip == null || _masked ? '' : paiseToInput(_h!.sip!.amount));
  late final _sipDay = TextEditingController(text: _h?.sip == null ? '' : '${_h!.sip!.dayOfMonth}');
  final _amountFocus = FocusNode();

  late HoldingKind _kind = _h?.kind ?? HoldingKind.stock;
  late bool _sipOn = _h?.sip != null;
  late bool _sipActive = _h?.sip?.active ?? true;
  late DateTime? _sipStart = _h?.sip?.startDay ?? _today();
  late DateTime? _fdStart = _h?.fd?.startDay ?? _today();
  late DateTime? _fdEnd = _h?.fd?.maturityDay;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a dropped connection is applied once.
  final Map<String, String> _keys = {};

  bool get _editing => _h != null;
  bool get _busy => _phase != SavePhase.idle;
  bool get _deposit => _kind.isDeposit;

  int? get _amountMinor {
    if (_masked && _amount.text.trim().isEmpty) return _deposit ? _h!.fd?.principal : _h!.invested;
    return _deposit ? parseRupeesToPaise(_amount.text) : parseHoldingMoney(_amount.text);
  }

  int? get _sipAmountMinor {
    if (_masked && _sipAmount.text.trim().isEmpty && _h!.sip != null) return _h!.sip!.amount;
    return parseRupeesToPaise(_sipAmount.text);
  }

  int? get _currentMinor => parseHoldingMoney(_current.text);

  /// The units as typed. Masked while hidden: left empty they mean the saved units, unchanged (so units cannot be
  /// cleared from a hidden edit; show balances to clear them).
  String get _unitsText =>
      _masked && _units.text.trim().isEmpty && _h!.units != null ? trimUnits(_h!.units!) : _units.text.trim();

  bool get _unitsOk => _unitsText.isEmpty || validUnits(_unitsText);
  bool get _currentOk => _editing || _current.text.trim().isEmpty || _currentMinor != null;
  int? get _day => int.tryParse(_sipDay.text.trim());
  bool get _sipOk =>
      !_sipOn || (_sipAmountMinor != null && _day != null && _day! >= 1 && _day! <= 31 && _sipStart != null);
  bool get _fdOk =>
      !_deposit ||
      (parseRateBps(_rate.text) != null &&
          _amountMinor != null &&
          _fdStart != null &&
          _fdEnd != null &&
          depositProblem(
                principal: _amountMinor!,
                rateBps: parseRateBps(_rate.text)!,
                start: _fdStart!,
                maturity: _fdEnd!,
              ) ==
              null);

  bool get _valid {
    final name = _name.text.trim();
    return name.isNotEmpty &&
        name.length <= 60 &&
        _amountMinor != null &&
        (_deposit ? _fdOk : (_unitsOk && _currentOk && _sipOk));
  }

  /// Why Save is off, in words, once the person has entered something that cannot work.
  String? get _hint {
    if (_deposit && _fdStart != null && _fdEnd != null) {
      final p = depositProblem(
        principal: _amountMinor ?? 0,
        rateBps: parseRateBps(_rate.text) ?? 0,
        start: _fdStart!,
        maturity: _fdEnd!,
      );
      if (p != null) return p;
    }
    if (_sipOn && _day != null && (_day! < 1 || _day! > 31)) {
      return 'Pick a day of the month from 1 to 31.';
    }
    return null;
  }

  List<TextEditingController> get _all => [_amount, _name, _units, _current, _note, _rate, _sipAmount, _sipDay];

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    _amountFocus.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? current, {required DateTime first, required DateTime last}) {
    final initial = current ?? _today();
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first.isAfter(initial) ? initial : first,
      lastDate: last.isBefore(initial) ? initial : last,
    );
  }

  Future<void> _pickSipStart() async {
    final d = await _pick(_sipStart, first: DateTime(2000), last: DateTime(_today().year + 30));
    if (d != null && mounted) setState(() => _sipStart = d);
  }

  Future<void> _pickFdStart() async {
    final d = await _pick(_fdStart, first: DateTime(1990), last: DateTime(_today().year + 30));
    if (d != null && mounted) setState(() => _fdStart = d);
  }

  Future<void> _pickFdEnd() async {
    final d = await _pick(
      _fdEnd ?? _today().add(const Duration(days: 365)),
      first: DateTime(1990),
      last: DateTime(_today().year + 60),
    );
    if (d != null && mounted) setState(() => _fdEnd = d);
  }

  SipInput? _sipInput() =>
      !_sipOn ? null : SipInput(amount: _sipAmountMinor!, dayOfMonth: _day!, startDay: _sipStart!, active: _sipActive);

  FdInput? _fdInput() => !_deposit
      ? null
      : FdInput(
          principal: _amountMinor!,
          rateBps: parseRateBps(_rate.text)!,
          startDay: _fdStart!,
          maturityDay: _fdEnd!,
        );

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    final note = _note.text.trim();
    final units = _unitsText;
    final sip = _sipInput();
    final fd = _fdInput();
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    final fingerprint = jsonEncode([
      _editing,
      name,
      _kind.wire,
      note,
      units,
      _amountMinor,
      _current.text.trim(),
      sip?.toJson(),
      fd?.toJson(),
    ]);
    try {
      final notifier = ref.read(holdingsProvider.notifier);
      final key = _keys.putIfAbsent(fingerprint, newIdempotencyKey);
      final Holding saved;
      if (_editing) {
        final o = _h!;
        final unitsBefore = o.units == null ? '' : trimUnits(o.units!);
        final oSip = o.sip;
        final sipChanged =
            sip != null &&
            (oSip == null ||
                sip.amount != oSip.amount ||
                sip.dayOfMonth != oSip.dayOfMonth ||
                sip.startDay != oSip.startDay ||
                sip.active != oSip.active);
        final oFd = o.fd;
        final fdChanged =
            fd != null &&
            (oFd == null ||
                fd.principal != oFd.principal ||
                fd.rateBps != oFd.rateBps ||
                fd.startDay != oFd.startDay ||
                fd.maturityDay != oFd.maturityDay);
        final changed =
            name != o.name ||
            note != (o.note ?? '') ||
            (!_deposit && units != unitsBefore) ||
            (!_deposit && _amountMinor != o.invested) ||
            (!_deposit && sip == null && oSip != null) ||
            sipChanged ||
            fdChanged;
        if (!changed) {
          if (mounted) Navigator.of(context).pop(o);
          return;
        }
        saved = await notifier.edit(
          o.id,
          name: name == o.name ? null : name,
          note: note.isEmpty || note == o.note ? null : note,
          clearNote: note.isEmpty && o.note != null,
          units: !_deposit && units.isNotEmpty && units != unitsBefore ? units : null,
          clearUnits: !_deposit && units.isEmpty && o.units != null,
          invested: !_deposit && _amountMinor != o.invested ? _amountMinor : null,
          sip: !_deposit && sipChanged ? sip : null,
          clearSip: !_deposit && sip == null && oSip != null,
          fd: fdChanged ? fd : null,
          key: key,
        );
      } else {
        saved = await notifier.create(
          name: name,
          kind: _kind,
          note: note,
          units: _deposit || units.isEmpty ? null : units,
          invested: _deposit ? null : _amountMinor,
          currentValue: _deposit || _current.text.trim().isEmpty ? null : _currentMinor,
          sip: _deposit ? null : sip,
          fd: fd,
          key: key,
        );
      }
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 420)));
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      // The server answered (a refusal): the same key would replay that answer, so the next try is a new action. Only
      // a lost answer (no connection, timeout) or "still being applied" keeps the key, so the retry lands once.
      if (keyIsSpent(e)) _keys.remove(fingerprint);
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = e is ApiException ? holdingErrorText(e) : "Couldn't save. Try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hint = _hint;
    final message = _error ?? hint;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit investment' : 'New investment',
            leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).pop()),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_editing) ...[
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpace.s,
                        runSpacing: AppSpace.s,
                        children: [
                          for (final k in HoldingKind.values)
                            _KindChip(
                              kind: k,
                              selected: k == _kind,
                              onTap: _busy
                                  ? null
                                  : () {
                                      if (k == _kind) return;
                                      Haptics.select();
                                      setState(() => _kind = k);
                                    },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.l),
                    ],
                    HeroAmountField(
                      fieldKey: const ValueKey('holding-amount'),
                      hintText: _masked ? '••••' : '0',
                      controller: _amount,
                      focusNode: _amountFocus,
                      semanticLabel: _deposit ? 'Principal' : 'Amount invested',
                      enabled: !_busy,
                      inputFormatters: [amountInput],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      _deposit ? 'Principal, the money you put in' : 'Amount invested, in total',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.l),
                    Semantics(
                      label: 'Name',
                      child: TextField(
                        key: const ValueKey('holding-name'),
                        controller: _name,
                        enabled: !_busy,
                        maxLength: 60,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: _filled(
                          context,
                          'Name',
                          hint: switch (_kind) {
                            HoldingKind.stock => 'Infosys',
                            HoldingKind.mutualFund => 'Index fund, direct growth',
                            HoldingKind.gold => 'Sovereign gold bond',
                            HoldingKind.fixedDeposit => 'Bank fixed deposit',
                            HoldingKind.ppf => 'PPF account',
                            HoldingKind.other => 'What it is',
                          },
                        ),
                      ),
                    ),
                    if (_deposit) ...[
                      const SizedBox(height: AppSpace.m),
                      Semantics(
                        label: 'Interest rate a year, percent',
                        child: TextField(
                          key: const ValueKey('holding-rate'),
                          controller: _rate,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [_rateInput],
                          decoration: _filled(
                            context,
                            'Interest rate a year (%)',
                            hint: '7.1',
                            helper: 'Simple interest, counted by the day.',
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.m),
                      _DateField(
                        fieldKey: const ValueKey('holding-fd-start'),
                        label: 'Start date',
                        value: _fdStart,
                        onTap: _busy ? null : _pickFdStart,
                      ),
                      const SizedBox(height: AppSpace.m),
                      _DateField(
                        fieldKey: const ValueKey('holding-fd-end'),
                        label: 'Maturity date',
                        value: _fdEnd,
                        onTap: _busy ? null : _pickFdEnd,
                      ),
                      const SizedBox(height: AppSpace.s),
                      Text('What it is worth is worked out for you from the rate and the dates.', style: t.bodySmall),
                    ] else ...[
                      const SizedBox(height: AppSpace.m),
                      Semantics(
                        label: 'Units',
                        child: TextField(
                          key: const ValueKey('holding-units'),
                          controller: _units,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [_unitsInput],
                          decoration: _filled(
                            context,
                            'Units (optional)',
                            hint: _masked && _h!.units != null ? '••••' : 'Shares, fund units or grams',
                            helper: 'Needed to set a price per unit later.',
                          ),
                        ),
                      ),
                      if (!_editing) ...[
                        const SizedBox(height: AppSpace.m),
                        Semantics(
                          label: 'Worth now',
                          child: TextField(
                            key: const ValueKey('holding-current'),
                            controller: _current,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [amountInput],
                            decoration: _filled(
                              context,
                              'Worth now, in total (optional)',
                              helper: 'Leave empty to start at the amount invested.',
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpace.m),
                      MergeSemantics(
                        child: SwitchListTile.adaptive(
                          key: const ValueKey('holding-sip-on'),
                          contentPadding: EdgeInsets.zero,
                          value: _sipOn,
                          onChanged: _busy ? null : (v) => setState(() => _sipOn = v),
                          title: const Text('Monthly SIP reminder'),
                          subtitle: const Text('A reminder only. Nothing is paid or added for you.'),
                        ),
                      ),
                      if (_sipOn) ...[
                        const SizedBox(height: AppSpace.s),
                        Semantics(
                          label: 'SIP amount',
                          child: TextField(
                            key: const ValueKey('holding-sip-amount'),
                            controller: _sipAmount,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [amountInput],
                            decoration: _filled(context, 'SIP amount', hint: _masked ? '••••' : null),
                          ),
                        ),
                        const SizedBox(height: AppSpace.m),
                        Semantics(
                          label: 'Day of the month',
                          child: TextField(
                            key: const ValueKey('holding-sip-day'),
                            controller: _sipDay,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            decoration: _filled(context, 'Day of the month (1 to 31)'),
                          ),
                        ),
                        const SizedBox(height: AppSpace.m),
                        _DateField(
                          fieldKey: const ValueKey('holding-sip-start'),
                          label: 'Starts on',
                          value: _sipStart,
                          onTap: _busy ? null : _pickSipStart,
                        ),
                        if (_editing && _h!.sip != null)
                          MergeSemantics(
                            child: SwitchListTile.adaptive(
                              key: const ValueKey('holding-sip-paused'),
                              contentPadding: EdgeInsets.zero,
                              value: !_sipActive,
                              onChanged: _busy ? null : (v) => setState(() => _sipActive = !v),
                              title: const Text('Paused'),
                            ),
                          ),
                      ],
                    ],
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Note',
                      child: TextField(
                        key: const ValueKey('holding-note'),
                        controller: _note,
                        enabled: !_busy,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: _filled(context, 'Note (optional)'),
                      ),
                    ),
                    if (!_editing) ...[
                      const SizedBox(height: AppSpace.m),
                      const InlineMessage(message: doubleCountCopy, icon: LucideIcons.info),
                    ],
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: message == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(warn: true, message: message),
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
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: _editing ? 'Save' : 'Add investment',
                doneLabel: _editing ? 'Saved' : 'Added',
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

/// Set what a holding is worth now: the total, or a price for each unit (the server multiplies by the units).
class HoldingValueSheet extends ConsumerStatefulWidget {
  const HoldingValueSheet({super.key, required this.holding});
  final Holding holding;

  @override
  ConsumerState<HoldingValueSheet> createState() => _HoldingValueSheetState();
}

class _HoldingValueSheetState extends ConsumerState<HoldingValueSheet> {
  /// While balances are hidden the current worth is not drawn in the field: it starts empty, with dots for a hint,
  /// and Update value waits for a typed figure. Read once when the sheet opens.
  late final bool _hiddenAtOpen = ref.read(balanceHiddenProvider);
  late final _total = TextEditingController(text: _hiddenAtOpen ? '' : paiseToInput(widget.holding.value));
  final _price = TextEditingController();
  final _focus = FocusNode();
  bool _byPrice = false;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;
  final Map<String, String> _keys = {};

  Holding get _h => widget.holding;
  bool get _canPrice => _h.units != null;
  bool get _busy => _phase != SavePhase.idle;
  int? get _totalMinor => parseHoldingMoney(_total.text);
  bool get _valid =>
      _byPrice ? (validPrice(_price.text) && previewTotal(_h.units ?? '', _price.text) != null) : _totalMinor != null;

  @override
  void initState() {
    super.initState();
    _total.addListener(_changed);
    _price.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _total.dispose();
    _price.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    final price = _price.text.trim();
    final fingerprint = jsonEncode([_byPrice, _byPrice ? price : _totalMinor]);
    try {
      final key = _keys.putIfAbsent(fingerprint, newIdempotencyKey);
      final saved = await ref
          .read(holdingsProvider.notifier)
          .setValue(_h.id, value: _byPrice ? null : _totalMinor, price: _byPrice ? price : null, key: key);
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 420)));
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (keyIsSpent(e)) _keys.remove(fingerprint);
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = e is ApiException ? holdingErrorText(e) : "Couldn't save. Try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    final preview = _byPrice && _h.units != null ? previewTotal(_h.units!, _price.text) : null;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Update value',
            leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).pop()),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_h.name, style: t.titleMedium, textAlign: TextAlign.center),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Now ${shownMoney(_h.value, hidden)}${_h.units == null ? '' : ' · ${hidden ? '••••' : trimUnits(_h.units!)} units'}',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    if (_canPrice) ...[
                      SegmentedPills<bool>(
                        values: const [false, true],
                        labelOf: (b) => b ? 'Price per unit' : 'Total value',
                        selected: _byPrice,
                        onChanged: (v) {
                          if (!_busy) setState(() => _byPrice = v);
                        },
                      ),
                      const SizedBox(height: AppSpace.l),
                    ],
                    if (_byPrice)
                      Semantics(
                        label: 'Price per unit',
                        child: TextField(
                          key: const ValueKey('holding-price'),
                          controller: _price,
                          enabled: !_busy,
                          autofocus: true,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [_priceInput],
                          decoration: _filled(
                            context,
                            'Price for one unit (${currencySymbol(baseCurrencyCode).trim()})',
                            helper: preview == null
                                ? 'Up to four decimals. The worth is the price times the units.'
                                : 'About ${shownMoney(preview, hidden)} in total',
                          ),
                        ),
                      )
                    else ...[
                      HeroAmountField(
                        fieldKey: const ValueKey('holding-total'),
                        hintText: _hiddenAtOpen ? '••••' : '0',
                        controller: _total,
                        focusNode: _focus,
                        semanticLabel: 'What it is worth now',
                        enabled: !_busy,
                        inputFormatters: [amountInput],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text('What it is worth now, in total', style: t.bodySmall, textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: AppSpace.s),
                    Text(
                      'There is no price feed. This is the value you set; update it when you check.',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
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
                                child: InlineMessage(warn: true, message: _error!),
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
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: 'Update value',
                doneLabel: 'Updated',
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

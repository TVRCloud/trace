import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/goals_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/goals.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Icons to pick from, the same set as the web app.
const goalIcons = ['🏠', '🚗', '✈️', '📱', '💻', '🎓', '💍', '🏖️', '🎯', '💼'];

/// Add a goal, or edit [goal]. Returns the saved goal, or null if closed.
Future<SavingsGoal?> showGoalForm(BuildContext context, {SavingsGoal? goal}) =>
    showAppSheet<SavingsGoal>(
      context,
      detents: false,
      builder: (_) => GoalFormSheet(goal: goal),
    );

/// Put money toward [goal]. Returns the updated goal, or null if closed.
Future<SavingsGoal?> showContributeSheet(
  BuildContext context,
  SavingsGoal goal,
) => showAppSheet<SavingsGoal>(
  context,
  detents: false,
  builder: (_) => ContributeSheet(goal: goal),
);

/// What an amount field accepts: digits and one dot with at most two decimals
/// (a pasted "45,000.50" loses its comma). Anything else leaves the text as it was.
final amountInput = _AmountFormatter();

class _AmountFormatter extends TextInputFormatter {
  static final _digitsAndDot = RegExp(r'[\d.]');
  static final _shape = RegExp(r'^\d{0,9}(\.\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text
        .split('')
        .where(_digitsAndDot.hasMatch)
        .join();
    if (!_shape.hasMatch(cleaned)) return oldValue;
    if (cleaned == newValue.text) return newValue;
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }
}

/// Goal colour on the Plan tab; gold once the target is met.
Color _ringColor(bool reached) => reached ? RowColors.yellow : RowColors.purple;

class GoalFormSheet extends ConsumerStatefulWidget {
  const GoalFormSheet({super.key, this.goal});
  final SavingsGoal? goal;

  @override
  ConsumerState<GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends ConsumerState<GoalFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.goal?.name ?? '',
  );
  late final TextEditingController _target = TextEditingController(
    text: widget.goal == null ? '' : paiseToInput(widget.goal!.targetAmount),
  );
  final _targetFocus = FocusNode();
  late String _icon = widget.goal?.icon ?? '🎯';
  late DateTime? _date = widget.goal?.targetDate;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a
  /// dropped connection is applied once.
  final Map<String, String> _keys = {};

  bool get _editing => widget.goal != null;
  bool get _busy => _phase != SavePhase.idle;
  int? get _targetPaise => parseRupeesToPaise(_target.text);
  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 100 &&
      _targetPaise != null;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _target.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _targetFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now.add(const Duration(days: 30)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 30),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    final target = _targetPaise!;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final notifier = ref.read(goalsProvider.notifier);
      final key = _keys.putIfAbsent(
        jsonEncode([
          widget.goal?.id,
          name,
          target,
          _date?.toIso8601String(),
          _icon,
        ]),
        newIdempotencyKey,
      );
      final saved = _editing
          ? await notifier.edit(
              widget.goal!.id,
              name: name,
              targetAmount: target,
              targetDate: _date,
              icon: _icon,
              key: key,
            )
          : await notifier.create(
              name: name,
              targetAmount: target,
              targetDate: _date,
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
        _error = e.status == 404
            ? "This server can't save goals from the app yet. Update the server."
            : e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final target = _targetPaise;
    final saved = widget.goal?.savedAmount ?? 0;
    final reached = target != null && saved >= target;
    final progress = target == null || target == 0 ? 0.0 : saved / target;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit goal' : 'New goal',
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
                        color: _ringColor(reached),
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
                        key: const ValueKey('goal-name'),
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
                          hintText: 'Name your goal',
                          hintStyle: t.titleLarge?.copyWith(
                            color: c.ink3.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    HeroAmountField(
                      fieldKey: const ValueKey('goal-target'),
                      controller: _target,
                      focusNode: _targetFocus,
                      semanticLabel: 'Target amount',
                      enabled: !_busy,
                      inputFormatters: [amountInput],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Target amount',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.l),
                    Center(
                      child: ConstrainedBox(
                        // Five across, two rows: 5 x 48 plus four gaps.
                        constraints: const BoxConstraints(
                          maxWidth: 5 * 48 + 4 * AppSpace.s,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AppSpace.s,
                          runSpacing: AppSpace.s,
                          children: [
                            for (final i in goalIcons)
                              Semantics(
                                button: true,
                                selected: i == _icon,
                                label: 'Use $i',
                                excludeSemantics: true,
                                child: Pressable(
                                  scale: 0.9,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _busy
                                        ? null
                                        : () {
                                            if (i == _icon) return;
                                            Haptics.select();
                                            setState(() => _icon = i);
                                          },
                                    child: AnimatedScale(
                                      scale: i == _icon ? 1.1 : 1,
                                      duration: Motion.of(context, Motion.base),
                                      curve: Motion.settle,
                                      child: AnimatedContainer(
                                        duration: Motion.of(
                                          context,
                                          Motion.base,
                                        ),
                                        curve: Motion.settle,
                                        width: 48,
                                        height: 48,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: c.card2,
                                          border: Border.all(
                                            color: i == _icon
                                                ? c.ink
                                                : Colors.transparent,
                                            width: 2,
                                          ),
                                        ),
                                        child: Text(
                                          i,
                                          style: const TextStyle(fontSize: 22),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      footer: _editing && widget.goal!.targetDate != null
                          ? 'A target date can be changed here but not removed. Remove it on the web.'
                          : null,
                      children: [
                        ListRow(
                          title: 'Target date',
                          value: _date == null
                              ? 'None'
                              : DateFormat('d MMM yyyy').format(_date!),
                          chevron: true,
                          onTap: _busy ? null : _pickDate,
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
                label: _editing ? 'Save' : 'Add goal',
                doneLabel: _editing ? 'Saved' : 'Goal added',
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

class ContributeSheet extends ConsumerStatefulWidget {
  const ContributeSheet({super.key, required this.goal});
  final SavingsGoal goal;

  @override
  ConsumerState<ContributeSheet> createState() => _ContributeSheetState();
}

class _ContributeSheetState extends ConsumerState<ContributeSheet> {
  String _text = '';
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;
  final Map<String, String> _keys = {};

  int? get _paise => parseRupeesToPaise(_text);
  bool get _busy => _phase != SavePhase.idle;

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
    if (paise == null || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent(
        '${widget.goal.savedAmount}:$paise',
        newIdempotencyKey,
      );
      final saved = await ref
          .read(goalsProvider.notifier)
          .contribute(widget.goal, paise, key: key);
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
        _error = e.status == 404
            ? "This server can't save goals from the app yet. Update the server."
            : e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.goal;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final paise = _paise;
    final after = paise == null ? null : g.savedAmount + paise;
    final reaches = after != null && after >= g.targetAmount;
    final progress = g.targetAmount <= 0
        ? 0.0
        : (after ?? g.savedAmount) / g.targetAmount;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Add to ${g.name}',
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
                    // The ring fills as the amount is typed: the effect of the
                    // money is shown before it is committed.
                    Center(
                      child: EasedRing(
                        value: progress,
                        color: _ringColor(reaches || g.reached),
                        size: 88,
                        stroke: 7,
                        child: ExcludeSemantics(
                          child: Text(
                            g.icon ?? '🎯',
                            style: const TextStyle(fontSize: 34),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      '${formatPaise(g.savedAmount)} of ${formatPaise(g.targetAmount)} saved',
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Amount to add',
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
                        after == null
                            ? 'Enter an amount or tap a shortcut.'
                            : reaches
                            ? 'This reaches your goal.'
                            : 'You will have ${formatPaise(after)}, ${formatPaise(g.targetAmount - after)} to go.',
                        key: ValueKey(after == null ? 0 : (reaches ? 1 : 2)),
                        style: t.bodyMedium?.copyWith(
                          color: reaches ? c.ink : c.ink2,
                          fontWeight: reaches ? FontWeight.w600 : null,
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
                        for (final r in const [100, 500, 1000])
                          Pressable(
                            child: ActionChip(
                              label: Text(
                                '+ ${formatRupees(r * 100)}',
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
                label: paise == null ? 'Add' : 'Add ${formatPaise(paise)}',
                doneLabel: 'Added',
                phase: _phase,
                onPressed: paise != null ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

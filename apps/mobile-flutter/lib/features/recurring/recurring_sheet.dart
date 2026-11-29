import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/recurring_api.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'recurring_look.dart';

/// Categories offered as tiles for a new series.
const recurringCategories = [
  'rent',
  'subscriptions',
  'bills',
  'utilities',
  'salary',
  'health',
  'education',
  'transport',
];

/// Add a recurring payment. Returns true when one was made, so the list can say so.
Future<bool?> showRecurringSheet(BuildContext context) => showAppSheet<bool>(
  context,
  detents: false,
  guardDiscard: true,
  builder: (_) => const RecurringSheet(),
);

class RecurringSheet extends ConsumerStatefulWidget {
  const RecurringSheet({super.key});

  @override
  ConsumerState<RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<RecurringSheet> {
  final _amount = TextEditingController();
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _amountFocus = FocusNode();
  String _type = 'expense';
  String _frequency = 'monthly';
  int _interval = 1;
  bool _limited = false;
  int _count = 12;
  DateTime _start = dayOf(DateTime.now());
  String? _accountId;
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;
  String _key = newIdempotencyKey();
  String? _keyFor;

  bool get _busy => _phase != SavePhase.idle;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_touched);
    _name.addListener(_touched);
    _category.addListener(_touched);
  }

  void _touched() {
    SheetDiscardGuard.setDirty(
      context,
      _amount.text.isNotEmpty ||
          _name.text.isNotEmpty ||
          _category.text.isNotEmpty,
    );
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _category.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  String? _validate(List<Account> accounts) {
    if (parseRupeesToPaise(_amount.text) == null) {
      return 'Enter an amount greater than 0, like 15000';
    }
    if (_category.text.trim().isEmpty) return 'Pick or type a category';
    if (accounts.isEmpty || _accountId == null) {
      return 'Choose the account it goes through';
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

  Future<void> _save(List<Account> accounts) async {
    final problem = _validate(accounts);
    if (problem != null) {
      _fail(problem);
      return;
    }
    final amount = parseRupeesToPaise(_amount.text)!;
    final signature = [
      _type,
      amount,
      _category.text.trim(),
      _name.text.trim(),
      _frequency,
      _interval,
      _limited ? _count : 'open',
      _start,
      _accountId,
    ].join('|');
    if (_keyFor != signature) {
      _key = newIdempotencyKey();
      _keyFor = signature;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      await ref
          .read(recurringApiProvider)
          .create(
            accountId: _accountId!,
            type: _type,
            amount: amount,
            category: _category.text.trim(),
            startDate: _start,
            frequency: _frequency,
            interval: _interval,
            count: _limited ? _count : null,
            label: _name.text,
            idempotencyKey: _key,
          );
    } on ApiException catch (e) {
      if (mounted) _fail(e.userMessage);
      return;
    }
    if (!mounted) return;
    refreshAfterRecurringWrite(ref);
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) {
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      Haptics.select();
      setState(() => _start = dayOf(picked));
    }
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: _accountId,
    );
    if (choice?.id != null && mounted) setState(() => _accountId = choice!.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    // Nothing chosen yet: the first account, so the common case is one tap fewer.
    if (_accountId == null && accounts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _accountId == null) {
          setState(() => _accountId = accounts.first.id);
        }
      });
    }
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final category = _category.text.trim().toLowerCase();

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'New recurring payment',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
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
                                child: Icon(LucideIcons.repeat, color: c.ink3),
                              )
                            : CategoryTile(
                                key: ValueKey(category),
                                category: category,
                                size: 56,
                              ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Shake(
                      trigger: _shake,
                      child: HeroAmountField(
                        fieldKey: const ValueKey('recurring-amount'),
                        controller: _amount,
                        focusNode: _amountFocus,
                        semanticLabel: 'Amount each time',
                        enabled: !_busy,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Each ${_frequency == 'daily'
                          ? 'day'
                          : _frequency == 'weekly'
                          ? 'week'
                          : _frequency == 'yearly'
                          ? 'year'
                          : 'month'}',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    Align(
                      alignment: Alignment.center,
                      child: AccountPill(
                        label: account?.name ?? 'Choose account',
                        icon: account == null
                            ? Icons.account_balance_wallet_outlined
                            : accountIcon(account.type),
                        onTap: _busy || accounts.isEmpty
                            ? null
                            : () => _pickAccount(accounts),
                        semanticsHint: 'Account the payments go through',
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    SegmentedPills<String>(
                      values: const ['expense', 'income'],
                      labelOf: (v) => v == 'expense' ? 'Money out' : 'Money in',
                      selected: _type,
                      onChanged: (v) => setState(() => _type = v),
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      key: const ValueKey('recurring-name'),
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Name',
                        hintText: 'Rent, Netflix, car EMI',
                        fillColor: c.bg,
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    _CategoryChips(
                      selected: category,
                      enabled: !_busy,
                      onPick: (v) {
                        Haptics.select();
                        _category.text = categoryLabel(v);
                      },
                    ),
                    const SizedBox(height: AppSpace.s),
                    TextField(
                      key: const ValueKey('recurring-category'),
                      controller: _category,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Category',
                        hintText: 'Or type your own',
                        fillColor: c.bg,
                      ),
                    ),
                    const SizedBox(height: AppSpace.l),
                    SegmentedPills<String>(
                      values: recurrenceFrequencies,
                      labelOf: (v) => switch (v) {
                        'daily' => 'Daily',
                        'weekly' => 'Weekly',
                        'yearly' => 'Yearly',
                        _ => 'Monthly',
                      },
                      selected: _frequency,
                      onChanged: (v) => setState(() => _frequency = v),
                    ),
                    const SizedBox(height: AppSpace.m),
                    _StepperRow(
                      label: 'Repeats',
                      value: cadenceText(_frequency, _interval),
                      onMinus: _interval > 1 && !_busy
                          ? () => setState(() => _interval--)
                          : null,
                      onPlus: _interval < 60 && !_busy
                          ? () => setState(() => _interval++)
                          : null,
                      minusLabel: 'Repeat less often',
                      plusLabel: 'Repeat more often',
                    ),
                    const SizedBox(height: AppSpace.s),
                    _PickRow(
                      label: 'Starts',
                      value: DateFormat('EEE, d MMM yyyy').format(_start),
                      icon: LucideIcons.calendar,
                      onTap: _busy ? null : _pickDate,
                    ),
                    const SizedBox(height: AppSpace.s),
                    _SwitchRow(
                      label: 'Stop after a number of payments',
                      value: _limited,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _limited = v),
                    ),
                    if (_limited) ...[
                      const SizedBox(height: AppSpace.s),
                      _StepperRow(
                        label: 'Payments',
                        value: '$_count',
                        onMinus: _count > 1 && !_busy
                            ? () => setState(() => _count--)
                            : null,
                        onPlus: _count < 600 && !_busy
                            ? () => setState(() => _count++)
                            : null,
                        minusLabel: 'Fewer payments',
                        plusLabel: 'More payments',
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppSpace.m),
                      InlineMessage(message: _error!),
                    ],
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
              AppSpace.m,
            ),
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: 'Add recurring payment',
                doneLabel: 'Added',
                phase: _phase,
                onPressed: () => _save(accounts),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.selected,
    required this.enabled,
    required this.onPick,
  });
  final String selected;
  final bool enabled;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Wrap(
      spacing: AppSpace.s,
      runSpacing: AppSpace.s,
      children: [
        for (final v in recurringCategories)
          Semantics(
            button: true,
            selected: v == selected,
            label: categoryLabel(v),
            excludeSemantics: true,
            child: Pressable(
              child: Material(
                color: v == selected
                    ? categoryStyle(v).color.withValues(alpha: 0.18)
                    : c.ink.withValues(alpha: 0.07),
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: enabled ? () => onPick(v) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.m,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            categoryStyle(v).icon,
                            size: 16,
                            color: categoryStyle(v).color,
                          ),
                          const SizedBox(width: AppSpace.xs + 2),
                          Flexible(
                            child: Text(
                              categoryLabel(v),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.labelLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A rounded well holding one row of a form.
class _Row extends StatelessWidget {
  const _Row({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.ink.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.m + 2,
          vertical: AppSpace.s,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
          child: child,
        ),
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
    required this.minusLabel,
    required this.plusLabel,
  });
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final String minusLabel;
  final String plusLabel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget btn(IconData icon, String tip, VoidCallback? f) => IconButton(
      tooltip: tip,
      onPressed: f == null
          ? null
          : () {
              Haptics.select();
              f();
            },
      icon: Icon(icon, size: 20),
    );
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final value_ = Semantics(
      liveRegion: true,
      child: Pop(
        value: value,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 88),
          child: Text(value, style: t.titleSmall, textAlign: TextAlign.center),
        ),
      ),
    );
    final controls = Row(
      mainAxisSize: big ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        btn(LucideIcons.minus, minusLabel, onMinus),
        big ? Flexible(child: value_) : value_,
        btn(LucideIcons.plus, plusLabel, onPlus),
      ],
    );
    // At big text the label sits above the controls so neither is squeezed.
    return _Row(
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.bodyLarge),
                controls,
              ],
            )
          : Row(
              children: [
                Expanded(child: Text(label, style: t.bodyLarge)),
                controls,
              ],
            ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Semantics(
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: _Row(
          child: Row(
            children: [
              Expanded(child: Text(label, style: t.bodyLarge)),
              Flexible(
                child: Text(
                  value,
                  style: t.titleSmall,
                  textAlign: TextAlign.end,
                ),
              ),
              const SizedBox(width: AppSpace.s),
              Icon(icon, size: 18, color: c.ink2),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Row(
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(child: Text(label, style: t.bodyLarge)),
            Switch(
              value: value,
              onChanged: onChanged == null
                  ? null
                  : (v) {
                      Haptics.select();
                      onChanged!(v);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

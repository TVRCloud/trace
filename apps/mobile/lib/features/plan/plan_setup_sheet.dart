import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart';
import '../../core/categories.dart';
import '../../core/category_style.dart';
import '../../core/currencies.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/plan.dart';
import '../../core/plan_text.dart';
import '../../core/providers.dart';
import '../../core/weekly_review.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/preference_rows.dart' show spendLimitRow;
import 'plan_look.dart';
import '../../core/dates.dart';

/// "Plan your month" (ADR 0036): one sheet for take-home pay, the split, the categories' buckets and the accounts
/// that count as savings. The category and account lists push inside the sheet. Saves through [SaveRunner] in one
/// go; offline the whole setup can wait on the phone. Says "Plan started" (first time) or "Plan saved".
Future<void> showPlanSetup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final done = await showAppSheet<String>(context, guardDiscard: true, builder: (_) => const PlanSetupSheet());
  if (done == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(done)));
}

enum _Page { main, categories, accounts }

class PlanSetupSheet extends ConsumerStatefulWidget {
  const PlanSetupSheet({super.key});

  @override
  ConsumerState<PlanSetupSheet> createState() => _PlanSetupSheetState();
}

class _PlanSetupSheetState extends ConsumerState<PlanSetupSheet> {
  _Page _page = _Page.main;
  bool _ready = false;

  // What the person had when the sheet opened.
  Settings? _settings;
  final Map<String, Bucket?> _origBuckets = {};
  final Map<String, bool> _origSavings = {};

  // What the sheet holds now.
  final _income = TextEditingController();
  String _choice = 'off';
  final _needs = TextEditingController();
  final _wants = TextEditingController();
  final _savings = TextEditingController();
  final Map<String, Bucket?> _buckets = {};
  final Map<String, bool> _savingsOn = {};
  bool _addDefaults = true;

  /// Hide balance was on when the sheet opened: the saved take-home pay is not drawn (the field shows dots and an
  /// empty field keeps it), the person can still type a new one.
  bool _incomeMasked = false;

  SavePhase _phase = SavePhase.idle;
  bool _slow = false;
  String? _error;
  SaveOffline<void>? _offline;

  bool get _busy => _phase != SavePhase.idle;
  bool get _firstTime => _settings?.monthlyIncome == null && _settings?.split == null;

  @override
  void dispose() {
    for (final c in [_income, _needs, _wants, _savings]) {
      c.dispose();
    }
    super.dispose();
  }

  void _init(Settings s, List<Category> cats, List<Account> accounts) {
    _ready = true;
    _settings = s;
    _incomeMasked = s.monthlyIncome != null && ref.read(balanceHiddenProvider);
    if (s.monthlyIncome != null && !_incomeMasked) _income.text = paiseToInput(s.monthlyIncome!);
    // The split is opt-in (ADR 0036): Don't split until the person picks one.
    _choice = splitChoiceOf(s.split);
    final custom = s.split ?? const SplitPercent(needs: 50, wants: 30, savings: 20);
    _needs.text = '${custom.needs}';
    _wants.text = '${custom.wants}';
    _savings.text = '${custom.savings}';
    for (final c in cats) {
      if (c.kind != 'expense' || c.isArchived) continue;
      _origBuckets[c.id] = bucketOf(c);
      _buckets[c.id] = bucketOf(c);
    }
    for (final a in savingsCandidates(accounts)) {
      _origSavings[a.id] = a.countsAsSavings;
      _savingsOn[a.id] = a.countsAsSavings;
    }
    for (final c in [_income, _needs, _wants, _savings]) {
      c.addListener(_touched);
    }
  }

  void _touched() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, true);
    setState(() {
      _error = null;
      _offline = null;
    });
  }

  /// The typed take-home pay: null for an empty field, -1 for something that is not an amount.
  int? get _incomePaise => _income.text.trim().isEmpty
      ? (_incomeMasked ? _settings?.monthlyIncome : null)
      : (parseRupeesToPaise(_income.text) ?? -1);

  /// The split as picked: null for Don't split; the error for a custom one that does not add up.
  ({SplitPercent? split, String? error}) get _split {
    if (_choice == 'off') return (split: null, error: null);
    if (_choice == 'custom') return parseCustomSplit(_needs.text, _wants.text, _savings.text);
    final p = splitPresets.firstWhere((p) => p.id == _choice);
    return (split: SplitPercent(needs: p.needs, wants: p.wants, savings: p.savings), error: null);
  }

  Future<void> _save(List<Category> cats) async {
    final income = _incomePaise;
    final split = _split;
    if (income == -1) {
      setState(() => _error = 'Enter your take-home pay, like 88000.');
      return;
    }
    if (split.error != null) {
      setState(() => _error = split.error);
      return;
    }
    final s = _settings!;
    final settingsChanges = <String, Object?>{
      if (income != s.monthlyIncome) 'monthlyIncome': income,
      if (split.split != s.split)
        'split': split.split == null
            ? null
            : {'needs': split.split!.needs, 'wants': split.split!.wants, 'savings': split.split!.savings},
    };
    final items = bucketChanges(_origBuckets, _buckets);
    final add = _addDefaults ? [for (final d in missingPlanDefaults(cats)) d.key] : const <String>[];
    final accounts = [
      for (final e in _savingsOn.entries)
        if (_origSavings[e.key] != e.value) (id: e.key, on: e.value),
    ];
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    final settings = ref.read(settingsProvider.notifier);
    final plan = ref.read(planApiProvider);
    final accountsApi = ref.read(accountsApiProvider);
    final result = await ref
        .read(saveRunnerProvider)
        .run<void>(
          () async {
            if (settingsChanges.isNotEmpty) await settings.save(settingsChanges);
            if (items.isNotEmpty || add.isNotEmpty) await plan.putBuckets(items, addDefaults: add);
            for (final a in accounts) {
              await accountsApi.update(a.id, {'countsAsSavings': a.on});
            }
          },
          onSlow: () {
            if (mounted) setState(() => _slow = true);
          },
        );
    if (!mounted) return;
    switch (result) {
      case Saved<void>():
        Haptics.success();
        _refreshAfterSave(ref.container);
        SheetDiscardGuard.setDirty(context, false);
        setState(() => _phase = SavePhase.done);
        await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 450)));
        if (mounted) Navigator.of(context).pop(_firstTime ? 'Plan started' : 'Plan saved');
      case SaveOffline<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _offline = result;
        });
      case SaveConflict<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _error = 'Changed on another device. Close this and open it again to see the latest values.';
        });
      case SaveFailed<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _error = result.message;
        });
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(pendingWritesProvider.notifier).add(kind: 'plan', label: 'Your plan', writes: offline.writes);
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final cats = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);
    final all = [settings, cats, accounts];
    final failed = all.where((a) => a.hasError && !a.hasValue).map((a) => a.error).firstOrNull;
    final loaded = settings.value != null && cats.hasValue && accounts.hasValue;
    if (loaded && !_ready) _init(settings.value!, cats.requireValue, accounts.requireValue);

    final title = switch (_page) {
      _Page.main => 'Plan your month',
      _Page.categories => 'Check your categories',
      _Page.accounts => 'Savings accounts',
    };
    final back = _page != _Page.main;
    final header = SheetHeader(
      title: title,
      leading: back
          ? SheetAction('Back', onPressed: () => setState(() => _page = _Page.main))
          : SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
    );

    if (!_ready) {
      return Column(
        children: [
          header,
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpace.gutter),
              children: [
                if (failed != null)
                  InlineError(
                    error: failed,
                    subject: 'your plan settings',
                    onRetry: () {
                      ref.invalidate(settingsProvider);
                      ref.invalidate(categoriesProvider);
                      ref.invalidate(accountsProvider);
                    },
                  )
                else
                  const SkeletonRegion(label: 'Loading your plan', child: SkeletonListRow(count: 6, card: false)),
              ],
            ),
          ),
        ],
      );
    }

    final categories = cats.requireValue;
    final body = switch (_page) {
      _Page.main => _main(categories, accounts.requireValue),
      _Page.categories => _categoriesPage(categories),
      _Page.accounts => _accountsPage(accounts.requireValue),
    };
    return PopScope(
      // Back on a pushed list returns to the main page instead of closing the sheet.
      canPop: !back,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && back) setState(() => _page = _Page.main);
      },
      child: Column(
        children: [
          header,
          Expanded(
            child: PinnedActions(
              inSheet: true,
              actions: back
                  ? [FilledButton(onPressed: () => setState(() => _page = _Page.main), child: const Text('Done'))]
                  : [
                      if (_error != null) InlineMessage(warn: true, message: _error!),
                      if (_offline != null)
                        InlineMessage(
                          key: const Key('planSaveOffline'),
                          icon: Icons.cloud_off_outlined,
                          message: "You're offline. Your plan is still here.",
                          action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
                        ),
                      if (_slow && _busy)
                        Text(
                          'Weak connection, still saving…',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ProgressButton(
                        key: const Key('startPlanning'),
                        label: _offline != null ? 'Try again' : (_firstTime ? 'Start planning' : 'Save plan'),
                        phase: _phase,
                        doneLabel: _firstTime ? 'Plan started' : 'Saved',
                        onPressed: () => _save(categories),
                      ),
                    ],
              body: AnimatedSwitcher(
                duration: Motion.of(context, Motion.base),
                switchInCurve: Motion.settle,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: Offset(back ? 0.08 : -0.08, 0), end: Offset.zero).animate(a),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(key: ValueKey(_page), child: body),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(String text, {String? caption}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.l, bottom: AppSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(text, style: t.titleSmall)),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(caption, style: t.bodySmall?.copyWith(color: context.colors.ink2)),
          ],
        ],
      ),
    );
  }

  Widget _main(List<Category> categories, List<Account> accounts) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final now = ref.watch(zonedNowProvider);
    final average = ref.watch(planProvider(DateTime(now.year, now.month))).value?.average;
    final hidden = ref.watch(balanceHiddenProvider);
    final income = _incomePaise;
    final base = income != null && income > 0 ? income : average;
    final split = _split.split;
    final amounts = split != null && base != null && base > 0 ? splitAmounts(base, split) : null;
    final groups = categoriesByBucket([
      for (final cat in categories)
        cat.copyWith(bucket: _buckets.containsKey(cat.id) ? _buckets[cat.id]?.wire : cat.bucket),
    ]);
    final saving = [
      for (final a in savingsCandidates(accounts))
        if (_savingsOn[a.id] ?? false) a.name,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        _heading('Take-home pay a month'),
        Center(
          child: HeroAmountField(
            fieldKey: const Key('takeHome'),
            controller: _income,
            semanticLabel: _incomeMasked && _income.text.isEmpty ? 'Take-home pay a month, hidden' : 'Take-home pay a month',
            hintText: _incomeMasked ? '••••' : '0',
            enabled: !_busy,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Text(
          'What lands in your account after tax and PF.',
          style: t.bodySmall?.copyWith(color: c.ink2),
          textAlign: TextAlign.center,
        ),
        if (average != null && average > 0 && income != average) ...[
          const SizedBox(height: AppSpace.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Your last 3 months averaged ${planMoney(average, hidden)}.',
                style: t.bodySmall?.copyWith(color: c.ink2),
              ),
              TextButton(
                onPressed: _busy ? null : () => _income.text = paiseToInput(roundHalfAway(average, 100) * 100),
                style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
                child: const Text('Use that'),
              ),
            ],
          ),
        ],
        _heading('Split it', caption: 'Optional. Needs, wants and savings as parts of your pay.'),
        Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            for (final p in splitPresets) _Chip(label: p.id, on: _choice == p.id, onTap: () => _pick(p.id)),
            _Chip(label: 'Custom', on: _choice == 'custom', onTap: () => _pick('custom')),
            _Chip(label: "Don't split", on: _choice == 'off', onTap: () => _pick('off')),
          ],
        ),
        if (_choice == 'custom') ...[
          const SizedBox(height: AppSpace.m),
          Row(
            children: [
              for (final (i, f) in [('Needs', _needs), ('Wants', _wants), ('Savings', _savings)].indexed) ...[
                if (i > 0) const SizedBox(width: AppSpace.s),
                Expanded(
                  child: TextField(
                    key: Key('custom-${f.$1.toLowerCase()}'),
                    controller: f.$2,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                    decoration: InputDecoration(labelText: f.$1, suffixText: '%'),
                  ),
                ),
              ],
            ],
          ),
          if (_split.error case final e?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Semantics(
                liveRegion: true,
                child: Text(e, style: t.bodySmall?.copyWith(color: c.ink2)),
              ),
            ),
        ],
        if (amounts != null) ...[
          const SizedBox(height: AppSpace.m),
          _SplitPreview(needs: amounts.needs, wants: amounts.wants, savings: amounts.savings, hidden: hidden),
        ],
        _heading('Check your categories'),
        _NavRow(
          key: const Key('checkCategories'),
          title: 'Check your categories',
          count: [for (final g in groups) ...g.items].length,
          onTap: () => setState(() => _page = _Page.categories),
          lines: [
            for (final g in groups)
              if (g.items.isNotEmpty)
                (
                  color: bucketColor(g.bucket),
                  text: '${g.bucket?.label ?? 'Not sorted'}: ${shortList([for (final i in g.items) i.name], 3)}',
                ),
          ],
        ),
        _heading('Accounts that count as savings'),
        _NavRow(
          key: const Key('savingsAccounts'),
          title: 'Accounts that count as savings',
          count: saving.length,
          onTap: () => setState(() => _page = _Page.accounts),
          lines: [(color: null, text: saving.isEmpty ? 'None yet' : shortList(saving, 3)!)],
        ),
        _heading(
          'My own daily amount',
          caption: 'Optional. A fixed amount to spend each day. When set, Left to spend today uses it instead of your plan.',
        ),
        GroupedSection(
          children: [
            spendLimitRow(
              context,
              ref,
              rowKey: const Key('dailyLimit'),
              icon: Icons.today_rounded,
              title: 'Daily amount',
              hint: 'What you aim to spend in a day',
              key: 'dailyLimit',
              current: ref.watch(settingsProvider).value?.dailyLimit,
              done: 'Daily amount',
            ),
          ],
        ),
      ],
    );
  }

  void _pick(String choice) {
    if (_busy) return;
    setState(() => _choice = choice);
    _touched();
  }

  Widget _categoriesPage(List<Category> categories) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final live = pickableCategories(categories, 'expense');
    final missing = missingPlanDefaults(categories);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        Text(
          'Needs are what you must pay, wants are choices, savings is money put away. Not sorted counts as spent '
          'but stays out of the split.',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
        const SizedBox(height: AppSpace.m),
        if (missing.isNotEmpty) ...[
          GroupedSection(
            children: [
              MergeSemantics(
                child: ListRow(
                  key: const Key('addDefaults'),
                  title: 'Add ${missing.map((d) => d.name).join(' and ')}',
                  subtitle: 'For SIPs and loan payments that arrive by message',
                  trailing: Checkbox(
                    value: _addDefaults,
                    onChanged: (v) => setState(() {
                      _addDefaults = v ?? false;
                      _touched();
                    }),
                  ),
                  onTap: () => setState(() {
                    _addDefaults = !_addDefaults;
                    _touched();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
        ],
        for (final cat in live)
          _BucketRow(
            key: ValueKey('bucket-${cat.id}'),
            category: cat,
            bucket: _buckets[cat.id],
            onChanged: (b) {
              setState(() => _buckets[cat.id] = b);
              _touched();
            },
          ),
      ],
    );
  }

  Widget _accountsPage(List<Account> accounts) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final list = savingsCandidates(accounts);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        if (list.isEmpty)
          EmptyState(
            icon: Icons.savings_outlined,
            title: 'No savings accounts yet',
            message: 'Add a savings or investment account in Accounts, then switch it on here.',
          )
        else ...[
          GroupedSection(
            children: [
              for (final a in list)
                MergeSemantics(
                  child: ListRow(
                    key: ValueKey('saving-${a.id}'),
                    leading: RowIcon(
                      a.type == 'investment' ? LucideIcons.trendingUp : LucideIcons.piggyBank,
                      color: a.type == 'investment' ? RowColors.teal : RowColors.green,
                    ),
                    title: a.name,
                    subtitle: a.type == 'investment' ? 'Investment' : 'Savings',
                    trailing: Switch(
                      value: _savingsOn[a.id] ?? false,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => _savingsOn[a.id] = v);
                              _touched();
                            },
                    ),
                    onTap: _busy
                        ? null
                        : () {
                            setState(() => _savingsOn[a.id] = !(_savingsOn[a.id] ?? false));
                            _touched();
                          },
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          Text(
            "Money moved into these counts as saved. If your salary lands in a savings account, leave it off: "
            "moving money in isn't saving.",
            style: t.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
      ],
    );
  }
}

/// Refreshes everything the plan setup changes: settings, categories, accounts, the plan, Overview and the weekly
/// review.
void _refreshAfterSave(ProviderContainer container) {
  container.invalidate(categoriesProvider);
  container.read(accountsLoaderProvider).clear();
  container.invalidate(accountsProvider);
  container.invalidate(managedAccountsProvider);
  container.invalidate(planProvider);
  container.invalidate(weeklyReviewProvider);
  unawaited(container.read(homeProvider.notifier).refresh().catchError((_) {}));
}

/// A preset chip: 48dp tall, a raised ink fill when picked.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (on) return;
            Haptics.select();
            onTap();
          },
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            decoration: BoxDecoration(color: on ? c.ink : c.card2, borderRadius: BorderRadius.circular(AppRadii.pill)),
            // Hugs its label: a bare alignment would stretch the chip across the Wrap.
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: t.labelLarge?.copyWith(
                  color: on ? c.bg : c.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What each part of the split comes to: three figures with a colour tick and the word.
class _SplitPreview extends StatelessWidget {
  const _SplitPreview({required this.needs, required this.wants, required this.savings, required this.hidden});
  final bool hidden;
  final int needs;
  final int wants;
  final int savings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final parts = [(Bucket.need, needs), (Bucket.want, wants), (Bucket.savings, savings)];
    Widget part(Bucket b, int v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: bucketColor(b), shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(b.plural, style: t.bodySmall?.copyWith(color: c.ink2)),
          ],
        ),
        const SizedBox(height: 2),
        Text(planMoney(v, hidden), style: moneyStyle(context, size: 16)),
      ],
    );
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      label: [for (final (b, v) in parts) '${b.plural} ${planSpoken(v, hidden)}'].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.m),
        decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: big
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, (b, v)) in parts.indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s),
                    part(b, v),
                  ],
                ],
              )
            : Row(children: [for (final (b, v) in parts) Expanded(child: part(b, v))]),
      ),
    );
  }
}

/// A row that opens a list inside the sheet, with a short summary under it.
class _NavRow extends StatelessWidget {
  const _NavRow({super.key, required this.title, required this.count, required this.onTap, required this.lines});
  final String title;
  final int count;
  final VoidCallback onTap;
  final List<({Color? color, String text})> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$title, $count. ${lines.map((l) => l.text).join('. ')}',
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            padding: const EdgeInsets.all(AppSpace.gutter - 2),
            decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, l) in lines.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.xs),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (l.color != null) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: l.color, shape: BoxShape.circle),
                                ),
                              ),
                              const SizedBox(width: AppSpace.s),
                            ],
                            Expanded(child: Text(l.text, style: t.bodyMedium)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s),
                Text('$count', style: t.titleSmall?.copyWith(color: c.ink2)),
                Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One expense category with a three-way bucket control; tapping the picked bucket again sets it to Not sorted.
class _BucketRow extends StatelessWidget {
  const _BucketRow({super.key, required this.category, required this.bucket, required this.onChanged});
  final Category category;
  final Bucket? bucket;
  final ValueChanged<Bucket?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final style = categoryStyleOf(category);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final name = Row(
      children: [
        RowIcon(style.icon, color: style.color),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(category.name, style: t.bodyLarge),
              Text(bucket?.label ?? 'Not sorted', style: t.bodySmall?.copyWith(color: c.ink2)),
            ],
          ),
        ),
      ],
    );
    final picker = BucketPicker(name: category.name, bucket: bucket, onChanged: onChanged, expand: big);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: AppSpace.s),
                picker,
              ],
            )
          : Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: AppSpace.s),
                picker,
              ],
            ),
    );
  }
}

/// Need / Want / Savings as three 48dp pills; the picked one wears its bucket colour. Tapping it again clears it
/// to Not sorted. Used by the setup list and the category sheet.
class BucketPicker extends StatelessWidget {
  const BucketPicker({
    super.key,
    required this.name,
    required this.bucket,
    required this.onChanged,
    this.enabled = true,
    this.expand = false,
  });
  final String name;
  final Bucket? bucket;
  final ValueChanged<Bucket?> onChanged;
  final bool enabled;

  /// Fill the width, three equal parts (a form, or large text where three pills side by side would not fit).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget pill(Bucket b) => Semantics(
      button: true,
      selected: bucket == b,
      label: '$name, ${b.label}',
      hint: bucket == b ? 'Double tap to set to not sorted' : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                Haptics.select();
                onChanged(bucket == b ? null : b);
              }
            : null,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget - 4, minWidth: AppSizes.fieldTarget + 8),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s + 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bucket == b ? bucketColor(b).withValues(alpha: 0.22) : null,
            border: bucket == b ? Border.all(color: bucketColor(b), width: 1.5) : null,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              b.label,
              style: t.labelMedium?.copyWith(
                color: bucket == b ? c.ink : c.ink2,
                fontWeight: bucket == b ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [for (final b in Bucket.values) expand ? Expanded(child: pill(b)) : pill(b)],
      ),
    );
  }
}

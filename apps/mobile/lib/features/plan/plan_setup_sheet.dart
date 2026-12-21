import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart';
import '../../core/categories.dart';
import '../../core/currencies.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/plan.dart';
import '../../core/plan_text.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart' show FieldHeading;
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import '../settings/preference_rows.dart' show spendLimitRow;
import 'plan_look.dart';
import '../../core/dates.dart';
import 'plan_setup_widgets.dart';
import '../../shared/today_widget_offer.dart';

part 'plan_setup_save.dart';
part 'plan_setup_pages.dart';

/// "Plan your month" (ADR 0036): one sheet for take-home pay, the split, the categories' buckets and the accounts
/// that count as savings. The category and account lists push inside the sheet. Saves through [SaveRunner] in one
/// go; offline the whole setup can wait on the phone. Says "Plan started" (first time) or "Plan saved".
Future<void> showPlanSetup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context);
  final done = await showAppSheet<String>(context, guardDiscard: true, builder: (_) => const PlanSetupSheet());
  if (done == null) return;
  // The one place the Today widget is offered after a plan (once, ever; see showSavedWithWidgetOffer).
  await showSavedWithWidgetOffer(messenger, container, done);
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

  /// The providers the sheet seeds from were asked again on open: they live for the whole session, so what they hold
  /// may be older than a change made on the web. Nothing is seeded until the fresh answers are in (audit D25).
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    // A provider may not be changed while the tree builds: a beat later.
    Future.microtask(() {
      if (!mounted) return;
      if (ref.read(accountsLoaderProvider.exists)) ref.read(accountsLoaderProvider).clear();
      ref.invalidate(settingsProvider);
      ref.invalidate(categoriesProvider);
      ref.invalidate(accountsProvider);
      setState(() => _requested = true);
    });
  }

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


  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final cats = ref.watch(categoriesProvider);
    final accounts = ref.watch(accountsProvider);
    final all = [settings, cats, accounts];
    final failed = _requested ? all.where((a) => a.hasError && !a.isLoading).map((a) => a.error).firstOrNull : null;
    final loaded =
        _requested && settings.value != null && all.every((a) => a.hasValue && !a.isLoading && !a.hasError);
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
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.gutter),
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
                          icon: LucideIcons.cloudOff,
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

}

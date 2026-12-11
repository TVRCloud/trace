import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/api/overview_api.dart' show OverviewBudgets, OverviewLimits;
import '../../core/home.dart';
import '../../core/offline/connectivity.dart';
import '../../core/platform_capabilities.dart';
import '../../core/native/capture_native.dart';
import '../../core/prefs.dart';
import '../../core/recurring.dart';
import '../../core/api/recurring_api.dart' show dueThisWeek;
import '../../core/api/transactions_api.dart' show localDateOf;
import '../../core/providers.dart';
import '../../core/update.dart';
import '../../core/update_models.dart';
import '../../shared/haptics.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/motion.dart';
import '../../shared/error_text.dart';
import '../../shared/widgets.dart';
import '../../shared/window_class.dart';
import '../../theme/tokens.dart';
import '../../theme/app_theme.dart';
import '../activity/ledger_detail_sheet.dart';
import '../activity/ledger_row.dart';
import '../settings/settings_screen.dart' show bankAppsCountProvider;
import '../update/update_sheet.dart';
import '../update/updated_toast.dart';
import '../../core/spend_trend.dart';
import '../../core/money.dart';
import '../../shared/premium.dart';
import '../plan/breakdown_sheet.dart';
import '../plan/plan_figures.dart';
import 'month_sheet.dart';
import 'account_card.dart';
import 'due_this_week_card.dart';
import 'left_to_spend_card.dart';
import 'overview_hero.dart';
import 'spend_limit_card.dart';
import 'spending_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.read(outboxTickProvider.notifier).bump();
    await ref.read(homeProvider.notifier).refresh();
  }

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final syncing = ref.read(syncingProvider.notifier);
    if (ref.read(syncingProvider)) return;
    final native = ref.read(captureNativeProvider);
    Haptics.select();
    syncing.set(true);
    String message;
    try {
      // Hold the spinner a beat so the action reads as done, not skipped.
      await Future.wait([native.syncNow(), Future<void>.delayed(const Duration(milliseconds: 700))]);
      final left = (await native.captureStatus()).pendingCount;
      Haptics.success();
      message = left == 0 ? 'Everything is sent' : '$left still waiting to send';
    } catch (_) {
      Haptics.warn();
      message = "Couldn't sync. Captures are kept and sent later.";
    } finally {
      syncing.set(false);
    }
    ref.read(outboxTickProvider.notifier).bump();
    unawaited(ref.read(homeProvider.notifier).refresh());
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider);
    // One request (or the cached copy) feeds the whole screen.
    final home = ref.watch(homeProvider);
    final summary = home.whenData((d) => d.summary);
    final latest = home.whenData((d) => d.latest.take(homeRecentShown).toList());
    final hidden = ref.watch(balanceHiddenProvider);
    final syncing = ref.watch(syncingProvider);
    final caps = ref.watch(platformCapabilitiesProvider);
    final toReview = home.value?.toReview ?? 0;
    final accountNames = {for (final a in summary.value?.accounts ?? const <Account>[]) a.id: a.name};
    final categories = home.value?.categories ?? const <Category>[];
    final first = ref.watch(signedInUserProvider)?.name.trim().split(RegExp(r'\s+')).first;

    final stale = ref.watch(homeStaleProvider);
    // Why the numbers are the saved copy: no connection (the last request could not reach the server) or the server.
    final offline = ref.watch(connectivityProvider);
    final updated = ref.watch(homeUpdatedProvider);

    final twoColumns = windowClassOf(context) == WindowClass.expanded;
    // What a phone reads top to bottom; an expanded window splits it: the money on the left, the lists on the right.
    final left = <Widget>[
      switch (summary) {
        AsyncData(:final value) => Entrance(
          child: OverviewHero(
            summary: value,
            trend: ref.watch(spendTrendProvider).value,
            month: ref.watch(overviewMonthProvider),
            hidden: hidden,
            onMonthChanged: (m) => ref.read(overviewMonthProvider.notifier).set(m),
            onToggleHidden: () {
              Haptics.select();
              ref.read(balanceHiddenProvider.notifier).toggle();
            },
            onTap: () =>
                showMonthSheet(context, summary: value, byCategory: home.value?.byCategory ?? const [], hidden: hidden),
          ),
        ),
        AsyncError(:final error) => InlineMessage(
          message: errorText(error, fallback: "Couldn't load your balance."),
          icon: Icons.cloud_off_outlined,
          warn: true,
          action: TextButton(
            onPressed: () => ref.read(homeProvider.notifier).refresh(),
            child: const Text('Retry'),
          ),
        ),
        _ => const Skeleton(height: 340, radius: AppRadii.xl),
      },
      // Payments a message brought in that wait for a check. Adding is the round button beside the tabs.
      if (toReview > 0) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 2,
          child: _ReviewCard(count: toReview, onTap: () => context.push('/review')),
        ),
      ],
      // ADR 0036: once a plan exists, Left to spend takes the Spend limit card's place; when the server says a daily
      // limit wins (`usesDailyLimit`), the limit card stays and says so (as on the web). A weekly limit keeps its own
      // card either way.
      if (home.value?.overview.plan case final plan?) ...[
        const SizedBox(height: AppSpace.m),
        if (plan.usesDailyLimit && home.value?.overview.limits.daily != null)
          Entrance(
            index: 3,
            child: SpendLimitCard(
              limits: home.value!.overview.limits,
              hidden: hidden,
              note: planLimitNote(plan, hidden: hidden),
              onNoteTap: () => showPlanBreakdown(context),
            ),
          )
        else ...[
          Entrance(
            index: 3,
            child: LeftToSpendCard(plan: plan, hidden: hidden, onTap: () => showPlanBreakdown(context)),
          ),
          if (home.value?.overview.limits.weekly case final w?) ...[
            const SizedBox(height: AppSpace.m),
            SpendLimitCard(limits: OverviewLimits(weekly: w), hidden: hidden),
          ],
        ],
      ] else if (home.value?.overview.limits case final l? when l.any) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 3,
          child: SpendLimitCard(limits: l, hidden: hidden),
        ),
      ],
      if (ref.watch(recurringProvider).value case final series?)
        if (dueThisWeek(series, localDateOf(DateTime.now())) case final due when due.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Entrance(
            index: 4,
            child: DueThisWeekCard(
              items: due,
              categories: categories,
              today: localDateOf(DateTime.now()),
              hidden: hidden,
            ),
          ),
        ],
      // Setup steps are about capture; with no capture on this phone, connecting was the only one.
      if (caps.autoCapture)
        if (status.value case final st?) _SetupChecklist(status: st),
      // The checklist carries this step until it is hidden; after that the
      // warning stays, because Android pausing the app means missed captures.
      if (status.value case final st?
          when caps.batteryHelp &&
              ref.watch(checklistDoneProvider) &&
              (st.sms.enabled || st.notification.enabled) &&
              !st.batteryOptimizationIgnored) ...[
        const SizedBox(height: AppSpace.m),
        InlineMessage(
          warn: true,
          icon: Icons.battery_alert_rounded,
          message: 'Android may pause capture to save battery, so some messages could arrive late.',
          action: FilledButton(onPressed: () => context.push('/settings/battery'), child: const Text('Fix')),
        ),
      ],
      if (summary.value case final s? when s.accounts.isNotEmpty) ...[
        SectionHeader('Accounts', actionLabel: 'See all', onAction: () => context.go('/accounts')),
        _AccountTiles(accounts: s.accounts, hidden: hidden),
      ],
      const SectionHeader('Your plan'),
      _PlanTiles(hidden: hidden, budgets: home.value?.overview.budgets),
      const SizedBox(height: AppSpace.s),
      const _WeeklyReviewRow(),
    ];
    final right = <Widget>[
      SectionHeader(
        'Latest transactions',
        actionLabel: 'See all',
        onAction: () {
          ref.read(activityTabProvider.notifier).set(ActivityTab.all);
          context.go('/activity');
        },
      ),
      switch (latest) {
        AsyncData(:final value) when value.isEmpty => Card(
          child: EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No transactions yet',
            message: caps.autoCapture ? 'Captured bank messages land here.' : 'Add a transaction to get started.',
          ),
        ),
        AsyncData(:final value) => Entrance(
          index: 1,
          child: GroupedSection(
            dividerIndent: LedgerRow.dividerIndent,
            children: [
              for (final t in value)
                LedgerRow(
                  key: ValueKey(t.id),
                  txn: t,
                  category: categories.where((c) => c.id == t.categoryId).firstOrNull,
                  accountName: accountNames[t.accountId],
                  transferToName: t.toAccountId == null ? null : accountNames[t.toAccountId],
                  onTap: () => showLedgerDetail(context, t),
                ),
            ],
          ),
        ),
        AsyncError(:final error) => InlineMessage(
          message: errorText(error, fallback: "Couldn't load recent transactions."),
          icon: Icons.cloud_off_outlined,
          action: TextButton(
            onPressed: () => ref.read(homeProvider.notifier).refresh(),
            child: const Text('Retry'),
          ),
        ),
        _ => const SkeletonRows(count: 3),
      },
      if (home.value case final d? when d.byCategory.isNotEmpty) ...[
        const SectionHeader('Spending'),
        Entrance(
          index: 2,
          child: SpendingCard(byCategory: d.byCategory, hidden: hidden),
        ),
      ],
      if (!caps.autoCapture) ...[
        // Nothing to show: this phone has no automatic capture.
      ] else if (status.value case final s?
          when !s.sms.enabled && !s.notification.enabled && ref.watch(checklistDoneProvider)) ...[
        const SizedBox(height: AppSpace.l),
        const _TurnOnCard(),
      ] else ...[
        SectionHeader(
          'Capture',
          actionLabel: 'Capture log',
          onAction: () {
            ref.read(activityTabProvider.notifier).set(ActivityTab.captures);
            context.go('/activity');
          },
        ),
        switch (status) {
          AsyncData(:final value) => _CaptureStatusRow(
            status: value,
            syncing: syncing,
            onSync: () => _sync(context, ref),
          ),
          AsyncError() => InlineMessage(
            message: "Couldn't read capture status on this phone.",
            warn: true,
            action: TextButton(onPressed: () => ref.invalidate(captureStatusProvider), child: const Text('Retry')),
          ),
          _ => const Skeleton(height: 64),
        },
      ],
    ];

    return LargeTitleScaffold(
      showProfile: true,
      eager: true,
      title: first == null || first.isEmpty ? 'Hi there' : 'Hi, $first',
      onRefresh: () => _refresh(ref),
      maxContentWidth: twoColumns ? AppLayout.contentTwoColumn : null,
      children: [
        if (status.value?.reconnectNeeded ?? false) ...[const _ReconnectCard(), const SizedBox(height: AppSpace.m)],
        const UpdatedToast(),
        if (ref.watch(updateBannerProvider)) ...[
          GroupedSection(
            children: [
              ListRow(
                leading: const RowIcon(Icons.system_update_rounded, color: RowColors.blue),
                title: 'Update available',
                subtitle: [
                  'Version ${ref.watch(appUpdateProvider).release!.version}',
                  if (ref.watch(appUpdateProvider).release!.sizeBytes case final b?) formatBytes(b),
                ].join(' · '),
                chevron: true,
                onTap: () => showUpdateSheet(context),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
        ],
        if (stale && summary.hasValue) ...[
          InlineMessage(
            message: homeStaleText(offline: offline, updated: updated),
            icon: offline ? Icons.cloud_off_outlined : Icons.sync_problem_rounded,
            action: TextButton(
              onPressed: () => ref.read(homeProvider.notifier).refresh(),
              child: const Text('Retry'),
            ),
          ),
          const SizedBox(height: AppSpace.m),
        ],
        if (summary.hasValue && updated != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s),
            child: Text(
              stale ? 'Showing saved numbers' : 'Updated ${relativeTime(updated)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (twoColumns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left),
              ),
              const SizedBox(width: AppSpace.l),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right),
              ),
            ],
          )
        else ...[
          ...left,
          ...right,
        ],
      ],
    );
  }
}

/// Payments brought in from bank messages that wait for a yes, an edit or a no. A plain slab (no corner glow: in
/// dark it read as a brown smudge under the hero), the count popping when it changes.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final what = count == 1 ? '1 payment to review' : '$count payments to review';
    return Slab(
      onTap: onTap,
      semanticLabel: '$what. Opens Review',
      child: Row(
        children: [
          Container(
            width: AppSizes.tile,
            height: AppSizes.tile,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.hero.withValues(alpha: 0.18)),
            alignment: Alignment.center,
            child: Pop(
              value: count,
              child: Text(count > 99 ? '99+' : '$count', style: moneyStyle(context, size: 17, color: c.link)),
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(what, style: t.titleSmall),
                const SizedBox(height: 2),
                Text('Check what came in from your bank', style: t.bodySmall?.copyWith(color: c.ink2)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c.ink3),
        ],
      ),
    );
  }
}

/// A door into the weekly review: how last week and this week went.
class _WeeklyReviewRow extends StatelessWidget {
  const _WeeklyReviewRow();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Entrance(
      index: 6,
      child: Slab(
        onTap: () => context.push('/weekly-review'),
        semanticLabel: 'Weekly review. How your week went',
        child: Row(
          children: [
            const RowIcon(Icons.insights_rounded, color: RowColors.indigo),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Weekly review', style: t.titleSmall),
                  const SizedBox(height: 2),
                  Text('How your week went', style: t.bodySmall?.copyWith(color: c.ink2)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.ink3),
          ],
        ),
      ),
    );
  }
}

/// Two doors into Plan: budgets with a live figure (from the overview), and the rest of Plan. Two by two; one column at large text. A figure that cannot load just leaves its plain line.
class _PlanTiles extends ConsumerWidget {
  const _PlanTiles({required this.hidden, required this.budgets});
  final bool hidden;

  /// This month's active budgets in total, from the overview; null while it loads.
  final OverviewBudgets? budgets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String money(int p) => hidden ? hiddenMoney() : formatRupees(p);
    final b = budgets;
    final totals = b == null || b.limit <= 0 ? null : BudgetTotals(planned: b.limit, spent: b.spent);
    final tiles = [
      (
        icon: Icons.pie_chart_outline_rounded,
        color: RowColors.amber,
        title: 'Budgets',
        line: totals == null
            ? 'Set a monthly budget'
            : totals.over
            ? '${money(totals.spent - totals.planned)} over'
            : '${money(totals.left)} left',
        route: '/plan/budgets',
      ),
      (
        icon: Icons.grid_view_rounded,
        color: RowColors.graphite,
        title: 'All of Plan',
        line: 'Accounts, budgets and cards',
        route: '/plan',
      ),
    ];
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget tile(int i) {
      final e = tiles[i];
      final t = Theme.of(context).textTheme;
      final c = context.colors;
      return Entrance(
        index: i + 4,
        child: Slab(
          onTap: () => context.push(e.route),
          semanticLabel: '${e.title}, ${e.line}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              RowIcon(e.icon, color: e.color),
              const SizedBox(height: AppSpace.m),
              Text(e.title, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(
                e.line,
                style: t.bodySmall?.copyWith(color: c.ink2),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const SizedBox(height: AppSpace.s), tile(i)],
        ],
      );
    }
    return Column(
      children: [
        for (var r = 0; r < tiles.length; r += 2) ...[
          if (r > 0) const SizedBox(height: AppSpace.s),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tile(r)),
                const SizedBox(width: AppSpace.s),
                Expanded(child: tile(r + 1)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// First-run checklist: connect, turn capture on, pick bank apps, keep it
/// running. Ticks off by itself, disappears when complete, and can be
/// hidden.
class _SetupChecklist extends ConsumerWidget {
  const _SetupChecklist({required this.status});
  final CaptureStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(checklistDoneProvider)) return const SizedBox.shrink();
    final apps = ref.watch(bankAppsCountProvider).value ?? 0;
    final capture =
        (status.sms.enabled && status.sms.permissionGranted) ||
        (status.notification.enabled && status.notification.permissionGranted);
    final steps = <({String title, String hint, bool done, String? route})>[
      (title: 'Connect this phone', hint: 'Done', done: true, route: null),
      (title: 'Turn on capture', hint: 'Bank SMS or app notifications', done: capture, route: '/settings'),
      (
        title: 'Pick your bank apps',
        hint: 'Notifications are read only from apps you pick',
        done: apps > 0 || (status.sms.enabled && !status.notification.enabled),
        route: '/settings/bank-apps',
      ),
      (
        title: 'Keep capture running',
        hint: 'Stops Android from pausing the app',
        done: status.batteryOptimizationIgnored,
        route: '/settings/battery',
      ),
      (
        title: 'Check that capture works',
        hint: 'A quick self-test of the phone and server',
        done: ref.watch(captureCheckedProvider),
        route: '/settings/check',
      ),
    ];
    final doneCount = steps.where((s) => s.done).length;
    if (doneCount == steps.length) {
      // Finished: remember it so the card never comes back.
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(checklistDoneProvider.notifier).set(true));
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Finish setup · $doneCount of ${steps.length}',
          actionLabel: 'Hide',
          onAction: () => ref.read(checklistDoneProvider.notifier).set(true),
        ),
        GroupedSection(
          children: [
            for (final s in steps)
              ListRow(
                leading: RowIcon(
                  s.done ? Icons.check_rounded : Icons.circle_outlined,
                  color: s.done ? RowColors.green : RowColors.graphite,
                ),
                title: s.title,
                subtitle: s.done ? null : s.hint,
                chevron: !s.done,
                semanticsLabel: '${s.title}, ${s.done ? 'done' : 'to do'}',
                onTap: s.done || s.route == null ? null : () => context.push(s.route!),
              ),
          ],
        ),
      ],
    );
  }
}

class _ReconnectCard extends StatelessWidget {
  const _ReconnectCard();
  @override
  Widget build(BuildContext context) {
    return InlineMessage(
      warn: true,
      icon: Icons.link_off,
      message: 'Uploads are paused: your session ended. Captures are kept safely until you sign in again.',
      action: FilledButton(onPressed: () => context.push('/sign-in?again=1'), child: const Text('Sign in')),
    );
  }
}

class _TurnOnCard extends StatelessWidget {
  const _TurnOnCard();
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const TileIcon(Icons.bolt_rounded, size: 44, square: true, brand: true),
                const SizedBox(width: AppSpace.m),
                Expanded(child: Text('Turn on capture', style: t.titleLarge)),
              ],
            ),
            const SizedBox(height: AppSpace.m),
            Text(
              'Add bank payments from SMS and bank-app notifications automatically.',
              style: t.bodyMedium?.copyWith(color: c.ink2),
            ),
            const SizedBox(height: AppSpace.gutter),
            FilledButton(onPressed: () => context.push('/settings'), child: const Text('Set up capture')),
          ],
        ),
      ),
    );
  }
}

/// Horizontal strip of wallet-style account cards.
class _AccountTiles extends ConsumerWidget {
  const _AccountTiles({required this.accounts, required this.hidden});
  final List<Account> accounts;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: AccountCard.heightOf(context) + 12,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(bottom: 12),
        itemCount: accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.m),
        itemBuilder: (_, i) => Entrance(
          index: i + 3,
          child: AccountCard(
            account: accounts[i],
            hidden: hidden,
            onTap: () {
              Haptics.select();
              ref.read(activityTabProvider.notifier).set(ActivityTab.all);
              ref.read(activityFeedProvider.notifier).setFilter(ActivityFilter(accountId: accounts[i].id));
              context.go('/activity');
            },
          ),
        ),
      ),
    );
  }
}

/// Capture health in one row: honest state first (permission problems
/// say so and open Settings), otherwise the send status; tapping sends now.
class _CaptureStatusRow extends StatelessWidget {
  const _CaptureStatusRow({required this.status, required this.syncing, required this.onSync});
  final CaptureStatus status;
  final bool syncing;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final needsFix =
        (status.sms.enabled && !status.sms.permissionGranted) ||
        (status.notification.enabled && !status.notification.permissionGranted);
    if (needsFix) {
      return GroupedSection(
        children: [
          ListRow(
            leading: const RowIcon(Icons.error_rounded, color: RowColors.amber),
            title: 'Capture needs permission',
            subtitle: 'Tap to fix in Settings',
            warn: true,
            chevron: true,
            onTap: () => context.push('/settings'),
          ),
        ],
      );
    }
    final last = status.lastSyncMillis;
    final n = status.pendingCount;
    return GroupedSection(
      children: [
        ListRow(
          leading: RowIcon(n == 0 ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded, color: RowColors.blue),
          title: syncing ? 'Sending…' : (n == 0 ? 'All sent' : '$n waiting to send'),
          subtitle: last == null
              ? 'Not synced yet · tap to send now'
              : 'Last sync ${relativeTime(DateTime.fromMillisecondsSinceEpoch(last))} · tap to send now',
          trailing: Spinning(active: syncing, child: const Icon(Icons.sync_rounded, size: 20)),
          onTap: syncing ? null : onSync,
        ),
      ],
    );
  }
}

/// The line over Home's saved numbers when a refresh failed, by cause: [offline] (the last request could not reach the
/// server) or the server itself; with when the numbers are from when that is known.
String homeStaleText({required bool offline, DateTime? updated}) {
  final from = updated == null ? 'Showing what was saved.' : 'Showing numbers from ${relativeTime(updated)}.';
  return offline ? "You're offline. $from" : "Couldn't refresh: something went wrong on our side. $from";
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/models.dart';
import '../../core/credit_lines.dart';
import '../../core/auth/session.dart';
import '../../core/home.dart';
import '../../core/offline/connectivity.dart';
import '../../core/platform_capabilities.dart';
import '../../core/providers.dart';
import '../../shared/error_text.dart';
import '../../shared/haptics.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/motion.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/time_labels.dart';
import '../../shared/window_class.dart';
import '../../theme/tokens.dart';
import '../activity/ledger_detail_sheet.dart';
import '../activity/ledger_row.dart';
import '../plan/breakdown_sheet.dart';
import '../update/updated_toast.dart';
import 'account_card.dart';
import 'home_hero.dart';
import 'month_sheet.dart';
import 'needs_you.dart';

/// Latest transactions Home lists. The home data carries 8 (what the Recent activity widget wants), 3 only when that
/// extra read failed.
const _latestShown = 5;

/// The Accounts header, in the strip's skeleton and in the loaded strip (never both at once), for the no-shift test.
const homeAccountsKey = Key('homeAccounts');

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.read(outboxTickProvider.notifier).bump();
    await ref.read(homeProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // One request (or the cached copy) feeds the whole screen.
    final home = ref.watch(homeProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final caps = ref.watch(platformCapabilitiesProvider);
    final latest = home.whenData((d) => d.latest.take(_latestShown).toList());
    final accountNames = {for (final a in home.value?.summary.accounts ?? const <Account>[]) a.id: a.name};
    final categories = home.value?.categories ?? const <Category>[];
    final first = ref.watch(signedInUserProvider)?.name.trim().split(RegExp(r'\s+')).first;

    final stale = ref.watch(homeStaleProvider);
    // Why the numbers are the saved copy: no connection (the last request could not reach the server) or the server.
    final offline = ref.watch(connectivityProvider);
    final updated = ref.watch(homeUpdatedProvider);

    Widget retry(String message, {bool warn = false}) => InlineMessage(
      message: message,
      icon: Icons.cloud_off_outlined,
      warn: warn,
      action: TextButton(onPressed: () => ref.read(homeProvider.notifier).refresh(), child: const Text('Retry')),
    );

    final hero = KeyedSubtree(
      key: const Key('homeHero'),
      child: switch (home) {
      AsyncData(:final value) => Entrance(
        child: HomeHero(
          overview: value.overview,
          hidden: hidden,
          onToggleHidden: () {
            Haptics.select();
            ref.read(balanceHiddenProvider.notifier).toggle();
          },
          onTap: value.overview.plan != null
              ? () => showPlanBreakdown(context)
              : () => showMonthSheet(context, summary: value.summary, byCategory: value.byCategory, hidden: hidden),
        ),
      ),
      AsyncError(:final error) => retry(errorText(error, fallback: "Couldn't load your numbers."), warn: true),
      _ => const HomeHeroSkeleton(),
      },
    );

    // The swipeable account cards under the hero: hidden until Home has data and when there are no accounts.
    final strip = <Widget>[
      if (home.value?.summary.accounts case final list? when list.isNotEmpty) ...[
        KeyedSubtree(
          key: homeAccountsKey,
          child: SectionHeader('Accounts', actionLabel: 'See all', onAction: () => context.go('/accounts')),
        ),
        // Live cards only, as the web's Home accounts card.
        _AccountTiles(accounts: list, lines: CreditLines.of(list), hidden: hidden),
      ] else if (home.isLoading && !home.hasValue) ...[
        // Same height as the loaded strip, so nothing jumps when the cards arrive.
        // The real header (static words, no data), so it wraps at large text exactly like the loaded one.
        const KeyedSubtree(
          key: homeAccountsKey,
          child: IgnorePointer(child: SectionHeader('Accounts', actionLabel: 'See all')),
        ),
        const _AccountTilesSkeleton(),
      ],
    ];

    final needs = home.hasValue ? const Entrance(index: 1, child: NeedsYou()) : null;

    final recent = <Widget>[
      KeyedSubtree(
        key: const Key('homeLatest'),
        child: SectionHeader(
          'Latest transactions',
          actionLabel: 'See all',
          onAction: () {
            ref.read(activityTabProvider.notifier).set(ActivityTab.all);
            context.go('/activity');
          },
        ),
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
          index: 2,
          child: GroupedSection(
            dividerIndent: LedgerRow.dividerIndent,
            children: [
              for (final t in value)
                LedgerRow(
                  key: ValueKey(t.id),
                  txn: t,
                  hidden: hidden,
                  category: categories.where((c) => c.id == t.categoryId).firstOrNull,
                  accountName: accountNames[t.accountId],
                  transferToName: t.toAccountId == null ? null : accountNames[t.toAccountId],
                  onTap: () => showLedgerDetail(context, t),
                ),
            ],
          ),
        ),
        AsyncError(:final error) => retry(errorText(error, fallback: "Couldn't load recent transactions.")),
        _ => const SkeletonRegion(
          label: 'Loading latest transactions',
          child: SkeletonLedgerRow(count: _latestShown),
        ),
      },
    ];

    final twoColumns = windowClassOf(context) == WindowClass.expanded;
    return LargeTitleScaffold(
      showProfile: true,
      eager: true,
      title: first == null || first.isEmpty ? 'Hi there' : 'Hi, $first',
      onRefresh: () => _refresh(ref),
      maxContentWidth: twoColumns ? AppLayout.contentTwoColumn : null,
      children: [
        const UpdatedToast(),
        // One slot from the first frame for "Updated", "Showing saved numbers" and the stale line: they swap their text
        // in place, so none of them pushes the hero.
        KeyedSubtree(
          key: const Key('homeStatusSlot'),
          child: _StatusLine(
            stale: stale && home.hasValue,
            offline: offline,
            updated: updated,
            showUpdated: home.hasValue && updated != null,
            onRetry: () => ref.read(homeProvider.notifier).refresh(),
          ),
        ),
        if (twoColumns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [hero, ...strip, ?needs]),
              ),
              const SizedBox(width: AppSpace.l),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: recent),
              ),
            ],
          )
        // Needs you is last: it fills in after its own inputs settle (capture, bills, settings), and under Latest it
        // pushes nothing when it does.
        else ...[hero, ...strip, ...recent, ?needs],
      ],
    );
  }
}

/// Home's one line above the hero, always laid out (two lines tall, at least 48: the Retry button's height) so its text can change
/// without moving anything: empty until the numbers are known, then "Updated 2 min ago"; when a refresh failed, why
/// the numbers are the saved copy, with Retry.
class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.stale,
    required this.offline,
    required this.updated,
    required this.showUpdated,
    required this.onRetry,
  });
  final bool stale;
  final bool offline;
  final DateTime? updated;
  final bool showUpdated;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.bodySmall;
    final text = stale
        ? homeStaleText(offline: offline, updated: updated)
        : showUpdated
        ? 'Updated ${relativeTime(updated!)}'
        : '';
    // Room for two lines of the stale text (48 at normal text), so a failed refresh swaps the line in place. The text
    // is never cut: if it needs more lines (200% text, the longer server wording), the slot grows with it, once, when the
    // status text itself changes.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    final room = (skeletonLineHeight(context, style) * 2).clamp(48.0, double.infinity);
    final line = Row(
      crossAxisAlignment: stacked && stale ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (stale) ...[
          Icon(offline ? Icons.cloud_off_outlined : Icons.sync_problem_rounded, size: 18, color: c.ink2),
          const SizedBox(width: AppSpace.s),
        ],
        Expanded(
          child: Semantics(
            liveRegion: stale,
            child: Text(text, style: stale ? style?.copyWith(color: c.ink2) : style),
          ),
        ),
        if (stale && !stacked) TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: room),
      // At large text the text takes the full width with Retry under it, so the wording wraps in few lines.
      child: stacked && stale
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                line,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(onPressed: onRetry, child: const Text('Retry')),
                ),
              ],
            )
          : line,
    );
  }
}

/// Horizontal strip of wallet-style account cards; a tap opens that account's transactions.
class _AccountTiles extends ConsumerWidget {
  const _AccountTiles({required this.accounts, required this.lines, required this.hidden});
  final List<Account> accounts;
  final CreditLines lines;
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
            balance: balanceAtLine(accounts[i], lines),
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

/// The account strip's loading placeholder: one card shape in the strip's own height.
class _AccountTilesSkeleton extends StatelessWidget {
  const _AccountTilesSkeleton();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AccountCard.heightOf(context) + 12,
    child: Align(
      alignment: Alignment.topLeft,
      child: SkeletonRegion(
        label: 'Loading your accounts',
        child: SkeletonBox(width: AccountCard.width, height: AccountCard.heightOf(context), radius: AppRadii.xl),
      ),
    ),
  );
}

/// The line over Home's saved numbers when a refresh failed, by cause: [offline] (the last request could not reach the
/// server) or the server itself; with when the numbers are from when that is known.
String homeStaleText({required bool offline, DateTime? updated}) {
  final from = updated == null ? 'Showing what was saved.' : 'Showing numbers from ${relativeTime(updated)}.';
  return offline ? "You're offline. $from" : "Couldn't refresh: something went wrong on our side. $from";
}

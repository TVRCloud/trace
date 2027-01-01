import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/models.dart';
import '../../core/credit_lines.dart';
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
import '../accounts/account_sheet.dart' show showAccountSheet;
import '../activity/ledger_row.dart';
import '../plan/breakdown_sheet.dart';
import '../update/updated_toast.dart';
import 'account_card.dart';
import 'finish_setup_sheet.dart' show captureOn;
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
    // Only claim that bank messages will show up once capture is set up.
    final capture = caps.autoCapture ? ref.watch(captureStatusProvider).value : null;
    final captureReady = capture != null && captureOn(capture);

    final stale = ref.watch(homeStaleProvider);
    // Why the numbers are the saved copy: no connection (the last request could not reach the server) or the server.
    final offline = ref.watch(connectivityProvider);
    final updated = ref.watch(homeUpdatedProvider);

    Widget retry(String message, {bool warn = false}) => InlineMessage(
      message: message,
      icon: LucideIcons.cloudOff,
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
        const KeyedSubtree(key: homeAccountsKey, child: SkeletonSectionHeader(action: true)),
        const _AccountTilesSkeleton(),
      ],
    ];

    // Held from the first frame (loading too): `NeedsYou` reserves its room until its inputs answer. Not on a failed load.
    final needs = home.hasError && !home.hasValue ? null : const Entrance(index: 1, child: NeedsYou());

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
            icon: LucideIcons.receipt,
            title: 'No transactions yet',
            message: accountNames.isEmpty
                ? 'Add where your money is first, such as a bank account or cash.'
                : captureReady
                ? 'Captured bank messages land here.'
                : 'Add a transaction to get started.',
            action: accountNames.isEmpty
                ? FilledButton(
                    key: const Key('homeAddAccount'),
                    onPressed: () => showAccountSheet(context),
                    child: const Text('Add an account'),
                  )
                : null,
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
      title: 'Home',
      onRefresh: () => _refresh(ref),
      maxContentWidth: twoColumns ? AppLayout.contentTwoColumn : null,
      children: [
        const UpdatedToast(),
        if (twoColumns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [hero, ?needs, ...strip]),
              ),
              const SizedBox(width: AppSpace.l),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: recent),
              ),
            ],
          )
        // Needs you sits right under the hero (audit H7). It fills in after its own inputs settle (capture, bills,
        // settings), so `NeedsYou` holds one row's room from the first frame and nothing below it jumps.
        else ...[hero, ?needs, ...strip, ...recent],
        // The status sits under everything, so its text can change size without moving anything above it.
        KeyedSubtree(
          key: const Key('homeStatusLine'),
          child: _StatusLine(
            stale: stale && home.hasValue,
            offline: offline,
            updated: updated,
            showUpdated: home.hasValue && updated != null,
            onRetry: () => ref.read(homeProvider.notifier).refresh(),
          ),
        ),
      ],
    );
  }
}

/// Home's one quiet line at the foot of the page: "Updated 2 min ago" once the numbers are known; when a refresh
/// failed, why the numbers are the saved copy, with Retry. It keeps the height of its tallest normal state (a line, or
/// Retry's 48 dp, under the `AppSpace.l` gap), so a scrolled-to-the-end page does not clamp and jump when the text
/// changes. The foot is off screen, so a refresh that fails is announced to TalkBack once.
class _StatusLine extends StatefulWidget {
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
  State<_StatusLine> createState() => _StatusLineState();
}

class _StatusLineState extends State<_StatusLine> {
  String get _staleText => homeStaleText(offline: widget.offline, updated: widget.updated);

  @override
  void didUpdateWidget(_StatusLine old) {
    super.didUpdateWidget(old);
    // Only the false-to-true change, never a rebuild while it stays stale.
    if (widget.stale && !old.stale) {
      SemanticsService.sendAnnouncement(View.of(context), _staleText, Directionality.of(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.bodySmall;
    final stale = widget.stale;
    final text = stale
        ? _staleText
        : widget.showUpdated
        ? 'Updated ${relativeTime(widget.updated!)}'
        : '';
    // At large text the text takes the full width with Retry under it, so the wording wraps in few lines.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    final lineHeight = skeletonLineHeight(context, style);
    // Tallest normal state: one line beside a 48 dp Retry, or one line over Retry when stacked.
    final room = AppSpace.l + (stacked ? lineHeight + 48 : lineHeight.clamp(48.0, double.infinity));
    final retry = TextButton(onPressed: widget.onRetry, child: const Text('Retry'));
    final line = Row(
      crossAxisAlignment: stacked && stale ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (stale) ...[
          Icon(widget.offline ? LucideIcons.cloudOff : LucideIcons.refreshCcw, size: 18, color: c.ink2),
          const SizedBox(width: AppSpace.s),
        ],
        Expanded(
          child: Text(
            text,
            textAlign: stale ? TextAlign.start : TextAlign.center,
            style: style?.copyWith(color: stale ? c.ink2 : c.ink3),
          ),
        ),
        if (stale && !stacked) retry,
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: room),
      child: text.isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpace.l),
              child: stacked && stale
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [line, Align(alignment: AlignmentDirectional.centerEnd, child: retry)],
                    )
                  : line,
            ),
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
      // The cards' shadow paints below this box (the list does not clip), so the next section's 32 is the whole gap.
      height: AccountCard.heightOf(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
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
    height: AccountCard.heightOf(context),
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

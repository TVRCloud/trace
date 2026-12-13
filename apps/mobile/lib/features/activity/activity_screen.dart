import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/api/models.dart';
import '../../core/categories.dart';
import '../../core/labels.dart' show accountIcon;
import '../../core/category_style.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/platform_capabilities.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/account_picker.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/motion.dart';
import '../../shared/async_view.dart' show StaleNotice;
import '../../shared/error_text.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/time_labels.dart';
import '../../shared/window_class.dart';
import '../../theme/tokens.dart';
import '../home/capture_log.dart';
import 'add_transaction_flow.dart';
import 'filter_sheet.dart';
import 'ledger_detail_sheet.dart';
import 'ledger_row.dart';
import 'pending_rows.dart';
import '../../core/offline/pending_writes.dart';
import '../../shared/offline_banner.dart' show fixPendingWrite;
import '../../core/dates.dart';
import 'activity_widgets.dart';

part 'activity_screen_actions.dart';
part 'activity_screen_feed.dart';

/// The Transactions tab: a nudge when payments wait in Review, search (with the Munshi mic), All / Spending / Income /
/// Transfers, quiet account and category pills with a round date button, rows grouped by day with each day's net.
/// Where the phone can capture, a Captures pill swaps the list for this phone's capture log. New entries come from
/// the shell's round New entry button, not from this screen.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  /// The transaction shown in the details pane (an expanded window); null shows the "pick one" note.
  LedgerTransaction? _selected;

  /// The Transfers segment. `ActivityTab` (shared with Home's "See all") has no transfers value, so this screen keeps
  /// it: on top of the All tab it filters the feed to `type=transfer`. Any change of the shared tab clears it.
  bool _transfers = false;

  /// The feed's error came from loading the next page (not from a refresh): it shows under the list with its own
  /// Retry, and the rows above stay as they are.
  bool _moreFailed = false;

  /// A Retry of the next page is running.
  bool _retryingMore = false;

  /// Announces the number of search results once typing has paused (states.md, No search results).
  Timer? _announce;

  static String? _typeFor(ActivityTab t) => switch (t) {
    ActivityTab.income => 'income',
    ActivityTab.expense => 'expense',
    _ => null,
  };

  String? _wantedType(ActivityTab t) => t == ActivityTab.all && _transfers ? 'transfer' : _typeFor(t);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600 && ref.read(activityTabProvider) != ActivityTab.captures) {
        ref.read(activityFeedProvider.notifier).loadMore();
      }
    });
    // Another screen (Munshi) can ask for a search; show it in the box so it can be cleared.
    ref.listenManual<String?>(activitySearchRequestProvider, (_, q) {
      if (q == null) return;
      _search.text = q;
      _search.selection = TextSelection.collapsed(offset: q.length);
      ref.read(activitySearchRequestProvider.notifier).set(null);
    }, fireImmediately: true);
    ref.listenManual<ActivityState>(activityFeedProvider, (prev, next) {
      // Which call failed: the state before the error says (loadMore sets loadingMore, a refresh sets loading).
      final fromMore = next.error != null && (prev?.error == null ? prev?.loadingMore ?? false : _moreFailed);
      if (fromMore != _moreFailed) setState(() => _moreFailed = fromMore);
      _scheduleAnnouncement(prev, next);
    });
    ref.listenManual<ActivityTab>(activityTabProvider, (prev, next) {
      if (prev != next && _transfers) setState(() => _transfers = false);
    });
  }

  @override
  void dispose() {
    _announce?.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(activityTabProvider);
    final feed = ref.watch(activityFeedProvider);
    // Keep the feed's type filter in step with the segment (also covers
    // Home's "See all" setting the tab before this screen existed).
    if (tab != ActivityTab.captures && feed.filter.type != _wantedType(tab)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyTab(ref.read(activityTabProvider));
      });
    }
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final accountName = {for (final a in accounts) a.id: a.name};
    final filterAccount = accounts.where((a) => a.id == feed.filter.accountId).firstOrNull;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final t = Theme.of(context).textTheme;
    final captures = tab == ActivityTab.captures;

    final wide = windowClassOf(context) == WindowClass.expanded && !captures;
    final canCapture = ref.watch(platformCapabilitiesProvider).autoCapture;
    final toReview = ref.watch(homeProvider).value?.toReview ?? 0;
    final filter = feed.filter;
    final filterCategory = categoryById(categories, filter.categoryId);
    final dateOn = filter.dateFrom != null && filter.dateTo != null;
    // At large text the search field needs the whole row; the date button joins the filter pills instead.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final dateButton = ActivityRoundFilterButton(
      icon: LucideIcons.calendarDays,
      tooltip: dateOn ? 'Change dates' : 'Pick dates',
      on: dateOn,
      onTap: () => _openFilters(FilterSection.dates),
    );
    final list = LargeTitleScaffold(
      title: 'Transactions',
      showProfile: true,
      controller: _scroll,
      onRefresh: () => _refresh(tab),
      children: [
        if (toReview > 0) ...[
          ActivityReviewNudge(count: toReview, onTap: () => context.push('/review')),
          const SizedBox(height: AppSpace.m),
        ],
        // Search stays in place on every segment so nothing jumps; it
        // only applies to the ledger.
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                enabled: !captures,
                textInputAction: TextInputAction.search,
                onSubmitted: (q) => ref.read(searchHistoryProvider.notifier).add(q),
                onChanged: (v) {
                  setState(() {});
                  _onSearch(v);
                },
                decoration: InputDecoration(
                  hintText: captures ? 'Search is for transactions' : 'Search transactions',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: captures
                      ? null
                      : _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.cancel_rounded),
                          onPressed: () {
                            _search.clear();
                            _onSearch('');
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            if (!captures && !large) ...[const SizedBox(width: AppSpace.s), dateButton],
          ],
        ),
        const SizedBox(height: AppSpace.m),
        if (!captures) ...[
          SegmentedPills<_Seg>(
            values: _Seg.values,
            selected: _segOf(tab),
            labelOf: (v) => switch (v) {
              _Seg.all => 'All',
              // Short words: four segments share a 360 wide phone without wrapping. They match New entry's kinds.
              _Seg.spending => 'Spent',
              _Seg.income => 'Income',
              _Seg.transfers => 'Moved',
            },
            onChanged: _pickSeg,
          ),
          const SizedBox(height: AppSpace.m),
        ],
        Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!captures) ...[
              AccountPill(
                key: const Key('accountFilter'),
                icon: filterAccount == null ? Icons.account_balance_wallet_outlined : accountIcon(filterAccount.type),
                label: filter.accountId == null ? 'All accounts' : (filterAccount?.name ?? 'Account'),
                // Which account it is, as the picker shows it: "HDFC · •• 4321".
                detail: filterAccount == null ? null : accountIdentityLine(filterAccount),
                semanticsLabel: filterAccount == null
                    ? null
                    : [filterAccount.name, ?accountIdentitySpoken(filterAccount)].join(', '),
                semanticsHint: 'Choose which account to show',
                onTap: accounts.isEmpty ? null : () => _pickAccount(accounts),
              ),
              AccountPill(
                icon: filterCategory == null ? LucideIcons.shapes : categoryStyleOf(filterCategory).icon,
                label: filterCategory?.name ?? 'Category',
                semanticsHint: 'Filter by category',
                onTap: () => _openFilters(FilterSection.categories),
              ),
              if (large) dateButton,
            ],
            // The capture log is the phone's own; with no capture there is nothing to list.
            if (canCapture)
              ActivityCapturesPill(
                on: captures,
                onTap: () =>
                    ref.read(activityTabProvider.notifier).set(captures ? ActivityTab.all : ActivityTab.captures),
              ),
          ],
        ),
        if (!captures) ...[
          if (filter.hasSheetFilters)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Wrap(
                spacing: AppSpace.s,
                runSpacing: AppSpace.xs,
                children: [
                  if (filterCategory case final cat?)
                    InputChip(
                      avatar: Icon(categoryStyleOf(cat).icon, size: 18, color: categoryStyleOf(cat).color),
                      label: Text(cat.name),
                      onDeleted: () => _setFilter((f) => f.copyWith(categoryId: () => null)),
                      deleteButtonTooltipMessage: 'Remove ${cat.name} filter',
                    ),
                  if (filter.dateFrom case final from? when filter.dateTo != null)
                    InputChip(
                      avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                      label: Text(presetOf(from, filter.dateTo, ref.watch(zonedNowProvider))?.label ?? describeRange(from, filter.dateTo!)),
                      onDeleted: () => _setFilter((f) => f.copyWith(dateFrom: () => null, dateTo: () => null)),
                      deleteButtonTooltipMessage: 'Remove date filter',
                    ),
                ],
              ),
            ),
          if (_search.text.isEmpty && ref.watch(searchHistoryProvider).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Wrap(
                spacing: AppSpace.s,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final q in ref.watch(searchHistoryProvider))
                    ActionChip(
                      avatar: const Icon(Icons.history_rounded, size: 18),
                      label: Text(q),
                      onPressed: () => _useSearch(q),
                    ),
                  TextButton(
                    onPressed: () => ref.read(searchHistoryProvider.notifier).clear(),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
        ],
        if (captures) ...[if (ref.watch(captureStatusProvider).value case final st?) SkippedSummary(status: st)],
        if (captures)
          switch (ref.watch(outboxLogProvider)) {
            AsyncData(:final value) => CaptureLog(entries: value),
            AsyncError() => ErrorState(
              subject: 'the capture log',
              message: 'The log lives on this phone. Retry, or restart the app if it keeps failing.',
              onRetry: () => ref.read(outboxTickProvider.notifier).bump(),
            ),
            _ => const ActivityRowsSkeleton(),
          }
        else
          ..._feed(context, feed, accountName, categories, t),
      ],
    );
    // The pane shows the loaded copy of the row. When the row is gone (another filter, a delete elsewhere) or the pane is
    // not on screen (a narrow window, the Captures segment) the selection is forgotten, so it cannot come back stale.
    final selected = _selected == null ? null : feed.items.where((x) => x.id == _selected!.id).firstOrNull;
    if (_selected != null && (!wide || (selected == null && !feed.loading))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selected = null);
      });
    }
    if (!wide) return list;
    final insets = MediaQuery.paddingOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        // Fixed beside the scrolling list, under the bar that carries the title.
        Padding(
          padding: EdgeInsets.only(
            top: insets.top + LargeTitleScaffold.barHeight,
            right: AppSpace.gutter + insets.right,
            // The sheet inside adds the bottom inset itself.
            bottom: AppLayout.bottomRoom,
          ),
          child: SizedBox(
            key: const Key('detailPane'),
            width: AppLayout.detailPane,
            child: DecoratedBox(
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.xl)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.xl),
                child: selected == null
                    ? const EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'Pick a transaction',
                        message: 'Its details show here.',
                      )
                    : LedgerDetailSheet(
                        key: ValueKey(selected.id),
                        txn: selected,
                        onClose: () => setState(() => _selected = null),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

}

/// The four kinds of row the ledger can show.
enum _Seg { all, spending, income, transfers }

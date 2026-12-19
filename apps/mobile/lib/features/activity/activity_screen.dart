import 'dart:async';

import 'package:intl/intl.dart';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/categories.dart';
import '../../core/labels.dart' show accountIcon;
import '../../core/category_style.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/motion.dart';
import '../../shared/async_view.dart' show StaleNotice;
import '../../shared/error_text.dart';
import '../../shared/widgets/messages.dart';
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
import 'activity_controls.dart';
import 'activity_header.dart';
import 'activity_info_line.dart';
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
  final _searchFocus = FocusNode();

  /// Search mode: the control row shows the field. Stays on while a query is set, focused or not.
  bool _searching = false;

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
    ref.listenManual<ActivityState>(activityFeedProvider, (prev, next) {
      // Which call failed: the state before the error says (loadMore sets loadingMore, a refresh sets loading).
      final fromMore = next.error != null && (prev?.error == null ? prev?.loadingMore ?? false : _moreFailed);
      if (fromMore != _moreFailed) setState(() => _moreFailed = fromMore);
      _scheduleAnnouncement(prev, next);
    });
    ref.listenManual<ActivityTab>(activityTabProvider, (prev, next) {
      if (prev != next && _transfers) setState(() => _transfers = false);
      // The capture log has no search: leave search mode so Android back is not swallowed by a hidden field.
      if (next == ActivityTab.captures && _searching) _closeSearch();
    });
  }

  @override
  void dispose() {
    _announce?.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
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
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final t = Theme.of(context).textTheme;
    final captures = tab == ActivityTab.captures;

    final wide = windowClassOf(context) == WindowClass.expanded && !captures;
    final toReview = ref.watch(homeProvider).value?.toReview ?? 0;
    final filter = feed.filter;
    final filterCount = _filterCount(filter);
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
        // The header is always one control row and one info row (line + Search and Filters), of fixed heights: only their contents change.
        ActivityControlRow(
          searching: _searching && !captures,
          seg: _segOf(tab),
          onSeg: _pickSeg,
          capturesOn: captures,
          controller: _search,
          focusNode: _searchFocus,
          onQueryChanged: (v) {
            setState(() {});
            _onSearch(v);
          },
          onSubmitted: (q) => ref.read(searchHistoryProvider.notifier).add(q),
          onClear: _clearQuery,
          onClose: _closeSearch,
        ),
        const SizedBox(height: AppSpace.s),
        ActivityInfoRow(
          searching: _searching && !captures,
          capturesOn: captures,
          filterCount: filterCount,
          onSearch: _openSearch,
          onFilters: () => _openFilters(FilterSection.all),
          info: ActivityInfoLine(
          capturesOn: captures,
          searching: _searching,
          query: _search.text,
          feed: feed,
          history: ref.watch(searchHistoryProvider),
          chips: _infoChips(accounts, categories),
          filterCount: filterCount,
          hidden: ref.watch(balanceHiddenProvider),
          restingText: _restingText(tab),
          onCapturesOff: () => ref.read(activityTabProvider.notifier).set(ActivityTab.all),
          onUseHistory: _useSearch,
          onClearHistory: () => ref.read(searchHistoryProvider.notifier).clear(),
          onClearFilters: () => _setFilter(
            (f) => f.copyWith(accountId: () => null, categoryId: () => null, dateFrom: () => null, dateTo: () => null),
          ),
        ),
        ),
        if (captures) const SizedBox(height: AppSpace.s),
        // The skipped line and the log arrive together: while either is still loading the one skeleton stands in,
        // so the line never pops in above rows that are already drawn.
        if (captures)
          switch (ref.watch(outboxLogProvider)) {
            _ when ref.watch(captureStatusProvider).isLoading && !ref.watch(captureStatusProvider).hasValue =>
              const ActivityRowsSkeleton(),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ref.watch(captureStatusProvider).value case final st?) SkippedSummary(status: st),
                CaptureLog(entries: value),
              ],
            ),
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
    // Back closes search mode first. Only the tab on screen answers (the others stay in the tree).
    Widget guard(Widget w) => Router.maybeOf(context) == null ? w : BackButtonListener(
      onBackButtonPressed: () async {
        if (!_searching || !TickerMode.valuesOf(context).enabled) return false;
        _closeSearch();
        return true;
      },
      child: w,
    );
    if (!wide) return guard(list);
    final insets = MediaQuery.paddingOf(context);
    return guard(Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        // Fixed beside the scrolling list, level with the title row (the capsule's top).
        Padding(
          padding: EdgeInsets.only(
            top: insets.top + LargeTitleScaffold.capsuleInset,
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
                        icon: LucideIcons.receiptText,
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
    ));
  }

}

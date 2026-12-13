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
import '../../shared/skeleton.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../shared/window_class.dart';
import '../../theme/tokens.dart';
import '../home/capture_log.dart';
import 'add_transaction_sheet.dart';
import 'filter_sheet.dart';
import 'ledger_detail_sheet.dart';
import 'ledger_row.dart';
import '../../core/dates.dart';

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

  /// "3 results" or "No results", said politely 500 ms after a search's answer lands, never on every keystroke.
  void _scheduleAnnouncement(ActivityState? prev, ActivityState next) {
    final q = next.filter.search;
    final landed = (prev?.loading ?? true) && !next.loading && next.error == null;
    if (q.isEmpty || !landed) return;
    _announce?.cancel();
    _announce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || ref.read(activityFeedProvider).filter.search != q) return;
      final n = next.items.length;
      final text = n == 0
          ? 'No results'
          : (next.hasMore ? 'More than $n results' : (n == 1 ? '1 result' : '$n results'));
      SemanticsService.sendAnnouncement(View.of(context), text, Directionality.of(context));
    });
  }

  /// Retry for the next page. The feed only loads more while it holds no error, so the shown rows are first read
  /// again quietly (that clears the error and keeps the rows), then the next page is asked for.
  Future<void> _retryMore() async {
    setState(() => _retryingMore = true);
    final feed = ref.read(activityFeedProvider.notifier);
    try {
      await feed.refresh(quiet: true);
      await feed.loadMore();
    } finally {
      if (mounted) setState(() => _retryingMore = false);
    }
  }

  @override
  void dispose() {
    _announce?.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _applyTab(ActivityTab tab) {
    if (tab == ActivityTab.captures) return;
    final feed = ref.read(activityFeedProvider);
    final type = _wantedType(tab);
    if (feed.filter.type != type) {
      ref.read(activityFeedProvider.notifier).setFilter(feed.filter.copyWith(type: () => type));
    }
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final feed = ref.read(activityFeedProvider);
      if (feed.filter.search != q) ref.read(activityFeedProvider.notifier).setFilter(feed.filter.copyWith(search: q));
    });
  }

  Future<void> _openFilters(FilterSection section) async {
    final feed = ref.read(activityFeedProvider);
    final next = await showActivityFilterSheet(context, feed.filter, section: section);
    if (next == null || !mounted) return;
    await ref.read(activityFeedProvider.notifier).setFilter(next);
  }

  void _setFilter(ActivityFilter Function(ActivityFilter) f) {
    Haptics.select();
    ref.read(activityFeedProvider.notifier).setFilter(f(ref.read(activityFeedProvider).filter));
  }

  void _useSearch(String q) {
    _search.text = q;
    _search.selection = TextSelection.collapsed(offset: q.length);
    ref.read(searchHistoryProvider.notifier).add(q);
    _onSearch(q);
    FocusScope.of(context).unfocus();
    setState(() {});
  }

  _Seg _segOf(ActivityTab tab) => switch (tab) {
    ActivityTab.income => _Seg.income,
    ActivityTab.expense => _Seg.spending,
    _ => _transfers ? _Seg.transfers : _Seg.all,
  };

  void _pickSeg(_Seg seg) {
    final tab = switch (seg) {
      _Seg.income => ActivityTab.income,
      _Seg.spending => ActivityTab.expense,
      _ => ActivityTab.all,
    };
    final notifier = ref.read(activityTabProvider.notifier);
    if (ref.read(activityTabProvider) != tab) notifier.set(tab);
    // Set after the tab: the tab listener clears the flag on any tab change.
    setState(() => _transfers = seg == _Seg.transfers);
    _applyTab(tab);
  }

  void _clearFilters() {
    Haptics.select();
    _search.clear();
    setState(() {});
    final f = ref.read(activityFeedProvider).filter;
    ref.read(activityFeedProvider.notifier).setFilter(ActivityFilter(type: f.type));
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final feed = ref.read(activityFeedProvider);
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: feed.filter.accountId,
      allowAll: true,
    );
    if (choice == null || choice.id == feed.filter.accountId) return;
    await ref.read(activityFeedProvider.notifier).setFilter(feed.filter.copyWith(accountId: () => choice.id));
  }

  Future<void> _refresh(ActivityTab tab) async {
    if (tab == ActivityTab.captures) {
      ref.read(outboxTickProvider.notifier).bump();
      await ref.read(outboxLogProvider.future).then((_) {}, onError: (_) {});
    } else {
      await ref.read(activityFeedProvider.notifier).refresh();
    }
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
    final dateButton = _RoundFilterButton(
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
          _ReviewNudge(count: toReview, onTap: () => context.push('/review')),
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
              _CapturesPill(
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
            _ => const _RowsSkeleton(),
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

  /// A row was tapped: details beside the list on a wide window, a sheet over it otherwise.
  void _open(BuildContext context, LedgerTransaction txn, {required bool wide}) {
    if (wide) {
      setState(() => _selected = txn);
    } else {
      showLedgerDetail(context, txn);
    }
  }

  /// The day's net, from the rows loaded for that day (transfers net out).
  static String? _dayTotal(List<LedgerTransaction> items) {
    var net = 0;
    for (final t in items) {
      if (t.type == 'income') net += t.amount;
      if (t.type == 'expense') net -= t.amount;
    }
    if (net == 0) return null;
    return formatSignedPaise(net.abs(), isCredit: net > 0);
  }

  List<Widget> _feed(
    BuildContext context,
    ActivityState feed,
    Map<String, String> accountName,
    List<Category> categories,
    TextTheme t,
  ) {
    if (feed.loading && feed.items.isEmpty) return const [_RowsSkeleton()];
    if (feed.error != null && feed.items.isEmpty) {
      return [
        ErrorState(
          error: feed.error,
          subject: 'your transactions',
          onRetry: () => ref.read(activityFeedProvider.notifier).refresh(),
        ),
      ];
    }
    if (feed.items.isEmpty) {
      final f = feed.filter;
      final filtered = f.accountId != null || f.hasSheetFilters;
      if (f.search.isNotEmpty) {
        return [
          EmptyState(
            icon: LucideIcons.searchX,
            title: "No results for '${f.search}'",
            message: filtered
                ? 'Nothing matches this search with these filters on. Clear them, or try a merchant, an amount like 499, or a note.'
                : 'Try a merchant, an amount like 499, or a word from the note.',
            action: OutlinedButton(
              onPressed: _clearFilters,
              child: Text(filtered ? 'Clear filters' : 'Clear search'),
            ),
          ),
        ];
      }
      if (filtered) {
        return [
          EmptyState(
            icon: LucideIcons.searchX,
            title: 'No matches',
            message: 'Nothing fits this search and these filters.',
            action: OutlinedButton(onPressed: _clearFilters, child: const Text('Clear filters')),
          ),
        ];
      }
      final (title, kind) = switch (f.type) {
        'expense' => ('No spending yet', 'expense'),
        'income' => ('No income yet', 'income'),
        'transfer' => ('No transfers yet', 'transfer'),
        _ => ('No transactions yet', 'expense'),
      };
      return [
        EmptyState(
          icon: LucideIcons.notebookPen,
          title: title,
          message: 'Write one in with New entry. Bank messages this phone captures land here too.',
          action: FilledButton.icon(
            onPressed: () => addTransactionFlow(context, kind: kind),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('New entry'),
          ),
        ),
      ];
    }
    return [
      // A refresh failed with rows on screen: they stay, with the reason and Retry above them.
      if (feed.error != null && !_moreFailed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.m),
          child: StaleNotice(error: feed.error, onRetry: () => ref.read(activityFeedProvider.notifier).refresh()),
        ),
      // A malformed date never breaks the list: the row falls back to the day it happened on the phone.
      for (final (n, d) in groupByDay(feed.items, (x) => DateTime.tryParse(x.localDate) ?? x.date, now: ref.watch(zonedNowProvider)).indexed)
        Entrance(
          key: ValueKey('day-${d.label}'),
          index: n,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DayHeader(d.label, trailing: _dayTotal(d.items)),
              GroupedSection(
                dividerIndent: LedgerRow.dividerIndent,
                children: [
                  for (final txn in d.items)
                    LedgerRow(
                      key: ValueKey(txn.id),
                      txn: txn,
                      category: categoryById(categories, txn.categoryId),
                      accountName: feed.filter.accountId == null || txn.type == 'transfer'
                          ? accountName[txn.accountId]
                          : null,
                      transferToName: txn.toAccountId == null ? null : accountName[txn.toAccountId],
                      highlight: feed.filter.search,
                      onTap: () => _open(context, txn, wide: windowClassOf(context) == WindowClass.expanded),
                    ),
                ],
              ),
            ],
          ),
        ),
      if (feed.loadingMore || _retryingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpace.l),
          child: Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Loading more'),
            ),
          ),
        )
      else if (feed.error != null && _moreFailed)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.m),
          child: InlineMessage(
            key: const Key('loadMoreError'),
            icon: errorCauseOf(feed.error) == ErrorCause.offline ? Icons.cloud_off_outlined : Icons.sync_problem_rounded,
            message: "Couldn't load more transactions. ${errorText(feed.error)}",
            action: TextButton(onPressed: _retryMore, child: const Text('Retry')),
          ),
        )
      else if (!feed.hasMore && feed.items.length > 8)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.l),
          child: Text('That’s everything', textAlign: TextAlign.center, style: t.bodySmall),
        ),
    ];
  }
}

/// The four kinds of row the ledger can show.
enum _Seg { all, spending, income, transfers }

/// "3 payments to review": a quiet card at the top of the list that opens Review over the tabs. The count is a
/// warm accent token so it reads at a glance without shouting.
class _ReviewNudge extends StatelessWidget {
  const _ReviewNudge({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final label = count == 1 ? '1 payment to review' : '$count payments to review';
    return Semantics(
      button: true,
      label: label,
      hint: 'Opens Review',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptics.select();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.m, AppSpace.m, AppSpace.m, AppSpace.m),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.hero.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Pop(
                      value: count,
                      child: Text(
                        '$count',
                        style: moneyStyle(context, size: 15, weight: FontWeight.w800, color: c.link),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: t.titleSmall),
                        Text('Check them before they count', style: t.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The round date button beside the filter pills; an accent ring and dot while a date range is on.
class _RoundFilterButton extends StatelessWidget {
  const _RoundFilterButton({required this.icon, required this.tooltip, required this.on, required this.onTap});
  final IconData icon;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: on,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              onTap();
            },
            child: SizedBox.square(
              dimension: AppSizes.tapTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? c.hero.withValues(alpha: 0.18) : Color.alphaBlend(c.card2, c.bg),
                    border: Border.all(color: on ? c.hero : Colors.transparent, width: 1.5),
                  ),
                  child: Icon(icon, size: 17, color: on ? c.link : c.ink2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches the list to this phone's capture log and back. On, it reads as a pressed key with a close mark.
class _CapturesPill extends StatelessWidget {
  const _CapturesPill({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: on,
      label: 'Captures',
      hint: on ? 'Back to transactions' : "Show this phone's capture log",
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.fromLTRB(AppSpace.m, 6, AppSpace.m, 6),
            decoration: BoxDecoration(
              color: on ? c.ink : Color.alphaBlend(c.card2, c.bg),
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Captures',
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(color: on ? c.bg : c.ink, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
                if (on) ...[const SizedBox(width: AppSpace.xs), Icon(LucideIcons.x, size: 16, color: c.bg)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Loading placeholder shaped like a day header plus a grouped card.
class _RowsSkeleton extends StatelessWidget {
  const _RowsSkeleton();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.l),
    child: SkeletonRegion(
      label: 'Loading transactions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The day header, then its rows.
          SkeletonText(style: Theme.of(context).textTheme.titleSmall, widths: const [0.25]),
          const SizedBox(height: AppSpace.s),
          const SkeletonListRow(count: 4),
        ],
      ),
    ),
  );
}

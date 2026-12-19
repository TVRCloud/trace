// ignore_for_file: invalid_use_of_protected_member
// Part of _ActivityScreenState: methods on the State, split out to keep files short.
part of 'activity_screen.dart';

extension _ActivityScreenActions on _ActivityScreenState {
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

  ActivitySeg _segOf(ActivityTab tab) => switch (tab) {
    ActivityTab.income => ActivitySeg.income,
    ActivityTab.expense => ActivitySeg.spending,
    _ => _transfers ? ActivitySeg.transfers : ActivitySeg.all,
  };

  void _pickSeg(ActivitySeg seg) {
    final tab = switch (seg) {
      ActivitySeg.income => ActivityTab.income,
      ActivitySeg.spending => ActivityTab.expense,
      _ => ActivityTab.all,
    };
    final notifier = ref.read(activityTabProvider.notifier);
    if (ref.read(activityTabProvider) != tab) notifier.set(tab);
    // Set after the tab: the tab listener clears the flag on any tab change.
    setState(() => _transfers = seg == ActivitySeg.transfers);
    _applyTab(tab);
  }

  void _clearFilters() {
    Haptics.select();
    _search.clear();
    setState(() {});
    final f = ref.read(activityFeedProvider).filter;
    ref.read(activityFeedProvider.notifier).setFilter(ActivityFilter(type: f.type));
  }

  void _openSearch() {
    Haptics.select();
    setState(() => _searching = true);
  }

  /// Applies a query at once (no debounce): closing and clearing must not wait.
  void _applySearch(String q) {
    _debounce?.cancel();
    final feed = ref.read(activityFeedProvider);
    if (feed.filter.search != q) ref.read(activityFeedProvider.notifier).setFilter(feed.filter.copyWith(search: q));
  }

  void _clearQuery() {
    Haptics.select();
    _search.clear();
    _applySearch('');
    setState(() {});
  }

  /// Back arrow and system back: clears the query, drops focus, returns to the resting row.
  void _closeSearch() {
    _search.clear();
    _applySearch('');
    _searchFocus.unfocus();
    setState(() => _searching = false);
  }

  /// Account, category and date filters (the ones the Filters sheet sets).
  int _filterCount(ActivityFilter f) =>
      (f.accountId != null ? 1 : 0) + (f.categoryId != null ? 1 : 0) + (f.dateFrom != null && f.dateTo != null ? 1 : 0);

  /// One removable chip per filter on, for the info line.
  List<ActivityInfoChip> _infoChips(List<Account> accounts, List<Category> categories) {
    final f = ref.read(activityFeedProvider).filter;
    final account = accounts.where((a) => a.id == f.accountId).firstOrNull;
    final category = categoryById(categories, f.categoryId);
    final from = f.dateFrom;
    final to = f.dateTo;
    return [
      if (f.accountId != null)
        ActivityInfoChip(
          label: account?.name ?? 'Account',
          icon: account == null ? LucideIcons.wallet : accountIcon(account.type),
          removeLabel: 'Remove ${account?.name ?? 'account'} filter',
          onRemove: () => _setFilter((f) => f.copyWith(accountId: () => null)),
        ),
      if (category != null)
        ActivityInfoChip(
          label: category.name,
          icon: categoryStyleOf(category).icon,
          removeLabel: 'Remove ${category.name} filter',
          onRemove: () => _setFilter((f) => f.copyWith(categoryId: () => null)),
        ),
      if (from != null && to != null)
        ActivityInfoChip(
          label: presetOf(from, to, ref.read(zonedNowProvider))?.label ?? describeRange(from, to, now: ref.read(zonedNowProvider)),
          icon: LucideIcons.calendarDays,
          removeLabel: 'Remove date filter',
          onRemove: () => _setFilter((f) => f.copyWith(dateFrom: () => null, dateTo: () => null)),
        ),
    ];
  }

  /// The info line at rest: the month so far with a real figure from the overview, masked by Hide balance.
  String _restingText(ActivityTab tab) {
    final month = DateFormat('MMMM').format(ref.watch(zonedNowProvider));
    final m = ref.watch(homeProvider).value?.overview.month;
    final hidden = ref.watch(balanceHiddenProvider);
    String money(int paise) => hidden ? hiddenMoney() : formatRupees(paise);
    if (m == null) return '$month so far';
    if (_transfers) return 'Latest first';
    // At large text the figure goes first so the ellipsis never cuts it.
    final large = activityLargeTextOf(context);
    final (figure, word) = tab == ActivityTab.income ? (money(m.income), 'in') : (money(m.spent), 'spent');
    return large ? '$figure $word · $month' : '$month so far · $figure $word';
  }

  Future<void> _refresh(ActivityTab tab) async {
    if (tab == ActivityTab.captures) {
      ref.read(outboxTickProvider.notifier).bump();
      await ref.read(outboxLogProvider.future).then((_) {}, onError: (_) {});
    } else {
      await ref.read(activityFeedProvider.notifier).refresh();
    }
  }
}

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
}

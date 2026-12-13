// ignore_for_file: invalid_use_of_protected_member
// Part of _ActivityScreenState: methods on the State, split out to keep files short.
part of 'activity_screen.dart';

extension _ActivityScreenFeed on _ActivityScreenState {
  /// A row was tapped: details beside the list on a wide window, a sheet over it otherwise.
  void _open(BuildContext context, LedgerTransaction txn, {required bool wide}) {
    if (wide) {
      setState(() => _selected = txn);
    } else {
      showLedgerDetail(context, txn);
    }
  }



  List<Widget> _feed(
    BuildContext context,
    ActivityState feed,
    Map<String, String> accountName,
    List<Category> categories,
    TextTheme t,
  ) {
    if (feed.loading && feed.items.isEmpty) return const [ActivityRowsSkeleton()];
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

/// The day's net, from the rows loaded for that day (transfers net out).
String? _dayTotal(List<LedgerTransaction> items) {
  var net = 0;
  for (final t in items) {
    if (t.type == 'income') net += t.amount;
    if (t.type == 'expense') net -= t.amount;
  }
  if (net == 0) return null;
  return formatSignedPaise(net.abs(), isCredit: net > 0);
}

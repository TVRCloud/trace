import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/budgets_api.dart';
import '../../core/api/models.dart';
import '../../core/budgets.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import 'ask_parser.dart';

/// One line under the figure: a category (or a day) and what it came to.
class AskRow {
  const AskRow(this.label, this.amount);
  final String label;
  final int amount;
}

/// What Munshi says back. Figures are paise.
class AskAnswer {
  const AskAnswer({
    required this.query,
    required this.title,
    required this.figure,
    required this.sentence,
    this.rows = const [],
    this.capped = false,
    this.empty = false,
    this.filter,
    this.headline,
    this.bars = true,
  });

  final AskQuery query;

  /// "Spent this week".
  final String title;

  /// The one number, in paise (a count for [AskMetric.count]).
  final int figure;

  /// One plain sentence: the change on the window before, or the state.
  final String sentence;
  final List<AskRow> rows;

  /// The window had more rows than were read; the figure is "at least".
  final bool capped;
  final bool empty;

  /// What "Show transactions" opens Activity with. Null for balance and
  /// budgets.
  final ActivityFilter? filter;

  /// Words in the big spot instead of a figure ("No", "3 over"): for a yes or no answer and a list.
  final String? headline;

  /// Rows are drawn with a bar under each (category totals); off for a plain list.
  final bool bars;

  bool get isCount => query.metric == AskMetric.count;
}

/// Pages of 100 read per window; the same bound Analytics uses for merchants.
const askPages = 5;

class _Sum {
  const _Sum(this.total, this.count, this.byCategory, this.capped, [this.rows = const []]);
  final List<LedgerTransaction> rows;
  final int total;
  final int count;
  final Map<String, int> byCategory;
  final bool capped;
}

Future<_Sum> _sum(
  TransactionFetcher fetch, {
  required String type,
  required DateTime from,
  required DateTime to,
  String? category,
  String? merchant,
  int pages = askPages,
}) async {
  var total = 0;
  var seen = 0;
  var count = 0;
  final byCategory = <String, int>{};
  final all = <LedgerTransaction>[];
  var capped = false;
  for (var page = 0; page < pages; page++) {
    final p = await fetch(
      skip: page * 100,
      limit: 100,
      type: type,
      search: merchant,
      category: category,
      dateFrom: from,
      dateTo: to,
    );
    all.addAll(p.data);
    for (final r in p.data) {
      total += r.amount;
      byCategory[r.category] = (byCategory[r.category] ?? 0) + r.amount;
    }
    seen += p.data.length;
    count = p.total;
    if (p.data.length < 100 || seen >= p.total) break;
    if (page == pages - 1) capped = p.total > seen;
  }
  return _Sum(total, count, byCategory, capped, all);
}

String _subject(AskQuery q) {
  if (q.category != null) return ' on ${categoryLabel(q.category!).toLowerCase()}';
  if (q.merchant != null) return ' at ${_title(q.merchant!)}';
  return '';
}

String _title(String s) => s.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

String _change(int now, int before, String against) {
  if (before == 0) return 'Nothing in $against to compare with.';
  final d = now - before;
  if (d == 0) return 'No change from $against.';
  final amount = formatPaise(d.abs());
  final more = d > 0;
  return '$amount ${more ? 'more' : 'less'} than $against.';
}

/// Works out the answer to [q] from the person's own data. [fetch] reads the
/// ledger, [accounts] and [budgets] are what the app already holds.
Future<AskAnswer> answerAsk(
  AskQuery q, {
  required TransactionFetcher fetch,
  required Future<List<Account>> Function() accounts,
  required Future<List<Budget>> Function(DateTime month) budgets,
  required DateTime now,
}) async {
  switch (q.metric) {
    case AskMetric.balance:
      final list = await accounts();
      // A card's balance is what is owed, not what the person has.
      final have = list.where((a) => a.type != 'credit_card' && a.type != 'credit').fold<int>(0, (s, a) => s + a.balance);
      return AskAnswer(
        query: q,
        title: 'Across your accounts',
        figure: have,
        sentence: list.length == 1 ? 'In ${list.first.name}.' : 'Across ${list.length} accounts, cards left out.',
      );

    case AskMetric.budgetLeft:
      final month = DateTime(now.year, now.month);
      final all = (await budgets(month)).where((b) => b.isActive).toList();
      final pick = q.category == null
          ? all
          : all.where((b) => b.category.toLowerCase() == q.category!.toLowerCase()).toList();
      if (pick.isEmpty) {
        return AskAnswer(
          query: q,
          title: 'Left to spend',
          figure: 0,
          sentence: q.category == null
              ? 'You have no budgets this month.'
              : 'You have no ${categoryLabel(q.category!).toLowerCase()} budget this month.',
          empty: true,
        );
      }
      final left = pick.fold<int>(0, (s, b) => s + b.left);
      final over = left < 0;
      return AskAnswer(
        query: q,
        title: q.category == null ? 'Left in your budgets' : 'Left in ${categoryLabel(q.category!).toLowerCase()}',
        figure: left.abs(),
        sentence: over ? 'Over by ${formatPaise(left.abs())} this month.' : 'Still free this month.',
        rows: [for (final b in pick.take(3)) AskRow(categoryLabel(b.category), b.left)],
      );

    case AskMetric.overBudget:
      final month = DateTime(now.year, now.month);
      final all = (await budgets(month)).where((b) => b.isActive).toList();
      if (all.isEmpty) {
        return AskAnswer(
          query: q,
          title: 'Budgets',
          figure: 0,
          headline: 'No budgets',
          sentence: 'You have no budgets this month.',
          empty: true,
        );
      }
      final over = all.where((b) => b.left < 0).toList()..sort((a, b) => a.left.compareTo(b.left));
      if (over.isEmpty) {
        return AskAnswer(
          query: q,
          title: 'Budgets this month',
          figure: 0,
          headline: 'No',
          sentence: 'Every budget is within its limit.',
        );
      }
      return AskAnswer(
        query: q,
        title: 'Budgets this month',
        figure: over.fold<int>(0, (s, b) => s + b.left.abs()),
        headline: over.length == 1 ? 'One is over' : '${over.length} are over',
        sentence: 'Over by ${formatPaise(over.fold<int>(0, (s, b) => s + b.left.abs()))} in all.',
        rows: [for (final b in over.take(3)) AskRow(categoryLabel(b.category), b.left.abs())],
        bars: false,
      );

    case AskMetric.recent:
      final p = await fetch(skip: 0, limit: q.take, category: q.category, search: q.merchant);
      final d = DateFormat('d MMM');
      return AskAnswer(
        query: q,
        title: 'Your latest transactions',
        figure: p.data.length,
        headline: p.data.isEmpty ? 'None yet' : 'Last ${p.data.length}',
        sentence: p.data.isEmpty ? 'No transactions found.' : 'Newest first.',
        rows: [
          for (final r in p.data)
            AskRow(
              '${r.description.trim().isEmpty ? categoryLabel(r.category) : r.description.trim()} · ${d.format(r.date)}',
              r.type == 'income' ? r.amount : -r.amount,
            ),
        ],
        bars: false,
        empty: p.data.isEmpty,
        filter: const ActivityFilter(),
      );

    case AskMetric.biggest:
      final r = q.range;
      final cur = await _sum(fetch, type: 'expense', from: r.from, to: r.to, category: q.category, merchant: q.merchant);
      if (cur.rows.isEmpty) {
        return AskAnswer(
          query: q,
          title: 'Biggest expense ${r.label}',
          figure: 0,
          sentence: 'No transactions found.',
          empty: true,
        );
      }
      final sorted = [...cur.rows]..sort((a, b) => b.amount.compareTo(a.amount));
      final top = sorted.first;
      final d = DateFormat('d MMM');
      String name(LedgerTransaction t) => t.description.trim().isEmpty ? categoryLabel(t.category) : t.description.trim();
      return AskAnswer(
        query: q,
        title: 'Biggest expense ${r.label}',
        figure: top.amount,
        sentence: '${name(top)} on ${d.format(top.date)}.',
        rows: [for (final t in sorted.skip(1).take(2)) AskRow('${name(t)} · ${d.format(t.date)}', t.amount)],
        bars: false,
        capped: cur.capped,
        filter: ActivityFilter(
          type: 'expense',
          category: q.category,
          search: q.merchant ?? '',
          dateFrom: r.from,
          dateTo: r.to,
        ),
      );

    case AskMetric.saved:
      final r = q.range;
      final both = await Future.wait([
        _sum(fetch, type: 'income', from: r.from, to: r.to, pages: 2),
        _sum(fetch, type: 'expense', from: r.from, to: r.to),
      ]);
      final earned = both[0].total;
      final spent = both[1].total;
      final kept = earned - spent;
      return AskAnswer(
        query: q,
        title: kept >= 0 ? 'Saved ${r.label}' : 'Spent more than earned ${r.label}',
        figure: kept.abs(),
        sentence: kept >= 0
            ? 'Earned ${formatPaise(earned)}, spent ${formatPaise(spent)}.'
            : 'Earned ${formatPaise(earned)}, spent ${formatPaise(spent)}.',
        capped: both[0].capped || both[1].capped,
        empty: earned == 0 && spent == 0,
      );

    case AskMetric.spend || AskMetric.income || AskMetric.count:
      final type = q.metric == AskMetric.income ? 'income' : 'expense';
      final r = q.range;
      final isCount = q.metric == AskMetric.count;
      // A count only needs the server's total, and has nothing to compare.
      final pages = isCount ? 1 : askPages;
      final both = await Future.wait([
        _sum(fetch, type: type, from: r.from, to: r.to, category: q.category, merchant: q.merchant, pages: pages),
        if (!isCount)
          _sum(fetch, type: type, from: r.previousFrom, to: r.previousTo, category: q.category, merchant: q.merchant),
      ]);
      final cur = both[0];
      final prev = both.length > 1 ? both[1] : const _Sum(0, 0, {}, false);
      final verb = switch (q.metric) {
        AskMetric.income => 'Earned',
        AskMetric.count => 'Transactions',
        _ => 'Spent',
      };
      final rows = cur.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final filter = ActivityFilter(
        type: type,
        category: q.category,
        search: q.merchant ?? '',
        dateFrom: r.from,
        dateTo: r.to,
      );
      final figure = q.metric == AskMetric.count ? cur.count : cur.total;
      return AskAnswer(
        query: q,
        title: '$verb${_subject(q)} ${r.label}',
        figure: figure,
        sentence: cur.count == 0
            ? 'No transactions found.'
            : q.metric == AskMetric.count
                ? '${cur.count == 1 ? 'One' : cur.count} ${type == 'income' ? 'credits' : 'expenses'} ${r.label}.'
                : _change(cur.total, prev.total, r.previousLabel),
        rows: q.category == null && q.merchant == null && q.metric != AskMetric.count
            ? [for (final e in rows.take(3)) AskRow(categoryLabel(e.key), e.value)]
            : const [],
        capped: cur.capped && !isCount,
        empty: cur.count == 0,
        filter: filter,
      );
  }
}

/// The answer to the question being asked. Munshi's popover reads this.
final askAnswerProvider = FutureProvider.autoDispose.family<AskAnswer, AskQuery>((ref, q) {
  final api = ref.read(budgetsApiProvider);
  return answerAsk(
    q,
    fetch: ref.read(transactionFetcherProvider),
    accounts: () => ref.read(accountsProvider.future),
    budgets: (m) => api.list(year: m.year, month: m.month),
    now: DateTime.now(),
  );
});

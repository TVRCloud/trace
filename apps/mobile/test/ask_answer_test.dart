import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/munshi/ask_answer.dart';
import 'package:trace_money/features/munshi/ask_parser.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _t(int amount, String category, DateTime d, {String type = 'expense'}) =>
    LedgerTransaction(id: '$amount$category${d.day}', account: 'a', type: type, amount: amount, category: category, date: d);

void main() {
  final now = DateTime(2025, 11, 5, 12);

  TransactionFetcher ledger(List<LedgerTransaction> all) => ({
    required skip,
    required limit,
    type,
    accountId,
    search,
    category,
    dateFrom,
    dateTo,
  }) async {
    final rows = all
        .where((r) => type == null || r.type == type)
        .where((r) => category == null || r.category == category)
        .where((r) => search == null || search.isEmpty || r.description.contains(search))
        .where((r) => dateFrom == null || !r.date.isBefore(dateFrom))
        .where((r) => dateTo == null || r.date.isBefore(dateTo.add(const Duration(days: 1))))
        .toList();
    return TransactionPage(data: rows.skip(skip).take(limit).toList(), total: rows.length, skip: skip, limit: limit);
  };

  Future<AskAnswer> run(String q, List<LedgerTransaction> rows, {List<Budget> budgets = const [], List<Account> accounts = const []}) {
    final query = parseAsk(q, now, categories: const ['food', 'travel'])!;
    return answerAsk(
      query,
      fetch: ledger(rows),
      accounts: () async => accounts,
      budgets: (_) async => budgets,
      now: now,
    );
  }

  final rows = [
    _t(150000, 'food', DateTime(2025, 11, 3, 9)),
    _t(90000, 'travel', DateTime(2025, 11, 4, 9)),
    _t(40000, 'food', DateTime(2025, 11, 5, 9)),
    _t(100000, 'food', DateTime(2025, 10, 27, 9)),
    _t(120000, 'travel', DateTime(2025, 10, 28, 9)),
    _t(5000000, 'salary', DateTime(2025, 11, 1), type: 'income'),
  ];

  test('spend this week sums, ranks categories and compares', () async {
    final a = await run('what did I spend this week', rows);
    expect(a.title, 'Spent this week');
    expect(a.figure, 280000);
    expect(a.rows.first.label, 'Food');
    expect(a.rows.first.amount, 190000);
    // Same three days last week came to 220000.
    expect(a.sentence, '₹600.00 more than the same days last week.');
    expect(a.filter!.type, 'expense');
    expect(a.filter!.dateFrom, DateTime(2025, 11, 3));
  });

  test('a category narrows the figure and drops the rows', () async {
    final a = await run('how much on food this week', rows);
    expect(a.figure, 190000);
    expect(a.rows, isEmpty);
    expect(a.title, 'Spent on food this week');
    expect(a.filter!.category, 'food');
  });

  test('income', () async {
    final a = await run('income this month', rows);
    expect(a.title, 'Earned this month');
    expect(a.figure, 5000000);
  });

  test('count', () async {
    final a = await run('how many transactions this week', rows);
    expect(a.isCount, isTrue);
    expect(a.figure, 3);
  });

  test('a count reads one page and never says at least', () async {
    var calls = 0;
    final many = [for (var i = 0; i < 520; i++) _t(100, 'food', DateTime(2025, 11, 4, 8))];
    final inner = ledger(many);
    Future<TransactionPage> counting({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) {
      calls++;
      return inner(skip: skip, limit: limit, type: type, search: search, category: category, dateFrom: dateFrom, dateTo: dateTo);
    }

    final q = parseAsk('how many transactions yesterday', now, categories: const ['food'])!;
    final a = await answerAsk(q, fetch: counting, accounts: () async => [], budgets: (_) async => [], now: now);
    expect(a.figure, 520);
    expect(a.capped, isFalse);
    expect(calls, 1);
  });

  test('biggest expense', () async {
    final a = await run('what was my biggest expense this week', rows);
    expect(a.figure, 150000);
    expect(a.title, 'Biggest expense this week');
    expect(a.rows.length, 2);
    expect(a.rows.first.amount, 90000);
    expect(a.bars, isFalse);
  });

  test('last N transactions, newest first, signed', () async {
    final a = await run('show my last 2 transactions', rows);
    expect(a.rows.length, 2);
    expect(a.headline, 'Last 2');
    expect(a.bars, isFalse);
  });

  test('saved: earned less spent', () async {
    final a = await run('how much did I save this month', rows);
    expect(a.figure, 5000000 - 280000);
    expect(a.title, 'Saved this month');
  });

  test('over budget: yes with the ones, or no', () async {
    Budget b(String c, int limit, int spent) => Budget(
      id: c, category: c, month: 11, year: 2025, limitAmount: limit, alertAt: 80, rollover: false, isActive: true, spent: spent, effectiveLimit: limit,
    );
    final yes = await run('am I over budget', rows, budgets: [b('food', 100000, 150000), b('travel', 500000, 1)]);
    expect(yes.headline, 'One is over');
    expect(yes.rows.single.amount, 50000);
    final no = await run('am I over budget', rows, budgets: [b('food', 500000, 1)]);
    expect(no.headline, 'No');
  });

  test('an empty window says so', () async {
    final a = await run('what did I spend on Saturday', rows);
    expect(a.empty, isTrue);
    expect(a.sentence, 'No transactions found.');
  });

  test('a window over the page bound says at least', () async {
    final many = [for (var i = 0; i < 520; i++) _t(100, 'food', DateTime(2025, 11, 4, 8))];
    final a = await run('spent yesterday', many);
    expect(a.capped, isTrue);
  });

  test('budget left, and over', () async {
    Budget b(String c, int limit, int spent) => Budget(
      id: c, category: c, month: 11, year: 2025, limitAmount: limit, alertAt: 80, rollover: false, isActive: true, spent: spent, effectiveLimit: limit,
    );
    final a = await run('how much is left in my food budget', rows, budgets: [b('food', 500000, 200000)]);
    expect(a.figure, 300000);
    expect(a.sentence, 'Still free this month.');
    final o = await run('how much is left in my food budget', rows, budgets: [b('food', 100000, 150000)]);
    expect(o.figure, 50000);
    expect(o.sentence, startsWith('Over by'));
    final none = await run('budget left for travel', rows, budgets: [b('food', 1, 0)]);
    expect(none.empty, isTrue);
  });

  test('balance leaves cards out', () async {
    const accs = [
      Account(id: '1', name: 'HDFC', type: 'savings', balance: 100000),
      Account(id: '2', name: 'Card', type: 'credit_card', balance: -50000),
    ];
    final a = await run("what's my balance", rows, accounts: accs);
    expect(a.figure, 100000);
  });
}

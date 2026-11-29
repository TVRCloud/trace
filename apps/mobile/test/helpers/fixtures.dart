// Shapes copied from the backend serializers in src/lib/reconcile/inbox.ts.
import 'package:trace_money/core/api/models.dart';

/// A captured message as `GET /api/review` shows it (a `Capture` of packages/shared/src/captures.ts).
Map<String, dynamic> captureJson({
  String id = 'cap1',
  String channel = 'sms',
  int? amount = 25000,
  String? type = 'expense',
  String? merchant = 'swiggy',
  String? reason,
  String? last4 = '1234',
  String? accountId,
  String? transactionId,
}) => {
  'id': id,
  'channel': channel,
  'sender': channel == 'notification' ? 'HDFC Bank' : 'VM-HDFCBK',
  'packageName': channel == 'notification' ? 'com.snapwork.hdfc' : null,
  'receivedAt': 1790404440000,
  'localDate': '2026-09-26',
  'type': type,
  'amount': amount,
  'currency': 'INR',
  'last4': last4,
  'merchant': merchant,
  'bankName': 'HDFC',
  'reason': reason,
  'accountId': accountId,
  'transactionId': transactionId,
};

/// A captured payment waiting in Review: a transaction plus its capture (`ReviewItem`).
Map<String, dynamic> txnJson({
  String id = 'tx1',
  String source = 'sms',
  int amount = 25000,
  String type = 'expense',
  String? payee = 'Swiggy',
  String accountId = 'acc1',
  String? categoryId = 'cat-food',
}) => {
  'id': id,
  'type': type,
  'amount': amount,
  'accountId': accountId,
  'toAccountId': null,
  'categoryId': categoryId,
  'occurredAt': 1790404440000,
  'localDate': '2026-09-26',
  'payee': payee,
  'note': null,
  'source': source,
  'reviewStatus': 'unreviewed',
  'createdAt': 1790404441000,
  'updatedAt': 1790404441000,
  'capture': captureJson(
    id: 'cap-$id',
    channel: source == 'notification' ? 'notification' : 'sms',
    transactionId: id,
  ),
};

/// `GET /api/review`.
Map<String, dynamic> inboxJson() => {
  'needsReview': [
    txnJson(id: 'txN', source: 'notification', payee: 'Swiggy'),
    txnJson(id: 'txS'),
  ],
  'couldntMatch': [
    captureJson(id: 'q1', reason: 'no_matching_account', last4: '9876'),
    captureJson(
      id: 'q2',
      channel: 'notification',
      reason: 'low_confidence',
      amount: 26000,
      type: 'income',
    ),
    captureJson(id: 'q3', reason: 'card_payment', merchant: null),
  ],
};

/// `GET /api/categories`.
Map<String, dynamic> categoriesJson() => {
  'categories': [
    for (final (i, c) in const [
      ('cat-food', 'expense', 'Food'),
      ('cat-groceries', 'expense', 'Groceries'),
      ('cat-rent', 'expense', 'Rent'),
      ('cat-salary', 'income', 'Salary'),
    ].indexed)
      {
        'id': c.$1,
        'kind': c.$2,
        'name': c.$3,
        'icon': 'tag',
        'color': 'graphite',
        'sortOrder': i,
        'archivedAt': null,
      },
  ],
};

/// `GET /api/accounts`.
Map<String, dynamic> accountsApiJson() => {
  'accounts': [
    {
      'id': 'acc1',
      'name': 'HDFC Savings',
      'type': 'bank',
      'openingBalance': 0,
      'balance': 12345600,
      'archivedAt': null,
    },
    {
      'id': 'acc2',
      'name': 'ICICI Credit Card',
      'type': 'credit_card',
      'openingBalance': 0,
      'balance': -450000,
      'archivedAt': null,
    },
  ],
};

/// `GET /api/overview`: week and month are relative to today, so the bars always have a today.
Map<String, dynamic> overviewJson({
  int reviewCount = 5,
  int monthSpent = 2345050,
}) {
  String ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final monday = today.subtract(
    Duration(days: today.weekday - DateTime.monday),
  );
  return {
    'today': ymd(today),
    'week': {
      'from': ymd(monday),
      'spent': 40000,
      'income': 0,
      'previousSpent': 90000,
      'days': [
        for (var i = 0; i < 7; i++)
          {
            'date': ymd(monday.add(Duration(days: i))),
            'spent': i == today.weekday - 1 ? 40000 : 0,
            'future': monday.add(Duration(days: i)).isAfter(today),
          },
      ],
    },
    'month': {
      'from': ymd(DateTime(today.year, today.month)),
      'spent': monthSpent,
      'income': 8000000,
      'previousSpent': 1000000,
      'usualDay': monthSpent ~/ today.day,
      'days': [
        for (var d = 1; d <= today.day; d++)
          {
            'date': ymd(DateTime(today.year, today.month, d)),
            'spent': d == today.day ? 40000 : 0,
            'future': false,
          },
      ],
    },
    'byCategory': [
      {'categoryId': 'cat-rent', 'spent': 1500000},
      {'categoryId': 'cat-food', 'spent': 845050},
    ],
    'recent': [
      for (final (i, t) in const [
        ('l1', 'income', 571020, 'Eva Novak'),
        ('l2', 'expense', 12455, 'Multiplex'),
        ('l3', 'expense', 32896, 'Nike Store'),
      ].indexed)
        {
          'id': t.$1,
          'type': t.$2,
          'amount': t.$3,
          'accountId': 'acc1',
          'toAccountId': null,
          'categoryId': t.$2 == 'income' ? 'cat-salary' : 'cat-food',
          'occurredAt': now
              .subtract(Duration(minutes: 5 + i * 60))
              .millisecondsSinceEpoch,
          'localDate': ymd(today),
          'payee': t.$4,
          'note': null,
          'source': 'manual',
          'reviewStatus': null,
          'createdAt': 0,
          'updatedAt': 0,
        },
    ],
    'budgets': {'count': 2, 'limit': 5000000, 'spent': 1200000},
    'reviewCount': reviewCount,
  };
}

final accountsFixture = [
  const Account(
    id: 'acc1',
    name: 'HDFC Savings',
    type: 'bank',
    balance: 12345600,
  ),
  const Account(
    id: 'acc2',
    name: 'ICICI Credit Card',
    type: 'credit_card',
    balance: -450000,
  ),
];

/// The categories of [categoriesJson] as models.
final categoriesFixture = [
  for (final c in categoriesJson()['categories'] as List)
    Category.fromJson(Map<String, dynamic>.from(c as Map)),
];

/// Transactions as GET /api/transactions returns them (newest first). Times are relative to now so the day headers
/// read Today / Yesterday.
List<Map<String, dynamic>> ledgerJson({DateTime? now}) {
  // The newest rows are an hour or two old. Shortly after local midnight that would land them on
  // yesterday and the Today header would be missing, so the clock is held at least 3 hours into the day.
  final real = DateTime.now();
  final earliest = DateTime(real.year, real.month, real.day, 3);
  final n = now ?? (real.isBefore(earliest) ? earliest : real);
  String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  Map<String, dynamic> row(
    String id,
    String type,
    int amount,
    String? payee,
    Duration ago, {
    String source = 'sms',
    String account = 'acc1',
    String? to,
  }) {
    final at = n.subtract(ago);
    return {
      'id': id,
      'type': type,
      'amount': amount,
      'accountId': account,
      'toAccountId': to,
      'categoryId': type == 'transfer'
          ? null
          : (type == 'income' ? 'cat-salary' : 'cat-food'),
      'occurredAt': at.millisecondsSinceEpoch,
      'localDate': day(at),
      'payee': payee,
      'note': null,
      'source': source,
      'reviewStatus': null,
      'createdAt': at.millisecondsSinceEpoch,
      'updatedAt': at.millisecondsSinceEpoch,
    };
  }

  return [
    row('l1', 'income', 571020, 'Eva Novak', const Duration(minutes: 5)),
    row(
      'l2',
      'expense',
      12455,
      'Multiplex',
      const Duration(hours: 1),
      source: 'notification',
    ),
    row(
      'l3',
      'expense',
      32896,
      'Nike Store With A Very Long Merchant Name',
      const Duration(days: 1),
      account: 'acc2',
    ),
    row(
      'l4',
      'transfer',
      100000,
      null,
      const Duration(days: 1, hours: 2),
      source: 'manual',
      to: 'acc2',
    ),
    row('l5', 'expense', 84720, 'Megogo', const Duration(days: 9)),
  ];
}

/// Fixture fetcher that pages [ledgerJson] with a keyset cursor (the id of the last row of the previous page) and
/// applies the type, account, category and search filters.
Future<TransactionPage> fakeFetch({
  String? cursor,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? categoryId,
  DateTime? dateFrom,
  DateTime? dateTo,
}) async {
  final all = ledgerJson()
      .where((m) => type == null || m['type'] == type)
      .where((m) => accountId == null || m['accountId'] == accountId)
      .where((m) => categoryId == null || m['categoryId'] == categoryId)
      .where(
        (m) =>
            search == null ||
            search.isEmpty ||
            ((m['payee'] ?? '') as String).toLowerCase().contains(
              search.toLowerCase(),
            ),
      )
      .toList();
  final start = cursor == null
      ? 0
      : all.indexWhere((m) => m['id'] == cursor) + 1;
  final page = all.skip(start).take(limit).toList();
  final more = start + page.length < all.length;
  return TransactionPage.fromJson({
    'items': page,
    'nextCursor': more ? page.last['id'] : null,
  });
}

/// What the home fetcher assembles from `/api/overview`, `/api/accounts` and `/api/categories`.
Map<String, dynamic> homeJson() => {
  'overview': overviewJson(),
  'accounts': accountsApiJson()['accounts'],
  'categories': categoriesJson()['categories'],
};

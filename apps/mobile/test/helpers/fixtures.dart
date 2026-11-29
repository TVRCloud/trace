// Shapes copied from the backend serializers in src/lib/reconcile/inbox.ts.
import 'package:trace_money/core/api/models.dart';

Map<String, dynamic> captureJson({
  String id = 'cap1',
  String channel = 'sms',
  String? text = 'Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678',
  int? amount = 25000,
  String type = 'expense',
  String? merchant = 'swiggy',
  String outcome = 'created',
  String? reason,
  String status = 'resolved',
  String? last4 = '1234',
  Map<String, dynamic>? related,
}) =>
    {
      'id': id,
      'channel': channel,
      'source': switch (channel) {
        'sms' => {'label': 'SMS (source of truth)', 'priority': 'primary'},
        'n8n' => {'label': 'n8n (forwarded SMS)', 'priority': 'secondary'},
        _ => {'label': 'App notification (lower priority, verify)', 'priority': 'fallback'},
      },
      'sender': channel == 'notification' ? 'HDFC Bank' : 'VM-HDFCBK',
      'packageName': channel == 'notification' ? 'com.snapwork.hdfc' : null,
      'receivedAt': '2026-09-26T06:34:00.000Z',
      'text': text,
      'alsoSeenIn': <String>[],
      'parsed': {
        'kind': 'money',
        'confidence': 0.9,
        'type': type,
        'amount': amount,
        'last4': last4,
        'merchant': merchant,
        'ref': '426912345678',
        'date': '2026-09-26T06:34:00.000Z',
      },
      'outcome': outcome,
      'reason': reason,
      'status': status,
      'role': 'primary',
      'transactionId': outcome == 'created' ? 'tx1' : null,
      'duplicateOfId': null,
      'createdAt': '2026-09-26T06:34:01.000Z',
      'relatedTransaction': ?related,
    };

Map<String, dynamic> txnJson({
  String id = 'tx1',
  String source = 'sms',
  int amount = 25000,
  String type = 'expense',
  String description = 'Swiggy',
  List<Map<String, dynamic>> alsoSeenIn = const [],
  Map<String, dynamic>? sourceCapture,
}) =>
    {
      'id': id,
      'accountId': 'acc1',
      'accountName': 'HDFC Savings',
      'type': type,
      'amount': amount,
      'currency': 'INR',
      'category': 'food',
      'description': description,
      'date': '2026-09-26T06:34:00.000Z',
      'source': source,
      'sourceInfo': switch (source) {
        'sms' => {'label': 'SMS (source of truth)', 'priority': 'primary'},
        _ => {'label': 'App notification (lower priority, verify)', 'priority': 'fallback'},
      },
      'reviewStatus': 'unreviewed',
      'isDeleted': false,
      'sourceCapture': sourceCapture ?? captureJson(channel: source == 'notification' ? 'notification' : 'sms'),
      'alsoSeenIn': alsoSeenIn,
    };

Map<String, dynamic> inboxJson() => {
      'counts': {'needsReview': 2, 'couldntMatch': 3, 'waitingForSms': 1},
      'needsReview': [
        txnJson(id: 'txN', source: 'notification', description: 'Swiggy'),
        txnJson(
          id: 'txS',
          alsoSeenIn: [captureJson(id: 'capN', channel: 'notification', amount: 26000, text: 'Paid ₹260.00 to Swiggy')],
        ),
      ],
      'couldntMatch': [
        captureJson(id: 'q1', outcome: 'queued', reason: 'no_matching_account', status: 'pending', last4: '9876'),
        captureJson(
          id: 'q2',
          channel: 'notification',
          outcome: 'queued',
          reason: 'possible_duplicate',
          status: 'pending',
          related: txnJson(id: 'txR'),
        ),
        captureJson(
          id: 'q3',
          outcome: 'queued',
          reason: 'source_conflict',
          status: 'pending',
          amount: 26000,
          related: txnJson(id: 'txC', amount: 25000),
        ),
      ],
    };

Map<String, dynamic> summaryJson() => {
      'period': {'month': 9, 'year': 2026},
      'accounts': [
        {'_id': 'acc1', 'name': 'HDFC Savings', 'type': 'bank', 'balance': 12345600, 'currency': 'INR'},
        {'_id': 'acc2', 'name': 'ICICI Credit Card', 'type': 'credit', 'balance': -450000, 'currency': 'INR'},
      ],
      'stats': {'income': 8000000, 'expense': 2345050, 'net': 5654950, 'byCategory': [], 'dailyAverage': 90194.2},
      'budgets': [],
    };

final accountsFixture = [
  const Account(id: 'acc1', name: 'HDFC Savings', type: 'bank', balance: 12345600),
  const Account(id: 'acc2', name: 'ICICI Credit Card', type: 'credit', balance: -450000),
];

/// Ledger rows as GET /api/integrations/transactions returns them (raw
/// documents, newest first). Dates are relative to now so the day headers
/// read Today / Yesterday.
List<Map<String, dynamic>> ledgerJson({DateTime? now}) {
  // The newest rows are an hour or two old. Shortly after local midnight that would land them on
  // yesterday and the Today header would be missing, so the clock is held at least 3 hours into the day.
  final real = DateTime.now();
  final earliest = DateTime(real.year, real.month, real.day, 3);
  final n = now ?? (real.isBefore(earliest) ? earliest : real);
  Map<String, dynamic> row(String id, String type, int amount, String desc, Duration ago, {String source = 'sms', String account = 'acc1'}) => {
        '_id': id,
        'user': 'u1',
        'account': account,
        'type': type,
        'amount': amount,
        'currency': 'INR',
        'category': type == 'income' ? 'salary' : 'food',
        'description': desc,
        'date': n.subtract(ago).toUtc().toIso8601String(),
        'source': source,
        'isDeleted': false,
      };
  return [
    row('l1', 'income', 571020, 'Eva Novak', const Duration(minutes: 5)),
    row('l2', 'expense', 12455, 'Multiplex', const Duration(hours: 1), source: 'notification'),
    row('l3', 'expense', 32896, 'Nike Store With A Very Long Merchant Name', const Duration(days: 1), account: 'acc2'),
    row('l4', 'transfer', 100000, '', const Duration(days: 1, hours: 2), source: 'manual'),
    row('l5', 'expense', 84720, 'Megogo', const Duration(days: 9)),
  ];
}

/// Fixture fetcher that pages [ledgerJson] and applies the type filter.
Future<TransactionPage> fakeFetch({
  required int skip,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? category,
  DateTime? dateFrom,
  DateTime? dateTo,
}) async {
  final all = ledgerJson()
      .where((m) => type == null || m['type'] == type)
      .where((m) => accountId == null || m['account'] == accountId)
      .toList();
  return TransactionPage.fromJson({'data': all.skip(skip).take(limit).toList(), 'total': all.length, 'skip': skip, 'limit': limit});
}

/// GET /api/integrations/home, assembled from the fixtures above.
Map<String, dynamic> homeJson() => {
      ...summaryJson(),
      'user': {'name': 'Amegh T'},
      'latest': ledgerJson().take(3).toList(),
      'reviewCounts': inboxJson()['counts'],
    };

/// GET /api/integrations/tax?fy=2026: a financial year of April 2026 to March 2027 (amounts in paise), with spending
/// in April to September and zeros after. [empty] is a year with nothing counted; [marked] the deductible list.
Map<String, dynamic> taxJson({int fy = 2026, bool empty = false, List<String> marked = const ['health', 'education']}) {
  const spent = [3200000, 4100000, 2800000, 3600000, 5200000, 4400000, 0, 0, 0, 0, 0, 0];
  const deductible = [900000, 700000, 0, 1200000, 600000, 500000, 0, 0, 0, 0, 0, 0];
  const income = [8500000, 8500000, 8500000, 9000000, 8500000, 8500000, 0, 0, 0, 0, 0, 0];
  final months = [
    for (var i = 0; i < 12; i++)
      {
        'month': '${fy + (i + 3) ~/ 12}-${((i + 3) % 12 + 1).toString().padLeft(2, '0')}',
        'income': empty ? 0 : income[i],
        'expense': empty ? 0 : spent[i],
        'deductible': empty ? 0 : deductible[i],
      },
  ];
  final totalIncome = empty ? 0 : income.fold<int>(0, (a, b) => a + b);
  final totalSpent = empty ? 0 : spent.fold<int>(0, (a, b) => a + b);
  final totalDeductible = empty ? 0 : deductible.fold<int>(0, (a, b) => a + b);
  return {
    'fy': fy,
    'label': '$fy-${((fy + 1) % 100).toString().padLeft(2, '0')}',
    'start': '$fy-03-31T18:30:00.000Z',
    'end': '${fy + 1}-03-31T18:30:00.000Z',
    'timeZone': 'Asia/Kolkata',
    'currency': 'INR',
    'exponent': 2,
    'income': totalIncome,
    'expense': totalSpent,
    'saved': totalIncome - totalSpent,
    'count': empty ? 0 : 87,
    'deductible': {
      'total': totalDeductible,
      'byCategory': empty
          ? <Map<String, Object>>[]
          : [
              {'category': 'health', 'total': 2400000},
              {'category': 'education', 'total': 1500000},
            ],
    },
    'incomeByCategory': empty
        ? <Map<String, Object>>[]
        : [
            {'category': 'salary', 'total': 48000000},
            {'category': 'other', 'total': 3000000},
          ],
    'expenseByCategory': empty
        ? <Map<String, Object>>[]
        : [
            {'category': 'rent', 'total': 9000000},
            {'category': 'food', 'total': 6200000},
            {'category': 'health', 'total': 2400000},
            {'category': 'education', 'total': 1500000},
            {'category': 'shopping', 'total': 3100000},
            {'category': 'transport', 'total': 2100000},
          ],
    'deductibleCategories': marked,
    'byMonth': months,
    'availableYears': [2026, 2025, 2024],
  };
}

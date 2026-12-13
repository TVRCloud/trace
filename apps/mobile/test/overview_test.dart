import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:flutter_test/flutter_test.dart';


/// An overview as `GET /api/overview` sends it, for a fixed Thursday (19 November 2026).
Map<String, dynamic> _overview({
  Map<String, int> weekSpent = const {
    '2026-11-16': 1000,
    '2026-11-17': 2000,
    '2026-11-19': 500,
  },
  int monthSpent = 3500,
  int weekPrev = 10000,
  int monthPrev = 1000,
  String today = '2026-11-19',
  int usualDay = 184,
}) {
  final monday = DateTime(2026, 11, 16);
  String ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final todayDay = int.parse(today.split('-')[2]);
  return {
    'today': today,
    'week': {
      'from': '2026-11-16',
      'spent': weekSpent.values.fold<int>(0, (a, b) => a + b),
      'income': 50000,
      'previousSpent': weekPrev,
      'days': [
        for (var i = 0; i < 7; i++)
          {
            'date': ymd(monday.add(Duration(days: i))),
            'spent': weekSpent[ymd(monday.add(Duration(days: i)))] ?? 0,
            'future': monday
                .add(Duration(days: i))
                .isAfter(DateTime(2026, 11, 19)),
          },
      ],
    },
    'month': {
      'from': '2026-11-01',
      'spent': monthSpent,
      'income': 8000000,
      'previousSpent': monthPrev,
      'usualDay': usualDay,
      'days': [
        for (var d = 1; d <= todayDay; d++)
          {
            'date': '2026-11-${d.toString().padLeft(2, '0')}',
            'spent': 0,
            'future': false,
          },
      ],
    },
    'byCategory': <Object>[],
    'recent': <Object>[],
    'budgets': {'count': 0, 'limit': 0, 'spent': 0},
    'reviewCount': 0,
  };
}

SpendTrend _trend([Map<String, dynamic>? o]) =>
    SpendTrend.fromOverview(Overview.fromJson(o ?? _overview()));

void main() {
  group('SpendTrend.fromOverview', () {
    test(
      'the week is the server\'s seven days with later days marked as to come',
      () {
        final t = _trend();
        expect(t.week.first.day, DateTime(2026, 11, 16));
        expect(t.week.last.day, DateTime(2026, 11, 22));
        expect(t.week.map((d) => d.spent).toList(), [
          1000,
          2000,
          0,
          500,
          0,
          0,
          0,
        ]);
        expect(t.week.where((d) => d.future).map((d) => d.day.day), [
          20,
          21,
          22,
        ]);
        expect(t.weekSpent, 3500);
        expect(t.weekIncome, 50000);
      },
    );

    test('the month runs to its last day, days after today are stubs', () {
      final t = _trend();
      expect(t.month, hasLength(30));
      expect(t.month.where((d) => d.future).first.day.day, 20);
      expect(t.month.where((d) => !d.future), hasLength(19));
      expect(t.monthSpent, 3500);
      expect(t.monthIncome, 8000000);
    });

    test('"before" figures and a usual day come from the server', () {
      final t = _trend();
      expect(t.lastWeekSpent, 10000);
      expect(t.lastMonthSpent, 1000);
      expect(t.usualDay, 184);
    });

    test('nothing to go on yet on the first day gives no usual day', () {
      final t = _trend(
        _overview(
          today: '2026-11-01',
          monthSpent: 0,
          weekSpent: const {},
          usualDay: 0,
        ),
      );
      expect(t.usualDay, isNull);
    });

    test('an answer without a week is a bad response', () {
      expect(
        () => Overview.fromJson({'today': '2026-11-19'}),
        throwsA(isA<ApiException>()),
      );
    });
  });
}

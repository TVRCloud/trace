import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/sinking_funds_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/sinking_funds.dart';
import 'package:trace_money/features/sinking_funds/fund_look.dart';
import 'package:trace_money/features/sinking_funds/savings_rate_card.dart';
import 'package:trace_money/features/sinking_funds/sinking_funds_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Map<String, Object?> fundDoc({
  String id = 'f1',
  String name = 'Car insurance',
  String icon = '🛡️',
  int target = 2400000,
  int saved = 1200000,
  String status = 'on_track',
  int months = 6,
  int suggested = 200000,
  int? monthly = 200000,
  int daysAhead = 180,
}) => {
  '_id': id,
  'name': name,
  'icon': icon,
  'targetAmount': target,
  'savedAmount': saved,
  'currency': 'INR',
  'dueDate': DateTime.now()
      .add(Duration(days: daysAhead))
      .toUtc()
      .toIso8601String(),
  'monthlyAmount': monthly,
  'isCompleted': status == 'done',
  'remaining': (target - saved).clamp(0, target),
  'percent': target == 0 ? 0 : saved * 100 ~/ target,
  'monthsLeft': months,
  'suggestedMonthly': suggested,
  'status': status,
};

Map<String, Object?> monthDoc(int y, int m, int income, int expense) => {
  'year': y,
  'month': m,
  'income': income,
  'expense': expense,
  'saved': income - expense,
  'rate': income == 0 ? null : (income - expense) / income,
};

Map<String, dynamic> rateDoc(
  List<Map<String, Object?>> months, {
  String? trend = 'up',
}) => {
  'months': months,
  'current': months.last,
  'average': {
    'income': 8000000,
    'expense': 6200000,
    'saved': 1800000,
    'rate': 0.225,
  },
  'trend': trend,
};

final sixMonths = [
  monthDoc(2026, 5, 8000000, 6500000),
  monthDoc(2026, 6, 8000000, 6900000),
  monthDoc(2026, 7, 8200000, 5800000),
  monthDoc(2026, 8, 8000000, 8600000),
  monthDoc(2026, 9, 8000000, 5900000),
  monthDoc(2026, 10, 8500000, 6100000),
];

/// A small in-memory server for `/api/integrations/sinking-funds` and
/// `/savings-rate`, shaped like the real one.
class FakeFunds {
  FakeFunds({List<Map<String, Object?>>? funds, Object? rate})
    : funds = funds ?? [fundDoc()],
      rate = rate ?? rateDoc(sixMonths);
  final List<Map<String, Object?>> funds;
  Object? rate;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;
  bool failOnce = false;
  Object? rateFail;
  int listCalls = 0;
  int rateCalls = 0;
  var _n = 100;

  static const base = '/api/integrations/sinking-funds';

  void _settle(Map<String, Object?> f) {
    final target = f['targetAmount'] as int;
    final saved = f['savedAmount'] as int;
    f['remaining'] = (target - saved).clamp(0, target);
    f['percent'] = target == 0 ? 0 : saved * 100 ~/ target;
    if (saved >= target) {
      f['status'] = 'done';
      f['isCompleted'] = true;
    }
  }

  Map<String, Object?> data() => {
    'funds': [
      for (final f in funds) {...f},
    ],
    'totals': {
      'count': funds.length,
      'targetAmount': funds.fold<int>(
        0,
        (s, f) => s + (f['targetAmount'] as int),
      ),
      'savedAmount': funds.fold<int>(
        0,
        (s, f) => s + (f['savedAmount'] as int),
      ),
      'remaining': funds.fold<int>(0, (s, f) => s + (f['remaining'] as int)),
      'monthlyNeeded': funds.fold<int>(
        0,
        (s, f) => s + (f['suggestedMonthly'] as int),
      ),
    },
  };

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (path.startsWith('/api/integrations/savings-rate')) {
      rateCalls++;
      final f = rateFail;
      if (f != null) throw f;
      return rate;
    }
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    final f = failWith;
    if (f != null) {
      if (failOnce) failWith = null;
      throw f;
    }
    final parts = path.split('/');
    final id = parts.length > 4 ? parts[4] : null;
    switch (method) {
      case 'GET':
        listCalls++;
        return data();
      case 'POST':
        if (path.endsWith('/contribute')) {
          final fund = funds.firstWhere((x) => x['_id'] == id);
          final amount = (body! as Map)['amount'] as int;
          fund['savedAmount'] = ((fund['savedAmount'] as int) + amount).clamp(
            0,
            1 << 40,
          );
          _settle(fund);
          return {...fund};
        }
        final made = <String, Object?>{
          ...fundDoc(id: 'n${_n++}', saved: 0, months: 12, suggested: 100000),
          ...(body! as Map).cast<String, Object?>(),
        };
        _settle(made);
        funds.add(made);
        return {...made};
      case 'PATCH':
        final fund = funds.firstWhere((x) => x['_id'] == id);
        fund.addAll((body! as Map).cast<String, Object?>());
        _settle(fund);
        return {...fund};
      default:
        funds.removeWhere((x) => x['_id'] == id);
        return {'id': id, 'deleted': true};
    }
  }
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

Widget app(
  FakeFunds server, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  bool hidden = false,
}) => harness(
  screen: const SinkingFundsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(server.call)),
    if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

Future<void> typeOnKeypad(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.ensureVisible(find.byKey(ValueKey('keypad-$d')));
    await tester.tap(find.byKey(ValueKey('keypad-$d')));
    await tester.pump();
  }
}

/// A sheet shows its check for a beat before it closes.
Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

Future<void> openMenu(WidgetTester tester, String fund, String item) async {
  await tester.tap(find.byTooltip('Options for $fund'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('models', () {
    test('a fund keeps what the server computed', () {
      final f = SinkingFund.fromJson(fundDoc(monthly: null));
      expect(
        (f.name, f.targetAmount, f.savedAmount),
        ('Car insurance', 2400000, 1200000),
      );
      expect(
        (f.remaining, f.percent, f.monthsLeft, f.suggestedMonthly),
        (1200000, 50, 6, 200000),
      );
      expect(f.status, FundStatus.onTrack);
      expect(f.monthlyAmount, isNull);
      expect(
        f.setAside,
        200000,
        reason: 'with no plan of its own, the suggestion shows',
      );
      expect(f.progress, 0.5);
      expect(f.done, isFalse);
      expect(SinkingFund.fromJson(fundDoc(monthly: 150000)).setAside, 150000);
    });

    test('the due date reads as the same calendar day in any time zone', () {
      // The server stores a UTC day. Whatever zone the machine is in, 2026-12-01T00:00:00.000Z is 1 December.
      SinkingFund fund(String iso) => SinkingFund.fromJson({...fundDoc(), 'dueDate': iso});
      for (final (iso, y, m, d) in [
        ('2026-12-01T00:00:00.000Z', 2026, 12, 1),
        ('2026-12-01T23:30:00.000Z', 2026, 12, 1),
        ('2026-12-31T00:00:00.000Z', 2026, 12, 31),
        ('2027-01-01T00:00:00.000Z', 2027, 1, 1),
      ]) {
        final due = fund(iso).dueDate;
        expect((due.year, due.month, due.day), (y, m, d), reason: iso);
      }
    });

    test('a chosen day goes out as that day in UTC even late in the evening', () async {
      final s = FakeFunds();
      final api = SinkingFundsApi(s.call);
      await api.create(
        name: 'Rent',
        targetAmount: 100000,
        dueDate: DateTime(2026, 12, 1, 23, 59),
        idempotencyKey: 'k',
      );
      expect((s.calls.single.body! as Map)['dueDate'], '2026-12-01T00:00:00.000Z');
    });

    test('statuses read from the server words', () {
      FundStatus of(String s) =>
          SinkingFund.fromJson(fundDoc(status: s)).status;
      expect(of('done'), FundStatus.done);
      expect(of('overdue'), FundStatus.overdue);
      expect(of('behind'), FundStatus.behind);
      expect(of('on_track'), FundStatus.onTrack);
      expect(of('something new'), FundStatus.onTrack);
      expect(SinkingFund.fromJson(fundDoc(status: 'done')).done, isTrue);
    });

    test('a fund missing its name, target or date is a bad response', () {
      for (final bad in [
        {...fundDoc(), 'name': null},
        {...fundDoc(), 'targetAmount': 'x'},
        {...fundDoc(), 'dueDate': 'not a date'},
        {...fundDoc(), '_id': null},
      ]) {
        expect(
          () => SinkingFund.fromJson(bad),
          throwsA(
            isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
          ),
        );
      }
    });

    test('the list carries totals; without them the funds are added up', () {
      final r = FundsResult.fromJson(
        FakeFunds(
          funds: [
            fundDoc(),
            fundDoc(id: 'f2', target: 600000, saved: 100000, suggested: 50000),
          ],
        ).data(),
      );
      expect(
        (
          r.funds.length,
          r.totals.count,
          r.totals.savedAmount,
          r.totals.monthlyNeeded,
        ),
        (2, 2, 1300000, 250000),
      );
      final noTotals = FundsResult.fromJson({
        'funds': [
          fundDoc(),
          fundDoc(id: 'f2', target: 600000, saved: 100000, suggested: 50000),
        ],
      });
      expect(
        (
          noTotals.totals.count,
          noTotals.totals.targetAmount,
          noTotals.totals.monthlyNeeded,
        ),
        (2, 3000000, 250000),
      );
      expect(r.totals.progress, closeTo(1300000 / 3000000, 1e-9));
      expect(
        () => FundsResult.fromJson({'funds': 'x'}),
        throwsA(isA<ApiException>()),
      );
    });

    test('the savings rate keeps a missing rate and trend as null', () {
      final r = SavingsRate.fromJson({
        'months': [
          monthDoc(2026, 9, 0, 500000),
          monthDoc(2026, 10, 8000000, 6000000),
        ],
        'average': {
          'income': 4000000,
          'expense': 3250000,
          'saved': 750000,
          'rate': null,
        },
      });
      expect(
        r.months.first.rate,
        isNull,
        reason: 'a month with no income has no rate',
      );
      expect(r.months.last.rate, 0.25);
      expect(
        r.current!.month,
        10,
        reason: 'the last month stands in when current is missing',
      );
      expect(r.trend, isNull);
      expect(r.average.rate, isNull);
      expect(r.hasRate, isTrue);
      expect(
        SavingsRate.fromJson({
          'months': [monthDoc(2026, 9, 0, 1)],
        }).hasRate,
        isFalse,
      );
      expect(
        SavingsRate.fromJson(rateDoc(sixMonths, trend: 'down')).trend,
        SavingsTrend.down,
      );
      expect(
        SavingsRate.fromJson(rateDoc(sixMonths, trend: 'flat')).trend,
        SavingsTrend.flat,
      );
    });
  });

  group('helpers', () {
    test('amounts drop the paise only when there are none', () {
      expect(fundMoney(2400000), '₹24,000');
      expect(fundMoney(1666667), '₹16,666.67');
      expect(fundMoney(0), '₹0');
    });

    test(
      'months to a due date count part months as a whole one, never below one',
      () {
        final from = DateTime(2026, 10, 24);
        expect(monthsUntil(from, DateTime(2026, 10, 30)), 1);
        expect(monthsUntil(from, DateTime(2026, 10, 24)), 1);
        expect(monthsUntil(from, DateTime(2027, 4, 24)), 6);
        expect(monthsUntil(from, DateTime(2027, 4, 25)), 7);
        expect(
          monthsUntil(from, DateTime(2025, 1, 1)),
          1,
          reason: 'a date in the past does not divide by zero',
        );
      },
    );

    test('the monthly hint rounds up so the target is met', () {
      final from = DateTime(2026, 10, 24);
      expect(previewMonthly(1000000, from, DateTime(2027, 4, 24)), 166667);
      expect(previewMonthly(0, from, DateTime(2027, 4, 24)), 0);
      expect(previewMonthly(-5, from, DateTime(2027, 4, 24)), 0);
    });

    test(
      'the bars always include zero, and a wild month cannot flatten the rest',
      () {
        var r = rateRange([0.2, 0.3]);
        expect((r.lo, r.hi), (0.0, 0.3));
        r = rateRange([null, -0.4, 0.05]);
        expect(
          (r.lo, r.hi),
          (-0.4, 0.1),
          reason: 'a floor of 10% on the high side',
        );
        r = rateRange([-5.0, 3.0]);
        expect((r.lo, r.hi), (-1.0, 1.0));
        expect(rateRange(const []).hi, 0.1);
      },
    );

    test('rates map to heights with zero on the line', () {
      const r = (lo: -0.5, hi: 0.5);
      expect(rateY(0.5, r, 100), 0);
      expect(rateY(-0.5, r, 100), 100);
      expect(zeroY(r, 100), 50);
      expect(rateY(9, r, 100), 0, reason: 'held at the top of the range');
    });

    test('percentages and months read plainly', () {
      expect(percentText(0.225), '23%');
      expect(percentText(-0.07), '-7%');
      expect(
        longMonth(SavingsMonth.fromJson(monthDoc(2026, 10, 1, 1))),
        'October 2026',
      );
      expect(
        shortMonth(SavingsMonth.fromJson(monthDoc(2026, 10, 1, 1))),
        'Oct',
      );
    });

    test('the due line says overdue, done and months left', () {
      String line(String status, int months) => fundDueLine(
        SinkingFund.fromJson(fundDoc(status: status, months: months)),
      );
      expect(line('overdue', 0), startsWith('Was due '));
      expect(line('done', 2), startsWith('Due '));
      expect(line('done', 2), isNot(contains('left')));
      expect(line('on_track', 6), contains('6 months left'));
      expect(line('on_track', 1), contains('1 month left'));
      expect(line('behind', 0), contains('this month'));
    });

    test('the summary for a screen reader names every month', () {
      final s = savingsSummary(SavingsRate.fromJson(rateDoc(sixMonths)));
      expect(s, contains('October 2026 28%'));
      expect(s, contains('August 2026 -8%'));
      expect(
        savingsSummary(
          SavingsRate.fromJson(
            rateDoc([monthDoc(2026, 6, 0, 1), monthDoc(2026, 7, 1000, 500)]),
          ),
        ),
        contains('June 2026 no income'),
      );
    });
  });

  group('API', () {
    test('list, create, edit, contribute, delete and rate use the documented routes', () async {
      final s = FakeFunds();
      final api = SinkingFundsApi(s.call);
      await api.list();
      await api.create(
        name: 'Tax',
        targetAmount: 600000,
        dueDate: DateTime(2027, 3, 31, 15),
        icon: '🧾',
        idempotencyKey: 'k1',
      );
      await api.update('f1', name: 'Car', idempotencyKey: 'k2');
      await api.contribute('f1', -50000, idempotencyKey: 'k3');
      await api.delete('f1', idempotencyKey: 'k4');
      await api.savingsRate();
      expect(
        [for (final c in s.calls) '${c.method} ${c.path}'],
        [
          'GET /api/integrations/sinking-funds',
          'POST /api/integrations/sinking-funds',
          'PATCH /api/integrations/sinking-funds/f1',
          'POST /api/integrations/sinking-funds/f1/contribute',
          'DELETE /api/integrations/sinking-funds/f1',
          'GET /api/integrations/savings-rate?months=6',
        ],
      );
      final create = s.calls[1].body! as Map;
      expect(create['name'], 'Tax');
      expect(create['targetAmount'], 600000);
      expect(
        create.containsKey('monthlyAmount'),
        isFalse,
        reason: 'left out when not given',
      );
      expect(
        create['dueDate'],
        '2027-03-31T00:00:00.000Z',
        reason: 'the day is sent as that calendar day in UTC, whatever the phone offset',
      );
      expect(s.calls[3].body, {'amount': -50000});
      expect(
        [for (final c in s.calls.skip(1).take(4)) c.key],
        ['k1', 'k2', 'k3', 'k4'],
      );
    });

    test(
      'an edit sends only what changed, and can clear the monthly figure',
      () async {
        final s = FakeFunds();
        final api = SinkingFundsApi(s.call);
        await api.update('f1', targetAmount: 3000000, idempotencyKey: 'a');
        expect(s.calls.last.body, {'targetAmount': 3000000});
        await api.update('f1', clearMonthly: true, idempotencyKey: 'b');
        expect(s.calls.last.body, {'monthlyAmount': null});
        await api.update('f1', monthlyAmount: 120000, idempotencyKey: 'c');
        expect(s.calls.last.body, {'monthlyAmount': 120000});
      },
    );
  });

  group('screen', () {
    testWidgets('leads with what to set aside, then one card per fund', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds(
        funds: [
          fundDoc(),
          fundDoc(
            id: 'f2',
            name: 'Income tax',
            icon: '🧾',
            target: 6000000,
            saved: 1000000,
            status: 'behind',
            months: 3,
            suggested: 1666700,
            monthly: null,
          ),
          fundDoc(
            id: 'f3',
            name: 'Goa trip',
            icon: '✈️',
            target: 4000000,
            saved: 4000000,
            status: 'done',
            months: 2,
            suggested: 0,
            monthly: null,
          ),
          fundDoc(
            id: 'f4',
            name: 'Laptop repair',
            icon: '📱',
            target: 1500000,
            saved: 200000,
            status: 'overdue',
            months: 0,
            suggested: 1300000,
            monthly: null,
          ),
        ],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Set aside each month'), findsOneWidget);
      expect(
        find.text('₹31,667'),
        findsOneWidget,
        reason: 'the totals line, counted up',
      );
      expect(find.text('₹64,000 of ₹1,39,000 saved'), findsOneWidget);
      expect(find.text('4 funds'), findsOneWidget);
      for (final n in [
        'Car insurance',
        'Income tax',
        'Goa trip',
        'Laptop repair',
      ]) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('On track'), findsOneWidget);
      expect(find.text('Behind'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(
        find.text('Filled'),
        findsNWidgets(2),
        reason: 'the heading and the status on the filled fund',
      );
      expect(find.text('Your plan: ₹2,000 a month'), findsOneWidget);
      expect(find.text('Suggested: ₹16,667 a month'), findsOneWidget);
      expect(find.textContaining('6 months left'), findsOneWidget);
      expect(find.textContaining('Was due'), findsOneWidget);
    });

    testWidgets(
      'the savings rate shows this month, the trend and the average',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        await tester.pumpWidget(app(FakeFunds()));
        await tester.pumpAndSettle();
        expect(find.text('Savings rate'), findsOneWidget);
        expect(find.text('28%'), findsOneWidget);
        expect(find.text('of October 2026 income kept'), findsOneWidget);
        expect(find.text('Rising'), findsOneWidget);
        expect(find.text('Average 23% over 6 months.'), findsOneWidget);
        for (final m in ['May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct']) {
          expect(find.text(m), findsOneWidget, reason: m);
        }
      },
    );

    testWidgets(
      'pressing a bar reads that month, with a tick, and a second tap lets go',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final played = <String>[];
        Haptics.onPlay = played.add;
        await tester.pumpWidget(app(FakeFunds()));
        await tester.pumpAndSettle();
        final chart = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is RateBarsPainter,
        );
        final box = tester.getRect(chart);
        final slot = box.width / 6;
        await tester.tapAt(Offset(box.left + slot * 0.5, box.top + 60));
        await tester.pumpAndSettle();
        expect(
          find.text('May 2026: ₹15,000 kept of ₹80,000 income.'),
          findsOneWidget,
        );
        expect(find.text('kept in May 2026'), findsOneWidget);
        expect(find.text('19%'), findsOneWidget);
        expect(played, contains('select'));
        await tester.tapAt(Offset(box.left + slot * 3.5, box.top + 60));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('August 2026: \u2212\u202F₹6,000 kept'),
          findsOneWidget,
        );
        expect(
          find.text('More spent than earned in August 2026'),
          findsOneWidget,
        );
        await tester.tapAt(Offset(box.left + slot * 3.5, box.top + 60));
        await tester.pumpAndSettle();
        expect(
          find.text('Average 23% over 6 months.'),
          findsOneWidget,
          reason: 'tapping the lit bar again lets go',
        );
      },
    );

    testWidgets('a month with no income says so instead of drawing a rate', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds(
        rate: rateDoc([
          monthDoc(2026, 9, 8000000, 6000000),
          monthDoc(2026, 10, 0, 100000),
        ], trend: null),
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('No income recorded in October 2026'), findsOneWidget);
      expect(find.text('–'), findsOneWidget);
      expect(find.text('Rising'), findsNothing);
    });

    testWidgets('no income at all in the months says there is no rate yet', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds(
        rate: rateDoc([
          monthDoc(2026, 9, 0, 1),
          monthDoc(2026, 10, 0, 1),
        ], trend: null),
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('no savings rate yet'), findsOneWidget);
    });

    testWidgets(
      'with no funds the screen invites the first, and the rate still shows',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        await tester.pumpWidget(app(FakeFunds(funds: [])));
        await tester.pumpAndSettle();
        expect(find.text('No funds yet'), findsOneWidget);
        expect(find.text('Add a fund'), findsWidgets);
        expect(find.text('Savings rate'), findsOneWidget);
        expect(find.text('28%'), findsOneWidget);
      },
    );

    testWidgets('while loading, shapes stand in for the hero and the funds', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      final gate = Future<void>.delayed(const Duration(seconds: 5));
      await tester.pumpWidget(
        harness(
          screen: const SinkingFundsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            sinkingFundsApiProvider.overrideWithValue(
              SinkingFundsApi((m, p, {body, idempotencyKey}) async {
                await gate;
                return s.call(m, p, body: body, idempotencyKey: idempotencyKey);
              }),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(FundsSkeleton), findsOneWidget);
      expect(find.byType(Skeleton), findsWidgets);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(FundsSkeleton), findsNothing);
    });

    testWidgets(
      'an older server says to update it, and the rate adds no second message',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds()
          ..failWith = const ApiException(
            code: 'HTTP_404',
            message: '',
            status: 404,
          );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(
          find.textContaining("can't manage sinking funds"),
          findsOneWidget,
        );
        expect(find.text('Savings rate'), findsNothing);
      },
    );

    testWidgets('a failed rate shows a retry and leaves the funds alone', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds()
        ..rateFail = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Car insurance'), findsOneWidget);
      expect(find.text('Savings rate'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      s.rateFail = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('28%'), findsOneWidget);
    });

    testWidgets('hidden balances show dots for amounts, never the figure', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      await tester.pumpWidget(app(FakeFunds(), hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('₹2,000'), findsNothing);
      expect(find.text('₹12,000'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
      expect(
        find.text('28%'),
        findsOneWidget,
        reason: 'a share of income is not an amount',
      );
    });
  });

  group('sheets', () {
    testWidgets(
      'tapping a fund adds money: keypad, one write with a key, a toast',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car insurance'));
        await tester.pumpAndSettle();
        expect(find.text('Enter an amount or tap a shortcut.'), findsOneWidget);
        await typeOnKeypad(tester, '500');
        expect(
          find.text('You will have ₹12,500, ₹11,500 to go.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Add ₹500'));
        await tester.pump();
        await afterSheetCloses(tester);
        final write = s.calls.lastWhere((c) => c.method == 'POST');
        expect(write.path, '/api/integrations/sinking-funds/f1/contribute');
        expect(write.body, {'amount': 50000});
        expect(write.key, isNotNull);
        expect(find.text('Added to Car insurance'), findsOneWidget);
        expect(s.funds.first['savedAmount'], 1250000);
      },
    );

    testWidgets(
      'taking money out is a negative amount, and more than the fund holds is refused',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await openMenu(tester, 'Car insurance', 'Take out');
        await typeOnKeypad(tester, '30000');
        expect(
          find.text('You only have ₹12,000 in this fund.'),
          findsOneWidget,
        );
        final stuck = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Take out ₹30,000'),
        );
        expect(
          stuck.onPressed,
          isNull,
          reason: 'cannot take out more than is there',
        );
        for (var i = 0; i < 5; i++) {
          await tester.tap(find.byKey(const ValueKey('keypad-<')));
          await tester.pump();
        }
        await typeOnKeypad(tester, '500');
        await tester.tap(find.text('Take out ₹500'));
        await tester.pump();
        await afterSheetCloses(tester);
        expect(s.calls.lastWhere((c) => c.method == 'POST').body, {
          'amount': -50000,
        });
        expect(find.text('Taken out of Car insurance'), findsOneWidget);
      },
    );

    testWidgets('filling a fund says so and plays the burst once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car insurance'));
      await tester.pumpAndSettle();
      await typeOnKeypad(tester, '12000');
      expect(find.text('This fills the fund.'), findsOneWidget);
      await tester.tap(find.text('Add ₹12,000'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(find.text('Fund filled: Car insurance'), findsOneWidget);
      expect(find.text('Filled'), findsOneWidget);
      expect(find.text('Every fund is full'), findsOneWidget);
    });

    testWidgets(
      'a retry after a dropped connection reuses the key, so it is applied once',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car insurance'));
        await tester.pumpAndSettle();
        await typeOnKeypad(tester, '500');
        s
          ..failWith = const ApiException(code: 'NETWORK', message: '')
          ..failOnce = true;
        await tester.tap(find.text('Add ₹500'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add ₹500'));
        await tester.pump();
        await afterSheetCloses(tester);
        final writes = s.calls.where((c) => c.method == 'POST').toList();
        expect(writes.length, 2);
        expect(writes.first.key, writes.last.key);
      },
    );

    testWidgets('with balances hidden the money sheet masks what is saved and what is left', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s, hidden: true));
      await tester.pumpAndSettle();
      await openMenu(tester, 'Car insurance', 'Take out');
      await typeOnKeypad(tester, '500');
      expect(find.text('•••• will be left in the fund.'), findsOneWidget);
      expect(find.text('•••• of •••• saved'), findsWidgets); // the sheet's line, and the card behind it
      expect(find.textContaining('₹12,000'), findsNothing, reason: 'the saved amount stays masked');
      await tester.tap(find.byKey(const ValueKey('keypad-<')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('keypad-<')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('keypad-<')));
      await tester.pump();
      await typeOnKeypad(tester, '30000');
      expect(find.text('You only have •••• in this fund.'), findsOneWidget);
      expect(find.textContaining('₹12,000'), findsNothing);
    });

    testWidgets('with balances hidden the fund form masks the monthly hint', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s, hidden: true));
      await tester.pumpAndSettle();
      await openMenu(tester, 'Car insurance', 'Edit');
      expect(find.textContaining('About ••••'), findsOneWidget);
      expect(find.textContaining('About ₹'), findsNothing);
    });

    testWidgets(
      'a validation answer on a deposit that is not over the limit says to refresh the fund, in our own words',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car insurance'));
        await tester.pumpAndSettle();
        await typeOnKeypad(tester, '500');
        s.failWith = const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'Amount must be positive',
          status: 400,
        );
        await tester.tap(find.text('Add ₹500'));
        await tester.pumpAndSettle();
        expect(find.textContaining('must be positive'), findsNothing, reason: 'never the raw server string');
        expect(find.textContaining('more than a fund can hold'), findsNothing, reason: 'not the limit by our own numbers');
        expect(find.text("That didn't go through. Refresh the fund and check the amount."), findsOneWidget);
      },
    );

    testWidgets(
      'a deposit that really passes the fund limit says so, in our own words and not the server text',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds(funds: [fundDoc(target: maxFundPaise, saved: maxFundPaise - 40000)]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car insurance'));
        await tester.pumpAndSettle();
        await typeOnKeypad(tester, '500'); // 50,000 paise is past the 40,000 that fits
        s.failWith = const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'A fund can hold at most 1000000000000 rupees',
          status: 400,
        );
        await tester.tap(find.text('Add ₹500'));
        await tester.pumpAndSettle();
        expect(find.textContaining('1000000000000'), findsNothing, reason: 'never the raw server string');
        expect(find.textContaining('more than a fund can hold'), findsOneWidget);
      },
    );

    testWidgets('a deposit that fails with something other than an API error leaves the sheet usable', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car insurance'));
      await tester.pumpAndSettle();
      await typeOnKeypad(tester, '500');
      s.failWith = StateError('boom');
      await tester.tap(find.text('Add ₹500'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add ₹500')).onPressed, isNotNull);
    });

    testWidgets('deleting on a server that cannot do it says to update the server', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      s.failWith = const ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      await openMenu(tester, 'Car insurance', 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(find.text("This server can't save funds from the app yet. Update the server."), findsOneWidget);
    });

    testWidgets('editing a fund whose due date has passed opens the date picker without asserting', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds(funds: [fundDoc(daysAhead: -30, status: 'overdue')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await openMenu(tester, 'Car insurance', 'Edit');
      await tester.ensureVisible(find.text('Due date'));
      await tester.tap(find.text('Due date'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets(
      'a new fund needs a name, an amount and a date, then makes one write',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds(funds: []);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add a fund'));
        await tester.pumpAndSettle();
        FilledButton add() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Add fund'),
        );
        expect(add().onPressed, isNull);
        await tester.enterText(
          find.byKey(const ValueKey('fund-name')),
          'Income tax',
        );
        await tester.enterText(
          find.byKey(const ValueKey('fund-target')),
          '60000',
        );
        await tester.pump();
        expect(add().onPressed, isNull, reason: 'a date is still missing');
        await tester.tap(find.text('Pick a date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(add().onPressed, isNotNull);
        await tester.tap(find.text('Add fund'));
        await tester.pump();
        await afterSheetCloses(tester);
        final write = s.calls.lastWhere((c) => c.method == 'POST');
        expect(write.path, '/api/integrations/sinking-funds');
        final body = write.body! as Map;
        expect(body['name'], 'Income tax');
        expect(body['targetAmount'], 6000000);
        expect(body['dueDate'], isA<String>());
        expect(body.containsKey('monthlyAmount'), isFalse);
        expect(write.key, isNotNull);
        expect(find.text('Fund added'), findsOneWidget);
        expect(find.text('Income tax'), findsOneWidget);
      },
    );

    testWidgets(
      'editing and emptying the monthly figure sends null, not zero',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1900));
        final s = FakeFunds();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await openMenu(tester, 'Car insurance', 'Edit');
        await tester.enterText(find.byKey(const ValueKey('fund-monthly')), '');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pump();
        await afterSheetCloses(tester);
        final write = s.calls.lastWhere((c) => c.method == 'PATCH');
        expect((write.body! as Map).containsKey('monthlyAmount'), isTrue);
        expect((write.body! as Map)['monthlyAmount'], isNull);
        expect(find.text('Fund updated'), findsOneWidget);
      },
    );

    testWidgets('deleting asks first, then removes the fund', (tester) async {
      usePhone(tester, logical: const Size(360, 1900));
      final s = FakeFunds();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await openMenu(tester, 'Car insurance', 'Delete');
      expect(find.text('Delete "Car insurance"?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'DELETE'), isEmpty);
      await openMenu(tester, 'Car insurance', 'Delete');
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'DELETE').length, 1);
      expect(find.text('No funds yet'), findsOneWidget);
    });
  });

  group('closed screens', () {
    test('a contribution that comes back after the screen is gone does not touch the disposed notifier', () async {
      final gate = Completer<Object?>();
      final s = FakeFunds();
      Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) {
        if (method == 'POST' && path.endsWith('/contribute')) return gate.future;
        return s.call(method, path, body: body, idempotencyKey: idempotencyKey);
      }

      final c = ProviderContainer(overrides: [sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(call))]);
      addTearDown(c.dispose);
      final sub = c.listen(sinkingFundsProvider, (_, _) {});
      final funds = await c.read(sinkingFundsProvider.future);
      final pending = c.read(sinkingFundsProvider.notifier).contribute(funds.funds.single, 50000);
      sub.close(); // the screen is left while the deposit is in flight
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(sinkingFundsProvider), isFalse);
      gate.complete({...fundDoc(), 'savedAmount': 1250000});
      expect((await pending).savedAmount, 1250000, reason: 'the write reached the server, so it counts as applied');
    });

    test('the funds and the savings rate are let go once nothing watches them, so realtime stops refetching', () async {
      final s = FakeFunds();
      final c = ProviderContainer(overrides: [sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(s.call))]);
      addTearDown(c.dispose);
      final funds = c.listen(sinkingFundsProvider, (_, _) {});
      final rate = c.listen(savingsRateProvider, (_, _) {});
      await c.read(sinkingFundsProvider.future);
      await c.read(savingsRateProvider.future);
      expect(c.exists(sinkingFundsProvider), isTrue, reason: 'open while a screen listens');
      funds.close();
      rate.close();
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(sinkingFundsProvider), isFalse, reason: 'the dispatcher gate (exists) is false once it is closed');
      expect(c.exists(savingsRateProvider), isFalse);
    });
  });

  group('realtime', () {
    test(
      'a sinkingFunds change from another device refreshes an open list',
      () async {
        final s = FakeFunds();
        final c = ProviderContainer(
          overrides: [
            sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(s.call)),
          ],
        );
        addTearDown(c.dispose);
        await c.read(sinkingFundsProvider.future);
        expect(s.listCalls, 1);
        s.funds.add(fundDoc(id: 'f2', name: 'Tax'));
        c.read(realtimeDispatcherProvider).request([
          Resource.sinkingFunds,
        ], delay: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          (await c.read(sinkingFundsProvider.future)).funds.map((f) => f.name),
          ['Car insurance', 'Tax'],
        );
        expect(s.listCalls, 2);
      },
    );

    test(
      'spending refreshes the savings rate once it has been opened',
      () async {
        final s = FakeFunds();
        final c = ProviderContainer(
          overrides: [
            sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(s.call)),
          ],
        );
        addTearDown(c.dispose);
        await c.read(savingsRateProvider.future);
        expect(s.rateCalls, 1);
        c.read(realtimeDispatcherProvider).request([
          Resource.transactions,
        ], delay: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await c.read(savingsRateProvider.future);
        expect(s.rateCalls, 2);
      },
    );

    test('nothing is asked for before the screen has been opened', () async {
      final s = FakeFunds();
      final c = ProviderContainer(
        overrides: [
          sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      c.read(realtimeDispatcherProvider).request([
        Resource.sinkingFunds,
        Resource.transactions,
      ], delay: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.calls, isEmpty);
    });

    test('a failed refresh keeps the list that was on screen', () async {
      final s = FakeFunds();
      final c = ProviderContainer(
        overrides: [
          sinkingFundsApiProvider.overrideWithValue(SinkingFundsApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      await c.read(sinkingFundsProvider.future);
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await c.read(sinkingFundsProvider.notifier).refresh();
      expect(
        c.read(sinkingFundsProvider).value!.funds.single.name,
        'Car insurance',
      );
    });
  });

  group('layout', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the screen fits at ${scale}x text in ${b.name}', (
          tester,
        ) async {
          usePhone(tester, logical: const Size(360, 800));
          final s = FakeFunds(
            funds: [
              fundDoc(),
              fundDoc(
                id: 'f2',
                name: 'A long name for an income tax fund',
                status: 'behind',
                months: 3,
                suggested: 1666700,
                monthly: null,
              ),
              fundDoc(
                id: 'f3',
                name: 'Goa trip',
                target: 4000000,
                saved: 4000000,
                status: 'done',
                suggested: 0,
                monthly: null,
              ),
            ],
          );
          await tester.pumpWidget(app(s, brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // The savings rate loads on its own once it scrolls into view (a skeleton first), so keep scrolling until
          // it is there instead of assuming one long drag reaches the end.
          await tester.scrollUntilVisible(
            find.text('Savings rate'),
            500,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Savings rate'), findsOneWidget);
        });
      }
    }

    testWidgets('with animations removed everything is there at once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1900));
      await tester.pumpWidget(app(FakeFunds(), noAnimations: true));
      await tester.pump();
      await tester.pump();
      expect(find.text('Car insurance'), findsOneWidget);
      expect(find.text('28%'), findsOneWidget);
    });

    testWidgets('the fund sheets fit at 200% text', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(app(FakeFunds(), scale: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a fund'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car insurance'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('SavingsRateCard', () {
    testWidgets('a chart with fewer months still draws', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: SingleChildScrollView(
              child: SavingsRateCard(
                rate: SavingsRate.fromJson(
                  rateDoc([monthDoc(2026, 10, 8000000, 6000000)]),
                ),
                hidden: false,
              ),
            ),
          ),
          brightness: Brightness.dark,
          native: FakeNative(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('25%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/recurring/recurring_detail_screen.dart';
import 'package:trace_money/features/recurring/recurring_look.dart';
import 'package:trace_money/features/recurring/recurring_screen.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Call {
  _Call(this.method, this.path, this.body, this.key);
  final String method;
  final String path;
  final Object? body;
  final String? key;
}

/// Records every request and answers from [respond].
class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(String method, String path) respond;
  final calls = <_Call>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    calls.add(
      _Call(
        o.method,
        o.uri.path,
        body,
        o.headers['Idempotency-Key']?.toString(),
      ),
    );
    final (status, data) = respond(o.method, o.uri.path);
    final envelope = status < 300
        ? {'success': true, 'data': data, 'requestId': 'r'}
        : data;
    return ResponseBody.fromString(
      jsonEncode(envelope),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _in(int days) =>
    DateTime.now().add(Duration(days: days)).toUtc().toIso8601String();

Map<String, Object?> series(
  String id,
  String label,
  int amount,
  String category,
  int dueIn, {
  String type = 'expense',
  String freq = 'monthly',
  int interval = 1,
  int paid = 4,
  int remaining = 8,
}) => {
  '_id': id,
  'label': label,
  'amount': amount,
  'type': type,
  'frequency': freq,
  'interval': interval,
  'category': category,
  'accountId': 'acc1',
  'total': amount * (paid + remaining),
  'count': paid + remaining,
  'paidCount': paid,
  'remainingCount': remaining,
  'nextDue': remaining == 0 ? null : _in(dueIn),
  'startDate': _in(-120),
};

Map<String, Object?> inst(
  String id,
  int days,
  int amount,
  String status,
  int index,
) => {
  '_id': id,
  'date': _in(days),
  'amount': amount,
  'installmentStatus': status,
  'installmentIndex': index,
};

Map<String, Object?> detailJson() => {
  'series': {
    'recurringId': 's1',
    'label': 'Car EMI',
    'description': '',
    'category': 'bills',
    'type': 'expense',
    'amount': 1850000,
    'frequency': 'monthly',
    'interval': 1,
    'count': 5,
    'paidCount': 2,
    'remainingAmount': 1850000 * 3,
    'total': 1850000 * 5,
    'accountId': 'acc1',
  },
  'installments': [
    inst('i1', -60, 1850000, 'paid', 0),
    inst('i2', -30, 1850000, 'skipped', 1),
    inst('i3', -3, 1850000, 'upcoming', 2),
    inst('i4', 27, 1850000, 'upcoming', 3),
    inst('i5', 57, 1850000, 'upcoming', 4),
  ],
};

List<Map<String, Object?>> listJson() => [
  series('s1', 'Car EMI', 1850000, 'bills', -3),
  series('s2', 'Rent', 2500000, 'rent', 2),
  series('s3', 'Netflix', 64900, 'subscriptions', 5, paid: 11, remaining: 1),
  series('s4', 'Salary', 8500000, 'salary', 24, type: 'income'),
  series('s5', 'Old loan EMI', 540000, 'bills', 0, paid: 24, remaining: 0),
];

(_Recorder, RecurringApi) api(
  (int, Object?) Function(String method, String path) respond,
) {
  final adapter = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = adapter;
  return (adapter, RecurringApi(ReviewApi(auth: _Auth(), dio: dio)));
}

(int, Object?) Function(String, String) serve({Object? list, Object? detail}) =>
    (method, path) {
      if (method == 'GET' && path.endsWith('/recurring')) {
        return (200, list ?? listJson());
      }
      if (method == 'GET') return (200, detail ?? detailJson());
      if (method == 'DELETE') {
        return (200, {'recurringId': 's1', 'deletedCount': 3});
      }
      if (method == 'POST') {
        return (201, {'id': 't1', 'seriesId': 's9', 'count': 12});
      }
      return (200, {'_id': 'i3', 'installmentStatus': 'paid'});
    };

Widget screen(
  Widget w,
  RecurringApi a, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: w,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [recurringApiProvider.overrideWithValue(a)],
);

void main() {
  final now = DateTime(2026, 10, 24, 15);

  group('models', () {
    test('a series row is read as the server sends it', () {
      final s = RecurringSeries.fromJson(
        series('s1', 'Car EMI', 1850000, 'bills', 3),
      );
      expect(s.id, 's1');
      expect(s.name, 'Car EMI');
      expect(s.amount, 1850000);
      expect(s.isIncome, isFalse);
      expect(s.ended, isFalse);
      expect(s.nextDue, isNotNull);
    });

    test('the name falls back to the note, then the category', () {
      expect(
        RecurringSeries.fromJson({
          ...series('a', '', 100, 'rent', 1),
          'description': 'Flat rent',
        }).name,
        'Flat rent',
      );
      expect(
        RecurringSeries.fromJson({
          ...series('a', '', 100, 'personal_care', 1),
          'description': '',
        }).name,
        'Personal care',
      );
    });

    test('a series with no payment left has ended', () {
      expect(
        RecurringSeries.fromJson(
          series('a', 'x', 1, 'bills', 0, paid: 3, remaining: 0),
        ).ended,
        isTrue,
      );
    });

    test('a row that is not a series is BAD_RESPONSE', () {
      expect(
        () => RecurringSeries.fromJson('x'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
      expect(
        () => RecurringSeries.fromJson({'_id': 1, 'amount': 5}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => Installment.fromJson({'_id': 'i', 'amount': 5}),
        throwsA(isA<ApiException>()),
      );
    });

    test('the detail works out the next payment and what is open', () {
      final d = RecurringDetail.fromJson(detailJson());
      expect(d.installments.length, 5);
      expect(d.paid, 1);
      expect(d.open, 3);
      expect(d.series.remainingCount, 3);
      expect(
        d.series.nextDue!.isBefore(DateTime.now()),
        isTrue,
        reason: 'the overdue one is the next',
      );
      expect(d.remainingAmount, 1850000 * 3);
    });

    test('statuses map to words and open-ness', () {
      expect(InstallmentStatus.parse('paid'), InstallmentStatus.paid);
      expect(InstallmentStatus.parse('whatever'), InstallmentStatus.upcoming);
      expect(InstallmentStatus.overdue.open, isTrue);
      expect(InstallmentStatus.skipped.open, isFalse);
      expect(InstallmentStatus.paid.wire, 'paid');
    });
  });

  group('look', () {
    RecurringSeries at(
      int days, {
      bool income = false,
      int amount = 1000,
      int remaining = 3,
    }) => RecurringSeries.fromJson(
      series(
        's',
        'x',
        amount,
        'bills',
        days,
        type: income ? 'income' : 'expense',
        remaining: remaining,
      ),
    );

    test('series group by their next payment', () {
      expect(bucketOf(at(-1), DateTime.now()), DueBucket.overdue);
      expect(bucketOf(at(0), DateTime.now()), DueBucket.thisWeek);
      expect(bucketOf(at(6), DateTime.now()), DueBucket.thisWeek);
      expect(bucketOf(at(7), DateTime.now()), DueBucket.later);
      expect(bucketOf(at(3, remaining: 0), DateTime.now()), DueBucket.ended);
    });

    test('due text reads in days, then as a date', () {
      final d = DateTime(2026, 10, 24);
      expect(dueText(DateTime(2026, 10, 21), now), '3 days overdue');
      expect(dueText(DateTime(2026, 10, 23), now), '1 day overdue');
      expect(dueText(d, now), 'Due today');
      expect(dueText(DateTime(2026, 10, 25), now), 'Due tomorrow');
      expect(dueText(DateTime(2026, 10, 29), now), 'Due in 5 days');
      expect(dueText(DateTime(2027, 1, 3), now), 'Due 3 Jan 2027');
    });

    test('cadence is a word or an interval', () {
      expect(cadenceText('monthly', 1), 'Monthly');
      expect(cadenceText('daily', 1), 'Daily');
      expect(cadenceText('weekly', 2), 'Every 2 weeks');
      expect(cadenceText('yearly', 1), 'Yearly');
      expect(cadenceText('monthly', 3), 'Every 3 months');
    });

    test('the hero adds what is due by month end, overdue included, and counts income apart', () {
      final today = DateTime(2026, 10, 24);
      RecurringSeries due(
        DateTime d, {
        bool income = false,
        int amount = 1000,
      }) => RecurringSeries.fromJson({
        ...series(
          's',
          'x',
          amount,
          'bills',
          0,
          type: income ? 'income' : 'expense',
        ),
        'nextDue': d.toUtc().toIso8601String(),
      });
      final t = RecurringTotals.of([
        due(DateTime(2026, 10, 20), amount: 500), // overdue
        due(DateTime(2026, 10, 31), amount: 700), // last day of the month
        due(DateTime(2026, 11, 1), amount: 9000), // next month: not counted
        due(DateTime(2026, 10, 28), income: true, amount: 8000),
      ], today);
      expect(t.out, 1200);
      expect(t.incoming, 8000);
      expect(t.payments, 3);
      expect(t.overdue, 1);
    });
  });

  group('realtime', () {
    test('a transactions event reloads an open list; a list nobody opened is left alone', () async {
      var loads = 0;
      final c = ProviderContainer(
        overrides: [
          recurringListProvider.overrideWith((ref) async {
            loads++;
            return <RecurringSeries>[];
          }),
        ],
      );
      addTearDown(c.dispose);
      final d = c.read(realtimeDispatcherProvider);
      d.request([Resource.transactions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 0, reason: 'nobody opened the list');

      c.listen(recurringListProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loads, 1);
      d.request([Resource.transactions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 2);
      d.request([Resource.goals], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 2, reason: 'goals do not move recurring payments');
    });
  });

  group('API', () {
    test('list asks for the series and parses them', () async {
      final (rec, a) = api(serve());
      final list = await a.list();
      expect(list.length, 5);
      expect(rec.calls.single.method, 'GET');
      expect(rec.calls.single.path, '/api/integrations/transactions/recurring');
    });

    test('a list that is not a list is BAD_RESPONSE', () async {
      final (_, a) = api((m, p) => (200, {'oops': true}));
      await expectLater(
        a.list(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
    });

    test(
      'setStatus patches the installment with the status and a key',
      () async {
        final (rec, a) = api(serve());
        await a.setStatus(
          's1',
          'i3',
          InstallmentStatus.paid,
          idempotencyKey: 'k1',
        );
        final c = rec.calls.single;
        expect(c.method, 'PATCH');
        expect(
          c.path,
          '/api/integrations/transactions/recurring/s1/installments/i3',
        );
        expect(c.body, {'status': 'paid'});
        expect(c.key, 'k1');
      },
    );

    test(
      'cancel deletes the series and returns how many payments went',
      () async {
        final (rec, a) = api(serve());
        expect(await a.cancel('s1', idempotencyKey: 'k2'), 3);
        expect(rec.calls.single.method, 'DELETE');
        expect(
          rec.calls.single.path,
          '/api/integrations/transactions/recurring/s1',
        );
        expect(rec.calls.single.key, 'k2');
      },
    );

    test(
      'create sends the recurrence fields; no count means it goes on',
      () async {
        final (rec, a) = api(serve());
        final r = await a.create(
          accountId: 'acc1',
          type: 'expense',
          amount: 1500000,
          category: 'Rent',
          startDate: DateTime.utc(2026, 11, 1),
          frequency: 'monthly',
          label: ' Flat rent ',
          idempotencyKey: 'k3',
        );
        expect(r.seriesId, 's9');
        expect(r.count, 12);
        final c = rec.calls.single;
        expect(c.method, 'POST');
        expect(c.path, '/api/integrations/transactions');
        final b = c.body! as Map;
        expect(b['isRecurring'], true);
        expect(b['recurrenceFrequency'], 'monthly');
        expect(b['recurrenceInterval'], 1);
        expect(b.containsKey('recurrenceCount'), isFalse);
        expect(b['recurrenceLabel'], 'Flat rent');
        expect(b['amount'], 1500000);
        expect(c.key, 'k3');
      },
    );

    test('create with a count sends it', () async {
      final (rec, a) = api(serve());
      await a.create(
        accountId: 'a',
        type: 'expense',
        amount: 100,
        category: 'bills',
        startDate: DateTime.utc(2026, 11, 1),
        frequency: 'weekly',
        interval: 2,
        count: 6,
      );
      final b = rec.calls.single.body! as Map;
      expect(b['recurrenceCount'], 6);
      expect(b['recurrenceInterval'], 2);
    });
  });

  group('list screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'shows the hero and the groups in ${b.name} at ${scale}x text',
          (tester) async {
            usePhone(tester, logical: Size(360, scale > 1 ? 4200 : 1400));
            final (_, a) = api(serve());
            await tester.pumpWidget(
              screen(const RecurringScreen(), a, brightness: b, scale: scale),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Recurring'), findsWidgets);
            expect(find.text('Car EMI'), findsOneWidget);
            expect(find.text('Overdue'), findsOneWidget);
            expect(find.text('This week'), findsOneWidget);
            expect(find.text('Later'), findsOneWidget);
            expect(
              find.text('Ended'),
              findsNWidgets(2),
              reason: 'the heading and the ended card',
            );
          },
        );
      }
    }

    testWidgets(
      'the hero says what is due and flags what is overdue in words',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final (_, a) = api(serve());
        await tester.pumpWidget(screen(const RecurringScreen(), a));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 overdue'), findsOneWidget);
        expect(find.text('3 days overdue'), findsOneWidget);
        expect(find.text('Due in 2 days'), findsOneWidget);
        expect(
          find.text('+₹85,000'),
          findsOneWidget,
          reason: 'income carries a sign',
        );
      },
    );

    testWidgets('hidden balances show dots', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final (_, a) = api(serve());
      await tester.pumpWidget(
        harness(
          screen: const RecurringScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            recurringApiProvider.overrideWithValue(a),
            balanceHiddenProvider.overrideWith(_Hidden.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹25,000'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('an empty list invites the first one and opens the sheet', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api(serve(list: <Object>[]));
      await tester.pumpWidget(screen(const RecurringScreen(), a));
      await tester.pumpAndSettle();
      expect(find.text('No recurring payments'), findsOneWidget);
      await tester.tap(find.text('Add a recurring payment'));
      await tester.pumpAndSettle();
      expect(find.text('New recurring payment'), findsOneWidget);
    });

    testWidgets('loading shows skeletons, not a spinner', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final slow = _Slow();
      final dio = Dio()..httpClientAdapter = slow;
      await tester.pumpWidget(
        screen(
          const RecurringScreen(),
          RecurringApi(ReviewApi(auth: _Auth(), dio: dio)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(RecurringSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      slow.release();
      await tester.pumpAndSettle();
    });

    testWidgets('an error offers Try again', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      var fail = true;
      final (_, a) = api(
        (m, p) => fail
            ? (
                500,
                {
                  'success': false,
                  'error': {'code': 'INTERNAL_ERROR', 'message': ''},
                },
              )
            : (200, listJson()),
      );
      await tester.pumpWidget(screen(const RecurringScreen(), a));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load"), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Car EMI'), findsOneWidget);
    });

    testWidgets('an old server (plain 404) says to update it, never crashes', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api((m, p) => (404, <String, Object?>{}));
      await tester.pumpWidget(screen(const RecurringScreen(), a));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('works with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final (_, a) = api(serve());
      await tester.pumpWidget(
        screen(const RecurringScreen(), a, noAnimations: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Car EMI'), findsOneWidget);
    });
  });

  group('detail screen', () {
    testWidgets('lists every payment with its state in words', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(const RecurringDetailScreen(id: 's1'), a));
      await tester.pumpAndSettle();
      expect(find.text('Car EMI'), findsWidgets);
      expect(find.text('Coming up'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Upcoming'), findsNWidgets(2));
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.textContaining('1 of 5 paid'), findsWidgets);
    });

    for (final b in Brightness.values) {
      testWidgets('fits at 2x text in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final (_, a) = api(serve());
        await tester.pumpWidget(
          screen(
            const RecurringDetailScreen(id: 's1'),
            a,
            brightness: b,
            scale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'marking a payment paid sends the status once with a key, then says so with Undo',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final played = <String>[];
        Haptics.onPlay = played.add;
        addTearDown(() => Haptics.onPlay = null);
        final (rec, a) = api(serve());
        await tester.pumpWidget(
          screen(const RecurringDetailScreen(id: 's1'), a),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Overdue'));
        await tester.pumpAndSettle();
        expect(find.text('Mark as paid'), findsOneWidget);
        expect(find.text('Skip this one'), findsOneWidget);
        await tester.tap(find.text('Mark as paid'));
        await tester.pumpAndSettle();
        final patches = rec.calls.where((c) => c.method == 'PATCH').toList();
        expect(patches.length, 1);
        expect(patches.single.body, {'status': 'paid'});
        expect(patches.single.key, isNotNull);
        expect(patches.single.path, endsWith('/installments/i3'));
        expect(find.text('Marked as paid'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        expect(played, contains('success'));

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        final undo = rec.calls.where((c) => c.method == 'PATCH').last;
        expect(undo.body, {
          'status': 'upcoming',
        }, reason: 'an overdue payment goes back as upcoming');
        expect(undo.key, isNot(patches.single.key));
      },
    );

    testWidgets('skipping sends skipped', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(const RecurringDetailScreen(id: 's1'), a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overdue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip this one'));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH').single.body, {
        'status': 'skipped',
      });
      expect(find.text('Skipped'), findsWidgets);
    });

    testWidgets('a paid payment can be put back', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(const RecurringDetailScreen(id: 's1'), a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paid'));
      await tester.pumpAndSettle();
      expect(find.text('Mark as paid'), findsNothing);
      await tester.tap(find.text('Put back to upcoming'));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH').single.body, {
        'status': 'upcoming',
      });
    });

    testWidgets('a failed change says why and sends nothing more', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (rec, a) = api((m, p) {
        if (m == 'PATCH') {
          return (
            400,
            {
              'success': false,
              'error': {'code': 'VALIDATION_ERROR', 'message': 'Already paid'},
            },
          );
        }
        return serve()(m, p);
      });
      await tester.pumpWidget(screen(const RecurringDetailScreen(id: 's1'), a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overdue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as paid'));
      await tester.pumpAndSettle();
      expect(find.text('Already paid'), findsOneWidget);
      expect(rec.calls.where((c) => c.method == 'PATCH').length, 1);
    });

    testWidgets(
      'stopping asks first, then deletes the series once and goes back',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final (rec, a) = api(serve());
        await tester.pumpWidget(
          screen(const RecurringDetailScreen(id: 's1'), a),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Stop this payment'));
        await tester.tap(find.text('Stop this payment'));
        await tester.pumpAndSettle();
        expect(find.text('Stop "Car EMI"?'), findsOneWidget);
        expect(find.textContaining('cannot be undone'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(rec.calls.where((c) => c.method == 'DELETE'), isEmpty);

        await tester.tap(find.text('Stop this payment'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop it'));
        await tester.pumpAndSettle();
        final deletes = rec.calls.where((c) => c.method == 'DELETE').toList();
        expect(deletes.length, 1);
        expect(deletes.single.key, isNotNull);
        expect(find.text('root'), findsOneWidget, reason: 'it went back');
        expect(find.text('Stopped Car EMI'), findsOneWidget);
      },
    );

    testWidgets('a series that is gone says so', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api(
        (m, p) => (
          404,
          {
            'success': false,
            'error': {'code': 'NOT_FOUND', 'message': 'Series not found'},
          },
        ),
      );
      await tester.pumpWidget(
        screen(const RecurringDetailScreen(id: 'gone'), a),
      );
      await tester.pumpAndSettle();
      expect(find.text('This payment is gone'), findsOneWidget);
    });
  });

  group('new recurring payment sheet', () {
    Future<_Recorder> open(WidgetTester tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (rec, a) = api(serve());
      await tester.pumpWidget(
        screen(const Scaffold(body: RecurringSheet()), a),
      );
      await tester.pumpAndSettle();
      return rec;
    }

    testWidgets('an empty form is refused with a reason and sends nothing', (
      tester,
    ) async {
      final rec = await open(tester);
      await tester.tap(find.text('Add recurring payment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter an amount'), findsOneWidget);
      expect(rec.calls.where((c) => c.method == 'POST'), isEmpty);
    });

    testWidgets('an amount with no category is asked for one', (tester) async {
      await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('recurring-amount')),
        '15000',
      );
      await tester.tap(find.text('Add recurring payment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('category'), findsWidgets);
    });

    testWidgets(
      'a filled form creates the series with an Idempotency-Key and closes on the check',
      (tester) async {
        final rec = await open(tester);
        await tester.enterText(
          find.byKey(const ValueKey('recurring-amount')),
          '15000',
        );
        await tester.enterText(
          find.byKey(const ValueKey('recurring-name')),
          'Flat rent',
        );
        await tester.tap(find.text('Rent'));
        await tester.pump();
        await tester.tap(find.text('Weekly'));
        await tester.pump();
        await tester.tap(find.byTooltip('Repeat more often'));
        await tester.pump();
        await tester.tap(find.text('Add recurring payment'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final posts = rec.calls.where((c) => c.method == 'POST').toList();
        expect(posts.length, 1);
        final b = posts.single.body! as Map;
        expect(b['amount'], 1500000);
        expect(b['category'], 'Rent');
        expect(b['recurrenceFrequency'], 'weekly');
        expect(b['recurrenceInterval'], 2);
        expect(b['recurrenceLabel'], 'Flat rent');
        expect(b['isRecurring'], true);
        expect(
          b['accountId'],
          'acc1',
          reason: 'the first account is chosen for you',
        );
        expect(posts.single.key, isNotNull);
        // The check shows for a beat, then the sheet closes.
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('stopping after a number of payments sends the count', (
      tester,
    ) async {
      final rec = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('recurring-amount')),
        '500',
      );
      await tester.tap(find.text('Rent'));
      await tester.pump();
      await tester.ensureVisible(find.text('Stop after a number of payments'));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Fewer payments'));
      await tester.tap(find.byTooltip('Fewer payments'));
      await tester.pump();
      await tester.tap(find.text('Add recurring payment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        (rec.calls.firstWhere((c) => c.method == 'POST').body!
            as Map)['recurrenceCount'],
        11,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    });

    testWidgets('a server refusal is shown on the sheet and the form stays', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1100));
      final (_, a) = api((m, p) {
        if (m == 'POST') {
          return (
            400,
            {
              'success': false,
              'error': {
                'code': 'VALIDATION_ERROR',
                'message': 'Transaction data is invalid',
              },
            },
          );
        }
        return serve()(m, p);
      });
      await tester.pumpWidget(
        screen(const Scaffold(body: RecurringSheet()), a),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('recurring-amount')),
        '500',
      );
      await tester.tap(find.text('Rent'));
      await tester.pump();
      await tester.tap(find.text('Add recurring payment'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction data is invalid'), findsOneWidget);
      expect(find.text('Add recurring payment'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      testWidgets('fits at 2x text in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final (_, a) = api(serve());
        await tester.pumpWidget(
          screen(
            const Scaffold(body: RecurringSheet()),
            a,
            brightness: b,
            scale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

/// Holds a GET until released, to look at the loading state.
class _Slow implements HttpClientAdapter {
  final _gate = Completer<void>();
  void release() => _gate.complete();

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    await _gate.future;
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': listJson(), 'requestId': 'r'}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

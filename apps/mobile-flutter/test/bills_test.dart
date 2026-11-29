import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/bills_api.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/bills.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/bills/bill_sheet.dart';
import 'package:trace_money/features/bills/bills_look.dart';
import 'package:trace_money/features/bills/bills_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Call {
  _Call(this.method, this.path, this.query, this.body, this.key);
  final String method;
  final String path;
  final String query;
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
        o.uri.query,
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

Map<String, Object?> bill(
  String id,
  String kind,
  String title,
  int amount,
  int days, {
  bool canPay = true,
}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'amount': amount,
  'currency': 'INR',
  'dueDate': _in(days),
  'daysUntil': days,
  'status': days < 0 ? 'overdue' : (days == 0 ? 'due_today' : 'upcoming'),
  'accountId': 'acc1',
  'canMarkPaid': canPay,
  if (kind == 'recurring') 'recurringId': 's1',
  if (kind == 'loan') 'loanId': 'l1',
};

Map<String, Object?> billsJson({bool on = true, int lead = 3}) => {
  'bills': [
    bill('recurring:i1', 'recurring', 'Car EMI', 1850000, -2),
    bill(
      'card:acc2:2026-10-24',
      'card',
      'Axis payment',
      420000,
      0,
      canPay: false,
    ),
    bill('recurring:i2', 'recurring', 'Rent', 2200000, 3),
    bill('loan:l1', 'loan', 'Loan from Asha', 500000, 5),
    bill('recurring:i3', 'recurring', 'Broadband', 99900, 9),
  ],
  'settings': {'enabled': on, 'leadDays': lead},
  'days': 14,
};

const _conflict = {
  'success': false,
  'error': {
    'code': 'VALIDATION_ERROR',
    'message': 'Already paid',
    'reason': 'ALREADY_PAID',
  },
  'requestId': 'r',
};

(_Recorder, BillsApi, RecurringApi) api(
  (int, Object?) Function(String method, String path) respond,
) {
  final adapter = _Recorder(respond);
  final review = ReviewApi(
    auth: _Auth(),
    dio: Dio()..httpClientAdapter = adapter,
  );
  return (adapter, BillsApi(review), RecurringApi(review));
}

(int, Object?) Function(String, String) serve({
  Object? data,
  (int, Object?)? pay,
  (int, Object?)? settings,
}) => (method, path) {
  if (method == 'GET') return (200, data ?? billsJson());
  if (path.endsWith('/pay')) {
    return pay ??
        (
          200,
          {'id': 'x', 'kind': 'recurring', 'paid': true, 'amount': 1850000},
        );
  }
  if (path.endsWith('/settings')) {
    return settings ?? (200, {'enabled': false, 'leadDays': 3});
  }
  return (200, {'_id': 'i1', 'installmentStatus': 'upcoming'});
};

Widget screen(
  BillsApi a,
  RecurringApi r, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  Widget? child,
}) => harness(
  screen: child ?? const BillsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    billsApiProvider.overrideWithValue(a),
    recurringApiProvider.overrideWithValue(r),
  ],
);

void main() {
  group('models', () {
    test('a bill is read as the server sends it', () {
      final b = Bill.fromJson(
        bill('recurring:i1', 'recurring', 'Car EMI', 1850000, -2),
      );
      expect(b.kind, BillKind.recurring);
      expect(b.title, 'Car EMI');
      expect(b.amount, 1850000);
      expect(b.daysUntil, -2);
      expect(b.status, BillStatus.overdue);
      expect(b.overdue, isTrue);
      expect(b.canMarkPaid, isTrue);
      expect(b.recurringId, 's1');
      expect(b.installmentId, 'i1');
      final loan = Bill.fromJson(bill('loan:l1', 'loan', 'Loan', 100, 4));
      expect(loan.kind, BillKind.loan);
      expect(loan.installmentId, isNull);
      expect(
        Bill.fromJson(
          bill('card:a:2026-10-24', 'card', 'C', 1, 0, canPay: false),
        ).canMarkPaid,
        isFalse,
      );
    });

    test('a row with no id or no date is a bad response, not a crash', () {
      expect(
        () => Bill.fromJson({'kind': 'loan', 'dueDate': _in(1)}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => Bill.fromJson({'id': 'x', 'dueDate': 'nope'}),
        throwsA(isA<ApiException>()),
      );
      expect(() => Bill.fromJson('text'), throwsA(isA<ApiException>()));
      expect(
        () => BillsResult.fromJson({'settings': {}}),
        throwsA(isA<ApiException>()),
      );
    });

    test('a nameless bill gets a plain title', () {
      expect(
        Bill.fromJson({...bill('loan:l', 'loan', '', 1, 1)}).title,
        'Bill',
      );
    });

    test('the result is sorted soonest first and carries the settings', () {
      final r = BillsResult.fromJson(billsJson(lead: 40));
      expect(r.bills.map((b) => b.title), [
        'Car EMI',
        'Axis payment',
        'Rent',
        'Loan from Asha',
        'Broadband',
      ]);
      expect(
        r.settings,
        const BillSettings(enabled: true, leadDays: 14),
        reason: 'lead time is held to 1 to 14',
      );
      expect(r.days, 14);
      final off = BillsResult.fromJson({'bills': <Object>[]});
      expect(off.settings, const BillSettings());
      expect(off.settings.enabled, isFalse);
      expect(off.days, 14);
    });

    test('buckets and totals', () {
      final r = BillsResult.fromJson(billsJson());
      expect(r.bills.map(billBucket), [
        BillBucket.overdue,
        BillBucket.today,
        BillBucket.thisWeek,
        BillBucket.thisWeek,
        BillBucket.later,
      ]);
      final t = BillTotals.of(r.bills);
      expect(t.total, 1850000 + 420000 + 2200000 + 500000 + 99900);
      expect(t.count, 5);
      expect(t.overdue, 1);
      expect(t.overdueAmount, 1850000);
      expect(t.soon, 2, reason: 'today and in 3 days, not the overdue one');
      final none = BillTotals.of(const []);
      expect((none.total, none.count, none.overdue, none.soon), (0, 0, 0, 0));
    });
  });

  group('look', () {
    test('due text', () {
      expect(dueText(-5), '5 days overdue');
      expect(dueText(-1), '1 day overdue');
      expect(dueText(0), 'Due today');
      expect(dueText(1), 'Due tomorrow');
      expect(dueText(9), 'Due in 9 days');
    });

    test('lead text, labels and dates', () {
      expect(leadText(1), '1 day before');
      expect(leadText(3), '3 days before');
      expect(kindLabel(BillKind.card), 'Card statement');
      expect(billSection(BillBucket.thisWeek), 'This week');
      final now = DateTime(2026, 10, 24);
      expect(fullDate(DateTime(2026, 10, 31), now), 'Sat, 31 Oct');
      expect(fullDate(DateTime(2027, 1, 2), now), 'Sat, 2 Jan 2027');
      expect(dayNumber(DateTime(2026, 10, 3)), '3');
      expect(monthShort(DateTime(2026, 10, 3)), 'Oct');
    });
  });

  group('realtime', () {
    test('a loans or transactions event reloads an open list; a list nobody opened is left alone', () async {
      var loads = 0;
      final c = ProviderContainer(
        overrides: [
          billsProvider.overrideWith((ref) async {
            loads++;
            return BillsResult.fromJson(billsJson());
          }),
        ],
      );
      addTearDown(c.dispose);
      final d = c.read(realtimeDispatcherProvider);
      d.request([Resource.loans], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 0, reason: 'nobody opened the list');

      c.listen(billsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loads, 1);
      d.request([
        Resource.transactions,
      ], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 2);
      d.request([Resource.statements], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 3);
      d.request([Resource.goals], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 3, reason: 'goals do not move bills');
    });
  });

  group('API', () {
    test(
      'list asks for the window and parses the bills and settings',
      () async {
        final (rec, a, _) = api(serve());
        final r = await a.list();
        expect(rec.calls.single.method, 'GET');
        expect(rec.calls.single.path, '/api/integrations/bills');
        expect(rec.calls.single.query, 'days=14');
        expect(r.bills, hasLength(5));
        expect((await a.list(days: 30)), isA<BillsResult>());
        expect(rec.calls.last.query, 'days=30');
      },
    );

    test(
      'pay encodes the id, sends the key, and names the account when given',
      () async {
        final (rec, a, _) = api(serve());
        final paid = await a.pay('recurring:i1', idempotencyKey: 'k1');
        expect(paid, 1850000);
        final c = rec.calls.single;
        expect(c.method, 'POST');
        expect(c.path, '/api/integrations/bills/recurring%3Ai1/pay');
        expect(c.key, 'k1');
        expect(
          c.body,
          anyOf(isNull, isEmpty),
          reason: 'recurring payments are paid in full, nothing to say',
        );
        await a.pay('loan:l1', accountId: 'acc1', idempotencyKey: 'k2');
        expect(rec.calls.last.body, {'accountId': 'acc1'});
        expect(rec.calls.last.key, 'k2');
      },
    );

    test('settings send only what changed, with a key', () async {
      final (rec, a, _) = api(
        serve(settings: (200, {'enabled': true, 'leadDays': 5})),
      );
      final s = await a.saveSettings(leadDays: 5, idempotencyKey: 'k');
      expect(rec.calls.single.method, 'PATCH');
      expect(rec.calls.single.path, '/api/integrations/bills/settings');
      expect(rec.calls.single.body, {'leadDays': 5});
      expect(rec.calls.single.key, 'k');
      expect(s, const BillSettings(enabled: true, leadDays: 5));
      await a.saveSettings(enabled: false);
      expect(rec.calls.last.body, {'enabled': false});
      expect(
        rec.calls.last.key,
        isNotNull,
        reason: 'a key is made when none is given',
      );
    });

    test('a refusal carries the server reason and reads in words', () async {
      final (_, a, _) = api(serve(pay: (400, _conflict)));
      try {
        await a.pay('recurring:i1', idempotencyKey: 'k');
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.reason, 'ALREADY_PAID');
        expect(billErrorText(e), contains('already paid'));
      }
      expect(
        billErrorText(
          const ApiException(
            code: 'VALIDATION_ERROR',
            message: '',
            reason: 'NOT_PAYABLE',
          ),
        ),
        contains("can't be marked paid"),
      );
      expect(
        billErrorText(
          const ApiException(
            code: 'VALIDATION_ERROR',
            message: '',
            reason: 'INVALID_BILL',
          ),
        ),
        contains('no longer'),
      );
      expect(
        billErrorText(
          const ApiException(code: 'BAD_RESPONSE', message: '', status: 404),
        ),
        contains('Update the server'),
      );
      expect(billErrorText(StateError('x')), contains("Couldn't mark it paid"));
    });
  });

  group('list screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'shows the hero and the groups in ${b.name} at ${scale}x text',
          (tester) async {
            usePhone(tester, logical: Size(360, scale > 1 ? 4600 : 1500));
            final (_, a, r) = api(serve());
            await tester.pumpWidget(screen(a, r, brightness: b, scale: scale));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Bills'), findsWidgets);
            expect(find.text('Overdue'), findsOneWidget);
            expect(find.text('Today'), findsOneWidget);
            expect(find.text('This week'), findsOneWidget);
            expect(find.text('Later'), findsOneWidget);
            expect(find.text('Car EMI'), findsOneWidget);
            expect(find.text('Reminders on'), findsOneWidget);
          },
        );
      }
    }

    testWidgets('the hero says what is due and flags what is late in words', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (_, a, r) = api(serve());
      await tester.pumpWidget(screen(a, r));
      await tester.pumpAndSettle();
      expect(find.text('Due now, 1 overdue'), findsOneWidget);
      expect(find.text('₹50,699'), findsOneWidget);
      expect(find.text('5 bills, ₹18,500 overdue'), findsOneWidget);
      expect(find.text('2 days overdue'), findsOneWidget);
      expect(find.text('Due today'), findsOneWidget);
      expect(find.text('Due in 3 days'), findsOneWidget);
      expect(find.text('Card statement'), findsOneWidget);
    });

    testWidgets(
      'with nothing late the hero names the window and the next three days',
      (tester) async {
        usePhone(tester, logical: const Size(360, 900));
        final data = {
          ...billsJson(),
          'bills': [
            bill('recurring:i2', 'recurring', 'Rent', 2200000, 3),
            bill('recurring:i3', 'recurring', 'Broadband', 99900, 9),
          ],
        };
        final (_, a, r) = api(serve(data: data));
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        expect(find.text('Due in the next 14 days'), findsOneWidget);
        expect(find.text('2 bills, 1 in the next 3 days'), findsOneWidget);
      },
    );

    testWidgets('hidden balances show dots', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (_, a, r) = api(serve());
      await tester.pumpWidget(
        harness(
          screen: const BillsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            billsApiProvider.overrideWithValue(a),
            balanceHiddenProvider.overrideWith(_Hidden.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹50,699'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(r, isNotNull);
    });

    testWidgets(
      'an empty list says what shows here and offers the reminder setting',
      (tester) async {
        usePhone(tester, logical: const Size(360, 900));
        final (_, a, r) = api(
          serve(
            data: {
              'bills': <Object>[],
              'settings': {'enabled': false, 'leadDays': 3},
              'days': 14,
            },
          ),
        );
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        expect(find.text('No bills coming up'), findsOneWidget);
        await tester.tap(find.text('Set up reminders'));
        await tester.pumpAndSettle();
        expect(find.text('Bill reminders'), findsOneWidget);
      },
    );

    testWidgets('loading shows skeletons, not a spinner', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, _, r) = api(serve());
      final never = Completer<BillsResult>();
      await tester.pumpWidget(
        harness(
          screen: const BillsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            billsProvider.overrideWith((ref) => never.future),
            recurringApiProvider.overrideWithValue(r),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BillsSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('an error offers Try again', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      var fail = true;
      final (_, a, r) = api(
        (m, p) => fail
            ? (
                500,
                {
                  'success': false,
                  'error': {'code': 'INTERNAL_ERROR', 'message': ''},
                },
              )
            : (200, billsJson()),
      );
      await tester.pumpWidget(screen(a, r));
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
      final (_, a, r) = api((m, p) => (404, <String, Object?>{}));
      await tester.pumpWidget(screen(a, r));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('works with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (_, a, r) = api(serve());
      await tester.pumpWidget(screen(a, r, noAnimations: true));
      await tester.pumpAndSettle();
      expect(find.text('Car EMI'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('paying a bill', () {
    testWidgets(
      'a recurring bill is paid once with a key, then says so with Undo that puts it back',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final played = <String>[];
        Haptics.onPlay = played.add;
        addTearDown(() => Haptics.onPlay = null);
        final (rec, a, r) = api(serve());
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car EMI'));
        await tester.pumpAndSettle();
        expect(find.text('Recurring'), findsWidgets);
        expect(find.text('Mark as paid'), findsOneWidget);
        expect(
          find.text('Paid from'),
          findsNothing,
          reason: 'only loans can name an account',
        );
        await tester.tap(find.text('Mark as paid'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        final posts = rec.calls.where((c) => c.method == 'POST').toList();
        expect(posts, hasLength(1));
        expect(posts.single.path, endsWith('/bills/recurring%3Ai1/pay'));
        expect(posts.single.key, isNotNull);
        expect(posts.single.body, anyOf(isNull, isEmpty));
        expect(find.text('Car EMI marked as paid'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        expect(played, contains('success'));

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        final undo = rec.calls.where((c) => c.method == 'PATCH').single;
        expect(undo.path, endsWith('/recurring/s1/installments/i1'));
        expect(undo.body, {'status': 'upcoming'});
        expect(undo.key, isNot(posts.single.key));
      },
    );

    testWidgets('a loan can name the account the money left from', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (rec, a, r) = api(serve());
      await tester.pumpWidget(screen(a, r));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Loan from Asha'));
      await tester.pumpAndSettle();
      expect(find.text('Paid from'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      await tester.tap(find.text('Paid from'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('HDFC Savings'));
      await tester.pumpAndSettle();
      expect(find.text('HDFC Savings'), findsOneWidget);
      await tester.tap(find.text('Mark as paid'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final post = rec.calls.where((c) => c.method == 'POST').single;
      expect(post.path, endsWith('/bills/loan%3Al1/pay'));
      expect(post.body, {'accountId': 'acc1'});
      expect(find.text('Loan from Asha marked as paid'), findsOneWidget);
      expect(
        find.text('Undo'),
        findsNothing,
        reason: 'a repayment cannot be put back from here',
      );
    });

    testWidgets(
      'a card statement points at the card instead of offering to pay',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final (rec, a, r) = api(serve());
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Axis payment'));
        await tester.pumpAndSettle();
        expect(find.text('Card statement'), findsWidgets);
        expect(find.text('Mark as paid'), findsNothing);
        expect(find.text('Open credit cards'), findsOneWidget);
        expect(rec.calls.where((c) => c.method == 'POST'), isEmpty);
      },
    );

    testWidgets(
      'a bill that was already paid says so, stays open and reloads the list',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final (rec, a, r) = api(serve(pay: (400, _conflict)));
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Car EMI'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mark as paid'));
        await tester.pumpAndSettle();
        expect(find.textContaining('already paid'), findsOneWidget);
        expect(
          find.text('Mark as paid'),
          findsOneWidget,
          reason: 'the sheet stays so the person sees why',
        );
        expect(
          rec.calls.where((c) => c.method == 'GET').length,
          greaterThan(1),
          reason: 'the stale list is reloaded',
        );
      },
    );

    for (final b in Brightness.values) {
      testWidgets('the sheet fits at 2x text in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 4600));
        final (_, a, r) = api(serve());
        await tester.pumpWidget(screen(a, r, brightness: b, scale: 2));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Loan from Asha'));
        await tester.pumpAndSettle();
        expect(find.text('Mark as paid'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('reminder settings', () {
    testWidgets(
      'the strip opens the sheet; Save waits for a change and sends only that',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final (rec, a, r) = api(
          serve(settings: (200, {'enabled': true, 'leadDays': 4})),
        );
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reminders on'));
        await tester.pumpAndSettle();
        expect(find.text('Bill reminders'), findsOneWidget);
        expect(find.text('3 days before'), findsWidgets);
        final save = find.widgetWithText(FilledButton, 'Save');
        expect(
          tester.widget<FilledButton>(save).onPressed,
          isNull,
          reason: 'nothing changed yet',
        );
        await tester.tap(find.byTooltip('One day earlier'));
        await tester.pumpAndSettle();
        expect(find.text('4 days before'), findsWidgets);
        await tester.tap(save);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        final patch = rec.calls.where((c) => c.method == 'PATCH').single;
        expect(patch.body, {'leadDays': 4});
        expect(patch.key, isNotNull);
        expect(
          find.textContaining('Reminders on, 4 days before'),
          findsOneWidget,
        );
      },
    );

    testWidgets('switching reminders off sends enabled false', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (rec, a, r) = api(serve());
      await tester.pumpWidget(screen(a, r));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminders on'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Reminders are off'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH').single.body, {
        'enabled': false,
      });
      expect(find.text('Reminders off'), findsOneWidget);
    });

    testWidgets('the days stop at 1 and 14', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final (_, a, r) = api(serve(data: billsJson(lead: 14)));
      await tester.pumpWidget(screen(a, r));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminders on'));
      await tester.pumpAndSettle();
      expect(find.text('14 days before'), findsWidgets);
      final plus = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, LucideIcons.plus),
      );
      expect(plus.onPressed, isNull, reason: '14 is the most');
    });

    testWidgets(
      'a server that cannot save says to update it and the sheet stays',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final (_, a, r) = api(
          (m, p) =>
              m == 'GET' ? (200, billsJson()) : (404, <String, Object?>{}),
        );
        await tester.pumpWidget(screen(a, r));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reminders on'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('One day later'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Update the server'), findsOneWidget);
        expect(find.text('Bill reminders'), findsOneWidget);
      },
    );

    for (final b in Brightness.values) {
      testWidgets('the settings sheet fits at 2x text in ${b.name}', (
        tester,
      ) async {
        usePhone(tester, logical: const Size(360, 1400));
        final (_, a, r) = api(serve());
        await tester.pumpWidget(screen(a, r, brightness: b, scale: 2));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reminders on'));
        await tester.pumpAndSettle();
        expect(find.text('Bill reminders'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Plan tile', () {
    test('Bills is a ready tool on the Plan tab', () {
      final bills = planGroups
          .expand((g) => g.entries)
          .firstWhere((e) => e.section == PlanSection.bills);
      expect(bills.route, '/plan/bills');
      expect(bills.ready, isTrue);
    });

    testWidgets('the tile shows what is due and that something is overdue', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      final (_, a, r) = api(serve());
      await tester.pumpWidget(screen(a, r, child: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Bills'), findsOneWidget);
      expect(find.text('₹50,699'), findsOneWidget);
      expect(find.text('1 overdue'), findsOneWidget);
    });
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

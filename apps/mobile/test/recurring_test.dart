import 'package:trace_money/shared/sheet_kit.dart';
import 'package:trace_money/shared/widgets/pills.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transactions_api.dart' show localDateOf;
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/recurring/recurring_screen.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

String day(int add) {
  final n = DateTime.now();
  return localDateOf(DateTime(n.year, n.month, n.day + add));
}

Map<String, dynamic> seriesJson(
  String id, {
  String? nextDue = 'x',
  String type = 'expense',
  int amount = 99900,
  String? payee = 'Netflix',
  String? categoryId = 'cat-food',
  String? toAccountId,
  bool paused = false,
  bool autoPost = false,
  int every = 1,
  String unit = 'month',
  String start = '2026-01-01',
  String? end,
}) => {
  'id': id,
  'type': type,
  'amount': amount,
  'accountId': 'acc1',
  'toAccountId': toAccountId,
  'categoryId': type == 'transfer' ? null : categoryId,
  'payee': payee,
  'note': null,
  'every': every,
  'unit': unit,
  'startDate': start,
  'endDate': end,
  'nextDue': nextDue == 'x' ? day(10) : nextDue,
  'autoPost': autoPost,
  'paused': paused,
  'createdAt': 1,
  'updatedAt': 1,
};

RecurringSeries series(
  String id, {
  String? nextDue = 'x',
  bool paused = false,
  String? payee = 'Netflix',
}) => RecurringSeries.fromJson(
  seriesJson(id, nextDue: nextDue, paused: paused, payee: payee),
);

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'session=k');
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

(_Recorder, RecurringApi) api((int, Object?) Function(RequestOptions) respond) {
  final adapter = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = adapter;
  return (adapter, RecurringApi(ReviewApi(auth: _Auth(), dio: dio)));
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

void main() {
  group('model and helpers', () {
    test('a series parses and a bad row is BAD_RESPONSE', () {
      final s = RecurringSeries.fromJson(
        seriesJson(
          'a',
          nextDue: '2026-12-20',
          autoPost: true,
          end: '2027-01-01',
        ),
      );
      expect(s.amount, 99900);
      expect(s.autoPost, isTrue);
      expect(s.endDate, '2027-01-01');
      expect(s.label, 'Netflix');
      expect(
        RecurringSeries.fromJson(seriesJson('a', nextDue: null)).nextDue,
        isNull,
      );
      expect(
        () => RecurringSeries.fromJson({'id': 'a'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => RecurringSeries.fromJson('nope'),
        throwsA(isA<ApiException>()),
      );
      expect(
        RecurringSeries.fromJson(seriesJson('a', payee: ' ')).label,
        isNull,
      );
    });

    test('words for the repeat rule and the schedule', () {
      expect(repeatLabel(1, 'month'), 'Every month');
      expect(repeatLabel(2, 'week'), 'Every 2 weeks');
      expect(shortDate('2026-01-01', today: '2026-12-09'), '1 Jan');
      expect(shortDate('2027-01-01', today: '2026-12-09'), '1 Jan 2027');
      const today = '2026-12-09';
      RecurringSeries s(String? next, {bool paused = false}) =>
          RecurringSeries.fromJson(
            seriesJson('a', nextDue: next, paused: paused),
          );
      expect(
        scheduleLine(s('2027-01-01'), today: today),
        'Every month · next 1 Jan 2027',
      );
      expect(
        scheduleLine(s('2026-12-20'), today: today),
        'Every month · next 20 Dec',
      );
      expect(
        scheduleLine(s('2026-12-09'), today: today),
        'Every month · due today',
      );
      expect(
        scheduleLine(s('2026-12-01'), today: today),
        'Every month · was due 1 Dec',
      );
      expect(
        scheduleLine(s('2026-12-01', paused: true), today: today),
        'Every month · next 1 Dec',
      );
      expect(scheduleLine(s(null), today: today), 'Every month · ended');
    });

    test('state: ended wins over paused, due includes overdue', () {
      const today = '2026-12-09';
      RecurringState st(String? next, {bool paused = false}) =>
          RecurringSeries.fromJson(
            seriesJson('a', nextDue: next, paused: paused),
          ).stateOn(today);
      expect(st('2026-12-09'), RecurringState.due);
      expect(st('2026-11-01'), RecurringState.due);
      expect(st('2026-12-10'), RecurringState.upcoming);
      expect(st('2026-11-01', paused: true), RecurringState.paused);
      expect(st(null, paused: true), RecurringState.ended);
    });

    test('groups sort soonest first and put ended last', () {
      const today = '2026-12-09';
      final g = RecurringGroups.of([
        series('late', nextDue: '2027-02-01'),
        series('soon', nextDue: '2026-12-20'),
        series('due2', nextDue: '2026-12-09'),
        series('due1', nextDue: '2026-12-01'),
        series('p', nextDue: '2026-12-12', paused: true),
        series('end', nextDue: null),
      ], today);
      expect(g.due.map((s) => s.id), ['due1', 'due2']);
      expect(g.upcoming.map((s) => s.id), ['soon', 'late']);
      expect(g.paused.map((s) => s.id), ['p']);
      expect(g.ended.map((s) => s.id), ['end']);
      expect(g.isEmpty, isFalse);
      expect(RecurringGroups.of(const [], today).isEmpty, isTrue);
    });

    test(
      'due this week: overdue to +7 days, no paused or ended, at most five',
      () {
        const today = '2026-12-09';
        expect(addDaysTo('2026-12-30', 7), '2027-01-06');
        final list = [
          series('over', nextDue: '2026-12-01'),
          series('edge', nextDue: '2026-12-16'),
          series('past', nextDue: '2026-12-17'),
          series('paused', nextDue: '2026-12-10', paused: true),
          series('ended', nextDue: null),
        ];
        expect(dueThisWeek(list, today).map((s) => s.id), ['over', 'edge']);
        final many = [
          for (var i = 0; i < 8; i++)
            series('s$i', nextDue: '2026-12-${10 + i % 5}'),
        ];
        expect(dueThisWeek(many, today), hasLength(5));
        expect(dueThisWeek(const [], today), isEmpty);
        expect(dueNowCount(list, today), 1);
        expect(soonestDue(list), '2026-12-01');
        expect(soonestDue([series('p', paused: true)]), isNull);
      },
    );

    test('field issues by path; none for other errors', () {
      const e = ApiException(
        code: 'VALIDATION_ERROR',
        message: 'x',
        details: {
          'issues': [
            {
              'path': 'endDate',
              'message': 'The end date is before the start date.',
            },
            {'path': 'endDate', 'message': 'second'},
          ],
        },
      );
      expect(fieldIssues(e), {
        'endDate': 'The end date is before the start date.',
      });
      expect(fieldIssues(const ApiException(code: 'X', message: '')), isEmpty);
      expect(fieldIssues('nope'), isEmpty);
    });
  });

  group('RecurringApi', () {
    test(
      'list, create, update, delete, post and skip hit the right routes',
      () async {
        final (rec, a) = api((o) {
          if (o.method == 'GET') {
            return (
              200,
              {
                'items': [seriesJson('a'), seriesJson('b', nextDue: null)],
              },
            );
          }
          if (o.method == 'DELETE') return (204, null);
          if (o.path.endsWith('/post')) {
            return (
              200,
              {
                'transaction': {'id': 't'},
                'series': seriesJson('a'),
              },
            );
          }
          return (
            o.method == 'POST' && o.uri.path == '/api/recurring' ? 201 : 200,
            seriesJson('a'),
          );
        });
        final items = await a.list();
        expect(items.map((s) => s.id), ['a', 'b']);
        await a.create(
          id: 'u1',
          type: 'expense',
          amount: 500,
          accountId: 'acc1',
          categoryId: 'cat-food',
          toAccountId: 'ignored',
          payee: ' Gym ',
          every: 2,
          unit: 'week',
          startDate: '2026-12-10',
        );
        final body = rec.calls[1].data as Map;
        expect(rec.calls[1].method, 'POST');
        expect(body['id'], 'u1');
        expect(body['categoryId'], 'cat-food');
        expect(body.containsKey('toAccountId'), isFalse);
        expect(body['payee'], 'Gym');
        expect(body['every'], 2);
        expect(body['endDate'], isNull);
        expect(body['autoPost'], isFalse);
        await a.create(
          type: 'transfer',
          amount: 500,
          accountId: 'acc1',
          toAccountId: 'acc2',
          categoryId: 'ignored',
          every: 1,
          unit: 'month',
          startDate: '2026-12-10',
        );
        final t = rec.calls[2].data as Map;
        expect(t['toAccountId'], 'acc2');
        expect(t.containsKey('categoryId'), isFalse);
        expect(t['id'], isA<String>());
        await a.update('a', {'paused': true});
        expect(rec.calls[3].method, 'PATCH');
        expect(rec.calls[3].uri.path, '/api/recurring/a');
        expect(rec.calls[3].data, {'paused': true});
        await a.delete('a');
        expect(rec.calls[4].method, 'DELETE');
        final p = await a.post('a');
        expect(p.posted, isTrue);
        expect(rec.calls[5].uri.path, '/api/recurring/a/post');
        await a.skip('a');
        expect(rec.calls[6].uri.path, '/api/recurring/a/skip');
      },
    );

    test(
      'post answers posted false when the occurrence was already added',
      () async {
        final (_, a) = api(
          (o) => (200, {'transaction': null, 'series': seriesJson('a')}),
        );
        expect((await a.post('a')).posted, isFalse);
      },
    );

    test('a list without items is BAD_RESPONSE', () async {
      final (_, a) = api((o) => (200, {'nope': 1}));
      await expectLater(a.list(), throwsA(isA<ApiException>()));
    });
  });

  group('provider refresh', () {
    test('realtime transactions events reload the list', () async {
      var fetches = 0;
      final c = ProviderContainer(
        overrides: [
          recurringProvider.overrideWith((ref) async {
            fetches++;
            return <RecurringSeries>[];
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(recurringProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fetches, 1);
      c.read(realtimeDispatcherProvider).request([
        'transactions',
      ], delay: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fetches, 2);
      c.read(realtimeDispatcherProvider).request([
        'accounts',
      ], delay: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fetches, 2, reason: 'an accounts event alone leaves it');
    });
  });

  group('screen', () {
    Future<void> pump(
      WidgetTester tester,
      FutureOr<List<RecurringSeries>> Function() load, {
      bool hidden = false,
      double scale = 1,
      Brightness brightness = Brightness.light,
      RecurringApi? recurringApi,
    }) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const RecurringScreen(),
          brightness: brightness,
          textScale: scale,
          native: FakeNative(),
          extra: [
            recurringProvider.overrideWith((ref) async => load()),
            if (recurringApi != null)
              recurringApiProvider.overrideWithValue(recurringApi),
            if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    final mixed = [
      series('due', nextDue: day(-1), payee: 'Rent'),
      series('soon', nextDue: day(3), payee: 'Netflix'),
      series('p', nextDue: day(5), paused: true, payee: 'Gym'),
      series('end', nextDue: null, payee: 'Old loan'),
    ];

    testWidgets('shows the four groups with names and words', (tester) async {
      await pump(tester, () => mixed);
      for (final h in ['Due now', 'Coming up', 'Paused', 'Ended']) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.text('Rent'), findsOneWidget);
      expect(find.textContaining('Every month · was due'), findsOneWidget);
      expect(find.textContaining('Every month · next'), findsWidgets);
      expect(find.text('Waits for you'), findsWidgets);
      expect(find.byKey(const ValueKey('add-due')), findsOneWidget);
      expect(find.byKey(const ValueKey('skip-due')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-soon')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a series that adds itself says so; a transfer reads Transfer',
      (tester) async {
        await pump(
          tester,
          () => [
            RecurringSeries.fromJson(seriesJson('a', autoPost: true)),
            RecurringSeries.fromJson(
              seriesJson(
                't',
                type: 'transfer',
                toAccountId: 'acc2',
                payee: null,
              ),
            ),
          ],
        );
        expect(find.text('Adds itself'), findsOneWidget);
        expect(find.text('Moved'), findsOneWidget);
      },
    );

    testWidgets('a row with no payee shows its category name', (tester) async {
      await pump(
        tester,
        () => [
          RecurringSeries.fromJson(
            seriesJson('a', payee: null, categoryId: 'cat-rent'),
          ),
        ],
      );
      expect(find.text('Rent'), findsOneWidget);
    });

    testWidgets('loading shows skeletons', (tester) async {
      usePhone(tester);
      final never = Completer<List<RecurringSeries>>();
      await tester.pumpWidget(
        harness(
          screen: const RecurringScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [recurringProvider.overrideWith((ref) => never.future)],
        ),
      );
      await tester.pump();
      // For the first 300 ms (no flash on a fast answer) the skeleton is laid out but invisible, then it shows.
      expect(tester.widget<Visibility>(find.byType(Visibility)).visible, isFalse);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.bySemanticsLabel('Loading bills'), findsOneWidget);
      expect(find.text('Due now'), findsNothing);
    });

    testWidgets('empty invites the first one and opens the sheet', (
      tester,
    ) async {
      await pump(tester, () => <RecurringSeries>[]);
      expect(find.text('Nothing repeats yet'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add one'));
      await tester.pumpAndSettle();
      expect(find.text('New bill'), findsOneWidget);
    });

    testWidgets('an error says so and Retry reloads', (tester) async {
      var fail = true;
      await pump(tester, () {
        if (fail) throw const ApiException(code: 'NETWORK', message: '');
        return [series('a')];
      });
      expect(find.text("Couldn't load your bills"), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Netflix'), findsOneWidget);
    });

    testWidgets('Hide balance masks every amount', (tester) async {
      await pump(tester, () => mixed, hidden: true);
      expect(find.textContaining('999'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('Add posts the next occurrence and says so', (tester) async {
      final (rec, a) = api((o) {
        if (o.path.endsWith('/post')) {
          return (
            200,
            {
              'transaction': {'id': 't'},
              'series': seriesJson('due'),
            },
          );
        }
        return (200, {'items': []});
      });
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('add-due')));
      await tester.pumpAndSettle();
      expect(rec.calls.first.uri.path, '/api/recurring/due/post');
      // The due date the person saw goes with the post, so a repeat can never add next month's.
      expect(rec.calls.first.headers['X-Occurrence'], isNotNull);
      expect(find.textContaining('Added'), findsOneWidget);
    });

    testWidgets('Skip moves it on with a plain snackbar', (tester) async {
      final (rec, a) = api((o) => (200, seriesJson('due')));
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('skip-due')));
      await tester.pumpAndSettle();
      expect(rec.calls.first.uri.path, '/api/recurring/due/skip');
      expect(find.text('Skipped Rent this time'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('Skip is retried after a server error with the same Idempotency-Key', (tester) async {
      var n = 0;
      final (rec, a) = api((o) => ++n == 1 ? (500, {'code': 'INTERNAL_ERROR', 'message': 'x'}) : (200, seriesJson('due')));
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('skip-due')));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await tester.pumpAndSettle();
      final skips = rec.calls.where((c) => c.uri.path == '/api/recurring/due/skip').toList();
      expect(skips, hasLength(2));
      expect(skips[0].headers['Idempotency-Key'], isNotNull);
      expect(skips[0].headers['Idempotency-Key'], skips[1].headers['Idempotency-Key']);
      expect(skips[0].headers['X-Occurrence'], isNotNull);
      expect(skips[0].headers['X-Occurrence'], skips[1].headers['X-Occurrence']);
      expect(find.text('Skipped Rent this time'), findsOneWidget);
    });

    testWidgets('a skip answered 409 with the series says it already moved on and reloads', (tester) async {
      final (rec, a) = api((o) => (409, {'code': 'CONFLICT', 'message': 'x', 'current': seriesJson('due')}));
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('skip-due')));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.uri.path.endsWith('/skip')), hasLength(1), reason: 'a refusal is not retried');
      expect(find.text('This one already moved on. Showing the latest.'), findsOneWidget);
    });

    testWidgets('a skip answered 409 with no series shows the server words, never "Skipped"', (tester) async {
      final (rec, a) = api((o) => (409, {'code': 'CONFLICT', 'message': 'Already added.'}));
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('skip-due')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Skipped'), findsNothing);
      expect(rec.calls.where((c) => c.uri.path.endsWith('/skip')), hasLength(1));
    });

    testWidgets('a failed Add shows the reason', (tester) async {
      final (_, a) = api(
        (o) => (500, {'code': 'INTERNAL_ERROR', 'message': 'x'}),
      );
      await pump(tester, () => mixed, recurringApi: a);
      await tester.tap(find.byKey(const ValueKey('add-due')));
      // A server error is retried (1, 2 and 4 seconds) before the reason shows.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 3));
      }
      await tester.pumpAndSettle();
      expect(find.text('The server had a problem. Try again.'), findsOneWidget);
    });

    testWidgets('opening a row opens the edit sheet with Pause and Delete', (
      tester,
    ) async {
      await pump(tester, () => mixed);
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(find.text('Edit bill'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    for (final (brightness, scale) in variants) {
      testWidgets('fits at ${scale}x text in $brightness', (tester) async {
        await pump(tester, () => mixed, scale: scale, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('Due now'), findsOneWidget);
      });
    }
  });

  group('Home Needs you', () {
    Future<void> pumpHome(
      WidgetTester tester,
      List<RecurringSeries> items,
    ) async {
      usePhone(tester, logical: const Size(400, 2400));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: <Override>[
            recurringProvider.overrideWith((ref) async => items),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows a bill due within 3 days as a row to Bills', (
      tester,
    ) async {
      await pumpHome(tester, [
        series('due', nextDue: day(1), payee: 'Rent bill'),
      ]);
      expect(find.byKey(const ValueKey('need-bills')), findsOneWidget);
      expect(find.text('Rent bill is due tomorrow'), findsOneWidget);
      expect(find.text('Due this week'), findsNothing);
    });

    testWidgets('a bill 4 days away, or none, adds no row', (tester) async {
      await pumpHome(tester, [
        series('far', nextDue: day(4)),
        series('end', nextDue: null),
      ]);
      expect(find.byKey(const ValueKey('need-bills')), findsNothing);
    });
  });

  group('sheet', () {
    late _Recorder rec;

    Future<void> pump(
      WidgetTester tester, {
      RecurringSeries? edit,
      (int, Object?) Function(RequestOptions)? respond,
      double scale = 1,
    }) async {
      final (r, a) = api(respond ?? (o) => (201, seriesJson('new')));
      rec = r;
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: RecurringSheet(series: edit)),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          extra: [
            recurringApiProvider.overrideWithValue(a),
            recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester, [String label = 'Add']) async {
      await tester.tap(find.widgetWithText(FilledButton, label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('an empty form disables Add and says what is missing', (tester) async {
      await pump(tester);
      FilledButton button() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'));
      expect(button().onPressed, isNull);
      expect(find.text('Enter an amount to add it.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('recurring-amount')), '250');
      await tester.pump();
      expect(button().onPressed, isNull);
      expect(find.text('Choose a category to add it.'), findsOneWidget);
      await tester.tap(find.text('Food'));
      await tester.pump();
      expect(button().onPressed, isNotNull);
      expect(find.text('Choose a category to add it.'), findsNothing);
      expect(rec.calls, isEmpty);
    });

    testWidgets('2x: the Add button does not move as the helper line changes or clears', (tester) async {
      await pump(tester, scale: 2);
      double top() => tester.getTopLeft(find.widgetWithText(FilledButton, 'Add')).dy;
      final first = top();
      await tester.enterText(find.byKey(const ValueKey('recurring-amount')), '250');
      await tester.pumpAndSettle();
      expect(find.text('Choose a category to add it.'), findsOneWidget);
      expect(top(), first, reason: 'a different line');
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a category to add it.'), findsNothing);
      expect(top(), first, reason: 'the line clears');
    });

    testWidgets('a transfer needs a To account before Add is usable', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const ValueKey('recurring-amount')), '250');
      await tester.pump();
      await tester.tap(find.text('Moved'));
      await tester.pumpAndSettle();
      expect(find.text('To account'), findsOneWidget);
      expect(find.text('Choose a category to add it.'), findsNothing);
      expect(find.text('Choose the account the money goes to.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add')).onPressed, isNull);
      expect(rec.calls, isEmpty);
    });

    testWidgets('repeat every must be 1 to 365', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const ValueKey('recurring-amount')), '250');
      await tester.tap(find.text('Food'));
      await tester.enterText(find.byKey(const Key('recurringEvery')), '400');
      await tester.pump();
      await save(tester);
      expect(find.text('Repeat every 1 to 365.'), findsOneWidget);
      expect(rec.calls, isEmpty);
    });

    testWidgets('an end date before the start date is refused', (tester) async {
      await pump(
        tester,
        edit: RecurringSeries.fromJson(
          seriesJson('a', start: '2026-12-10', end: '2026-12-01'),
        ),
      );
      await save(tester, 'Save');
      expect(
        find.text('The end date is before the start date.'),
        findsOneWidget,
      );
      expect(rec.calls, isEmpty);
    });

    testWidgets('a good form creates the series with an app-made id', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('recurring-amount')),
        '250',
      );
      await tester.enterText(find.byKey(const Key('recurringPayee')), 'Gym');
      await tester.tap(find.text('Food'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('recurringAutoPost')));
      await tester.pump();
      await save(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(rec.calls, hasLength(1));
      final body = rec.calls.single.data as Map;
      expect(rec.calls.single.method, 'POST');
      expect(body['id'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(body['type'], 'expense');
      expect(body['amount'], 25000);
      expect(body['accountId'], 'acc1');
      expect(body['categoryId'], 'cat-food');
      expect(body['payee'], 'Gym');
      expect(body['every'], 1);
      expect(body['unit'], 'month');
      expect(body['autoPost'], isTrue);
      expect(body['endDate'], isNull);
    });

    testWidgets('autoPost is off by default and the switch is explained', (
      tester,
    ) async {
      await pump(tester);
      expect(
        tester.widget<Switch>(find.byKey(const Key('recurringAutoPost'))).value,
        isFalse,
      );
      expect(find.text('Add it by itself when due'), findsOneWidget);
      expect(find.textContaining('waits for you'), findsOneWidget);
    });

    testWidgets('a server issue shows under its field', (tester) async {
      await pump(
        tester,
        respond: (o) => (
          400,
          {
            'code': 'VALIDATION_ERROR',
            'message': 'Invalid',
            'issues': [
              {
                'path': 'amount',
                'message': 'That is more than can be saved in one amount.',
              },
            ],
          },
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('recurring-amount')),
        '250',
      );
      await tester.tap(find.text('Food'));
      await tester.pump();
      await save(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('That is more than can be saved in one amount.'),
        findsOneWidget,
      );
      expect(find.text('Check the highlighted fields.'), findsOneWidget);
    });

    testWidgets(
      'editing sends only what changed; nothing changed sends nothing',
      (tester) async {
        await pump(
          tester,
          edit: series('a'),
          respond: (o) => (200, seriesJson('a')),
        );
        await tester.enterText(
          find.byKey(const ValueKey('recurring-amount')),
          '1500',
        );
        await tester.pump();
        await save(tester, 'Save');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(rec.calls.single.method, 'PATCH');
        expect(rec.calls.single.data, {'amount': 150000});
      },
    );

    testWidgets('Pause sends paused true; a paused series offers Resume', (
      tester,
    ) async {
      await pump(
        tester,
        edit: series('a'),
        respond: (o) => (200, seriesJson('a')),
      );
      await tester.tap(find.byKey(const Key('recurringPause')));
      await tester.pumpAndSettle();
      expect(rec.calls.single.data, {'paused': true});
      await pump(tester, edit: series('a', paused: true));
      expect(find.text('Resume'), findsOneWidget);
    });

    testWidgets('Delete asks first and is not undoable', (tester) async {
      await pump(tester, edit: series('a'), respond: (o) => (204, null));
      await tester.tap(find.byKey(const Key('recurringDelete')));
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      expect(rec.calls, isEmpty);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(rec.calls, isEmpty);
      await tester.tap(find.byKey(const Key('recurringDelete')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(rec.calls.single.method, 'DELETE');
      expect(rec.calls.single.uri.path, '/api/recurring/a');
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at ${scale}x text', (tester) async {
        await pump(tester, edit: series('a'), scale: scale);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('2x: repeat unit is a dropdown and the last control is reachable', (tester) async {
      await pump(tester, scale: 2);
      expect(find.byKey(const Key('recurringUnit')), findsOneWidget);
      final last = find.byKey(const Key('recurringAutoPost'));
      for (final f in [find.byKey(const Key('recurringUnit')), last]) {
        await tester.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(f.hitTestable(), findsOneWidget);
        expect(tester.getRect(f).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(ProgressButton)).dy));
      }
      await tester.ensureVisible(find.byKey(const Key('recurringUnit')));
      await tester.pumpAndSettle();
      final unit = find.byKey(const Key('recurringUnit'));
      expect(tester.state<FormFieldState<String>>(unit).value, 'month');
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Week').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.state<FormFieldState<String>>(unit).value, 'week');
      expect(find.descendant(of: unit, matching: find.text('Week')), findsOneWidget);
    });

    testWidgets('1x: the repeat unit stays the pill switch', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('recurringUnit')), findsNothing);
      expect(find.byType(SegmentedPills<String>), findsOneWidget);
    });
  });
}

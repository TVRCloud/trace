import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/subscriptions_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/subscriptions.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/subscriptions/subscription_sheet.dart';
import 'package:trace_money/features/subscriptions/subscriptions_look.dart';
import 'package:trace_money/features/subscriptions/subscriptions_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Call {
  _Call(this.method, this.uri, this.body, this.key);
  final String method;
  final Uri uri;
  final Object? body;
  final String? key;
}

/// Records every request and answers from [respond].
class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(String method, Uri uri) respond;
  final calls = <_Call>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    calls.add(_Call(o.method, o.uri, body, o.headers['Idempotency-Key']?.toString()));
    final (status, data) = respond(o.method, o.uri);
    final envelope = status < 300 ? {'success': true, 'data': data, 'requestId': 'r'} : data;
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

String _in(int days) => DateTime.now().add(Duration(days: days)).toUtc().toIso8601String();

Map<String, Object?> sub(
  String id,
  String merchant,
  String category,
  int amount,
  String cadence,
  int nextIn, {
  String status = 'detected',
  bool active = true,
  int? last,
}) => {
  'id': id,
  'merchant': merchant,
  'category': category,
  'accountId': 'a1',
  'cadence': cadence,
  'amount': amount,
  'lastAmount': last ?? amount,
  'monthlyCost': switch (cadence) {
    'yearly' => (amount / 12).round(),
    'quarterly' => (amount / 3).round(),
    'weekly' => (amount * 52 / 12).round(),
    _ => amount,
  },
  'yearlyCost': switch (cadence) {
    'yearly' => amount,
    'quarterly' => amount * 4,
    'weekly' => amount * 52,
    _ => amount * 12,
  },
  'occurrences': 14,
  'active': active,
  'status': status,
  'firstDate': _in(-420),
  'lastDate': _in(nextIn - 30),
  'nextDate': _in(nextIn),
};

List<Map<String, Object?>> listJson() => [
  sub('s1', 'Netflix', 'entertainment', 64900, 'monthly', 1, status: 'confirmed', last: 79900),
  sub('s2', 'Spotify', 'entertainment', 11900, 'monthly', 9),
  sub('s3', 'iCloud', 'bills', 7500, 'monthly', 14, status: 'confirmed'),
  sub('s4', 'Cult.fit', 'health', 299900, 'quarterly', 40),
  sub('s5', 'Amazon Prime', 'shopping', 149900, 'yearly', 120, status: 'confirmed'),
  sub('s6', 'Hotstar', 'entertainment', 29900, 'monthly', -40, active: false),
  sub('s7', 'Medium', 'education', 39900, 'monthly', 20, status: 'dismissed'),
];

Object listData([List<Map<String, Object?>>? rows]) => {
  'subscriptions': rows ?? listJson(),
  'totals': {'count': 5, 'monthly': 0, 'yearly': 0},
};

(_Recorder, SubscriptionsApi) api((int, Object?) Function(String method, Uri uri) respond) {
  final adapter = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = adapter;
  return (adapter, SubscriptionsApi(ReviewApi(auth: _Auth(), dio: dio)));
}

(int, Object?) Function(String, Uri) serve({List<Map<String, Object?>>? rows}) => (method, uri) {
  if (method == 'GET') return (200, listData(rows));
  final id = uri.pathSegments.last;
  final row = (rows ?? listJson()).firstWhere((r) => r['id'] == id);
  return (200, {...row, 'status': 'confirmed'});
};

Map<String, Object?> envelope(String code, String message) => {
  'success': false,
  'error': {'code': code, 'message': message},
};

Widget screen(
  SubscriptionsApi a, {
  Widget w = const SubscriptionsScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  bool hidden = false,
}) => harness(
  screen: w,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [subscriptionsApiProvider.overrideWithValue(a), if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new)],
);

void main() {
  final now = DateTime(2026, 10, 24, 15);

  group('models', () {
    test('a row is read as the server sends it', () {
      final s = Subscription.fromJson(sub('s1', 'Netflix', 'entertainment', 64900, 'monthly', 1, status: 'confirmed', last: 79900));
      expect(s.merchant, 'Netflix');
      expect(s.amount, 64900);
      expect(s.lastAmount, 79900);
      expect(s.priceMoved, isTrue);
      expect(s.yearlyCost, 778800);
      expect(s.status, SubscriptionStatus.confirmed);
      expect(s.active, isTrue);
      expect(s.nextDate, isNotNull);
    });

    test('missing optional fields get safe defaults and bad rows throw', () {
      final s = Subscription.fromJson({'id': 'x', 'merchant': 'Gym', 'amount': 100});
      expect(s.cadence, 'monthly');
      expect(s.status, SubscriptionStatus.detected);
      expect(s.lastAmount, 100);
      expect(s.priceMoved, isFalse);
      expect(s.nextDate, isNull);
      expect(() => Subscription.fromJson(null), throwsA(isA<ApiException>()));
      expect(() => Subscription.fromJson({'id': 1, 'merchant': 'x', 'amount': 1}), throwsA(isA<ApiException>()));
      expect(() => Subscription.fromJson({'id': 'a', 'merchant': 'x'}), throwsA(isA<ApiException>()));
    });

    test('statuses parse and write as the server names them', () {
      expect(SubscriptionStatus.parse('dismissed'), SubscriptionStatus.dismissed);
      expect(SubscriptionStatus.parse('nonsense'), SubscriptionStatus.detected);
      expect(SubscriptionStatus.confirmed.wire, 'confirmed');
    });
  });

  group('groups and wording', () {
    final all = [for (final r in listJson()) Subscription.fromJson(r)];
    final g = SubscriptionGroups.of(all);

    test('sorted into review, confirmed, stopped and dismissed', () {
      expect(g.review.map((s) => s.merchant), ['Spotify', 'Cult.fit']);
      expect(g.confirmed.map((s) => s.merchant), ['Netflix', 'iCloud', 'Amazon Prime']);
      expect(g.stopped.map((s) => s.merchant), ['Hotstar']);
      expect(g.dismissed.map((s) => s.merchant), ['Medium']);
    });

    test('only what still charges and was not dismissed counts', () {
      expect(g.counted.length, 5);
      expect(g.yearly, 142800 + 778800 + 90000 + 1199600 + 149900);
      expect(g.monthly, 11900 + 64900 + 7500 + 99967 + 12492);
      expect(g.nextUp!.merchant, 'Netflix');
    });

    test('an empty list is empty, and nothing counted gives no next charge', () {
      expect(SubscriptionGroups.of(const []).isEmpty, isTrue);
      final none = SubscriptionGroups.of([all.last]);
      expect(none.counted, isEmpty);
      expect(none.nextUp, isNull);
    });

    test('the cost bar keeps the four biggest and folds the rest into Others', () {
      final slices = costSlices(g.counted);
      expect(slices.map((s) => s.label), ['Cult.fit', 'Netflix', 'Amazon Prime', 'Spotify', 'Others']);
      expect(slices.fold<int>(0, (n, s) => n + s.monthly), g.monthly);
      expect(sharePercent(slices.first, slices), 51);
      expect(costSlices(const []), isEmpty);
    });

    test('next charge in words', () {
      Subscription at(int days, {bool active = true}) => Subscription.fromJson({
        ...sub('x', 'X', 'bills', 100, 'monthly', 0, active: active),
        'nextDate': DateTime(2026, 10, 24 + days, 9).toUtc().toIso8601String(),
      });
      expect(nextText(at(0), now), 'Charges today');
      expect(nextText(at(1), now), 'Charges tomorrow');
      expect(nextText(at(9), now), 'Next in 9 days');
      expect(nextText(at(-1), now), 'Expected yesterday');
      expect(nextText(at(-4), now), 'Expected 4 days ago');
      expect(nextText(at(60), now), startsWith('Next '));
      expect(nextText(at(3, active: false), now), 'No charge for a while');
      expect(cadenceLabel('quarterly'), 'Every 3 months');
      expect(cadenceLabel('weekly'), 'Weekly');
      expect(cadenceLabel('whatever'), 'Monthly');
    });
  });

  group('API', () {
    test('list asks for everything and reads the rows', () async {
      final (rec, a) = api(serve());
      final all = await a.list();
      expect(all.length, 7);
      expect(rec.calls.single.method, 'GET');
      expect(rec.calls.single.uri.path, '/api/integrations/subscriptions');
      expect(rec.calls.single.uri.queryParameters, {'status': 'all', 'includeLapsed': 'true'});
    });

    test('setStatus patches the status with the key it was given', () async {
      final (rec, a) = api(serve());
      final updated = await a.setStatus('s2', SubscriptionStatus.confirmed, idempotencyKey: 'mine');
      final c = rec.calls.single;
      expect(c.method, 'PATCH');
      expect(c.uri.path, '/api/integrations/subscriptions/s2');
      expect(c.body, {'status': 'confirmed'});
      expect(c.key, 'mine');
      expect(updated.status, SubscriptionStatus.confirmed);
    });

    test('a body that is not a list of subscriptions is a bad response', () async {
      final (_, a) = api((m, u) => (200, {'oops': true}));
      await expectLater(a.list(), throwsA(isA<ApiException>()));
    });

    test('a plain 404 is an older server, a NOT_FOUND envelope is a missing subscription', () async {
      final (_, old) = api((m, u) => (404, <String, Object?>{}));
      final (_, gone) = api((m, u) => (404, envelope('NOT_FOUND', 'Subscription not found')));
      Object? e1, e2;
      try {
        await old.list();
      } catch (e) {
        e1 = e;
      }
      try {
        await gone.setStatus('x', SubscriptionStatus.dismissed, idempotencyKey: 'k');
      } catch (e) {
        e2 = e;
      }
      expect(isOldServer(e1!), isTrue);
      expect(isOldServer(e2!), isFalse);
    });
  });

  group('realtime', () {
    test('a transactions or subscriptions event reloads an open list; a list nobody opened is left alone', () async {
      var loads = 0;
      final c = ProviderContainer(
        overrides: [
          subscriptionsProvider.overrideWith((ref) async {
            loads++;
            return <Subscription>[];
          }),
        ],
      );
      addTearDown(c.dispose);
      final d = c.read(realtimeDispatcherProvider);
      d.request([Resource.subscriptions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 0, reason: 'nobody opened the list');

      c.listen(subscriptionsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loads, 1);
      d.request([Resource.subscriptions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 2);
      d.request([Resource.transactions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 3, reason: 'a new expense can start or end a subscription');
      d.request([Resource.goals], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 3, reason: 'goals do not move subscriptions');
    });
  });

  group('screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('shows the hero and the groups in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: Size(360, scale > 1 ? 6000 : 1800));
          final (_, a) = api(serve());
          await tester.pumpWidget(screen(a, brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('You pay a year'), findsOneWidget);
          expect(find.text('₹23,611'), findsOneWidget);
          expect(find.text('To review'), findsOneWidget);
          expect(find.text('Confirmed'), findsOneWidget);
          expect(find.text('Stopped charging'), findsOneWidget);
          expect(find.text('Dismissed (1)'), findsOneWidget);
          expect(find.text('Spotify'), findsOneWidget);
          expect(find.text('Netflix'), findsWidgets);
        });
      }
    }

    testWidgets('a subscription to review can be confirmed: one patch with a key, a toast with Undo', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final played = <String>[];
      Haptics.onPlay = played.add;
      addTearDown(() => Haptics.onPlay = null);
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm').first);
      await tester.pump();
      await tester.pumpAndSettle();
      final patches = rec.calls.where((c) => c.method == 'PATCH').toList();
      expect(patches.length, 1);
      expect(patches.single.uri.path, endsWith('/s2'), reason: 'Spotify is first to review');
      expect(patches.single.body, {'status': 'confirmed'});
      expect(patches.single.key, isNotNull);
      expect(find.text('Confirmed Spotify'), findsOneWidget);
      expect(played, contains('success'));
      expect(rec.calls.where((c) => c.method == 'GET').length, 2, reason: 'the list reloads after a change');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final undo = rec.calls.where((c) => c.method == 'PATCH').last;
      expect(undo.body, {'status': 'detected'});
      expect(undo.key, isNot(patches.single.key));
    });

    testWidgets('dismissing sends dismissed, and the toast says so', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dismiss').first);
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH').single.body, {'status': 'dismissed'});
      expect(find.text('Dismissed Spotify'), findsOneWidget);
    });

    testWidgets('a choice shows at once, before the server answers', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final gate = Completer<void>();
      final adapter = _Recorder(serve());
      final slowPatch = _GatedPatch(adapter, gate.future);
      final a = SubscriptionsApi(ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = slowPatch));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('To review'), findsOneWidget);
      await tester.tap(find.text('Dismiss').first);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Dismissed (2)'), findsOneWidget, reason: 'moved to Dismissed while the request is still out');
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('dismissed ones can be shown and put back', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('Medium'), findsNothing);
      await tester.tap(find.text('Dismissed (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Medium'), findsOneWidget);
      await tester.tap(find.text('Put back'));
      await tester.pumpAndSettle();
      final p = rec.calls.where((c) => c.method == 'PATCH').single;
      expect(p.uri.path, endsWith('/s7'));
      expect(p.body, {'status': 'detected'});
    });

    testWidgets('tapping a subscription opens its details, where it can be dismissed', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (rec, a) = api(serve());
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Netflix').last);
      await tester.pumpAndSettle();
      expect(find.text('Costs you a year'), findsOneWidget);
      expect(find.text('Latest charge'), findsOneWidget, reason: 'the price moved');
      expect(find.textContaining('higher than usual'), findsOneWidget);
      expect(find.text('Move back to review'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(SubscriptionSheet), matching: find.text('Dismiss')));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH').single.body, {'status': 'dismissed'});
      expect(find.text('Costs you a year'), findsNothing, reason: 'the sheet closed');
    });

    testWidgets('a refused change says why and puts the subscription back', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (rec, a) = api((m, u) => m == 'PATCH' ? (400, envelope('VALIDATION_ERROR', 'Status must be detected, confirmed or dismissed')) : serve()(m, u));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm').first);
      await tester.pumpAndSettle();
      expect(find.text('Status must be detected, confirmed or dismissed'), findsOneWidget);
      expect(find.text('Confirm'), findsNWidgets(2), reason: 'Spotify is back under To review');
      expect(rec.calls.where((c) => c.method == 'PATCH').length, 1);
    });

    testWidgets('a subscription that changed on the server says so and reloads', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (rec, a) = api((m, u) => m == 'PATCH' ? (404, envelope('NOT_FOUND', 'Subscription not found')) : serve()(m, u));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm').first);
      await tester.pumpAndSettle();
      expect(find.text('That one changed. The list is up to date now.'), findsOneWidget);
      expect(rec.calls.where((c) => c.method == 'GET').length, 2);
    });

    testWidgets('hidden balances show dots, not amounts', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('₹23,611'), findsNothing);
      expect(find.text('₹649'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('nothing found invites the person to come back later', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api(serve(rows: []));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('No subscriptions found'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('loading shows skeletons, not a spinner', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final gate = Completer<void>();
      final slow = _GatedGet(gate.future);
      final a = SubscriptionsApi(ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = slow));
      await tester.pumpWidget(screen(a));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SubscriptionsSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('an error offers Try again', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      var fail = true;
      final (_, a) = api((m, u) => fail ? (500, envelope('INTERNAL_ERROR', '')) : (200, listData()));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load"), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Spotify'), findsOneWidget);
    });

    testWidgets('an old server (plain 404) says to update it, never crashes', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api((m, u) => (404, <String, Object?>{}));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('works with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, noAnimations: true));
      await tester.pumpAndSettle();
      expect(find.text('Spotify'), findsOneWidget);
      await tester.tap(find.text('Confirm').first);
      await tester.pumpAndSettle();
      expect(find.text('Confirmed Spotify'), findsOneWidget);
    });
  });

  group('Plan tile', () {
    test('Subscriptions is on the Plan tab with its route', () {
      final e = planGroups.expand((g) => g.entries).firstWhere((e) => e.title == 'Subscriptions');
      expect(e.route, '/plan/subscriptions');
      expect(e.ready, isTrue);
    });

    testWidgets('shows what the subscriptions cost a month', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, w: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(find.text('a month, 5 active'), findsOneWidget);
      expect(find.text('₹1,967'), findsOneWidget);
    });
  });
}

/// Answers GETs after [gate]; every other request waits for nothing.
class _GatedGet implements HttpClientAdapter {
  _GatedGet(this.gate);
  final Future<void> gate;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    await gate;
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': listData(), 'requestId': 'r'}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Delays PATCH answers until [gate]; GETs answer at once.
class _GatedPatch implements HttpClientAdapter {
  _GatedPatch(this.inner, this.gate);
  final _Recorder inner;
  final Future<void> gate;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    if (o.method == 'PATCH') await gate;
    return inner.fetch(o, s, c);
  }

  @override
  void close({bool force = false}) {}
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

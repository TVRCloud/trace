import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/spend_limit.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/spend_limit_card.dart';
import 'package:trace_money/features/home/spend_limit_sheet.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Map<String, dynamic> limitJson({
  int? daily = 100000,
  int? weekly,
  int spent = 40000,
  int? left,
  int? percent,
  bool paused = false,
  int? safe = 25000,
  List<String> exclude = const [],
  bool rollover = false,
  List<Map<String, Object?>>? history,
}) {
  final l = daily;
  return {
    'settings': {
      'dailyAmount': daily,
      'weeklyAmount': weekly,
      'alertAt': 80,
      'excludeCategories': exclude,
      'rollover': rollover,
      'pausedUntil': paused ? '2026-10-30T00:00:00.000Z' : null,
    },
    'timezone': 'Asia/Kolkata',
    'paused': paused,
    'today': {
      'spent': spent,
      'limit': paused ? null : l,
      'left': paused || l == null ? null : (left ?? l - spent),
      'percent': paused || l == null ? null : (percent ?? (spent * 100 / l).round()),
    },
    'week': {
      'spent': spent,
      'limit': paused ? null : weekly,
      'left': paused || weekly == null ? null : weekly - spent,
      'percent': paused || weekly == null ? null : (spent * 100 / weekly).round(),
    },
    'safeToSpend': safe,
    'history': ?history,
  };
}

HomeData homeWith(Object? spendLimit, {bool keyPresent = true}) =>
    HomeData.fromJson({...homeJson(), if (keyPresent) 'spendLimit': spendLimit});

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Records every spend limit save.
class _RecordingApi extends ReviewApi {
  _RecordingApi({this.fail = false}) : super(auth: _NoAuth());
  final bool fail;
  final saved = <Map<String, Object?>>[];
  final keys = <String?>[];
  @override
  Future<Map<String, dynamic>> saveSpendLimit(Map<String, Object?> changes, {String? idempotencyKey}) async {
    saved.add(changes);
    keys.add(idempotencyKey);
    if (fail) throw const ApiException(code: 'INTERNAL_ERROR', message: 'boom', status: 500);
    return limitJson();
  }
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <Object?>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    bodies.add(body);
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': limitJson(), 'requestId': 'r'}),
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('reading what the server says', () {
    test('a missing key is an older server, null is "not set yet", a map is a limit', () {
      expect(homeWith(null, keyPresent: false).spendLimitSupport, SpendLimitSupport.unsupported);
      expect(homeWith(null).spendLimitSupport, SpendLimitSupport.notSet);
      expect(homeWith(limitJson()).spendLimitSupport, SpendLimitSupport.set);
      expect(homeWith(null).spendLimit, isNull);
    });

    test('parses settings, progress and safe to spend', () {
      final l = homeWith(limitJson(weekly: 500000, exclude: ['rent'], rollover: true)).spendLimit!;
      expect((l.dailyAmount, l.weeklyAmount, l.alertAt, l.rollover), (100000, 500000, 80, true));
      expect(l.excludeCategories, ['rent']);
      expect((l.today.spent, l.today.limit, l.today.left, l.today.percent), (40000, 100000, 60000, 40));
      expect(l.safeToSpend, 25000);
      expect(l.lead!.window, 'today');
    });

    test('the lead bar falls back to the week, and is empty while paused or with no limit', () {
      expect(homeWith(limitJson(daily: null, weekly: 500000)).spendLimit!.lead!.window, 'this week');
      expect(homeWith(limitJson(daily: null)).spendLimit!.lead, isNull);
      expect(homeWith(limitJson(paused: true, weekly: 500000)).spendLimit!.lead, isNull);
    });

    test('odd or missing fields do not crash', () {
      final l = SpendLimit.fromJson({'settings': 'x', 'today': null});
      expect((l.dailyAmount, l.alertAt, l.today.spent, l.safeToSpend), (null, 80, 0, null));
    });
  });

  group('saveSpendLimit', () {
    test('sends a PUT with only the changes, null to clear, and an Idempotency-Key', () async {
      final adapter = _Adapter();
      final api = ReviewApi(
        auth: FixedAuth('https://money.example.com', 'etk_test'),
        dio: Dio()..httpClientAdapter = adapter,
        idempotencyKeys: () => 'key-1',
      );
      final status = await api.saveSpendLimit({'dailyAmount': null, 'weeklyAmount': 70000}, idempotencyKey: 'mine');
      expect(adapter.requests.single.method, 'PUT');
      expect(adapter.requests.single.uri.path, '/api/integrations/spend-limit');
      expect(adapter.requests.single.headers['Idempotency-Key'], 'mine');
      expect(adapter.bodies.single, {'dailyAmount': null, 'weeklyAmount': 70000});
      expect(status['timezone'], 'Asia/Kolkata');
    });

    test('a missing key gets a generated one', () async {
      final adapter = _Adapter();
      final api = ReviewApi(
        auth: FixedAuth('https://money.example.com', 'etk_test'),
        dio: Dio()..httpClientAdapter = adapter,
        idempotencyKeys: () => 'key-9',
      );
      await api.saveSpendLimit({'rollover': true});
      expect(adapter.requests.single.headers['Idempotency-Key'], 'key-9');
    });
  });

  group('SpendLimitCard', () {
    Widget card(SpendLimit? l, {bool hidden = false}) => Scaffold(
      body: ListView(children: [SpendLimitCard(limit: l, hidden: hidden, onTap: () {})]),
    );

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('every state fits · ${brightness.name} · text x$scale', (tester) async {
          usePhone(tester);
          final states = <SpendLimit?>[
            null,
            homeWith(limitJson()).spendLimit,
            homeWith(limitJson(spent: 90000)).spendLimit,
            homeWith(limitJson(spent: 130000)).spendLimit,
            homeWith(limitJson(paused: true)).spendLimit,
            homeWith(limitJson(safe: null)).spendLimit,
          ];
          for (final s in states) {
            await tester.pumpWidget(harness(screen: card(s), brightness: brightness, textScale: scale));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$s');
          }
        });
      }
    }

    testWidgets('shows what is left, what was spent and the safe amount', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: card(homeWith(limitJson()).spendLimit), brightness: Brightness.light));
      await tester.pumpAndSettle();
      expect(find.text('₹600 left'), findsOneWidget);
      expect(find.text('Spent ₹400 of ₹1,000'), findsOneWidget);
      expect(find.text('Safe to spend ₹250 a day this month'), findsOneWidget);
    });

    testWidgets('with a weekly limit too, the card adds what is left this week', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: card(homeWith(limitJson(weekly: 500000)).spendLimit), brightness: Brightness.light));
      await tester.pumpAndSettle();
      expect(find.text('₹4,600 left this week'), findsOneWidget);
    });

    testWidgets('crossing the alert level while on screen buzzes once; opening on it does not', (tester) async {
      usePhone(tester);
      final played = <String>[];
      Haptics.onPlay = played.add;
      addTearDown(() => Haptics.onPlay = null);
      final spent = ValueNotifier(90000);
      addTearDown(spent.dispose);
      // One tree, so the card keeps its state while the number changes under it.
      await tester.pumpWidget(
        harness(
          screen: ValueListenableBuilder<int>(valueListenable: spent, builder: (_, v, _) => card(homeWith(limitJson(spent: v)).spendLimit)),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(played, isEmpty, reason: 'already near when the card first appears');
      spent.value = 130000;
      await tester.pumpAndSettle();
      expect(played, ['heavy']);
      spent.value = 135000;
      await tester.pumpAndSettle();
      expect(played, ['heavy'], reason: 'no new level, no new buzz');
    });

    testWidgets('says how far over when the limit is passed', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: card(homeWith(limitJson(spent: 130000)).spendLimit), brightness: Brightness.dark));
      await tester.pumpAndSettle();
      expect(find.text('₹300 over'), findsOneWidget);
    });

    testWidgets('hiding the balance hides the amounts and the spoken label', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: card(homeWith(limitJson()).spendLimit, hidden: true), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('₹'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Spend limit, amounts hidden')), findsOneWidget);
    });

    testWidgets('no limit set offers to set one; paused says so', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: card(null), brightness: Brightness.light));
      await tester.pumpAndSettle();
      expect(find.text('Set a daily limit'), findsOneWidget);
      await tester.pumpWidget(harness(screen: card(homeWith(limitJson(paused: true)).spendLimit), brightness: Brightness.light));
      await tester.pumpAndSettle();
      expect(find.text('Spend limit paused'), findsOneWidget);
    });
  });

  group('SpendLimitSheet', () {
    Future<_RecordingApi> open(WidgetTester tester, SpendLimit? current, {bool fail = false, double scale = 1}) async {
      usePhone(tester, logical: const Size(400, 1400));
      final api = _RecordingApi(fail: fail);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: SpendLimitSheet(current: current, suggestions: const ['Food', 'Rent'])),
          brightness: Brightness.light,
          textScale: scale,
          extra: [reviewApiProvider.overrideWithValue(api)],
        ),
      );
      await tester.pumpAndSettle();
      return api;
    }

    Future<void> type(WidgetTester tester, String keys) async {
      for (final k in keys.split('')) {
        await tester.tap(find.byKey(ValueKey('keypad-$k')));
        await tester.pump();
      }
    }

    testWidgets('setting a daily limit sends only that', (tester) async {
      final api = await open(tester, null);
      expect(find.text('No limit'), findsOneWidget);
      await type(tester, '1250.5');
      expect(find.text('₹1,250.5'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, [
        {'dailyAmount': 125050},
      ]);
      expect(api.keys.single, isNotNull);
    });

    testWidgets('on a dollar account the figure uses thousands grouping and is spoken in the currency code', (tester) async {
      addTearDown(() => useBaseCurrency('INR'));
      useBaseCurrency('USD');
      final handle = tester.ensureSemantics();
      await open(tester, null);
      await type(tester, '100000');
      expect(find.text(r'$100,000'), findsOneWidget, reason: r'not $1,00,000');
      expect(find.bySemanticsLabel(RegExp(r'^Limit 100,000 USD ')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('rupees')), findsNothing);
      handle.dispose();
    });

    testWidgets('on a rupee account it is still lakhs and rupees', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, null);
      await type(tester, '100000');
      expect(find.text('₹1,00,000'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Limit 1,00,000 rupees ')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the week tab sets the weekly limit and keeps the daily one', (tester) async {
      final api = await open(tester, homeWith(limitJson()).spendLimit);
      await tester.tap(find.text('Per week'));
      await tester.pumpAndSettle();
      expect(find.text('No limit'), findsOneWidget);
      await type(tester, '7000');
      await tester.tap(find.text('Per day'));
      await tester.pumpAndSettle();
      expect(find.text('₹1,000'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved.single, {'weeklyAmount': 700000});
    });

    testWidgets('clearing a limit sends null, and excluding a category sends the list', (tester) async {
      final api = await open(tester, homeWith(limitJson()).spendLimit);
      await tester.tap(find.text('Clear limit'));
      await tester.tap(find.widgetWithText(FilterChip, 'food'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved.single, {
        'dailyAmount': null,
        'excludeCategories': ['food'],
      });
    });

    testWidgets('the keypad backspace takes the last digit off', (tester) async {
      await open(tester, null);
      await type(tester, '125');
      await tester.tap(find.byKey(const ValueKey('keypad-<')));
      await tester.pump();
      expect(find.text('₹12'), findsOneWidget);
    });

    testWidgets('the typed amount is grouped the Indian way', (tester) async {
      expect(groupTyped('125050.5'), '1,25,050.5');
      expect(groupTyped('1000'), '1,000');
      expect(groupTyped('12345678'), '1,23,45,678');
      expect(groupTyped('99.'), '99.');
      useBaseCurrency('USD');
      addTearDown(() => useBaseCurrency('INR'));
      expect(groupTyped('125050.5'), '125,050.5', reason: 'thousands, not lakhs, outside India');
      expect(groupTyped('12345678'), '12,345,678');
      expect(groupTyped('1000'), '1,000');
      expect(groupTyped('999'), '999');
      expect(groupTyped(''), '');
    });

    testWidgets('nothing changed means Save sends nothing', (tester) async {
      final api = await open(tester, homeWith(limitJson()).spendLimit);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty);
    });

    testWidgets('a failed save shows the message and keeps the sheet', (tester) async {
      final api = await open(tester, null, fail: true);
      await type(tester, '500');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, hasLength(1));
      expect(find.byType(InlineMessage), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('fits at 200% text', (tester) async {
      await open(tester, homeWith(limitJson(weekly: 500000, exclude: ['rent'])).spendLimit, scale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('on Home', () {
    Future<void> pumpHome(WidgetTester tester, HomeData data, {double scale = 1, Brightness b = Brightness.light}) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          home: data,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a limit shows the card', (tester) async {
      await pumpHome(tester, homeWith(limitJson()));
      expect(find.text('₹600 left'), findsOneWidget);
    });

    testWidgets('a server without limits shows no card at all', (tester) async {
      await pumpHome(tester, homeWith(null, keyPresent: false));
      expect(find.byType(SpendLimitCard), findsNothing);
    });

    testWidgets('a newer server with nothing set offers to set one', (tester) async {
      await pumpHome(tester, homeWith(null));
      expect(find.text('Set a daily limit'), findsOneWidget);
    });

    testWidgets('Home with the card fits at 200% text in both themes', (tester) async {
      for (final b in Brightness.values) {
        await pumpHome(tester, homeWith(limitJson(spent: 130000)), scale: 2, b: b);
        expect(tester.takeException(), isNull);
      }
    });
  });
}

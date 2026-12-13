import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/settings/preference_rows.dart';
import 'package:trace_money/features/settings/settings_conflict.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.onPatch, {this.settings = _settings});
  final ({int status, Object? body}) Function() onPatch;
  final Map<String, Object?> settings;
  var gets = 0;
  final patches = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    if (options.method == 'PATCH') patches.add(options);
    final r = options.method == 'PATCH' ? onPatch() : (status: 200, body: settings);
    if (options.method != 'PATCH') gets++;
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _settings = {'baseCurrency': 'INR', 'timezone': 'Asia/Kolkata', 'weekStartsOn': 1, 'currencyLocked': false};

class _Rows extends ConsumerWidget {
  const _Rows();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: ListView(
      children: [
        ...preferenceRows(context, ref),
        if (ref.watch(settingsProvider).value case final s?) ...[
          spendLimitRow(
            context,
            ref,
            icon: Icons.today_rounded,
            title: 'Daily limit',
            hint: 'What you aim to spend in a day',
            key: 'dailyLimit',
            current: s.dailyLimit,
            done: 'Daily limit',
          ),
          spendLimitRow(
            context,
            ref,
            icon: Icons.date_range_rounded,
            title: 'Weekly limit',
            hint: 'What you aim to spend in a week',
            key: 'weeklyLimit',
            current: s.weeklyLimit,
            done: 'Weekly limit',
          ),
        ],
      ],
    ),
  );
}

void main() {
  group('settingsConflictText', () {
    test('a 409 without the current settings is the fixed-currency rule; with them it is a change elsewhere', () {
      expect(settingsConflictText({'baseCurrency': 'USD'}, {'baseCurrency': 'INR'}), changedElsewhereText);
      expect(settingsConflictText({'baseCurrency': 'USD'}, null), 'Your currency is fixed once you have money in the app.');
    });
    test('time zone, week start and limits changed elsewhere say so', () {
      const text = 'Changed on another device. Showing the latest.';
      expect(settingsConflictText({'timezone': 'UTC'}, {'timezone': 'Asia/Dubai'}), text);
      expect(settingsConflictText({'weekStartsOn': 0}, {'weekStartsOn': 6}), text);
      expect(settingsConflictText({'dailyLimit': 100}, {'dailyLimit': 200}), text);
      expect(settingsConflictText({'weeklyLimit': null}, {'weeklyLimit': 900}), text);
    });
  });

  group('the rows say what clashed', () {
    Future<_Adapter> pump(
      WidgetTester tester,
      ({int status, Object? body}) Function() onPatch, {
      Map<String, Object?> settings = _settings,
    }) async {
      usePhone(tester, logical: const Size(400, 1200));
      final a = _Adapter(onPatch, settings: settings);
      await tester.pumpWidget(
        harness(
          screen: const _Rows(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            reviewApiProvider.overrideWithValue(
              ReviewApi(auth: FixedAuth('https://trace.example.com', 'session=abc'), dio: Dio()..httpClientAdapter = a),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return a;
    }

    testWidgets('a week start changed on another device says so and reloads the rows', (tester) async {
      final a = await pump(
        tester,
        () => (
          status: 409,
          body: {
            'code': 'CONFLICT',
            'message': 'x',
            'current': {..._settings, 'weekStartsOn': 6},
          },
        ),
      );
      final before = a.gets;
      await tester.tap(find.text('Week starts on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sunday'));
      await tester.pumpAndSettle();
      expect(find.text('Changed on another device. Showing the latest.'), findsOneWidget);
      expect(a.gets, greaterThan(before), reason: 'the settings are read again');
    });

    testWidgets('a settings save sends the updatedAt it was read at as X-Base-Updated-At', (tester) async {
      final a = await pump(
        tester,
        () => (status: 200, body: {..._settings, 'weekStartsOn': 0, 'updatedAt': 2222}),
        settings: {..._settings, 'updatedAt': 1111},
      );
      await tester.tap(find.text('Week starts on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sunday'));
      await tester.pumpAndSettle();
      expect(a.patches.single.headers['X-Base-Updated-At'], '1111');
      // The answer's updatedAt becomes the base of the next save.
      await tester.tap(find.text('Week starts on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monday'));
      await tester.pumpAndSettle();
      expect(a.patches.last.headers['X-Base-Updated-At'], '2222');
    });

    testWidgets('a currency refused keeps the fixed-currency sentence', (tester) async {
      await pump(
        tester,
        () => (status: 409, body: {'code': 'CONFLICT', 'message': 'Your currency is fixed once you have money in the app.'}),
      );
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('USD'));
      await tester.pumpAndSettle();
      expect(find.text('Your currency is fixed once you have money in the app.'), findsOneWidget);
    });

    testWidgets('a daily limit changed elsewhere says so in the sheet', (tester) async {
      await pump(
        tester,
        () => (
          status: 409,
          body: {
            'code': 'CONFLICT',
            'message': 'x',
            'current': {..._settings, 'dailyLimit': 90000},
          },
        ),
      );
      await tester.tap(find.text('Daily limit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('limit-amount')), '1250');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Changed on another device. Showing the latest.'), findsOneWidget);
    });
  });
}

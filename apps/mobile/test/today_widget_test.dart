import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/native/widget_native.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/today_data.dart';
import 'package:trace_money/core/widget_sync.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/today_widget_offer.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

final _at = DateTime.utc(2026, 12, 17, 10);

WidgetTodayData _build(Map<String, dynamic> json, {bool hidden = false}) =>
    buildTodayData(
      Overview.fromJson(json),
      fetchedAt: _at,
      currency: 'INR',
      hidden: hidden,
    );

Map<String, dynamic> _overview({Object? plan, Object? daily}) {
  final j = overviewJson();
  final today = j['today'] as String;
  j['limits'] = {'daily': daily, 'weekly': null};
  j['plan'] = plan;
  j['today'] = today;
  return j;
}

Map<String, Object?> _plan({
  int? perDay = 200000,
  int? leftToday = 76000,
  bool usesDailyLimit = false,
}) => {
  'leftToSpend': 900000,
  'perDay': perDay,
  'leftToday': leftToday,
  'usesDailyLimit': usesDailyLimit,
};

void main() {
  group('buildTodayData', () {
    test('plan per-day figure leads, spent today is the difference', () {
      final d = _build(_overview(plan: _plan()));
      expect(d.leftTodayMinor, 76000);
      expect(d.perDayMinor, 200000);
      expect(d.spentTodayMinor, 124000);
      expect(d.currencyCode, 'INR');
      expect(d.currencyExponent, 2);
      expect(d.updatedAtMillis, _at.millisecondsSinceEpoch);
      expect(d.hidden, isFalse);
    });

    test('a daily limit wins only when the plan says so', () {
      final daily = {'limit': 150000, 'spent': 124000, 'left': 26000};
      final ignored = _build(_overview(plan: _plan(), daily: daily));
      expect(ignored.leftTodayMinor, 76000);
      final wins = _build(
        _overview(plan: _plan(usesDailyLimit: true), daily: daily),
      );
      expect(wins.leftTodayMinor, 26000);
      expect(wins.perDayMinor, 150000);
      expect(wins.spentTodayMinor, 124000);
    });

    test('a daily limit with no plan', () {
      final d = _build(
        _overview(daily: {'limit': 100000, 'spent': 130000, 'left': -30000}),
      );
      expect(d.leftTodayMinor, -30000);
      expect(d.perDayMinor, 100000);
      expect(d.spentTodayMinor, 130000);
    });

    test(
      'no plan and no limit: no figure, spent today comes from the week bars',
      () {
        final j = _overview();
        final d = _build(j);
        expect(d.leftTodayMinor, isNull);
        expect(d.perDayMinor, isNull);
        expect(d.spentTodayMinor, 40000);
        expect(d.spentMonthMinor, 2345050);
      },
    );

    test('a plan with no per-day figure and no limit keeps both null', () {
      final d = _build(_overview(plan: _plan(perDay: null, leftToday: null)));
      expect(d.leftTodayMinor, isNull);
      expect(d.perDayMinor, isNull);
      expect(d.spentTodayMinor, 40000);
    });

    test('the week comes through in order, with future days marked', () {
      final d = _build(_overview());
      expect(d.weekDates.length, 7);
      expect(d.weekSpentMinor.length, 7);
      expect(d.weekFuture.length, 7);
      expect(d.weekDates.contains(d.todayKey), isTrue);
      expect(d.weekFuture[d.weekDates.indexOf(d.todayKey)], isFalse);
    });

    test('hidden is carried', () {
      expect(_build(_overview(), hidden: true).hidden, isTrue);
    });

    test('matches the native fixture', () {
      final json = jsonDecode(
        File('test/fixtures/widget_today_overview.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final want = jsonDecode(
        File('test/fixtures/widget_today_expected.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final d = _build(json);
      expect({
        'leftTodayMinor': d.leftTodayMinor,
        'perDayMinor': d.perDayMinor,
        'spentTodayMinor': d.spentTodayMinor,
        'spentMonthMinor': d.spentMonthMinor,
        'weekDates': d.weekDates,
        'weekSpentMinor': d.weekSpentMinor,
        'weekFuture': d.weekFuture,
        'todayKey': d.todayKey,
      }, want);
    });
  });

  group('the pin offer', () {
    Future<(ProviderContainer, ScaffoldMessengerState)> rig(
      WidgetTester t,
      FakeWidgetNative w, {
      Map<String, Object> prefs = const {},
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final p = await SharedPreferences.getInstance();
      final key = GlobalKey<ScaffoldMessengerState>();
      final container = ProviderContainer(
        overrides: [
          widgetNativeProvider.overrideWithValue(w),
          prefsProvider.overrideWithValue(p),
        ],
      );
      addTearDown(container.dispose);
      await t.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: key,
          theme: buildTheme(Brightness.light),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      return (container, key.currentState!);
    }

    testWidgets('is shown once, then never again', (t) async {
      final w = FakeWidgetNative()..canPin = true;
      final (c, m) = await rig(t, w);
      await t.runAsync(() => showSavedWithWidgetOffer(m, c, 'Plan saved'));
      await t.pump();
      expect(
        find.textContaining('Add the Today widget to your home screen'),
        findsOneWidget,
      );
      expect(find.text('Add'), findsOneWidget);
      expect(c.read(todayWidgetOfferedProvider), isTrue);
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Add'));
      expect(w.pinRequests, 1);

      m.hideCurrentSnackBar();
      await t.pumpAndSettle();
      await t.runAsync(
        () => showSavedWithWidgetOffer(m, c, 'Daily amount saved'),
      );
      await t.pump();
      expect(find.text('Daily amount saved'), findsOneWidget);
      expect(find.text('Add'), findsNothing);
    });

    testWidgets('stays quiet when the phone cannot pin', (t) async {
      final w = FakeWidgetNative()..canPin = false;
      final (c, m) = await rig(t, w);
      await t.runAsync(() => showSavedWithWidgetOffer(m, c, 'Plan saved'));
      await t.pump();
      expect(find.text('Plan saved'), findsOneWidget);
      expect(find.text('Add'), findsNothing);
      // Not used up: a later phone that can pin would still be offered.
      expect(c.read(todayWidgetOfferedProvider), isFalse);
    });

    testWidgets('was offered before: no offer', (t) async {
      final w = FakeWidgetNative()..canPin = true;
      final (c, m) = await rig(
        t,
        w,
        prefs: {'pref.todayWidgetOffered.v1': true},
      );
      await t.runAsync(() => showSavedWithWidgetOffer(m, c, 'Plan saved'));
      await t.pump();
      expect(find.text('Add'), findsNothing);
    });
  });

  group('the Settings row', () {
    Future<void> open(WidgetTester t, bool canPin) async {
      final List<Override> extra = [
        canPinTodayProvider.overrideWith((ref) async => canPin),
      ];
      await t.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          extra: extra,
        ),
      );
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('is there when the phone can pin, and asks to pin', (t) async {
      await open(t, true);
      expect(find.text('Today widget'), findsOneWidget);
      expect(find.text('Add it to your home screen'), findsOneWidget);
    });

    testWidgets('goes once the widget is pinned, so a second one is not offered', (t) async {
      final w = FakeWidgetNative()..canPin = true;
      final List<Override> extra = [widgetNativeProvider.overrideWithValue(w)];
      await t.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, extra: extra));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      await t.ensureVisible(find.text('Today widget'));
      await t.tap(find.text('Today widget'));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(w.pinRequests, 1);
      expect(find.text('Today widget'), findsNothing);
    });

    testWidgets('is hidden when it cannot', (t) async {
      await open(t, false);
      expect(find.text('Today widget'), findsNothing);
    });
  });
}

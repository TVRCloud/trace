import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/spend_limit.dart';
import 'package:trace_money/core/streak.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/spend_limit_card.dart';
import 'package:trace_money/features/home/spend_limit_screen.dart';
import 'package:trace_money/features/home/spend_limit_sheet.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';
import 'spend_limit_test.dart' show homeWith, limitJson;

// Saturday 24 Oct 2026, midday.
final _now = DateTime(2026, 10, 24, 12);
final _today = DateTime(2026, 10, 24);

Map<String, Object?> change(String from, int? daily, {int? weekly}) => {
  'from': from,
  'dailyAmount': daily,
  'weeklyAmount': weekly,
};

SpendLimit limitWith(
  List<Map<String, Object?>>? history, {
  int daily = 50000,
}) => SpendLimit.fromJson(limitJson(daily: daily, history: history));

LedgerTransaction spend(int daysBack, int paise) => LedgerTransaction(
  id: 't$daysBack',
  account: 'a',
  type: 'expense',
  amount: paise,
  category: 'food',
  date: DateTime(2026, 10, 24 - daysBack, 12),
);

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('history', () {
    // 1,000 a day until 20 Oct, then 500 from 21 Oct (local midnight).
    final hist = [
      change(DateTime(2026, 10, 21).toUtc().toIso8601String(), 50000),
      change(DateTime(2026, 9, 1).toUtc().toIso8601String(), 100000),
    ];

    test('is empty without the key, and with rubbish', () {
      expect(limitWith(null).history, isEmpty);
      expect(
        SpendLimit.fromJson({...limitJson(), 'history': 'x'}).history,
        isEmpty,
      );
      expect(
        limitWith([
          change('not a date', 1),
          {'x': 1},
        ]).history,
        isEmpty,
      );
    });

    test('is read oldest first whatever order the server sent', () {
      final l = limitWith(hist);
      expect(l.history.map((e) => e.dailyAmount), [100000, 50000]);
    });

    test(
      'a past day keeps the limit it had; today and later use the current one',
      () {
        final l = limitWith(hist);
        int? on(DateTime d) => l.limitOn(d, today: _today).daily;
        expect(
          on(DateTime(2026, 10, 20)),
          100000,
          reason: 'the day before the change',
        );
        expect(on(DateTime(2026, 10, 21)), 50000, reason: 'the day it changed');
        expect(on(DateTime(2026, 10, 23)), 50000);
        expect(on(_today), 50000);
        expect(
          on(DateTime(2026, 10, 25)),
          50000,
          reason: 'a later day uses the current limit',
        );
        expect(
          on(DateTime(2026, 8, 1)),
          100000,
          reason: 'before the first entry, the first one applies',
        );
      },
    );

    test('a change made today does not touch yesterday', () {
      final l = limitWith([
        change(DateTime(2026, 10, 1).toUtc().toIso8601String(), 100000),
        change(DateTime(2026, 10, 24).toUtc().toIso8601String(), 50000),
      ]);
      expect(l.limitOn(DateTime(2026, 10, 23), today: _today).daily, 100000);
      expect(l.limitOn(_today, today: _today).daily, 50000);
    });

    test('with no history (an older server) the current limit counts for every day', () {
      final l = limitWith(null);
      expect(l.limitOn(DateTime(2026, 9, 1), today: _today).daily, 50000);
    });

    test('the weekly amount is looked up the same way', () {
      final l = SpendLimit.fromJson(
        limitJson(
          weekly: 70000,
          history: [
            change(
              DateTime(2026, 10, 1).toUtc().toIso8601String(),
              100000,
              weekly: 300000,
            ),
            change(
              DateTime(2026, 10, 24).toUtc().toIso8601String(),
              100000,
              weekly: 70000,
            ),
          ],
        ),
      );
      expect(l.limitOn(DateTime(2026, 10, 10), today: _today).weekly, 300000);
      expect(l.limitOn(_today, today: _today).weekly, 70000);
    });
  });

  group('streak uses the limit of each day', () {
    Streak run(SpendLimit l, List<LedgerTransaction> t) => computeStreak(
      t,
      today: _now,
      from: DateTime(2026, 10, 10),
      dailyLimitOn: (d) => l.limitOn(d, today: _today).daily,
    );

    test('lowering the limit today does not break a day that was fine under the old one', () {
      // 800 spent 3 days ago: fine under 1,000, over 500.
      final txns = [spend(3, 80000)];
      final lowered = limitWith([
        change(DateTime(2026, 10, 1).toUtc().toIso8601String(), 100000),
        change(DateTime(2026, 10, 24).toUtc().toIso8601String(), 50000),
      ]);
      final s = run(lowered, txns);
      expect(
        s.current,
        15,
        reason: 'every day since 10 Oct is kept, including the 800 one',
      );
      // With today's limit applied to the past (the old bug) it would break.
      final oldBug = computeStreak(
        txns,
        today: _now,
        from: DateTime(2026, 10, 10),
        dailyLimit: 50000,
      );
      expect(oldBug.current, 3);
    });

    test(
      'raising the limit today does not rescue a day that was over the old one',
      () {
        final txns = [spend(3, 80000)];
        final raised = limitWith([
          change(DateTime(2026, 10, 1).toUtc().toIso8601String(), 50000),
          change(DateTime(2026, 10, 24).toUtc().toIso8601String(), 100000),
        ], daily: 100000);
        final s = run(raised, txns);
        expect(
          s.current,
          3,
          reason: 'the 800 day was over 500 then, so the run starts after it',
        );
        expect(
          s.days.firstWhere((d) => d.day == DateTime(2026, 10, 21)).kept,
          isFalse,
        );
      },
    );

    test('with no history it behaves as before', () {
      final txns = [spend(3, 80000)];
      expect(run(limitWith(null), txns).current, 3);
    });
  });

  group('the limit is changed from Plan, not Home', () {
    Widget app(
      Widget home, {
      HomeData? data,
      double scale = 1,
      Brightness b = Brightness.light,
    }) {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => home),
          GoRoute(
            path: '/plan/spend-limit',
            builder: (_, _) => const Text('PLAN SPEND LIMIT'),
          ),
        ],
      );
      return ProviderScope(
        overrides: defaultOverrides(FakeNative(), home: data),
        retry: (_, _) => null,
        child: MaterialApp.router(
          theme: buildTheme(b),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      );
    }

    testWidgets(
      'tapping the card on Home opens the Plan screen and no editor',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          app(const HomeScreen(), data: homeWith(limitJson())),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(SpendLimitCard));
        await tester.pumpAndSettle();
        expect(find.text('PLAN SPEND LIMIT'), findsOneWidget);
        expect(find.byType(SpendLimitSheet), findsNothing);
      },
    );

    testWidgets('the not-set prompt on Home also goes to Plan', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(const HomeScreen(), data: homeWith(null)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set a daily limit'));
      await tester.pumpAndSettle();
      expect(find.text('PLAN SPEND LIMIT'), findsOneWidget);
      expect(find.byType(SpendLimitSheet), findsNothing);
    });
  });

  group('SpendLimitScreen', () {
    Widget screen(
      HomeData data, {
      double scale = 1,
      Brightness b = Brightness.light,
    }) => harness(
      screen: const SpendLimitScreen(),
      brightness: b,
      textScale: scale,
      native: FakeNative(),
      home: data,
    );

    testWidgets(
      'shows the gauge, a Change limit button and the note that changes apply from today',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        await tester.pumpWidget(screen(homeWith(limitJson())));
        await tester.pumpAndSettle();
        expect(find.text('Spend limit'), findsOneWidget);
        expect(find.byType(SpendLimitCard), findsOneWidget);
        expect(find.text('Change limit'), findsOneWidget);
        expect(
          find.text(
            'Changes apply from today. Earlier days keep the limit they had.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('Change limit opens the editor, which repeats the note', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(screen(homeWith(limitJson())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change limit'));
      await tester.pumpAndSettle();
      expect(find.byType(SpendLimitSheet), findsOneWidget);
      expect(
        find.textContaining('earlier days keep the limit they had'),
        findsOneWidget,
      );
    });

    testWidgets(
      'lists the limit history, newest first, with what each day was judged by',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        final hist = [
          change(DateTime(2026, 9, 1).toUtc().toIso8601String(), 100000),
          change(DateTime(2026, 10, 21).toUtc().toIso8601String(), 50000),
        ];
        await tester.pumpWidget(screen(homeWith(limitJson(history: hist))));
        await tester.pumpAndSettle();
        expect(find.text('Now, since 21 Oct'), findsOneWidget);
        expect(find.textContaining('₹500 a day'), findsWidgets);
        expect(find.text('From 1 Sep 2026'), findsOneWidget);
        expect(find.textContaining('₹1,000 a day'), findsWidgets);
      },
    );

    testWidgets('with nothing set it invites a limit', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(screen(homeWith(null)));
      await tester.pumpAndSettle();
      expect(find.text('Set a limit'), findsOneWidget);
    });

    testWidgets('a server without limits says to update it', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(screen(homeWith(null, keyPresent: false)));
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('fits at 200% text in both themes', (tester) async {
      for (final b in Brightness.values) {
        usePhone(tester, logical: const Size(360, 1400));
        final hist = [
          change(DateTime(2026, 10, 21).toUtc().toIso8601String(), 50000),
        ];
        await tester.pumpWidget(
          screen(homeWith(limitJson(history: hist)), scale: 2, b: b),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}

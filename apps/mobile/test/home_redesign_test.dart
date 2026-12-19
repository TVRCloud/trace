import 'dart:async';
import 'dart:math' as math;

import 'package:trace_money/core/home.dart';
import 'package:trace_money/shared/skeleton.dart';

import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/home_hero.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _onWhite(Color c) => 1.05 / (_lum(c) + 0.05);

/// Dominant blue: the old palette's mistake. A card may be teal (green and
/// blue together) but not a blue metal.
bool _isBlue(Color c) => c.b > c.r * 1.25 && c.b > c.g * 1.25;

/// Home that stays loading until [gate] completes.
class _GatedHome extends HomeNotifier {
  _GatedHome(this.gate);
  final Future<HomeData> gate;

  @override
  Future<HomeData> build() => gate;
}

void main() {
  group('card palette', () {
    const types = ['bank', 'credit_card', 'cash', 'wallet', 'loan', 'investment', 'savings', 'other'];
    const networks = ['visa', 'mastercard', 'amex', 'rupay', 'diners', 'discover'];

    test('white text keeps 4.5:1 on both ends of every card colour', () {
      final all = <String, List<Color>>{
        for (final t in types) 'type $t': AppGradients.account(t),
        for (final n in networks) 'network $n': AppGradients.network(n)!,
      };
      for (final e in all.entries) {
        for (final c in e.value) {
          expect(_onWhite(c), greaterThanOrEqualTo(4.5), reason: '${e.key} $c');
        }
      }
    });

    test('no card is a blue metal', () {
      for (final t in types) {
        for (final c in AppGradients.account(t)) {
          expect(_isBlue(c), isFalse, reason: 'type $t $c');
        }
      }
      for (final n in networks) {
        for (final c in AppGradients.network(n)!) {
          expect(_isBlue(c), isFalse, reason: 'network $n $c');
        }
      }
    });

    test('an unknown network falls back to the account type', () {
      expect(AppGradients.network('unknown'), isNull);
      expect(AppGradients.network(null), isNull);
    });
  });

  group('Home', () {
    testWidgets('the accounts strip shows a same-height skeleton while Home loads, then the cards', (tester) async {
      usePhone(tester, logical: const Size(360, 2800));
      final gate = Completer<HomeData>();
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [homeProvider.overrideWith(() => _GatedHome(gate.future))],
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final strip = find.byWidgetPredicate((w) => w is SkeletonRegion && w.label == 'Loading your accounts');
      expect(strip, findsOneWidget);
      expect(find.byType(AccountCard), findsNothing);
      final skeletonBox = find.descendant(of: strip, matching: find.byType(SkeletonBox));
      final height = tester.getSize(skeletonBox).height;
      gate.complete(HomeData.fromJson(homeJson()));
      await tester.pumpAndSettle();
      expect(strip, findsNothing);
      expect(tester.getSize(find.byType(AccountCard).first).height, height);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('hero and review card fit, with no plan tiles in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 2800));
          await tester.pumpWidget(
            harness(screen: const HomeScreen(), brightness: b, textScale: scale, native: FakeNative()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final hero = find.byType(HomeHero);
          expect(find.descendant(of: hero, matching: find.text('Spent this week')), findsOneWidget);
          expect(find.descendant(of: hero, matching: find.text('Plan your month')), findsOneWidget);
          expect(find.text('Needs you'), findsOneWidget);
          expect(find.text('5 payments to review'), findsOneWidget);
          // Calm Home keeps the swipeable accounts strip under the hero; the spending card and capture row are gone.
          expect(find.descendant(of: find.byType(HomeScreen), matching: find.text('Accounts')), findsOneWidget);
          expect(find.byType(AccountCard), findsWidgets);
          expect(tester.getTopLeft(find.byType(AccountCard).first).dy, greaterThan(tester.getBottomLeft(hero).dy - 1));
          // Needs you sits right under the hero, above the accounts strip (audit H7).
          expect(tester.getTopLeft(find.text('Needs you')).dy, greaterThan(tester.getBottomLeft(hero).dy - 1));
          expect(
            tester.getTopLeft(find.text('Needs you')).dy,
            lessThan(tester.getTopLeft(find.byType(AccountCard).first).dy),
          );
          expect(find.text('Spending'), findsNothing);
          expect(find.text('Capture'), findsNothing);
          // The Plan tiles and the weekly review door moved to the Plan tab (ADR 0037).
          expect(find.text('All of Plan'), findsNothing);
          expect(find.text('Weekly review'), findsNothing);
          expect(find.text('Your plan'), findsNothing);
          // Lower down at 2x text: the page must come to rest (a fling to the end once never did).
          await tester.fling(find.byType(Scrollable).first, const Offset(0, -3000), 3000);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Adding is the New entry button beside the tabs, not a button on the page.
          expect(find.text('Add transaction'), findsNothing);
        });
      }
    }

    testWidgets('payments to review are a Needs you row', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      await tester.pumpWidget(harness(screen: const HomeScreen(), brightness: Brightness.light, native: FakeNative()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('need-review')), findsOneWidget);
      expect(find.text('5 payments to review'), findsOneWidget);
    });

    testWidgets('the hero fits above the tab bar on a small phone at 1x text', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: const HomeScreen(), brightness: Brightness.light, native: FakeNative()));
      await tester.pumpAndSettle();
      final hero = tester.getRect(find.byType(HomeHero));
      expect(hero.bottom, lessThanOrEqualTo(800 - AppSpace.tabBarClearance));
    });

    testWidgets('a fling to the end at 200% text comes to rest', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: const HomeScreen(), brightness: Brightness.dark, textScale: 2, native: FakeNative()),
      );
      await tester.pumpAndSettle();
      await tester.fling(find.byType(Scrollable).first, const Offset(0, -6000), 8000);
      await tester.pumpAndSettle();
      final pos = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(pos.pixels, closeTo(pos.maxScrollExtent, 1));
    });
  });
}

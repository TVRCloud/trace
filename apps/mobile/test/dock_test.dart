import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/dock/dock_tab.dart';
import 'package:trace_money/shared/glide_pill.dart';
import 'package:trace_money/shared/dock/dock_tab_button.dart';
import 'package:trace_money/theme/tokens.dart';

import 'app_test.dart' show app;
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

const _short = Size(360, 560);
const _tiny = Size(360, 330);

Finder get _tabs => find.byKey(const Key('tabBar'));
Finder get _pill => find.byTooltip('Show tabs');

Future<void> _scrollDown(WidgetTester tester, [double by = 300]) async {
  await tester.drag(find.byType(Scrollable).first, Offset(0, -by));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _boot(WidgetTester tester, {Size size = _short}) async {
  usePhone(tester, logical: size);
  await tester.pumpWidget(app(FakeNative(), connected: true));
  await tester.pumpAndSettle();
}

void main() {
  group('collapses while reading down', () {
    testWidgets('expanded at rest: four icons, no pill', (tester) async {
      await _boot(tester);
      expect(_tabs, findsOneWidget);
      expect(_pill, findsNothing);
      for (final t in dockTabs) {
        expect(find.descendant(of: _tabs, matching: find.text(t.label)), findsNothing, reason: 'icons only');
      }
    });

    testWidgets('scrolling down collapses to the pill, scrolling up expands', (tester) async {
      await _boot(tester);
      await _scrollDown(tester);
      expect(_pill, findsOneWidget);
      expect(_tabs, findsNothing);
      expect(find.text('Home'), findsWidgets);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
      expect(_pill, findsNothing);
    });

    testWidgets('stopping for 1.2 s expands it', (tester) async {
      await _boot(tester);
      await _scrollDown(tester);
      expect(_pill, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
    });

    testWidgets('tapping the pill expands it', (tester) async {
      await _boot(tester);
      await _scrollDown(tester);
      await tester.tap(_pill);
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
    });

    testWidgets('a tab change expands it', (tester) async {
      await _boot(tester, size: _tiny);
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      await _scrollDown(tester, 250);
      expect(_pill, findsOneWidget);
      await tester.binding.handlePopRoute(); // back from a tab goes to Home
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
      expect(_pill, findsNothing);
    });

    testWidgets('reaching the top expands it', (tester) async {
      await _boot(tester);
      await _scrollDown(tester);
      expect(_pill, findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
    });

    testWidgets('a horizontal scroll does not collapse it', (tester) async {
      await _boot(tester);
      final controller = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(controller.position.axis, Axis.vertical);
      await tester.drag(find.byType(Scrollable).first, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(_tabs, findsOneWidget);
    });

    testWidgets('never collapses with remove animations', (tester) async {
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      await _boot(tester);
      await _scrollDown(tester);
      expect(_tabs, findsOneWidget);
      expect(_pill, findsNothing);
    });
  });

  group('semantics and badge', () {
    testWidgets('tabs, the pill and New entry are labelled; selected is announced', (tester) async {
      final handle = tester.ensureSemantics();
      await _boot(tester);
      expect(find.bySemanticsLabel('Transactions, 5 to review'), findsWidgets);
      expect(find.bySemanticsLabel('Home'), findsWidgets);
      expect(find.bySemanticsLabel('New entry'), findsOneWidget);
      expect(
        tester.getSemantics(find.descendant(of: _tabs, matching: find.byTooltip('Home'))).flagsCollection.isSelected,
        isNotNull,
      );
      await _scrollDown(tester);
      expect(find.bySemanticsLabel(RegExp(r'^Home, 5 to review|^Home, show tabs')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Transactions selected: the count follows the name in the pill', (tester) async {
      await _boot(tester, size: _tiny);
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      await _scrollDown(tester, 250);
      expect(_pill, findsOneWidget);
      expect(find.descendant(of: _pill, matching: find.text('Transactions')), findsOneWidget);
      expect(find.descendant(of: _pill, matching: find.text('5')), findsOneWidget);
    });

    testWidgets('the review badge is ink with onPrimary text, never expense red (P4)', (tester) async {
      await _boot(tester, size: _tiny);
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      final c = Theme.of(tester.element(_tabs)).extension<AppColors>()!;
      final badge = tester.widget<Badge>(find.descendant(of: _tabs, matching: find.byType(Badge)).first);
      expect(badge.backgroundColor, c.ink);
      expect(badge.textColor, c.onPrimary);
      await _scrollDown(tester, 250);
      final pill = tester.widget<Badge>(find.descendant(of: _pill, matching: find.byType(Badge)).first);
      expect(pill.backgroundColor, c.ink);
      expect(pill.backgroundColor, isNot(c.expense));
    });

    testWidgets('another tab selected: a dot, no count', (tester) async {
      await _boot(tester);
      await _scrollDown(tester);
      expect(_pill, findsOneWidget);
      expect(find.descendant(of: _pill, matching: find.byType(Badge)), findsOneWidget);
      expect(find.descendant(of: _pill, matching: find.text('5')), findsNothing);
    });
  });

  testWidgets('touch targets are at least 48 and the pill name stops growing at 1.3x', (tester) async {
    usePhone(tester, logical: const Size(320, 640));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    await tester.pumpWidget(app(FakeNative(), connected: true));
    await tester.pumpAndSettle();
    for (final t in dockTabs) {
      final r = tester.getRect(find.descendant(of: _tabs, matching: find.byTooltip(t.label)));
      expect(r.height, greaterThanOrEqualTo(48));
      expect(r.width, greaterThanOrEqualTo(48));
    }
    expect(tester.getSize(find.byKey(const Key('newEntry'))).shortestSide, greaterThanOrEqualTo(48));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    final b = tester.getRect(find.byKey(const Key('newEntry')));
    expect(b.right, lessThanOrEqualTo(320));
  });

  group('review fixes', () {
    testWidgets('a scroll in an offstage branch does not collapse the dock', (tester) async {
      await _boot(tester, size: _tiny);
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      // Home is now offstage; its scrollable is still in the tree.
      final homeScroll = find.byType(Scrollable, skipOffstage: false).first;
      final position = tester.state<ScrollableState>(homeScroll).position;
      for (var i = 1; i <= 10; i++) {
        position.jumpTo(i * 60.0);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(position.pixels, greaterThan(100), reason: 'the offstage page did scroll');
      expect(_tabs, findsOneWidget);
      expect(_pill, findsNothing);
    });

    testWidgets('small upward jitter keeps reading from adding up to a collapse', (tester) async {
      await _boot(tester);
      final g = await tester.startGesture(tester.getCenter(find.byType(Scrollable).first));
      await g.moveBy(const Offset(0, -30)); // past the touch slop
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, -20));
        await tester.pump();
        await g.moveBy(const Offset(0, 3)); // a little back up
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(_tabs, findsOneWidget, reason: '12 x 20 px down, each followed by 3 px up');
      expect(_pill, findsNothing);
      // Reading straight down on still collapses.
      for (var i = 0; i < 4; i++) {
        await g.moveBy(const Offset(0, -20));
        await tester.pump();
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_pill, findsOneWidget);
    });

    testWidgets('only the showing side is in semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await _boot(tester);
      expect(find.bySemanticsLabel(RegExp(r'show tabs')), findsNothing);
      await _scrollDown(tester);
      expect(find.bySemanticsLabel(RegExp(r'show tabs')), findsOneWidget);
      expect(find.bySemanticsLabel('Plan'), findsNothing);
      handle.dispose();
    });

    testWidgets('a two-digit count at 2x text fits the collapsed pill', (tester) async {
      usePhone(tester, logical: const Size(320, 330));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      await _scrollDown(tester, 250);
      expect(_pill, findsOneWidget);
      expect(tester.takeException(), isNull);
      final pill = tester.getRect(_pill);
      final plus = tester.getRect(find.byKey(const Key('newEntry')));
      expect(pill.right, lessThanOrEqualTo(plus.left));
    });
  });

  group('tab change', () {
    double lensX(WidgetTester t) =>
        t.getTopLeft(find.descendant(of: _tabs, matching: find.byType(DecoratedBox)).first).dx;

    testWidgets('the lens glides between the tabs on the same dock', (tester) async {
      await _boot(tester);
      final dock = tester.state(find.descendant(of: _tabs, matching: find.byType(GlideSegments)));
      final start = lensX(tester);
      await tester.tap(find.descendant(of: _tabs, matching: find.byTooltip('Transactions')));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 100));
      final mid = lensX(tester);
      expect(mid, greaterThan(start));
      await tester.pumpAndSettle();
      final end = lensX(tester);
      expect(find.text('Eva Novak'), findsOneWidget);
      expect(mid, lessThan(end), reason: 'still gliding at 100 ms');
      final tabW = tester.getSize(find.descendant(of: _tabs, matching: find.byType(DockTabButton)).first).width;
      expect(end - start, closeTo(tabW, 1));
      expect(tester.state(find.descendant(of: _tabs, matching: find.byType(GlideSegments))), same(dock), reason: 'same State, same controller');
    });
  });
}

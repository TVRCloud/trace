import 'package:trace_money/app.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/shared/window_class.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget app(FakeNative native) => ProviderScope(
  overrides: [...defaultOverrides(native), sessionProvider.overrideWith(() => Session(true))],
  retry: (_, _) => null,
  child: const TraceApp(),
);

void main() {
  group('WindowClass', () {
    test('the width decides the class, at the breakpoints', () {
      expect(WindowClass.forWidth(360), WindowClass.compact);
      expect(WindowClass.forWidth(AppBreakpoints.medium - 0.1), WindowClass.compact);
      expect(WindowClass.forWidth(AppBreakpoints.medium), WindowClass.medium);
      expect(WindowClass.forWidth(AppBreakpoints.expanded - 0.1), WindowClass.medium);
      expect(WindowClass.forWidth(AppBreakpoints.expanded), WindowClass.expanded);
      expect(WindowClass.forWidth(1376), WindowClass.expanded);
    });

    test('only wide windows have a rail and a capped column', () {
      expect(WindowClass.compact.hasRail, isFalse);
      expect(WindowClass.medium.hasRail && WindowClass.expanded.hasRail, isTrue);
      expect(WindowClass.compact.contentMaxWidth, double.infinity);
      expect(WindowClass.medium.contentMaxWidth, AppLayout.contentMedium);
      expect(WindowClass.expanded.contentMaxWidth, AppLayout.contentExpanded);
    });
  });

  group('shell', () {
    testWidgets('a phone keeps the floating bar and has no rail', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeNative()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tabBar')), findsOneWidget);
      expect(find.byKey(const Key('sideRail')), findsNothing);
    });

    for (final (name, size) in [
      ('an iPad upright', const Size(834, 1194)),
      ('an iPad 13-inch on its side', const Size(1376, 1032)),
      ('a phone on its side', const Size(800, 360)),
    ]) {
      testWidgets('$name shows the side rail with all four tabs and New entry, and no bar', (tester) async {
        usePhone(tester, logical: size);
        await tester.pumpWidget(app(FakeNative()));
        await tester.pumpAndSettle();
        final rail = find.byKey(const Key('sideRail'));
        expect(rail, findsOneWidget);
        expect(find.byKey(const Key('tabBar')), findsNothing);
        for (final tab in ['Home', 'Transactions', 'Plan', 'Accounts']) {
          expect(
            find.descendant(of: rail, matching: find.byTooltip(tab)),
            findsOneWidget,
            reason: tab,
          );
        }
        expect(find.descendant(of: rail, matching: find.byKey(const Key('newEntry'))), findsOneWidget);
        // The Review count rides on the Transactions icon, as in the bar.
        expect(find.descendant(of: rail, matching: find.text('5')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a tap in the rail changes the tab, and tapping the active one keeps it', (tester) async {
      usePhone(tester, logical: const Size(834, 1194));
      await tester.pumpWidget(app(FakeNative()));
      await tester.pumpAndSettle();
      final rail = find.byKey(const Key('sideRail'));
      await tester.tap(find.descendant(of: rail, matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
      await tester.tap(find.descendant(of: rail, matching: find.byTooltip('Accounts')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
      // Tapping the active tab again stays on it.
      await tester.tap(find.descendant(of: rail, matching: find.byTooltip('Accounts')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
    });

    testWidgets('resizing the window swaps the bar for the rail and back, keeping the tab and the page state', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeNative()));
      await tester.pumpAndSettle();
      // Home scrolls a little on a phone.
      final scrollable = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).first;
      tester.state<ScrollableState>(scrollable).position.jumpTo(100);
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(scrollable).position.pixels, 100);

      final page = tester.state<ScrollableState>(scrollable);

      tester.view.physicalSize = const Size(834, 1194) * 3;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sideRail')), findsOneWidget);
      expect(find.byKey(const Key('tabBar')), findsNothing);
      // The same page, not one rebuilt from nothing: its state lives on and is still scrolled.
      expect(page.mounted, isTrue);
      // (Home no longer fills the taller window, so the offset itself clamps back to 0 there.)

      tester.view.physicalSize = const Size(390, 844) * 3;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tabBar')), findsOneWidget);
      expect(find.byKey(const Key('sideRail')), findsNothing);
      expect(page.mounted, isTrue);
      // (Home no longer fills the taller window, so the offset itself clamps back to 0 there.)
      expect(
        find.descendant(of: find.byKey(const Key('tabBar')), matching: find.byTooltip('Accounts')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('the rail floats in the vertical middle of a tall window', (tester) async {
      usePhone(tester, logical: const Size(834, 1194));
      await tester.pumpWidget(app(FakeNative()));
      await tester.pumpAndSettle();
      final rail = tester.getRect(find.byKey(const Key('sideRail')));
      final column = tester.getRect(
        find.descendant(of: find.byKey(const Key('sideRail')), matching: find.byTooltip('Home')),
      );
      expect(column.top, greaterThan(300), reason: 'not stuck to the top');
      expect(rail.height, 1194);
      // The tabs and the New entry button under them float together.
      final first = tester.getRect(
        find.descendant(of: find.byKey(const Key('sideRail')), matching: find.byTooltip('Home')),
      );
      final last = tester.getRect(
        find.descendant(of: find.byKey(const Key('sideRail')), matching: find.byKey(const Key('newEntry'))),
      );
      final middle = (first.top + last.bottom) / 2;
      expect(middle, closeTo(1194 / 2, 4));
    });

    testWidgets('in a window shorter than the rail it scrolls, and its last button can be reached', (tester) async {
      usePhone(tester, logical: const Size(700, 240));
      await tester.pumpWidget(app(FakeNative()));
      await tester.pumpAndSettle();
      final rail = find.byKey(const Key('sideRail'));
      final newEntry = find.descendant(of: rail, matching: find.byKey(const Key('newEntry')));
      expect(tester.getRect(newEntry).bottom, greaterThan(240), reason: 'starts below the window');
      await tester.drag(rail, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getRect(newEntry).bottom, lessThanOrEqualTo(240));
      expect(newEntry.hitTestable(), findsOneWidget);
      await tester.tap(find.descendant(of: rail, matching: find.byTooltip('Accounts')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('page column', () {
    Future<double> columnWidth(WidgetTester tester, Size size) async {
      usePhone(tester, logical: size);
      await tester.pumpWidget(
        harness(
          screen: const LargeTitleScaffold(
            title: 'Plan',
            children: [SizedBox(key: Key('probe'), height: 40)],
          ),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      return tester.getSize(find.byKey(const Key('probe'))).width;
    }

    testWidgets('a phone uses the width minus the gutters', (tester) async {
      expect(await columnWidth(tester, const Size(390, 800)), 390 - 2 * AppSpace.gutter);
    });

    testWidgets('a medium window caps the column and centres it', (tester) async {
      expect(await columnWidth(tester, const Size(700, 900)), AppLayout.contentMedium);
    });

    testWidgets('an expanded window caps it wider', (tester) async {
      expect(await columnWidth(tester, const Size(1200, 900)), AppLayout.contentExpanded);
    });
  });

  group('sheets', () {
    Future<Rect> sheetRect(WidgetTester tester, Size size) async {
      usePhone(tester, logical: size);
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSheet<void>(
                context,
                builder: (_) => ListView(children: const [SizedBox(key: Key('sheetBody'), height: 3000)]),
              ),
              child: const Text('open'),
            ),
          ),
          brightness: Brightness.light,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return tester.getRect(find.byType(DraggableScrollableSheet));
    }

    testWidgets('on a phone the sheet spans the window and stands at 94% of the height', (tester) async {
      final r = await sheetRect(tester, const Size(390, 800));
      expect(r.width, 390);
      expect(r.height, closeTo(800 * 0.94, 2));
    });

    testWidgets('on a wide window the sheet is a centred form sheet, shorter than on a phone', (tester) async {
      final r = await sheetRect(tester, const Size(1024, 800));
      expect(r.width, AppLayout.sheetMaxWidth);
      expect(r.center.dx, closeTo(512, 1));
      expect(r.height, closeTo(800 * 0.88, 2));
    });

    testWidgets('on a phone on its side the sheet takes the whole height', (tester) async {
      final r = await sheetRect(tester, const Size(800, 360));
      expect(r.height, closeTo(360, 2));
    });

    // The add sheet's keypad stayed put while its top came down: the sheet shrank instead of sliding.
    for (final guard in [true, false]) {
      testWidgets('dragging down slides a pinned bar with the sheet (guardDiscard: $guard)', (tester) async {
        usePhone(tester, logical: const Size(390, 800));
        await tester.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  guardDiscard: guard,
                  builder: (_) => Column(
                    children: [
                      Expanded(
                        child: ListView(children: const [SizedBox(key: Key('sheetBody'), height: 3000)]),
                      ),
                      const SizedBox(key: Key('pinned'), height: 80, width: double.infinity),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
            brightness: Brightness.light,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final pinnedBefore = tester.getTopLeft(find.byKey(const Key('pinned'))).dy;
        // The height the sheet's sizes are a share of.
        final available = tester.getRect(find.byType(DraggableScrollableSheet)).height / 0.94;
        final bodyBefore = tester.getTopLeft(find.byKey(const Key('sheetBody'))).dy;

        // Past the medium detent (0.55 of 800) for a plain sheet, so both cases are below their lowest detent.
        final gesture = await tester.startGesture(tester.getCenter(find.byType(ListView)));
        for (var i = 0; i < 20; i++) {
          await gesture.moveBy(const Offset(0, 20));
          await tester.pump();
        }
        final pinnedAfter = tester.getTopLeft(find.byKey(const Key('pinned'))).dy;
        final bodyAfter = tester.getTopLeft(find.byKey(const Key('sheetBody'))).dy;
        await gesture.up();
        await tester.pumpAndSettle();

        final moved = bodyAfter - bodyBefore;
        expect(moved, greaterThan(100));
        if (guard) {
          // One detent: the whole drag is a slide, the bar moves exactly with the top.
          expect(pinnedAfter - pinnedBefore, closeTo(moved, 1));
        } else {
          // Shrinks to the medium detent first (the bar holds still), then slides with the top.
          expect(pinnedAfter - pinnedBefore, closeTo(moved - (0.94 - 0.55) * available, 1));
        }
      });
    }

    testWidgets('keeping the edits after dragging a form to its minimum springs it back up', (tester) async {
      usePhone(tester, logical: const Size(390, 800));
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSheet<void>(
                context,
                guardDiscard: true,
                builder: (c) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => SheetDiscardGuard.setDirty(c, true));
                  return Column(
                    children: [
                      Expanded(
                        child: ListView(children: const [SizedBox(key: Key('sheetBody'), height: 3000)]),
                      ),
                      const SizedBox(key: Key('pinned'), height: 80, width: double.infinity),
                    ],
                  );
                },
              ),
              child: const Text('open'),
            ),
          ),
          brightness: Brightness.light,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final open = tester.getRect(find.byType(DraggableScrollableSheet));
      final pinnedOpen = tester.getTopLeft(find.byKey(const Key('pinned'))).dy;

      await tester.drag(find.byType(ListView), const Offset(0, 700));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(tester.getRect(find.byType(DraggableScrollableSheet)).height, closeTo(open.height, 1));
      expect(tester.getTopLeft(find.byKey(const Key('pinned'))).dy, closeTo(pinnedOpen, 1));
    });
  });
}

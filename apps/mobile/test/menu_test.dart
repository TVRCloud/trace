import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trace_money/shared/menu.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget _app(List<AppMenuEntry> items, {Brightness b = Brightness.light, double scale = 1, bool enabled = true}) => harness(
  screen: Scaffold(
    body: Align(alignment: Alignment.topRight, child: AppMenuButton(key: const Key('menu'), items: items, enabled: enabled)),
  ),
  brightness: b,
  textScale: scale,
  native: FakeNative(),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('menu')));
  await tester.pumpAndSettle();
}

void main() {
  late List<String> taps;
  List<AppMenuEntry> items({bool deleteEnabled = true}) => [
    AppMenuItem(key: const Key('a'), icon: LucideIcons.pencil, label: 'Edit all details', onTap: () => taps.add('a')),
    const AppMenuNote('Changed 2 days ago', key: Key('note')),
    AppMenuItem(
      key: const Key('d'),
      icon: LucideIcons.trash2,
      label: 'Delete',
      destructive: true,
      enabled: deleteEnabled,
      reason: deleteEnabled ? null : 'Needs a connection.',
      onTap: () => taps.add('d'),
    ),
  ];

  setUp(() => taps = []);

  testWidgets('rows are 48 tall, show the icon, and a tap closes the menu then runs the action', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(items()));
    expect(tester.getSize(find.byKey(const Key('menu'))).shortestSide, greaterThanOrEqualTo(48));
    await _open(tester);
    expect(tester.getSize(find.byKey(const Key('a'))).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byKey(const Key('d'))).height, greaterThanOrEqualTo(48));
    expect(find.byIcon(LucideIcons.pencil), findsOneWidget);
    await tester.tap(find.byKey(const Key('a')));
    await tester.pumpAndSettle();
    expect(taps, ['a']);
    expect(find.byKey(const Key('a')), findsNothing);
  });

  testWidgets('destructive item is in the expense colour, under a hairline', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(items()));
    await _open(tester);
    final c = tester.element(find.byKey(const Key('d'))).colors;
    expect(tester.widget<Text>(find.text('Delete')).style?.color, c.expense);
    expect(tester.widget<Text>(find.text('Edit all details')).style?.color, c.ink);
    // Hairline: a 1px box between the note and Delete.
    final hair = find.byWidgetPredicate((w) => w is SizedBox && w.height == 1);
    expect(hair, findsOneWidget);
    expect(tester.getTopLeft(hair).dy, greaterThan(tester.getBottomLeft(find.byKey(const Key('note'))).dy - 1));
    expect(tester.getTopLeft(hair).dy, lessThan(tester.getTopLeft(find.byKey(const Key('d'))).dy));
  });

  testWidgets('a disabled item shows its reason, ignores taps and says so to TalkBack', (tester) async {
    usePhone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(items(deleteEnabled: false)));
    await _open(tester);
    expect(find.text('Needs a connection.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('d')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(find.byKey(const Key('d')), findsOneWidget);
    final node = tester.getSemantics(find.byKey(const Key('d')));
    expect(node.label, 'Delete');
    expect(node.hint, 'Needs a connection.');
    expect(node.flagsCollection.isEnabled, Tristate.isFalse);
    expect(node.flagsCollection.isButton, isTrue);
    final live = tester.getSemantics(find.byKey(const Key('a')));
    expect(live.flagsCollection.isEnabled, Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('Escape closes it, and Enter on the focused row runs it', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(items()));
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('a')), findsNothing);
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, ['a']);
  });

  testWidgets('a disabled button does not open', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(items(), enabled: false));
    await tester.tap(find.byKey(const Key('menu')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('a')), findsNothing);
  });

  for (final b in Brightness.values) {
    testWidgets('long labels wrap at 200% text and stay inside the window (${b.name})', (tester) async {
      usePhone(tester, logical: const Size(320, 640));
      await tester.pumpWidget(
        _app(
          [
            AppMenuItem(key: const Key('a'), icon: LucideIcons.copy, label: 'Copy reference 0190abcd and a long tail to force wrapping', onTap: () {}),
            AppMenuItem(key: const Key('d'), icon: LucideIcons.trash2, label: 'Delete', destructive: true, enabled: false, reason: 'You are offline. Delete needs a connection.', onTap: () {}),
          ],
          b: b,
          scale: 2,
        ),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);
      final box = tester.getRect(find.byKey(const Key('a')));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(320));
      expect(box.height, greaterThan(48));
    });
  }
}

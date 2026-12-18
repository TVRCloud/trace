import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/activity/ledger_receipt_parts.dart';
import 'package:trace_money/features/settings/battery_screen.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/shared/scale.dart';
import 'package:trace_money/shared/sheet_kit.dart';
import 'package:trace_money/shared/sheet_surface.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/tiles.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';

/// The shared-widget fixes of the design audit (P1, P2, P3, P5, P8, P10), each at 100% and 200% text.

Widget _app(Widget child, {double scale = 1, Brightness brightness = Brightness.light, double width = 360}) => MaterialApp(
  theme: buildTheme(brightness),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: true),
    child: Scaffold(
      body: SingleChildScrollView(child: SizedBox(width: width, child: child)),
    ),
  ),
);

const _long =
    'The day before and on the day, for every bill you have set up, at the time you choose in the notification settings.';

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 2.0]) {
    group('${scale}x text', () {
      testWidgets('P2: a ListRow subtitle takes two lines, and the title may too', (t) async {
        await t.pumpWidget(
          _app(
            scale: scale,
            const ListRow(title: 'Upcoming bills and reminders for every account', subtitle: _long, chevron: true),
          ),
        );
        final style = Theme.of(t.element(find.byType(ListRow))).textTheme.bodySmall!;
        final line = TextPainter(
          text: TextSpan(text: 'x', style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout();
        final h = t.getSize(find.text(_long)).height;
        expect(h, greaterThan(line.height * 1.5), reason: 'more than one line shows');
        if (scale == 1) expect(h, lessThanOrEqualTo(line.height * 2.1), reason: 'and at most two at 100%');
        final sub = t.widget<Text>(find.text(_long));
        expect(sub.maxLines, scale == 1 ? 2 : isNull);
        expect(t.widget<Text>(find.text('Upcoming bills and reminders for every account')).maxLines, scale == 1 ? 2 : isNull);
      });

      testWidgets('P8: icon buttons and text buttons are at least 48 dp', (t) async {
        await t.pumpWidget(
          _app(
            scale: scale,
            Column(
              children: [
                IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
                TextButton(onPressed: () {}, child: const Text('Go')),
              ],
            ),
          ),
        );
        expect(AppSizes.tapTarget, 48);
        expect(t.getSize(find.byType(IconButton)).height, greaterThanOrEqualTo(48));
        expect(t.getSize(find.byType(IconButton)).width, greaterThanOrEqualTo(48));
        expect(t.getSize(find.byType(TextButton)).height, greaterThanOrEqualTo(48));
      });

      testWidgets('P10: dialog text keeps 24 dp from the edge, and Cancel is ink', (t) async {
        late BuildContext ctx;
        await t.pumpWidget(
          _app(
            scale: scale,
            Builder(
              builder: (c) {
                ctx = c;
                return const SizedBox(height: 10);
              },
            ),
          ),
        );
        unawaited(
          confirmDestructive(ctx, title: 'Sign out', body: 'You can sign in again any time.', action: 'Sign out'),
        );
        await t.pumpAndSettle();
        final dialog = t.getTopLeft(find.descendant(of: findDialog, matching: find.byType(Material)).first);
        expect(t.getTopLeft(find.text('Sign out').first).dx - dialog.dx, closeTo(24, 0.5), reason: 'title');
        expect(t.getTopLeft(find.text('You can sign in again any time.')).dx - dialog.dx, closeTo(24, 0.5), reason: 'body');
        expect(t.getTopLeft(find.text('Sign out').first).dy - dialog.dy, closeTo(24, 0.5), reason: 'top');
        final c = t.element(findDialog).colors;
        Color fg(String label) {
          final b = t.widget<TextButton>(find.widgetWithText(TextButton, label));
          return b.style!.foregroundColor!.resolve({})!;
        }

        expect(fg('Cancel'), c.ink, reason: 'Cancel is ink, not the ember');
        expect(fg('Cancel'), isNot(c.link));
        expect(fg('Sign out'), c.expense, reason: 'the destructive action is red');
        final cancel = t.widget<TextButton>(find.widgetWithText(TextButton, 'Cancel')).style!.textStyle!.resolve({})!;
        final action = t.widget<TextButton>(find.widgetWithText(TextButton, 'Sign out')).style!.textStyle!.resolve({})!;
        expect(action.fontWeight, FontWeight.w600);
        expect(cancel.fontWeight, isNot(FontWeight.w600));
      });

      testWidgets('P1: RowIcon, its letter and the chevron grow with the text and the letter stays inside', (t) async {
        await t.pumpWidget(
          _app(
            scale: scale,
            const Column(
              children: [
                ListRow(leading: RowIcon(null, letter: 'W', color: RowColors.blue), title: 'WhatsApp', chevron: true),
                ListRow(leading: RowIcon(Icons.battery_charging_full_rounded), title: 'Battery', chevron: true),
              ],
            ),
          ),
        );
        expect(t.takeException(), isNull);
        final icon = t.getSize(find.byType(RowIcon).first);
        expect(icon.width, scale == 1 ? RowIcon.size : closeTo(RowIcon.size * 1.6, 0.01));
        expect(icon.width, icon.height);
        final letter = t.getRect(find.text('W'));
        final disc = t.getRect(find.byType(RowIcon).first);
        expect(disc.contains(letter.topLeft) && disc.contains(letter.bottomRight), isTrue, reason: 'letter inside disc');
        final chevron = t.widget<Icon>(find.byIcon(Icons.chevron_right_rounded).first);
        expect(chevron.size, scale == 1 ? 22 : closeTo(22 * 1.6, 0.01));
        // The hairline of a group starts where the text does.
        expect(ListRow.textInsetOf(t.element(find.byType(RowIcon).first)), 16 + icon.width + 12);
      });

      testWidgets('P1: the battery step numbers stay in their discs', (t) async {
        await t.pumpWidget(harness(screen: const BatteryScreen(), brightness: Brightness.light, textScale: scale, native: FakeNative()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final disc = find.ancestor(of: find.text('1'), matching: find.byType(Container)).first;
        final size = t.getSize(disc);
        expect(size.width, scale == 1 ? 26 : closeTo(26 * 1.6, 0.01));
        final n = t.getRect(find.text('1'));
        final box = t.getRect(disc);
        expect(box.contains(n.topLeft) && box.contains(n.bottomRight), isTrue);
      });

      testWidgets('P1: "80%" stays on one line inside the budget ring', (t) async {
        await t.pumpWidget(
          _app(
            scale: scale,
            const Align(
              alignment: Alignment.centerLeft,
              child: LiveRing(value: 0.8, color: RowColors.amber, child: Text('80%')),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        final ring = t.getRect(find.byType(LiveRing));
        expect(ring.width, scale == 1 ? 64 : closeTo(64 * 1.6, 0.01));
        final text = t.getRect(find.text('80%'));
        expect(ring.contains(text.topLeft) && ring.contains(text.bottomRight), isTrue);
        final style = DefaultTextStyle.of(t.element(find.text('80%'))).style;
        final line = TextPainter(
          text: TextSpan(text: '80%', style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout();
        expect(text.height, lessThanOrEqualTo(line.height + 1), reason: 'one line, not "80 / %"');
      });

      testWidgets('P1: TileIcon grows with the text up to 1.6x', (t) async {
        await t.pumpWidget(_app(scale: scale, const Align(alignment: Alignment.centerLeft, child: TileIcon(Icons.error_outline_rounded, size: 56))));
        expect(t.getSize(find.byType(TileIcon)).width, scale == 1 ? 56 : closeTo(56 * 1.6, 0.01));
      });
    });
  }

  testWidgets('P1: scaledIconSize follows the scaler and respects max', (t) async {
    late double a, b, c;
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Builder(
            builder: (ctx) {
              a = scaledIconSize(ctx, 20);
              b = scaledIconSize(ctx, 20, max: 2);
              c = scaledIconSize(ctx, 20, max: 5);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(a, closeTo(32, 1e-9));
    expect(b, closeTo(40, 1e-9));
    expect(c, closeTo(60, 1e-9));
    await t.pumpWidget(MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(0.8)), child: Builder(builder: (ctx) {
      a = scaledIconSize(ctx, 20);
      return const SizedBox();
    })));
    expect(a, 20, reason: 'never below the base');
  });

  group('P3: a group on a sheet', () {
    Future<Color?> cardColour(WidgetTester t, Brightness b, {required bool onSheet}) async {
      Widget group = const GroupedSection(children: [ListRow(title: 'Row')]);
      if (onSheet) group = SheetSurfaceScope(child: group);
      await t.pumpWidget(_app(group, brightness: b));
      await t.pumpAndSettle(); // the theme change animates
      return t.widget<Card>(find.byType(Card)).color;
    }

    testWidgets('light on a sheet: card2, so it has an edge on the white sheet', (t) async {
      final colour = await cardColour(t, Brightness.light, onSheet: true);
      final c = t.element(find.byType(Card)).colors;
      expect(colour, c.card2);
      expect(c.card2, isNot(c.card));
    });

    testWidgets('light on a page, and dark anywhere: unchanged', (t) async {
      expect(await cardColour(t, Brightness.light, onSheet: false), isNull);
      expect(await cardColour(t, Brightness.dark, onSheet: true), isNull);
    });

    testWidgets('the receipt group follows the same rule', (t) async {
      await t.pumpWidget(_app(const SheetSurfaceScope(child: ReceiptGroup(rows: [ReceiptRow(label: 'Category', text: 'Food')]))));
      expect(t.widget<Card>(find.byType(Card)).color, t.element(find.byType(Card)).colors.card2);
    });
  });

  group('P5: Delete account', () {
    for (final b in Brightness.values) {
      testWidgets('the final button is red (${b.name})', (t) async {
        await t.pumpWidget(
          _app(brightness: b, ProgressButton(label: 'Delete account', phase: SavePhase.idle, onPressed: () {}, destructive: true)),
        );
        final c = t.element(find.byType(FilledButton)).colors;
        final style = t.widget<FilledButton>(find.byType(FilledButton)).style!;
        expect(style.backgroundColor!.resolve({}), c.expense);
        expect(style.foregroundColor!.resolve({}), c.onPrimary);
      });
    }

    testWidgets('a plain ProgressButton stays the primary colour', (t) async {
      await t.pumpWidget(_app(ProgressButton(label: 'Save', phase: SavePhase.idle, onPressed: () {})));
      expect(t.widget<FilledButton>(find.byType(FilledButton)).style!.backgroundColor?.resolve({}), isNull);
    });
  });
}

import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget titled(
  String title, {
  double scale = 1,
  TextDirection dir = TextDirection.ltr,
  Brightness b = Brightness.light,
}) => harness(
  screen: Directionality(
    textDirection: dir,
    child: DetailScaffold(title: title, children: const [SizedBox(height: 40)]),
  ),
  brightness: b,
  textScale: scale,
  native: FakeNative(),
);

Finder largeFinder(String title) =>
    find.byWidgetPredicate((w) => w is Text && w.data == title && w.maxLines == 2, description: 'large title "$title"');

Text large(WidgetTester t, String title) => t.widget<Text>(largeFinder(title));

/// The scale the large title is drawn at: the one it was given, or the user's own when it was given none.
double applied(WidgetTester t, String title, double user) => large(t, title).textScaler?.scale(1) ?? user;

/// The page's text column: 360dp wide minus the side gutters. A rendered word must fit in it.
double room(WidgetTester t) => t.getSize(find.byType(Scaffold).first).width;

void main() {
  group('largeTitleScale (the pure rule)', () {
    test('a word that fits is left alone', () {
      expect(largeTitleScale(longest: 200, maxWidth: 320, userScale: 2), isNull);
      expect(largeTitleScale(longest: 320, maxWidth: 320, userScale: 2), isNull);
      expect(largeTitleScale(longest: 0, maxWidth: 320, userScale: 2), isNull);
    });

    test('a word too wide is scaled so it just fits', () {
      final s = largeTitleScale(longest: 400, maxWidth: 320, userScale: 2)!;
      expect(s, closeTo(2 * 320 / 400 * 0.99, 1e-9));
      expect(400 * (s / 2), lessThanOrEqualTo(320));
    });

    test('never below the floor, and never above the size the user chose', () {
      expect(largeTitleScale(longest: 4000, maxWidth: 320, userScale: 2), largeTitleFloor);
      expect(
        largeTitleScale(longest: 4000, maxWidth: 320, userScale: 1),
        1,
        reason: 'a user at 1x is not shrunk below 1x',
      );
      expect(largeTitleScale(longest: 4000, maxWidth: 320, userScale: 1.1), largeTitleFloor);
      expect(largeTitleScale(longest: 4000, maxWidth: 320, userScale: 0.9), 0.9);
    });
  });

  group('the large title on the shared scaffold', () {
    testWidgets('at 1x it is left exactly as it was', (t) async {
      usePhone(t);
      await t.pumpWidget(titled('Investments'));
      await t.pumpAndSettle();
      expect(applied(t, 'Investments', 1), 1, reason: 'drawn at the size the user chose');
      expect(large(t, 'Investments').maxLines, 2);
    });

    testWidgets('at 200% on 360dp the longest word fits on one line', (t) async {
      usePhone(t);
      for (final title in ['Investments', 'Subscriptions', 'Notifications']) {
        await t.pumpWidget(titled(title, scale: 2));
        await t.pumpAndSettle();
        final text = large(t, title);
        final scaler = text.textScaler;
        expect(scaler, isNotNull, reason: '$title is wider than the page at 200% and is scaled');
        expect(applied(t, title, 2), lessThan(2), reason: title);
        final size = t.getSize(largeFinder(title));
        final style = Theme.of(t.element(largeFinder(title))).textTheme.displaySmall!;
        // One line: the box is one line high (a second line would double it), and no wider than the page.
        expect(size.height, lessThan(style.fontSize! * 2 * 1.6), reason: title);
        expect(size.width, lessThanOrEqualTo(room(t)), reason: title);
        expect(scaler!.scale(1), greaterThanOrEqualTo(largeTitleFloor), reason: title);
        expect(scaler.scale(1), lessThanOrEqualTo(largeTitleCap), reason: title);
        expect(t.takeException(), isNull, reason: title);
      }
    });

    testWidgets('at 200% text the title is really drawn at 1.3x, and a long word still does not split', (t) async {
      usePhone(t);
      double drawn(String title) => t.renderObject<RenderParagraph>(find.descendant(of: largeFinder(title), matching: find.byType(RichText))).textScaler.scale(1);

      await t.pumpWidget(titled('Home', scale: 2));
      await t.pumpAndSettle();
      expect(drawn('Home'), closeTo(largeTitleCap, 1e-9), reason: 'a short title is capped at 1.3x, not 2x');

      // The test font is as wide as it is high, so these 8-letter words do not fit at 1.3x but do at 1x.
      for (final title in ['Accounts', 'Settings', 'Receipts']) {
        await t.pumpWidget(titled(title, scale: 2));
        await t.pumpAndSettle();
        expect(drawn(title), lessThan(largeTitleCap), reason: '$title is shrunk to keep the word whole');
        expect(drawn(title), lessThanOrEqualTo(largeTitleCap + 1e-9), reason: '$title is never above 1.3x');
        final para = t.renderObject<RenderParagraph>(find.descendant(of: largeFinder(title), matching: find.byType(RichText)));
        expect(para.size.height, lessThan(para.preferredLineHeight * 1.5), reason: '$title stays whole on one line');
        expect(t.getSize(largeFinder(title)).width, lessThanOrEqualTo(room(t)), reason: title);
      }
    });

    testWidgets('a title with spaces whose words fit still wraps normally at 200%', (t) async {
      usePhone(t);
      await t.pumpWidget(titled('Go and do it', scale: 2));
      await t.pumpAndSettle();
      expect(applied(t, 'Go and do it', 2), 2, reason: 'its words fit, so the title keeps the user size and wraps');
    });

    testWidgets('an RTL title is measured and fitted the same way', (t) async {
      usePhone(t);
      await t.pumpWidget(titled('Investments', scale: 2, dir: TextDirection.rtl));
      await t.pumpAndSettle();
      expect(applied(t, 'Investments', 2), lessThan(2));
      expect(t.getSize(largeFinder('Investments')).width, lessThanOrEqualTo(room(t)));
      expect(t.takeException(), isNull);
    });

    testWidgets('a very long single word stops at the floor and wraps instead of shrinking away', (t) async {
      usePhone(t);
      const word = 'Pneumonoultramicroscopicsilicovolcanoconiosisandmoreletters';
      for (final scale in [1.0, 2.0]) {
        await t.pumpWidget(titled(word, scale: scale));
        await t.pumpAndSettle();
        final scaler = large(t, word).textScaler;
        expect(scaler, isNotNull);
        expect(
          scaler!.scale(1),
          greaterThanOrEqualTo((scale < largeTitleFloor ? scale : largeTitleFloor) - 1e-9),
          reason: 'floor at ${scale}x',
        );
        expect(t.takeException(), isNull, reason: 'no overflow at ${scale}x');
      }
    });

    testWidgets('a script with no spaces wraps as it is, even at 1x and 2x', (t) async {
      usePhone(t);
      for (final scale in [1.0, 2.0]) {
        await t.pumpWidget(titled('投資と貯蓄の管理画面です投資と貯蓄の管理画面です', scale: scale));
        await t.pumpAndSettle();
        expect(applied(t, '投資と貯蓄の管理画面です投資と貯蓄の管理画面です', scale), scale, reason: 'CJK at ${scale}x');
      }
      await t.pumpWidget(titled('การลงทุนและเงินออมทั้งหมดของคุณที่นี่', scale: 2));
      await t.pumpAndSettle();
      expect(applied(t, 'การลงทุนและเงินออมทั้งหมดของคุณที่นี่', 2), 2, reason: 'Thai');
    });

    testWidgets('an empty title and a dark theme draw without error', (t) async {
      usePhone(t);
      await t.pumpWidget(titled('', scale: 2));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(titled('Investments', scale: 2, b: Brightness.dark));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });
}

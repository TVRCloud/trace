import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/activity/ledger_receipt_parts.dart';
import 'package:trace_money/features/settings/battery_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/shared/dock/dock_tab.dart';
import 'package:trace_money/shared/widgets/keypad.dart';
import 'package:trace_money/shared/glide_pill.dart';
import 'package:trace_money/shared/scale.dart';
import 'package:trace_money/shared/sheet_kit.dart';
import 'package:trace_money/shared/sheet_surface.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/shared/widgets/tiles.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'contrast_test.dart' show contrast;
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
        final chevron = t.widget<Icon>(find.byIcon(LucideIcons.chevronRight).first);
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

    testWidgets('dark on a sheet: card2 with the line hairline, a visible step from the sheet (audit H17)', (t) async {
      final colour = await cardColour(t, Brightness.dark, onSheet: true);
      final c = t.element(find.byType(Card)).colors;
      expect(colour, c.card2);
      expect(contrast(c.card2, c.card), greaterThanOrEqualTo(1.15));
      final shape = t.widget<Card>(find.byType(Card)).shape! as RoundedRectangleBorder;
      expect(shape.side.color, c.line);
    });

    testWidgets('on a page (either theme): unchanged', (t) async {
      expect(await cardColour(t, Brightness.light, onSheet: false), isNull);
      expect(await cardColour(t, Brightness.dark, onSheet: false), isNull);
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

  group('H5: the warning glyph is the tested amber text colour', () {
    for (final b in Brightness.values) {
      testWidgets('ListRow warn glyph (value and subtitle) is amberText, ${b.name}', (t) async {
        await t.pumpWidget(
          _app(
            brightness: b,
            const Column(
              children: [
                ListRow(title: 'Email', value: 'a@b.co', warn: true),
                ListRow(title: 'Battery', subtitle: 'Can be better', warn: true),
              ],
            ),
          ),
        );
        final c = t.element(find.byType(ListRow).first).colors;
        final glyphs = t.widgetList<Icon>(find.byIcon(LucideIcons.circleAlert)).toList();
        expect(glyphs, hasLength(2));
        for (final g in glyphs) {
          expect(g.color, c.amberText);
          expect(contrast(g.color!, c.card), greaterThanOrEqualTo(4.5));
        }
      });
    }

    test('RowColors.amber fails 3:1 on a white card, so no shared widget draws a glyph in it', () {
      expect(contrast(RowColors.amber, AppColors.light.card), lessThan(3));
      final offenders = <String>[];
      for (final f in Directory('lib/shared').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final src = f.readAsStringSync();
        // An Icon( ... color: RowColors.x ... ) on one statement: the raw iOS hues are for tinted discs and swatches only.
        for (final m in RegExp(r'\bIcon\((?:[^;()]|\([^()]*\))*?color:\s*RowColors\.\w+', dotAll: true).allMatches(src)) {
          offenders.add('${f.path}: ${m.group(0)!.split('\n').first}');
        }
      }
      expect(offenders, isEmpty, reason: 'use c.amberText / c.ink2 for a glyph, not RowColors');
    });
  });

  group('H20: AmountText follows one colour and sign rule', () {
    for (final b in Brightness.values) {
      testWidgets('a transaction is signed and directional; a total is ink and unsigned (${b.name})', (t) async {
        await t.pumpWidget(
          _app(
            brightness: b,
            const Column(
              children: [
                AmountText(paise: 12455, isCredit: false),
                AmountText(paise: 60000, isCredit: true),
                AmountText(paise: 80000, isCredit: false, showSign: false),
              ],
            ),
          ),
        );
        final c = t.element(find.byType(AmountText).first).colors;
        Text text(int i) => t.widget<Text>(find.descendant(of: find.byType(AmountText).at(i), matching: find.byType(Text)));
        expect(text(0).data, startsWith('\u2212'));
        expect(text(0).style!.color, c.expense);
        expect(text(1).data, startsWith('+'));
        expect(text(1).style!.color, c.income);
        expect(text(2).data, '\u20b9800.00');
        expect(text(2).style!.color, c.ink);
      });
    }
  });

  group('H20: HeroAmountField groups digits', () {
    test('Indian grouping, a dot and pasted commas', () {
      expect(AmountGroupingFormatter.group('5000'), '5,000');
      expect(AmountGroupingFormatter.group('1250000'), '12,50,000');
      expect(AmountGroupingFormatter.group('123456789.5'), '12,34,56,789.5');
      expect(AmountGroupingFormatter.group('1,250.5'), '1,250.5');
      expect(AmountGroupingFormatter.group('100', indian: false), '100');
      expect(AmountGroupingFormatter.group('1234567', indian: false), '1,234,567');
      expect(AmountGroupingFormatter.group('.5'), '.5');
      expect(AmountGroupingFormatter.group(''), '');
    });

    testWidgets('typing 5000 shows 5,000 and the controller still parses to paise; an opening figure is grouped', (t) async {
      final c = TextEditingController(text: '4000');
      addTearDown(c.dispose);
      await t.pumpWidget(_app(HeroAmountField(controller: c, semanticLabel: 'Monthly limit')));
      // The very first frame already shows the grouped figure (no flash, no layout shift)...
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '4,000');
      // ...and the caller's controller follows once the frame is over.
      await t.pump();
      expect(c.text, '4,000');
      await t.enterText(find.byType(TextField), '5000');
      await t.pump();
      expect(c.text, '5,000');
      expect(parseRupeesToPaise(c.text), 500000);
      await t.enterText(find.byType(TextField), '1250000.5');
      await t.pump();
      expect(c.text, '12,50,000.5');
      expect(c.selection.baseOffset, c.text.length);
    });
  });

  group('H13: one segmented look', () {
    for (final b in Brightness.values) {
      testWidgets('GlideSegments with no pill draws the shared thumb (${b.name})', (t) async {
        await t.pumpWidget(
          _app(
            brightness: b,
            SizedBox(
              height: 48,
              child: GlideSegments(count: 2, index: 0, onSelect: (_) {}, builder: (_, _) => const SizedBox.expand()),
            ),
          ),
        );
        final box = t.widget<DecoratedBox>(find.descendant(of: find.byKey(GlideSegments.pillKey), matching: find.byType(DecoratedBox)).first);
        final d = box.decoration as BoxDecoration;
        final c = t.element(find.byType(GlideSegments)).colors;
        expect(d.color, b == Brightness.light ? c.card : AppFixed.segmentThumbDark);
        if (b == Brightness.light) expect(d.boxShadow, isNotEmpty);
      });
    }
  });

  testWidgets('L1/P1: CategoryTile grows with the text size, glyph in step', (t) async {
    double side(double scale) => t.getSize(find.byType(CategoryTile)).width;
    await t.pumpWidget(_app(const Center(child: CategoryTile(category: 'Food'))));
    final one = side(1);
    expect(one, 44);
    await t.pumpWidget(_app(scale: 2, const Center(child: CategoryTile(category: 'Food'))));
    final two = side(2);
    expect(two, greaterThan(one * 1.5));
    expect(two, lessThanOrEqualTo(one * 1.6 + 0.01));
    expect(t.widget<Icon>(find.byType(Icon)).size, closeTo(two * 0.5, 0.01));
  });

  group('H20: the amount field refuses what is not an amount', () {
    const f = AmountGroupingFormatter();
    TextEditingValue v(String s) => TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
    String after(String old, String next) => f.formatEditUpdate(v(old), v(next)).text;

    test('10 whole digits, 3 decimals, two dots and a comma after the dot are refused', () {
      expect(after('12,34,56,789', '1,23,45,67,890'), '12,34,56,789');
      expect(after('1.25', '1.255'), '1.25');
      expect(after('1.2', '1.2.3'), '1.2');
      expect(after('', '1.250,50'), '');
      expect(after('', '1,250.50'), '1,250.50');
      expect(after('12', '123'), '123');
    });

    test('a figure over the limit parses to null, so a sheet shows its message instead of crashing', () {
      expect(parseRupeesToPaise('1,234,567,890'), isNull);
      expect(parseRupeesToPaise('12,34,56,789'), 123456789 * 100);
    });
  });

  group('H20: the keypad keeps the figure grouped', () {
    test('applyKeypad ignores commas in what it is given', () {
      expect(applyKeypad('1,250', '5'), '12505');
      expect(applyKeypad('1,250', '<'), '125');
    });

    test('applyKeypadGrouped adds the key to a grouped figure and groups the result', () {
      expect(applyKeypadGrouped('1,250', '5'), '12,505');
      expect(applyKeypadGrouped('', '5'), '5');
      expect(applyKeypadGrouped('999', '9'), '9,999');
      expect(applyKeypadGrouped('1,000', '<'), '100');
      expect(applyKeypadGrouped('1,250', '.'), '1,250.');
      expect(applyKeypadGrouped('1,250.5', '0'), '1,250.50');
    });

    test('a refused key hands back the text untouched (so the caller can shake)', () {
      expect(applyKeypadGrouped('1,250.50', '1'), '1,250.50');
      expect(applyKeypadGrouped('12,34,56,789', '1'), '12,34,56,789');
      expect(applyKeypadGrouped('1,250.5', '.'), '1,250.5');
    });
  });

  test('H4/H20 dock: the selected tab is the same glyph in a heavier stroke', () {
    for (final t in dockTabs) {
      expect(t.selected.codePoint, t.icon.codePoint);
      expect(t.selected.fontFamily, isNot(t.icon.fontFamily));
    }
  });

  testWidgets('CategoryTile(scales: false) keeps its size at 2x text', (t) async {
    await t.pumpWidget(_app(scale: 2, const Center(child: CategoryTile(category: 'Food', size: 46, scales: false))));
    expect(t.getSize(find.byType(CategoryTile)).width, 46);
  });
}

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/money_display.dart';
import 'package:trace_money/features/plan/plan_figures.dart';
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';
import 'helpers/harness.dart';

/// Design audit group 3, "Formats and type" (T4 to T8 and the section title cap): one money rule, a loose minus,
/// two readable greys, row titles at 16 and a section title that stays under the page title at 200% text.
void main() {
  setUpAll(loadRealFonts);
  setUp(() => useBaseCurrency('INR'));

  group('T4 one money rule: balances whole rupees, a transaction keeps its paise', () {
    test('a balance is whole rupees, rounded half away from zero, never paise', () {
      expect(balanceText(12345650, credit: false), '₹1,23,457');
      expect(balanceText(125000, credit: false), '₹1,250');
      expect(balanceText(-10000, credit: false), '−₹100');
      expect(balanceText(-20, credit: false), '−₹0.20', reason: 'a non-zero figure never reads ₹0 or loses its sign');
      expect(balanceText(40, credit: false), '₹0.40');
      expect(balanceText(0, credit: false), '₹0');
      expect(balanceAmount(8500000), '₹85,000');
    });

    test('wholeOrSmall: whole rupees, except a non-zero value that would round to 0 keeps its paise', () {
      expect(wholeOrSmall(0), 0);
      expect(wholeOrSmall(40), 40);
      expect(wholeOrSmall(-20), -20);
      expect(wholeOrSmall(49), 49);
      expect(wholeOrSmall(50), 100);
      expect(wholeOrSmall(-50), -100);
      expect(wholeOrSmall(12345650), 12345700);
      expect(formatWhole(40), '₹0.40');
      expect(formatWhole(-20), '−₹0.20');
      expect(formatWhole(150), '₹2');
      expect(spokenWhole(40), '40 paise');
      expect(spokenWhole(-20), 'minus 20 paise');
      expect(spokenWhole(12345650), spokenPaise(12345700));
    });

    test('a card under ₹0.50 is owed or in credit, never settled; settled only at a raw 0', () {
      expect(cardBalance(-40).text, '₹0.40 owed');
      expect(cardBalance(-40).state, CardFigureState.owed);
      expect(cardBalance(20).text, '₹0.20 in credit');
      expect(cardBalance(0).state, CardFigureState.settled);
      expect(balanceText(-40, credit: true), '₹0.40 owed');
      expect(spokenCardBalance(-40), '40 paise owed');
      expect(spokenBalance(-20, credit: false), 'balance minus 20 paise');
      expect(spokenBalance(-450000, credit: false), 'balance minus 4,500 rupees');
    });

    test('budget totals: left and over come from the shown figures', () {
      const over = BudgetTotals(planned: 100000, spent: 100040);
      expect(over.over, isTrue);
      expect(over.left, -40);
      const ok = BudgetTotals(planned: 100000, spent: 40050);
      expect(ok.over, isFalse);
      expect(ok.left, 59900, reason: '1000 - 401 shown');
    });

    test('shownLeft: left is the limit shown minus the spent shown, and an overspend never reads zero', () {
      expect(shownLeft(100000, 40050), 59900, reason: '1000 - 401');
      expect(shownLeft(100000, 100040), -40, reason: 'over by 40 paise: both round to 1000, so the raw difference shows');
      expect(shownLeft(100040, 100000), 40);
      expect(shownLeft(100000, 100000), 0);
      expect(shownLeft(100049, 100050), -100, reason: 'shown 1000 against shown 1001');
    });

    test('a card is whole rupees with a word, on every helper', () {
      expect(balanceText(-450000, credit: true), '₹4,500 owed');
      expect(cardBalance(-450050).text, '₹4,501 owed');
      expect(cardBalance(50000).text, '₹500 in credit');
      expect(cardBalance(0).text, '₹0');
      expect(spokenCardBalance(-450000), '4,500 rupees owed');
      expect(spokenBalance(-450000, credit: true), spokenCardBalance(-450000));
    });

    test('a single transaction amount keeps its paise', () {
      expect(formatPaise(571020), '₹5,710.20');
      expect(formatSignedPaise(25000, isCredit: false), '−₹250.00');
      expect(formatSignedPaise(25000, isCredit: true), '+₹250.00');
    });

    Account account(String type, int balance) => Account(
      id: 'a',
      name: 'ICICI',
      type: type,
      balance: balance,
      card: type == 'credit_card' ? const CardDetails(network: 'visa', lastFour: '4242', creditLimit: 3000000) : null,
    );

    for (final (type, balance, shown) in [
      ('credit_card', -450000, '₹4,500 owed'),
      ('bank', 12345650, '₹1,23,457'),
    ]) {
      testWidgets('Home card and the Accounts row read the same string for $type', (tester) async {
        usePhone(tester);
        final a = account(type, balance);
        final face = AccountCard(account: a, hidden: false);
        await tester.pumpWidget(harness(screen: Scaffold(body: Center(child: face)), brightness: Brightness.light));
        await tester.pumpAndSettle();
        // The Accounts row and the pickers read `balanceText`; the Home face must say the very same thing.
        expect(balanceText(a.balance, credit: a.isCredit), shown);
        expect(face.semanticsLabel, endsWith(shown));
        expect(find.textContaining(shown.split(' ').first, findRichText: true), findsOneWidget);
        expect(find.textContaining('.00', findRichText: true), findsNothing, reason: 'no paise on a balance');
      });
    }
  });

  group('T5 the minus never touches the ₹', () {
    // Draw "−₹250.00" in black on white at each page figure size and look for at least one empty pixel column between
    // the minus bar and the ₹ ink (ink runs split by empty columns).
    for (final m in [MoneySize.home, MoneySize.hero, MoneySize.display, MoneySize.large, MoneySize.medium, MoneySize.row]) {
      testWidgets('${m.name}: a clear gap between the minus and the ₹', (tester) async {
        final style = m.style(const Color(0xFF000000));
        final painter = TextPainter(
          text: TextSpan(text: '−₹250.00', style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        final w = (painter.width + 40).ceil(), h = (painter.height + 40).ceil();
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
        painter.paint(canvas, const Offset(20, 20));
        final img = await tester.runAsync(() => rec.endRecording().toImage(w, h));
        final data = (await tester.runAsync(() => img!.toByteData()))!;
        final ink = [
          for (var x = 0; x < w; x++)
            [for (var y = 0; y < h; y++) data.getUint8((y * w + x) * 4)].any((r) => r < 140),
        ];
        // Runs of inked columns: the minus is the first, the ₹ the second.
        final runs = <(int, int)>[];
        int? start;
        for (var x = 0; x <= w; x++) {
          final on = x < w && ink[x];
          if (on && start == null) start = x;
          if (!on && start != null) {
            runs.add((start, x));
            start = null;
          }
        }
        expect(runs.length, greaterThanOrEqualTo(2), reason: '${m.name}: minus and ₹ merged into one ink run');
        final minus = runs[0], rupee = runs[1];
        expect(minus.$2 - minus.$1, greaterThan(style.fontSize! * 0.25), reason: 'the first run is the minus bar');
        final gap = rupee.$1 - minus.$2;
        expect(gap, greaterThanOrEqualTo(2), reason: '${m.name}: ${gap}px between minus and ₹ (tracking ${m.tracking})');
        painter.dispose();
      });
    }

    test('money roles keep tabular figures and tracking from the audit table', () {
      for (final m in MoneySize.values) {
        expect(m.tracking, greaterThanOrEqualTo(-0.7), reason: m.name);
        expect(m.style(Colors.black).fontFeatures, contains(const FontFeature.tabularFigures()));
      }
    });
  });

  group('T7 rows read at 16', () {
    test('row titles and row amounts are 16 sp, subtitles stay 13', () {
      final t = buildTheme(Brightness.light).textTheme;
      expect(MoneySize.row.size, 16);
      expect(t.bodyLarge!.fontSize, 16);
      expect(t.bodySmall!.fontSize, 13);
    });

    testWidgets('rowTitleStyle is bodyLarge at 500', (tester) async {
      late TextStyle s;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              s = rowTitleStyle(context)!;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(s.fontSize, 16);
      expect(s.fontWeight, FontWeight.w500);
    });
  });

  group('section title cap', () {
    Future<double> height(WidgetTester t, Widget w, double scale, Finder f) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 1600);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 360, child: w))),
          ),
        ),
      );
      return t.getSize(f).height;
    }

    testWidgets('at 2x a section title is capped at 1.6x and stays clearly under the capped page title', (t) async {
      final section = await height(t, const SectionHeader('Accounts'), 2.0, find.text('Accounts'));
      final style = buildTheme(Brightness.light).textTheme;
      // Line box of the 20 sp title at 1.6x, not 2x.
      expect(section, closeTo(20 * 1.25 * kSectionTitleCap, 1.5));
      // The page title at its own cap (1.3x): 34 sp, so about 44 sp.
      final page = style.displaySmall!.fontSize! * largeTitleCap;
      final sectionSize = style.titleLarge!.fontSize! * kSectionTitleCap;
      expect(sectionSize, lessThanOrEqualTo(page * 0.75), reason: 'section ${sectionSize}sp vs page ${page}sp');
    });

    testWidgets('at 1x nothing changes, and the skeleton is capped the same way', (t) async {
      final one = await height(t, const SectionHeader('Accounts'), 1.0, find.text('Accounts'));
      expect(one, closeTo(20 * 1.25, 1));
      final real = await height(t, const SectionHeader('Accounts'), 2.0, find.byType(SectionHeader));
      final skeleton = await height(t, const SkeletonSectionHeader(), 2.0, find.byType(SkeletonSectionHeader));
      expect(skeleton, closeTo(real, 1));
    });
  });
}

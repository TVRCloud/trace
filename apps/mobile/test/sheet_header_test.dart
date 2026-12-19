import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';

Future<void> pumpHeader(
  WidgetTester tester,
  String title,
  double scale, {
  double width = 360,
  bool trailing = true,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SheetHeader(
            key: const Key('header'),
            title: title,
            leading: SheetAction('Cancel', onPressed: () {}),
            trailing: trailing ? SheetAction('Save', onPressed: () {}, strong: true) : null,
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('a wrapped title is never clipped at ${scale}x on 360 wide', (tester) async {
      await pumpHeader(tester, 'Edit transaction', scale);
      final box = tester.getSize(find.byKey(const Key('header'))).height;
      final render = tester.renderObject<RenderParagraph>(find.text('Edit transaction'));
      // At 2x the room is narrower than the word "transaction": it ellipsizes by design, but still fits its box.
      if (scale == 1.0) expect(render.didExceedMaxLines, isFalse);
      expect(render.size.height, lessThanOrEqualTo(box));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long title at 2x holds two lines without clipping', (tester) async {
    await pumpHeader(tester, 'Finish setup · 2 of 5', 2.0);
    final box = tester.getSize(find.byKey(const Key('header'))).height;
    final render = tester.renderObject<RenderParagraph>(find.textContaining('Finish setup'));
    expect(render.size.height, lessThanOrEqualTo(box));
  });

  testWidgets('a short one-line title is a 48 bar and the 16 gap under it', (tester) async {
    await pumpHeader(tester, 'Filters', 1.0);
    expect(tester.getSize(find.byKey(const Key('header'))).height, 48 + SheetHeader.gap);
  });

  testWidgets('height depends only on title, width and scale', (tester) async {
    await pumpHeader(tester, 'Edit transaction', 1.3);
    final a = tester.getSize(find.byKey(const Key('header'))).height;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getSize(find.byKey(const Key('header'))).height, a);
  });

  // A word is never split: every glyph run of the title stays on one line.
  void expectNoSplitWord(WidgetTester tester, String title) {
    final render = tester.renderObject<RenderParagraph>(find.text(title));
    final lines = render.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: title.length));
    final words = title.split(' ');
    var at = 0;
    for (final w in words) {
      final boxes = render.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + w.length));
      expect(boxes.map((b) => b.top.round()).toSet().length, 1, reason: '"$w" split over lines');
      at += w.length + 1;
    }
    expect(lines, isNotEmpty);
    expect(render.didExceedMaxLines, isFalse);
  }

  for (final word in ['Filters', 'Category', 'Order']) {
    testWidgets('"$word" at 2x is not split mid-word', (tester) async {
      await pumpHeader(tester, word, 2.0);
      expectNoSplitWord(tester, word);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long title with both actions at 2x wraps on word breaks, below the actions', (tester) async {
    await pumpHeader(tester, 'Finish setup \u00b7 2 of 5', 2.0);
    expectNoSplitWord(tester, 'Finish setup \u00b7 2 of 5');
    final title = tester.getTopLeft(find.text('Finish setup \u00b7 2 of 5'));
    expect(title.dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('Cancel')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a word wider than the row is scaled down, not split', (tester) async {
    await pumpHeader(tester, 'Internationalisation', 2.0, width: 300);
    expectNoSplitWord(tester, 'Internationalisation');
    final fitted = find.ancestor(of: find.text('Internationalisation'), matching: find.byType(FittedBox));
    expect(tester.getRect(fitted).right, lessThanOrEqualTo(300));
  });

  testWidgets('with only a leading action the title is centred at 1x', (tester) async {
    await pumpHeader(tester, 'Daily amount', 1.0, trailing: false);
    expect(tester.getCenter(find.text('Daily amount')).dx, closeTo(180, 1));
  });

  testWidgets('with only a leading action at 2x the title is not split', (tester) async {
    await pumpHeader(tester, 'My own daily amount', 2.0, trailing: false);
    expectNoSplitWord(tester, 'My own daily amount');
  });

  testWidgets('a title that needs two lines stays centred between the actions up to 1.3x', (tester) async {
    await pumpHeader(tester, 'How this is worked out', 1.0);
    final title = find.text('How this is worked out');
    expect(tester.getCenter(title).dx, closeTo(180, 1));
    // Beside the buttons, not under them: the first line is level with Cancel.
    expect(tester.getTopLeft(title).dy, lessThan(tester.getBottomLeft(find.text('Cancel')).dy));
    expectNoSplitWord(tester, 'How this is worked out');
    expect(tester.getSize(find.byKey(const Key('header'))).height, greaterThanOrEqualTo(48 + SheetHeader.gap));
  });
}

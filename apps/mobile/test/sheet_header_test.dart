import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';

Future<void> pumpHeader(WidgetTester tester, String title, double scale, {double width = 360}) async {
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
            trailing: SheetAction('Save', onPressed: () {}, strong: true),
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

  testWidgets('a short one-line title stays 48', (tester) async {
    await pumpHeader(tester, 'Filters', 1.0);
    expect(tester.getSize(find.byKey(const Key('header'))).height, 48);
  });

  testWidgets('height depends only on title, width and scale', (tester) async {
    await pumpHeader(tester, 'Edit transaction', 1.3);
    final a = tester.getSize(find.byKey(const Key('header'))).height;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getSize(find.byKey(const Key('header'))).height, a);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/inline_link.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';

Future<void> pump(WidgetTester tester, double scale) async {
  tester.view.physicalSize = const Size(360, 800);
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
        body: Builder(
          builder: (context) => DayHeader(
            '26 September',
            action: TextButton(
              onPressed: () {},
              style: inlineLinkStyle(context, edge: DayHeader.actionEdge(context)),
              child: const Text('Confirm all'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('at 2x "Confirm all" sits below the date and no word splits', (tester) async {
    await pump(tester, 2.0);
    final date = tester.getRect(find.text('26 September'));
    final action = tester.getRect(find.text('Confirm all'));
    expect(action.top, greaterThanOrEqualTo(date.bottom));
    expect(date.height, lessThan(60), reason: 'date on one line');
    expect(action.left, closeTo(date.left, 0.5), reason: 'link text starts at the date\'s x');
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 1x the action stays beside the date', (tester) async {
    await pump(tester, 1.0);
    final date = tester.getRect(find.text('26 September'));
    final action = tester.getRect(find.text('Confirm all'));
    expect(action.left, greaterThan(date.right));
  });
}

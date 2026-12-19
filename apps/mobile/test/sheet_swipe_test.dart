import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';
import 'helpers/harness.dart';

Future<void> open(WidgetTester tester, {required bool dirty}) async {
  usePhone(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showAppSheet<void>(
                context,
                guardDiscard: true,
                detents: false,
                builder: (ctx) {
                  if (dirty) WidgetsBinding.instance.addPostFrameCallback((_) => SheetDiscardGuard.setDirty(ctx, true));
                  return const SizedBox(height: 200, child: Center(child: Text('form body')));
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.text('form body'), findsOneWidget);
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('a clean content-high sheet closes on swipe down', (tester) async {
    await open(tester, dirty: false);
    await tester.drag(find.byType(SheetGrabber), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('form body'), findsNothing);
  });

  testWidgets('a dirty content-high sheet asks to discard on swipe down; Keep leaves it, Discard closes it', (tester) async {
    await open(tester, dirty: true);
    await tester.drag(find.byType(SheetGrabber), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.text('form body'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('form body'), findsOneWidget, reason: 'kept');
    await tester.drag(find.byType(SheetGrabber), const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('form body'), findsNothing);
  });
}

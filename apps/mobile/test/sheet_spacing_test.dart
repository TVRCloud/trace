import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/activity/filter_sheet.dart';
import 'package:trace_money/core/providers.dart' show ActivityFilter;
import 'package:trace_money/features/home/finish_setup_sheet.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trace_money/core/prefs.dart';

import 'helpers/harness.dart';

void main() {
  group('PinnedActionBar bottom is the larger of 16 and the safe area', () {
    for (final (inset, gap) in [(0.0, 16.0), (34.0, 34.0)]) {
      testWidgets('inset $inset gives $gap under the button', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(padding: EdgeInsets.only(bottom: inset), viewPadding: EdgeInsets.only(bottom: inset)),
              child: child!,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PinnedActionBar(actions: [FilledButton(onPressed: () {}, child: const Text('Go'))]),
              ),
            ),
          ),
        );
        expect(800 - tester.getBottomLeft(find.byType(FilledButton)).dy, gap);
      });
    }
  });

  testWidgets('Filters chip rows never touch at 2x text', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        brightness: Brightness.light,
        textScale: 2,
        screen: const Scaffold(body: ActivityFilterSheet(current: ActivityFilter())),
      ),
    );
    await tester.pumpAndSettle();
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).length;
    expect(chips, greaterThan(3));
    final rects = [for (final e in find.byType(ChoiceChip).evaluate()) tester.getRect(find.byWidget(e.widget))];
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse, reason: 'chip $i and $j overlap');
        final sameColumn = rects[i].left < rects[j].right && rects[j].left < rects[i].right;
        if (sameColumn && rects[j].top >= rects[i].bottom) {
          expect(rects[j].top - rects[i].bottom, greaterThanOrEqualTo(8 - 0.01), reason: 'rows touch at 2x');
        }
      }
    }
  });

  testWidgets('Finish setup offers Hide until the list is hidden', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(brightness: Brightness.light, screen: const Scaffold(body: FinishSetupSheet()), extra: [loadedSettings()]),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('finishSetupHide')), findsOneWidget);
    ProviderScope.containerOf(tester.element(find.byType(FinishSetupSheet))).read(checklistDoneProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('finishSetupHide')), findsNothing);
  });
}

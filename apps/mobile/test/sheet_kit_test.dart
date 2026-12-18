import 'package:trace_money/shared/sheet_kit.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget _wrap(
  Widget child, {
  Brightness b = Brightness.light,
  double scale = 1,
  bool noAnim = false,
}) => harness(
  screen: Scaffold(body: Center(child: child)),
  brightness: b,
  textScale: scale,
  disableAnimations: noAnim,
  native: FakeNative(),
);

void main() {
  group('ProgressButton', () {
    Widget button(SavePhase phase, VoidCallback? onPressed) => _wrap(
      SizedBox(
        width: 300,
        child: ProgressButton(
          label: 'Save',
          phase: phase,
          onPressed: onPressed,
        ),
      ),
    );

    testWidgets('idle shows the label and taps', (tester) async {
      usePhone(tester);
      var taps = 0;
      await tester.pumpWidget(button(SavePhase.idle, () => taps++));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      expect(taps, 1);
    });

    testWidgets('no callback means disabled', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(button(SavePhase.idle, null));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });

    testWidgets(
      'busy shows a spinner and ignores taps, done shows a check and its word',
      (tester) async {
        usePhone(tester);
        var taps = 0;
        await tester.pumpWidget(button(SavePhase.busy, () => taps++));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(find.byType(FilledButton), warnIfMissed: false);
        expect(taps, 0);
        await tester.pumpWidget(button(SavePhase.done, () => taps++));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byIcon(LucideIcons.check), findsOneWidget);
        expect(find.text('Saved'), findsOneWidget);
        await tester.tap(find.byType(FilledButton), warnIfMissed: false);
        expect(taps, 0);
      },
    );

    testWidgets('with animations removed the phase changes at once', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(
        _wrap(
          ProgressButton(
            label: 'Save',
            phase: SavePhase.done,
            onPressed: () {},
          ),
          noAnim: true,
        ),
      );
      await tester.pump();
      expect(find.text('Saved'), findsOneWidget);
    });
  });

  testWidgets(
    'HeroAmountField takes typing, keeps its label for the screen reader and shrinks at 2x text',
    (tester) async {
      usePhone(tester);
      final c = TextEditingController();
      addTearDown(c.dispose);
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          _wrap(
            HeroAmountField(controller: c, semanticLabel: 'Monthly limit'),
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '123456789.50');
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel(RegExp('Monthly limit')), findsOneWidget);
      }
      expect(c.text, '12,34,56,789.50');
    },
  );

  testWidgets('rings clamp their value and ease from where they are', (
    tester,
  ) async {
    usePhone(tester);
    Widget ring(double v) => _wrap(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiveRing(value: v, color: Colors.green),
          EasedRing(value: v, color: Colors.green),
        ],
      ),
    );
    await tester.pumpWidget(ring(2));
    await tester.pumpAndSettle();
    await tester.pumpWidget(ring(double.nan));
    await tester.pumpAndSettle();
    await tester.pumpWidget(ring(0.3));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(ring(0.8));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ScrollFade keeps its child scrollable', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 200,
          child: ScrollFade(
            child: ListView(
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 40, child: Text('row $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

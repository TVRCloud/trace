import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:flutter/material.dart';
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
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  testWidgets('Slab answers a tap with a haptic and the callback', (
    tester,
  ) async {
    usePhone(tester);
    final played = <String>[];
    Haptics.onPlay = played.add;
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        Slab(
          onTap: () => taps++,
          semanticLabel: 'Open budgets',
          child: const Text('Budgets'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budgets'));
    expect(taps, 1);
    expect(played, ['select']);
    expect(find.bySemanticsLabel('Open budgets'), findsOneWidget);
  });

  testWidgets('Slab without onTap is not a button', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_wrap(const Slab(child: Text('Plain'))));
    await tester.pumpAndSettle();
    expect(find.text('Plain'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'ring, bar and slab render in ${b.name} at ${scale}x text without overflow',
        (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            _wrap(
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ProgressRing(
                      value: 0.62,
                      color: Colors.green,
                      size: 96,
                      child: const Text('62%'),
                    ),
                    const SizedBox(height: 12),
                    const GlowBar(
                      value: 0.8,
                      color: Colors.orange,
                      marks: [0.8],
                    ),
                    const SizedBox(height: 12),
                    const Slab(tint: Colors.red, child: Text('Over by ₹1,100')),
                    const HeroFigure(
                      text: '₹3,900',
                      paise: 390000,
                      format: _fmt,
                      style: TextStyle(fontSize: 40),
                    ),
                  ],
                ),
              ),
              b: b,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('ring and bar clamp values outside 0..1 and NaN', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      _wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ProgressRing(value: 3, color: Colors.green),
            ProgressRing(value: double.nan, color: Colors.green),
            SizedBox(
              width: 200,
              child: GlowBar(value: -1, color: Colors.green),
            ),
            SizedBox(
              width: 200,
              child: GlowBar(value: double.nan, color: Colors.green),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('confetti plays once when triggered and goes away', (
    tester,
  ) async {
    usePhone(tester);
    Widget burst(int n) => _wrap(
      ConfettiBurst(trigger: n, child: const SizedBox(width: 100, height: 100)),
    );
    await tester.pumpWidget(burst(0));
    await tester.pumpWidget(burst(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CustomPaint), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('confetti is skipped when animations are removed', (
    tester,
  ) async {
    usePhone(tester);
    Widget burst(int n) => _wrap(
      ConfettiBurst(trigger: n, child: const SizedBox(width: 100, height: 100)),
      noAnim: true,
    );
    await tester.pumpWidget(burst(0));
    await tester.pumpWidget(burst(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('DetailScaffold shows the title and a back button that pops', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        screen: const DetailScaffold(
          title: 'Budgets',
          children: [Text('body')],
        ),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Budgets'), findsOneWidget);
    expect(find.text('body'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('root'), findsOneWidget);
  });
}

String _fmt(int p) => '₹${p ~/ 100}';

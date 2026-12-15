import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/branch_fade.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/shared/motion.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/page_transitions.dart';

Widget _app(Widget home, {bool reduced = false}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  builder: (context, child) =>
      MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduced), child: child!),
  home: home,
);

void main() {
  test('tokens: ordered durations and a Material 3 curve pair', () {
    expect(Motion.fast, const Duration(milliseconds: 150));
    expect(Motion.base, const Duration(milliseconds: 300));
    expect(Motion.slow, const Duration(milliseconds: 520));
    expect(Motion.open, const Duration(milliseconds: 350));
    expect(Motion.close, const Duration(milliseconds: 220));
    expect(Motion.fast < Motion.close, isTrue);
    expect(Motion.close < Motion.open, isTrue);
    expect(Motion.open < Motion.slow, isTrue);
    expect(Motion.enter.transform(0.5), greaterThan(0.5), reason: 'decelerate is ahead of linear');
    expect(Motion.exit.transform(0.5), lessThan(0.5), reason: 'accelerate is behind linear');
  });

  testWidgets('Motion.of keeps a duration, and zeroes it only when the system asks', (t) async {
    late Duration normal;
    late Duration reducedDuration;
    await t.pumpWidget(_app(Builder(builder: (c) {
      normal = Motion.of(c, Motion.base);
      return const SizedBox();
    })));
    await t.pumpWidget(_app(Builder(builder: (c) {
      reducedDuration = Motion.of(c, Motion.base);
      return const SizedBox();
    }), reduced: true));
    expect(normal, Motion.base);
    expect(reducedDuration, Duration.zero);
  });

  testWidgets('the Android page transition is the Material 3 builder, 350 ms', (t) async {
    final theme = buildTheme(Brightness.light);
    final b = theme.pageTransitionsTheme.builders[TargetPlatform.android];
    expect(b, isA<AppPageTransitionsBuilder>());
    expect(b!.transitionDuration, Motion.open);
  });

  testWidgets('a pushed page fades and travels, not a hard cut', (t) async {
    await t.pumpWidget(_app(Builder(builder: (c) => TextButton(
      onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('next')))),
      child: const Text('go'),
    ))));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final opacity = t.widgetList<FadeTransition>(find.ancestor(of: find.text('next'), matching: find.byType(FadeTransition)));
    expect(opacity.any((f) => f.opacity.value > 0 && f.opacity.value < 1), isTrue, reason: 'mid-transition');
    await t.pump(Motion.open);
    await t.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);
  });

  testWidgets('reduced motion: the page transition is only a few frames', (t) async {
    await t.pumpWidget(_app(
      Builder(builder: (c) => TextButton(
        onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('next')))),
        child: const Text('go'),
      )),
      reduced: true,
    ));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final opacity = t.widgetList<FadeTransition>(find.ancestor(of: find.text('next'), matching: find.byType(FadeTransition)));
    expect(opacity.every((f) => f.opacity.value == 1), isTrue);
  });

  testWidgets('a sheet slides up over base and is gone at once when reduced', (t) async {
    Future<double> topAt(bool reduced, Duration d) async {
      await t.pumpWidget(_app(
        Builder(builder: (c) => TextButton(
          onPressed: () => showAppSheet<void>(c, detents: false, builder: (_) => const SizedBox(height: 200, child: Text('sheet'))),
          child: const Text('open'),
        )),
        reduced: reduced,
      ));
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(d);
      return t.getTopLeft(find.text('sheet')).dy;
    }

    final early = await topAt(false, const Duration(milliseconds: 60));
    await t.pumpAndSettle();
    final rest = t.getTopLeft(find.text('sheet')).dy;
    expect(early, greaterThan(rest), reason: 'still sliding at 60 ms');
    // Close the first sheet before the reduced run.
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    final reducedTop = await topAt(true, const Duration(milliseconds: 16));
    expect(reducedTop, rest, reason: 'no slide under reduced motion');
  });

  testWidgets('a dialog grows in and out; reduced shows it at full size at once', (t) async {
    Future<double> scaleAt(bool reduced, Duration d) async {
      await t.pumpWidget(_app(
        Builder(builder: (c) => TextButton(
          onPressed: () => confirmDestructive(c, title: 'Sure?', body: 'Body', action: 'Do it'),
          child: const Text('ask'),
        )),
        reduced: reduced,
      ));
      await t.tap(find.text('ask'));
      await t.pump();
      await t.pump(d);
      final scales = find.ancestor(of: find.text('Sure?'), matching: find.byType(ScaleTransition));
      // No scale at all under reduced motion: the dialog is simply there.
      return scales.evaluate().isEmpty ? 1 : t.widget<ScaleTransition>(scales.first).scale.value;
    }

    final mid = await scaleAt(false, const Duration(milliseconds: 60));
    await t.pumpAndSettle();
    expect(mid, lessThan(1));
    expect(mid, greaterThan(0.9));
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(await scaleAt(true, const Duration(milliseconds: 16)), 1);
  });

  testWidgets('tab pages: the new one fades in, all stay alive, reduced is instant', (t) async {
    Widget stack(int i, {bool reduced = false}) =>
        _app(BranchFade(index: i, children: const [Text('a', key: Key('a')), Text('b', key: Key('b'))]), reduced: reduced);
    await t.pumpWidget(stack(0));
    double opacity() => t.widget<FadeTransition>(find.descendant(of: find.byType(BranchFade), matching: find.byType(FadeTransition)).first).opacity.value;
    expect(opacity(), 1);
    await t.pumpWidget(stack(1));
    await t.pump(const Duration(milliseconds: 40));
    expect(opacity(), allOf(greaterThan(0), lessThan(1)));
    await t.pumpAndSettle();
    expect(opacity(), 1);
    expect(find.byKey(const Key('a'), skipOffstage: false), findsOneWidget, reason: 'the hidden tab keeps its state');
    await t.pumpWidget(stack(0, reduced: true));
    await t.pump();
    expect(opacity(), 1);
  });
}

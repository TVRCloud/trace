import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/tab_flow.dart';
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

  group('TabFlow', () {
    Widget flow(int i, {bool reduced = false}) => _app(
      TabFlow(
        index: i,
        children: const [
          SizedBox.expand(child: Text('a', key: Key('a'))),
          SizedBox.expand(child: Text('b', key: Key('b'))),
          SizedBox.expand(child: Text('c', key: Key('c'))),
        ],
      ),
      reduced: reduced,
    );
    Finder at(String k) => find.byKey(Key(k));
    double x(WidgetTester t, String k) => t.getTopLeft(at(k)).dx;
    double opacityOf(WidgetTester t, String k) {
      final o = find.ancestor(of: at(k), matching: find.byType(Opacity));
      return o.evaluate().isEmpty ? 1 : t.widget<Opacity>(o.first).opacity;
    }

    Finder wrappers() => find.descendant(
      of: find.byType(TabFlow),
      matching: find.byWidgetPredicate((w) => w is Opacity || w is FadeTransition || w is Transform),
    );

    testWidgets('to a tab on the right: both pages painted, new one comes from the right, old one leaves left', (t) async {
      await t.pumpWidget(flow(0));
      final rest = x(t, 'a');
      await t.pumpWidget(flow(1));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(at('a'), findsOneWidget);
      expect(at('b'), findsOneWidget);
      expect(x(t, 'b'), greaterThan(rest), reason: 'entering from the right');
      expect(x(t, 'a'), lessThan(rest), reason: 'leaving to the left');
      expect(opacityOf(t, 'b'), allOf(greaterThan(0), lessThan(1)));
      expect(opacityOf(t, 'a'), allOf(greaterThan(0), lessThan(1)));
      await t.pumpAndSettle();
      expect(x(t, 'b'), rest);
    });

    testWidgets('to a tab on the left it goes the other way', (t) async {
      await t.pumpWidget(flow(2));
      final rest = x(t, 'c');
      await t.pumpWidget(flow(0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(x(t, 'a'), lessThan(rest), reason: 'entering from the left');
      expect(x(t, 'c'), greaterThan(rest), reason: 'leaving to the right');
    });

    testWidgets('at rest one page is visible and nothing wraps it in Opacity or Transform', (t) async {
      await t.pumpWidget(flow(0));
      expect(wrappers(), findsNothing);
      await t.pumpWidget(flow(1));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(wrappers(), findsWidgets, reason: 'only while it runs');
      await t.pumpAndSettle();
      expect(wrappers(), findsNothing);
      expect(at('b'), findsOneWidget);
      expect(at('a'), findsNothing, reason: 'hidden tab is offstage');
      expect(at('a').hitTestable(), findsNothing);
      expect(find.byKey(const Key('a'), skipOffstage: false), findsOneWidget, reason: 'but alive');
    });

    testWidgets('a second tap mid-flight ends on the last tab with nothing stuck', (t) async {
      await t.pumpWidget(flow(0));
      await t.pumpWidget(flow(1));
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(flow(2));
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(flow(0));
      await t.pump(const Duration(milliseconds: 50));
      await t.pumpWidget(flow(2));
      await t.pumpAndSettle();
      expect(at('c'), findsOneWidget);
      expect(at('a'), findsNothing);
      expect(at('b'), findsNothing);
      expect(x(t, 'c'), 0);
      expect(opacityOf(t, 'c'), 1);
      expect(wrappers(), findsNothing);
    });

    testWidgets('reduced motion switches at once', (t) async {
      await t.pumpWidget(flow(0, reduced: true));
      await t.pumpWidget(flow(1, reduced: true));
      await t.pump();
      expect(at('b'), findsOneWidget);
      expect(at('a'), findsNothing);
      expect(wrappers(), findsNothing);
    });

    testWidgets('state of every tab survives a switch and back', (t) async {
      Widget counter(int i) => _app(
        TabFlow(index: i, children: const [_Keep(key: Key('k0')), _Keep(key: Key('k1'))]),
      );
      await t.pumpWidget(counter(0));
      await t.tap(find.byKey(const Key('k0')));
      await t.pump();
      expect(find.text('1'), findsOneWidget);
      await t.pumpWidget(counter(1));
      await t.pumpAndSettle();
      await t.pumpWidget(counter(0));
      await t.pumpAndSettle();
      expect(find.text('1'), findsOneWidget, reason: 'kept alive and kept through the wrappers coming and going');
    });
  });
}

class _Keep extends StatefulWidget {
  const _Keep({super.key});
  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> {
  int n = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => n++),
    child: SizedBox.expand(child: Text('$n')),
  );
}

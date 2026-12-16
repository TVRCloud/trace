import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/tab_stack.dart';

Widget _app(int i) => MaterialApp(
  home: TabStack(
    index: i,
    children: const [
      _Keep(key: Key('k0')),
      _Keep(key: Key('k1')),
      _Keep(key: Key('k2')),
    ],
  ),
);

/// Anything above the page that could fade, slide or scale it.
Finder _wrappers() => find.descendant(
  of: find.byType(TabStack),
  matching: find.byWidgetPredicate(
    (w) => w is Opacity || w is FadeTransition || w is SlideTransition || w is Transform || w is AnimatedOpacity,
  ),
);

void main() {
  testWidgets('a switch shows the new page on the very next frame, never under a fade, slide or transform', (t) async {
    await t.pumpWidget(_app(0));
    expect(_wrappers(), findsNothing);
    await t.pumpWidget(_app(1));
    expect(find.byKey(const Key('k1')), findsOneWidget, reason: 'visible with no frame between');
    expect(find.byKey(const Key('k0')), findsNothing);
    for (var i = 0; i < 20; i++) {
      expect(_wrappers(), findsNothing);
      expect(find.byKey(const Key('k1')).hitTestable(), findsOneWidget);
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.hasRunningAnimations, isFalse, reason: 'the page itself animates nothing');
  });

  testWidgets('hidden tabs are offstage with tickers off and no focus; they stay alive', (t) async {
    await t.pumpWidget(_app(2));
    final hidden = find.byKey(const Key('k0'), skipOffstage: false);
    expect(hidden, findsOneWidget);
    expect(find.byKey(const Key('k0')), findsNothing);
    expect(TickerMode.valuesOf(t.element(hidden)).enabled, isFalse);
    expect(TickerMode.valuesOf(t.element(find.byKey(const Key('k2')))).enabled, isTrue);
    expect(t.element(hidden).findAncestorWidgetOfExactType<ExcludeFocus>()!.excluding, isTrue);
  });

  testWidgets('state of every tab survives a switch and back', (t) async {
    await t.pumpWidget(_app(0));
    await t.tap(find.byKey(const Key('k0')));
    await t.pump();
    expect(find.text('1'), findsOneWidget);
    await t.pumpWidget(_app(1));
    await t.pumpWidget(_app(0));
    expect(find.text('1'), findsOneWidget);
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

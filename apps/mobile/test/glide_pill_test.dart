import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/glide_pill.dart';
import 'package:trace_money/theme/app_theme.dart';

/// Three 100-wide segments, the index held by the test like a screen would.
class _Host extends StatefulWidget {
  const _Host({required this.selects, this.reduced = false});
  final List<int> selects;
  final bool reduced;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int index = 0;
  void set(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: widget.reduced),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 40,
            child: GlideSegments(
              count: 3,
              index: index,
              onSelect: (i) {
                widget.selects.add(i);
                set(i);
              },
              pill: const ColoredBox(color: Colors.red),
              builder: (context, shown) => Row(
                children: [for (var i = 0; i < 3; i++) Expanded(child: Center(child: Text('seg $i${shown == i ? '*' : ''}')))],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A host whose switches the test flips: enabled, scrub, direction, and whether the caller accepts a scrub.
class _Ctl extends StatefulWidget {
  const _Ctl({required this.selects, this.accept = true, this.rtl = false});
  final List<int> selects;
  final bool accept;
  final bool rtl;
  @override
  State<_Ctl> createState() => _CtlState();
}

class _CtlState extends State<_Ctl> {
  int index = 0;
  bool enabled = true;
  bool scrub = true;
  void update(VoidCallback f) => setState(f);

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Directionality(
          textDirection: widget.rtl ? TextDirection.rtl : TextDirection.ltr,
          child: SizedBox(
            width: 300,
            height: 40,
            child: GlideSegments(
              count: 3,
              index: index,
              enabled: enabled,
              scrub: scrub,
              onSelect: (i) {
                widget.selects.add(i);
                if (widget.accept) setState(() => index = i);
              },
              pill: const ColoredBox(color: Colors.red),
              builder: (context, shown) => Row(
                children: [for (var i = 0; i < 3; i++) Expanded(child: Center(child: Text('seg $i${shown == i ? '*' : ''}')))],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  final pill = find.byKey(GlideSegments.pillKey);
  double left(WidgetTester t) => t.getTopLeft(pill).dx;

  testWidgets('no glide on mount: the pill starts on the selected segment', (tester) async {
    await tester.pumpWidget(_Host(selects: []));
    expect(left(tester), 0);
    expect(tester.getSize(pill).width, 100);
  });

  testWidgets('a change from outside glides: between the segments at 100 ms, settled on the target', (tester) async {
    await tester.pumpWidget(_Host(selects: []));
    final state = tester.state(find.byType(GlideSegments));
    tester.state<_HostState>(find.byType(_Host)).set(2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(left(tester), greaterThan(0));
    expect(left(tester), lessThan(200));
    expect(tester.getSize(pill).width, greaterThan(100), reason: 'stretches while it travels');
    await tester.pumpAndSettle();
    expect(left(tester), closeTo(200, 0.5));
    expect(tester.getSize(pill).width, closeTo(100, 0.5));
    expect(tester.state(find.byType(GlideSegments)), same(state), reason: 'no remount, one controller');
  });

  testWidgets('reduced motion: the pill is on the target at once', (tester) async {
    await tester.pumpWidget(_Host(selects: [], reduced: true));
    tester.state<_HostState>(find.byType(_Host)).set(1);
    await tester.pump();
    expect(left(tester), closeTo(100, 0.01));
  });

  testWidgets('drag scrubs the pill, the labels light up, the choice changes on release', (tester) async {
    final selects = <int>[];
    await tester.pumpWidget(_Host(selects: selects));
    final g = await tester.startGesture(const Offset(50, 20));
    await g.moveBy(const Offset(120, 0));
    await tester.pump();
    await g.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(selects, isEmpty, reason: 'nothing changes while the finger is down');
    expect(left(tester), greaterThan(100));
    expect(find.text('seg 2*'), findsOneWidget, reason: 'the segment under the pill is lit');
    await g.up();
    await tester.pumpAndSettle();
    expect(selects, [2]);
    expect(left(tester), closeTo(200, 0.5));
  });

  testWidgets('dragged past the end it resists and comes back', (tester) async {
    final selects = <int>[];
    await tester.pumpWidget(_Host(selects: selects));
    final g = await tester.startGesture(const Offset(50, 20));
    await g.moveBy(const Offset(-200, 0));
    await tester.pump();
    expect(left(tester), lessThan(0));
    expect(left(tester), greaterThan(-40), reason: 'rubber band');
    await g.up();
    await tester.pumpAndSettle();
    expect(selects, isEmpty);
    expect(left(tester), closeTo(0, 0.5));
  });
  group('review fixes', () {
    _CtlState ctl(WidgetTester t) => t.state<_CtlState>(find.byType(_Ctl));

    testWidgets('enabled turning false mid-drag drops the scrub; later index changes still glide', (tester) async {
      await tester.pumpWidget(_Ctl(selects: []));
      final g = await tester.startGesture(const Offset(50, 20));
      await g.moveBy(const Offset(120, 0));
      await tester.pump();
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(find.text('seg 2*'), findsOneWidget);
      ctl(tester).update(() => ctl(tester).enabled = false);
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(0, 0.5), reason: 'back on the real selection');
      expect(find.text('seg 0*'), findsOneWidget, reason: 'no scrub preview left');
      ctl(tester).update(() => ctl(tester)
        ..enabled = true
        ..index = 2);
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(200, 0.5));
      await g.up();
    });

    testWidgets('scrub turning false mid-drag drops the scrub too', (tester) async {
      await tester.pumpWidget(_Ctl(selects: []));
      final g = await tester.startGesture(const Offset(50, 20));
      await g.moveBy(const Offset(120, 0));
      await tester.pump();
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      ctl(tester).update(() => ctl(tester).scrub = false);
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(0, 0.5));
      ctl(tester).update(() => ctl(tester).index = 1);
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(100, 0.5));
      await g.up();
    });

    testWidgets('an outside index change during a drag wins after the release', (tester) async {
      final selects = <int>[];
      await tester.pumpWidget(_Ctl(selects: selects, accept: false));
      final g = await tester.startGesture(const Offset(50, 20));
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      ctl(tester).update(() => ctl(tester).index = 2);
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(200, 0.5), reason: 'rests on the real selection, not the scrub target');
    });

    testWidgets('a refused scrub glides back to the real selection', (tester) async {
      final selects = <int>[];
      await tester.pumpWidget(_Ctl(selects: selects, accept: false));
      final g = await tester.startGesture(const Offset(50, 20));
      await g.moveBy(const Offset(120, 0));
      await tester.pump();
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(selects, [2]);
      expect(left(tester), closeTo(0, 0.5));
      expect(find.text('seg 0*'), findsOneWidget);
    });

    testWidgets('a pointer cancel mid-drag settles with a stretch over the real distance', (tester) async {
      // Flutter ends an accepted drag through onEnd on a pointer cancel, so the choice is offered and refused here.
      await tester.pumpWidget(_Ctl(selects: [], accept: false));
      final g = await tester.startGesture(const Offset(50, 20));
      await g.moveBy(const Offset(120, 0));
      await tester.pump();
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      await g.cancel();
      await tester.pump();
      var widest = 0.0;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        widest = widest > tester.getSize(pill).width ? widest : tester.getSize(pill).width;
      }
      expect(widest, greaterThan(101), reason: 'stretches over the real distance travelled');
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(0, 0.5));
    });

    testWidgets('RTL: segment 0 is at the right edge, a change glides left, a drag leftwards selects further', (tester) async {
      final selects = <int>[];
      await tester.pumpWidget(_Ctl(selects: selects, rtl: true));
      expect(left(tester), closeTo(200, 0.5));
      ctl(tester).update(() => ctl(tester).index = 2);
      await tester.pumpAndSettle();
      expect(left(tester), closeTo(0, 0.5));
      ctl(tester).update(() => ctl(tester).index = 0);
      await tester.pumpAndSettle();
      final g = await tester.startGesture(const Offset(250, 20));
      await g.moveBy(const Offset(-120, 0));
      await tester.pump();
      await g.moveBy(const Offset(-100, 0));
      await tester.pump();
      expect(find.text('seg 2*'), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(selects, [2]);
      expect(left(tester), closeTo(0, 0.5));
    });
  });
}

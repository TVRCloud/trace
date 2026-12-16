import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/activity/activity_controls.dart';
import 'package:trace_money/features/activity/txn_kind_switch.dart';
import 'package:trace_money/features/activity/txn_sheet_parts.dart';
import 'package:trace_money/shared/dock/side_rail.dart';
import 'package:trace_money/shared/glide_pill.dart';
import 'package:trace_money/shared/widgets/pills.dart';
import 'package:trace_money/theme/app_theme.dart';

/// Every tab or segment control draws its selection with the one gliding pill: after a tap, 100 ms in, the pill sits
/// between the old and the new segment (not swapped, not faded), and it settles on the new one.
class _Host extends StatefulWidget {
  const _Host(this.build);
  final Widget Function(int index, ValueChanged<int> set) build;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int index = 0;
  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 320, child: widget.build(index, (i) => setState(() => index = i))),
      ),
    ),
  );
}

Future<void> _glides(WidgetTester tester, Widget Function(int, ValueChanged<int>) build, Finder target, {bool vertical = false}) async {
  await tester.pumpWidget(_Host(build));
  final pill = find.byKey(GlideSegments.pillKey);
  expect(pill, findsOneWidget);
  double at() => vertical ? tester.getTopLeft(pill).dy : tester.getTopLeft(pill).dx;
  final start = at();
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  final mid = at();
  await tester.pumpAndSettle();
  final end = at();
  expect(end, greaterThan(start));
  expect(mid, greaterThan(start), reason: 'left the old segment');
  expect(mid, lessThan(end), reason: 'still on the way to the new one at 100 ms');
}

void main() {
  testWidgets('SegmentedPills glides', (tester) async {
    await _glides(
      tester,
      (i, set) => SegmentedPills<int>(values: const [0, 1, 2], labelOf: (v) => 'Seg $v', selected: i, onChanged: set),
      find.text('Seg 2'),
    );
  });

  testWidgets('KindSwitch glides', (tester) async {
    const kinds = ['expense', 'income', 'transfer'];
    await _glides(tester, (i, set) => KindSwitch(kind: kinds[i], onChanged: (k) => set(kinds.indexOf(k))), find.text('Moved'));
  });

  testWidgets('TypeSwitch glides', (tester) async {
    await _glides(tester, (i, set) => TypeSwitch(income: i == 1, onChanged: (v) => set(v ? 1 : 0)), find.text('Credit'));
  });

  testWidgets('ActivityKindSwitch glides', (tester) async {
    await _glides(
      tester,
      (i, set) => ActivityKindSwitch(selected: ActivitySeg.values[i], onChanged: (v) => set(v.index)),
      find.text('Income'),
    );
  });

  testWidgets('SideRail glides up and down', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _glides(tester, (i, set) => SideRail(index: i, reviewCount: 0, onSelect: set), find.byTooltip('Plan'), vertical: true);
  });
  group('pill and lit label stay in step', () {
    Color? pillColour(WidgetTester t) {
      final box = find.descendant(of: find.byKey(GlideSegments.pillKey), matching: find.byType(DecoratedBox)).first;
      return ((t.widget(box) as DecoratedBox).decoration as BoxDecoration).color;
    }

    Widget app(Widget child) => MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        body: Align(alignment: Alignment.topLeft, child: SizedBox(width: 320, child: child)),
      ),
    );

    testWidgets('KindSwitch pill takes the tint of the segment under it while scrubbing', (tester) async {
      await tester.pumpWidget(app(KindSwitch(kind: 'income', onChanged: (_) {})));
      await tester.pumpAndSettle();
      final income = pillColour(tester);
      await tester.pumpWidget(app(KindSwitch(kind: 'expense', onChanged: (_) {})));
      await tester.pumpAndSettle();
      final expense = pillColour(tester);
      expect(income, isNot(expense));
      final g = await tester.startGesture(const Offset(40, 24));
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(pillColour(tester), income, reason: 'Received is under the pill and lit, so the pill is green');
      await g.up();
    });

    testWidgets('TypeSwitch pill takes the tint of the segment under it while scrubbing', (tester) async {
      await tester.pumpWidget(app(TypeSwitch(income: true, onChanged: (_) {})));
      await tester.pumpAndSettle();
      final income = pillColour(tester);
      await tester.pumpWidget(app(TypeSwitch(income: false, onChanged: (_) {})));
      await tester.pumpAndSettle();
      final g = await tester.startGesture(const Offset(40, 24));
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      await g.moveBy(const Offset(100, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(pillColour(tester), income);
      await g.up();
    });

    testWidgets('SegmentedPills with nothing selected draws no pill and does not throw', (tester) async {
      await tester.pumpWidget(
        app(SegmentedPills<int>(values: const [0, 1, 2], labelOf: (v) => 'Seg $v', selected: -1, onChanged: (_) {})),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(GlideSegments.pillKey), findsNothing);
      expect(find.text('Seg 0'), findsOneWidget);
    });
  });
}

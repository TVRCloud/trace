import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester, Widget row) => tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: Column(children: [row]))),
    );

void main() {
  _switchRowTests();
  testWidgets('a destructive row with an icon and chevron starts its text where the other rows do', (tester) async {
    await _pump(
      tester,
      ListRow(leading: const RowIcon(Icons.delete_forever_rounded), title: 'Delete account', destructive: true, chevron: true, onTap: () {}),
    );
    final text = tester.widget<Text>(find.text('Delete account'));
    expect(text.textAlign, isNot(TextAlign.center));
    final left = tester.getTopLeft(find.text('Delete account')).dx;
    expect(left, closeTo(ListRow.textInset, 1));
  });

  testWidgets('a lone destructive row is still centred', (tester) async {
    await _pump(tester, ListRow(title: 'Sign out', destructive: true, onTap: () {}));
    expect(tester.widget<Text>(find.text('Sign out')).textAlign, TextAlign.center);
  });

  testWidgets('row heights: 52 one line, 52 with a switch, 64 with a subtitle', (tester) async {
    var on = false;
    await _pump(
      tester,
      Column(
        children: [
          const ListRow(key: Key('one'), leading: RowIcon(Icons.circle), title: 'One'),
          StatefulBuilder(
            builder: (context, set) => ListRow(
              key: const Key('sw'),
              leading: const RowIcon(Icons.circle),
              title: 'Switch',
              trailing: Switch(value: on, onChanged: (v) => set(() => on = v)),
            ),
          ),
          const ListRow(key: Key('two'), leading: RowIcon(Icons.circle), title: 'Two', subtitle: 'Sub'),
        ],
      ),
    );
    expect(tester.getSize(find.byKey(const Key('one'))).height, 52);
    expect(tester.getSize(find.byKey(const Key('sw'))).height, 52);
    expect(tester.getSize(find.byKey(const Key('two'))).height, 64);
    // The whole row toggles the switch.
    await tester.tapAt(tester.getTopLeft(find.byKey(const Key('sw'))) + const Offset(100, 26));
    expect(on, isTrue);
  });

  testWidgets('FieldHeading starts at the field edge, or 16 in when in a group', (tester) async {
    await _pump(
      tester,
      const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [FieldHeading('Bare'), FieldHeading('Grouped', inGroup: true, caption: 'Hint')],
      ),
    );
    expect(tester.getTopLeft(find.text('Bare')).dx, 0);
    expect(tester.getTopLeft(find.text('Grouped')).dx, 16);
    expect(tester.getTopLeft(find.text('Hint')).dx, 16);
  });
}

void _switchRowTests() {
  Widget row(ValueNotifier<bool> value, List<bool> calls, {bool enabled = true, String? label}) => ValueListenableBuilder<bool>(
    valueListenable: value,
    builder: (context, on, _) => ListRow(
      title: 'Alerts',
      semanticsLabel: label,
      trailing: Switch(
        value: on,
        onChanged: enabled
            ? (v) {
                calls.add(v);
                value.value = v;
              }
            : null,
      ),
    ),
  );

  testWidgets('tapping the Switch itself toggles exactly once', (tester) async {
    final value = ValueNotifier(false);
    final calls = <bool>[];
    await _pump(tester, row(value, calls));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, [true]);
  });

  testWidgets('tapping the title toggles exactly once', (tester) async {
    final value = ValueNotifier(false);
    final calls = <bool>[];
    await _pump(tester, row(value, calls));
    await tester.tap(find.text('Alerts'));
    await tester.pump();
    expect(calls, [true]);
    await tester.tap(find.text('Alerts'));
    await tester.pump();
    expect(calls, [true, false]);
  });

  testWidgets('a disabled switch row does nothing on tap', (tester) async {
    final value = ValueNotifier(false);
    final calls = <bool>[];
    await _pump(tester, row(value, calls, enabled: false));
    await tester.tap(find.text('Alerts'));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, isEmpty);
    expect(value.value, isFalse);
  });

  testWidgets('TalkBack sees one toggled node for a switch row with a semanticsLabel', (tester) async {
    final handle = tester.ensureSemantics();
    final value = ValueNotifier(true);
    await _pump(tester, row(value, [], label: 'Alerts on this phone'));
    final node = tester.getSemantics(find.bySemanticsLabel('Alerts on this phone'));
    expect(node.getSemanticsData().flagsCollection.isToggled, Tristate.isTrue);
    // No second toggle node for the same Switch.
    final toggles = <SemanticsNode>[];
    void walk(SemanticsNode n) {
      if (n.getSemanticsData().flagsCollection.isToggled != Tristate.none) toggles.add(n);
      n.visitChildren((c) {
        walk(c);
        return true;
      });
    }
    walk(tester.getSemantics(find.bySemanticsLabel('Alerts on this phone')).owner!.rootSemanticsNode!);
    expect(toggles, hasLength(1));
    handle.dispose();
  });
}

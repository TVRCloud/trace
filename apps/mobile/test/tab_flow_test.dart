import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/tab_flow.dart';

Widget _app(int i) => MaterialApp(
  home: TabFlow(
    index: i,
    children: const [
      SizedBox.expand(key: Key('p0')),
      SizedBox.expand(key: Key('p1')),
      SizedBox.expand(key: Key('p2')),
    ],
  ),
);

/// (opacity, dx) of page [k] as it is drawn.
(double, double) _shown(WidgetTester t, String k) {
  final f = find.ancestor(of: find.byKey(Key(k)), matching: find.byType(Opacity));
  if (f.evaluate().isEmpty) return (1, 0);
  final o = t.widget<Opacity>(f.first).opacity;
  final tr = t.widget<Transform>(find.ancestor(of: find.byKey(Key(k)), matching: find.byType(Transform)).first);
  return (o, tr.transform.getTranslation().x);
}

void main() {
  testWidgets('a second switch mid-flight starts from what the pages show', (t) async {
    await t.pumpWidget(_app(0));
    await t.pumpWidget(_app(1));
    await t.pump(const Duration(milliseconds: 100));
    final before = _shown(t, 'p1');
    expect(before.$1, lessThan(1));
    expect(before.$1, greaterThan(0));
    // Page 1 is still entering; switching to 2 makes it the leaver.
    await t.pumpWidget(_app(2));
    final after = _shown(t, 'p1');
    expect(after.$1, closeTo(before.$1, 0.001));
    expect(after.$2, closeTo(before.$2, 0.001));
    await t.pumpAndSettle();
    expect(find.byType(Opacity), findsNothing);
  });
}

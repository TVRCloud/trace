import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester, Widget row) => tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: Column(children: [row]))),
    );

void main() {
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
}

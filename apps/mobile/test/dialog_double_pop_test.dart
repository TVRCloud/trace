import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/theme/app_theme.dart';

void main() {
  testWidgets('a second tap on a closing dialog does not pop the page underneath', (t) async {
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (page) => Scaffold(
                      body: Center(
                        child: TextButton(
                          onPressed: () async => result = await confirmDestructive(page, title: 'Void?', body: 'Sure?', action: 'Void'),
                          child: const Text('open'),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('first'),
              ),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text('first'));
    await t.pumpAndSettle();
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    final action = find.text('Void');
    await t.tap(action);
    await t.tap(action, warnIfMissed: false);
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    expect(result, isTrue);
    expect(find.text('open'), findsOneWidget, reason: 'the second page is still there');
    expect(find.text('first'), findsNothing);
  });
}

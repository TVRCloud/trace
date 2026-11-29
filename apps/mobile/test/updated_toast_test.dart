import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/update/updated_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpToast(WidgetTester tester, ProviderContainer container, {Key? key}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: UpdatedToast(key: key))),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  Future<ProviderContainer> containerWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    return c;
  }

  testWidgets('shows the update note as a toast, once', (tester) async {
    final c = await containerWith({'update.justUpdated.v1': '1.2.0'});
    await pumpToast(tester, c);
    expect(find.text('Updated to version 1.2.0.'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);

    // Rebuilding the screen (a new widget under the same session) must not repeat it.
    await tester.pump(const Duration(seconds: 10));
    await pumpToast(tester, c, key: UniqueKey());
    expect(find.text('Updated to version 1.2.0.'), findsNothing);
  });

  testWidgets('the note is cleared from storage, so a restart does not repeat it', (tester) async {
    final c = await containerWith({'update.justUpdated.v1': '1.2.0'});
    await pumpToast(tester, c);
    expect(c.read(prefsProvider)!.getString('update.justUpdated.v1'), isNull);

    // A restart: the old screen is gone, the stored note is too.
    await tester.pumpWidget(const SizedBox());
    final afterRestart = await containerWith({});
    await pumpToast(tester, afterRestart, key: UniqueKey());
    await tester.pump(const Duration(seconds: 10));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says nothing when there was no update', (tester) async {
    final c = await containerWith({});
    await pumpToast(tester, c);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('draws nothing itself', (tester) async {
    final c = await containerWith({});
    await pumpToast(tester, c);
    expect(tester.getSize(find.byType(UpdatedToast)), Size.zero);
  });
}

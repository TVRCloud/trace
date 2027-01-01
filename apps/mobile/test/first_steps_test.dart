// A new person's first steps: Finish setup starts with an account and the monthly pay, and Home with no account asks for
// one first.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/accounts/account_sheet.dart';
import 'package:trace_money/features/home/finish_setup_sheet.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/plan/plan_setup_sheet.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

HomeData _home({bool account = false}) => HomeData.fromJson({
  'overview': {...overviewJson(), 'recent': <Object>[]},
  'accounts': account ? accountsApiJson()['accounts'] : <Object>[],
  'categories': categoriesJson()['categories'],
});

class _FailedSettings extends SettingsController {
  @override
  Future<Never> build() async => throw StateError('no settings');
}

Future<void> _pump(WidgetTester t, Widget screen, {HomeData? home, double scale = 1, bool dismissed = false}) async {
  SharedPreferences.setMockInitialValues({if (dismissed) 'pref.checklistDone.v1': true});
  final prefs = await SharedPreferences.getInstance();
  usePhone(t, logical: const Size(360, 2400));
  await t.pumpWidget(
    harness(
      screen: screen,
      brightness: Brightness.light,
      textScale: scale,
      native: FakeNative(),
      home: home ?? _home(),
      extra: [prefsProvider.overrideWithValue(prefs), loadedSettings(monthlyIncome: null)],
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('Home with no account asks for one first, with a button that opens the form (${scale}x)', (t) async {
      await _pump(t, const HomeScreen(), scale: scale);
      expect(find.text('Add where your money is first, such as a bank account or cash.'), findsOneWidget);
      expect(find.textContaining('bank messages land here'), findsNothing);
      await t.ensureVisible(find.byKey(const Key('homeAddAccount')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('homeAddAccount')));
      await t.pumpAndSettle();
      expect(find.byType(AccountForm), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a dismissed Finish setup comes back only while there is no account', (t) async {
    await _pump(t, const HomeScreen(), dismissed: true);
    expect(find.byKey(const ValueKey('need-setup')), findsOneWidget);
  });

  testWidgets('a dismissed Finish setup stays away once there is an account', (t) async {
    await _pump(t, const HomeScreen(), home: _home(account: true), dismissed: true);
    expect(find.byKey(const ValueKey('need-setup')), findsNothing);
  });

  testWidgets('settings that did not load show no Finish setup row', (t) async {
    usePhone(t, logical: const Size(360, 2400));
    await t.pumpWidget(
      harness(
        screen: const HomeScreen(),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [settingsProvider.overrideWith(_FailedSettings.new)],
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('need-setup')), findsNothing);
  });

  testWidgets('the first step opens the account form, and with no account the list cannot be hidden', (t) async {
    await _pump(t, const HomeScreen());
    await t.tap(find.byKey(const ValueKey('need-setup')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('finishSetupHide')), findsNothing);
    await t.tap(find.text('Add where your money is'));
    await t.pumpAndSettle();
    expect(find.byType(FinishSetupSheet), findsNothing);
    expect(find.byType(AccountForm), findsOneWidget);
  });

  testWidgets('the pay step opens Plan your month', (t) async {
    await _pump(t, const HomeScreen(), home: _home(account: true));
    await t.tap(find.byKey(const ValueKey('need-setup')));
    await t.pumpAndSettle();
    await t.tap(find.text('Tell Trace your monthly pay'));
    await t.pumpAndSettle();
    expect(find.byType(PlanSetupSheet), findsOneWidget);
  });
}

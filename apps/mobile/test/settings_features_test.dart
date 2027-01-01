import 'package:trace_money/app.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/finders.dart';
import 'helpers/harness.dart';

void main() {
  testWidgets('Home: Finish setup opens a sheet of steps, and Hide removes the row for good', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1400));
    await tester.pumpWidget(
      harness(screen: const HomeScreen(), brightness: Brightness.light, extra: [loadedSettings()]),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Finish setup, '), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('need-setup')));
    await tester.pumpAndSettle();
    expect(find.text('Turn on capture'), findsOneWidget);
    await tester.tap(find.text("Don't show this again"));
    await tester.pumpAndSettle();
    expect(find.textContaining('Finish setup'), findsNothing);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(c.read(checklistDoneProvider), isTrue);
  });

  testWidgets('Home: tapping the balance card opens the month breakdown', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1400));
    await tester.pumpWidget(
      harness(screen: const HomeScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel("Opens this month's breakdown"),
      findsOneWidget,
    );
    await tester.tap(find.text('Spent this week'));
    await tester.pumpAndSettle();
    expect(find.text('Received'), findsWidgets);
    expect(find.text('Net'), findsOneWidget);
  });

  testWidgets('Settings: choosing Dark changes the theme mode and is saved', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    usePhone(tester, logical: const Size(400, 1600));
    await tester.pumpWidget(
      harness(
        screen: const SettingsScreen(),
        brightness: Brightness.light,
        extra: [prefsProvider.overrideWithValue(prefs)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Theme'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // Match system, then Light, then Dark: the row cycles.
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    expect(c.read(themeModeProvider), ThemeMode.dark);
    expect(prefs.getString('pref.theme.v1'), 'dark');
  });

  testWidgets('Settings: the groups, the limits and capture rows have moved out', (tester) async {
    usePhone(tester, logical: const Size(400, 3000));
    await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light));
    await tester.pumpAndSettle();
    for (final here in ['Plan & money', 'Notifications', 'Bank messages', 'Categories', 'Appearance', 'About & account']) {
      expect(find.text(here, skipOffstage: false), findsWidgets, reason: here);
    }
    for (final gone in ['Daily limit', 'Weekly limit', 'Bank SMS', 'Check capture', 'Take-home pay', 'Preferences']) {
      expect(find.text(gone, skipOffstage: false), findsNothing, reason: gone);
    }
  });

  test('hide balance on open starts the balance hidden', () {
    SharedPreferences.setMockInitialValues({'pref.hideBalance.v1': true});
    return SharedPreferences.getInstance().then((prefs) {
      final c = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(c.dispose);
      expect(c.read(balanceHiddenProvider), isTrue);
    });
  });

  testWidgets('the privacy cover hides the app while it is in the background', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...defaultOverrides(FakeNative()),
          sessionProvider.overrideWith(() => Session(true)),
        ],
        retry: (_, _) => null,
        child: const TraceApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(pageTitle('Home'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byType(Positioned), findsWidgets);
    final cover = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_PrivacyCover',
    );
    expect(cover, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(cover, findsNothing);
    // Coming back asks for a refresh, which waits a moment before it runs.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('no privacy cover before sign-in (nothing private is shown)', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...defaultOverrides(FakeNative()), sessionProvider.overrideWith(() => Session(false))],
        retry: (_, _) => null,
        child: const TraceApp(),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PrivacyCover'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the privacy cover appears when sign-in completes while the app is in the background', (tester) async {
    usePhone(tester);
    final container = ProviderContainer(
      overrides: [...defaultOverrides(FakeNative()), sessionProvider.overrideWith(() => Session(false))],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const TraceApp()));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    container.read(sessionProvider.notifier).set(true);
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PrivacyCover'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
  });
}

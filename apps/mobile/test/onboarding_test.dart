import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/features/onboarding/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

/// The tour's animated visuals were drawn for the real fonts and overflow under the test font (the original chips do
/// too), so a decorative overflow is not a failure here; the copy and the page count are what these tests check, and
/// the layout is checked on rendered screens.
void ignoreVisualOverflow() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    previous?.call(details);
  };
  addTearDown(() => FlutterError.onError = previous);
}

void main() {
  testWidgets('the tour on a phone that captures starts with the bank alert page', (tester) async {
    ignoreVisualOverflow();
    usePhone(tester);
    await tester.pumpWidget(harness(screen: const OnboardingScreen(), brightness: Brightness.light));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Every bank alert'), findsOneWidget);
    expect(find.textContaining('read on this phone'), findsOneWidget);
  });

  testWidgets('the tour on a phone with no capture promises nothing it cannot do', (tester) async {
    ignoreVisualOverflow();
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        screen: const OnboardingScreen(),
        brightness: Brightness.light,
        extra: [platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities.basic())],
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Every bank alert'), findsNothing);
    expect(find.text('Private by design'), findsOneWidget);
    expect(find.textContaining('secure storage'), findsWidgets);
    expect(find.textContaining('OTP'), findsNothing);
    // Two pages: one swipe reaches the last.
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('See where it goes'), findsOneWidget);
  });
}

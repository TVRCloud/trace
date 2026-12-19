import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';

void main() {
  setUpAll(loadRealFonts);

  // The wallet detail sits inside an AnimatedSize: nothing in it may rebuild during layout (a LayoutBuilder there threw
  // "RenderAnimatedSize was mutated in its own performLayout"). Pumped the way the screen goldens pump, with the
  // animations off and in a few timed steps, with real fonts, with the wallet detail on screen.
  for (final (b, scale) in [
    (Brightness.light, 1.0),
    (Brightness.light, 2.0),
    (Brightness.dark, 1.0),
    (Brightness.dark, 2.0),
  ]) {
    for (final animations in [false, true]) {
      testWidgets('Accounts lays out without an exception in ${b.name} at ${scale}x (animations ${animations ? 'on' : 'off'})', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(390, scale > 1 ? 1700 : 1000);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          harness(
            screen: const AccountsScreen(),
            brightness: b,
            textScale: scale,
            disableAnimations: !animations,
            native: FakeNative(),
            extra: [
              managedAccountsProvider.overrideWith(
                (ref) async => [for (final m in accountsApiJson()['accounts'] as List) Account.fromJson(m as Map<String, dynamic>)],
              ),
            ],
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.takeException(), isNull);
        }
        expect(find.text('Move money'), findsOneWidget, reason: 'the wallet detail is on screen');
      });
    }
  }
}

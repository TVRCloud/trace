import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/features/activity/txn_entry_panel.dart';
import 'package:trace_money/features/plan/plan_look.dart';
import 'package:trace_money/features/settings/check_capture_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/widgets/messages.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// One meaning per colour (audit K2, K4, P4): ember is today and the one primary action, red is money out and permanent
/// deletes, amber is a warning that needs action.
void main() {
  group('bucketColor', () {
    for (final c in [AppColors.light, AppColors.dark]) {
      test('needs ink, wants violet, saved income green, not sorted a quiet ink', () {
        expect(bucketColor(c, Bucket.need), c.ink);
        expect(bucketColor(c, Bucket.want), c.want);
        expect(bucketColor(c, Bucket.savings), c.income);
        expect(bucketColor(c, null), c.ink3);
      });
    }

    test('no bucket uses an iOS hue or the warning amber', () {
      final c = AppColors.light;
      final all = [for (final b in [...Bucket.values, null]) bucketColor(c, b)];
      for (final hue in [RowColors.indigo, RowColors.amber, RowColors.blue, RowColors.green]) {
        expect(all, isNot(contains(hue)));
      }
    });

    test('ember (hero) is never a bucket colour, in either theme (audit H1)', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        expect([for (final b in [...Bucket.values, null]) bucketColor(c, b)], isNot(contains(c.hero)));
      }
    });
  });

  testWidgets('Sign out is ink; Delete account stays red', (tester) async {
    usePhone(tester, logical: const Size(400, 2400));
    await tester.pumpWidget(
      harness(
        screen: const SettingsScreen(),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Sign out'), 300, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Sign out')).destructive, isFalse);
    expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Delete account')).destructive, isTrue);
  });

  testWidgets('Check capture: an optional problem is neutral and says "Could be better"', (tester) async {
    usePhone(tester, logical: const Size(400, 1400));
    // Everything required passes; only the battery (optional) fails.
    final native = FakeNative(smsEnabled: true, smsGranted: true)..batteryIgnored = false;
    await tester.pumpWidget(
      harness(
        screen: const CheckCaptureScreen(),
        brightness: Brightness.light,
        native: native,
        extra: [serverReachableProvider.overrideWith((ref) async => true)],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<InlineMessage>(find.byKey(const Key('checkMessage'))).warn, isFalse);
    expect(find.textContaining('Could be better.'), findsOneWidget);
    final row = find.widgetWithText(ListRow, 'Android may pause capture');
    expect(tester.widget<ListRow>(row).warn, isFalse);
  });

  testWidgets('the New entry panel is a neutral surface with no colour wash', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [AppColors.light]),
        home: const Scaffold(
          body: EntryPanel(top: SizedBox(), figure: SizedBox(), note: SizedBox()),
        ),
      ),
    );
    final box = tester.widget<DecoratedBox>(find.descendant(of: find.byType(EntryPanel), matching: find.byType(DecoratedBox)).first);
    final d = box.decoration as BoxDecoration;
    expect(d.gradient, isNull);
    expect(d.color, AppColors.light.bg);
  });
}

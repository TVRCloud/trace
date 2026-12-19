import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/features/plan/plan_look.dart';
import 'package:trace_money/features/plan/plan_setup_widgets.dart';
import 'package:trace_money/shared/segmented_look.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fonts.dart';
import 'helpers/harness.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final (b, scale) in [
    (Brightness.light, 1.0),
    (Brightness.dark, 1.0),
    (Brightness.light, 2.0),
    (Brightness.dark, 2.0),
  ]) {
    testWidgets('BucketPicker is the 56 dp form control in ${b.name} at ${scale}x text', (tester) async {
      usePhone(tester);
      Bucket? picked = Bucket.want;
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, set) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BucketPicker(
                      expand: true,
                      name: 'Dining',
                      bucket: picked,
                      onChanged: (v) => set(() => picked = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          brightness: b,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BucketPicker)).height, AppSizes.button, reason: '56 dp');
      expect(tester.getSize(find.byType(BucketPicker)).width, 360 - 32, reason: 'full width');

      // The track is the shared SegmentedLook track.
      final track = tester.widget<Container>(find.descendant(of: find.byType(BucketPicker), matching: find.byType(Container)).first);
      expect((track.decoration as BoxDecoration).color, SegmentedLook.track(tester.element(find.byType(BucketPicker))));

      // One dot per bucket, in the bucket's colour.
      final colors = b == Brightness.dark ? AppColors.dark : AppColors.light;
      for (final bucket in Bucket.values) {
        final dots = find.byWidgetPredicate(
          (w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
              (w.decoration! as BoxDecoration).color == bucketColor(colors, bucket),
        );
        expect(dots, findsOneWidget, reason: bucket.label);
      }

      // Picked one has a spoken hint; tapping the picked one again clears it, another one picks it.
      expect(find.bySemanticsLabel('Dining, Want'), findsOneWidget);
      await tester.tap(find.text('Want'));
      await tester.pumpAndSettle();
      expect(picked, isNull, reason: 'tap again clears to Not sorted');
      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();
      expect(picked, Bucket.savings);
      expect(tester.takeException(), isNull);
    });
  }
}

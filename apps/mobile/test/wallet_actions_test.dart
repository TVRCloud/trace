import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/accounts/wallet.dart';

import 'helpers/fonts.dart';
import 'helpers/harness.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final w in [320.0, 360.0, 390.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('wallet actions at ${w.toInt()} dp, ${scale}x: labels at their real size, none cut', (tester) async {
        usePhone(tester, logical: Size(w, 800));
        await tester.pumpWidget(
          harness(
            screen: Scaffold(
              body: SingleChildScrollView(
                child: WalletDetail(
                  account: const Account(id: 'a', name: 'HDFC Savings', type: 'bank', balance: 12345600),
                  hidden: false,
                  onEdit: () {},
                  onArchive: () {},
                  onTransfer: () {},
                ),
              ),
            ),
            brightness: Brightness.light,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.descendant(of: find.byType(WalletDetail), matching: find.byType(FittedBox)), findsNothing);
        final labelSize = (Theme.of(tester.element(find.byType(WalletDetail))).textTheme.labelLarge!.fontSize!) * scale;
        for (final label in ['Move money', 'Edit', 'Archive']) {
          final p = tester.renderObject<RenderParagraph>(find.text(label));
          expect(p.didExceedMaxLines, isFalse, reason: '$label cut');
          expect(p.text.style?.fontSize ?? labelSize, greaterThanOrEqualTo(labelSize / scale), reason: '$label shrunk');
          expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: '$label fits');
        }
      });
    }
  }
}

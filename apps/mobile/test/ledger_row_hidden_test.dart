import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/activity/ledger_row.dart';

import 'helpers/harness.dart';

LedgerTransaction _txn(String type) => LedgerTransaction(
  id: 'id-$type',
  type: type,
  amount: 25000,
  accountId: 'acc1',
  toAccountId: type == 'transfer' ? 'acc2' : null,
  occurredAt: 0,
  localDate: '2026-12-12',
  payee: type == 'transfer' ? null : 'Swiggy',
  source: 'manual',
  createdAt: 0,
  updatedAt: 0,
);

void main() {
  for (final type in ['expense', 'income', 'transfer']) {
    for (final hidden in [false, true]) {
      testWidgets('a $type row ${hidden ? 'masks' : 'shows'} its amount', (tester) async {
        usePhone(tester);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          harness(
            screen: Scaffold(
              body: LedgerRow(txn: _txn(type), accountName: 'HDFC', transferToName: 'Wallet', hidden: hidden),
            ),
            brightness: Brightness.light,
          ),
        );
        await tester.pump();
        expect(find.textContaining('250'), hidden ? findsNothing : findsOneWidget);
        expect(find.textContaining('••••'), hidden ? findsOneWidget : findsNothing);
        final spoken = tester.getSemantics(find.byType(LedgerRow)).label;
        expect(spoken.contains('hidden'), hidden);
        expect(spoken.contains('250'), !hidden);
        handle.dispose();
      });
    }
  }
}

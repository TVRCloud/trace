import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/activity/ledger_row.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/shared/widgets/states.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fonts.dart';

/// Each skeleton variant is as tall as the real widget it stands in for, at 100% and 200% text (within 1 px).

LedgerTransaction _txn() => const LedgerTransaction(
  id: 'id',
  type: 'expense',
  amount: 25000,
  accountId: 'acc1',
  occurredAt: 0,
  localDate: '2026-12-12',
  payee: 'Swiggy',
  source: 'manual',
  createdAt: 0,
  updatedAt: 0,
);

Future<double> _height(WidgetTester t, Widget w, double scale) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 1600);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: Scaffold(
            // A scroll view gives the row the unbounded height it has in a real list.
            body: SingleChildScrollView(child: SizedBox(width: 360, child: w)),
          ),
        ),
      ),
    ),
  );
  return t.getSize(find.byKey(const Key('subject'))).height;
}

void main() {
  // Real fonts, so a short name does not wrap at 200% the way the test runner's wide boxes would.
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 2.0]) {
    group('skeleton matches the real widget at ${scale}x text', () {
      Future<void> same(WidgetTester t, Widget real, Widget skeleton) async {
        final a = await _height(t, ColoredBox(key: const Key('subject'), color: Colors.transparent, child: real), scale);
        final b = await _height(t, ColoredBox(key: const Key('subject'), color: Colors.transparent, child: skeleton), scale);
        expect(b, closeTo(a, 1), reason: 'real $a, skeleton $b');
      }

      testWidgets('SkeletonListRow, title and subtitle', (t) async {
        await same(
          t,
          const ListRow(title: 'Title', subtitle: 'Sub', leading: RowIcon(Icons.home)),
          const SkeletonListRow(card: false, trailing: false),
        );
      });

      testWidgets('SkeletonListRow, title only', (t) async {
        await same(
          t,
          const ListRow(title: 'Title', leading: RowIcon(Icons.home)),
          const SkeletonListRow(card: false, trailing: false, subtitle: false),
        );
      });

      testWidgets('SkeletonListRow, with a value', (t) async {
        await same(
          t,
          const ListRow(title: 'Title', subtitle: 'Sub', value: '₹1,200', leading: RowIcon(Icons.home)),
          const SkeletonListRow(card: false),
        );
      });

      testWidgets('SkeletonLedgerRow', (t) async {
        await same(t, LedgerRow(txn: _txn(), accountName: 'HDFC'), const SkeletonLedgerRow(card: false));
      });

      testWidgets('SkeletonRows delegates to the ledger row', (t) async {
        await same(t, LedgerRow(txn: _txn(), accountName: 'HDFC'), const SkeletonRows(count: 1));
      });

      testWidgets('SkeletonSectionHeader', (t) async {
        await same(t, const SectionHeader('Latest'), const SkeletonSectionHeader());
      });

      testWidgets('SkeletonSectionHeader with an action', (t) async {
        await same(
          t,
          SectionHeader('Latest', actionLabel: 'See all', onAction: () {}),
          const SkeletonSectionHeader(action: true),
        );
      });

      testWidgets('SkeletonDayHeader', (t) async {
        await same(t, const DayHeader('Today'), const SkeletonDayHeader());
        await same(t, const DayHeader('Today', topPad: AppSpace.s), const SkeletonDayHeader(topPad: AppSpace.s));
      });
    });
  }
}

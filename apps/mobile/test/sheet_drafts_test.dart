import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/offline/drafts.dart';
import 'package:trace_money/core/offline/pending_writes.dart';
import 'package:trace_money/core/offline/write_recorder.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/features/accounts/account_sheet.dart';
import 'package:trace_money/features/budgets/budget_sheet.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart';
import 'package:trace_money/shared/offline_banner.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// Account, recurring and budget sheets keep an encrypted draft ("Restore unsaved entry?") and "tap to fix" reopens the
/// right sheet (ticket 56).
void main() {
  Future<ProviderContainer> open(
    WidgetTester tester,
    Widget Function(BuildContext) sheet, {
    SharedPreferences? prefs,
    Future<void> Function(ProviderContainer)? before,
  }) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(
        screen: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => sheet(context),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [
          if (prefs != null) prefsProvider.overrideWithValue(prefs),
          recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.text('open')));
    await before?.call(c);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return c;
  }

  group('recurring', () {
    testWidgets('typing keeps an encrypted draft; a draft from before is offered and restored', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = await open(tester, (_) => const RecurringSheet(), prefs: prefs);
      await tester.enterText(find.byKey(const ValueKey('recurring-amount')), '4321');
      await tester.enterText(find.byKey(const Key('recurringPayee')), 'Landlord');
      await tester.pump(const Duration(seconds: 1));
      final raw = prefs.getString('draft.v1.recurring.new');
      expect(raw, isNotNull);
      expect(raw, isNot(contains('Landlord')), reason: 'never plain text');
      expect((await c.read(draftStoreProvider).read('recurring.new'))!['payee'], 'Landlord');
    });

    testWidgets('Restore brings the values back', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await open(
        tester,
        (_) => const RecurringSheet(),
        prefs: prefs,
        before: (c) => c.read(draftStoreProvider).saveNow('recurring.new', {'amount': '999', 'payee': 'Gym', 'every': '2', 'unit': 'week'}),
      );
      expect(find.byKey(const Key('restoreDraft')), findsOneWidget);
      expect(find.text('Gym'), findsNothing, reason: 'offered, never applied on its own');
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restoreDraft')), findsNothing);
      expect(find.text('Gym'), findsOneWidget);
      expect(find.text('999'), findsOneWidget);
    });
  });

  group('account', () {
    testWidgets('a draft from before is offered and restored', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await open(
        tester,
        (_) => const SizedBox(height: 700, child: AccountForm()),
        prefs: prefs,
        before: (c) => c.read(draftStoreProvider).saveNow('account.new', {'name': 'Travel card', 'type': 'credit_card', 'limit': '150000'}),
      );
      expect(find.byKey(const Key('restoreDraft')), findsOneWidget);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Travel card'), findsWidgets);
    });

    testWidgets('typing a name keeps an encrypted draft', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await open(tester, (_) => const SizedBox(height: 700, child: AccountForm()), prefs: prefs);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Emergency fund');
      await tester.pump(); // the rebuild starts the debounce
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      final raw = prefs.getString('draft.v1.account.new');
      expect(raw, isNotNull);
      expect(raw, isNot(contains('Emergency')));
    });
  });

  group('budget', () {
    testWidgets('a draft from before is offered and restored', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await open(
        tester,
        (_) => BudgetSheet(month: DateTime(2026, 10)),
        prefs: prefs,
        before: (c) => c.read(draftStoreProvider).saveNow('budget.new.2026-10', {'category': 'Food', 'limit': '8000', 'alertAt': 90}),
      );
      expect(find.byKey(const Key('restoreDraft')), findsOneWidget);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('8,000'), findsOneWidget);
      expect(find.text('Warn me at 90% of the limit'), findsOneWidget);
    });
  });

  group('tap to fix', () {
    PendingWrite item(String kind, Map<String, Object?> draft) => PendingWrite(
      id: 'p-$kind',
      kind: kind,
      label: kind,
      writes: const [RecordedWrite(method: 'POST', path: '/api/x', body: {'id': 'i'})],
      createdAt: 1,
      status: PendingStatus.failed,
      error: "Couldn't save, tap to fix.",
      draft: draft,
    );

    Future<void> fix(WidgetTester tester, PendingWrite it) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(child: TextButton(onPressed: () => fixPendingWrite(context, it), child: const Text('fix'))),
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
            budgetsProvider.overrideWith((ref, month) async => <Budget>[]),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('fix'));
      await tester.pumpAndSettle();
    }

    testWidgets('a kept account reopens the account sheet with what was typed', (tester) async {
      await fix(tester, item('account', {'name': 'Savings pot', 'type': 'savings', 'id': 'acc-9'}));
      expect(find.byType(AccountForm), findsOneWidget);
      expect(find.text('Savings pot'), findsWidgets);
    });

    testWidgets('a kept recurring bill reopens the recurring sheet', (tester) async {
      await fix(tester, item('recurring', {'kind': 'expense', 'amount': '1200', 'payee': 'Broadband', 'every': '1', 'unit': 'month', 'id': 'r-9'}));
      expect(find.byType(RecurringSheet), findsOneWidget);
      expect(find.text('Broadband'), findsOneWidget);
    });

    testWidgets('a kept budget reopens the budget sheet in its month', (tester) async {
      await fix(tester, item('budget', {'category': 'Food', 'limit': '5000', 'year': 2026, 'month': 10, 'alertAt': 80, 'id': 'b-9'}));
      expect(find.byType(BudgetSheet), findsOneWidget);
      await tester.pump(); // the amount field groups its opening figure after the first frame (audit H20)
      expect(find.text('5,000'), findsOneWidget);
    });

    testWidgets('anything else keeps the Try again / Discard choice', (tester) async {
      await fix(tester, item('settings', {'x': 1}));
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
    });
  });
}

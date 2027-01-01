// New entry and the bill sheet with no account yet (or one, for a transfer): the way out is on the sheet itself, and
// what was typed is still there after it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/account_sheet.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart';
import 'package:trace_money/shared/account_picker.dart';
import 'package:trace_money/shared/sheets.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

const _first = Account(id: 'a1', name: 'My bank', type: 'bank', balance: 0);
const _second = Account(id: 'a2', name: 'Wallet cash', type: 'cash', balance: 0);

void main() {
  late List<Account> accounts;

  Future<void> open(
    WidgetTester tester,
    Widget sheet, {
    Future<List<Account>> Function()? load,
    double scale = 1,
    Size size = const Size(360, 800),
  }) async {
    usePhone(tester, logical: size);
    await tester.pumpWidget(
      harness(
        native: FakeNative(),
        textScale: scale,
        brightness: Brightness.light,
        disableAnimations: true,
        screen: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAppSheet<void>(context, builder: (_) => sheet),
              child: const Text('open'),
            ),
          ),
        ),
        extra: [accountsProvider.overrideWith((ref) => load?.call() ?? Future.value([...accounts]))],
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// The account sheet opens over the sheet, and closes as it does after a save.
  Future<void> addAccount(WidgetTester tester, Account added) async {
    await tester.ensureVisible(find.byKey(const Key('addAccountFirst')));
    await tester.tap(find.byKey(const Key('addAccountFirst')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsOneWidget);
    accounts.add(added);
    Navigator.of(tester.element(find.byType(AccountForm))).pop(true);
    await tester.pumpAndSettle();
  }

  group('placeNewAccount', () {
    test('takes the first empty end', () {
      expect(placeNewAccount('n', transfer: false, accountId: null, toId: null), (accountId: 'n', toId: null));
      expect(placeNewAccount('n', transfer: true, accountId: 'a', toId: null), (accountId: 'a', toId: 'n'));
      expect(placeNewAccount('n', transfer: false, accountId: 'a', toId: null), (accountId: 'a', toId: null));
    });

    test('a transfer with one account on both ends takes the new one as From', () {
      expect(placeNewAccount('n', transfer: true, accountId: 'card', toId: 'card'), (accountId: 'n', toId: 'card'));
    });
  });

  for (final (name, sheet, payeeKey, payee) in [
    ('New entry', const AddTransactionSheet(), const Key('entryPayee'), 'Chai stall'),
    ('the bill sheet', const RecurringSheet(), const Key('recurringPayee'), 'Landlord'),
  ]) {
    testWidgets('$name: adding the first account from it keeps what was typed and picks the account', (tester) async {
      accounts = [];
      await open(tester, sheet, size: const Size(400, 1200));
      expect(find.text('Add an account first.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(payeeKey));
      await tester.enterText(find.byKey(payeeKey), payee);
      await tester.pumpAndSettle();

      await addAccount(tester, _first);

      expect(find.byKey(const Key('addAccountFirst')), findsNothing);
      expect(find.text(payee), findsOneWidget);
      expect(find.textContaining('My bank'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: nothing is said while the accounts load or after they fail', (tester) async {
      accounts = [];
      final never = Completer<List<Account>>();
      await open(tester, sheet, load: () => never.future);
      expect(find.byKey(const Key('addAccountFirst')), findsNothing);
      expect(find.text('Add an account first.'), findsNothing);
    });

    testWidgets('$name: a failed accounts load says nothing either', (tester) async {
      accounts = [];
      await open(tester, sheet, load: () => Future.error(Exception('boom')));
      expect(find.byKey(const Key('addAccountFirst')), findsNothing);
    });

    testWidgets('$name: fits at 2x text with no account', (tester) async {
      accounts = [];
      await open(tester, sheet, scale: 2);
      expect(find.byKey(const Key('addAccountFirst')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('addAccountFirst'))).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a transfer with one account: the new one becomes the To account', (tester) async {
    accounts = [_first];
    await open(tester, const AddTransactionSheet(initialKind: 'transfer'));
    expect(find.text('A transfer needs two accounts. Add another first.'), findsOneWidget);
    await addAccount(tester, _second);
    expect(find.byKey(const Key('addAccountFirst')), findsNothing);
    expect(find.textContaining('Wallet cash'), findsWidgets);
  });

  testWidgets('a bill that moves money with one account: the new one becomes the To account', (tester) async {
    accounts = [_first];
    await open(tester, const RecurringSheet());
    await tester.tap(find.text('Moved'));
    await tester.pumpAndSettle();
    expect(find.text('Moving money needs two accounts. Add another first.'), findsOneWidget);
    await addAccount(tester, _second);
    final to = tester.widget<AccountFieldRow>(find.byKey(const Key('recurring-to-account')));
    expect(to.account?.id, 'a2');
  });
}

import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/loans_api.dart';
import 'package:trace_money/core/loans.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/loans/loan_detail_sheet.dart';
import 'package:trace_money/features/loans/loan_sheets.dart';
import 'package:trace_money/features/loans/loan_style.dart';
import 'package:trace_money/features/loans/loans_screen.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

String iso(int daysFromNow) => DateTime.now().add(Duration(days: daysFromNow)).toUtc().toIso8601String();

Map<String, Object?> loanDoc({
  String id = 'l1',
  String direction = 'given',
  String who = 'Asha Menon',
  int principal = 5000000,
  int remaining = 3200000,
  int? due,
  bool settled = false,
  double rate = 0,
  String? note,
}) => {
  '_id': id,
  'direction': direction,
  'counterparty': who,
  'principalAmount': principal,
  'remainingAmount': remaining,
  'currency': 'INR',
  'interestRate': rate,
  'startDate': iso(-60),
  'isSettled': settled,
  'dueDate': ?(due == null ? null : iso(due)),
  'description': ?note,
};

/// A small in-memory server for `/api/integrations/loans`, shaped like the
/// real one (raw documents with `_id`, a repayment answer with `isSettled`).
class FakeLoansServer {
  FakeLoansServer(this.loans, {Map<String, List<Map<String, Object?>>>? repayments}) : repayments = repayments ?? {};
  final List<Map<String, Object?>> loans;
  final Map<String, List<Map<String, Object?>>> repayments;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;
  int failTimes = 0;
  int listCalls = 0;
  var _n = 100;

  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') expect(idempotencyKey, isNotNull, reason: 'every write carries an idempotency key');
    final f = failWith;
    if (f != null && (failTimes == 0 || failTimes-- > 0)) throw f;
    final parts = path.split('/');
    // /api/integrations/loans[/id[/repayments]]
    final id = parts.length > 4 ? parts[4] : null;
    final sub = parts.length > 5 ? parts[5] : null;
    switch (method) {
      case 'GET':
        if (sub == 'repayments') return [...?repayments[id]];
        listCalls++;
        return [for (final l in loans) {...l}];
      case 'POST':
        final b = (body! as Map).cast<String, Object?>();
        if (sub == 'repayments') {
          final loan = loans.firstWhere((l) => l['_id'] == id);
          final amount = b['amount']! as int;
          final left = ((loan['remainingAmount']! as int) - amount).clamp(0, 1 << 40);
          loan['remainingAmount'] = left;
          loan['isSettled'] = left == 0;
          final r = {'_id': 'r${_n++}', 'amount': amount, 'date': b['date'], 'note': b['note']};
          repayments.putIfAbsent(id!, () => []).insert(0, r);
          return {...r, 'isSettled': left == 0};
        }
        final doc = <String, Object?>{
          '_id': 'l${_n++}',
          'remainingAmount': b['principalAmount'],
          'isSettled': false,
          'currency': 'INR',
          ...b,
        };
        loans.insert(0, doc);
        return {...doc};
      case 'PATCH':
        final l = loans.firstWhere((l) => l['_id'] == id);
        l.addAll((body! as Map).cast<String, Object?>());
        return {...l};
      default:
        loans.removeWhere((l) => l['_id'] == id);
        return {'id': id, 'deleted': true};
    }
  }
}

Future<void> typeOnKeypad(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.ensureVisible(find.byKey(ValueKey('keypad-$d')));
    await tester.tap(find.byKey(ValueKey('keypad-$d')));
    await tester.pump();
  }
}

/// The sheet shows its check for a beat before it closes.
Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

Widget app(
  FakeLoansServer server, {
  Widget screen = const LoansScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [loansApiProvider.overrideWithValue(LoansApi(server.call))],
);

Widget sheetApp(FakeLoansServer server, Widget sheet, {Brightness brightness = Brightness.light, double scale = 1}) => app(
  server,
  brightness: brightness,
  scale: scale,
  screen: Scaffold(
    body: Align(alignment: Alignment.bottomCenter, child: Material(child: sheet)),
  ),
);

void main() {
  group('Loan model', () {
    test('parses a server document and counts what is owed', () {
      final l = Loan.fromJson(loanDoc(due: 10, rate: 8.5, note: 'For rent'));
      expect(l.direction, LoanDirection.lent);
      expect(l.isLent, isTrue);
      expect(l.principal, 5000000);
      expect(l.owed, 3200000);
      expect(l.repaid, 1800000);
      expect(l.progress, closeTo(0.36, 1e-9));
      expect(l.interestRate, 8.5);
      expect(l.description, 'For rent');
      expect(l.dueDate, isNotNull);
    });

    test('received means borrowed; a settled loan owes nothing even if the server kept a remainder', () {
      final l = Loan.fromJson(loanDoc(direction: 'received', settled: true, remaining: 100));
      expect(l.direction, LoanDirection.borrowed);
      expect(l.owed, 0);
      expect(l.progress, 1);
    });

    test('a missing remaining amount means nothing is repaid, junk is rejected', () {
      final doc = loanDoc()..remove('remainingAmount');
      expect(Loan.fromJson(doc).remaining, 5000000);
      expect(() => Loan.fromJson({'_id': 'x'}), throwsA(isA<ApiException>()));
      expect(() => Loan.fromJson(loanDoc(direction: 'sideways')), throwsA(isA<ApiException>()));
    });

    test('overdue is past the due day, never the due day itself, and never once settled', () {
      final now = DateTime.now();
      expect(Loan.fromJson(loanDoc(due: -2)).isOverdue(now), isTrue);
      expect(Loan.fromJson(loanDoc(due: 0)).isOverdue(now), isFalse);
      expect(Loan.fromJson(loanDoc(due: 3)).isOverdue(now), isFalse);
      expect(Loan.fromJson(loanDoc()).isOverdue(now), isFalse);
      expect(Loan.fromJson(loanDoc(due: -2, settled: true)).isOverdue(now), isFalse);
    });

    test('due lines say how long is left or how late it is', () {
      final now = DateTime.now();
      expect(dueLine(Loan.fromJson(loanDoc(due: 5)), now), contains('5 days left'));
      expect(dueLine(Loan.fromJson(loanDoc(due: -3)), now), contains('Overdue by 3 days'));
      expect(dueShort(Loan.fromJson(loanDoc(due: -1)), now), '1 day overdue');
      expect(dueShort(Loan.fromJson(loanDoc()), now), isNull);
    });

    test('totals split what you are owed from what you owe, open loans only', () {
      final t = LoanTotals.of([
        for (final d in [
          loanDoc(remaining: 1000),
          loanDoc(id: 'b', direction: 'received', remaining: 400),
          loanDoc(id: 'c', settled: true, remaining: 0),
        ])
          Loan.fromJson(d),
      ]);
      expect(t.owedToYou, 1000);
      expect(t.youOwe, 400);
      expect(t.net, 600);
      expect(t.open, 2);
      expect(t.settled, 1);
    });
  });

  group('LoansApi', () {
    test('list reads the documents', () async {
      final s = FakeLoansServer([loanDoc(), loanDoc(id: 'l2', who: 'Ravi')]);
      final list = await LoansApi(s.call).list();
      expect([for (final l in list) l.counterparty], ['Asha Menon', 'Ravi']);
      expect(s.calls.single.path, '/api/integrations/loans');
    });

    test('create sends the server field names, the day as a UTC instant and the key', () async {
      final s = FakeLoansServer([]);
      final loan = await LoansApi(s.call).create(
        direction: LoanDirection.borrowed,
        counterparty: 'Ravi',
        principal: 120000,
        startDate: DateTime(2026, 3, 5, 17, 30),
        dueDate: DateTime(2026, 6, 1),
        interestRate: 8,
        accountId: 'acc1',
        idempotencyKey: 'k1',
      );
      final c = s.calls.single;
      expect(c.method, 'POST');
      expect(c.key, 'k1');
      final b = (c.body! as Map).cast<String, Object?>();
      expect(b['direction'], 'received');
      expect(b['principalAmount'], 120000);
      expect(b['counterparty'], 'Ravi');
      expect(b['interestRate'], 8);
      expect(b['accountId'], 'acc1');
      expect(b['startDate'], DateTime(2026, 3, 5).toUtc().toIso8601String());
      expect(b['dueDate'], DateTime(2026, 6, 1).toUtc().toIso8601String());
      expect(loan.remaining, 120000);
    });

    test('create leaves out what was not given', () async {
      final s = FakeLoansServer([]);
      await LoansApi(s.call).create(
        direction: LoanDirection.lent,
        counterparty: 'A',
        principal: 100,
        startDate: DateTime(2026, 1, 1),
        idempotencyKey: 'k',
      );
      final b = (s.calls.single.body! as Map).keys.toSet();
      expect(b, {'direction', 'counterparty', 'principalAmount', 'startDate'});
    });

    test('update sends only what changed, to the loan id', () async {
      final s = FakeLoansServer([loanDoc()]);
      await LoansApi(s.call).update('l1', isSettled: true, description: 'Done', idempotencyKey: 'k');
      final c = s.calls.single;
      expect(c.method, 'PATCH');
      expect(c.path, '/api/integrations/loans/l1');
      expect(c.body, {'isSettled': true, 'description': 'Done'});
    });

    test('repayments are read from and posted to the loan', () async {
      final s = FakeLoansServer([loanDoc()]);
      final api = LoansApi(s.call);
      final res = await api.addRepayment('l1', amount: 500000, date: DateTime(2026, 4, 2), accountId: 'a1', idempotencyKey: 'k');
      expect(res.isSettled, isFalse);
      expect(res.repayment.amount, 500000);
      expect(s.calls.single.path, '/api/integrations/loans/l1/repayments');
      expect((s.calls.single.body! as Map)['accountId'], 'a1');
      final list = await api.repayments('l1');
      expect(list.single.amount, 500000);
    });

    test('delete goes to the loan id with a key', () async {
      final s = FakeLoansServer([loanDoc()]);
      await LoansApi(s.call).delete('l1', idempotencyKey: 'k');
      expect(s.calls.single.method, 'DELETE');
      expect(s.calls.single.key, 'k');
      expect(s.loans, isEmpty);
    });

    test('an answer that is not a list is a bad response', () async {
      expect(LoansApi((m, p, {body, idempotencyKey}) async => {'x': 1}).list(), throwsA(isA<ApiException>()));
    });
  });

  group('list screen', () {
    testWidgets('shows the net, each loan with what is left, and settled ones apart', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final s = FakeLoansServer([
        loanDoc(due: 20),
        loanDoc(id: 'l2', direction: 'received', who: 'Ravi Kumar', principal: 1200000, remaining: 1200000, due: -4),
        loanDoc(id: 'l3', who: 'Old friend', principal: 200000, remaining: 0, settled: true),
      ]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text("You're owed"), findsOneWidget, reason: '32,000 owed to you against 12,000 you owe');
      expect(find.text('₹20,000.00'), findsOneWidget, reason: 'the net');
      expect(find.text('Asha Menon'), findsOneWidget);
      expect(find.text('₹32,000.00'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Settled'), findsNWidgets(2), reason: 'the group header and the pill');
      expect(find.text('Old friend'), findsOneWidget);
    });

    testWidgets('with only one direction there is no filter; with both it narrows the list', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final one = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(app(one));
      await tester.pumpAndSettle();
      expect(find.text('Borrowed'), findsNothing);

      final both = FakeLoansServer([loanDoc(), loanDoc(id: 'l2', direction: 'received', who: 'Ravi Kumar')]);
      await tester.pumpWidget(app(both));
      await tester.pumpAndSettle();
      expect(find.text('Asha Menon'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      await tester.tap(find.text('Borrowed').first);
      await tester.pumpAndSettle();
      expect(find.text('Asha Menon'), findsNothing);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      await tester.tap(find.text('Lent').first);
      await tester.pumpAndSettle();
      expect(find.text('Asha Menon'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsNothing);
    });

    testWidgets('overdue loans come first', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final s = FakeLoansServer([loanDoc(id: 'a', who: 'Later', due: 30), loanDoc(id: 'b', who: 'Late', due: -3)]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Late')).dy, lessThan(tester.getTopLeft(find.text('Later')).dy));
    });

    testWidgets('hidden balances show dots, and the spoken label hides the amount', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(
        harness(
          screen: const LoansScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            loansApiProvider.overrideWithValue(LoansApi(s.call)),
            balanceHiddenProvider.overrideWith(() => _Hidden()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹32,000.00'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('an empty list invites the first loan', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeLoansServer([])));
      await tester.pumpAndSettle();
      expect(find.text('No loans yet'), findsOneWidget);
      expect(find.text('Add a loan'), findsOneWidget);
      await tester.tap(find.text('Add a loan'));
      await tester.pumpAndSettle();
      expect(find.text('New loan'), findsOneWidget);
    });

    testWidgets('loading shows the shape of the screen', (tester) async {
      usePhone(tester);
      final never = Completer<Object?>();
      await tester.pumpWidget(
        harness(
          screen: const LoansScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [loansApiProvider.overrideWithValue(LoansApi((m, p, {body, idempotencyKey}) => never.future))],
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Skeleton), findsWidgets);
    });

    testWidgets('an old server says to update it; a network error offers a retry', (tester) async {
      usePhone(tester);
      final old = FakeLoansServer([])..failWith = const ApiException(code: 'INTERNAL_ERROR', message: '', status: 404);
      await tester.pumpWidget(app(old));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);

      final down = FakeLoansServer([])..failWith = const ApiException(code: 'NETWORK', message: 'x');
      await tester.pumpWidget(app(down));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      down.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('No loans yet'), findsOneWidget);
    });

    testWidgets('a realtime loans event refreshes the list once it was opened', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Meera'), findsNothing);
      s.loans.add(loanDoc(id: 'l9', who: 'Meera'));
      final container = ProviderScope.containerOf(tester.element(find.byType(LoansScreen)));
      container.read(realtimeDispatcherProvider).request([Resource.loans], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Meera'), findsOneWidget);
    });
  });

  group('new loan sheet', () {
    testWidgets('saves a loan lent with the name and amount typed', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a loan'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Add loan you gave');
      expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'nothing typed yet');
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'Asha Menon');
      await tester.enterText(find.byKey(const ValueKey('loan-amount')), '45000');
      await tester.pump();
      await tester.tap(save);
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      final post = s.calls.firstWhere((c) => c.method == 'POST');
      final b = (post.body! as Map).cast<String, Object?>();
      expect(b['direction'], 'given');
      expect(b['counterparty'], 'Asha Menon');
      expect(b['principalAmount'], 4500000);
      expect(find.text('Asha Menon'), findsOneWidget);
      expect(find.text('Loan added'), findsOneWidget);
    });

    testWidgets('the switch makes it a borrowed loan', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([]);
      await tester.pumpWidget(app(s, screen: const Scaffold(body: Material(child: LoanFormSheet()))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrowed').first);
      await tester.pumpAndSettle();
      expect(find.text('Amount borrowed'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'Ravi');
      await tester.enterText(find.byKey(const ValueKey('loan-amount')), '1200');
      await tester.enterText(find.byKey(const ValueKey('loan-rate')), '8');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add loan you took'));
      await tester.pump();
      final b = (s.calls.firstWhere((c) => c.method == 'POST').body! as Map);
      expect(b['direction'], 'received');
      expect(b['interestRate'], 8);
      await afterSheetCloses(tester);
    });

    testWidgets('an interest rate over 100 blocks the save', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(sheetApp(FakeLoansServer([]), const LoanFormSheet()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'A');
      await tester.enterText(find.byKey(const ValueKey('loan-amount')), '10');
      await tester.enterText(find.byKey(const ValueKey('loan-rate')), '150');
      await tester.pump();
      expect(find.text('Enter a number from 0 to 100'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add loan you gave')).onPressed, isNull);
    });

    testWidgets('a failed save keeps the sheet and a retry reuses the same key', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([])
        ..failWith = const ApiException(code: 'NETWORK', message: 'x')
        ..failTimes = 1;
      await tester.pumpWidget(sheetApp(s, const LoanFormSheet()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'Asha');
      await tester.enterText(find.byKey(const ValueKey('loan-amount')), '100');
      await tester.pump();
      final save = find.widgetWithText(FilledButton, 'Add loan you gave');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(LoanFormSheet), findsOneWidget);
      await tester.tap(save);
      await tester.pump();
      await afterSheetCloses(tester);
      final keys = s.calls.where((c) => c.method == 'POST').map((c) => c.key).toSet();
      expect(keys.length, 1, reason: 'one idempotency key per distinct save');
    });

    testWidgets('an old server is said plainly', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([])..failWith = const ApiException(code: 'INTERNAL_ERROR', message: '', status: 404);
      await tester.pumpWidget(sheetApp(s, const LoanFormSheet()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'Asha');
      await tester.enterText(find.byKey(const ValueKey('loan-amount')), '100');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add loan you gave'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });
  });

  group('edit sheet', () {
    testWidgets('changes only what was edited; the amount is fixed', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([loanDoc()]);
      final loan = Loan.fromJson(loanDoc());
      await tester.pumpWidget(sheetApp(s, LoanFormSheet(loan: loan)));
      await tester.pumpAndSettle();
      expect(find.text('Edit loan'), findsOneWidget);
      expect(find.byKey(const ValueKey('loan-amount')), findsNothing, reason: 'the amount cannot be edited');
      await tester.enterText(find.byKey(const ValueKey('loan-name')), 'Asha M');
      await tester.enterText(find.byKey(const ValueKey('loan-note')), 'Flat deposit');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      final patch = s.calls.firstWhere((c) => c.method == 'PATCH');
      expect(patch.body, {'counterparty': 'Asha M', 'description': 'Flat deposit'});
    });

    testWidgets('saving with nothing changed closes without a request', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(sheetApp(s, LoanFormSheet(loan: Loan.fromJson(loanDoc()))));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'PATCH'), isEmpty);
    });
  });

  group('repayment sheet', () {
    testWidgets('typing an amount shows what will be left, and saving posts it', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final s = FakeLoansServer([loanDoc()]);
      final loan = Loan.fromJson(loanDoc());
      await tester.pumpWidget(sheetApp(s, RepaymentSheet(loan: loan)));
      await tester.pumpAndSettle();
      expect(find.text('Repayment from Asha Menon'), findsOneWidget);
      expect(find.text('₹32,000.00 left of ₹50,000.00'), findsOneWidget);
      await typeOnKeypad(tester, '5000');
      expect(find.text('₹27,000.00 will be left.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add ₹5,000.00'));
      await tester.pump();
      await afterSheetCloses(tester);
      final post = s.calls.firstWhere((c) => c.method == 'POST');
      expect(post.path, '/api/integrations/loans/l1/repayments');
      expect((post.body! as Map)['amount'], 500000);
      expect(s.loans.first['remainingAmount'], 2700000);
    });

    testWidgets('"received in full" fills what is left and settles the loan', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(sheetApp(s, RepaymentSheet(loan: Loan.fromJson(loanDoc()))));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Received in full'));
      await tester.pump();
      expect(find.text('This settles the loan.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add ₹32,000.00'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.loans.first['isSettled'], isTrue);
    });

    testWidgets('more than what is left cannot be saved', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(sheetApp(s, RepaymentSheet(loan: Loan.fromJson(loanDoc()))));
      await tester.pumpAndSettle();
      await typeOnKeypad(tester, '40000');
      expect(find.textContaining('more than'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed, isNull);
    });

    testWidgets('for a borrowed loan the words say paid', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final s = FakeLoansServer([loanDoc(direction: 'received', who: 'Ravi')]);
      await tester.pumpWidget(sheetApp(s, RepaymentSheet(loan: Loan.fromJson(loanDoc(direction: 'received', who: 'Ravi')))));
      await tester.pumpAndSettle();
      expect(find.text('Repayment to Ravi'), findsOneWidget);
      expect(find.textContaining('Paid in full'), findsOneWidget);
      expect(find.text('Paid on'), findsOneWidget);
    });
  });

  group('detail sheet', () {
    Map<String, List<Map<String, Object?>>> history() => {
      'l1': [
        {'_id': 'r2', 'amount': 800000, 'date': iso(-10), 'note': null},
        {'_id': 'r1', 'amount': 1000000, 'date': iso(-30), 'note': 'First instalment'},
      ],
    };

    testWidgets('shows how much is repaid, what is left and the payments', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeLoansServer([loanDoc(due: 20)], repayments: history());
      await tester.pumpWidget(sheetApp(s, const LoanDetailSheet(loanId: 'l1')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pumpAndSettle();
      expect(find.text('Asha Menon'), findsWidgets);
      expect(find.text('36%'), findsOneWidget);
      expect(find.text('₹32,000.00'), findsOneWidget);
      expect(find.text('First instalment'), findsOneWidget);
      expect(find.text('₹8,000.00'), findsOneWidget);
      expect(find.text('Add repayment received'), findsOneWidget);
    });

    testWidgets('a loan with no payments says so', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(sheetApp(s, const LoanDetailSheet(loanId: 'l1')));
      await tester.pumpAndSettle();
      expect(find.text('Nothing received yet.'), findsOneWidget);
    });

    testWidgets('marking settled and reopening change the loan', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(sheetApp(s, const LoanDetailSheet(loanId: 'l1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as settled'));
      await tester.pumpAndSettle();
      expect(s.calls.last.body, {'isSettled': true});
      expect(find.text('Reopen this loan'), findsOneWidget);
      expect(find.text('Add repayment received'), findsNothing, reason: 'nothing left to repay');
      await tester.tap(find.text('Reopen this loan'));
      await tester.pumpAndSettle();
      expect(s.calls.last.body, {'isSettled': false});
    });

    testWidgets('deleting asks first, then removes the loan', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Menon'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete loan'));
      await tester.tap(find.text('Delete loan'));
      await tester.pumpAndSettle();
      expect(find.text('Delete the loan with Asha Menon?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Delete loan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(s.loans, isEmpty);
      expect(find.text('Loan deleted'), findsOneWidget);
      expect(find.text('No loans yet'), findsOneWidget);
    });

    testWidgets('the Add repayment button opens the repayment sheet', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeLoansServer([loanDoc()]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Menon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add repayment received'));
      await tester.pumpAndSettle();
      expect(find.text('Repayment from Asha Menon'), findsOneWidget);
    });
  });

  group('text size and themes', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the screen and every sheet fit in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 900));
          final s = FakeLoansServer(
            [
              loanDoc(due: 20, note: 'A rather long note about this loan that goes on'),
              loanDoc(id: 'l2', direction: 'received', who: 'Ravi Kumar with a very long name indeed', principal: 120000000, remaining: 120000000, due: -4),
              loanDoc(id: 'l3', who: 'Old friend', remaining: 0, settled: true),
            ],
            repayments: {
              'l1': [
                {'_id': 'r1', 'amount': 1000000, 'date': iso(-30), 'note': 'First instalment with a long description'},
              ],
            },
          );
          await tester.pumpWidget(app(s, brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'list');
          for (final sheet in <Widget>[
            const LoanFormSheet(),
            LoanFormSheet(loan: Loan.fromJson(loanDoc(due: 20, rate: 8.5))),
            RepaymentSheet(loan: Loan.fromJson(loanDoc())),
            const LoanDetailSheet(loanId: 'l1'),
          ]) {
            await tester.pumpWidget(sheetApp(s, sheet, brightness: b, scale: scale));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: sheet.runtimeType.toString());
          }
        });
      }
    }

    testWidgets('animations off still shows everything at once', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeLoansServer([loanDoc()]), noAnimations: true));
      await tester.pump();
      await tester.pump();
      expect(find.text('Asha Menon'), findsOneWidget);
    });
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

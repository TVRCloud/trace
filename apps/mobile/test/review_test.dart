import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/review/capture_resolve_sheet.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/review/txn_review_sheet.dart';
import 'package:trace_money/shared/sheets.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Records every Review call instead of sending it.
class _Api extends ReviewApi {
  _Api() : super(auth: _NoAuth());
  final calls = <String>[];
  final bodies = <Map<String, Object?>>[];

  /// Thrown by [resolveCapture] when set (a server refusal).
  Object? resolveError;

  @override
  Future<void> confirm(
    String transactionId, {
    bool remember = false,
    String? idempotencyKey,
  }) async {
    calls.add('confirm:$transactionId');
    bodies.add({'remember': remember});
  }

  @override
  Future<void> correct(
    String transactionId,
    Map<String, Object?> changes, {
    String? idempotencyKey,
  }) async {
    calls.add('correct:$transactionId');
    bodies.add(changes);
  }

  @override
  Future<void> removeCaptured(
    String transactionId, {
    String? idempotencyKey,
  }) async => calls.add('remove:$transactionId');

  @override
  Future<void> unconfirm(String transactionId, {String? idempotencyKey}) async => calls.add('unconfirm:$transactionId');

  @override
  Future<void> restoreCaptured(
    String transactionId, {
    String? idempotencyKey,
  }) async => calls.add('restore:$transactionId');

  @override
  Future<String?> resolveCapture(
    String captureId, {
    required String transactionId,
    required String accountId,
    String? categoryId,
    String? toAccountId,
    required String type,
    required int amount,
    String? payee,
    bool rememberDigits = true,
    String? idempotencyKey,
  }) async {
    calls.add('resolve:$captureId');
    if (resolveError != null) throw resolveError!;
    bodies.add({
      'accountId': accountId,
      'categoryId': ?categoryId,
      'toAccountId': ?toAccountId,
      'type': type,
      'amount': amount,
      'payee': payee,
      'rememberDigits': rememberDigits,
    });
    return transactionId;
  }

  @override
  Future<void> discardCapture(
    String captureId, {
    String? idempotencyKey,
  }) async => calls.add('discard:$captureId');
}

final _inbox = Inbox.fromJson(inboxJson());

/// Opens [sheet] from a button and returns what it pops with.
Future<ValueGetter<Object?>> _open(
  WidgetTester tester,
  _Api api,
  Widget Function() sheet, {
  FakeNative? native,
}) async {
  usePhone(tester, logical: const Size(400, 2200));
  Object? result;
  await tester.pumpWidget(
    harness(
      screen: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async => result = await showAppSheet<Object>(
                context,
                builder: (_) => sheet(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      brightness: Brightness.light,
      native: native ?? FakeNative(),
      extra: [reviewApiProvider.overrideWithValue(api)],
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  group('captured payment sheet', () {
    testWidgets('Looks right confirms it, with no rule', (tester) async {
      final api = _Api();
      final result = await _open(
        tester,
        api,
        () => TxnReviewSheet(item: _inbox.needsReview[1]),
      );
      await tester.tap(find.text('Looks right'));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txS']);
      expect(api.bodies.single, {'remember': false});
      expect(result(), ReviewSheetResult.confirmed);
    });

    testWidgets('fixing the amount edits the transaction, then confirms it', (
      tester,
    ) async {
      final api = _Api();
      final result = await _open(
        tester,
        api,
        () => TxnReviewSheet(item: _inbox.needsReview[1]),
      );
      await tester.tap(find.byKey(const Key('amountDisplay')));
      await tester.pumpAndSettle();
      for (final k in ['<', '<', '<', '4', '5', '0']) {
        await tester.tap(find.byKey(ValueKey('keypad-$k')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save and confirm'));
      await tester.pumpAndSettle();
      expect(api.calls, [
        'correct:txS',
        'confirm:txS',
      ], reason: 'an edit alone does not confirm');
      expect(api.bodies.first, {
        'amount': 45000,
      }, reason: 'only what changed, in paise');
      expect(result(), ReviewSheetResult.corrected);
    });

    testWidgets(
      'a change of merchant offers "Always do this" and confirms with remember',
      (tester) async {
        final api = _Api();
        await _open(
          tester,
          api,
          () => TxnReviewSheet(item: _inbox.needsReview[1]),
        );
        expect(
          find.textContaining('Always do this'),
          findsNothing,
          reason: 'offered only after a fix',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Swiggy'),
          'Swiggy Instamart',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Always do this for Swiggy Instamart'),
          findsOneWidget,
        );
        await tester.tap(find.byType(Switch));
        await tester.pump();
        await tester.tap(find.text('Save and confirm'));
        await tester.pumpAndSettle();
        expect(api.calls, ['correct:txS', 'confirm:txS']);
        expect(api.bodies.first, {'payee': 'Swiggy Instamart'});
        expect(api.bodies.last, {'remember': true});
      },
    );

    testWidgets('Not mine asks first, then deletes the transaction', (
      tester,
    ) async {
      final api = _Api();
      final result = await _open(
        tester,
        api,
        () => TxnReviewSheet(item: _inbox.needsReview[1]),
      );
      await tester.tap(find.text('Not mine'));
      await tester.pumpAndSettle();
      expect(findDialog, findsOneWidget);
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Remove')),
      );
      await tester.pumpAndSettle();
      expect(api.calls, ['remove:txS']);
      expect(result(), ReviewSheetResult.voided);
    });
  });

  group('Needs an account sheet', () {
    InboxCapture withAccount() => InboxCapture.fromJson(
      captureJson(id: 'qa', accountId: 'acc1', reason: 'low_confidence'),
    );

    testWidgets('names the reason and offers to match the digits next time', (
      tester,
    ) async {
      await _open(
        tester,
        _Api(),
        () => CaptureResolveSheet(capture: _inbox.couldntMatch[0]),
      );
      expect(find.text('No account matches these digits'), findsOneWidget);
      expect(find.text('Match this account next time'), findsOneWidget);
      expect(find.textContaining('…9876'), findsOneWidget);
    });

    testWidgets(
      'Add stays off until an account, an amount and a category are set',
      (tester) async {
        await _open(
          tester,
          _Api(),
          () => CaptureResolveSheet(capture: _inbox.couldntMatch[0]),
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Add as transaction'),
              )
              .onPressed,
          isNull,
        );
        expect(find.text('Choose an account to add it.'), findsOneWidget);
      },
    );

    testWidgets(
      'adds the transaction with the chosen category, and the message\'s own account and amount',
      (tester) async {
        final api = _Api();
        final result = await _open(
          tester,
          api,
          () => CaptureResolveSheet(capture: withAccount()),
        );
        expect(find.text('Pick a category to add it.'), findsOneWidget);
        await tester.tap(find.text('Category'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Groceries'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, 'Add as transaction'),
        );
        await tester.pumpAndSettle();
        expect(api.calls, ['resolve:qa']);
        expect(api.bodies.single, {
          'accountId': 'acc1',
          'categoryId': 'cat-groceries',
          'type': 'expense',
          'amount': 25000,
          'payee': 'swiggy',
          'rememberDigits': true,
        });
        expect(result(), ResolveSheetResult.created);
      },
    );

    testWidgets(
      'a message in another currency leaves the amount for the person to type',
      (tester) async {
        final api = _Api();
        final cap = InboxCapture.fromJson({
          ...captureJson(id: 'qf', accountId: 'acc1'),
          'currency': 'USD',
        });
        await _open(tester, api, () => CaptureResolveSheet(capture: cap));
        expect(find.textContaining('in USD'), findsOneWidget);
        expect(find.text('Enter the amount to add it.'), findsOneWidget);
      },
    );

    group('Paid my card bill', () {
      InboxCapture bill({String? suggested = 'acc2', String? accountId}) => InboxCapture.fromJson({
        ...captureJson(id: 'qb', reason: 'card_payment', merchant: null, accountId: accountId),
        'amount': 420000,
        'suggestedToAccountId': suggested,
      });

      test('suggestedToAccountId is optional on a capture', () {
        expect(bill().suggestedToAccountId, 'acc2');
        expect(InboxCapture.fromJson(captureJson(id: 'x')).suggestedToAccountId, isNull);
      });

      testWidgets('is on for a card bill message, with the suggested card picked and the bank to choose', (tester) async {
        final api = _Api();
        final result = await _open(tester, api, () => CaptureResolveSheet(capture: bill()));
        final on = tester.widget<Switch>(find.descendant(of: find.byKey(const Key('paidCardBill')), matching: find.byType(Switch)));
        expect(on.value, isTrue);
        expect(find.text('Category'), findsNothing, reason: 'a transfer has no category');
        expect(find.descendant(of: find.byKey(const Key('billTo')), matching: find.text('ICICI Credit Card')), findsOneWidget);
        expect(find.text('Choose the account you paid from.'), findsOneWidget);
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add card payment')).onPressed, isNull);

        // The bank comes from the shared account picker, which offers no cards.
        await tester.tap(find.byKey(const Key('billFrom')));
        await tester.pumpAndSettle();
        expect(find.text('Paid from'), findsWidgets);
        await tester.tap(find.text('HDFC Savings').last);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Add card payment'));
        await tester.pumpAndSettle();
        expect(api.calls, ['resolve:qb']);
        expect(api.bodies.single, {
          'accountId': 'acc1',
          'toAccountId': 'acc2',
          'type': 'transfer',
          'amount': 420000,
          'payee': '',
          'rememberDigits': true,
        });
        expect(result(), ResolveSheetResult.created);
      });

      testWidgets('with no suggested card, the card starts unpicked and must be picked', (tester) async {
        final api = _Api();
        await _open(tester, api, () => CaptureResolveSheet(capture: bill(suggested: null, accountId: 'acc1')));
        expect(find.descendant(of: find.byKey(const Key('billTo')), matching: find.text('Choose')), findsOneWidget);
        expect(find.text('Choose the card you paid.'), findsOneWidget);
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add card payment')).onPressed, isNull);

        // The card list offers cards only.
        await tester.tap(find.byKey(const Key('billTo')));
        await tester.pumpAndSettle();
        expect(find.text('HDFC Savings'), findsOneWidget, reason: 'only the Paid from row behind the picker');
        await tester.tap(find.text('ICICI Credit Card').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Add card payment'));
        await tester.pumpAndSettle();
        expect(api.bodies.single['toAccountId'], 'acc2');
        expect(api.bodies.single['rememberDigits'], isTrue, reason: 'on the card the person picked');
      });

      testWidgets('a 409 with the transfer it is already linked to closes the sheet as moved, not as added', (tester) async {
        final api = _Api()
          ..resolveError = const ApiException(
            code: 'CONFLICT',
            message: 'x',
            status: 409,
            details: {'current': {'id': 'earlier', 'type': 'transfer'}},
          );
        final result = await _open(tester, api, () => CaptureResolveSheet(capture: bill(accountId: 'acc1')));
        await tester.tap(find.widgetWithText(FilledButton, 'Add card payment'));
        await tester.pumpAndSettle();
        expect(result(), ResolveSheetResult.moved);
      });

      testWidgets('a 400 is shown at the field it names', (tester) async {
        final api = _Api()
          ..resolveError = const ApiException(
            code: 'VALIDATION',
            message: 'Check the fields.',
            status: 400,
            details: {
              'issues': [
                {'path': ['toAccountId'], 'message': 'Pick a card other than the account it was paid from.'},
              ],
            },
          );
        await _open(tester, api, () => CaptureResolveSheet(capture: bill(accountId: 'acc1')));
        await tester.tap(find.widgetWithText(FilledButton, 'Add card payment'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('issue-toAccountId')), findsOneWidget);
        expect(find.text('Pick a card other than the account it was paid from.'), findsOneWidget);
        expect(find.text('Check the highlighted fields.'), findsOneWidget);
      });

      testWidgets('turned off, it is an ordinary transaction again', (tester) async {
        await _open(tester, _Api(), () => CaptureResolveSheet(capture: bill(accountId: 'acc1')));
        await tester.tap(find.text('Paid my card bill'));
        await tester.pumpAndSettle();
        expect(find.text('Category'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Add as transaction'), findsOneWidget);
      });

      for (final (b, scale) in [(Brightness.light, 1.0), (Brightness.dark, 1.0), (Brightness.light, 2.0), (Brightness.dark, 2.0)]) {
        testWidgets('lays out in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(400, 2200));
          await tester.pumpWidget(
            harness(
              screen: Scaffold(body: CaptureResolveSheet(capture: bill(accountId: 'acc1'))),
              brightness: b,
              textScale: scale,
              extra: [reviewApiProvider.overrideWithValue(_Api())],
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Paid my card bill'), findsOneWidget);
        });
      }
    });

    testWidgets('Not a payment discards the message after asking', (
      tester,
    ) async {
      final api = _Api();
      final result = await _open(
        tester,
        api,
        () => CaptureResolveSheet(capture: _inbox.couldntMatch[2]),
      );
      await tester.tap(find.text('Not a payment'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Discard')),
      );
      await tester.pumpAndSettle();
      expect(api.calls, ['discard:q3']);
      expect(result(), ResolveSheetResult.discarded);
    });

    testWidgets('shows the message from this phone, and wipes it once discarded', (
      tester,
    ) async {
      final native = FakeNative()
        ..messages['q3'] = 'Dear customer, your statement is ready. Total due Rs 4,200';
      await _open(
        tester,
        _Api(),
        () => CaptureResolveSheet(capture: _inbox.couldntMatch[2]),
        native: native,
      );
      expect(find.text('The message'), findsOneWidget);
      expect(find.textContaining('your statement is ready'), findsOneWidget);
      expect(find.textContaining('never uploaded'), findsOneWidget);

      await tester.tap(find.text('Not a payment'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Discard')),
      );
      await tester.pumpAndSettle();
      expect(native.calls, contains('forget:q3'));
      expect(native.messages.containsKey('q3'), isFalse);
    });

    testWidgets('says so when the message is no longer on this phone', (
      tester,
    ) async {
      await _open(
        tester,
        _Api(),
        () => CaptureResolveSheet(capture: _inbox.couldntMatch[2]),
      );
      expect(find.textContaining('not on this phone any more'), findsOneWidget);
    });
  });

  group('Review screen', () {
    testWidgets(
      'lists the payments with their account and the messages with their reason',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          harness(screen: const ReviewScreen(), brightness: Brightness.light),
        );
        await tester.pumpAndSettle();
        expect(find.text('Swiggy'), findsNWidgets(2));
        expect(find.textContaining('HDFC Savings'), findsWidgets);
        await tester.tap(find.textContaining('Needs an account'));
        await tester.pumpAndSettle();
        expect(find.text('No account matches these digits'), findsOneWidget);
        expect(find.text('Not sure this was read right'), findsOneWidget);
        expect(
          find.text('A card bill payment: check which card'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Confirm all confirms every waiting payment at once, and Undo unconfirms each',
      (tester) async {
        usePhone(tester);
        final api = _Api();
        final native = FakeNative()
          ..messages['cap-txN'] = 'Rs 250 debited'
          ..messages['cap-txS'] = 'Rs 250 debited again';
        await tester.pumpWidget(
          harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            native: native,
            extra: [reviewApiProvider.overrideWithValue(api)],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm all'));
        await tester.pumpAndSettle();
        expect(api.calls.toSet(), {'confirm:txN', 'confirm:txS'}, reason: 'sent at once, no waiting');
        expect(find.text('Confirmed 2 payments'), findsOneWidget);
        expect(native.messages, hasLength(2), reason: 'kept until the snackbar closes without Undo');
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(api.calls.where((c) => c.startsWith('unconfirm:')).toSet(), {'unconfirm:txN', 'unconfirm:txS'});
        expect(find.text('Swiggy'), findsNWidgets(2), reason: 'the rows are back');
        expect(native.messages, hasLength(2), reason: 'an Undo leaves the messages on the phone');
      },
    );

    testWidgets('the kept messages are wiped when the snackbar closes without Undo', (tester) async {
      usePhone(tester);
      final native = FakeNative()
        ..messages['cap-txN'] = 'Rs 250 debited'
        ..messages['cap-txS'] = 'Rs 250 debited again';
      await tester.pumpWidget(
        harness(
          screen: const ReviewScreen(),
          brightness: Brightness.light,
          native: native,
          extra: [reviewApiProvider.overrideWithValue(_Api())],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm all'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(native.calls.where((c) => c.startsWith('forget:')).toSet(), {'forget:cap-txN', 'forget:cap-txS'});
      expect(native.messages, isEmpty);
    });

    testWidgets('with accessible navigation on, Undo stays up with no timeout (H10)', (tester) async {
      usePhone(tester);
      final api = _Api();
      final native = FakeNative()
        ..messages['cap-txN'] = 'Rs 250 debited'
        ..messages['cap-txS'] = 'Rs 250 debited again';
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 800), accessibleNavigation: true),
          child: harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            native: native,
            extra: [reviewApiProvider.overrideWithValue(api)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm all'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(find.text('Undo'), findsOneWidget, reason: 'no timeout under TalkBack');
      expect(api.calls.where((c) => c.startsWith('confirm:')), hasLength(2));
    });

    testWidgets('leaving and reopening Review after Confirm all sends nothing more', (tester) async {
      usePhone(tester);
      final api = _Api();
      final native = FakeNative()
        ..messages['cap-txN'] = 'Rs 250 debited'
        ..messages['cap-txS'] = 'Rs 250 debited again';
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 800), accessibleNavigation: true),
          child: harness(
            screen: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen())),
                  child: const Text('Open review'),
                ),
              ),
            ),
            brightness: Brightness.light,
            native: native,
            extra: [reviewApiProvider.overrideWithValue(api)],
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('Open review'));
        await tester.pumpAndSettle();
      }

      await open();
      await tester.tap(find.text('Confirm all'));
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('confirm:')), hasLength(2), reason: 'sent at once');
      Navigator.of(tester.element(find.byType(ReviewScreen))).pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('confirm:')).length, 2, reason: 'both rows sent once');
      final sent = api.calls.length;
      await open();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(api.calls.length, sent, reason: 'reopening does not send again');
    });
  });
}

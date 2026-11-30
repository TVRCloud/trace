import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
  Future<void> restoreCaptured(
    String transactionId, {
    String? idempotencyKey,
  }) async => calls.add('restore:$transactionId');

  @override
  Future<String?> resolveCapture(
    String captureId, {
    required String transactionId,
    required String accountId,
    required String categoryId,
    required String type,
    required int amount,
    String? payee,
    bool rememberDigits = true,
    String? idempotencyKey,
  }) async {
    calls.add('resolve:$captureId');
    bodies.add({
      'accountId': accountId,
      'categoryId': categoryId,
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

  group("Couldn't match sheet", () {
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
        await tester.tap(find.textContaining("Couldn't match"));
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
      'Confirm all confirms every waiting payment after the Undo window',
      (tester) async {
        usePhone(tester);
        final api = _Api();
        await tester.pumpWidget(
          harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            extra: [reviewApiProvider.overrideWithValue(api)],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm all'));
        await tester.pumpAndSettle();
        expect(
          api.calls,
          isEmpty,
          reason: 'nothing is sent while Undo is open',
        );
        await tester.pump(reviewUndoWindow + const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(api.calls.toSet(), {'confirm:txN', 'confirm:txS'});
      },
    );
  });
}

// Review keeps confirm and remove app-wide (audit D1), and the Other senders to read and Bank apps screens save at once
// (audit D15).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/review_pending.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/settings/bank_apps_screen.dart';
import 'package:trace_money/features/settings/sender_allowlist_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/skeleton.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

class _Api extends ReviewApi {
  _Api() : super(auth: _NoAuth());
  final calls = <String>[];
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async {
    if (failConfirm.contains(transactionId)) {
      throw const ApiException(code: 'VALIDATION_ERROR', message: 'no', status: 400);
    }
    calls.add('confirm:$transactionId');
  }

  /// Ids whose confirm is refused.
  final failConfirm = <String>{};
  @override
  Future<void> removeCaptured(String transactionId, {String? idempotencyKey}) async =>
      calls.add('remove:$transactionId');
  @override
  Future<void> unconfirm(String transactionId, {String? idempotencyKey}) async {
    if (undoError != null) throw undoError!;
    calls.add('unconfirm:$transactionId');
  }

  @override
  Future<void> restoreCaptured(String transactionId, {String? idempotencyKey}) async =>
      calls.add('restore:$transactionId');

  /// Thrown by [unconfirm] when set.
  Object? undoError;
}

class _FailNative extends FakeNative {
  @override
  Future<void> setBankApps(List<String> packageNames) async => throw StateError('no');
  @override
  Future<void> setSenderAllowlist(List<String> senders) async => throw StateError('no');
}

/// Holds every save until [gate] completes, then fails the first one when [failFirst].
class _GatedNative extends FakeNative {
  _GatedNative(this.gate, {this.failFirst = false});
  final Completer<void> gate;
  final bool failFirst;
  int allowlistCalls = 0;
  @override
  Future<void> setSenderAllowlist(List<String> senders) async {
    final n = ++allowlistCalls;
    await gate.future;
    if (failFirst && n == 1) throw StateError('no');
    allowlist = senders;
  }

  @override
  Future<void> setBankApps(List<String> packageNames) async {
    await gate.future;
    banks = packageNames;
  }
}

/// Gates the first confirm so a test can act while it is on its way.
class _SlowApi extends _Api {
  _SlowApi(this.gate);
  final Completer<void> gate;
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async {
    if (calls.isEmpty) await gate.future;
    calls.add('confirm:$transactionId');
  }
}

/// The first confirm waits on [gate] and then fails; every other call works.
class _FailLateApi extends _Api {
  _FailLateApi(this.gate);
  final Completer<void> gate;
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async {
    if (transactionId == 'txN') {
      await gate.future;
      throw const ApiException(code: 'VALIDATION_ERROR', message: 'no', status: 400);
    }
    calls.add('confirm:$transactionId');
  }
}

/// A host page with a button that opens Review over it, so a test can leave and come back.
Widget _host({List<Override> extra = const [], bool defaultInbox = true, FakeNative? native}) => harness(
  native: native,
  brightness: Brightness.light,
  defaultInbox: defaultInbox,
  extra: extra,
  screen: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen())),
        child: const Text('open review'),
      ),
    ),
  ),
);

Future<void> _openReview(WidgetTester tester) async {
  await tester.tap(find.text('open review'));
  await tester.pumpAndSettle();
}

Future<void> _leave(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(ReviewScreen))).pop();
  await tester.pumpAndSettle();
}

void main() {
  group('Review confirm and remove commit at once and outlive the screen', () {
    testWidgets('confirm is sent at once; leave and return: the row stays hidden, nothing more is sent', (
      tester,
    ) async {
      usePhone(tester);
      final api = _Api();
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      expect(find.text('Swiggy'), findsNWidgets(2));
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txN'], reason: 'sent at once, no waiting');
      expect(find.text('Confirmed Swiggy'), findsOneWidget);
      await _leave(tester);
      await _openReview(tester);
      // The stand-in inbox still lists the row (a stale reply); it stays hidden.
      expect(find.text('Swiggy'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txN']);
    });

    testWidgets('a second action on an id that is sending or sent is ignored', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final api = _SlowApi(gate);
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      final item = Inbox.fromJson(inboxJson()).needsReview.first;
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      final notifier = container.read(reviewPendingProvider.notifier);
      expect(notifier.claim([item], ReviewAct.remove), isEmpty, reason: 'sending: ignored');
      gate.complete();
      await tester.pumpAndSettle();
      expect(notifier.claim([item], ReviewAct.remove), isEmpty, reason: 'sent and still listed: ignored');
      expect(api.calls, ['confirm:${item.id}']);
    });

    testWidgets('a failed send brings the row back, says so, offers no Undo and refreshes everything', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(ReviewApi(auth: _NoAuth()))]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      final dispatcher = container.read(realtimeDispatcherProvider);
      final before = dispatcher.seen[Resource.transactions] ?? 0;
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      await _leave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't confirm 1 payment"), findsOneWidget, reason: 'told even after leaving');
      expect(find.text('Undo'), findsNothing, reason: 'a failed send has nothing to undo');
      expect(dispatcher.seen[Resource.transactions], greaterThan(before));
      expect(container.read(reviewPendingProvider), isEmpty, reason: 'the id is released');
      await _openReview(tester);
      expect(find.text('Swiggy'), findsNWidgets(2));
    });

    testWidgets('Undo calls unconfirm and the row comes back', (tester) async {
      usePhone(tester);
      final api = _Api();
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txN', 'unconfirm:txN']);
      expect(find.text('Swiggy'), findsNWidgets(2));
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      expect(container.read(reviewPendingProvider), isEmpty);
    });

    testWidgets('Confirm all with one refused: the message names both and Undo reverses the one that went through', (
      tester,
    ) async {
      usePhone(tester);
      final api = _Api()..failConfirm.add('txS');
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      await tester.tap(find.text('Confirm all'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Confirmed 1, couldn't confirm 1."), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txN', 'unconfirm:txN']);
      expect(find.text('Swiggy'), findsNWidgets(2));
    });

    testWidgets('a failure of one batch does not close another batch\'s Undo bar', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final api = _FailLateApi(gate);
      final native = FakeNative()..messages['cap-txS'] = 'Rs 250 debited again';
      await tester.pumpWidget(_host(native: native, extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget, reason: 'the second batch\'s bar');
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Undo'), findsOneWidget, reason: 'the first batch failing leaves it up');
      expect(find.textContaining("Couldn't confirm"), findsNothing, reason: 'queued behind it');
      expect(native.messages, isNotEmpty, reason: 'its kept message is not wiped');
    });

    testWidgets('Undo of a remove calls restore and the row comes back', (tester) async {
      usePhone(tester);
      final api = _Api();
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      await tester.drag(find.byType(Dismissible).first, const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Removed Swiggy'), findsOneWidget);
      expect(api.calls, ['remove:txN']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(api.calls, ['remove:txN', 'restore:txN']);
      expect(find.text('Swiggy'), findsNWidgets(2));
    });

    testWidgets('a failed Undo says so and the row stays hidden (the server still has it confirmed)', (tester) async {
      usePhone(tester);
      final api = _Api()..undoError = const ApiException(code: 'NOT_FOUND', message: 'nope', status: 404);
      final native = FakeNative()..messages['cap-txN'] = 'Rs 250 debited';
      await tester.pumpWidget(_host(native: native, extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      final dispatcher = container.read(realtimeDispatcherProvider);
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(native.messages, isNotEmpty, reason: 'kept while Undo is possible');
      final before = dispatcher.seen[Resource.transactions] ?? 0;
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(native.messages, isEmpty, reason: 'the row stays confirmed: its message is wiped');
      expect(dispatcher.seen[Resource.transactions], greaterThan(before), reason: 'lists read again after a failed Undo');
      expect(find.textContaining("Couldn't undo."), findsOneWidget);
      expect(find.textContaining('needs an update'), findsOneWidget);
      expect(find.text('Swiggy'), findsOneWidget, reason: 'still hidden');
    });

    testWidgets('Undo tapped while the confirm is in flight waits for it, then unconfirms', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final api = _SlowApi(gate);
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(api.calls, isEmpty, reason: 'the confirm is still out; the undo waits');
      gate.complete();
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:txN', 'unconfirm:txN'], reason: 'in order, so server and screen end in step');
      expect(find.text('Swiggy'), findsNWidgets(2));
    });

    testWidgets('opening Review reads the inbox again and keeps the old list on screen', (tester) async {
      usePhone(tester);
      var loads = 0;
      final full = Inbox.fromJson(inboxJson());
      await tester.pumpWidget(
        _host(
          defaultInbox: false,
          extra: [
            reviewInboxProvider.overrideWith((ref) async {
              loads++;
              if (loads == 1) return full;
              await Future<void>.delayed(const Duration(seconds: 2));
              return full;
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await _openReview(tester);
      expect(loads, 1);
      await _leave(tester);
      await tester.tap(find.text('open review'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(loads, 2, reason: 'refetched on open');
      expect(find.byType(SkeletonRegion), findsNothing);
      expect(find.text('Swiggy'), findsNWidgets(2), reason: 'the previous list stays while it loads');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });

  group('Other senders to read and Bank apps save at once', () {
    testWidgets('removing a sender is saved before Done, and Done twice pops once', (tester) async {
      usePhone(tester);
      final native = FakeNative();
      await tester.pumpWidget(
        harness(screen: const SenderAllowlistScreen(), brightness: Brightness.light, native: native),
      );
      await tester.pumpAndSettle();
      expect(native.allowlist, contains('HDFCBK'));
      await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(native.allowlist, isNot(contains('HDFCBK')), reason: 'saved with the removal, not at Done');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(native.allowlist, contains('HDFCBK'), reason: 'Undo is saved too');
      await tester.tap(find.text('Done'));
      await tester.tap(find.text('Done'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('root'), findsOneWidget, reason: 'one pop only');
    });

    testWidgets('a failed sender save says so and shows what the phone has', (tester) async {
      usePhone(tester);
      final native = _FailNative();
      await tester.pumpWidget(
        harness(screen: const SenderAllowlistScreen(), brightness: Brightness.light, native: native),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the senders. Try again."), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'HDFCBK'), findsOneWidget);
    });

    testWidgets('ticking a bank app is saved at once; a failure puts the tick back', (tester) async {
      usePhone(tester);
      final native = FakeNative();
      await tester.pumpWidget(
        harness(screen: const BankAppsScreen(), brightness: Brightness.light, native: native),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('PhonePe'));
      await tester.pumpAndSettle();
      expect(native.banks, contains('com.phonepe.app'));
      await tester.tap(find.text('Done'));
      await tester.tap(find.text('Done'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('root'), findsOneWidget);

      final bad = _FailNative();
      await tester.pumpWidget(
        harness(screen: const BankAppsScreen(), brightness: Brightness.light, native: bad),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('PhonePe'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the bank apps. Try again."), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Done')).onPressed, isNotNull, reason: 'Done is not dead');
    });
  });

  group('Leaving, resetting and queued saves', () {
    testWidgets('an account reset drops what waits, and stops a running send before the next row', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final api = _SlowApi(gate);
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      final items = Inbox.fromJson(inboxJson()).needsReview;
      // Two rows in one batch: the first confirm is held, the account is reset, the second must never go out.
      await tester.tap(find.text('Confirm all'));
      await tester.pumpAndSettle();
      await _leave(tester);
      expect(container.read(reviewPendingProvider), hasLength(2));
      resetAccountData(container);
      gate.complete();
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:${items.first.id}'], reason: 'the second row of the old account is not sent');
      expect(container.read(reviewPendingProvider), isEmpty);
    });

    testWidgets('a reset forgets what was confirmed, and a late Undo does nothing', (tester) async {
      usePhone(tester);
      final api = _Api();
      await tester.pumpWidget(_host(extra: [reviewApiProvider.overrideWithValue(api)]));
      await tester.pumpAndSettle();
      await _openReview(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(ReviewScreen)));
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      resetAccountData(container);
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing, reason: 'the old account\'s Undo bar is closed');
      expect(api.calls, ['confirm:txN'], reason: 'the old account is not touched again');
      expect(container.read(reviewPendingProvider), isEmpty);
    });

    Widget pushHost(Widget screen, FakeNative native) => harness(
      brightness: Brightness.light,
      native: native,
      screen: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
            child: const Text('open'),
          ),
        ),
      ),
    );

    testWidgets('leaving while saves are queued: both land, no error', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final native = _GatedNative(gate);
      await tester.pumpWidget(pushHost(const SenderAllowlistScreen(), native));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final sw = find.descendant(of: find.widgetWithText(ListRow, 'Any bank-style sender'), matching: find.byType(Switch));
      await tester.tap(sw);
      await tester.pump();
      await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
      await tester.pump();
      Navigator.of(tester.element(find.byType(SenderAllowlistScreen))).pop();
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(native.allowlist, isEmpty);
      expect(native.genericSenders, isTrue);
    });

    testWidgets('bank apps: leaving while saves are queued, both land, no error', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final native = _GatedNative(gate);
      await tester.pumpWidget(pushHost(const BankAppsScreen(), native));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PhonePe'));
      await tester.pump();
      await tester.tap(find.text('WhatsApp'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(BankAppsScreen))).pop();
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(native.banks, containsAll(['com.phonepe.app', 'com.whatsapp']));
    });

    testWidgets('a failed sender save undoes only that change; later edits stay', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      final native = _GatedNative(gate, failFirst: true);
      await tester.pumpWidget(harness(screen: const SenderAllowlistScreen(), brightness: Brightness.light, native: native));
      await tester.pumpAndSettle();
      final sw = find.descendant(of: find.widgetWithText(ListRow, 'Any bank-style sender'), matching: find.byType(Switch));
      await tester.tap(sw);
      await tester.pump();
      await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(sw).value, isFalse, reason: 'the switch change that failed is undone');
      expect(find.widgetWithText(ListRow, 'HDFCBK'), findsNothing, reason: 'the later removal stays');
      expect(native.allowlist, isEmpty, reason: 'and it was saved');
      expect(find.text("Couldn't save the senders. Try again."), findsOneWidget);
    });
  });
}

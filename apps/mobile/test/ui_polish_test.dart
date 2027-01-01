import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/review/txn_review_sheet.dart';
import 'package:trace_money/features/settings/sender_allowlist_screen.dart';
import 'package:trace_money/features/settings/bank_messages_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/states.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Every request fails as "not connected".
class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Confirm succeeds at once.
class _OkApi extends ReviewApi {
  _OkApi() : super(auth: _NoAuth());
  @override
  Future<void> confirm(
    String transactionId, {
    bool remember = false,
    String? idempotencyKey,
  }) async {}
}

/// Records what is sent to remove a captured payment.
class _RecordingApi extends ReviewApi {
  _RecordingApi(this.sent) : super(auth: _NoAuth());
  final List<String> sent;
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async {
    sent.add('confirm:$transactionId');
  }

  @override
  Future<void> unconfirm(String transactionId, {String? idempotencyKey}) async {
    sent.add('unconfirm:$transactionId');
  }

  @override
  Future<void> restoreCaptured(String transactionId, {String? idempotencyKey}) async {
    sent.add('restore:$transactionId');
  }

  @override
  Future<void> removeCaptured(
    String transactionId, {
    String? idempotencyKey,
  }) async {
    sent.add('remove:$transactionId');
  }
}

void main() {
  group('Settings', () {
    testWidgets(
      'a channel that is on but not allowed says Needs permission, and the row opens the rationale',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1600));
        await tester.pumpWidget(
          harness(
            screen: const BankMessagesScreen(),
            brightness: Brightness.light,
            native: FakeNative(smsEnabled: true, smsGranted: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Capture needs permission'), findsOneWidget);
        final row = find.widgetWithText(ListRow, 'Bank SMS');
        expect(
          find.descendant(of: row, matching: find.text('Needs permission')),
          findsOneWidget,
        );
        expect(tester.widget<ListRow>(row).onTap, isNotNull);
      },
    );

    testWidgets('a healthy channel row is not tappable and shows no warning', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(
          screen: const BankMessagesScreen(),
          brightness: Brightness.light,
          native: FakeNative(smsEnabled: true, smsGranted: true),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.widgetWithText(ListRow, 'Bank SMS');
      expect(tester.widget<ListRow>(row).onTap, isNull);
      expect(find.text('Needs permission'), findsNothing);
      expect(find.text('Capture on · all sent'), findsOneWidget);
    });

    testWidgets('Disconnect asks first and Cancel keeps the key', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative();
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: native,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(ListRow, 'Sign out'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(ListRow, 'Sign out'));
      await tester.pumpAndSettle();
      expect(findDialog, findsOneWidget);
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      expect(native.calls, isNot(contains('clearCredentials')));
    });

    testWidgets('Disconnect clears the key and the saved search history', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative();
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: native,
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      container.read(searchHistoryProvider.notifier).add('coffee');
      await tester.scrollUntilVisible(
        find.widgetWithText(ListRow, 'Sign out'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(ListRow, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('deleted from the phone'), findsOneWidget);
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Sign out')),
      );
      await tester.pumpAndSettle();
      expect(native.calls, contains('clearCredentials'));
      expect(container.read(searchHistoryProvider), isEmpty);
    });

    testWidgets('source rows show counts as values', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(screen: const BankMessagesScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.widgetWithText(ListRow, 'Bank apps'),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(ListRow, 'Other senders to read'),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('Other senders to read: swipe to remove, Undo puts it back', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        screen: const SenderAllowlistScreen(),
        brightness: Brightness.light,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HDFCBK'), findsOneWidget);
    await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListRow, 'HDFCBK'), findsNothing);
    expect(find.text('Removed HDFCBK'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListRow, 'HDFCBK'), findsOneWidget);
  });

  testWidgets(
    'Other senders to read: the any-sender switch is off by default and saved with Done',
    (tester) async {
      usePhone(tester);
      final native = FakeNative();
      await tester.pumpWidget(
        harness(
          screen: const SenderAllowlistScreen(),
          brightness: Brightness.light,
          native: native,
        ),
      );
      await tester.pumpAndSettle();
      final sw = find.descendant(
        of: find.widgetWithText(ListRow, 'Any bank-style sender'),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(sw).value, isFalse);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(native.genericSenders, isTrue);
    },
  );

  testWidgets('Other senders to read: with accessible navigation the Removed snackbar stays, and Done closes it', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(360, 800), accessibleNavigation: true),
        child: harness(screen: const SenderAllowlistScreen(), brightness: Brightness.light),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.text('HDFCBK'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 40));
    expect(find.text('Removed HDFCBK'), findsOneWidget, reason: 'no timeout under TalkBack');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Removed HDFCBK'), findsNothing, reason: 'Save closes the snackbar');
  });

  group('Review swipe to confirm', () {
    testWidgets('the row leaves at once and Undo brings it back', (
      tester,
    ) async {
      usePhone(tester);
      final sent = <String>[];
      await tester.pumpWidget(
        harness(
          screen: const ReviewScreen(),
          brightness: Brightness.light,
          extra: [reviewApiProvider.overrideWithValue(_RecordingApi(sent))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsNWidgets(2));
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('Confirmed Swiggy'), findsOneWidget);
      expect(sent, ['confirm:txN'], reason: 'sent at once');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(sent, ['confirm:txN', 'unconfirm:txN']);
      expect(find.text('Swiggy'), findsNWidgets(2));
    });

    testWidgets(
      'a confirmed row does not flash back or show skeletons while the inbox reloads',
      (tester) async {
        usePhone(tester);
        var loads = 0;
        final full = Inbox.fromJson(inboxJson());
        await tester.pumpWidget(
          harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            defaultInbox: false,
            extra: [
              reviewApiProvider.overrideWithValue(_OkApi()),
              reviewInboxProvider.overrideWith((ref) async {
                loads++;
                if (loads == 1) return full;
                // The reload is slow, and its first reply still lists the row
                // (read before the confirm landed).
                await Future<void>.delayed(const Duration(seconds: 2));
                return full;
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
        await tester.pumpAndSettle();
        expect(find.text('Swiggy'), findsOneWidget);
        // The confirm went out at once; the inbox reloads.
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(Skeleton), findsNothing);
        expect(find.text('Swiggy'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        // Even a reply that still lists the confirmed row must not show it.
        expect(find.text('Swiggy'), findsOneWidget);
      },
    );

    testWidgets(
      'a swiped tile is not clipped square, and the clipped Dismissible background is not used',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          harness(screen: const ReviewScreen(), brightness: Brightness.light),
        );
        await tester.pumpAndSettle();
        final g = await tester.startGesture(
          tester.getCenter(find.byType(Dismissible).first),
        );
        await g.moveBy(const Offset(80, 0));
        await g.moveBy(const Offset(80, 0));
        await tester.pump();
        final clips = tester.widgetList<ClipRect>(
          find.ancestor(
            of: find.byType(Dismissible).first,
            matching: find.byType(ClipRect),
          ),
        );
        expect(
          clips.where((c) => c.clipBehavior != Clip.none),
          isEmpty,
          reason: 'at rest no row ancestor may clip a sliding tile',
        );
        // Dismissible's own background is clipped to the strip the tile has
        // uncovered (square against the tile's round corner), so it is unused.
        expect(
          tester.widget<Dismissible>(find.byType(Dismissible).first).background,
          isNull,
        );
        await g.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'swiping left removes the row with Undo, and deletes the transaction at once',
      (tester) async {
        usePhone(tester);
        final sent = <String>[];
        await tester.pumpWidget(
          harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            extra: [reviewApiProvider.overrideWithValue(_RecordingApi(sent))],
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(Dismissible).first,
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('Swiggy'), findsOneWidget);
        expect(find.text('Removed Swiggy'), findsOneWidget);
        expect(sent, ['remove:txN'], reason: 'sent at once');
      },
    );

    testWidgets(
      'Undo is still there after 3 s, and restores the removed row on the server',
      (tester) async {
        usePhone(tester);
        final sent = <String>[];
        await tester.pumpWidget(
          harness(
            screen: const ReviewScreen(),
            brightness: Brightness.light,
            extra: [reviewApiProvider.overrideWithValue(_RecordingApi(sent))],
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(Dismissible).first,
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('Undo'), findsOneWidget);
        expect(sent, ['remove:txN']);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Swiggy'), findsNWidgets(2));
        expect(sent, ['remove:txN', 'restore:txN']);
      },
    );

    testWidgets('a short sideways drag does not confirm or remove', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: const ReviewScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      final row = find.byType(Dismissible).first;
      final width = tester.getSize(row).width;
      // Past the old 40% threshold (after touch slop) but short of the new one.
      for (final dx in [width * 0.52, -width * 0.52]) {
        await tester.drag(row, Offset(dx, 0));
        await tester.pumpAndSettle();
        expect(find.text('Swiggy'), findsNWidgets(2));
        expect(find.text('Undo'), findsNothing);
      }
    });

    testWidgets('if the server call fails the row comes back', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const ReviewScreen(),
          brightness: Brightness.light,
          extra: [
            reviewApiProvider.overrideWithValue(ReviewApi(auth: _NoAuth())),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Dismissible).first, const Offset(500, 0));
      await tester.pumpAndSettle();
      // The confirm went out at once, and it fails.
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsNWidgets(2));
      expect(find.textContaining("Couldn't confirm 1 payment"), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });
  });

  testWidgets('swiping away a sheet with edits asks to discard', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1000));
    final inbox = Inbox.fromJson(inboxJson());
    await tester.pumpWidget(
      harness(
        brightness: Brightness.light,
        screen: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  guardDiscard: true,
                  builder: (_) => TxnReviewSheet(item: inbox.needsReview[1]),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amountDisplay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('keypad-<')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(
      find.descendant(of: findDialog, matching: find.text('Discard')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review payment'), findsNothing);
  });

  group('ListRow', () {
    Widget row(double scale) => MaterialApp(
      theme: buildTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: const Scaffold(
          body: Column(
            children: [
              ListRow(
                key: Key('a'),
                leading: RowIcon(Icons.sms_rounded),
                title: 'Bank SMS',
                value: 'On',
              ),
              ListRow(
                key: Key('b'),
                leading: RowIcon(Icons.key_rounded),
                title: 'Key',
                value: '…a91f',
                chevron: true,
              ),
            ],
          ),
        ),
      ),
    );

    testWidgets('rows share one fixed height at normal text size', (
      tester,
    ) async {
      await tester.pumpWidget(row(1));
      expect(
        tester.getSize(find.byKey(const Key('a'))).height,
        ListRow.minHeight,
      );
      expect(
        tester.getSize(find.byKey(const Key('b'))).height,
        ListRow.minHeight,
      );
    });

    testWidgets('rows grow instead of clipping at 200% text', (tester) async {
      await tester.pumpWidget(row(2));
      expect(
        tester.getSize(find.byKey(const Key('a'))).height,
        greaterThan(ListRow.minHeight),
      );
      expect(tester.takeException(), isNull);
    });
  });
}

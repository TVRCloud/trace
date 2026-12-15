import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/models.dart' show TransactionPage;
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/kept_messages.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/settings/unmatched_messages_screen.dart';
import 'package:trace_money/shared/async_view.dart';
import 'package:trace_money/shared/error_text.dart';
import 'package:trace_money/shared/screen_error.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/widgets/states.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

const _offline = ApiException(code: 'NETWORK', message: '');
const _server = ApiException(code: 'INTERNAL_ERROR', message: '', status: 500, requestId: 'req-8f3a2c1d');

Widget _app(Widget child, {double textScale = 1, bool reduce = false}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale), disableAnimations: reduce),
    child: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

Widget _view(AsyncValue<String> v, {VoidCallback? retry}) => _app(
  AsyncView<String>(
    value: v,
    subject: 'your things',
    loading: const SkeletonRegion(child: SkeletonBox(height: 40)),
    onRetry: retry ?? () {},
    data: (s) => Text('data: $s'),
  ),
);

Future<TransactionPage> _page(List<Map<String, Object?>> items, {String? next}) async =>
    TransactionPage.fromJson({'items': items, 'nextCursor': next});

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Every confirm fails (the server is down).
class _FailingApi extends ReviewApi {
  _FailingApi() : super(auth: _NoAuth());
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async => throw _server;
}

void main() {
  group('errorText and causes', () {
    test('one helper for every screen, never a raw server string', () {
      expect(errorText(_offline), "Couldn't reach the server. Check your connection.");
      expect(
        errorText(const ApiException(code: 'WEIRD', message: 'stack: at foo()')),
        'Something went wrong. Try again.',
      );
      expect(errorText(StateError('x'), fallback: "Couldn't load this."), "Couldn't load this.");
      expect(errorCauseOf(_offline), ErrorCause.offline);
      expect(errorCauseOf(const ApiException(code: 'TIMEOUT', message: '')), ErrorCause.offline);
      expect(errorCauseOf(_server), ErrorCause.server);
      expect(errorCauseOf(const ApiException(code: 'NOT_FOUND', message: '', status: 404)), ErrorCause.notFound);
      expect(errorCauseOf(Exception('x')), ErrorCause.other);
      expect(errorReference(_server), 'req-8f3a2c1d');
      expect(staleText(_offline), "You're offline. Showing what was loaded.");
    });
  });

  group('ErrorState', () {
    testWidgets('offline: what failed, what to do, and Retry', (t) async {
      var retried = 0;
      await t.pumpWidget(_app(ErrorState(error: _offline, subject: 'your accounts', onRetry: () => retried++)));
      expect(find.text("Couldn't load your accounts"), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      await t.tap(find.text('Retry'));
      expect(retried, 1);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('server: says the data is safe and shows the reference with a copy button', (t) async {
      await t.pumpWidget(_app(ErrorState(error: _server, onRetry: () {})));
      expect(find.text('Something went wrong on our side'), findsOneWidget);
      expect(find.text('Your data is safe. Try again in a minute.'), findsOneWidget);
      expect(find.text('Reference req-8f3a2c1d'), findsOneWidget);
      expect(find.byTooltip('Copy reference'), findsOneWidget);
    });

    testWidgets('not found with a way out shows the way out, not Retry', (t) async {
      await t.pumpWidget(
        _app(
          ErrorState(
            error: const ApiException(code: 'NOT_FOUND', message: ''),
            onRetry: () {},
            action: OutlinedButton(onPressed: () {}, child: const Text('Back to cards')),
          ),
        ),
      );
      expect(find.text("This isn't here any more"), findsOneWidget);
      expect(find.text('Back to cards'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('is a live region and shows nothing without a session', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_app(ErrorState(error: _offline, onRetry: () {})));
      expect(find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)), findsWidgets);
      await t.pumpWidget(
        _app(
          ErrorState(
            error: const ApiException(code: 'NOT_CONNECTED', message: ''),
            onRetry: () {},
          ),
        ),
      );
      expect(find.text('Retry'), findsNothing);
      handle.dispose();
    });

    testWidgets('InlineError: the card form, with Retry', (t) async {
      var retried = 0;
      await t.pumpWidget(_app(InlineError(error: _offline, subject: 'your budgets', onRetry: () => retried++)));
      expect(find.text("Couldn't load your budgets"), findsOneWidget);
      await t.tap(find.text('Retry'));
      expect(retried, 1);
    });
  });

  group('Skeletons', () {
    testWidgets('a region is one "Loading" node with its bars hidden', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        _app(
          const SkeletonRegion(
            label: 'Loading accounts',
            child: Column(children: [SkeletonHero(), SkeletonListRow(count: 3)]),
          ),
          reduce: true,
        ),
      );
      expect(find.bySemanticsLabel('Loading accounts'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
      handle.dispose();
    });

    testWidgets('pulses in opacity, and holds still when animations are off', (t) async {
      await t.pumpWidget(_app(const SkeletonRegion(child: SkeletonBox(height: 20))));
      double opacity() => t
          .widget<FadeTransition>(find.descendant(of: find.byType(SkeletonRegion), matching: find.byType(FadeTransition)).first)
          .opacity
          .value;
      final a = opacity();
      await t.pump(const Duration(milliseconds: 600));
      expect(opacity(), isNot(a));
      await t.pumpWidget(_app(const SkeletonRegion(child: SkeletonBox(height: 20)), reduce: true));
      final b = opacity();
      await t.pump(const Duration(milliseconds: 600));
      expect(opacity(), b);
      expect(b, 1);
    });

    testWidgets('skeleton rows survive 200% text', (t) async {
      usePhone(t);
      await t.pumpWidget(_app(const SkeletonRegion(child: SkeletonListRow(count: 4)), textScale: 2, reduce: true));
      expect(t.takeException(), isNull);
    });
  });

  group('AsyncView', () {
    testWidgets('for 300 ms the skeleton is laid out but not visible, then it shows, held at least 500 ms', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_view(const AsyncLoading()));
      // Laid out (the region already has its height) but invisible and not in the semantics tree.
      expect(find.byType(SkeletonBox), findsOneWidget);
      expect(t.getSize(find.byType(SkeletonBox)).height, 40);
      expect(t.widget<Visibility>(find.byType(Visibility)).visible, isFalse);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
      handle.dispose();
      await t.pump(const Duration(milliseconds: 310));
      expect(find.byType(SkeletonBox), findsOneWidget);
      expect(find.byType(Visibility), findsNothing);
      // The answer lands 100 ms after the skeleton showed: the skeleton stays the rest of its 500 ms.
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(_view(const AsyncData('a')));
      expect(find.byType(SkeletonBox), findsOneWidget);
      await t.pump(const Duration(milliseconds: 450));
      expect(find.byType(SkeletonBox), findsNothing);
      expect(find.text('data: a'), findsOneWidget);
    });

    testWidgets('keepPrevious: a key change dims the last value until the new one lands', (t) async {
      Widget view(AsyncValue<String> v) => _app(
        AsyncView<String>(
          value: v,
          keepPrevious: true,
          subject: 'your things',
          loading: const SkeletonRegion(child: SkeletonBox(height: 40)),
          onRetry: () {},
          data: (s) => Text('data: $s'),
        ),
      );
      double opacity() => t.widget<Opacity>(find.ancestor(of: find.textContaining('data:'), matching: find.byType(Opacity))).opacity;
      final handle = t.ensureSemantics();
      // First load: no previous value, so the (invisible, then shown) skeleton.
      await t.pumpWidget(view(const AsyncLoading()));
      await t.pump(const Duration(milliseconds: 310));
      expect(find.byType(SkeletonBox), findsOneWidget);
      await t.pumpWidget(view(const AsyncData('a')));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('data: a'), findsOneWidget);
      expect(opacity(), 1);
      // New key, nothing loaded for it yet: the old value stays, dimmed, not tappable, hinted "Loading", no skeleton.
      await t.pumpWidget(view(const AsyncLoading()));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('data: a'), findsOneWidget);
      expect(opacity(), AsyncView.dimmedOpacity);
      expect(find.byType(SkeletonBox), findsNothing);
      expect(find.byWidgetPredicate((w) => w is IgnorePointer && w.ignoring), findsWidgets);
      expect(t.getSemantics(find.text('data: a')).hint, 'Loading');
      // The new value lands.
      await t.pumpWidget(view(const AsyncData('b')));
      expect(find.text('data: b'), findsOneWidget);
      expect(opacity(), 1);
      // An error on the next key shows the error state, not the old value; a retry does not bring the old value back.
      await t.pumpWidget(view(const AsyncError(_server, StackTrace.empty)));
      expect(find.text('data: b'), findsNothing);
      expect(find.byType(ErrorState), findsOneWidget);
      await t.pumpWidget(view(const AsyncLoading()));
      expect(find.text('data: b'), findsNothing);
      await t.pump(const Duration(seconds: 1));
      handle.dispose();
    });

    testWidgets('keepPrevious off: a key change shows the skeleton as before', (t) async {
      await t.pumpWidget(_view(const AsyncData('a')));
      await t.pumpWidget(_view(const AsyncLoading()));
      await t.pump(const Duration(milliseconds: 310));
      expect(find.text('data: a'), findsNothing);
      expect(find.byType(SkeletonBox), findsOneWidget);
    });

    testWidgets('a fast answer never shows a skeleton', (t) async {
      await t.pumpWidget(_view(const AsyncLoading()));
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(_view(const AsyncData('a')));
      expect(find.byType(SkeletonBox), findsNothing);
      expect(find.text('data: a'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('after 5 s it says the connection seems slow', (t) async {
      await t.pumpWidget(_view(const AsyncLoading()));
      await t.pump(const Duration(seconds: 4));
      expect(find.text('Still loading. Your connection seems slow.'), findsNothing);
      await t.pump(const Duration(seconds: 1, milliseconds: 10));
      expect(find.text('Still loading. Your connection seems slow.'), findsOneWidget);
    });

    testWidgets('value first: reloading keeps the data, a failed reload adds the stale line', (t) async {
      var fail = false;
      final gate = <Completer<String>>[];
      final source = FutureProvider<String>((ref) {
        if (fail) return Future<String>.error(_offline);
        final c = Completer<String>();
        gate.add(c);
        return c.future;
      });
      await t.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          child: _app(
            Consumer(
              builder: (context, ref, _) => AsyncView<String>(
                value: ref.watch(source),
                loading: const SkeletonRegion(child: SkeletonBox(height: 40)),
                onRetry: () => ref.invalidate(source),
                data: (s) => Text('data: $s'),
              ),
            ),
          ),
        ),
      );
      gate.last.complete('a');
      await t.pump();
      expect(find.text('data: a'), findsOneWidget);
      final c = ProviderScope.containerOf(t.element(find.byType(Consumer)));
      // A reload (ref.invalidate keeps the old value): still the data, never a skeleton.
      c.invalidate(source);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('data: a'), findsOneWidget);
      expect(find.byType(SkeletonBox), findsNothing);
      gate.last.complete('a');
      await t.pump();
      // The next reload fails: the data stays, with the reason and Retry above it.
      fail = true;
      c.invalidate(source);
      await t.pump();
      await t.pump();
      expect(find.text('data: a'), findsOneWidget);
      expect(find.text("You're offline. Showing what was loaded."), findsOneWidget);
      fail = false;
      await t.tap(find.text('Retry'));
      await t.pump();
      gate.last.complete('b');
      await t.pump();
      expect(find.text('data: b'), findsOneWidget);
      expect(find.byKey(const Key('staleNotice')), findsNothing);
    });

    testWidgets('failed with nothing loaded: the error by cause with Retry', (t) async {
      await t.pumpWidget(_view(const AsyncError(_offline, StackTrace.empty)));
      expect(find.text("Couldn't load your things"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('Crash boundary', () {
    testWidgets('a widget that throws shows the crash screen with Retry, Go home and a reference', (t) async {
      final saved = ErrorWidget.builder;
      installCrashBoundary();
      var fail = true;
      final router = GoRouter(
        initialLocation: '/broken',
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('home page')),
          ),
          GoRoute(
            path: '/broken',
            builder: (_, _) => Scaffold(
              body: Builder(
                builder: (_) {
                  if (fail) throw StateError('boom');
                  return const Text('fixed');
                },
              ),
            ),
          ),
        ],
      );
      await t.pumpWidget(MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router));
      expect(t.takeException(), isA<StateError>());
      expect(find.text(ScreenError.title), findsOneWidget);
      expect(find.text(ScreenError.message), findsOneWidget);
      expect(find.textContaining(RegExp(r'Reference [0-9a-f]{8}')), findsOneWidget);
      expect(find.text('Go home'), findsOneWidget);
      // Retry builds the broken part again.
      fail = false;
      await t.tap(find.text('Retry'));
      await t.pump();
      expect(find.text('fixed'), findsOneWidget);
      ErrorWidget.builder = saved; // the test framework checks it is back before tear-down runs
    });

    testWidgets('Go home leaves the broken page', (t) async {
      final saved = ErrorWidget.builder;
      installCrashBoundary();
      final router = GoRouter(
        initialLocation: '/broken',
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('home page')),
          ),
          GoRoute(
            path: '/broken',
            builder: (_, _) => Scaffold(body: Builder(builder: (_) => throw StateError('boom'))),
          ),
        ],
      );
      await t.pumpWidget(MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router));
      t.takeException();
      await t.tap(find.text('Go home'));
      await t.pumpAndSettle();
      expect(find.text('home page'), findsOneWidget);
      ErrorWidget.builder = saved;
    });

    testWidgets('a small broken part gets a one-line note, not a whole page', (t) async {
      final saved = ErrorWidget.builder;
      installCrashBoundary();
      await t.pumpWidget(
        _app(
          Column(
            children: [
              const Text('above'),
              SizedBox(height: 60, child: Builder(builder: (_) => throw StateError('row'))),
            ],
          ),
        ),
      );
      expect(t.takeException(), isA<StateError>());
      expect(find.text('above'), findsOneWidget);
      expect(find.textContaining("This part didn't load"), findsOneWidget);
      ErrorWidget.builder = saved;
    });

    testWidgets('an unknown link says the page does not exist, with Go home', (t) async {
      final router = GoRouter(
        initialLocation: '/nowhere',
        errorBuilder: (_, _) => const NotFoundScreen(),
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('home page')),
          ),
        ],
      );
      await t.pumpWidget(MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router));
      await t.pumpAndSettle();
      expect(find.text("This page doesn't exist"), findsOneWidget);
      await t.tap(find.text('Go home'));
      await t.pumpAndSettle();
      expect(find.text('home page'), findsOneWidget);
    });
  });

  group('Activity', () {
    for (final (b, scale) in variants) {
      testWidgets('empty survives ${b.name} ${scale}x', (t) async {
        usePhone(t, logical: const Size(360, 2000));
        await t.pumpWidget(
          harness(
            screen: const ActivityScreen(),
            brightness: b,
            textScale: scale,
            fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) => _page([]),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('No transactions yet'), findsOneWidget);
      });

      testWidgets('a failed first load survives ${b.name} ${scale}x', (t) async {
        usePhone(t, logical: const Size(360, 2000));
        await t.pumpWidget(
          harness(
            screen: const ActivityScreen(),
            brightness: b,
            textScale: scale,
            fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) =>
                Future.error(_offline),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text("Couldn't load your transactions"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      });
    }

    testWidgets('a search with no results repeats the query, gives a hint and announces it', (t) async {
      usePhone(t, logical: const Size(400, 1000));
      final said = <String>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (m) async {
        final data = (m as Map)['data'] as Map?;
        if (data?['message'] case final String s) said.add(s);
        return null;
      });
      addTearDown(
        () =>
            t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
      );
      await t.pumpWidget(harness(screen: const ActivityScreen(), brightness: Brightness.light));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('searchButton')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'zzqx');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.text("No results for 'zzqx'"), findsOneWidget);
      expect(find.textContaining('an amount like 499'), findsOneWidget);
      expect(find.text('Clear search'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 600));
      expect(said, contains('No results'));
    });

    testWidgets('a failed next page is told under the list and its Retry loads more', (t) async {
      usePhone(t, logical: const Size(400, 1000));
      var failMore = true;
      final first = ledgerJson().take(3).toList();
      final second = ledgerJson().skip(3).take(2).toList();
      await t.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) {
            if (cursor == null) return _page(first, next: first.last['id'] as String);
            if (failMore) return Future.error(_offline);
            return _page(second);
          },
        ),
      );
      await t.pumpAndSettle();
      final c = ProviderScope.containerOf(t.element(find.byType(ActivityScreen)));
      await c.read(activityFeedProvider.notifier).loadMore();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('loadMoreError')), findsOneWidget);
      expect(find.byKey(const Key('staleNotice')), findsNothing);
      failMore = false;
      await t.tap(find.descendant(of: find.byKey(const Key('loadMoreError')), matching: find.text('Retry')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('loadMoreError')), findsNothing);
      expect(c.read(activityFeedProvider).items.length, 5);
    });

    testWidgets('a failed refresh keeps the rows, with the reason and Retry above them', (t) async {
      usePhone(t, logical: const Size(400, 1000));
      var fail = false;
      await t.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) =>
              fail ? Future.error(_offline) : _page(ledgerJson().take(3).toList()),
        ),
      );
      await t.pumpAndSettle();
      fail = true;
      final c = ProviderScope.containerOf(t.element(find.byType(ActivityScreen)));
      await c.read(activityFeedProvider.notifier).refresh();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('staleNotice')), findsOneWidget);
      expect(find.byKey(const Key('loadMoreError')), findsNothing);
      expect(c.read(activityFeedProvider).items.length, 3);
    });

    testWidgets('a malformed local date does not break the list', (t) async {
      usePhone(t, logical: const Size(400, 1000));
      final rows = ledgerJson().take(2).map((m) => {...m, 'localDate': 'not-a-date'}).toList();
      await t.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) => _page(rows),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(ActivityScreen), findsOneWidget);
    });
  });

  group('Review', () {
    for (final (b, scale) in variants) {
      testWidgets('survives ${b.name} ${scale}x', (t) async {
        usePhone(t);
        await t.pumpWidget(harness(screen: const ReviewScreen(), brightness: b, textScale: scale));
        await t.pumpAndSettle();
        expect(find.text('Review'), findsWidgets);
      });
    }

    testWidgets('a confirm that fails after leaving Review is still told', (t) async {
      usePhone(t);
      await t.pumpWidget(
        harness(
          screen: const ReviewScreen(),
          brightness: Brightness.light,
          extra: [reviewApiProvider.overrideWithValue(_FailingApi())],
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Confirm all'));
      await t.pumpAndSettle();
      // Leave Review while the Undo window is open.
      GoRouter.of(t.element(find.byType(ReviewScreen))).pop();
      await t.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsNothing);
      await t.pump(reviewUndoWindow + const Duration(seconds: 1));
      // The failed calls and the new bar land over a few frames.
      final told = find.textContaining("Couldn't confirm 2 payments");
      for (var i = 0; i < 300 && told.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(told, findsOneWidget);
    });
  });

  group('Settings', () {
    for (final (b, scale) in variants) {
      testWidgets('survives ${b.name} ${scale}x', (t) async {
        usePhone(t, logical: Size(400, scale > 1 ? 4000 : 2400));
        await t.pumpWidget(harness(screen: const SettingsScreen(), brightness: b, textScale: scale));
        await t.pumpAndSettle();
        expect(find.text('Plan & money'), findsOneWidget);
      });
    }
  });

  group('Unmatched messages', () {
    for (final (b, scale) in variants) {
      testWidgets('survives ${b.name} ${scale}x', (t) async {
        usePhone(t);
        final native = FakeNative()
          ..unmatched.add(
            KeptMessage(
              id: 'a',
              channel: CaptureChannel.sms,
              sender: 'VM-HDFCBK',
              receivedAtMillis: 1790404440000,
              text: 'Your statement is ready, total due Rs 4,200',
            ),
          );
        usePhone(t, logical: const Size(360, 2000));
        await t.pumpWidget(
          harness(screen: const UnmatchedMessagesScreen(), brightness: b, textScale: scale, native: native),
        );
        await t.pumpAndSettle();
        expect(find.text('Share masked copy'), findsOneWidget);
      });
    }

    testWidgets('a log that cannot be read offers Retry', (t) async {
      usePhone(t);
      var fail = true;
      await t.pumpWidget(
        harness(
          screen: const UnmatchedMessagesScreen(),
          brightness: Brightness.light,
          extra: [
            unmatchedMessagesProvider.overrideWith(
              (ref) async => fail ? throw StateError('native') : const <KeptMessage>[],
            ),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.text("Couldn't read the log on this phone."), findsOneWidget);
      fail = false;
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Nothing unmatched'), findsOneWidget);
    });
  });

  group('Plan', () {
    testWidgets('budgets that fail with no net worth show an error with Retry, not the invite', (t) async {
      usePhone(t, logical: const Size(400, 1600));
      await t.pumpWidget(
        harness(
          screen: const PlanScreen(),
          brightness: Brightness.light,
          extra: [
            budgetsProvider.overrideWith((ref, month) async => throw _offline),
            accountsProvider.overrideWith((ref) async => const []),
            managedAccountsProvider.overrideWith((ref) async => const []),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Plan your month'), findsNothing);
      expect(find.text("Couldn't load your budgets"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text("Couldn't load"), findsWidgets, reason: 'the Budgets tile says so too');
    });
  });
}

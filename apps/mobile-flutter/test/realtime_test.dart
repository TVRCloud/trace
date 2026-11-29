import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/realtime_service.dart';
import 'package:trace_money/core/realtime/sse.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

class FakeTransport implements RealtimeTransport {
  /// One entry per connection attempt; consumed in order, the last repeats.
  final List<Stream<RealtimeEvent> Function()> plans = [];
  final List<int?> changesCalls = [];
  int connects = 0;
  int pollNow = 1000;
  List<String> pollChanged = const [];
  Object? changesError;

  @override
  Stream<RealtimeEvent> events() {
    final i = connects < plans.length ? connects : plans.length - 1;
    connects++;
    return plans[i]();
  }

  @override
  Future<({int now, List<String> changed})> changes({int? since}) async {
    changesCalls.add(since);
    if (changesError != null) throw changesError!;
    return (now: pollNow, changed: pollChanged);
  }
}

Stream<RealtimeEvent> failing() => Stream.error(const ApiException(code: 'NETWORK', message: ''));
Stream<RealtimeEvent> silent() => StreamController<RealtimeEvent>().stream; // never ready
Stream<RealtimeEvent> readyThenHold({int now = 100}) {
  final c = StreamController<RealtimeEvent>();
  c.add(RealtimeReady(now));
  return c.stream;
}

Stream<RealtimeEvent> readyThenClose({int now = 100}) async* {
  yield RealtimeReady(now);
}

const fast = RealtimeTimings(
  backoffBase: Duration(milliseconds: 5),
  backoffCap: Duration(milliseconds: 20),
  readyTimeout: Duration(milliseconds: 40),
  pollEvery: Duration(milliseconds: 20),
  sseRetryWhilePolling: Duration(milliseconds: 120),
);

Future<void> settle([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('SSE parser', () {
    test('parses frames split across arbitrary chunks', () {
      final p = SseParser();
      const text = 'event: ready\ndata: {"now":1}\n\nevent: ping\ndata: {}\n\n';
      final out = <SseFrame>[];
      for (var i = 0; i < text.length; i += 3) {
        out.addAll(p.add(text.substring(i, i + 3 > text.length ? text.length : i + 3)));
      }
      expect(out.map((f) => f.event), ['ready', 'ping']);
      expect(out.first.data, '{"now":1}');
    });

    test('CRLF, including a CR LF pair split between chunks', () {
      final p = SseParser();
      final out = [...p.add('event: ping\r'), ...p.add('\ndata: {}\r\n\r'), ...p.add('\n')];
      expect(out, hasLength(1));
      expect(out.single.event, 'ping');
      expect(out.single.data, '{}');
    });

    test('multi-line data is joined with newlines; comments are ignored', () {
      final p = SseParser();
      final out = p.add(': keep-alive\n\nevent: x\ndata: a\ndata: b\n:note\n\n');
      expect(out, hasLength(1));
      expect(out.single.data, 'a\nb');
    });

    test('default event is message; a frame without data is dropped', () {
      final p = SseParser();
      expect(p.add('event: lonely\n\n'), isEmpty);
      expect(p.add('data:x\n\n').single.event, 'message');
      expect(p.add('data:x\n\n').single.data, 'x');
    });

    test('maps frames to events, ignoring unknown ones', () {
      RealtimeEvent? ev(String e, String d) => RealtimeEvent.fromFrame(SseFrame(e, d));
      expect((ev('ready', '{"now":5}') as RealtimeReady).now, 5);
      expect((ev('data-changed', '{"resource":"accounts"}') as RealtimeDataChanged).resource, 'accounts');
      expect(ev('ping', '{}'), isA<RealtimePing>());
      expect(ev('data-changed', 'not json'), isNull);
      expect(ev('future-event', '{}'), isNull);
    });
  });

  test('backoff doubles from 1s and caps at 30s', () {
    expect([for (var i = 1; i <= 8; i++) backoffDelay(i).inSeconds], [1, 2, 4, 8, 16, 30, 30, 30]);
  });

  group('dispatcher', () {
    late int homeFetches;
    late int feedFetches;
    late int inboxFetches;
    late int accountFetches;
    late int budgetFetches;

    ProviderContainer make() {
      homeFetches = feedFetches = inboxFetches = accountFetches = budgetFetches = 0;
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          homeFetcherProvider.overrideWithValue(() async {
            homeFetches++;
            return HomeData.fromJson(homeJson());
          }),
          transactionFetcherProvider.overrideWithValue(({
            required skip,
            required limit,
            type,
            accountId,
            search,
            category,
            dateFrom,
            dateTo,
          }) async {
            feedFetches++;
            return fakeFetch(skip: skip, limit: limit);
          }),
          reviewInboxProvider.overrideWith((ref) async {
            inboxFetches++;
            return ReviewInbox.fromJson(inboxJson());
          }),
          accountsProvider.overrideWith((ref) async {
            accountFetches++;
            return accountsFixture;
          }),
          budgetsProvider.overrideWith((ref, month) async {
            budgetFetches++;
            return const [];
          }),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    /// Opens everything once, as the screens would.
    Future<void> openAll(ProviderContainer c) async {
      c.listen(homeProvider, (_, _) {});
      c.listen(activityFeedProvider, (_, _) {});
      c.listen(reviewInboxProvider, (_, _) {});
      c.listen(accountsProvider, (_, _) {});
      c.listen(budgetsProvider(DateTime(2026, 10)), (_, _) {});
      await settle(20);
      homeFetches = feedFetches = inboxFetches = accountFetches = budgetFetches = 0;
    }


    test('a burst of events causes one refresh', () async {
      final c = make();
      await openAll(c);
      final d = c.read(_dispatcherProbe);
      for (var i = 0; i < 5; i++) {
        d.request([Resource.transactions]);
        await settle(5);
      }
      await settle(80);
      expect(d.rounds, 1);
      expect(homeFetches, 1);
      expect(feedFetches, 1);
      expect(inboxFetches, 1);
      expect(accountFetches, 1);
    });

    test('captures: inbox and home only', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.captures]);
      await settle(80);
      expect((homeFetches, inboxFetches, feedFetches, accountFetches), (1, 1, 0, 0));
    });

    test('accounts: accounts and home only', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.accounts]);
      await settle(80);
      expect((homeFetches, inboxFetches, feedFetches, accountFetches), (1, 0, 0, 1));
    });

    test('goals (not opened), loans, notifications: counted, no refresh', () async {
      final c = make();
      await openAll(c);
      final d = c.read(_dispatcherProbe);
      d.request([Resource.goals, Resource.loans, Resource.notifications]);
      await settle(80);
      expect(d.rounds, 0);
      expect((homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches), (0, 0, 0, 0, 0));
      expect(d.seen[Resource.goals], 1);
    });

    test('budgets refresh only the Budgets screen', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.budgets]);
      await settle(80);
      expect((homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches), (0, 0, 0, 0, 1));
    });

    test('a new transaction also refreshes budgets, because spend moved', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.transactions]);
      await settle(80);
      expect(budgetFetches, 1);
    });

    test('full refresh covers everything; unopened feed is not fetched', () async {
      final c = make();
      c.listen(homeProvider, (_, _) {});
      await settle(20);
      homeFetches = 0;
      c.read(_dispatcherProbe).requestFull();
      await settle(80);
      expect(homeFetches, 1);
      expect(feedFetches, 0, reason: 'Activity was never opened');
    });

    test('refresh keeps showing the previous data', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.transactions]);
      await settle(40);
      expect(c.read(reviewInboxProvider).hasValue, isTrue);
      expect(c.read(accountsProvider).hasValue, isTrue);
      expect(c.read(activityFeedProvider).items, isNotEmpty);
    });
  });

  group('service', () {
    late ProviderContainer c;
    late FakeTransport t;
    late List<RealtimeStatus> statuses;
    late List<String> dispatched;

    RealtimeService build() {
      t = FakeTransport();
      statuses = [];
      dispatched = [];
      c = ProviderContainer();
      addTearDown(c.dispose);
      final svc = RealtimeService(
        transport: t,
        dispatcher: c.read(_countingDispatcher(dispatched)),
        onStatus: statuses.add,
        timings: fast,
      );
      addTearDown(svc.dispose);
      return svc;
    }

    test('goes live on ready, refreshes fully and forwards data-changed', () async {
      final svc = build();
      final c1 = StreamController<RealtimeEvent>();
      t.plans.add(() {
        c1.add(const RealtimeReady(100));
        return c1.stream;
      });
      svc.update(session: true, foreground: true);
      await settle();
      expect(statuses.last, RealtimeStatus.live);
      expect(dispatched, contains('FULL'));
      c1.add(const RealtimeDataChanged('transactions'));
      await settle(10);
      expect(dispatched, contains('transactions'));
    });

    test('restart drops the open stream and connects again (a different key was stored)', () async {
      final svc = build();
      var closed = 0;
      t.plans.add(() {
        late StreamController<RealtimeEvent> c;
        c = StreamController<RealtimeEvent>(onCancel: () => closed++);
        c.add(const RealtimeReady(100));
        return c.stream;
      });
      svc.update(session: true, foreground: true);
      await settle();
      expect(t.connects, 1);
      svc.restart();
      await settle();
      expect(closed, greaterThanOrEqualTo(1), reason: 'the old stream is closed, not left delivering the old account');
      expect(t.connects, 2, reason: 'and a new one is opened (it uses the current key)');
      expect(svc.running, isTrue);
    });

    test('restart does nothing while signed out or in the background', () async {
      final svc = build();
      t.plans.add(() => readyThenHold(now: 100));
      svc.restart(); // never started, signed out
      await settle();
      expect(t.connects, 0);
      svc.update(session: true, foreground: false);
      svc.restart();
      await settle();
      expect(t.connects, 0, reason: 'in the background nothing runs; resuming starts it');
      svc.update(session: false, foreground: true);
      svc.restart();
      await settle();
      expect(t.connects, 0);
    });

    test('reconnects after a normal close and catches up with the last now', () async {
      final svc = build();
      t.plans.addAll([() => readyThenClose(now: 100), () => readyThenHold(now: 200)]);
      t.pollChanged = const ['accounts'];
      svc.update(session: true, foreground: true);
      await settle(60);
      expect(t.connects, greaterThanOrEqualTo(2));
      expect(t.changesCalls, contains(100));
      expect(dispatched, contains('accounts'));
    });

    test('falls back to polling after repeated SSE failures, then recovers', () async {
      final svc = build();
      t.plans.addAll([failing, failing, failing]);
      t.plans.add(() => readyThenHold());
      svc.update(session: true, foreground: true);
      await settle(80);
      expect(statuses, contains(RealtimeStatus.polling));
      expect(t.changesCalls, isNotEmpty);
      // After the retry window SSE is tried again and works.
      await settle(200);
      expect(statuses.last, RealtimeStatus.live);
    });

    test('a server that never sends ready counts as failing', () async {
      final svc = build();
      t.plans.add(silent);
      svc.update(session: true, foreground: true);
      await settle(300);
      expect(statuses, contains(RealtimeStatus.polling));
    });

    test('stops in the background and on sign-out, restarts on resume', () async {
      final svc = build();
      t.plans.add(() => readyThenHold());
      svc.update(session: true, foreground: true);
      await settle();
      expect(svc.running, isTrue);
      svc.update(session: true, foreground: false);
      expect(svc.running, isFalse);
      expect(statuses.last, RealtimeStatus.offline);
      final before = t.connects;
      svc.update(session: false, foreground: true);
      await settle(30);
      expect(t.connects, before, reason: 'no session: no connection');
      svc.update(session: true, foreground: true);
      await settle();
      expect(t.connects, before + 1);
    });

    test('resume triggers a full refresh', () async {
      final svc = build();
      t.plans.add(() => readyThenHold());
      svc.update(session: true, foreground: false);
      expect(dispatched, isEmpty);
      svc.resumed();
      expect(dispatched, contains('FULL'));
      await settle();
      expect(svc.running, isTrue);
    });

    test('a rejected key pauses quietly instead of retrying', () async {
      final svc = build();
      t.plans.add(() => Stream.error(const ApiException(code: 'UNAUTHORIZED', message: '', status: 401)));
      svc.update(session: true, foreground: true);
      await settle(100);
      expect(t.connects, 1);
      expect(svc.running, isFalse);
      expect(statuses.last, RealtimeStatus.offline);
    });
  });
}

// Providers used to hand a Ref to the objects under test.
final _dispatcherProbe = Provider<RealtimeDispatcher>(
  (ref) => RealtimeDispatcher(ref, debounce: const Duration(milliseconds: 30)),
);

/// A dispatcher that records what was asked instead of refreshing.
class _RecordingDispatcher extends RealtimeDispatcher {
  _RecordingDispatcher(super.ref, this.log);
  final List<String> log;
  @override
  void request(Iterable<String>? resources, {Duration? delay}) {
    if (resources == null) {
      log.add('FULL');
    } else {
      log.addAll(resources);
    }
  }
}

Provider<RealtimeDispatcher> _countingDispatcher(List<String> log) =>
    Provider<RealtimeDispatcher>((ref) => _RecordingDispatcher(ref, log));

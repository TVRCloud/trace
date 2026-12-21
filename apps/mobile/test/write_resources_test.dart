import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/offline/offline_native.dart';
import 'package:trace_money/core/offline/pending_writes.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/offline/write_recorder.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/write_resources.dart';

import 'helpers/fixtures.dart';

/// Answers every request with an empty 200 envelope.
class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? body, Future<void>? cancel) async =>
      ResponseBody.fromString(jsonEncode({'data': {}}), 200, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });

  @override
  void close({bool force = false}) {}
}

/// Records what the interceptor asked for.
class _Spy extends RealtimeDispatcher {
  _Spy(super.ref);
  final calls = <Set<String>>[];

  @override
  Future<void> afterWrite(Iterable<String> resources, {bool markStale = true}) {
    calls.add({...resources});
    return Future.value();
  }
}

void main() {
  group('resourcesForWrite', () {
    Set<String> r(String m, String p) => resourcesForWrite(m, p);

    test('transactions, review and restore all change transactions', () {
      for (final (m, p) in [
        ('POST', '/api/transactions'),
        ('PATCH', '/api/transactions/abc'),
        ('DELETE', '/api/transactions/abc'),
        ('POST', '/api/transactions/abc/restore'),
        ('POST', '/api/review/transactions/abc/confirm'),
        ('POST', '/api/review/confirm-all'),
        ('POST', '/api/review/captures/abc/resolve'),
        ('DELETE', '/api/review/captures/abc'),
      ]) {
        expect(r(m, p), {Resource.transactions}, reason: '$m $p');
      }
    });

    test('accounts, budgets, categories, settings, recurring, notifications, plan', () {
      expect(r('PUT', '/api/accounts/order'), {Resource.accounts});
      expect(r('PATCH', '/api/accounts/x'), {Resource.accounts});
      expect(r('POST', '/api/budgets'), {Resource.budgets});
      expect(r('PATCH', '/api/categories/x'), {Resource.categories});
      expect(r('PUT', '/api/categories/buckets'), {Resource.categories, Resource.plan});
      expect(r('PATCH', '/api/settings'), {Resource.settings});
      expect(r('POST', '/api/recurring/x/post'), {Resource.transactions, Resource.recurring});
      expect(r('POST', '/api/recurring/x/skip'), {Resource.recurring});
      expect(r('DELETE', '/api/recurring/x'), {Resource.recurring});
      // The notifier applies these to its own list at once: no refresh.
      expect(r('POST', '/api/notifications/read-all'), isEmpty);
      expect(r('POST', '/api/notifications/x/read'), isEmpty);
      expect(r('DELETE', '/api/notifications/x'), isEmpty);
    });

    test('writes that change no data are mapped to an empty set on purpose', () {
      expect(r('PUT', '/api/notifications/endpoints'), isEmpty);
      expect(r('DELETE', '/api/notifications/endpoints/current'), isEmpty);
      expect(r('PUT', '/api/notifications/settings'), isEmpty);
      expect(r('POST', '/api/auth/sign-in/email'), isEmpty);
      expect(r('POST', '/api/auth/sign-out'), isEmpty);
    });

    test('a query string and a trailing slash do not matter; a read is never a write', () {
      expect(r('POST', '/api/transactions/?x=1'), {Resource.transactions});
      expect(r('GET', '/api/transactions'), isEmpty);
    });

    test('an unknown path answers the sentinel', () {
      expect(r('POST', '/api/brand-new'), {unmappedWrite});
    });
  });

  group('enforcement', () {
    // Every write path is in lib/core/api or in a feature that builds its own request: scan all of lib. Find the paths in
    // the source, turn `$id` and `${...}` into `{id}` and check the table knows each one.
    final call = RegExp(
      r"""(?:request|write|call|mutateJson|_mutate|_send)\(\s*'(POST|PATCH|PUT|DELETE)',\s*'([^']+)'""",
      multiLine: true,
    );
    final recorded = RegExp(r"""method:\s*'(POST|PATCH|PUT|DELETE)',\s*path:\s*'([^']+)'""", multiLine: true);
    final sendBytes = RegExp(r"""sendBytes\(\s*'([^']+)'""");

    String normalise(String p) =>
        p.split('?').first.replaceAll(RegExp(r'\$\{[^}]*\}'), '{id}').replaceAll(RegExp(r'\$\w+'), '{id}');

    test('every write path in the source is mapped', () {
      final found = <String, String>{};
      final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      for (final f in files) {
        final s = f.readAsStringSync();
        for (final m in [...call.allMatches(s), ...recorded.allMatches(s)]) {
          found['${m.group(1)} ${normalise(m.group(2)!)}'] = f.path;
        }
        for (final m in sendBytes.allMatches(s)) {
          found['POST ${normalise(m.group(1)!)}'] = f.path;
        }
      }
      expect(found.length, greaterThan(25), reason: 'the scan itself found too little: $found');
      final missing = <String>[];
      found.forEach((k, file) {
        final parts = k.split(' ');
        if (resourcesForWrite(parts[0], parts[1].replaceAll('{id}', 'x1')).contains(unmappedWrite)) {
          missing.add('$k ($file)');
        }
      });
      expect(missing, isEmpty, reason: 'Map these in lib/core/realtime/write_resources.dart: $missing');
    });
  });

  group('interceptor', () {
    late _Spy spy;
    late ReviewApi api;

    ReviewApi make() {
      final c = ProviderContainer(
        overrides: [
          authSourceProvider.overrideWithValue(FixedAuth('http://x.test', 'c=1')),
          reviewDioProvider.overrideWithValue(() => Dio()..httpClientAdapter = _OkAdapter()),
          realtimeDispatcherProvider.overrideWith((ref) => spy = _Spy(ref)),
        ],
      );
      addTearDown(c.dispose);
      c.read(realtimeDispatcherProvider);
      return api = c.read(reviewApiProvider);
    }

    test('a write that went through refreshes what it changed, once, and a read does not', () async {
      make();
      await api.request('GET', '/api/transactions');
      expect(spy.calls, isEmpty);
      await api.request('POST', '/api/transactions', body: {'id': 'a'});
      expect(spy.calls, [
        {Resource.transactions},
      ]);
      await api.request('PUT', '/api/notifications/endpoints', body: {});
      expect(spy.calls, hasLength(1), reason: 'an empty mapping asks for nothing');
    });

    test('an unmapped write is passed on, and the dispatcher takes it as everything', () async {
      make();
      await api.request('POST', '/api/brand-new', body: {});
      expect(spy.calls.single, {unmappedWrite});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final d = c.read(realtimeDispatcherProvider);
      await d.afterWrite(const [unmappedWrite]);
      expect(d.seen.keys.toSet(), Resource.all);
    });
  });

  group('coalescing', () {
    late int homeFetches;
    late List<Completer<void>> gates;

    ProviderContainer make({bool slow = false}) {
      homeFetches = 0;
      gates = [];
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          homeFetcherProvider.overrideWithValue(() async {
            homeFetches++;
            if (slow) {
              final g = Completer<void>();
              gates.add(g);
              if (homeFetches > 1) await g.future;
            }
            return HomeData.fromJson(homeJson());
          }),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('calls in one turn join one round and complete together', () async {
      final c = make();
      await c.read(homeProvider.future);
      final d = c.read(realtimeDispatcherProvider);
      final base = d.rounds;
      final a = d.afterWrite(const [Resource.transactions]);
      final b = d.afterWrite(const [Resource.accounts]);
      final cc = d.afterWrite(const [Resource.transactions]);
      expect(identical(a, b) && identical(b, cc), isTrue);
      await a;
      expect(d.rounds, base + 1);
    });

    test('a write that lands during a round gets one more round, not one per call', () async {
      final c = make(slow: true);
      await c.read(homeProvider.future);
      final d = c.read(realtimeDispatcherProvider);
      final base = d.rounds;
      final first = d.afterWrite(const [Resource.transactions]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(d.rounds, base + 1, reason: 'the first round is running, held on Home');
      // Three more writes while it runs.
      final more = [
        d.afterWrite(const [Resource.accounts]),
        d.afterWrite(const [Resource.budgets]),
        d.afterWrite(const [Resource.transactions]),
      ];
      expect(d.rounds, base + 1);
      for (var i = 0; i < 6 && d.rounds < base + 2; i++) {
        for (final g in gates) {
          if (!g.isCompleted) g.complete();
        }
        await Future<void>.delayed(Duration.zero);
      }
      for (final g in gates) {
        if (!g.isCompleted) g.complete();
      }
      await Future.wait([first, ...more]);
      expect(d.rounds, base + 2);
    });
  });

  group('batch scope', () {
    ProviderContainer make() {
      final c = ProviderContainer(
        overrides: [
          authSourceProvider.overrideWithValue(FixedAuth('http://x.test', 'c=1')),
          reviewDioProvider.overrideWithValue(() => Dio()..httpClientAdapter = _OkAdapter()),
          offlineNativeProvider.overrideWithValue(MemoryOfflineNative()),
          sessionProvider.overrideWith(() => Session(true)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('a save of a create and a PATCH refreshes once, with both resources', () async {
      final c = make();
      final api = c.read(reviewApiProvider);
      final d = c.read(realtimeDispatcherProvider);
      final r = await c.read(saveRunnerProvider).run<void>(() async {
        await api.request('POST', '/api/accounts', body: {'id': 'a1'});
        await api.request('PATCH', '/api/accounts/a1', body: {'x': 1});
        await api.request('PATCH', '/api/settings', body: {'x': 1});
      });
      expect(r, isA<Saved<void>>());
      await d.settled();
      expect(d.rounds, 1);
      expect(d.seen, {Resource.accounts: 1, Resource.settings: 1});
    });

    test('a repeated delete that answers not found still refreshes what it deletes', () async {
      final c = make();
      final d = c.read(realtimeDispatcherProvider);
      final runner = SaveRunner(batcher: d.batch);
      final r = await runner.run<void>(() async {
        WriteRecorder.current!.record('DELETE', '/api/transactions/t1', null, null);
        throw const ApiException(code: 'NOT_FOUND', message: '', status: 404);
      }, deleting: true);
      expect(r, isA<Saved<void>>());
      await d.settled();
      expect(d.seen, {Resource.transactions: 1});
    });

    test('a flush of five writes is one quiet round', () async {
      final c = make();
      final d = c.read(realtimeDispatcherProvider);
      final pending = c.read(pendingWritesProvider.notifier);
      for (var i = 0; i < 5; i++) {
        await pending.add(
          kind: 'transaction',
          label: 'Expense $i',
          writes: [RecordedWrite(method: 'POST', path: '/api/transactions', body: {'id': 'txn-$i'})],
        );
      }
      await pending.flush();
      await d.settled();
      expect(c.read(pendingWritesProvider), isEmpty);
      expect(d.rounds, 1);
    });

    test('a write outside any scope refreshes at once; a closed scope does not hold later writes', () async {
      final c = make();
      final api = c.read(reviewApiProvider);
      final d = c.read(realtimeDispatcherProvider);
      await api.request('POST', '/api/budgets', body: {});
      await d.settled();
      expect(d.rounds, 1);
    });
  });
}

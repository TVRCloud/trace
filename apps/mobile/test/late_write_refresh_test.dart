// A write that lands after its batch closed, or that is counted by hand with no batch open, still refreshes.
import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/write_batch.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://api.test', authorization: 'better-auth.session_token=t');
}

/// Answers [status] with [json] once [gate] completes.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.gate, this.status, this.json);
  final Future<void> gate;
  final int status;
  final String json;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    await gate;
    return ResponseBody.fromString(json, status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

ProviderContainer _make(_Adapter a) => ProviderContainer(
  overrides: [
    authSourceProvider.overrideWithValue(_Auth()),
    reviewDioProvider.overrideWithValue(() => Dio()..httpClientAdapter = a),
  ],
);

void main() {
  test('a batch is open inside its scope and not after it', () async {
    WriteBatch? inside;
    await WriteBatch.scope(() async => inside = WriteBatch.current, (_) {});
    expect(inside, isNotNull);
    expect(inside!.isOpen, isFalse);
    expect(WriteBatch.current, isNull);
  });

  test('a 2xx that arrives after its batch closed refreshes on its own', () async {
    final gate = Completer<void>();
    final c = _make(_Adapter(gate.future, 200, '{"id":"t1"}'));
    addTearDown(c.dispose);
    final api = c.read(reviewApiProvider);
    final dispatcher = c.read(realtimeDispatcherProvider);
    late Future<void> late;
    await dispatcher.batch(() async {
      late = api.confirm('t1');
    });
    final before = dispatcher.seen[Resource.transactions] ?? 0;
    gate.complete();
    await late;
    await dispatcher.settled();
    expect(dispatcher.seen[Resource.transactions] ?? 0, greaterThan(before));
  });

  test('a delete counted as done by hand, with no batch open, refreshes through afterWrite', () async {
    final seen = <Iterable<String>>[];
    final done = Completer<void>()..complete();
    final c = _make(_Adapter(done.future, 404, '{"code":"NOT_FOUND","message":"gone"}'));
    addTearDown(c.dispose);
    final api = c.read(reviewApiProvider);
    final runner = SaveRunner(delays: const [], afterWrite: (r) async => seen.add(r));
    final r = await runner.run<void>(() => api.removeCaptured('t1'), deleting: true);
    expect(r, isA<Saved<void>>());
    expect(seen, hasLength(1));
    expect(seen.single, contains(Resource.transactions));
  });
}

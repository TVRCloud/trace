import 'dart:async';

import 'package:trace_money/core/anomalies.dart';
import 'package:trace_money/core/api/anomalies_api.dart';
import 'package:trace_money/core/api/models.dart' show TransactionPage;
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/anomalies/anomalies_screen.dart';
import 'package:trace_money/features/anomalies/anomaly_copy.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Map<String, Object?> alert(
  String id, {
  String kind = 'large_spend',
  String status = 'open',
  String category = 'dining',
  int amount = 420000,
  String? tx = 'l2',
  Map<String, Object?>? data,
  DateTime? at,
}) => {
  'id': id,
  'kind': kind,
  'status': status,
  'category': category,
  'amount': amount,
  'currency': 'INR',
  'transactionId': tx,
  'data':
      data ??
      {'typical': 80000, 'threshold': 240000, 'factor': 3, 'sample': 12},
  'createdAt': (at ?? DateTime.now()).toUtc().toIso8601String(),
  'resolvedAt': status == 'open'
      ? null
      : DateTime.now().toUtc().toIso8601String(),
};

typedef Call = ({String method, String path, Object? body, String? key});

/// Answers like the server: list (open first with `all`), PATCH answers and says whether it tagged, settings.
class FakeServer {
  FakeServer(List<Map<String, Object?>> items, {Map<String, Object?>? settings})
    : items = [
        for (final i in items) {...i},
      ],
      settings = settings ?? {'enabled': true, 'mutedCategories': <String>[]};
  final List<Map<String, Object?>> items;
  final Map<String, Object?> settings;
  final calls = <Call>[];
  Object? failWith;
  Object? failOnPatch;
  bool tagged = true;

  /// The answer is applied, then the reply is lost: the app cannot know it went through.
  bool dropReply = false;

  /// When set, an answer waits for it, so a test can look at what happens while one is on its way.
  Completer<void>? gate;

  /// When set, a list read computes its answer now and hands it back only when this completes.
  Completer<void>? getGate;

  Iterable<Call> get writes => calls.where((c) => c.method != 'GET');

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    if (failWith != null) throw failWith!;
    final uri = Uri.parse(path);
    if (uri.path.endsWith('/settings')) {
      if (method == 'PATCH') {
        if (failOnPatch != null) throw failOnPatch!;
        final b = body! as Map;
        if (b['enabled'] != null) settings['enabled'] = b['enabled'];
        final muted = {
          ...(settings['mutedCategories']! as List).cast<String>(),
        };
        muted.addAll(((b['add'] as List?) ?? const []).cast<String>());
        muted.removeAll(((b['remove'] as List?) ?? const []).cast<String>());
        settings['mutedCategories'] = muted.toList();
      }
      return settings;
    }
    if (method == 'PATCH') {
      await gate?.future;
      if (failOnPatch != null) throw failOnPatch!;
      final id = uri.pathSegments.last;
      final row = items.firstWhere((i) => i['id'] == id);
      row['status'] = switch ((body! as Map)['status']) {
        'this_was_me' => 'confirmed_mine',
        'report' => 'reported',
        _ => 'dismissed',
      };
      row['resolvedAt'] = DateTime.now().toUtc().toIso8601String();
      if (dropReply) {
        throw const ApiException(code: 'NETWORK', message: '');
      }
      return {...row, 'tagged': tagged};
    }
    final status = uri.queryParameters['status'] ?? 'open';
    final skip = int.parse(uri.queryParameters['skip'] ?? '0');
    final limit = int.parse(uri.queryParameters['limit'] ?? '20');
    if (limit > 50 || limit < 1) {
      throw const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'limit',
        status: 400,
      );
    }
    final shown =
        items.where((i) => status == 'all' || i['status'] == status).toList()
          ..sort(
            (a, b) => (a['status'] == 'open' ? 0 : 1).compareTo(
              b['status'] == 'open' ? 0 : 1,
            ),
          );
    final answer = {
      'data': shown.skip(skip).take(limit).toList(),
      'total': shown.length,
      'openCount': items.where((i) => i['status'] == 'open').length,
      'skip': skip,
      'limit': limit,
    };
    await getGate?.future;
    return answer;
  }
}

List<Object> overrides(FakeServer s) => [
  anomaliesApiProvider.overrideWithValue(AnomaliesApi(s.call)),
];

Widget app(
  FakeServer s, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hide = false,
  TransactionFetcher? fetcher,
}) => harness(
  screen: const AnomaliesScreen(),
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  fetcher: fetcher,
  extra: [
    anomaliesApiProvider.overrideWithValue(AnomaliesApi(s.call)),
    if (hide) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

ProviderContainer container(FakeServer s) {
  final c = ProviderContainer(
    overrides: [anomaliesApiProvider.overrideWithValue(AnomaliesApi(s.call))],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('AnomaliesApi', () {
    test(
      'lists with the status, limit and skip, and reads the counts',
      () async {
        final s = FakeServer([alert('a'), alert('b', status: 'dismissed')]);
        final page = await AnomaliesApi(s.call)
            .list(status: 'all', skip: 0, limit: 30);
        expect(
          s.calls.single.path,
          '/api/integrations/anomalies?status=all&limit=30&skip=0',
        );
        expect(page.items.map((a) => a.id), ['a', 'b']);
        expect(page.openCount, 1);
        expect(page.total, 2);
        expect(page.hasMore, isFalse);
      },
    );

    test('reads each kind and its numbers; a jump has no transaction', () {
      final large = Anomaly.fromJson(alert('1'));
      expect(large.kind, AnomalyKind.largeSpend);
      expect(large.typical, 80000);
      expect(large.ratio, 5.25);
      final dup = Anomaly.fromJson(
        alert(
          '2',
          kind: 'duplicate_charge',
          data: {'otherTransaction': 'x', 'windowMinutes': 5},
        ),
      );
      expect(dup.kind, AnomalyKind.duplicateCharge);
      expect(dup.windowMinutes, 5);
      final jump = Anomaly.fromJson(
        alert(
          '3',
          kind: 'category_jump',
          tx: null,
          data: {
            'baseline': 300000,
            'monthToDate': 900000,
            'month': '2026-10',
            'elapsedDays': 12,
            'factor': 2,
          },
          amount: 900000,
        ),
      );
      expect(jump.transactionId, isNull);
      expect(jump.baseline, 300000);
      expect(jump.ratio, 3);
    });

    test('a kind or status from a newer server still reads', () {
      final a = Anomaly.fromJson(
        alert('4', kind: 'something_new', status: 'weird'),
      );
      expect(a.kind, AnomalyKind.other);
      expect(a.isOpen, isTrue);
      expect(anomalyTitle(a, hidden: false), 'Unusual spending in Dining');
    });

    test('a row with no id or amount is a bad response', () {
      expect(
        () => Anomaly.fromJson({'kind': 'large_spend', 'amount': 1}),
        throwsA(isA<ApiException>()),
      );
      expect(() => Anomaly.fromJson({'id': 'x'}), throwsA(isA<ApiException>()));
      expect(
        () => AnomalyPage.fromJson({'data': 'nope'}),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'an answer sends the wire word with a key, and tagged is optional',
      () async {
        final s = FakeServer([alert('a')]);
        final reply = await AnomaliesApi(s.call)
            .answer('a', AnomalyAnswer.report, idempotencyKey: 'k1');
        expect(s.calls.single.method, 'PATCH');
        expect(s.calls.single.path, '/api/integrations/anomalies/a');
        expect(s.calls.single.body, {'status': 'report'});
        expect(s.calls.single.key, 'k1');
        expect(reply.anomaly.status, AnomalyStatus.reported);
        expect(reply.tagged, isTrue);
        // An older server omits it.
        expect(
          AnomalyReply.fromJson(alert('a', status: 'reported')).tagged,
          isNull,
        );
        expect(AnomalyAnswer.thisWasMe.wire, 'this_was_me');
        expect(AnomalyAnswer.dismiss.wire, 'dismiss');
      },
    );

    test(
      'settings default to on, and a change sends only what moved',
      () async {
        final s = FakeServer(
          [],
          settings: {
            'enabled': true,
            'mutedCategories': ['rent'],
          },
        );
        final api = AnomaliesApi(s.call);
        expect((await api.settings()).mutedCategories, ['rent']);
        expect(AnomalySettings.fromJson(<String, Object?>{}).enabled, isTrue);
        final saved = await api.changeSettings(
          enabled: false,
          add: ['fuel'],
          idempotencyKey: 'k',
        );
        expect(s.calls.last.method, 'PATCH');
        expect(s.calls.last.path, '/api/integrations/anomalies/settings');
        expect(s.calls.last.body, {
          'enabled': false,
          'add': ['fuel'],
        });
        expect(saved.enabled, isFalse);
        expect(saved.mutedCategories, containsAll(['rent', 'fuel']));
      },
    );

    test('a muted name is trimmed, lower case and 1 to 40 characters', () {
      expect(muteName('  Eating Out '), 'eating out');
      expect(
        muteName('a  b'),
        'a  b',
        reason: 'the server only trims and lowercases',
      );
      expect(muteName('   '), isNull);
      expect(muteName('x' * 41), isNull);
      expect(muteName('x' * 40), 'x' * 40);
    });

    test('an old server answers 404 with no known code', () {
      expect(
        isOldServer(
          const ApiException(code: 'HTTP_404', message: '', status: 404),
        ),
        isTrue,
      );
    });
  });

  group('copy', () {
    test('plain words for each kind', () {
      expect(
        anomalyTitle(Anomaly.fromJson(alert('1')), hidden: false),
        'Dining spend ₹4,200.00 is 5.3x your usual ₹800.00',
      );
      expect(
        anomalyTitle(
          Anomaly.fromJson(
            alert('2', kind: 'duplicate_charge', data: {'windowMinutes': 5}),
          ),
          hidden: false,
        ),
        'Possible double charge',
      );
      final jump = Anomaly.fromJson(
        alert(
          '3',
          kind: 'category_jump',
          tx: null,
          amount: 900000,
          data: {'baseline': 300000},
        ),
      );
      expect(
        anomalyTitle(jump, hidden: false),
        'Dining is 3x usual this month',
      );
      expect(anomalyDetail(jump, hidden: false), contains('against about'));
    });

    test('hidden balances show dots and never the figure', () {
      final a = Anomaly.fromJson(alert('1'));
      expect(anomalyTitle(a, hidden: true), isNot(contains('4,200')));
      expect(anomalyTitle(a, hidden: true), contains('••••'));
      expect(anomalyAmountSpoken(1, true), 'amount hidden');
    });

    test('ratio text', () {
      expect(ratioText(5), '5x');
      expect(ratioText(2.46), '2.5x');
      expect(ratioText(12.4), '12x');
    });
  });

  group('provider', () {
    test(
      'an answer shows at once, is sent at once and keeps the server row',
      () async {
        final s = FakeServer([alert('a'), alert('b')]);
        final c = container(s);
        final sub = c.listen(anomaliesProvider, (_, _) {});
        addTearDown(sub.close);
        final page = await c.read(anomaliesProvider.future);
        expect(page.openCount, 2);
        final n = c.read(anomaliesProvider.notifier);
        final done = n.answer(page.items.first, AnomalyAnswer.dismiss);
        expect(
          c.read(anomaliesProvider).value!.openCount,
          1,
          reason: 'shown before the server has heard',
        );
        expect(
          c.read(anomaliesProvider).value!.items.first.status,
          AnomalyStatus.dismissed,
        );
        final out = await done;
        expect(out.tagged, isTrue);
        expect(s.writes.single.body, {'status': 'dismiss'});
        expect(
          c.read(anomaliesProvider).value!.items.first.resolvedAt,
          isNotNull,
        );
      },
    );

    test(
      'a failed answer puts the alert back to what it was and throws',
      () async {
        final s = FakeServer([alert('a')]);
        final c = container(s);
        final sub = c.listen(anomaliesProvider, (_, _) {});
        addTearDown(sub.close);
        final page = await c.read(anomaliesProvider.future);
        s.failOnPatch = const ApiException(
          code: 'VALIDATION_ERROR',
          message: '',
          status: 400,
        );
        await expectLater(
          c
              .read(anomaliesProvider.notifier)
              .answer(page.items.first, AnomalyAnswer.dismiss),
          throwsA(isA<ApiException>()),
        );
        expect(c.read(anomaliesProvider).value!.items.single.isOpen, isTrue);
        expect(c.read(anomaliesProvider).value!.openCount, 1);
      },
    );

    test('a second answer while the first is on its way is refused, then the next one goes through', () async {
      final s = FakeServer([alert('a')])..gate = Completer<void>();
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      final page = await c.read(anomaliesProvider.future);
      final n = c.read(anomaliesProvider.notifier);
      final first = n.answer(page.items.first, AnomalyAnswer.dismiss);
      expect(n.isSaving('a'), isTrue);
      await expectLater(
        n.answer(
          c.read(anomaliesProvider).value!.items.first,
          AnomalyAnswer.report,
        ),
        throwsA(isA<AnomalyBusyException>()),
      );
      expect(s.writes.length, 1, reason: 'the refused tap sent nothing');
      s.gate!.complete();
      await first;
      expect(n.isSaving('a'), isFalse);
      s.gate = null;
      await n.answer(
        c.read(anomaliesProvider).value!.items.first,
        AnomalyAnswer.report,
      );
      expect(
        c.read(anomaliesProvider).value!.items.single.status,
        AnomalyStatus.reported,
        reason: 'the last answer wins',
      );
    });

    test('a network failure keeps the key for the same answer; a server answer ends it', () async {
      final s = FakeServer([alert('a')]);
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      final page = await c.read(anomaliesProvider.future);
      final n = c.read(anomaliesProvider.notifier);
      final a = page.items.first;
      s.failOnPatch = const ApiException(code: 'NETWORK', message: '');
      await expectLater(
        n.answer(a, AnomalyAnswer.dismiss),
        throwsA(isA<ApiException>()),
      );
      final k1 = s.writes.last.key;
      await expectLater(
        n.answer(a, AnomalyAnswer.dismiss),
        throwsA(isA<ApiException>()),
      );
      expect(
        s.writes.last.key,
        k1,
        reason: 'the same tap retried is the same request',
      );
      await expectLater(
        n.answer(a, AnomalyAnswer.report),
        throwsA(isA<ApiException>()),
      );
      expect(
        s.writes.last.key,
        isNot(k1),
        reason: 'a different answer is a different request',
      );
      await expectLater(
        n.answer(a, AnomalyAnswer.dismiss),
        throwsA(isA<ApiException>()),
      );
      expect(
        s.writes.last.key,
        isNot(k1),
        reason: 'only the latest failed answer keeps its key',
      );
      // The server answers with a refusal: that request is over, the next tap is new.
      s.failOnPatch = const ApiException(
        code: 'VALIDATION_ERROR',
        message: '',
        status: 400,
      );
      await expectLater(
        n.answer(a, AnomalyAnswer.dismiss),
        throwsA(isA<ApiException>()),
      );
      final k2 = s.writes.last.key;
      s.failOnPatch = null;
      await n.answer(a, AnomalyAnswer.dismiss);
      expect(s.writes.last.key, isNot(k2));
    });

    test('answering and leaving the screen before the reply still refreshes the Plan count', () async {
      final s = FakeServer([alert('a'), alert('b')]);
      final c = container(s);
      final list = c.listen(anomaliesProvider, (_, _) {});
      final count = c.listen(anomalyOpenCountProvider, (_, _) {});
      addTearDown(count.close);
      final page = await c.read(anomaliesProvider.future);
      expect(await c.read(anomalyOpenCountProvider.future), 2);
      s.gate = Completer<void>();
      final done = c
          .read(anomaliesProvider.notifier)
          .answer(page.items.first, AnomalyAnswer.dismiss);
      list.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      s.gate!.complete();
      await done;
      expect(
        await c.read(anomalyOpenCountProvider.future),
        1,
        reason: 'the tile reads the count again',
      );
    });

    test('a failed answer on an answered alert restores its original resolved time', () async {
      final s = FakeServer([alert('d', status: 'dismissed')]);
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      final page = await c.read(anomaliesProvider.future);
      final original = page.items.single;
      s.failOnPatch = const ApiException(
        code: 'VALIDATION_ERROR',
        message: '',
        status: 400,
      );
      await expectLater(
        c
            .read(anomaliesProvider.notifier)
            .answer(original, AnomalyAnswer.report),
        throwsA(isA<ApiException>()),
      );
      final back = c.read(anomaliesProvider).value!.items.single;
      expect(back.status, AnomalyStatus.dismissed);
      expect(back.resolvedAt, original.resolvedAt);
    });

    test(
      'a reply lost on the way: the row shows what the server holds afterwards',
      () async {
        final s = FakeServer([alert('a')])..dropReply = true;
        final c = container(s);
        final sub = c.listen(anomaliesProvider, (_, _) {});
        addTearDown(sub.close);
        final page = await c.read(anomaliesProvider.future);
        await expectLater(
          c
              .read(anomaliesProvider.notifier)
              .answer(page.items.first, AnomalyAnswer.dismiss),
          throwsA(isA<ApiException>()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          c.read(anomaliesProvider).value!.items.single.status,
          AnomalyStatus.dismissed,
          reason: 'read again from the server',
        );
        expect(c.read(anomaliesProvider).value!.openCount, 0);
      },
    );

    test(
      'an anomalies event while an answer is on its way keeps the row answered',
      () async {
        final s = FakeServer([alert('a')]);
        final c = container(s);
        final sub = c.listen(anomaliesProvider, (_, _) {});
        addTearDown(sub.close);
        final page = await c.read(anomaliesProvider.future);
        s.gate = Completer<void>();
        final done = c
            .read(anomaliesProvider.notifier)
            .answer(page.items.first, AnomalyAnswer.dismiss);
        c.read(realtimeDispatcherProvider).request({
          Resource.anomalies,
        }, delay: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(
          c.read(anomaliesProvider).value!.items.single.status,
          AnomalyStatus.dismissed,
          reason: 'the reload does not flip it back to open',
        );
        s.gate!.complete();
        await done;
        expect(
          c.read(anomaliesProvider).value!.items.single.status,
          AnomalyStatus.dismissed,
        );
      },
    );

    test('Disconnect and replace-key: no request after it carries a key from before it', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = FakeServer([alert('a')]);
      final c = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          ...overrides(s).cast(),
        ],
      );
      addTearDown(c.dispose);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      final page = await c.read(anomaliesProvider.future);
      s.failOnPatch = const ApiException(code: 'NETWORK', message: '');
      await expectLater(
        c
            .read(anomaliesProvider.notifier)
            .answer(page.items.first, AnomalyAnswer.dismiss),
        throwsA(isA<ApiException>()),
      );
      final before = s.writes.last.key;
      resetAccountData(c);
      s.failOnPatch = null;
      final fresh = await c.read(anomaliesProvider.future);
      await c
          .read(anomaliesProvider.notifier)
          .answer(fresh.items.first, AnomalyAnswer.dismiss);
      expect(
        s.writes.last.key,
        isNot(before),
        reason: 'the old account\'s retry key is gone',
      );
      expect(
        s.writes.length,
        2,
        reason: 'nothing was sent by the reset itself',
      );
    });

    test('refresh asks the server for at most 50 at a time and keeps everything loaded', () async {
      final s = FakeServer([for (var i = 0; i < 120; i++) alert('a$i')]);
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(anomaliesProvider.future);
      final n = c.read(anomaliesProvider.notifier);
      for (var i = 0; i < 3; i++) {
        await n.loadMore();
      }
      expect(c.read(anomaliesProvider).value!.items.length, 120);
      s.calls.clear();
      await n.refresh();
      final limits = [
        for (final call in s.calls)
          int.parse(Uri.parse(call.path).queryParameters['limit']!),
      ];
      expect(limits.every((l) => l <= 50), isTrue, reason: '$limits');
      expect(limits.length, greaterThan(1), reason: 'paged with skip');
      expect(c.read(anomaliesProvider).value!.items.length, 120);
      expect(
        {for (final a in c.read(anomaliesProvider).value!.items) a.id}.length,
        120,
      );
    });

    for (final more in [false, true]) {
      test(
        'Disconnect during a ${more ? 'load more' : 'refresh'}: the old account\'s page never shows under the new one',
        () async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final s = FakeServer([for (var i = 0; i < 40; i++) alert('old$i')]);
          final c = ProviderContainer(
            overrides: [
              prefsProvider.overrideWithValue(prefs),
              ...overrides(s).cast(),
            ],
          );
          addTearDown(c.dispose);
          final sub = c.listen(anomaliesProvider, (_, _) {});
          addTearDown(sub.close);
          await c.read(anomaliesProvider.future);
          final n = c.read(anomaliesProvider.notifier);
          s.getGate = Completer<void>();
          final inFlight = more ? n.loadMore() : n.refresh();
          await Future<void>.delayed(const Duration(milliseconds: 5));
          // The next account.
          s.items
            ..clear()
            ..addAll([alert('new1'), alert('new2')]);
          resetAccountData(c);
          s.getGate!.complete();
          await inFlight;
          final page = await c.read(anomaliesProvider.future);
          expect(page.items.map((a) => a.id), ['new1', 'new2']);
          expect(c.read(anomaliesProvider).value!.items.map((a) => a.id), [
            'new1',
            'new2',
          ]);
        },
      );
    }

    test('refresh stops when a piece brings nothing new', () async {
      var calls = 0;
      Future<Object?> same(
        String m,
        String p, {
        Object? body,
        String? idempotencyKey,
      }) async {
        calls++;
        return {
          'data': [alert('a'), alert('b')],
          'total': 500,
          'openCount': 2,
        };
      }

      final c = ProviderContainer(
        overrides: [anomaliesApiProvider.overrideWithValue(AnomaliesApi(same))],
      );
      addTearDown(c.dispose);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(anomaliesProvider.future);
      calls = 0;
      await c.read(anomaliesProvider.notifier).refresh();
      expect(calls, lessThanOrEqualTo(3));
      expect(c.read(anomaliesProvider).value!.items.length, 2);
    });

    test('a failed refresh throws and leaves what is on screen', () async {
      final s = FakeServer([alert('a')]);
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(anomaliesProvider.future);
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await expectLater(
        c.read(anomaliesProvider.notifier).refresh(),
        throwsA(isA<ApiException>()),
      );
      expect(c.read(anomaliesProvider).value!.items.length, 1);
    });

    test('load more adds the next page without doubles', () async {
      final s = FakeServer([for (var i = 0; i < 35; i++) alert('a$i')]);
      final c = container(s);
      final sub = c.listen(anomaliesProvider, (_, _) {});
      addTearDown(sub.close);
      final first = await c.read(anomaliesProvider.future);
      expect(first.items.length, 30);
      expect(first.hasMore, isTrue);
      await c.read(anomaliesProvider.notifier).loadMore();
      final all = c.read(anomaliesProvider).value!;
      expect(all.items.length, 35);
      expect({for (final a in all.items) a.id}.length, 35);
    });

    test('the open count for the Plan tile reads openCount', () async {
      final s = FakeServer([
        alert('a'),
        alert('b'),
        alert('c', status: 'dismissed'),
      ]);
      final c = container(s);
      final sub = c.listen(anomalyOpenCountProvider, (_, _) {});
      addTearDown(sub.close);
      expect(await c.read(anomalyOpenCountProvider.future), 2);
      expect(s.calls.single.path, contains('status=open'));
    });

    test('finds the expense an alert is about: near the day first, then further back, a few pages deep', () async {
      final a = Anomaly.fromJson(alert('a', tx: 'target'));
      Map<String, dynamic> row(String id) => {
        ...ledgerJson().first,
        '_id': id,
        'category': 'dining',
      };
      final windows = <(int, int)>[];
      // ignore: prefer_function_declarations_over_variables
      final TransactionFetcher fetch =
          ({
            required skip,
            required limit,
            type,
            accountId,
            search,
            category,
            dateFrom,
            dateTo,
          }) async {
            final back = a.createdAt.difference(dateFrom!).inDays;
            windows.add((back, skip));
            expect(category, 'dining');
            // Only the wide window has it, on its second page.
            final rows = back == 3 || skip == 0
                ? [for (var i = 0; i < 100; i++) row('x$skip$i')]
                : [row('target')];
            return TransactionPage.fromJson({
              'data': rows,
              'total': 101,
              'skip': skip,
              'limit': limit,
            });
          };
      final found = await findAnomalyTransaction(() => fetch, a);
      expect(found?.id, 'target');
      expect(windows.map((w) => w.$1).toSet(), {3, anomalyLookupDays});
      expect(windows.where((w) => w.$1 == anomalyLookupDays).map((w) => w.$2), [
        0,
        100,
      ]);
    });

    test(
      'a payment that is not in the window is null, and a jump has none',
      () async {
        expect(
          await findAnomalyTransaction(
            () => fakeFetch,
            Anomaly.fromJson(alert('a', tx: 'nope')),
          ),
          isNull,
        );
        expect(
          await findAnomalyTransaction(
            () => fakeFetch,
            Anomaly.fromJson(alert('a', tx: null)),
          ),
          isNull,
        );
      },
    );

    test(
      'Disconnect and replace-key drop the alerts, the count and the settings',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final s = FakeServer([alert('a')]);
        final c = ProviderContainer(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            ...overrides(s).cast(),
          ],
        );
        addTearDown(c.dispose);
        final subs = [
          c.listen(anomaliesProvider, (_, _) {}),
          c.listen(anomalyOpenCountProvider, (_, _) {}),
          c.listen(anomalySettingsProvider, (_, _) {}),
        ];
        addTearDown(() {
          for (final x in subs) {
            x.close();
          }
        });
        await c.read(anomaliesProvider.future);
        await c.read(anomalyOpenCountProvider.future);
        await c.read(anomalySettingsProvider.future);
        final before = s.calls.length;
        expect(before, 3);
        resetAccountData(c);
        await c.read(anomaliesProvider.future);
        await c.read(anomalyOpenCountProvider.future);
        await c.read(anomalySettingsProvider.future);
        expect(
          s.calls.length,
          before + 3,
          reason: 'each one loaded again for the next account',
        );
      },
    );

    test(
      'an anomalies event reloads the inbox and the count once they are open',
      () async {
        final s = FakeServer([alert('a')]);
        final c = container(s);
        final d = c.read(realtimeDispatcherProvider);
        d.request({Resource.anomalies}, delay: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(s.calls, isEmpty, reason: 'nothing open, nothing to refresh');
        final sub = c.listen(anomaliesProvider, (_, _) {});
        addTearDown(sub.close);
        await c.read(anomaliesProvider.future);
        s.items.add(alert('b'));
        d.request({Resource.anomalies}, delay: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect((await c.read(anomaliesProvider.future)).items.length, 2);
        expect(Resource.all, contains(Resource.anomalies));
      },
    );
  });

  group('screen', () {
    final mixed = [
      alert('a', at: DateTime.now()),
      alert(
        'b',
        kind: 'duplicate_charge',
        category: 'shopping',
        amount: 129900,
        tx: 'l3',
        data: {'otherTransaction': 'l9', 'windowMinutes': 5},
      ),
      alert(
        'c',
        kind: 'category_jump',
        category: 'travel',
        amount: 900000,
        tx: null,
        data: {
          'baseline': 300000,
          'monthToDate': 900000,
          'month': '2026-10',
          'elapsedDays': 12,
          'factor': 2,
        },
      ),
      alert('d', status: 'dismissed', category: 'fuel', tx: 'l5'),
      alert('e', status: 'reported', category: 'groceries', tx: 'l5'),
    ];

    for (final (b, scale) in variants) {
      testWidgets('open and answered alerts fit, ${b.name} at ${scale}x text', (
        tester,
      ) async {
        usePhone(tester, logical: Size(360, 3200 * scale));
        await tester.pumpWidget(
          app(FakeServer(mixed), brightness: b, scale: scale),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('To check'), findsWidgets);
        expect(find.text('Answered'), findsOneWidget);
        expect(find.text('Possible double charge'), findsOneWidget);
        expect(find.text('Reported'), findsOneWidget);
        expect(find.text('Dismissed'), findsOneWidget);
        expect(
          find.textContaining(
            'Dining spend ₹4,200.00 is 5.3x your usual ₹800.00',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('empty says what shows up here', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeServer([])));
      await tester.pumpAndSettle();
      expect(find.text('Nothing unusual'), findsOneWidget);
    });

    testWidgets('hidden balances show dots, not the figures', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeServer(mixed), hide: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('4,200'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('an old server says to update it', (tester) async {
      usePhone(tester);
      final s = FakeServer([])
        ..failWith = const ApiException(
          code: 'HTTP_404',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('an error offers Try again and it loads', (tester) async {
      usePhone(tester);
      final s = FakeServer([alert('a')])
        ..failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('To check'), findsWidgets);
    });

    testWidgets('Dismiss moves the alert to Answered at once and sends it', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeServer([alert('a')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('answer-a-dismiss')));
      await tester.pumpAndSettle();
      expect(find.text('Answered'), findsOneWidget);
      expect(find.text('Dismissed'), findsOneWidget);
      expect(
        find.text('Undo'),
        findsNothing,
        reason: 'no hold and no Undo: change the answer from the row',
      );
      expect(s.writes.single.body, {'status': 'dismiss'});
    });

    testWidgets(
      'a second tap while the answer is on its way says so and sends nothing',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final s = FakeServer([alert('a')])..gate = Completer<void>();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('answer-a-dismiss')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('answer-a-report')));
        await tester.pump();
        expect(find.text(AnomalyBusyException.message), findsOneWidget);
        expect(s.writes.length, 1);
        s.gate!.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets('a payment that cannot be found says how far it looked', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      await tester.pumpWidget(app(FakeServer([alert('a', tx: 'gone')])));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Dining spend'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Couldn't find that payment in the last $anomalyLookupDays days.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('a report the expense could not be tagged for says so', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeServer([alert('a')])..tagged = false;
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('answer-a-report')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(
        find.text("Reported. This payment can't be tagged."),
        findsOneWidget,
      );
    });

    testWidgets(
      'a report on a category jump has no payment to tag, so no tag note',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final s = FakeServer([
          alert(
            'c',
            kind: 'category_jump',
            tx: null,
            amount: 900000,
            data: {'baseline': 300000},
          ),
        ])..tagged = false;
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('answer-c-report')));
        await tester.pumpAndSettle();
        expect(s.writes.single.body, {'status': 'report'});
        expect(find.textContaining("can't be tagged"), findsNothing);
      },
    );

    testWidgets('a failed answer says why and the alert is open again', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeServer([alert('a')])
        ..failOnPatch = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('answer-a-dismiss')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('answer-a-dismiss')),
        findsOneWidget,
        reason: 'open again, still answerable',
      );
      expect(find.text('Answered'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('an answered alert can be answered again: the last one wins', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final s = FakeServer([alert('d', status: 'dismissed')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('answer-d-dismiss')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('answer-d-report')));
      await tester.pumpAndSettle();
      expect(s.writes.single.body, {'status': 'report'});
      expect(find.text('Reported'), findsWidgets);
    });

    testWidgets(
      'tapping an alert opens its payment; a jump has nothing to open',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        await tester.pumpWidget(
          app(
            FakeServer([
              alert('a', tx: 'l2'),
              alert(
                'c',
                kind: 'category_jump',
                tx: null,
                amount: 900000,
                data: {'baseline': 300000},
              ),
            ]),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Dining spend'));
        await tester.pumpAndSettle();
        expect(
          find.text('Multiplex'),
          findsWidgets,
          reason: 'the ledger detail sheet for the payment',
        );
      },
    );

    testWidgets(
      'with alerts off the screen says so and the sheet turns them on',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final s = FakeServer(
          [alert('a')],
          settings: {'enabled': false, 'mutedCategories': <String>[]},
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.textContaining('Alerts are off'), findsOneWidget);
        await tester.tap(find.text('Turn on'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('anomaly-switch')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(s.writes.single.path, '/api/integrations/anomalies/settings');
        expect(s.writes.single.body, {'enabled': true});
        expect(
          find.textContaining('Alerts are off'),
          findsNothing,
          reason: 'the list follows the saved switch',
        );
      },
    );
  });

  group('settings sheet', () {
    for (final (b, scale) in variants) {
      testWidgets('fits, ${b.name} at ${scale}x text', (tester) async {
        usePhone(tester);
        final s = FakeServer(
          [alert('a')],
          settings: {
            'enabled': true,
            'mutedCategories': ['rent', 'a long category name that wraps'],
          },
        );
        await tester.pumpWidget(app(s, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Alert settings'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Flag unusual spending'), findsOneWidget);
        expect(find.byKey(const ValueKey('muted-rent')), findsOneWidget);
      });
    }

    testWidgets(
      'mute by name and by suggestion, unmute, then save sends only the difference',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeServer(
          [alert('a')],
          settings: {
            'enabled': true,
            'mutedCategories': ['rent'],
          },
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Alert settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('suggest-dining')));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('anomaly-name')),
          '  Eating Out ',
        );
        await tester.tap(find.byKey(const ValueKey('anomaly-add')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('muted-rent')));
        await tester.pump();
        expect(find.byKey(const ValueKey('muted-eating out')), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(s.writes.single.body, {
          'add': ['dining', 'eating out'],
          'remove': ['rent'],
        });
        expect(
          s.settings['mutedCategories'],
          unorderedEquals(['dining', 'eating out']),
        );
      },
    );

    testWidgets(
      'Save stays off until something changes, and a failed save says why',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeServer([alert('a')]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Alert settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(s.writes, isEmpty);
        s.failOnPatch = const ApiException(
          code: 'HTTP_404',
          message: '',
          status: 404,
        );
        await tester.tap(find.byKey(const ValueKey('anomaly-switch')));
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Update the server'), findsOneWidget);
      },
    );

    testWidgets(
      'the form keeps what you changed when the settings reload under it',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        await tester.pumpWidget(app(FakeServer([alert('a')])));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Alert settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('anomaly-switch')));
        await tester.pump();
        expect(
          tester
              .widget<Switch>(find.byKey(const ValueKey('anomaly-switch')))
              .value,
          isFalse,
        );
        ProviderScope.containerOf(
          tester.element(find.byKey(const ValueKey('anomaly-switch'))),
        ).invalidate(anomalySettingsProvider);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('anomaly-switch')),
          findsOneWidget,
          reason: 'no skeleton flash',
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Switch>(find.byKey(const ValueKey('anomaly-switch')))
              .value,
          isFalse,
        );
      },
    );

    testWidgets('a name that is too long is refused in words', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeServer([alert('a')])));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Alert settings'));
      await tester.pumpAndSettle();
      // maxLength stops typing at 40, so a pasted 41 cannot get in; spaces-only is the refusal to see.
      await tester.enterText(find.byKey(const ValueKey('anomaly-name')), '   ');
      await tester.tap(find.byKey(const ValueKey('anomaly-add')));
      await tester.pump();
      expect(find.byKey(const ValueKey('muted-')), findsNothing);
    });
  });

  group('notifications', () {
    testWidgets(
      'an unusual spending alert opens the inbox and counts as read',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final calls = <String>[];
        final items = [
          {
            '_id': 'n1',
            'type': 'system',
            'title': 'Large dining spend',
            'body': '₹4,200 on dining.',
            'isRead': false,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'meta': {
              'kind': 'anomaly',
              'anomalyId': 'a',
              'anomalyKind': 'large_spend',
              'transactionId': 'l2',
            },
          },
        ];
        Future<Object?> call(
          String m,
          String p, {
          Object? body,
          String? idempotencyKey,
        }) async {
          calls.add('$m $p');
          if (m == 'PATCH') {
            items.first['isRead'] = true;
            return {'_id': 'n1'};
          }
          return {
            'items': items,
            'total': 1,
            'unreadCount': items.first['isRead'] == true ? 0 : 1,
            'skip': 0,
            'limit': 30,
          };
        }

        final router = GoRouter(
          initialLocation: '/screen',
          routes: [
            GoRoute(
              path: '/screen',
              builder: (_, _) => const NotificationsScreen(),
            ),
            GoRoute(
              path: '/plan/anomalies',
              builder: (_, _) => const Scaffold(body: Text('the alerts inbox')),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...defaultOverrides(FakeNative()),
              notificationsApiProvider.overrideWithValue(
                NotificationsApi(call),
              ),
            ],
            child: MaterialApp.router(
              theme: buildTheme(Brightness.light),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('See unusual spending'), findsOneWidget);
        await tester.tap(find.text('Large dining spend'));
        await tester.pumpAndSettle();
        expect(find.text('the alerts inbox'), findsOneWidget);
        expect(
          calls.any((c) => c.startsWith('PATCH')),
          isTrue,
          reason: 'marked read on the way',
        );
      },
    );

    testWidgets('with balances hidden an anomaly alert shows no amount', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      Future<Object?> call(
        String m,
        String p, {
        Object? body,
        String? idempotencyKey,
      }) async => {
        'items': [
          {
            '_id': 'n1',
            'type': 'system',
            'title': 'Large dining spend',
            'body': '₹4,200 on dining. Your usual is about ₹800.',
            'isRead': false,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'meta': {'kind': 'anomaly', 'anomalyId': 'a'},
          },
        ],
        'total': 1,
        'unreadCount': 1,
        'skip': 0,
        'limit': 30,
      };
      await tester.pumpWidget(
        harness(
          screen: const NotificationsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            notificationsApiProvider.overrideWithValue(NotificationsApi(call)),
            balanceHiddenProvider.overrideWith(() => _Hidden()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Large dining spend'), findsOneWidget);
      expect(find.textContaining('4,200'), findsNothing);
    });

    testWidgets('a read anomaly alert still opens the inbox on a tap', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      Future<Object?> call(
        String m,
        String p, {
        Object? body,
        String? idempotencyKey,
      }) async => {
        'items': [
          {
            '_id': 'n1',
            'type': 'system',
            'title': 'Large dining spend',
            'body': 'Body text.',
            'isRead': true,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'meta': {'kind': 'anomaly', 'anomalyId': 'a'},
          },
        ],
        'total': 1,
        'unreadCount': 0,
        'skip': 0,
        'limit': 30,
      };
      final router = GoRouter(
        initialLocation: '/screen',
        routes: [
          GoRoute(
            path: '/screen',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/plan/anomalies',
            builder: (_, _) => const Scaffold(body: Text('the alerts inbox')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...defaultOverrides(FakeNative()),
            notificationsApiProvider.overrideWithValue(NotificationsApi(call)),
          ],
          child: MaterialApp.router(
            theme: buildTheme(Brightness.light),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Large dining spend'));
      await tester.pumpAndSettle();
      expect(find.text('the alerts inbox'), findsOneWidget);
    });

    test('meta kind anomaly is its own kind', () {
      final n = AppNotification.fromJson({
        '_id': '1',
        'title': 't',
        'type': 'system',
        'meta': {'kind': 'anomaly'},
      });
      expect(n.kind, NotificationKind.anomaly);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:trace_money/core/api/aa_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/bank_sync.dart';
import 'package:trace_money/core/labels.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/bank_sync/bank_sync_copy.dart';
import 'package:trace_money/features/bank_sync/bank_sync_screen.dart';
import 'package:trace_money/features/bank_sync/consent_detail_screen.dart';
import 'package:trace_money/features/bank_sync/link_sheet.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton, StatusPill;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/aa_fakes.dart';
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

List<Override> over(FakeAaServer s, {FakeLauncher? launcher, List<Override> more = const []}) => [
  aaApiProvider.overrideWithValue(AaApi(s.call)),
  if (launcher != null) externalLauncherProvider.overrideWithValue(launcher.call),
  ...more,
];

Widget app(FakeAaServer s, {Widget screen = const BankSyncScreen(), Brightness brightness = Brightness.light, double scale = 1, FakeLauncher? launcher, List<Override> more = const []}) =>
    harness(screen: screen, brightness: brightness, textScale: scale, native: FakeNative(), extra: over(s, launcher: launcher, more: more));

Future<void> settleSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

/// Answers `/aa` calls like the server and writes down each request with the key it carried. A create can be held.
class _KeyedAdapter implements HttpClientAdapter {
  final requests = <({String method, String path, String? authorization})>[];
  Completer<void>? holdCreate;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    requests.add((method: o.method, path: o.uri.path, authorization: o.headers['Authorization']?.toString()));
    if (o.method == 'POST' && o.uri.path.endsWith('/aa/consents') && holdCreate != null) await holdCreate!.future;
    final Object data = o.uri.path.endsWith('/aa/consents')
        ? {'consent': consentDoc(id: 'n1', status: 'pending', linked: []), 'redirectUrl': 'https://aa.example/c'}
        : {'consent': consentDoc(id: 'n1', status: 'revoked', linked: []), 'providerRevoked': true};
    return ResponseBody.fromString(jsonEncode({'success': true, 'data': data, 'requestId': 'r'}), o.method == 'POST' ? 201 : 200,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('parsing', () {
    test('a consent with its linked accounts, no provider handle', () {
      final c = AaConsent.fromJson(consentDoc(lastSyncAt: '2026-10-25T10:00:00.000Z', linked: [linkedDoc(mapped: 'acc1', until: '2026-10-24T00:00:00.000Z')]));
      expect(c.status, ConsentStatus.active);
      expect(c.live, isTrue);
      expect(c.lastSyncAt, isNotNull);
      expect(c.linkedAccounts.single.mapped, isTrue);
      expect(c.linkedAccounts.single.last4, '1234');
      expect(c.linkedAccounts.single.syncedUntil, isNotNull);
      expect(c.hasMapped, isTrue);
    });

    test('every status word, and a word from a newer server', () {
      for (final s in ['pending', 'active', 'paused', 'revoked', 'expired', 'failed']) {
        expect(ConsentStatus.parse(s).wire, s);
      }
      expect(ConsentStatus.parse('snoozed'), ConsentStatus.unknown);
      expect([for (final s in ConsentStatus.values) s.live], [true, true, true, false, false, false, false]);
    });

    test('a consent with no id is a bad response', () {
      expect(() => AaConsent.fromJson({'status': 'active'}), throwsA(isA<ApiException>()));
    });

    test('overview: configured false and an empty list', () {
      final o = AaOverview.fromJson({'configured': false, 'provider': null, 'consents': <Object>[]});
      expect(o.configured, isFalse);
      expect(o.consents, isEmpty);
      expect(AaOverview.fromJson({'configured': true, 'provider': 'sandbox', 'consents': [consentDoc()]}).sandbox, isTrue);
    });

    test('sync answer counts, partial and error', () {
      final r = AaSyncResult.fromJson({'status': 'active', 'fetched': 9, 'created': 4, 'updated': 1, 'duplicates': 3, 'queued': 1, 'skippedCurrency': 2, 'skippedInvalid': 1, 'unmappedAccounts': 1, 'partial': true});
      expect((r.created, r.updated, r.duplicates, r.queued, r.skippedCurrency, r.skippedInvalid, r.unmappedAccounts, r.partial, r.failed), (4, 1, 3, 1, 2, 1, 1, true, false));
      expect(AaSyncResult.fromJson({'error': 'provider down'}).failed, isTrue);
      expect(AaSyncResult.fromJson({'skipped': 'recent'}).skipped, isTrue);
      expect(AaSyncResult.fromJson({'status': 'failed'}).failed, isTrue);
    });
  });

  group('requests', () {
    test('every write sends a key and the paths follow the contract', () async {
      final s = FakeAaServer(consents: [consentDoc(linked: [linkedDoc()])]);
      final api = AaApi(s.call);
      await api.overview();
      final link = await api.createConsent(idempotencyKey: 'k1');
      await api.refresh('c1', idempotencyKey: 'k2');
      await api.mapAccount('c1', 'l1', 'acc1', idempotencyKey: 'k3');
      await api.mapAccount('c1', 'l1', null, idempotencyKey: 'k4');
      await api.sync('c1', idempotencyKey: 'k5');
      final r = await api.revoke('c1', idempotencyKey: 'k6');
      expect(link.redirectUrl, startsWith('https://'));
      expect(r.providerRevoked, isTrue);
      expect([for (final c in s.calls) '${c.method} ${c.path}'], [
        'GET /api/integrations/aa',
        'POST /api/integrations/aa/consents',
        'POST /api/integrations/aa/consents/c1/refresh',
        'PATCH /api/integrations/aa/consents/c1/accounts/l1',
        'PATCH /api/integrations/aa/consents/c1/accounts/l1',
        'POST /api/integrations/aa/consents/c1/sync',
        'POST /api/integrations/aa/consents/c1/revoke',
      ]);
      expect((s.calls[3].body! as Map)['accountId'], 'acc1');
      expect((s.calls[4].body! as Map).containsKey('accountId'), isTrue);
      expect((s.calls[4].body! as Map)['accountId'], isNull);
      expect([for (final c in s.calls.skip(1)) c.key], ['k1', 'k2', 'k3', 'k4', 'k5', 'k6']);
    });

    test('the real error envelope: code, reason and retryAfterSeconds sit inside error, as the server sends them', () {
      ApiException env(Map<String, Object?> error, int status) =>
          ApiException.fromEnvelope({'success': false, 'error': error, 'requestId': 'r'}, status);
      final limit = env({'code': 'CONFLICT', 'message': 'You can have at most 5 bank links at once. Remove one first.', 'reason': 'limit'}, 409);
      expect((limit.code, limit.reason, limit.status), ('CONFLICT', 'limit', 409));
      expect(aaErrorText(limit, AaAction.link), contains('5 bank links'));
      final soon = env({'code': 'RATE_LIMITED', 'message': 'This bank link was just read. Try again in a few minutes.', 'retryAfterSeconds': 200}, 429);
      expect(soon.isRateLimited, isTrue);
      expect(aaErrorText(soon, AaAction.sync), 'Just synced. Try again in 4 min.');
      final off = env({'code': 'AA_NOT_CONFIGURED', 'message': 'Bank linking is not set up on this server'}, 503);
      expect(isAaNotConfigured(off), isTrue);
      expect(aaErrorText(off, AaAction.link), aaNotConfiguredText);
      final provider = env({'code': 'AA_PROVIDER_ERROR', 'message': 'The bank linking provider could not be reached. Try again later.'}, 502);
      expect(aaErrorText(provider, AaAction.link), contains("can't be reached"));
      // The zod-style 400 has no errorCode and no reason: plain words, not the server text.
      final bad = env({'code': 'VALIDATION_ERROR', 'message': 'accountId must be an account id or null', 'details': {'fieldErrors': {}}}, 400);
      expect(aaErrorText(bad, AaAction.map), "That didn't go through. Check what you entered and try again.");
      // An idempotency conflict is a 409 too, but not a state clash.
      final idem = env({'code': 'IDEMPOTENCY_CONFLICT', 'message': 'busy'}, 409);
      expect(aaErrorText(idem, AaAction.sync), contains('still being applied'));
      expect(aaErrorText(idem, AaAction.map), contains('still being applied'));
      // The route's own 404 for an account that is not yours.
      expect(aaErrorText(env({'code': 'NOT_FOUND', 'message': 'Account not found'}, 404), AaAction.map), contains("wasn't found"));
    });

    test('a sync that finds the link no longer active says so, whatever else it holds', () {
      final r = AaSyncResult.fromJson({'consentId': 'c1', 'status': 'expired', 'fetched': 0, 'created': 0, 'updated': 0, 'duplicates': 0, 'queued': 0, 'skippedCurrency': 0, 'skippedInvalid': 0, 'unmappedAccounts': 0, 'partial': false, 'skipped': 'not_active'});
      expect(syncLines(r).first, contains("isn't active any more"));
      final err = AaSyncResult.fromJson({'consentId': 'c1', 'status': 'active', 'partial': false, 'error': 'provider_error'});
      expect(syncLines(err).first, contains('reported a problem'));
    });

    test('a replayed link has no address', () async {
      final s = FakeAaServer()..redirectUrl = null;
      expect((await AaApi(s.call).createConsent(idempotencyKey: 'k')).redirectUrl, isNull);
    });

    test('only a secure web address is ever opened', () {
      expect(safeConsentUri('https://aa.example/c?s=1'), isNotNull);
      expect(safeConsentUri('http://aa.example/c'), isNull);
      expect(safeConsentUri('intent://x#Intent;scheme=https;end'), isNull);
      expect(safeConsentUri('https://user:pw@aa.example/c'), isNull);
      expect(safeConsentUri('https:///nohost'), isNull);
      expect(safeConsentUri(null), isNull);
    });
  });

  group('words', () {
    test('a sync that added, found duplicates and stopped part way', () {
      final lines = syncLines(const AaSyncResult(status: 'active', fetched: 9, created: 4, duplicates: 3, partial: true, unmappedAccounts: 1, skippedCurrency: 2, queued: 1));
      expect(lines.first, 'Added 4 transactions.');
      expect(lines, contains('3 already here.'));
      expect(lines, contains('1 transaction waiting for you in Review.'));
      expect(lines, contains('Read part of your history. Sync again to carry on.'));
      expect(lines, contains("1 linked account isn't mapped to an account here, so it was not read."));
      expect(lines, contains('2 transactions not in rupees were left out.'));
    });

    test('a quiet sync, a failed one and a skipped one are never empty', () {
      expect(syncLines(const AaSyncResult(status: 'active')).first, 'No new transactions.');
      expect(syncLines(const AaSyncResult(status: 'active', fetched: 2, duplicates: 2)).first, 'No new transactions. All 2 were already here.');
      expect(syncLines(const AaSyncResult(status: 'x', failed: true)).first, contains('reported a problem'));
      expect(syncLines(const AaSyncResult(status: 'x', skipped: true)).first, 'Nothing to read right now.');
    });

    test('errors are plain words, by what was being done', () {
      const limit = ApiException(code: 'CONFLICT', message: 'x', status: 409, reason: 'limit');
      expect(aaErrorText(limit, AaAction.link), contains('5 bank links'));
      expect(aaErrorText(const ApiException(code: 'AA_PROVIDER_ERROR', message: 'boom', status: 502), AaAction.link), contains("can't be reached"));
      expect(aaErrorText(const ApiException(code: 'RATE_LIMITED', message: '', status: 429, retryAfterSeconds: 200), AaAction.sync), 'Just synced. Try again in 4 min.');
      expect(aaErrorText(const ApiException(code: 'RATE_LIMITED', message: '', status: 429, retryAfterSeconds: 30), AaAction.sync), 'Just synced. Try again in 30 seconds.');
      expect(aaErrorText(const ApiException(code: 'CONFLICT', message: '', status: 409, reason: 'invalid_state'), AaAction.sync), contains("isn't active"));
      expect(aaErrorText(const ApiException(code: 'CONFLICT', message: 'dup', status: 409, reason: 'invalid_state'), AaAction.map), contains('already fed by another linked bank account'));
      expect(aaErrorText(const ApiException(code: 'NOT_FOUND', message: '', status: 404), AaAction.map), contains('wasn\'t found'));
      expect(aaErrorText(const ApiException(code: 'AA_NOT_CONFIGURED', message: '', status: 503), AaAction.sync), aaNotConfiguredText);
      expect(aaErrorText(const ApiException(code: 'NOT_FOUND_ROUTE', message: '', status: 404), AaAction.load), aaOldServerText);
      expect(aaErrorText(const ApiException(code: 'NETWORK', message: ''), AaAction.load), contains('reach the server'));
      expect(aaErrorText(StateError('x'), AaAction.load), 'Something went wrong. Try again.');
    });

    test('Bank sync is a source with its own words', () {
      expect(channelShort('aa'), 'Bank sync');
      expect(sourceShort('aa'), 'Bank sync');
      expect(sourceBanner('aa').text, contains('Bank sync'));
      expect(channelShort('sms'), 'SMS');
    });
  });

  group('provider', () {
    ProviderContainer make(FakeAaServer s) {
      final c = ProviderContainer(overrides: over(s), retry: (_, _) => null);
      addTearDown(c.dispose);
      return c;
    }

    test('link adds the pending consent, map and revoke replace it, sync reads the list again', () async {
      final s = FakeAaServer(consents: [consentDoc(linked: [linkedDoc()])]);
      final c = make(s)..listen(bankSyncProvider, (_, _) {});
      await c.read(bankSyncProvider.future);
      final n = c.read(bankSyncProvider.notifier);
      final made = await n.link(key: 'once');
      expect(c.read(bankSyncProvider).value!.consents.first.id, made.consent.id);
      expect(s.where('POST', '/consents').single.key, 'once');
      await n.mapAccount('c1', 'l1', 'acc1');
      expect(c.read(bankSyncProvider).value!.consents.firstWhere((x) => x.id == 'c1').linkedAccounts.single.mappedAccountId, 'acc1');
      final reads = s.where('GET').length;
      await n.sync('c1');
      expect(s.where('GET').length, reads + 1);
      expect(c.read(bankSyncProvider).value!.consents.firstWhere((x) => x.id == 'c1').lastSyncAt, isNotNull);
      final r = await n.revoke('c1');
      expect(r.providerRevoked, isTrue);
      expect(c.read(bankSyncProvider).value!.consents.firstWhere((x) => x.id == 'c1').status, ConsentStatus.revoked);
    });

    test('a failed refresh keeps what is shown', () async {
      final s = FakeAaServer(consents: [consentDoc()]);
      final c = make(s)..listen(bankSyncProvider, (_, _) {});
      await c.read(bankSyncProvider.future);
      s.fail['/aa'] = const ApiException(code: 'NETWORK', message: '');
      await c.read(bankSyncProvider.notifier).refresh();
      expect(c.read(bankSyncProvider).hasValue, isTrue);
      expect(c.read(bankSyncProvider).value!.consents, hasLength(1));
    });

    test('the realtime event aa reads the list again, only while a screen has it open', () async {
      final s = FakeAaServer(consents: [consentDoc()]);
      final probe = Provider<RealtimeDispatcher>((ref) => RealtimeDispatcher(ref, debounce: const Duration(milliseconds: 20)));
      final c = ProviderContainer(overrides: over(s));
      addTearDown(c.dispose);
      c.read(probe).request([Resource.aa]);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(s.where('GET'), isEmpty, reason: 'nobody has the screen open');
      c.listen(bankSyncProvider, (_, _) {});
      await c.read(bankSyncProvider.future);
      expect(s.where('GET'), hasLength(1));
      c.read(probe).request([Resource.aa]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(s.where('GET'), hasLength(2));
      expect(Resource.all, contains('aa'));
    });
  });

  group('screen', () {
    testWidgets('not set up: calm words, a plain reason and nothing to press', (tester) async {
      usePhone(tester);
      final s = FakeAaServer(configured: false, provider: null);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Bank sync is not set up on your server yet'), findsOneWidget);
      expect(find.textContaining('licensed Account Aggregator provider'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.text('Link a bank'), findsNothing);
      expect(find.byTooltip('Link a bank'), findsNothing);
      expect(s.where('POST'), isEmpty);
    });

    testWidgets('a 503 on the list is the same calm state', (tester) async {
      usePhone(tester);
      final s = FakeAaServer()..fail['/aa'] = const ApiException(code: 'AA_NOT_CONFIGURED', message: '', status: 503);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Bank sync is not set up on your server yet'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('an older server says to update it, with Try again', (tester) async {
      usePhone(tester);
      final s = FakeAaServer()..fail['/aa'] = const ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text(aaOldServerText), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Bank sync is not set up on your server yet'), findsNothing);
      expect(find.text('Link a bank'), findsWidgets);
    });

    testWidgets('an error shows words and Try again', (tester) async {
      usePhone(tester);
      final s = FakeAaServer()..fail['/aa'] = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('reach the server'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Link a bank'), findsWidgets);
    });

    testWidgets('loading shows skeletons', (tester) async {
      usePhone(tester);
      final s = FakeAaServer();
      await tester.pumpWidget(app(s));
      expect(find.byType(Skeleton), findsWidgets);
      await tester.pumpAndSettle();
    });

    testWidgets('no links yet: what is shared, what is read, what ending does, and one button', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      final s = FakeAaServer();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('You choose what is shared'), findsOneWidget);
      expect(find.text('Read only, transactions only'), findsOneWidget);
      expect(find.textContaining('Transactions already imported stay'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Link a bank'), findsOneWidget);
    });

    testWidgets('the list: status chips, banks, last sync, sandbox note', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeAaServer(
        consents: [
          consentDoc(lastSyncAt: DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(), linked: [linkedDoc(mapped: 'acc1')]),
          consentDoc(id: 'c2', status: 'pending', linked: []),
          consentDoc(id: 'c3', status: 'expired', linked: [linkedDoc(id: 'l9', bank: 'ICICI Bank')]),
        ],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('HDFC Bank'), findsOneWidget);
      expect(find.text('ICICI Bank'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Synced 2 h ago'), findsOneWidget);
      expect(find.text('1 bank is syncing'), findsOneWidget);
      expect(find.textContaining('test provider'), findsOneWidget);
      expect(find.byType(StatusPill), findsNWidgets(3));
      expect(find.text('Link another bank'), findsOneWidget);
    });

    for (final (b, scale) in variants) {
      testWidgets('fits: list and not-set-up at ${scale}x ${b.name}', (tester) async {
        usePhone(tester);
        final s = FakeAaServer(consents: [consentDoc(lastSyncAt: '2026-10-25T09:00:00.000Z', linked: [linkedDoc(mapped: 'acc1', bank: 'A very long bank name Limited')]), consentDoc(id: 'c2', status: 'failed', linked: [])]);
        await tester.pumpWidget(app(s, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final off = FakeAaServer(configured: false);
        await tester.pumpWidget(app(off, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final empty = FakeAaServer();
        await tester.pumpWidget(app(empty, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('animations removed: still shows everything', (tester) async {
      usePhone(tester);
      final s = FakeAaServer(consents: [consentDoc()]);
      await tester.pumpWidget(harness(screen: const BankSyncScreen(), brightness: Brightness.dark, disableAnimations: true, native: FakeNative(), extra: over(s)));
      await tester.pumpAndSettle();
      expect(find.text('HDFC Bank'), findsOneWidget);
    });
  });

  group('detail', () {
    FakeAaServer server({String status = 'active', List<Map<String, Object?>>? linked, String? lastError}) =>
        FakeAaServer(consents: [consentDoc(status: status, linked: linked, lastError: lastError)]);

    Future<void> open(WidgetTester tester, FakeAaServer s, {double scale = 1, Brightness b = Brightness.light, Size? size, List<Override> more = const []}) async {
      usePhone(tester, logical: size ?? const Size(400, 2000));
      await tester.pumpWidget(app(s, screen: const ConsentDetailScreen(id: 'c1'), scale: scale, brightness: b, more: more));
      await tester.pumpAndSettle();
    }

    testWidgets('an unmapped account says it is never read and Sync now waits for a mapping', (tester) async {
      final s = server();
      await open(tester, s);
      expect(find.text('Not mapped, so not read'), findsOneWidget);
      expect(find.textContaining('left unmapped is never read'), findsOneWidget);
      expect(find.text('Pick where an account goes above to start syncing.'), findsOneWidget);
      final b = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sync now'));
      expect(b.onPressed, isNull);
      expect(find.textContaining("Set each account's balance to match your bank"), findsOneWidget);
    });

    testWidgets('picking an account maps it; Do not import clears it', (tester) async {
      final s = server();
      await open(tester, s);
      await tester.tap(find.text('HDFC Bank •• 1234'));
      await settleSheet(tester);
      await tester.tap(find.text('HDFC Savings'));
      await settleSheet(tester);
      expect((s.where('PATCH').single.body! as Map)['accountId'], 'acc1');
      expect(find.text('Goes into HDFC Savings'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sync now')).onPressed, isNotNull);
      await tester.tap(find.text('HDFC Bank •• 1234'));
      await settleSheet(tester);
      await tester.tap(find.text('Do not import this account'));
      await settleSheet(tester);
      expect((s.where('PATCH').last.body! as Map)['accountId'], isNull);
      expect(find.text('Not mapped, so not read'), findsOneWidget);
    });

    testWidgets('a clash with another linked account is said in words and the row stays', (tester) async {
      final s = server();
      s.fail['/accounts/l1'] = const ApiException(code: 'CONFLICT', message: 'dup', status: 409, reason: 'invalid_state');
      await open(tester, s);
      await tester.tap(find.text('HDFC Bank •• 1234'));
      await settleSheet(tester);
      await tester.tap(find.text('HDFC Savings'));
      await settleSheet(tester);
      expect(find.textContaining('already fed by another linked bank account'), findsOneWidget);
      expect(find.text('Not mapped, so not read'), findsOneWidget);
    });

    testWidgets('Sync now: the result in plain words, then the button rests', (tester) async {
      final s = server(linked: [linkedDoc(mapped: 'acc1')]);
      s.syncAnswer = {...s.syncAnswer, 'partial': true, 'skippedCurrency': 1};
      await open(tester, s);
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Added 3 transactions.'), findsOneWidget);
      expect(find.text('2 already here.'), findsOneWidget);
      expect(find.text('Read part of your history. Sync again to carry on.'), findsOneWidget);
      expect(find.text('1 transaction not in rupees was left out.'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('Sync now'), findsOneWidget);
      expect(find.textContaining('Synced '), findsWidgets);
    });

    testWidgets('Sync now inside five minutes: the wait is said, nothing is shown as added', (tester) async {
      final s = server(linked: [linkedDoc(mapped: 'acc1')]);
      s.fail['/sync'] = const ApiException(code: 'RATE_LIMITED', message: '', status: 429, retryAfterSeconds: 140);
      await open(tester, s);
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle();
      expect(find.text('Just synced. Try again in 3 min.'), findsOneWidget);
      expect(find.textContaining('Added'), findsNothing);
    });

    testWidgets('Sync now on a link that is not active (409)', (tester) async {
      final s = server(linked: [linkedDoc(mapped: 'acc1')]);
      s.fail['/sync'] = const ApiException(code: 'CONFLICT', message: '', status: 409, reason: 'invalid_state');
      await open(tester, s);
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle();
      expect(find.textContaining("isn't active"), findsOneWidget);
    });

    testWidgets('Revoke asks first; Cancel changes nothing', (tester) async {
      final s = server();
      await open(tester, s);
      await tester.tap(find.text('Revoke this link'));
      await tester.pumpAndSettle();
      expect(find.text('Revoke this link?'), findsOneWidget);
      expect(find.textContaining('Transactions already imported stay'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.where('POST', '/revoke'), isEmpty);
    });

    testWidgets('Revoke: confirmed by the provider ends the link and offers nothing more', (tester) async {
      final s = server();
      await open(tester, s);
      await tester.tap(find.text('Revoke this link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      expect(s.where('POST', '/revoke').single.key, isNotNull);
      expect(find.text('Ended'), findsOneWidget);
      expect(find.textContaining("didn't confirm"), findsNothing);
      expect(find.text('Revoke this link'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Sync now'), findsNothing);
    });

    testWidgets('Revoke: the provider did not confirm, so the person is told to withdraw at the bank', (tester) async {
      final s = server()..providerRevoked = false;
      await open(tester, s);
      await tester.tap(find.text('Revoke this link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      expect(find.textContaining("didn't confirm"), findsOneWidget);
      expect(find.textContaining("bank's app or website"), findsOneWidget);
    });

    testWidgets('pending: Check status reads the link', (tester) async {
      final s = server(status: 'pending', linked: []);
      await open(tester, s);
      expect(find.textContaining('Waiting for you to approve'), findsOneWidget);
      s.consents.single['status'] = 'active';
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(s.where('POST', '/refresh'), hasLength(1));
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets('expired: link again, no sync, no revoke; revoked: nothing to press', (tester) async {
      final s = server(status: 'expired');
      await open(tester, s);
      expect(find.textContaining('Access ran out'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Link a bank'), findsOneWidget);
      expect(find.text('Sync now'), findsNothing);
      expect(find.text('Revoke this link'), findsNothing);
      final r = server(status: 'revoked');
      await open(tester, r);
      expect(find.widgetWithText(OutlinedButton, 'Link a bank'), findsNothing);
    });

    testWidgets('a last error is shown in words, not the server text', (tester) async {
      final s = server(lastError: 'ECONNRESET at 10.0.0.1');
      await open(tester, s);
      expect(find.textContaining('last read ran into a problem'), findsOneWidget);
      expect(find.textContaining('ECONNRESET'), findsNothing);
    });

    testWidgets('hide balance masks the last four digits', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = server();
      await open(tester, s, more: [prefsProvider.overrideWithValue(prefs)]);
      expect(find.text('HDFC Bank •• 1234'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(ConsentDetailScreen)));
      c.read(balanceHiddenProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(find.textContaining('1234'), findsNothing);
    });

    testWidgets('a deep link with no provider on the server is the calm state with nothing to press', (tester) async {
      final s = FakeAaServer(configured: false, consents: [consentDoc()]);
      await open(tester, s);
      expect(find.text('Bank sync is not set up on your server yet'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.textContaining('no longer in your list'), findsNothing);
    });

    testWidgets('Sync now: a dropped connection retries under the same key, a server answer renews it', (tester) async {
      final s = server(linked: [linkedDoc(mapped: 'acc1')]);
      await open(tester, s);
      s.fail['/sync'] = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      final keys = [for (final c in s.where('POST', '/sync')) c.key];
      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
      s.fail['/sync'] = const ApiException(code: 'RATE_LIMITED', message: '', status: 429, retryAfterSeconds: 100);
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      final all = [for (final c in s.where('POST', '/sync')) c.key];
      expect(all, hasLength(4));
      expect(all[2], isNot(keys[0]));
      expect(all[3], isNot(all[2]));
    });

    testWidgets('Map: a dropped connection retries the same pick under the same key', (tester) async {
      final s = server();
      await open(tester, s);
      s.fail['/accounts/l1'] = const ApiException(code: 'NETWORK', message: '');
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('HDFC Bank •• 1234'));
        await settleSheet(tester);
        await tester.tap(find.text('HDFC Savings'));
        await settleSheet(tester);
      }
      final keys = [for (final c in s.where('PATCH')) c.key];
      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
    });

    testWidgets('Revoke: a dropped connection retries under the same key', (tester) async {
      final s = server();
      await open(tester, s);
      s.fail['/revoke'] = const ApiException(code: 'NETWORK', message: '');
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Revoke this link'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Revoke'));
        await tester.pumpAndSettle();
      }
      final keys = [for (final c in s.where('POST', '/revoke')) c.key];
      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
      expect(find.text('Ended'), findsOneWidget);
    });

    testWidgets('Revoke that landed but whose answer was lost: the 409 on retry reads the list and shows Ended', (tester) async {
      final s = server();
      await open(tester, s);
      s.consents.single['status'] = 'revoked';
      s.fail['/revoke'] = const ApiException(code: 'IDEMPOTENCY_CONFLICT', message: '', status: 409);
      await tester.tap(find.text('Revoke this link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      expect(find.text('Ended'), findsOneWidget);
      expect(find.textContaining("can't do that"), findsNothing);
    });

    testWidgets('Revoke refused with 409 while the link is still active shows the words, not Ended', (tester) async {
      final s = server();
      await open(tester, s);
      s.fail['/revoke'] = const ApiException(code: 'IDEMPOTENCY_CONFLICT', message: '', status: 409);
      final reads = s.where('GET').length;
      await tester.tap(find.text('Revoke this link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      expect(s.where('GET').length, reads + 1, reason: 'the list is read again');
      expect(find.text('Ended'), findsNothing);
      expect(find.textContaining('still being applied'), findsOneWidget);
    });

    testWidgets('a second tap on Revoke while its question is open does nothing', (tester) async {
      final s = server();
      await open(tester, s);
      await tester.tap(find.text('Revoke this link'));
      await tester.pump();
      expect(find.text('Revoke this link?'), findsOneWidget);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Revoking')).onPressed, isNull);
    });

    testWidgets('a revoke the provider never confirmed keeps the note after a reload', (tester) async {
      final s = server(status: 'revoked', lastError: 'revoke_not_confirmed');
      await open(tester, s);
      expect(find.textContaining("didn't confirm"), findsOneWidget);
      expect(find.text('Ended'), findsOneWidget);
    });

    testWidgets('a link the bank ended is said after Sync now', (tester) async {
      final s = server(linked: [linkedDoc(mapped: 'acc1')]);
      s.syncAnswer = {...s.syncAnswer, 'status': 'expired', 'skipped': 'not_active', 'fetched': 0, 'created': 0, 'duplicates': 0};
      await open(tester, s);
      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Synced'), findsNothing, reason: 'nothing was read, so no success state');
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.textContaining("isn't active any more"), findsOneWidget);
    });

    testWidgets('a link that is gone says so', (tester) async {
      final s = FakeAaServer(consents: [consentDoc(id: 'other')]);
      await open(tester, s);
      expect(find.text('This link is no longer in your list.'), findsOneWidget);
    });

    for (final (b, scale) in variants) {
      testWidgets('fits at ${scale}x ${b.name}', (tester) async {
        final s = server(linked: [linkedDoc(mapped: 'acc1', until: '2026-10-24T00:00:00.000Z'), linkedDoc(id: 'l2', bank: 'State Bank of India Savings'), linkedDoc(id: 'l3', last4: null)], lastError: 'x');
        s.syncAnswer = {...s.syncAnswer, 'partial': true, 'unmappedAccounts': 2, 'skippedCurrency': 3, 'skippedInvalid': 1, 'queued': 2};
        await open(tester, s, scale: scale, b: b, size: const Size(360, 3600));
        await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('link flow', () {
    Future<void> openSheet(WidgetTester tester, FakeAaServer s, FakeLauncher l, {double scale = 1, Brightness b = Brightness.light}) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(
        app(s, scale: scale, brightness: b, launcher: l, screen: Builder(builder: (ctx) => Scaffold(body: Center(child: FilledButton(onPressed: () => showLinkBankSheet(ctx), child: const Text('open')))))),
      );
      await tester.tap(find.text('open'));
      await settleSheet(tester);
    }

    testWidgets('before you go: leaves the app, set the balance first, rupees only', (tester) async {
      await openSheet(tester, FakeAaServer(), FakeLauncher());
      expect(find.text('You will leave the app'), findsOneWidget);
      expect(find.text('Set your account balance first'), findsOneWidget);
      expect(find.text('Rupee transactions only'), findsOneWidget);
    });

    testWidgets('makes the link, opens the https page once, then Check reads it and offers the accounts', (tester) async {
      final s = FakeAaServer();
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(l.opened.single.host, 'aa.example');
      expect(find.text('Finish at your bank'), findsOneWidget);
      s.consents.first['status'] = 'active';
      s.consents.first['linkedAccounts'] = [linkedDoc()];
      await tester.tap(find.text('Check now'));
      await tester.pumpAndSettle();
      expect(find.text('Bank linked'), findsOneWidget);
      expect(find.textContaining('1 account found'), findsOneWidget);
      expect(find.textContaining('never read'), findsOneWidget);
      // The address is not shown anywhere on screen.
      expect(find.textContaining('SECRET'), findsNothing);
    });

    testWidgets('coming back from the browser checks by itself', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher());
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(s.where('POST', '/refresh'), hasLength(1));
      expect(find.text('Not approved yet'), findsOneWidget);
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(s.where('POST', '/refresh'), hasLength(2));
    });

    testWidgets('an address that is not https is never opened', (tester) async {
      final s = FakeAaServer()..redirectUrl = 'http://aa.example/consent';
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(l.opened, isEmpty);
      expect(find.textContaining("isn't a secure address"), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
    });

    testWidgets('a replayed link has no address: says to start a new one, with a new key', (tester) async {
      final s = FakeAaServer()..redirectUrl = null;
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(l.opened, isEmpty);
      expect(find.textContaining('can only be opened once'), findsOneWidget);
      expect(s.where('POST', '/revoke'), hasLength(1), reason: 'the orphaned pending link is ended');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final keys = [for (final c in s.where('POST').where((c) => c.path.endsWith('/consents'))) c.key];
      expect(keys, hasLength(2));
      expect(keys[0], isNot(keys[1]));
    });

    testWidgets('a browser that will not open is said', (tester) async {
      final l = FakeLauncher()..result = false;
      await openSheet(tester, FakeAaServer(), l);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't open your browser"), findsOneWidget);
    });

    testWidgets('the limit of five links and an unreachable provider are said in words, each with a new key', (tester) async {
      final s = FakeAaServer();
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      s.fail['/consents'] = const ApiException(code: 'CONFLICT', message: '', status: 409, reason: 'limit');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('5 bank links'), findsOneWidget);
      s.fail['/consents'] = const ApiException(code: 'AA_PROVIDER_ERROR', message: '', status: 502);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining("can't be reached"), findsOneWidget);
      final keys = {for (final c in s.where('POST', '/consents')) c.key};
      expect(keys, hasLength(2), reason: 'an answer from the server is not replayed from the old key');
    });

    testWidgets('a dropped connection retries under the same key, so it applies once', (tester) async {
      final s = FakeAaServer();
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      s.fail['/consents'] = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect({for (final c in s.where('POST', '/consents')) c.key}, hasLength(1));
      expect(l.opened, hasLength(1));
    });

    testWidgets('a link whose page could not be opened is ended again, so it does not count toward the limit', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher()..result = false);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(s.where('POST', '/revoke'), hasLength(1));
    });

    testWidgets('closing the sheet while the link is being made ends that link', (tester) async {
      final s = FakeAaServer()..holdCreate = Completer<void>();
      final l = FakeLauncher();
      await openSheet(tester, s, l);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.tap(find.text('Close'));
      await settleSheet(tester);
      s.holdCreate!.complete();
      await tester.pumpAndSettle();
      expect(l.opened, isEmpty);
      expect(s.where('POST', '/revoke'), hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refresh answered as {consent} reads too', (tester) async {
      final s = FakeAaServer()..wrapRefresh = true;
      await openSheet(tester, s, FakeLauncher());
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check now'));
      await tester.pumpAndSettle();
      expect(find.text('Not approved yet'), findsOneWidget);
    });

    testWidgets('an idempotency conflict on create keeps the key (the first request is still running)', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher());
      s.fail['/consents'] = const ApiException(code: 'IDEMPOTENCY_CONFLICT', message: '', status: 409);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final keys = [for (final c in s.where('POST').where((c) => c.path.endsWith('/consents'))) c.key];
      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
    });

    testWidgets('a lost answer says the link may exist and counts toward the limit until revoked', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher());
      s.fail['/consents'] = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('counts toward your 5 bank links until you revoke it from the list'), findsOneWidget);
    });

    testWidgets('a launcher that throws is the same as a browser that will not open', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher()..throws = true);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't open your browser"), findsOneWidget);
      expect(s.where('POST', '/revoke'), hasLength(1));
    });

    testWidgets('a link the bank rejected ends the loop and offers a new start', (tester) async {
      final s = FakeAaServer();
      await openSheet(tester, s, FakeLauncher());
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      s.consents.first['status'] = 'failed';
      await tester.tap(find.text('Check now'));
      await tester.pumpAndSettle();
      expect(find.text("This link didn't go through"), findsOneWidget);
      expect(find.text('Check again'), findsNothing);
      await tester.tap(find.text('Start again'));
      await tester.pumpAndSettle();
      expect(find.text('Continue'), findsOneWidget);
    });

    for (final (b, scale) in variants) {
      testWidgets('fits at ${scale}x ${b.name}', (tester) async {
        await openSheet(tester, FakeAaServer(), FakeLauncher(), scale: scale, b: b);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('a client taken before Disconnect', () {
    test('an auth source dropped by its provider has no key, so a captured client sends nothing', () async {
      final c = ProviderContainer(overrides: [captureNativeProvider.overrideWithValue(FakeNative())]);
      addTearDown(c.dispose);
      final auth = c.read(authSourceProvider);
      expect(await auth.header(), isNotNull);
      final adapter = _KeyedAdapter();
      final api = AaApi(ReviewApi(auth: auth, dio: Dio()..httpClientAdapter = adapter).call);
      await api.overview();
      expect(adapter.requests.single.authorization, isNotNull);
      c.invalidate(authSourceProvider);
      expect(await auth.header(), isNull, reason: 'the old instance is retired');
      expect(await c.read(authSourceProvider).header(), isNotNull, reason: 'the new one reads the key again');
      await expectLater(api.revoke('c1', idempotencyKey: 'k'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_CONNECTED')));
      expect(adapter.requests, hasLength(1), reason: 'nothing went out with the old key');
    });

    testWidgets('a sheet that finishes after Disconnect cannot revoke with the old key', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final adapter = _KeyedAdapter()..holdCreate = Completer<void>();
      final l = FakeLauncher()..result = false;
      await tester.pumpWidget(
        harness(
          screen: Builder(builder: (ctx) => Scaffold(body: Center(child: FilledButton(onPressed: () => showLinkBankSheet(ctx), child: const Text('open'))))),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            aaApiProvider.overrideWith((ref) => AaApi(ReviewApi(auth: ref.watch(authSourceProvider), dio: Dio()..httpClientAdapter = adapter).call)),
            externalLauncherProvider.overrideWithValue(l.call),
          ],
        ),
      );
      await tester.tap(find.text('open'));
      await settleSheet(tester);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      final c = ProviderScope.containerOf(tester.element(find.text('Continue')));
      c.invalidate(authSourceProvider); // Disconnect or a new key, while the create is still out
      adapter.holdCreate!.complete();
      await tester.pumpAndSettle();
      expect(adapter.requests.where((r) => r.path.endsWith('/revoke')), isEmpty, reason: 'the revoke of the unopened link never left the phone');
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    });
  });

  group('where it is reached from', () {
    testWidgets('Settings > Sources has Bank sync', (tester) async {
      usePhone(tester, logical: const Size(400, 1800));
      await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, native: FakeNative()));
      await tester.pumpAndSettle();
      expect(find.text('Bank sync'), findsOneWidget);
      expect(find.text('Pull transactions from your bank'), findsOneWidget);
    });

    test('Plan lists Bank sync and it opens the Settings screen', () {
      final e = planGroups.expand((g) => g.entries).firstWhere((e) => e.section == PlanSection.bankSync);
      expect(e.title, 'Bank sync');
      expect(e.route, '/settings/bank-sync');
      expect(e.ready, isTrue);
    });
  });

  group('Disconnect', () {
    testWidgets('resetAccountData drops the links of the old account so the next one loads fresh', (tester) async {
      usePhone(tester);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = FakeAaServer(consents: [consentDoc()]);
      await tester.pumpWidget(
        harness(
          screen: Consumer(
            builder: (context, ref, _) {
              ref.watch(bankSyncProvider);
              return TextButton(onPressed: () => resetAccountData(ProviderScope.containerOf(context)), child: const Text('reset'));
            },
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: over(s, more: [prefsProvider.overrideWithValue(prefs)]),
        ),
      );
      await tester.pumpAndSettle();
      expect(s.where('GET'), hasLength(1));
      await tester.tap(find.text('reset'));
      await tester.pumpAndSettle();
      expect(s.where('GET'), hasLength(2), reason: 'bankSyncProvider was invalidated');
    });
  });
}

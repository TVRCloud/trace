import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> linkedDoc({String id = 'l1', String bank = 'HDFC Bank', String? last4 = '1234', String? mapped, String? until}) => {
  'id': id,
  'bankName': bank,
  'last4': last4,
  'mappedAccountId': mapped,
  'syncedUntil': until,
};

Map<String, Object?> consentDoc({
  String id = 'c1',
  String status = 'active',
  String? lastSyncAt,
  String? lastError,
  List<Map<String, Object?>>? linked,
}) => {
  'id': id,
  'provider': 'sandbox',
  'status': status,
  'createdAt': '2026-10-01T10:00:00.000Z',
  'expiresAt': '2027-10-01T10:00:00.000Z',
  'lastSyncAt': lastSyncAt,
  'lastError': lastError,
  'linkedAccounts': linked ?? [linkedDoc()],
};

typedef Call = ({String method, String path, Object? body, String? key});

/// A small in-memory stand-in for `/api/integrations/aa`, shaped like the server contract.
class FakeAaServer {
  FakeAaServer({this.configured = true, this.provider = 'sandbox', List<Map<String, Object?>>? consents})
    : consents = [
        for (final c in consents ?? <Map<String, Object?>>[]) {...c},
      ];
  bool configured;
  String? provider;
  final List<Map<String, Object?>> consents;
  final calls = <Call>[];

  /// Thrown by the next call whose path ends with this suffix (once).
  final fail = <String, Object>{};
  String? redirectUrl = 'https://aa.example/consent?session=SECRET';
  Map<String, Object?> syncAnswer = {
    'consentId': 'c1',
    'status': 'active',
    'fetched': 5,
    'created': 3,
    'updated': 0,
    'duplicates': 2,
    'queued': 0,
    'skippedCurrency': 0,
    'skippedInvalid': 0,
    'unmappedAccounts': 0,
    'partial': false,
  };
  bool providerRevoked = true;
  Completer<void>? hold;

  /// Holds the answer to creating a link until completed.
  Completer<void>? holdCreate;

  /// Answers a refresh as `{consent}` instead of bare.
  bool wrapRefresh = false;

  Iterable<Call> where(String method, [String? contains]) => calls.where((c) => c.method == method && (contains == null || c.path.contains(contains)));

  Map<String, Object?> _find(String id) => consents.firstWhere((c) => c['id'] == id);

  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(idempotencyKey, isNotNull, reason: 'every write carries an idempotency key');
    }
    for (final e in fail.entries.toList()) {
      if (path.endsWith(e.key)) {
        fail.remove(e.key);
        throw e.value;
      }
    }
    if (hold != null && path.endsWith('/sync')) await hold!.future;
    final parts = path.split('/');
    if (method == 'GET') {
      return {
        'configured': configured,
        'provider': provider,
        'consents': [
          for (final c in consents) {...c},
        ],
      };
    }
    if (!configured) {
      throw const ApiException(code: 'AA_NOT_CONFIGURED', message: 'no provider', status: 503);
    }
    if (path.endsWith('/consents')) {
      if (holdCreate != null) await holdCreate!.future;
      final c = consentDoc(id: 'c${consents.length + 1}', status: 'pending', linked: []);
      consents.insert(0, c);
      return {'consent': c, 'redirectUrl': redirectUrl};
    }
    if (path.endsWith('/refresh')) {
      final c = _find(parts[parts.length - 2]);
      return wrapRefresh ? {'consent': {...c}} : {...c};
    }
    if (method == 'PATCH') {
      final c = _find(parts[parts.indexOf('consents') + 1]);
      final linked = parts.last;
      for (final l in (c['linkedAccounts']! as List).cast<Map<String, Object?>>()) {
        if (l['id'] == linked) l['mappedAccountId'] = (body! as Map)['accountId'];
      }
      return {'consent': {...c}};
    }
    if (path.endsWith('/sync')) {
      final c = _find(parts[parts.length - 2]);
      c['lastSyncAt'] = '2026-10-25T10:00:00.000Z';
      return {'sync': syncAnswer};
    }
    if (path.endsWith('/revoke')) {
      final c = _find(parts[parts.length - 2]);
      c['status'] = 'revoked';
      return {'consent': {...c}, 'providerRevoked': providerRevoked};
    }
    throw StateError('unexpected $method $path');
  }
}

class FakeLauncher {
  final opened = <Uri>[];
  bool result = true;
  bool throws = false;
  Future<bool> call(Uri uri) async {
    opened.add(uri);
    if (throws) throw StateError('no activity');
    return result;
  }
}


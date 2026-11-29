import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// Where a bank link is, as the server reports it.
enum ConsentStatus {
  /// Made, waiting for the person to approve it at their bank.
  pending('pending'),
  active('active'),

  /// The bank or the person paused it; nothing is read until it resumes.
  paused('paused'),
  revoked('revoked'),
  expired('expired'),
  failed('failed'),

  /// A word this app does not know yet (a newer server).
  unknown('unknown');

  const ConsentStatus(this.wire);
  final String wire;

  static ConsentStatus parse(Object? v) {
    for (final s in values) {
      if (s.wire == v) return s;
    }
    return ConsentStatus.unknown;
  }

  /// Still counts toward the limit of live links and can be revoked.
  bool get live => this == pending || this == active || this == paused;
}

/// One bank account the person shared through a link. [mappedAccountId] is the app account its rows go into; with
/// none, the server never reads it.
class LinkedAccount {
  const LinkedAccount({required this.id, required this.bankName, this.last4, this.mappedAccountId, this.syncedUntil});
  final String id;
  final String bankName;
  final String? last4;
  final String? mappedAccountId;

  /// Rows are in the app up to this moment.
  final DateTime? syncedUntil;

  bool get mapped => mappedAccountId != null;

  factory LinkedAccount.fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return LinkedAccount(
      id: id,
      bankName: _text(j['bankName']) ?? 'Bank account',
      last4: _text(j['last4']),
      mappedAccountId: _text(j['mappedAccountId']),
      syncedUntil: _date(j['syncedUntil']),
    );
  }
}

/// One consent (bank link) from `/api/integrations/aa`. The provider's own handle is never sent.
class AaConsent {
  const AaConsent({
    required this.id,
    required this.provider,
    required this.status,
    this.createdAt,
    this.expiresAt,
    this.lastSyncAt,
    this.lastError,
    this.linkedAccounts = const [],
  });
  final String id;
  final String provider;
  final ConsentStatus status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? lastSyncAt;
  final String? lastError;
  final List<LinkedAccount> linkedAccounts;

  bool get live => status.live;
  bool get hasMapped => linkedAccounts.any((a) => a.mapped);

  factory AaConsent.fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final linked = j['linkedAccounts'];
    return AaConsent(
      id: id,
      provider: _text(j['provider']) ?? '',
      status: ConsentStatus.parse(j['status']),
      createdAt: _date(j['createdAt']),
      expiresAt: _date(j['expiresAt']),
      lastSyncAt: _date(j['lastSyncAt']),
      lastError: _text(j['lastError']),
      linkedAccounts: linked is List
          ? [
              for (final a in linked)
                if (a is Map) LinkedAccount.fromJson(a.cast<String, dynamic>()),
            ]
          : const [],
    );
  }
}

/// `GET /aa`: whether the server has a provider at all, and the newest links.
class AaOverview {
  const AaOverview({required this.configured, this.provider, this.consents = const []});
  final bool configured;
  final String? provider;
  final List<AaConsent> consents;

  /// The sandbox provider answers with made-up bank data: for testing the flow, not a real bank.
  bool get sandbox => provider == 'sandbox';

  int get liveCount => consents.where((c) => c.live).length;

  AaOverview withConsent(AaConsent consent) {
    final i = consents.indexWhere((c) => c.id == consent.id);
    return AaOverview(
      configured: configured,
      provider: provider,
      consents: i < 0 ? [consent, ...consents] : [for (final c in consents) c.id == consent.id ? consent : c],
    );
  }

  factory AaOverview.fromJson(Map<String, dynamic> j) {
    final list = j['consents'];
    return AaOverview(
      configured: j['configured'] == true,
      provider: _text(j['provider']),
      consents: list is List
          ? [
              for (final c in list)
                if (c is Map) AaConsent.fromJson(c.cast<String, dynamic>()),
            ]
          : const [],
    );
  }
}

/// A new link. [redirectUrl] is the provider's consent page, sent once: a replayed request gets null.
///
/// Deliberately no `toString`, and never stored: the address carries the person's consent session.
class AaLink {
  const AaLink({required this.consent, this.redirectUrl});
  final AaConsent consent;
  final String? redirectUrl;
}

/// What one sync read, in counts.
class AaSyncResult {
  const AaSyncResult({
    required this.status,
    this.fetched = 0,
    this.created = 0,
    this.updated = 0,
    this.duplicates = 0,
    this.queued = 0,
    this.skippedCurrency = 0,
    this.skippedInvalid = 0,
    this.unmappedAccounts = 0,
    this.partial = false,
    this.failed = false,
    this.skipped = false,
  });
  final String status;
  final int fetched;
  final int created;
  final int updated;
  final int duplicates;

  /// Rows held back for the Review inbox.
  final int queued;
  final int skippedCurrency;
  final int skippedInvalid;
  final int unmappedAccounts;

  /// A limit stopped the read; the next sync carries on.
  final bool partial;

  /// The server reported an error for this read (its text is not shown).
  final bool failed;

  /// The server chose not to read (nothing to do right now).
  final bool skipped;

  /// The server found the link no longer active (ended at the bank, expired, paused or unknown there), so nothing was read.
  bool get linkEnded => const {'expired', 'revoked', 'failed', 'paused'}.contains(status);

  factory AaSyncResult.fromJson(Map<String, dynamic> j) {
    int n(Object? v) => v is num ? v.toInt() : 0;
    final error = j['error'];
    final skipped = j['skipped'];
    return AaSyncResult(
      status: _text(j['status']) ?? '',
      fetched: n(j['fetched']),
      created: n(j['created']),
      updated: n(j['updated']),
      duplicates: n(j['duplicates']),
      queued: n(j['queued']),
      skippedCurrency: n(j['skippedCurrency']),
      skippedInvalid: n(j['skippedInvalid']),
      unmappedAccounts: n(j['unmappedAccounts']),
      partial: j['partial'] == true,
      failed: (error != null && error != false && error != '') || j['status'] == 'failed' || j['status'] == 'error',
      skipped: skipped != null && skipped != false && skipped != '',
    );
  }
}

/// What ending a link answered. [providerRevoked] false means the provider did not confirm, so the person may need to
/// withdraw consent at their bank too.
class AaRevokeResult {
  const AaRevokeResult({required this.consent, required this.providerRevoked});
  final AaConsent consent;
  final bool providerRevoked;
}

/// The server has a framework but no provider set up: every route but `GET /aa` answers 503 `AA_NOT_CONFIGURED`.
bool isAaNotConfigured(Object error) => error is ApiException && error.code == 'AA_NOT_CONFIGURED';

/// Bank sync through an Account Aggregator, over `/api/integrations/aa`. An older server answers 404 (the caller
/// shows "update the server"); a server with no provider answers `configured: false` and 503 on the rest.
class AaApi {
  AaApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/aa';

  /// The newest 20 links and whether the server has a provider.
  Future<AaOverview> overview() async => AaOverview.fromJson(_map(await _call('GET', _base)));

  /// Starts a link. 409 with reason `limit` at five live links; 502 `AA_PROVIDER_ERROR` when the provider cannot be
  /// reached. A request replayed with the same [idempotencyKey] answers without the address.
  Future<AaLink> createConsent({required String idempotencyKey}) async {
    final m = _map(await _call('POST', '$_base/consents', idempotencyKey: idempotencyKey));
    final url = m['redirectUrl'];
    return AaLink(consent: AaConsent.fromJson(_map(m['consent'])), redirectUrl: url is String && url.isNotEmpty ? url : null);
  }

  /// Reads the link's status and fills in its accounts. Safe to repeat.
  Future<AaConsent> refresh(String id, {required String idempotencyKey}) async =>
      _consentOf(_map(await _call('POST', '$_base/consents/$id/refresh', idempotencyKey: idempotencyKey)));

  /// The consent, whether the server wraps it as `{consent}` or sends it bare.
  static AaConsent _consentOf(Map<String, dynamic> m) => AaConsent.fromJson(_map(m['consent'] ?? m));

  /// Points a linked account at one of the person's accounts, or at none ([accountId] null). 404 means that account
  /// is not theirs; 409 that another linked account already feeds it.
  Future<AaConsent> mapAccount(String consentId, String linkedId, String? accountId, {required String idempotencyKey}) async {
    final m = _map(
      await _call('PATCH', '$_base/consents/$consentId/accounts/$linkedId', body: {'accountId': accountId}, idempotencyKey: idempotencyKey),
    );
    return AaConsent.fromJson(_map(m['consent'] ?? m));
  }

  /// Reads new rows now. 429 (with `retryAfterSeconds`) inside five minutes of the last read, 409 when the link is
  /// not active.
  Future<AaSyncResult> sync(String id, {required String idempotencyKey}) async {
    final m = _map(await _call('POST', '$_base/consents/$id/sync', idempotencyKey: idempotencyKey));
    return AaSyncResult.fromJson(_map(m['sync'] ?? m));
  }

  Future<AaRevokeResult> revoke(String id, {required String idempotencyKey}) async {
    final m = _map(await _call('POST', '$_base/consents/$id/revoke', idempotencyKey: idempotencyKey));
    return AaRevokeResult(consent: AaConsent.fromJson(_map(m['consent'])), providerRevoked: m['providerRevoked'] == true);
  }

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }
}

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

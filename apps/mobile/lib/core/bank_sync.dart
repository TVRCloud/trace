import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/aa_api.dart';
import 'api/idempotency.dart';
import 'providers.dart';

final aaApiProvider = Provider<AaApi>((ref) => AaApi(ref.watch(reviewApiProvider).call));

/// Opens a web address in the phone's own browser; false when nothing could open it. A seam so tests do not need a
/// platform, and so the one place that leaves the app is easy to find.
typedef ExternalLauncher = Future<bool> Function(Uri uri);

final externalLauncherProvider = Provider<ExternalLauncher>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Only a secure web address is ever opened: the address comes from the server and carries the person's consent
/// session, so anything else (another scheme, plain http, no host) is refused.
Uri? safeConsentUri(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return uri;
}

/// The bank links and whether the server has a provider. Auto-disposed and refreshed by the `aa` realtime event
/// while a Bank sync screen is open; wiped on Disconnect (`resetAccountData`).
///
/// Every answer that changes a link replaces that link in the list, so the screen shows what the server holds.
class BankSyncNotifier extends AsyncNotifier<AaOverview> {
  @override
  Future<AaOverview> build() => ref.watch(aaApiProvider).overview();

  AaApi get _api => ref.read(aaApiProvider);

  /// Reads the list again without dropping what is on screen when it fails.
  Future<void> refresh() async {
    final next = await AsyncValue.guard(() => _api.overview());
    if (!ref.mounted) return;
    if (next.hasValue || !state.hasValue) state = next;
  }

  void _put(AaConsent consent) {
    final now = state.value;
    if (now != null) state = AsyncData(now.withConsent(consent));
  }

  /// Makes a link. The caller opens the returned address and does not keep it. [key] is one per tap, so a retry after
  /// a dropped answer applies once (the replay then has no address: start a new link).
  Future<AaLink> link({String? key}) async {
    final made = await _api.createConsent(idempotencyKey: key ?? newIdempotencyKey());
    if (ref.mounted) _put(made.consent);
    return made;
  }

  /// Reads the link's status (after the person comes back from their bank) and its accounts.
  Future<AaConsent> refreshConsent(String id) async {
    final consent = await _api.refresh(id, idempotencyKey: newIdempotencyKey());
    if (ref.mounted) _put(consent);
    return consent;
  }

  Future<AaConsent> mapAccount(String consentId, String linkedId, String? accountId, {String? key}) async {
    final consent = await _api.mapAccount(consentId, linkedId, accountId, idempotencyKey: key ?? newIdempotencyKey());
    if (ref.mounted) _put(consent);
    return consent;
  }

  /// Reads new rows now, then loads the list again for the new "last sync" time.
  Future<AaSyncResult> sync(String id, {String? key}) async {
    final result = await _api.sync(id, idempotencyKey: key ?? newIdempotencyKey());
    if (ref.mounted) await refresh();
    return result;
  }

  Future<AaRevokeResult> revoke(String id, {String? key}) async {
    final result = await _api.revoke(id, idempotencyKey: key ?? newIdempotencyKey());
    if (ref.mounted) _put(result.consent);
    return result;
  }
}

final bankSyncProvider = AsyncNotifierProvider.autoDispose<BankSyncNotifier, AaOverview>(BankSyncNotifier.new);

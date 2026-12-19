import '../telemetry/reporter.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/account_reset.dart';
import '../api/api_error.dart';
import '../dates.dart';
import '../home.dart';
import '../legal.dart';
import '../native/capture_native.dart';
import '../offline/drafts.dart';
import '../offline/pending_writes.dart';
import '../prefs.dart';
import '../private_files.dart';
import '../providers.dart';
import '../push.dart';
import 'auth_api.dart';
import 'trace_config.dart';

const _kUser = 'pref.user.v1';

/// What Profile shows about the person: remembered on the phone from the last sign-in or session check, so it is there
/// offline. Never holds the cookie.
class SignedInUserState extends Notifier<SignedInUser?> {
  @override
  SignedInUser? build() {
    final raw = ref.read(prefsProvider)?.getString(_kUser);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      return j is Map<String, dynamic> ? SignedInUser.fromJson(j) : null;
    } on FormatException {
      return null;
    }
  }

  void set(SignedInUser? u) {
    state = u;
    final prefs = ref.read(prefsProvider);
    if (u == null) {
      unawaited(prefs?.remove(_kUser));
    } else {
      unawaited(
        prefs?.setString(
          _kUser,
          jsonEncode({
            'id': u.id,
            'name': u.name,
            'email': u.email,
            'role': u.role,
            'emailVerified': u.emailVerified,
          }),
        ),
      );
    }
  }
}

final signedInUserProvider = NotifierProvider<SignedInUserState, SignedInUser?>(
  SignedInUserState.new,
);

/// Test seam: the Better Auth client (sign-in, sign-up, email check, session check, sign-out).
final authApiProvider = Provider<AuthApi>((ref) => AuthApi(baseUrl: apiUrl));

/// Sends the verify-email link again to [email] (Profile's "Verify your email"). The cookie is read for this one
/// request and not kept. Throws [ApiException] (429 with `retryAfterSeconds`, NETWORK, NOT_CONNECTED). Test seam.
final verificationSenderProvider = Provider<Future<void> Function(String email)>(
  (ref) => (email) async {
    final cookie = (await ref.read(authSourceProvider).header())?.authorization;
    if (cookie == null || cookie.isEmpty) {
      throw const ApiException(code: 'NOT_CONNECTED', message: '');
    }
    await ref
        .read(authApiProvider)
        .sendVerificationEmail(cookie: cookie, email: email, callbackUrl: verifyEmailCallbackUri.toString());
  },
);

/// True when the server refused a resend because the address is verified already (confirmed on the web while the
/// phone still had the old user). The server answers 400 `{"code":"EMAIL_ALREADY_VERIFIED"}`; the message is a
/// fallback for a server that sends no code.
bool isAlreadyVerified(ApiException e) =>
    e.code == 'EMAIL_ALREADY_VERIFIED' || e.message.toLowerCase().contains('already verified');

/// A plain line the sign-in screen shows once ("Your session ended. Sign in again."), then forgets.
class SessionNotice extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? v) => state = v;
}

final sessionNoticeProvider = NotifierProvider<SessionNotice, String?>(
  SessionNotice.new,
);

/// Bumped when any API call answers 401 while signed in; the app root reacts by signing out (see `TraceApp`).
class UnauthorizedTick extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final unauthorizedTickProvider = NotifierProvider<UnauthorizedTick, int>(
  UnauthorizedTick.new,
);

const sessionEndedNotice = 'Your session ended. Sign in again.';

/// Shown instead when saves are still waiting: signing in again as the same person sends them.
const sessionEndedWithSavesNotice = 'Your session ended. Sign in again to send your waiting entries.';

/// The id of the person whose waiting saves and drafts were kept when the session ended on its own. Only an id, never
/// the cookie or any value.
const _kSavesOwner = 'pref.savesOwner.v1';

/// When the kept saves were left (ms since epoch, stored with the owner id). Kept saves and drafts expire
/// [keptSavesTtl] after it.
const _kSavesEndedAt = 'pref.savesEndedAt.v1';

/// How long saves and drafts stay encrypted on the phone after a session ended on its own (ADR 0032). The server answers
/// "no session" both for a revoked and an expired one, so the limit applies to both.
const keptSavesTtl = Duration(hours: 72);

/// Wipes the saves, drafts and owner stamps kept for a person who has not signed in again; the encrypted blobs go with
/// their key. Used by the expiry and by the sign-in screen's "Forget waiting entries".
Future<void> forgetKeptSaves(ProviderContainer container) async {
  final prefs = container.read(prefsProvider);
  await container.read(pendingWritesProvider.notifier).wipe();
  await container.read(draftStoreProvider).wipe();
  await prefs?.remove(_kSavesOwner);
  await prefs?.remove(_kSavesEndedAt);
  await prefs?.remove(listOwnerKey);
  if (container.read(sessionNoticeProvider) == sessionEndedWithSavesNotice) {
    container.read(sessionNoticeProvider.notifier).set(null);
  }
}

/// At app start: kept saves older than [keptSavesTtl] are wiped. Kept saves with no stamp (left by an older build) are
/// stamped now, so they expire too. The clock is [clockProvider] so tests can move it.
Future<void> expireKeptSaves(ProviderContainer container) async {
  final prefs = container.read(prefsProvider);
  if (prefs == null || _nonEmpty(prefs.getString(_kSavesOwner)) == null) return;
  final now = container.read(clockProvider)();
  final at = prefs.getInt(_kSavesEndedAt);
  if (at == null) {
    await prefs.setInt(_kSavesEndedAt, now.millisecondsSinceEpoch);
    return;
  }
  if (now.millisecondsSinceEpoch - at >= keptSavesTtl.inMilliseconds) await forgetKeptSaves(container);
}

/// A finished sign-in or sign-up: keep the cookie in native encrypted storage, start over for this account (nothing of
/// a previous one stays), remember who it is and open the app (the router leaves the auth screens when the session
/// turns true).
///
/// Takes the [ProviderContainer] (taken before the first await): ending the auth screen must not stop the clean-up.
Future<void> completeSignIn(ProviderContainer container, SignIn result) async {
  final native = container.read(captureNativeProvider);
  final homeCache = container.read(homeCacheProvider);
  final pending = container.read(pendingWritesProvider.notifier);
  final drafts = container.read(draftStoreProvider);
  // Push set up for another account ends before this one's cookie is stored: a different account starts with it off.
  await container.read(pushServiceProvider).beforeSignIn(result.user.id);
  await native.setCredentials(apiUrl, result.cookie);
  // Right away: the old cookie header is cached in `authSourceProvider` and the client is built on it.
  container.invalidate(authSourceProvider);
  container.invalidate(reviewApiProvider);
  await homeCache.clear();
  // Nothing saved for a previous account is sent under this one; the same person's kept saves (the session ended on
  // its own) stay and go out below.
  final prefs = container.read(prefsProvider);
  final keptFor = prefs?.getString(_kSavesOwner);
  final sameOwner = keptFor != null && keptFor.isNotEmpty && keptFor == result.user.id;
  if (!sameOwner) {
    await pending.wipe();
    await drafts.wipe();
  }
  await prefs?.remove(_kSavesOwner);
  await prefs?.remove(_kSavesEndedAt);
  if (!sameOwner) await prefs?.remove(listOwnerKey);
  resetAccountData(container);
  container.read(signedInUserProvider.notifier).set(result.user);
  setTelemetryUser(result.user.id);
  container.read(sessionNoticeProvider.notifier).set(null);
  container.read(sessionProvider.notifier).set(true);
  // Never holds the screen up.
  unawaited(container.read(privateFilesWiperProvider)());
  if (sameOwner) unawaited(pending.resume());
  // Phone notifications left on across an ended session: send the token for this sign-in.
  unawaited(container.read(pushServiceProvider).sync(force: true));
}

/// The re-auth sheet signed in again (states.md section 8): the same person keeps everything (open sheets, pending
/// writes, drafts, the screen they were on) and the new cookie is stored in place, without rebuilding the API client,
/// so the call that failed can be sent again. Someone else signing in is a new account: [completeSignIn] wipes.
/// The owner is the remembered user, else the owner stamped with the saves. With no owner at all and saves waiting
/// (or not readable), nothing is assumed: [confirmSend] asks "Send N waiting entries to this account?" (N null while the
/// list is unread); without an answer of yes the saves go like another person's.
/// Returns true when it was the same person.
Future<bool> reauthenticate(
  ProviderContainer container,
  SignIn result, {
  Future<bool> Function(int? count)? confirmSend,
}) async {
  final prefs = container.read(prefsProvider);
  final pending = container.read(pendingWritesProvider.notifier);
  final current = container.read(signedInUserProvider);
  String? owner = current != null && current.id.isNotEmpty ? current.id : null;
  owner ??= _nonEmpty(prefs?.getString(_kSavesOwner)) ?? _nonEmpty(prefs?.getString(listOwnerKey));
  if (owner != null && owner != result.user.id) {
    await completeSignIn(container, result);
    return false;
  }
  if (owner == null) {
    await pending.load();
    final known = pending.isLoaded;
    final count = container.read(pendingWritesProvider).length;
    if (!known || count > 0) {
      final ok = confirmSend != null && await confirmSend(known ? count : null);
      if (!ok) {
        await completeSignIn(container, result);
        return false;
      }
      await prefs?.setString(listOwnerKey, result.user.id);
    }
  }
  // Same person here, but a half-set-up push for anyone else is undone before the new cookie is stored.
  await container.read(pushServiceProvider).beforeSignIn(result.user.id);
  await container.read(captureNativeProvider).setCredentials(apiUrl, result.cookie);
  final auth = container.read(authSourceProvider);
  if (auth is NativeAuth) auth.reload();
  container.read(signedInUserProvider.notifier).set(result.user);
  container.read(sessionNoticeProvider.notifier).set(null);
  // The background job stops on a 401 and stays stopped until told: send what waited.
  unawaited(container.read(pendingWritesProvider.notifier).resume());
  unawaited(container.read(pushServiceProvider).sync(force: true));
  return true;
}

String? _nonEmpty(String? v) => v == null || v.isEmpty ? null : v;

/// Ends the session on this phone: no request goes out with the old cookie from the first step, capture is switched
/// off, the cookie is removed from native storage, everything held about the account is dropped and the server is told
/// (best effort, short wait). Returns false when the phone could not clear the cookie; the app is then put back as it
/// was. [notice] is shown once on the sign-in screen. Same order as the old Disconnect (see `docs/feature-map.md`).
Future<bool> endSession(
  ProviderContainer container, {
  String? notice,
  bool tellServer = true,
  bool keepSaves = false,
}) async {
  final native = container.read(captureNativeProvider);
  final homeCache = container.read(homeCacheProvider);
  final api = container.read(authApiProvider);
  final pending = container.read(pendingWritesProvider.notifier);
  final drafts = container.read(draftStoreProvider);
  // The session ended on its own (not the person's own sign-out): saves still waiting stay, encrypted, for the same
  // person to send after signing in again. Only with a known owner; otherwise they cannot be told apart from another
  // account's, so they go.
  String? keepFor;
  var unreadUnowned = false;
  if (keepSaves) {
    final prefs = container.read(prefsProvider);
    final signedIn = container.read(signedInUserProvider)?.id;
    final id = signedIn != null && signedIn.isNotEmpty ? signedIn : _nonEmpty(prefs?.getString(listOwnerKey));
    await pending.load();
    // A list that could not be read is never taken for an empty one: it stays for its owner, and the next read
    // (`resume` after signing in) tries again.
    final unread = !pending.isLoaded;
    final drafted = drafts.hasAny;
    final waiting = unread || container.read(pendingWritesProvider).isNotEmpty || drafted;
    if (id != null) {
      if (waiting) keepFor = id;
    } else if (unread) {
      unreadUnowned = true;
    }
  }
  // Phone notifications (ADR 0038): the server forgets this phone (it needs the session, so first), then Firebase
  // forgets the token, then the flag goes. Skipped when the session only ended on its own (`keepSaves`): the same
  // person signs in again and the token is sent then. Never holds the sign-out up for long (each step has a timeout).
  if (!keepSaves) {
    await container.read(pushServiceProvider).teardownForSignOut(tellServer: tellServer);
  }
  // The cookie for the server's sign-out, read before the auth source goes quiet.
  String? cookie;
  if (tellServer) {
    try {
      cookie =
          (await container.read(authSourceProvider).header())?.authorization;
    } on Object {
      cookie = null;
    }
  }
  container.read(disconnectingProvider.notifier).set(true);
  container.read(sessionProvider.notifier).set(false);
  container.invalidate(authSourceProvider);
  container.invalidate(reviewApiProvider);
  try {
    await native.toggleChannel(CaptureChannel.sms, false);
    await native.toggleChannel(CaptureChannel.notification, false);
    await native.clearCredentials();
  } on Object {
    container.read(disconnectingProvider.notifier).set(false);
    container.read(sessionProvider.notifier).set(true);
    container.invalidate(authSourceProvider);
    container.invalidate(reviewApiProvider);
    return false;
  }
  container.read(disconnectingProvider.notifier).set(false);
  container.read(sessionNoticeProvider.notifier).set(keepFor != null ? sessionEndedWithSavesNotice : notice);
  container.read(signedInUserProvider.notifier).set(null);
  final prefs = container.read(prefsProvider);
  if (keepFor != null) {
    await prefs?.setString(_kSavesOwner, keepFor);
    await prefs?.setInt(_kSavesEndedAt, container.read(clockProvider)().millisecondsSinceEpoch);
  } else {
    await prefs?.remove(_kSavesOwner);
    await prefs?.remove(_kSavesEndedAt);
  }
  setTelemetryUser(null);
  if (cookie != null && cookie.isNotEmpty) {
    unawaited(
      api
          .signOut(cookie)
          .timeout(const Duration(seconds: 5))
          .then((_) {}, onError: (_) {}),
    );
  }
  await homeCache.clear();
  container.invalidate(homeRefreshErrorProvider);
  // Saves waiting for the connection and unsaved sheets belong to the account: they go with it, unless the session
  // only ended and the same person is asked to sign in again (they stay encrypted on the phone).
  if (keepFor == null) {
    // An unread list with no known owner is left in the file untouched; a sign-in that is not the same person
    // wipes it.
    if (!unreadUnowned) await pending.wipe();
    await drafts.wipe();
  }
  resetAccountData(container);
  await container.read(privateFilesWiperProvider)();
  return true;
}

/// At start-up with a stored cookie: ask the server whether it is still good. A network failure or a server problem
/// keeps the session (the person may be offline); a clear "no session" signs out with a plain note.
Future<void> validateStoredSession(ProviderContainer container) async {
  try {
    final h = await container.read(authSourceProvider).header();
    if (h == null) return;
    final user = await container
        .read(authApiProvider)
        .currentUser(h.authorization)
        .timeout(const Duration(seconds: 6));
    if (user == null) {
      await endSession(
        container,
        notice: sessionEndedNotice,
        tellServer: false,
        keepSaves: true,
      );
    } else {
      container.read(signedInUserProvider.notifier).set(user);
      setTelemetryUser(user.id);
      // The session is good: the background job may have stopped on an earlier 401, so send what waits.
      unawaited(container.read(pendingWritesProvider.notifier).resume());
      // Phone notifications: this phone's token, at most once a day.
      unawaited(container.read(pushServiceProvider).sync());
    }
  } on ApiException catch (e) {
    if (e.isUnauthorized) {
      await endSession(
        container,
        notice: sessionEndedNotice,
        tellServer: false,
        keepSaves: true,
      );
    }
  } on Object {
    // Offline, slow, or anything else: keep the session.
  }
}

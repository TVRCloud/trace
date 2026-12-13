// Phone notifications (ADR 0038, release 2): whether push is on, registering this phone's Firebase token with the
// server, and what a tap on a notification opens. Firebase itself lives in Kotlin (`pigeons/push_api.dart`).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'api/notifications_api.dart';
import 'dates.dart';
import 'native/push_native.dart';
import 'notifications.dart';
import 'prefs.dart';
import 'auth/session.dart' show signedInUserProvider;

/// Real bridge in `main()` where the platform has push; a no-op (always unavailable) everywhere else and in tests.
final pushNativeProvider = Provider<PushNative>((ref) => const NoopPushNative());

const _kPushEnabled = 'pref.push.enabled.v1';
const _kPushSent = 'pref.push.sent.v1';

/// Whose sign-in push was set up for (the user id). Another account signing in starts with push off.
const _kPushOwner = 'pref.push.owner.v1';

/// Whether the person turned phone notifications on. Local to this phone and this sign-in: cleared on sign-out.
final pushEnabledProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(_kPushEnabled, false));

/// The token is sent again after this long, or at once when it changed.
const pushResendAfter = Duration(days: 1);

/// How the master row reads.
enum PushRowState {
  /// No Firebase values in this build, or no Google Play services on the phone.
  unavailable,
  off,
  on,

  /// Android has notifications off for Trace (or the prompt was refused for good): only system settings can change it.
  blocked,
}

class PushStatus {
  const PushStatus({required this.available, required this.permission, required this.enabled});
  final bool available;
  final PushPermission permission;
  final bool enabled;

  bool get canShow => permission == PushPermission.granted || permission == PushPermission.belowAndroid13;

  PushRowState get row {
    if (!available) return PushRowState.unavailable;
    if (permission == PushPermission.denied) return PushRowState.blocked;
    return enabled && canShow ? PushRowState.on : PushRowState.off;
  }
}

/// What the Settings rows read. Refreshed when the screen comes back from Android's settings.
final pushStatusProvider = FutureProvider.autoDispose<PushStatus>((ref) async {
  final native = ref.watch(pushNativeProvider);
  final enabled = ref.watch(pushEnabledProvider);
  if (!await native.isAvailable()) {
    return PushStatus(available: false, permission: PushPermission.denied, enabled: enabled);
  }
  return PushStatus(available: true, permission: await native.permissionState(), enabled: enabled);
});

/// How turning push on ended.
enum PushTurnOn { on, blocked, unavailable, failed }

/// A short stable mark of a token (FNV-1a, 32 bits): enough to see that it changed, and not the token. The token itself
/// never goes into preferences.
String tokenMark(String token) {
  var h = 0x811c9dc5;
  for (final b in token.codeUnits) {
    h = ((h ^ (b & 0xff)) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// Registers and removes this phone's push endpoint. Every call is best effort: push is a convenience and must never
/// break the app, sign-out or the screen. Nothing here logs a token.
class PushService {
  PushService(this._ref);
  final Ref _ref;

  PushNative get _native => _ref.read(pushNativeProvider);
  Future<void>? _syncing;

  ({String mark, DateTime at})? _lastSent() {
    final raw = _ref.read(prefsProvider)?.getString(_kPushSent);
    if (raw == null) return null;
    final i = raw.indexOf('@');
    final ms = i < 0 ? null : int.tryParse(raw.substring(i + 1));
    return ms == null ? null : (mark: raw.substring(0, i), at: DateTime.fromMillisecondsSinceEpoch(ms));
  }

  String? _userId() {
    final id = _ref.read(signedInUserProvider)?.id;
    return id == null || id.isEmpty ? null : id;
  }

  /// Native may show pushes for this person only; the owner is remembered with the flag.
  Future<void> _bindUser(String id) async {
    await _native.setUser(id);
    await _ref.read(prefsProvider)?.setString(_kPushOwner, id);
  }

  /// A sign-in is about to store its cookie. When push was set up for someone else, it is torn down first (the token
  /// goes, the flag goes, nothing is sent: that account's session is not this one), so the new account starts with
  /// push off.
  Future<void> beforeSignIn(String userId) async {
    final owner = _ref.read(prefsProvider)?.getString(_kPushOwner);
    if (!await _active()) return;
    if (owner == userId && _ref.read(pushEnabledProvider)) return;
    await _teardown(tellServer: false);
  }

  /// Push has left something behind: the flag, an owner, or a token native still holds (a setup that failed half way).
  Future<bool> _active() async {
    if (_ref.read(pushEnabledProvider) || _ref.read(prefsProvider)?.getString(_kPushOwner) != null) return true;
    try {
      return await _native.hasStoredToken();
    } on Object {
      return false;
    }
  }

  Future<void> _remember(String token) async {
    final ms = _ref.read(clockProvider)().millisecondsSinceEpoch;
    await _ref.read(prefsProvider)?.setString(_kPushSent, '${tokenMark(token)}@$ms');
  }

  /// After a good session check: when push is on and allowed, sends the token at most once a day, or at once when it
  /// changed (or [force]). Failures (offline, server down) are dropped; the next start tries again.
  Future<void> sync({bool force = false}) => _syncing ??= _sync(force).whenComplete(() => _syncing = null);

  Future<void> _sync(bool force) async {
    if (!_ref.read(pushEnabledProvider)) return;
    try {
      final native = _native;
      if (!await native.isAvailable()) return;
      final permission = await native.permissionState();
      if (permission != PushPermission.granted && permission != PushPermission.belowAndroid13) return;
      final user = _userId();
      if (user == null) return;
      final owner = _ref.read(prefsProvider)?.getString(_kPushOwner);
      if (owner != null && owner != user) {
        // Push belongs to someone else: this account starts with it off.
        await _teardown(tellServer: false);
        return;
      }
      await _bindUser(user);
      final token = await native.getToken();
      if (token == null || token.isEmpty) return;
      final sent = _lastSent();
      final now = _ref.read(clockProvider)();
      if (!force && sent != null && sent.mark == tokenMark(token) && now.difference(sent.at) < pushResendAfter) return;
      await _ref.read(notificationsApiProvider).registerEndpoint(token, await native.deviceLabel());
      await _remember(token);
    } on Object {
      // Best effort.
    }
  }

  /// The Settings switch: explain first (the screen's job), then this. Asks Android for permission when it still can,
  /// then registers the token. [PushTurnOn.blocked] when Android says no; [PushTurnOn.failed] when the server could not
  /// be reached (nothing is switched on then).
  Future<PushTurnOn> turnOn() async {
    final native = _native;
    try {
      if (!await native.isAvailable()) return PushTurnOn.unavailable;
      var permission = await native.permissionState();
      if (permission == PushPermission.notAsked) permission = await native.requestPermission();
      if (permission != PushPermission.granted && permission != PushPermission.belowAndroid13) return PushTurnOn.blocked;
      final user = _userId();
      if (user == null) return PushTurnOn.failed;
      await _bindUser(user);
      try {
        final token = await native.getToken().timeout(const Duration(seconds: 20));
        if (token == null || token.isEmpty) {
          await _teardown(tellServer: true);
          return PushTurnOn.unavailable;
        }
        await _ref
            .read(notificationsApiProvider)
            .registerEndpoint(token, await native.deviceLabel())
            .timeout(const Duration(seconds: 20));
        _ref.read(pushEnabledProvider.notifier).set(true);
        await _remember(token);
        return PushTurnOn.on;
      } on Object {
        // Half set up (a token, an owner, maybe a server row): undo all of it, so nothing is left to deliver.
        await _teardown(tellServer: true);
        return PushTurnOn.failed;
      }
    } on Object {
      return PushTurnOn.failed;
    }
  }

  /// The Settings switch off: the server forgets this phone, then Firebase forgets the token, then the flag goes.
  Future<void> turnOff() => _teardown(tellServer: true);

  /// Sign-out, Disconnect and Delete account: the same three steps, in this order, before the session is cleared (the
  /// request needs it). [tellServer] false when the session is already dead or the account is gone (the server removed
  /// its rows itself). Does nothing when push was never turned on.
  Future<void> teardownForSignOut({required bool tellServer}) async {
    if (!await _active()) return;
    await _teardown(tellServer: tellServer);
  }

  Future<void> _teardown({required bool tellServer}) async {
    if (tellServer) {
      try {
        await _ref.read(notificationsApiProvider).unregisterCurrent().timeout(const Duration(seconds: 4));
      } on Object {
        // Offline or the session is gone: the server drops the phone's row when the token is refused or pruned.
      }
    }
    try {
      await _native.deleteToken().timeout(const Duration(seconds: 5));
    } on Object {
      // Offline: native already forgot its copy, so nothing more is shown on this phone.
    }
    _ref.read(pushEnabledProvider.notifier).set(false);
    await _ref.read(prefsProvider)?.remove(_kPushSent);
    await _ref.read(prefsProvider)?.remove(_kPushOwner);
    try {
      await _native.setUser(null);
    } on Object {
      // Native forgot the mark with the token.
    }
  }
}

final pushServiceProvider = Provider<PushService>(PushService.new);

/// Where a tap on a notification goes: Home and Plan are tabs (`go`), the rest are pushed over them.
Future<void> openNotificationLink(GoRouter router, String link) async {
  final route = notificationRoute(link);
  if (notificationTabRoutes.contains(route)) {
    router.go(route);
  } else {
    await router.push(route);
  }
}

/// True once a tap on a push notification opened the app and its screen has not been shown yet. The app opens it when
/// it is unlocked and signed in (the lock screen comes first). Only an id and an app route travel from native.
class PushLaunchPending extends Notifier<bool> {
  String? id;
  String? link;

  @override
  bool build() => false;

  /// Asks native whether a notification tap opened the app (once per answer). Call on start, on every resume and when
  /// native says so.
  Future<void> check() async {
    PushOpened? opened;
    try {
      opened = await ref.read(pushNativeProvider).takeOpened();
    } on Object {
      return;
    }
    if (opened == null || opened.id.isEmpty) return;
    id = opened.id;
    link = opened.link;
    state = true;
  }

  void consume() {
    id = null;
    link = null;
    state = false;
  }
}

final pushLaunchProvider = NotifierProvider<PushLaunchPending, bool>(PushLaunchPending.new);

/// Marks the opened notification read (best effort: it may be a test, or gone) and moves the bell's dot.
Future<void> markOpenedRead(ProviderContainer container, String id) async {
  try {
    final api = container.read(notificationsApiProvider);
    await api.markRead(id);
    container.read(hasUnreadProvider.notifier).set(await api.hasUnread());
  } on Object {
    // The inbox shows it as it is.
  }
}

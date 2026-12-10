import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../prefs.dart';
import 'app_config.dart';

/// How the sign-in and sign-up screens look. The admin picks it in the web app (app control `auth_look`, ADR 0020);
/// the app reads it from the public `GET /api/config`. `dark` is the default when nothing is known yet.
enum AuthLook { dark, sheet }

/// A value from the server (or the cache) into a look; anything unknown is the default.
AuthLook parseAuthLook(Object? value) =>
    value == 'sheet' ? AuthLook.sheet : AuthLook.dark;

const _kAuthLook = 'pref.authLook.v1';

/// Test seam: how the app asks the server for the look. Null means "could not tell" (offline, slow, bad answer).
typedef AuthLookFetcher = Future<AuthLook?> Function();

final authLookFetcherProvider = Provider<AuthLookFetcher>(
  (ref) => () async {
    // One shared `GET /api/config` with the screenshot policy, kept a few minutes (audit H4).
    final config = await ref.read(appConfigProvider).get();
    if (config == null || !config.containsKey('auth_look')) return null;
    return parseAuthLook(config['auth_look']);
  },
);

/// The look to use. Starts from the last value saved on the phone (the default the very first time), is refreshed from
/// the server at start-up and on return to the app, and never blocks anything: a failed refresh keeps what it has.
/// The auth screens read it once when they open, so a change applies the next time they open, never mid-screen.
class AuthLookState extends Notifier<AuthLook> {
  @override
  AuthLook build() =>
      parseAuthLook(ref.read(prefsProvider)?.getString(_kAuthLook));

  Future<void> refresh() async {
    final fetched = await ref.read(authLookFetcherProvider)();
    if (fetched == null) return;
    state = fetched;
    unawaited(ref.read(prefsProvider)?.setString(_kAuthLook, fetched.name));
  }
}

final authLookProvider = NotifierProvider<AuthLookState, AuthLook>(
  AuthLookState.new,
);

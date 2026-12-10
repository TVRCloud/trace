import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_error.dart';
import '../providers.dart';

/// What the re-auth sheet came to.
enum ReauthOutcome {
  /// Signed in again as the same person: the failed call is sent once more.
  signedIn,

  /// The person chose Sign out (or signed in as someone else): the session was ended or replaced.
  signedOut,

  /// Closed without choosing: the call fails, nothing is wiped.
  dismissed,
}

/// Shows the re-auth sheet over the current route. [notFresh] is the `SESSION_NOT_FRESH` wording.
typedef ReauthPrompt = Future<ReauthOutcome> Function({required bool notFresh});

/// A 401 (or 403 `SESSION_NOT_FRESH`) no longer wipes the phone at once (states.md section 8): the person signs in
/// again over the screen they are on ("You've been signed out. Sign in to continue. Your changes are kept."), and the
/// call is sent again. Every call failing at the same time shares one sheet. Only an explicit sign-out (or the
/// start-up check finding no session at all) ends the session and wipes.
class ReauthCoordinator {
  ReauthCoordinator(this._ref, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Ref _ref;
  final DateTime Function() _clock;

  /// Set by the app root once there is a navigator to show the sheet on.
  ReauthPrompt? prompt;

  Future<bool>? _open;

  /// After the sheet is closed without choosing, background refreshes do not open it again for this long.
  static const quietFor = Duration(seconds: 30);
  DateTime? _quietUntil;

  Future<bool> handle(ApiException error) {
    final ask = prompt;
    if (ask == null || !_ref.read(sessionProvider) || _ref.read(disconnectingProvider)) return Future.value(false);
    final quiet = _quietUntil;
    if (quiet != null && _clock().isBefore(quiet)) return Future.value(false);
    return _open ??= () async {
      try {
        final outcome = await ask(notFresh: error.isSessionNotFresh);
        if (outcome == ReauthOutcome.dismissed) _quietUntil = _clock().add(quietFor);
        return outcome == ReauthOutcome.signedIn;
      } on Object {
        return false;
      } finally {
        _open = null;
      }
    }();
  }
}

final reauthCoordinatorProvider = Provider<ReauthCoordinator>((ref) => ReauthCoordinator(ref));

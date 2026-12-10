import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app is offline as far as it knows. A failed request is the truth (states.md section 4), not the
/// phone's network flag: a request that could not reach the server (network error or timeout) turns it on, and the
/// next answer of any kind from the server turns it off. Fed by the `reviewApiProvider` interceptor.
class Connectivity extends Notifier<bool> {
  @override
  bool build() => false;

  /// True when the app is offline.
  bool get offline => state;

  void failed() {
    if (!state) state = true;
  }

  void reached() {
    if (state) state = false;
  }
}

/// True while offline: the shell shows "You're offline. Showing saved data." and pending writes wait.
final connectivityProvider = NotifierProvider<Connectivity, bool>(
  Connectivity.new,
);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'native/alerts_native.dart';

/// Overridden in `main()` with the real bridge; tests and previews get one that does nothing.
final alertsNativeProvider = Provider<AlertsNative>(
  (ref) => const NoopAlertsNative(),
);

/// Phone notifications for alerts (Settings > Alerts on this phone). Native keeps the switch and does the polling;
/// this holds what the row shows.
class AlertsState {
  const AlertsState({this.on = false, this.denied = false, this.busy = false});

  /// Switched on and allowed by the phone.
  final bool on;

  /// The person asked for it and the phone said no: the row explains where to change that.
  final bool denied;
  final bool busy;

  AlertsState copyWith({bool? on, bool? denied, bool? busy}) => AlertsState(
    on: on ?? this.on,
    denied: denied ?? this.denied,
    busy: busy ?? this.busy,
  );
}

class AlertsController extends Notifier<AlertsState> {
  @override
  AlertsState build() {
    refresh();
    return const AlertsState();
  }

  AlertsNative get _native => ref.read(alertsNativeProvider);

  /// Asks native again (on open and when coming back from Android settings). A bridge error leaves it as it was.
  Future<void> refresh() async {
    try {
      final on = await _native.isEnabled();
      if (!ref.mounted) return;
      state = state.copyWith(on: on, denied: on ? false : state.denied);
    } catch (_) {}
  }

  /// Switches on (native asks for the permission when it must). Returns whether it ended up on.
  Future<bool> turnOn() async {
    state = state.copyWith(busy: true);
    var on = false;
    try {
      on = await _native.setEnabled(true);
    } catch (_) {}
    if (ref.mounted) state = AlertsState(on: on, denied: !on);
    return on;
  }

  Future<void> turnOff() async {
    state = const AlertsState();
    try {
      await _native.setEnabled(false);
    } catch (_) {}
  }
}

final alertsProvider = NotifierProvider<AlertsController, AlertsState>(
  AlertsController.new,
);

/// True once a tapped alert notification opened the app and the Alerts screen has not been shown yet. The app
/// opens it when it is unlocked and signed in, so a locked phone shows the lock screen first.
class AlertsLaunchPending extends Notifier<bool> {
  /// A tap older than this is not opened: the person would not expect a screen much later.
  static const maxAge = Duration(seconds: 30);

  DateTime? _since;

  @override
  bool build() => false;

  bool expired({DateTime? now}) {
    final since = _since;
    if (!state ||
        since == null ||
        (now ?? DateTime.now()).difference(since) <= maxAge) {
      return false;
    }
    consume();
    return true;
  }

  /// Asks native whether a notification opened the app (once per answer). Call on start and on every resume.
  Future<void> check() async {
    String? action;
    try {
      action = await ref.read(alertsNativeProvider).takeLaunchAction();
    } catch (_) {
      return;
    }
    if (action == 'alerts') {
      _since = DateTime.now();
      state = true;
    }
  }

  void consume() {
    _since = null;
    state = false;
  }
}

final alertsLaunchProvider = NotifierProvider<AlertsLaunchPending, bool>(
  AlertsLaunchPending.new,
);

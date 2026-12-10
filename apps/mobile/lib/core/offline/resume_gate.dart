/// When a return to the app may refresh from the server (audit H4). Only a real return from the background counts
/// (paused or hidden, then resumed; pulling down the notification shade or a system dialog only makes the app
/// inactive), and at most once per [minGap].
class ResumeGate {
  ResumeGate({
    this.minGap = const Duration(seconds: 90),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration minGap;
  final DateTime Function() _clock;

  bool _away = false;
  DateTime? _last;

  /// The app went to the background (paused, hidden or detached).
  void left() => _away = true;

  /// The app is back in front: true when this return should refresh.
  bool resumed() {
    if (!_away) return false;
    _away = false;
    final now = _clock();
    final last = _last;
    if (last != null && now.difference(last) < minGap) return false;
    _last = now;
    return true;
  }
}

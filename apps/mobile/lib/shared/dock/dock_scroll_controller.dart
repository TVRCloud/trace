import 'dart:async';

import 'package:flutter/widgets.dart';

/// Whether the dock is collapsed to its small pill. Fed with the scroll notifications of the shell body: it collapses
/// after a stretch of reading downward and expands again on the first scroll up, at the top or the end, after the
/// scrolling stopped for [idle], or when told to ([expand]: a tab change, a tap on the pill).
class DockScrollController extends ValueNotifier<bool> {
  DockScrollController() : super(false);

  /// How long the content must sit still before the dock comes back.
  static const idle = Duration(milliseconds: 1200);

  /// Downward travel before the dock collapses, so a small nudge does not.
  static const _collapseTravel = 48.0;

  /// Upward travel that brings it back at once.
  static const _expandTravel = 6.0;

  /// Off under "remove animations": the dock never collapses then.
  bool enabled = true;

  double _down = 0;
  Timer? _timer;

  /// Hand every scroll notification here. Only vertical, outermost scrollables count (a horizontal carousel or a
  /// list inside a sheet does not). Returns false so the notification keeps bubbling.
  bool onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    // A new drag starts a new stretch of reading.
    if (n is ScrollStartNotification) _down = 0;
    if (n is ScrollUpdateNotification) {
      final m = n.metrics;
      final d = n.scrollDelta ?? 0;
      final atTop = m.pixels <= m.minScrollExtent + 8;
      final atEnd = m.pixels >= m.maxScrollExtent - 8;
      final short = m.maxScrollExtent <= 0;
      // Any upward movement ends the stretch of downward reading, so jitter never adds up to a collapse.
      if (d < 0) _down = 0;
      if (atTop || atEnd || short || d < -_expandTravel) {
        expand();
      } else if (d > 0 && enabled) {
        _down += d;
        if (_down > _collapseTravel) _collapse();
      }
    }
    if (value) _restartTimer();
    return false;
  }

  void _collapse() {
    value = true;
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(idle, expand);
  }

  /// Back to the full bar.
  void expand() {
    _down = 0;
    _timer?.cancel();
    _timer = null;
    value = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/rendering.dart' show ScrollDirection;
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

  /// Upward travel after the end of a list before reading down may collapse again.
  static const _releaseEnd = 24.0;

  /// Off under "remove animations": the dock never collapses then.
  bool enabled = true;

  double _down = 0;
  double _up = 0;

  /// A finger is on the list or its fling is still running. Programmatic scrolls (jumpTo, animateTo, a restored
  /// position, ensureVisible) never set it, so they never collapse the dock.
  bool _user = false;

  /// Set when the end of a list expanded the dock: a bounce or a next page loading there must not collapse it again
  /// until the person has really scrolled back up.
  bool _blockedAtEnd = false;
  Timer? _timer;

  /// Hand every scroll notification here. Only vertical, outermost scrollables count (a horizontal carousel or a
  /// list inside a sheet does not). Returns false so the notification keeps bubbling.
  bool onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.idle) {
        _user = false;
        _down = 0;
        _up = 0;
        // Scrolling really ended: only now the countdown to the full bar starts.
        if (value) _restartTimer();
      } else {
        _user = true;
        _timer?.cancel();
        _timer = null;
      }
      return false;
    }
    if (n is ScrollStartNotification) {
      // A new drag starts a new stretch of reading.
      if (n.dragDetails != null) {
        _user = true;
        _down = 0;
        _up = 0;
        _timer?.cancel();
        _timer = null;
      }
      return false;
    }
    if (n is ScrollEndNotification) {
      // Drag into fling stays one scroll (no end between); an end is the scrolling really stopping.
      _user = false;
      if (value) _restartTimer();
      return false;
    }
    if (n is ScrollUpdateNotification) {
      if (!_user && n.dragDetails == null) return false;
      final m = n.metrics;
      final d = n.scrollDelta ?? 0;
      final atTop = m.pixels <= m.minScrollExtent + 8;
      final atEnd = m.pixels >= m.maxScrollExtent - 8;
      final short = m.maxScrollExtent <= 0;
      // Any upward movement ends the stretch of downward reading, so jitter never adds up to a collapse.
      if (d < 0) {
        _down = 0;
        _up += -d;
        if (_up >= _releaseEnd) _blockedAtEnd = false;
      } else if (d > 0) {
        _up = 0;
      }
      if (atEnd && !short) {
        _blockedAtEnd = true;
        expand();
      } else if (atTop || short || d < -_expandTravel) {
        expand();
      } else if (d > 0 && enabled && !_blockedAtEnd) {
        _down += d;
        if (_down > _collapseTravel) _collapse();
      }
    }
    return false;
  }

  void _collapse() {
    value = true;
    // The countdown starts when the scrolling ends, not while it goes on.
    _timer?.cancel();
    _timer = null;
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(idle, expand);
  }

  /// A tab change or a tap on the pill: back to the full bar and forget every scroll state of the page that was
  /// left (its fling may have been cut by the switch, its end block must not hold the next tab).
  void reset() {
    _blockedAtEnd = false;
    _user = false;
    _down = 0;
    _up = 0;
    expand();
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

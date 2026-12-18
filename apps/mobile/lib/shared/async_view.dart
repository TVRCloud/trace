import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/tokens.dart';
import 'error_text.dart';
import 'widgets/messages.dart';
import 'widgets/states.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// One data region of a screen, in every state (`docs/guidelines/states.md`, Loading, Errors, Slow network):
///
/// - **Value first.** Whatever has loaded stays on screen while it reloads and after a reload fails: a failed
///   refresh adds a line above it ("Couldn't refresh. Showing what was loaded." with Retry), never a skeleton or an
///   error in its place.
/// - **No flicker, no shift.** For the first 300 ms [loading] is laid out but invisible (it holds its height, never
///   `SizedBox.shrink`), then it shows; once shown it stays at least 500 ms. So the region is as tall in the first
///   frame as it will be while loading, and the skeleton fades in without moving anything.
/// - **Key change ([keepPrevious]).** A month or week arrow gives the region a new family key with no value yet.
///   With `keepPrevious: true` the last value stays, dimmed and not tappable (with a "Loading" semantics hint),
///   until the new one arrives; a skeleton only shows when there never was a value. An error on the new key shows
///   the error state as usual.
/// - **Slow.** After 5 s "Still loading. Your connection seems slow." is laid over the top of the skeleton (a live
///   region on a card surface); it never pushes the skeleton down.
/// - **Failed with nothing loaded.** [ErrorState] with the copy by cause and Retry (or [error] when given).
///
/// [loading] should be a `SkeletonRegion` (one "Loading" node, bars hidden). The slow line, the stale line and
/// the error are live regions, so a screen reader hears them when they appear.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    required this.loading,
    required this.onRetry,
    this.subject,
    this.error,
    this.keepPrevious = false,
  });

  final AsyncValue<T> value;
  final Widget Function(T value) data;
  final Widget loading;
  final VoidCallback onRetry;

  /// What this region holds, for the error title: "your accounts".
  final String? subject;

  /// Replaces the standard [ErrorState] when nothing has loaded (an older server, a not-found page).
  final Widget Function(Object error)? error;

  /// While a new key loads with no value, keep showing the last value of this region dimmed (see the class doc).
  /// Use it for regions driven by a month, week or filter key. Off: the skeleton shows instead, as on a first load.
  final bool keepPrevious;

  /// How much the kept value is dimmed while the next one loads.
  static const dimmedOpacity = 0.5;

  /// Nothing shows before this, so a fast answer never flashes a skeleton.
  static const delay = Duration(milliseconds: 300);

  /// A skeleton that has appeared stays at least this long.
  static const minShown = Duration(milliseconds: 500);

  /// After this the slow-connection line joins the skeleton.
  static const slowAfter = Duration(seconds: 5);

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  Timer? _delay;
  Timer? _hold;
  Timer? _slowTimer;
  bool _shown = false;
  bool _held = false;
  bool _slow = false;
  T? _previous;
  bool _hasPrevious = false;

  /// Nothing to show yet and something is on its way (a first load, or a retry after a failed one).
  bool get _waiting {
    final v = widget.value;
    return !v.hasValue && (v.isLoading || !v.hasError);
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(AsyncView<T> old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final v = widget.value;
    if (v.hasValue) {
      _previous = v.value;
      _hasPrevious = true;
    } else if (v.hasError && !v.isLoading) {
      // The new key failed: a retry must not bring back the value of another key.
      _previous = null;
      _hasPrevious = false;
    }
    if (_waiting) {
      _delay ??= Timer(AsyncView.delay, () {
        if (!mounted) return;
        setState(() {
          _shown = true;
          _held = false;
        });
        _hold?.cancel();
        _hold = Timer(AsyncView.minShown, () {
          if (!mounted) return;
          _held = true;
          if (!_waiting) setState(() => _shown = false);
        });
      });
      _slowTimer ??= Timer(AsyncView.slowAfter, () {
        if (mounted) setState(() => _slow = true);
      });
    } else {
      _delay?.cancel();
      _delay = null;
      _slowTimer?.cancel();
      _slowTimer = null;
      _slow = false;
      // Called from didUpdateWidget, before build: no setState needed.
      if (_shown && _held) _shown = false;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _hold?.cancel();
    _slowTimer?.cancel();
    super.dispose();
  }

  /// The skeleton, with the slow-connection line laid over its top edge (never above it), so the line appearing
  /// at 5 s moves nothing. It sits on a card surface and is a live region, so TalkBack announces it.
  Widget _loadingView(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    alignment: Alignment.topCenter,
    children: [
      widget.loading,
      if (_slow)
        Positioned(
          top: AppSpace.xs,
          left: AppSpace.xs,
          right: AppSpace.xs,
          child: Semantics(
            liveRegion: true,
            container: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.card,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: context.colors.line),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
                child: Text(
                  'Still loading. Your connection seems slow.',
                  key: const Key('asyncViewSlow'),
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
    ],
  );

  /// One wrapper for the value and for the dimmed value, so the data subtree keeps its state (scroll, expanded rows)
  /// when the dimming starts and ends.
  Widget _dimmable(bool dim, Widget child) => Semantics(
    container: dim,
    hint: dim ? 'Loading' : null,
    liveRegion: dim,
    child: IgnorePointer(
      ignoring: dim,
      child: Opacity(opacity: dim ? AsyncView.dimmedOpacity : 1, child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    if (widget.keepPrevious && !v.hasValue && _waiting && _hasPrevious) {
      return _dimmable(true, widget.data(_previous as T));
    }
    if (_shown) return _loadingView(context);
    if (v.hasValue) {
      final body = widget.data(v.value as T);
      final failed = v.hasError && !v.isLoading && !isNotConnected(v.error);
      if (!failed) return widget.keepPrevious ? _dimmable(false, body) : body;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          StaleNotice(error: v.error, onRetry: widget.onRetry),
          const SizedBox(height: AppSpace.m),
          body,
        ],
      );
    }
    if (v.hasError && !v.isLoading) {
      final e = v.error!;
      return widget.error?.call(e) ?? ErrorState(error: e, subject: widget.subject, onRetry: widget.onRetry);
    }
    // The first 300 ms: the skeleton is laid out but invisible, so the region already has its height.
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: TickerMode(
        enabled: false,
        child: Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: widget.loading,
        ),
          ),
        ),
      ),
    );
  }
}

/// The line over data that stayed after a refresh failed: why, by cause, and Retry.
class StaleNotice extends StatelessWidget {
  const StaleNotice({super.key, required this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => InlineMessage(
    key: const Key('staleNotice'),
    icon: errorCauseOf(error) == ErrorCause.offline ? LucideIcons.cloudOff : LucideIcons.refreshCwOff,
    message: staleText(error),
    action: TextButton(onPressed: onRetry, child: const Text('Retry')),
  );
}

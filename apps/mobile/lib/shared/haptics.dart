import 'package:flutter/services.dart';

/// Haptics per the HIG: selection ticks for pickers, a click for a tab or a
/// completed action, a heavier click before something destructive.
///
/// Played by Android's vibrator directly (see HapticsChannel.kt). Flutter's
/// own HapticFeedback goes through the view's haptics, which many phones
/// switch off or make too faint to feel, so the feedback silently did
/// nothing. If the native call is unavailable the Flutter haptics are used.
abstract final class Haptics {
  static const _channel = MethodChannel('expense_companion/haptics');

  /// Set by tests to see what was asked for.
  static void Function(String kind)? onPlay;

  static void select() => _play('select', HapticFeedback.selectionClick);
  static void success() => _play('success', HapticFeedback.lightImpact);

  /// A tab change: a click, not a selection tick.
  static void tab() => _play('success', HapticFeedback.lightImpact);
  static void warn() => _play('heavy', HapticFeedback.mediumImpact);

  /// A drag crossing its commit point (swipe to confirm).
  static void threshold() => _play('heavy', HapticFeedback.mediumImpact);

  static void _play(String kind, Future<void> Function() fallback) {
    onPlay?.call(kind);
    _channel.invokeMethod<void>('play', kind).catchError((Object _) => fallback());
  }
}

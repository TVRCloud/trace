import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local preferences. main() overrides this with the real store;
/// tests and screens built without it get null and keep values in memory.
final prefsProvider = Provider<SharedPreferences?>((ref) => null);

const _kTheme = 'pref.theme.v1';
const _kHideBalance = 'pref.hideBalance.v1';
const _kPrivacyBlur = 'pref.privacyBlur.v1';
const _kSearches = 'pref.searches.v1';
const _kMunshiOn = 'pref.munshiOn.v1';
const _kMunshiRationale = 'pref.munshiRationale.v1';
const _kMunshiRight = 'pref.munshiRight.v1';
const _kMunshiY = 'pref.munshiY.v1';
const _kAppLock = 'pref.appLock.v1';
const _kAppLockDelay = 'pref.appLockDelay.v1';
const _kChecklistDone = 'pref.checklistDone.v1';
const _kCaptureChecked = 'pref.captureChecked.v1';

/// Light, dark, or follow the system (the default, like any iOS app).
class ThemeModeState extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final s = ref.read(prefsProvider)?.getString(_kTheme);
    return ThemeMode.values.where((m) => m.name == s).firstOrNull ??
        ThemeMode.system;
  }

  void set(ThemeMode m) {
    state = m;
    ref.read(prefsProvider)?.setString(_kTheme, m.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeState, ThemeMode>(
  ThemeModeState.new,
);

/// A saved on/off preference with a default.
class BoolPref extends Notifier<bool> {
  BoolPref(this.key, this.fallback);
  final String key;
  final bool fallback;

  @override
  bool build() => ref.read(prefsProvider)?.getBool(key) ?? fallback;

  void set(bool v) {
    state = v;
    ref.read(prefsProvider)?.setBool(key, v);
  }
}

/// Start with the balance hidden each time the app opens.
final hideBalanceOnOpenProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kHideBalance, false),
);

/// Cover the screen in the recent-apps switcher. On by default: this is a
/// money app.
final privacyCoverProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kPrivacyBlur, true),
);

/// Ask for the screen lock (fingerprint, face or PIN) to open the app.
final appLockEnabledProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kAppLock, false),
);

/// Minutes in the background before the lock asks again. 0 is immediately.
class IntPref extends Notifier<int> {
  IntPref(this.key, this.fallback);
  final String key;
  final int fallback;

  @override
  int build() => ref.read(prefsProvider)?.getInt(key) ?? fallback;

  void set(int v) {
    state = v;
    ref.read(prefsProvider)?.setInt(key, v);
  }
}

final appLockDelayProvider = NotifierProvider<IntPref, int>(
  () => IntPref(_kAppLockDelay, 1),
);

/// The first-run checklist on Home was finished or dismissed.
final checklistDoneProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kChecklistDone, false),
);

/// The person ran Check capture and it passed once.
final captureCheckedProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kCaptureChecked, false),
);

/// Recent Activity searches, newest first, at most [max].
class SearchHistory extends Notifier<List<String>> {
  static const max = 6;

  @override
  List<String> build() =>
      ref.read(prefsProvider)?.getStringList(_kSearches) ?? const [];

  void add(String q) {
    final t = q.trim();
    if (t.length < 2) return;
    state = [
      t,
      ...state.where((e) => e.toLowerCase() != t.toLowerCase()),
    ].take(max).toList();
    ref.read(prefsProvider)?.setStringList(_kSearches, state);
  }

  void clear() {
    state = const [];
    ref.read(prefsProvider)?.remove(_kSearches);
  }
}

final searchHistoryProvider = NotifierProvider<SearchHistory, List<String>>(
  SearchHistory.new,
);

/// Munshi's floating orb is shown. Off hides it everywhere (Settings brings it back).
final munshiEnabledProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kMunshiOn, true),
);

/// The person has read why Munshi needs the microphone.
final munshiRationaleProvider = NotifierProvider<BoolPref, bool>(
  () => BoolPref(_kMunshiRationale, false),
);

/// Where the orb rests: on the right or left edge, and how far down the free
/// height it sits (0 top, 1 bottom).
@immutable
class OrbSpot {
  const OrbSpot({this.right = true, this.y = 1});
  final bool right;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is OrbSpot && other.right == right && other.y == y;
  @override
  int get hashCode => Object.hash(right, y);
}

class OrbSpotState extends Notifier<OrbSpot> {
  @override
  OrbSpot build() {
    final p = ref.read(prefsProvider);
    return OrbSpot(
      right: p?.getBool(_kMunshiRight) ?? true,
      y: (p?.getDouble(_kMunshiY) ?? 1).clamp(0.0, 1.0),
    );
  }

  void set(OrbSpot v) {
    state = v;
    final p = ref.read(prefsProvider);
    p?.setBool(_kMunshiRight, v.right);
    p?.setDouble(_kMunshiY, v.y);
  }
}

final orbSpotProvider = NotifierProvider<OrbSpotState, OrbSpot>(
  OrbSpotState.new,
);

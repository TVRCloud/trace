import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_error.dart';
import 'api/models.dart';
import 'api/settings_api.dart';
import 'money.dart';
import 'offline/write_recorder.dart' show sentMatchesCurrent;
import 'prefs.dart';
import 'providers.dart';

/// Where the base currency is remembered, so the first frame of the next launch
/// already shows the right sign (Trace is asked after that).
const baseCurrencyPrefKey = 'pref.baseCurrency.v1';

/// Reads the remembered base currency into [useBaseCurrency]; call at start-up.
void restoreBaseCurrency(SharedPreferences? prefs) {
  final code = prefs?.getString(baseCurrencyPrefKey);
  if (code != null) useBaseCurrency(code);
}

/// Bumped by sign-out: a load still in flight when the account was forgotten must not write its base currency
/// back.
int _generation = 0;

/// Forgets the base currency (sign-out): nothing of the account stays.
void forgetBaseCurrency(SharedPreferences? prefs) {
  _generation++;
  useBaseCurrency('INR');
  unawaited(prefs?.remove(baseCurrencyPrefKey) ?? Future<bool>.value(false));
}

final settingsApiProvider = Provider<SettingsApi>(
  (ref) => SettingsApi(ref.watch(reviewApiProvider)),
);

void _adopt(Ref ref, Settings s) {
  if (s.baseCurrency != baseCurrencyCode) {
    useBaseCurrency(s.baseCurrency);
    unawaited(
      ref.read(prefsProvider)?.setString(baseCurrencyPrefKey, s.baseCurrency) ??
          Future<bool>.value(false),
    );
  }
}

/// The person's Trace settings (base currency, time zone, week start). Loading it makes the whole app count in
/// the base currency. Null before sign-in; a failed load is an error the caller may ignore (amounts keep the
/// remembered currency until the next load). Kept alive for the session; [SettingsController.save] updates it.
final settingsProvider = AsyncNotifierProvider<SettingsController, Settings?>(
  SettingsController.new,
);

class SettingsController extends AsyncNotifier<Settings?> {
  @override
  Future<Settings?> build() async {
    // No account, no request: before sign-in and after sign-out nothing is asked and nothing is remembered. The
    // session is watched, so signing in loads this.
    if (!ref.watch(sessionProvider)) return null;
    final generation = _generation;
    final s = await ref.watch(settingsApiProvider).get();
    if (!ref.mounted || generation != _generation) return null;
    _adopt(ref, s);
    return s;
  }

  /// Saves the changes (baseCurrency, timezone, weekStartsOn) and keeps the answer. Throws [ApiException]; a
  /// currency change is refused (409) once money is in the app.
  Future<Settings> save(Map<String, Object?> changes) async {
    final Settings s;
    try {
      // The base is read on every try, so a retry sends the same one until an answer updates it.
      s = await ref.read(settingsApiProvider).update(changes, baseUpdatedAt: state.value?.updatedAt);
    } on ApiException catch (e) {
      // An earlier try went through and only its answer was lost: the server holds what was sent. Take its row.
      final current = e.current;
      if (e.isConflict && current != null && sentMatchesCurrent(changes, current)) {
        try {
          final settled = Settings.fromJson(Map<String, dynamic>.from(current));
          if (!ref.mounted) return settled;
          _adopt(ref, settled);
          state = AsyncData(settled);
          return settled;
        } on Object {
          ref.invalidateSelf();
        }
      } else if (e.isConflict && current != null && ref.mounted) {
        // Changed on another device: show the latest at once.
        try {
          final latest = Settings.fromJson(Map<String, dynamic>.from(current));
          _adopt(ref, latest);
          state = AsyncData(latest);
        } on Object {
          ref.invalidateSelf();
        }
      }
      rethrow;
    }
    if (!ref.mounted) return s;
    _adopt(ref, s);
    state = AsyncData(s);
    return s;
  }
}

/// The base currency code: what Trace says, the remembered one (`INR` at first) until it has answered.
final baseCurrencyProvider = Provider.autoDispose<String>(
  (ref) => ref.watch(settingsProvider).value?.baseCurrency ?? baseCurrencyCode,
);

/// Whether a failed settings call means the person's currency is locked.
bool isCurrencyLocked(Object e) => e is ApiException && e.status == 409;

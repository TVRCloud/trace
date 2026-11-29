import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_error.dart';
import 'api/budgets_api.dart' show isOldServer;
import 'api/currencies_api.dart';
import 'money.dart';
import 'prefs.dart';
import 'providers.dart';

/// Where the base currency is remembered, so the first frame of the next launch
/// already shows the right sign (the server is asked after that).
const baseCurrencyPrefKey = 'pref.baseCurrency.v1';

/// Reads the remembered base currency into [useBaseCurrency]; call at start-up.
void restoreBaseCurrency(SharedPreferences? prefs) {
  final code = prefs?.getString(baseCurrencyPrefKey);
  if (code != null) useBaseCurrency(code);
}

/// Bumped by Disconnect: a table that was still loading when the account was
/// forgotten must not write its base currency back.
int _generation = 0;

/// Forgets the base currency (Disconnect): nothing of the account stays.
void forgetBaseCurrency(SharedPreferences? prefs) {
  _generation++;
  useBaseCurrency('INR');
  unawaited(prefs?.remove(baseCurrencyPrefKey) ?? Future<bool>.value(false));
}

final currenciesApiProvider = Provider<CurrenciesApi>((ref) => CurrenciesApi(ref.watch(reviewApiProvider)));

/// The base currency, today's rates and the currencies on offer.
///
/// Data is `null` on a server that has no `/currencies` route (older than
/// Phase 6): one currency only, so the add form shows no currency picker and
/// nothing else in the app changes. A failed load is an error the caller may
/// ignore (the form then behaves as single-currency until the next open).
///
/// Auto-disposed, but kept for a few minutes after the last listener so
/// reopening the add form does not refetch the table each time.
final currenciesProvider = FutureProvider.autoDispose<CurrencyTable?>((ref) async {
  // No account, no request: before Connect and after Disconnect nothing is asked and nothing is remembered. The
  // session is watched, so connecting runs this again.
  if (!ref.watch(sessionProvider)) return null;
  final generation = _generation;
  CurrencyTable? table;
  try {
    table = await ref.watch(currenciesApiProvider).get();
  } on ApiException catch (e) {
    // A failure is not kept: the next open asks again.
    if (isOldServer(e)) return _keep(ref, null);
    rethrow;
  }
  // Gone, or the account was disconnected while this was in flight: write nothing.
  if (!ref.mounted || generation != _generation) return null;
  if (table.base != baseCurrencyCode) {
    useBaseCurrency(table.base);
    unawaited(ref.read(prefsProvider)?.setString(baseCurrencyPrefKey, table.base) ?? Future<bool>.value(false));
  }
  return _keep(ref, table);
});

/// Keeps a good answer alive for five minutes after the last listener.
CurrencyTable? _keep(Ref ref, CurrencyTable? value) {
  if (!ref.mounted) return value;
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 5), link.close);
  ref.onDispose(timer.cancel);
  return value;
}

/// The base currency code: what the server says, `INR` until it has answered
/// and on an older server.
///
/// Until the server has answered it is the code the formatters already read (the remembered one, restored before
/// the first frame), so a cold start with a remembered non-rupee base does not look like a change.
final baseCurrencyProvider = Provider.autoDispose<String>(
  (ref) => ref.watch(currenciesProvider).value?.base ?? baseCurrencyCode,
);

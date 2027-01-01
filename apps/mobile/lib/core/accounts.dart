import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/accounts_api.dart';
import 'api/api_error.dart';
import 'api/models.dart';
import 'home.dart';
import 'providers.dart';

final accountsApiProvider = Provider<AccountsApi>(
  (ref) => AccountsApi(ref.watch(reviewApiProvider)),
);

/// The one accounts fetch (audit H4): Home's bundle, [accountsProvider] (pickers) and [managedAccountsProvider] (the
/// Accounts manager) all read it, so a refresh asks `/api/accounts` once, not three times. Callers at the same time
/// share the request in flight, and an answer is reused for [fresh]; any write the app makes clears it
/// (`reviewApiProvider`), so a list read after a save is always new. Offline, the copy saved with Home is answered.
class AccountsLoader {
  AccountsLoader(this._api, this._cache, {this.fresh = const Duration(seconds: 10), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AccountsApi _api;
  final HomeCache _cache;
  final Duration fresh;
  final DateTime Function() _clock;

  Future<List<Account>>? _inFlight;
  List<Account>? _value;
  DateTime? _at;

  /// Bumped by [clear]. A load that started in an older generation may have read the list before the write that
  /// cleared it, so it stores nothing and is not shared with callers that came after the clear (audit D8).
  int _generation = 0;
  int _inFlightGeneration = 0;

  /// The last list the server answered. [clear] does not drop it: offline, it is a better copy than the one saved with
  /// Home, which is only as new as Home's last good read (audit D19). It is never given as fresh.
  List<Account>? _lastGood;

  /// How many requests actually went out (tests read this).
  int requests = 0;

  /// Every account, archived ones included, in the person's order.
  Future<List<Account>> load() {
    final at = _at;
    final v = _value;
    if (v != null && at != null && _clock().difference(at) < fresh) return Future.value(v);
    final running = _inFlight;
    if (running != null && _inFlightGeneration == _generation) return running;
    final gen = _generation;
    final started = () async {
      try {
        requests++;
        final list = await _api.list();
        // Only a newer answer than the last one may become the last good copy.
        if (gen == _generation) _lastGood = list;
        if (gen == _generation) {
          _value = list;
          _at = _clock();
        }
        return list;
      } on ApiException catch (e) {
        if (e.isNetwork) {
          final last = _lastGood;
          if (last != null) return last;
          final saved = _cache.read()?.allAccounts;
          if (saved != null && saved.isNotEmpty) return saved;
        }
        rethrow;
      } finally {
        if (_inFlightGeneration == gen) _inFlight = null;
      }
    }();
    _inFlight = started;
    _inFlightGeneration = gen;
    return started;
  }

  /// Forget the kept answer (after a write, or when something says accounts changed).
  void clear() {
    _generation++;
    _value = null;
    _at = null;
  }
}

final accountsLoaderProvider = Provider<AccountsLoader>(
  (ref) => AccountsLoader(ref.watch(accountsApiProvider), ref.watch(homeCacheProvider)),
);

/// Every account including archived ones, for the Accounts manager. The shared [accountsProvider] (pickers, Home) is
/// the live ones only. Both come from [accountsLoaderProvider].
final managedAccountsProvider = FutureProvider.autoDispose<List<Account>>(
  (ref) => ref.watch(accountsLoaderProvider).load(),
);

/// The two ends of a sheet once the account [added] from inside it exists: it takes the first empty place. A transfer
/// that had the same account on both ends (a preset To with no From to pick) moves its From to the new one.
({String? accountId, String? toId}) placeNewAccount(
  String added, {
  required bool transfer,
  required String? accountId,
  required String? toId,
}) {
  if (accountId == null || (transfer && accountId == toId)) return (accountId: added, toId: toId);
  if (transfer && toId == null && accountId != added) return (accountId: accountId, toId: added);
  return (accountId: accountId, toId: toId);
}

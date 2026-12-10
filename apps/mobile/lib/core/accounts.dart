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

  /// How many requests actually went out (tests read this).
  int requests = 0;

  /// Every account, archived ones included, in the person's order.
  Future<List<Account>> load() {
    final at = _at;
    final v = _value;
    if (v != null && at != null && _clock().difference(at) < fresh) return Future.value(v);
    return _inFlight ??= () async {
      try {
        requests++;
        final list = await _api.list();
        _value = list;
        _at = _clock();
        return list;
      } on ApiException catch (e) {
        final saved = _cache.read()?.allAccounts;
        if (e.isNetwork && saved != null && saved.isNotEmpty) return saved;
        rethrow;
      } finally {
        _inFlight = null;
      }
    }();
  }

  /// Forget the kept answer (after a write, or when something says accounts changed).
  void clear() {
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

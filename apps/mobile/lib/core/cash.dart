import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/cash_api.dart';
import 'api/idempotency.dart';
import 'home.dart';
import 'providers.dart';

final cashApiProvider = Provider<CashApi>(
  (ref) => CashApi(ref.watch(reviewApiProvider).call),
);

/// The cash account and its last 30 days. Writes go to the server first and
/// its answer replaces the state, so the screen shows what the server holds.
/// Transaction and account changes refresh it through the realtime events
/// (a cash spend or an ATM withdrawal moves the balance).
class CashNotifier extends AsyncNotifier<CashSummary> {
  @override
  Future<CashSummary> build() => ref.watch(cashApiProvider).summary();

  CashApi get _api => ref.read(cashApiProvider);

  Future<void> refresh() async {
    final next = await AsyncValue.guard(_api.summary);
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Creates the cash account, or changes its name and low-cash line.
  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<CashSummary> save({
    String? name,
    int? openingBalance,
    int? lowBalanceAt,
    bool useDefaultLine = false,
    String? key,
  }) async {
    final hadAccount = state.value?.hasAccount ?? false;
    final next = await _api.save(
      name: name,
      openingBalance: openingBalance,
      lowBalanceAt: lowBalanceAt,
      useDefaultLine: useDefaultLine,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    state = AsyncData(next);
    // A new account (and its opening balance) shows up in the accounts lists and on Home.
    if (!hadAccount) {
      ref.invalidate(accountsProvider);
      ref.invalidate(managedAccountsProvider);
      if (ref.exists(homeProvider)) {
        ref.read(homeProvider.notifier).refresh().ignore();
      }
    }
    return next;
  }
}

final cashProvider = AsyncNotifierProvider<CashNotifier, CashSummary>(
  CashNotifier.new,
);

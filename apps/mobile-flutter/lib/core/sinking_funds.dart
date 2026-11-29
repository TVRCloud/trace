import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/idempotency.dart';
import 'api/sinking_funds_api.dart';
import 'providers.dart';

final sinkingFundsApiProvider = Provider<SinkingFundsApi>(
  (ref) => SinkingFundsApi(ref.watch(reviewApiProvider).call),
);

/// The funds with their totals. Writes go to the server first and its answer
/// replaces the row, so what is on screen is what the server holds; the list
/// is then asked for again, because a change moves the totals. The
/// `sinkingFunds` realtime event refreshes it when another device changes
/// something.
class SinkingFundsNotifier extends AsyncNotifier<FundsResult> {
  @override
  Future<FundsResult> build() => ref.watch(sinkingFundsApiProvider).list();

  SinkingFundsApi get _api => ref.read(sinkingFundsApiProvider);

  Future<void> refresh() async {
    // Auto-disposed: the screen may be gone by the time a write or a load comes back, and a disposed notifier
    // cannot be read or written.
    if (!ref.mounted) return;
    final next = await AsyncValue.guard(_api.list);
    if (!ref.mounted) return;
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<SinkingFund> create({
    required String name,
    required int targetAmount,
    required DateTime dueDate,
    int? monthlyAmount,
    String? icon,
    String? key,
  }) async {
    final fund = await _api.create(
      name: name,
      targetAmount: targetAmount,
      dueDate: dueDate,
      monthlyAmount: monthlyAmount,
      icon: icon,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
    return fund;
  }

  Future<SinkingFund> edit(
    String id, {
    String? name,
    int? targetAmount,
    DateTime? dueDate,
    int? monthlyAmount,
    bool clearMonthly = false,
    String? icon,
    String? key,
  }) async {
    final fund = await _api.update(
      id,
      name: name,
      targetAmount: targetAmount,
      dueDate: dueDate,
      monthlyAmount: monthlyAmount,
      clearMonthly: clearMonthly,
      icon: icon,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
    return fund;
  }

  /// Puts [paise] in a fund, or takes it out when negative.
  Future<SinkingFund> contribute(
    SinkingFund fund,
    int paise, {
    String? key,
  }) async {
    final next = await _api.contribute(
      fund.id,
      paise,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
    return next;
  }

  Future<void> delete(String id, {String? key}) async {
    await _api.delete(id, idempotencyKey: key ?? newIdempotencyKey());
    await refresh();
  }
}

/// Auto-disposed: the realtime dispatcher only refreshes what `exists`, so a closed screen must not keep
/// refetching funds on every transaction event for the rest of the session.
final sinkingFundsProvider =
    AsyncNotifierProvider.autoDispose<SinkingFundsNotifier, FundsResult>(
      SinkingFundsNotifier.new,
    );

/// The savings rate over the last six months. Spending moves it, so a
/// `transactions` event refreshes it once the screen has been opened.
final savingsRateProvider = FutureProvider.autoDispose<SavingsRate>(
  (ref) => ref.watch(sinkingFundsApiProvider).savingsRate(),
);

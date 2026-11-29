import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/goals_api.dart';
import 'api/idempotency.dart';
import 'providers.dart';

final goalsApiProvider = Provider<GoalsApi>((ref) => GoalsApi(ref.watch(reviewApiProvider).call));

/// The goals list. Writes go to the server first and the answer replaces the
/// row, so what is on screen is what the server holds. The `goals` realtime
/// event refreshes it when another device changes something.
class GoalsNotifier extends AsyncNotifier<List<SavingsGoal>> {
  @override
  Future<List<SavingsGoal>> build() => ref.watch(goalsApiProvider).list();

  GoalsApi get _api => ref.read(goalsApiProvider);

  Future<void> refresh() async {
    final next = await AsyncValue.guard(_api.list);
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<SavingsGoal> create({
    required String name,
    required int targetAmount,
    DateTime? targetDate,
    String? icon,
    String? key,
  }) async {
    final goal = await _api.create(
      name: name,
      targetAmount: targetAmount,
      targetDate: targetDate,
      icon: icon,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    state = AsyncData([goal, ...?state.value]);
    return goal;
  }

  Future<SavingsGoal> edit(
    String id, {
    String? name,
    int? targetAmount,
    int? savedAmount,
    DateTime? targetDate,
    String? icon,
    String? key,
  }) async {
    final goal = await _api.update(
      id,
      name: name,
      targetAmount: targetAmount,
      savedAmount: savedAmount,
      targetDate: targetDate,
      icon: icon,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    state = AsyncData([for (final g in state.value ?? const <SavingsGoal>[]) g.id == id ? goal : g]);
    return goal;
  }

  /// Adds [paise] to what is saved.
  Future<SavingsGoal> contribute(SavingsGoal goal, int paise, {String? key}) =>
      edit(goal.id, savedAmount: goal.savedAmount + paise, key: key);

  Future<void> delete(String id, {String? key}) async {
    await _api.delete(id, idempotencyKey: key ?? newIdempotencyKey());
    state = AsyncData([for (final g in state.value ?? const <SavingsGoal>[]) if (g.id != id) g]);
  }
}

final goalsProvider = AsyncNotifierProvider<GoalsNotifier, List<SavingsGoal>>(GoalsNotifier.new);

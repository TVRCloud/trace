import '../../core/api/accounts_api.dart';
import '../../core/api/budgets_api.dart';
import '../../core/api/goals_api.dart';

/// How the month's budgets add up. Only active budgets count.
class BudgetTotals {
  const BudgetTotals({required this.planned, required this.spent});
  final int planned;
  final int spent;

  int get left => planned - spent;
  bool get over => spent > planned;

  /// 0.0 to 1.0, for the ring. Past the limit it stays full.
  double get used => planned <= 0 ? 0 : (spent / planned).clamp(0.0, 1.0);
  int get percent => planned <= 0 ? 0 : spent * 100 ~/ planned;

  /// Null when there is nothing to add up.
  static BudgetTotals? of(List<Budget> budgets) {
    final active = budgets.where((b) => b.isActive).toList();
    if (active.isEmpty) return null;
    return BudgetTotals(planned: active.fold(0, (s, b) => s + b.limit), spent: active.fold(0, (s, b) => s + b.spent));
  }
}

/// What the Accounts tile says: the sum of the accounts still in use.
class AccountTotals {
  const AccountTotals({required this.total, required this.count});
  final int total;
  final int count;

  static AccountTotals? of(List<ManagedAccount> accounts) {
    final live = accounts.where((a) => !a.isArchived).toList();
    if (live.isEmpty) return null;
    return AccountTotals(total: live.fold(0, (s, a) => s + a.balance), count: live.length);
  }
}

/// The goal worth showing on the Goals tile: the unfinished one closest to
/// done. Null when there are none in progress.
SavingsGoal? nearestGoal(List<SavingsGoal> goals) {
  final open = goals.where((g) => !g.reached).toList();
  if (open.isEmpty) return null;
  open.sort((a, b) => b.progress.compareTo(a.progress));
  return open.first;
}

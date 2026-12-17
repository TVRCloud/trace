import '../../core/money_display.dart';
import '../../core/api/models.dart';
import '../../core/api/budgets_api.dart';
import '../../core/percent.dart';

/// How the month's budgets add up. Only active budgets count.
class BudgetTotals {
  const BudgetTotals({required this.planned, required this.spent});
  final int planned;
  final int spent;

  /// Left as the screen shows it: the planned figure shown minus the spent figure shown (`shownLeft`); negative is over.
  /// Draw it with `formatLimit` / `spokenPaise` (it is already a shown figure).
  int get left => shownLeft(planned, spent);
  bool get over => left < 0;

  /// 0.0 to 1.0, for the ring. Past the limit it stays full.
  double get used => planned <= 0 ? 0 : (spent / planned).clamp(0.0, 1.0);
  int get percent => usedPercent(spent, planned);

  /// "37%", "<1%", "112%" (`lib/core/percent.dart`): the label is never clamped, only the ring.
  String get percentLabel => usedPercentLabel(spent, planned);
  String get percentSpoken => usedPercentSpoken(spent, planned);

  /// Null when there is nothing to add up.
  static BudgetTotals? of(List<Budget> budgets) {
    final active = budgets.where((b) => b.active).toList();
    if (active.isEmpty) return null;
    return BudgetTotals(planned: active.fold(0, (s, b) => s + b.limit), spent: active.fold(0, (s, b) => s + b.spent));
  }
}

/// What the Accounts tile says: the sum of the accounts still in use.
class AccountTotals {
  const AccountTotals({required this.total, required this.count});
  final int total;
  final int count;

  static AccountTotals? of(List<Account> accounts) {
    final live = accounts.where((a) => !a.isArchived).toList();
    if (live.isEmpty) return null;
    return AccountTotals(total: live.fold(0, (s, a) => s + a.balance), count: live.length);
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/bills_api.dart';
import 'budgets.dart';
import 'home.dart';
import 'loans.dart';
import 'providers.dart';
import 'recurring.dart';

final billsApiProvider = Provider<BillsApi>(
  (ref) => BillsApi(ref.watch(reviewApiProvider)),
);

/// The next 14 days of bills (overdue ones always included) with the reminder
/// settings. Refreshed by the `transactions`, `loans`, `repayments`,
/// `accounts` and `statements` realtime resources (`realtime_dispatcher.dart`),
/// because a bill is read from recurring payments, loans and card statements.
final billsProvider = FutureProvider.autoDispose<BillsResult>(
  (ref) => ref.watch(billsApiProvider).list(),
);

/// Where a bill sits on the list.
enum BillBucket { overdue, today, thisWeek, later }

BillBucket billBucket(Bill b) {
  final d = b.daysUntil;
  if (d < 0) return BillBucket.overdue;
  if (d == 0) return BillBucket.today;
  if (d <= 6) return BillBucket.thisWeek;
  return BillBucket.later;
}

/// What the list's hero says: everything owed in the window, and how much of
/// it is already late.
class BillTotals {
  const BillTotals({
    required this.total,
    required this.count,
    required this.overdue,
    required this.overdueAmount,
    required this.soon,
  });
  final int total;
  final int count;
  final int overdue;
  final int overdueAmount;

  /// Bills due in the next three days (today included), not overdue.
  final int soon;

  factory BillTotals.of(Iterable<Bill> bills) {
    var total = 0, count = 0, late = 0, lateAmount = 0, soon = 0;
    for (final b in bills) {
      total += b.amount;
      count++;
      if (b.overdue) {
        late++;
        lateAmount += b.amount;
      } else if (b.daysUntil <= 3) {
        soon++;
      }
    }
    return BillTotals(
      total: total,
      count: count,
      overdue: late,
      overdueAmount: lateAmount,
      soon: soon,
    );
  }
}

/// After paying a bill or changing settings: a payment moves a balance, a
/// loan's remaining amount and what budgets have spent, so everything that
/// shows them reloads.
void refreshAfterBillWrite(WidgetRef ref) {
  ref.invalidate(billsProvider);
  ref.invalidate(loansProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(managedAccountsProvider);
  ref.invalidate(budgetsProvider);
  ref.invalidate(recurringListProvider);
  ref.invalidate(recurringDetailProvider);
  ref.read(homeProvider.notifier).refresh().ignore();
}

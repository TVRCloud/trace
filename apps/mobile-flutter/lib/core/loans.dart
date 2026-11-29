import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/idempotency.dart';
import 'api/loans_api.dart';
import 'home.dart';
import 'providers.dart';

final loansApiProvider = Provider<LoansApi>(
  (ref) => LoansApi(ref.watch(reviewApiProvider).call),
);

/// What you are owed and what you owe, over the open loans.
class LoanTotals {
  const LoanTotals({
    required this.owedToYou,
    required this.youOwe,
    required this.open,
    required this.settled,
  });
  final int owedToYou;
  final int youOwe;
  final int open;
  final int settled;

  /// Positive when others owe you more than you owe.
  int get net => owedToYou - youOwe;

  factory LoanTotals.of(Iterable<Loan> loans) {
    var owedToYou = 0;
    var youOwe = 0;
    var open = 0;
    var settled = 0;
    for (final l in loans) {
      if (l.isSettled) {
        settled++;
        continue;
      }
      open++;
      if (l.isLent) {
        owedToYou += l.owed;
      } else {
        youOwe += l.owed;
      }
    }
    return LoanTotals(
      owedToYou: owedToYou,
      youOwe: youOwe,
      open: open,
      settled: settled,
    );
  }
}

/// The loans list. Writes go to the server first and the answer replaces the
/// row, so what is on screen is what the server holds. The `loans` and
/// `repayments` realtime events refresh it when another device changes
/// something.
class LoansNotifier extends AsyncNotifier<List<Loan>> {
  @override
  Future<List<Loan>> build() => ref.watch(loansApiProvider).list();

  LoansApi get _api => ref.read(loansApiProvider);

  Future<void> refresh() async {
    final next = await AsyncValue.guard(_api.list);
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Money moved on an account: its balance, and Home, are stale.
  void _accountMoved() {
    ref.invalidate(accountsProvider);
    ref.invalidate(managedAccountsProvider);
    if (ref.exists(homeProvider)) {
      ref.read(homeProvider.notifier).refresh().ignore();
    }
  }

  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<Loan> create({
    required LoanDirection direction,
    required String counterparty,
    required int principal,
    required DateTime startDate,
    DateTime? dueDate,
    double? interestRate,
    String? accountId,
    String? key,
  }) async {
    final loan = await _api.create(
      direction: direction,
      counterparty: counterparty,
      principal: principal,
      startDate: startDate,
      dueDate: dueDate,
      interestRate: interestRate,
      accountId: accountId,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    state = AsyncData([loan, ...?state.value]);
    if (accountId != null) _accountMoved();
    return loan;
  }

  Future<Loan> edit(
    String id, {
    String? counterparty,
    DateTime? dueDate,
    bool? isSettled,
    String? description,
    double? interestRate,
    String? key,
  }) async {
    final loan = await _api.update(
      id,
      counterparty: counterparty,
      dueDate: dueDate,
      isSettled: isSettled,
      description: description,
      interestRate: interestRate,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    _put(loan);
    return loan;
  }

  Future<void> delete(String id, {String? key}) async {
    await _api.delete(id, idempotencyKey: key ?? newIdempotencyKey());
    state = AsyncData([
      for (final l in state.value ?? const <Loan>[])
        if (l.id != id) l,
    ]);
    ref.invalidate(loanRepaymentsProvider(id));
    // Deleting reverses the account effect of the loan and its repayments.
    _accountMoved();
  }

  /// Records a payment; the loan's remaining amount and settled state follow
  /// what the server answered.
  Future<RepaymentResult> repay(
    Loan loan, {
    required int amount,
    required DateTime date,
    String? note,
    String? accountId,
    String? key,
  }) async {
    final result = await _api.addRepayment(
      loan.id,
      amount: amount,
      date: date,
      note: note,
      accountId: accountId,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    final left = (loan.remaining - amount).clamp(0, loan.principal);
    _put(
      loan.copyWith(
        remaining: result.isSettled ? 0 : left,
        isSettled: result.isSettled,
      ),
    );
    ref.invalidate(loanRepaymentsProvider(loan.id));
    if (accountId != null) _accountMoved();
    return result;
  }

  void _put(Loan loan) {
    state = AsyncData([
      for (final l in state.value ?? const <Loan>[]) l.id == loan.id ? loan : l,
    ]);
  }
}

final loansProvider = AsyncNotifierProvider<LoansNotifier, List<Loan>>(
  LoansNotifier.new,
);

/// Payments toward one loan, newest first.
final loanRepaymentsProvider = FutureProvider.family<List<Repayment>, String>(
  (ref, loanId) => ref.watch(loansApiProvider).repayments(loanId),
);

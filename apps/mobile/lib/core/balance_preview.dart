/// Live "Balance will change by …" preview for a correction. Mirrors the
/// backend's reverse-old-then-apply-new math (src/lib/reconcile/correct.ts).
class BalanceChange {
  const BalanceChange(this.accountId, this.delta);
  final String accountId;
  final int delta;

  @override
  bool operator ==(Object other) =>
      other is BalanceChange &&
      other.accountId == accountId &&
      other.delta == delta;
  @override
  int get hashCode => Object.hash(accountId, delta);
  @override
  String toString() => 'BalanceChange($accountId, $delta)';
}

int _effect(String type, int amount) => type == 'income' ? amount : -amount;

List<BalanceChange> previewBalance({
  required String oldAccountId,
  required String oldType,
  required int oldAmount,
  required String newAccountId,
  required String newType,
  required int newAmount,
}) {
  final before = _effect(oldType, oldAmount);
  final after = _effect(newType, newAmount);
  if (oldAccountId == newAccountId) {
    final d = after - before;
    return d == 0 ? const [] : [BalanceChange(oldAccountId, d)];
  }
  return [
    if (before != 0) BalanceChange(oldAccountId, -before),
    if (after != 0) BalanceChange(newAccountId, after),
  ];
}

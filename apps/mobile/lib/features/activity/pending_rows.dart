import '../../core/api/models.dart';
import '../../core/offline/pending_writes.dart';

/// The saves waiting on this phone by the id of the row each makes or changes, so a list row can say "Sending…".
Map<String, PendingStatus> pendingStatusById(List<PendingWrite> pending) => {
  for (final p in pending)
    if (p.entityId != null) p.entityId!: p.status,
};

/// A transaction that was written offline and has not reached the server yet, as a list row: built from the exact body
/// that will be sent (ticket 56). Null for anything that is not a new transaction. [shown] holds the ids already in
/// the feed (a save that went through and is already listed is not drawn twice).
List<LedgerTransaction> pendingNewTransactions(List<PendingWrite> pending, Set<String> shown) {
  final out = <LedgerTransaction>[];
  for (final p in pending) {
    if (p.kind != 'transaction') continue;
    for (final w in p.writes) {
      final body = w.body;
      if (w.method != 'POST' || w.path != '/api/transactions' || body is! Map) continue;
      try {
        final t = LedgerTransaction.fromJson(Map<String, dynamic>.from(body));
        if (!shown.contains(t.id)) out.add(t);
      } on Object {
        // Not a row this app can draw: the banner still lists it.
      }
    }
  }
  return out;
}

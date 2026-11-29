import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_error.dart';
import 'api/budgets_api.dart' show Budget, isOldServer;
import 'api/household_api.dart';
import 'api/idempotency.dart';
import 'providers.dart';

final householdApiProvider = Provider<HouseholdApi>(
  (ref) => HouseholdApi(ref.watch(reviewApiProvider).call),
);

/// What the person is told when a household call fails. A 404 `NOT_FOUND` is the same for everything the caller may
/// not see (a share that was revoked, one that is not theirs, one that never existed), so it gets one neutral line
/// and no attempt to tell the cases apart.
String householdMessage(Object error) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  if (isOldServer(error)) {
    return "This server can't share households yet. Update the server.";
  }
  if (error.code == 'NOT_FOUND') {
    return 'This invite or share is not available.';
  }
  if (error.status == 403 || error.code == 'FORBIDDEN') {
    return "Your access doesn't allow that. Viewers can look but not add: ask the owner for editor access.";
  }
  if (error.code == 'CONFLICT') {
    return switch (error.reason) {
      'ALREADY_SHARED' =>
        'You already share with that address. Change or end that share first.',
      'LIMIT_REACHED' => 'You are at the sharing limit: 10 shares, and 5 for one account. Stop sharing something first.',
      _ => error.plainMessage,
    };
  }
  if (error.isRateLimited) {
    final s = error.retryAfterSeconds;
    final wait = s == null
        ? 'a few minutes'
        : (s >= 90 ? '${(s / 60).ceil()} minutes' : '$s seconds');
    return 'Too many tries. Try again in $wait.';
  }
  return error.plainMessage;
}

/// One idempotency key per user action, kept for a retry and dropped once the server has given a definite answer.
/// A retry after no answer (a dropped connection, a timeout), a server error or "still being applied" reuses the key,
/// so the server applies the action once (a repeated stop-sharing that already went through is answered as done, not
/// as "not available"); a definite answer ends the action, so the next tap is a new one.
class ActionKeys {
  final _keys = <String, String>{};

  Future<T> run<T>(String action, Future<T> Function(String key) call) async {
    final key = _keys.putIfAbsent(action, newIdempotencyKey);
    try {
      final value = await call(key);
      _keys.remove(action);
      return value;
    } catch (e) {
      // No answer (a dropped connection, a timeout), a server error and "still being applied" leave the outcome
      // unknown, so the key stays for the retry; a definite answer, or a parse failure after a 2xx, ends the action.
      final unknown = e is ApiException && (e.status == null || e.status! >= 500 || e.code == 'IDEMPOTENCY_CONFLICT');
      if (!unknown) _keys.remove(action);
      rethrow;
    }
  }
}

/// The keys of the stop-sharing, leave and similar actions in flight, kept for the account (not for a screen): a retry
/// after leaving and reopening the screen still reuses the key. Dropped on Disconnect and on a new key.
final actionKeysProvider = Provider<ActionKeys>((ref) => ActionKeys());

/// The invite code of a share just made (or re-issued), held in memory only so the sheet that shows it can read it.
/// The server shows a code once; it is never written to disk or a log, and it is dropped when the sheet closes and
/// on Disconnect. [code] is null when the answer was a replay of an earlier request: the owner must make a new one.
class ShareCode {
  const ShareCode({required this.shareId, required this.email, this.code});
  final String shareId;
  final String email;
  final String? code;

  @override
  String toString() => 'ShareCode($shareId)';
}

class ShareCodeHolder extends Notifier<ShareCode?> {
  @override
  ShareCode? build() => null;

  void show(ShareCode value) => state = value;
  void clear() => state = null;
}

/// Not auto-disposed: the invite sheet closes before the code sheet opens, and the code must survive between them.
final shareCodeProvider = NotifierProvider<ShareCodeHolder, ShareCode?>(
  ShareCodeHolder.new,
);

/// What you share and what is shared with you. Shared data has no realtime event on the server, so it loads when the
/// screen opens and on pull-down. Each write sends one idempotency key per user action (pass [key] on a retry of the
/// same action so the server applies it once) and then asks for the list again.
class HouseholdNotifier extends AsyncNotifier<SharesResult> {
  @override
  Future<SharesResult> build() => ref.watch(householdApiProvider).shares();

  HouseholdApi get _api => ref.read(householdApiProvider);

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final next = await AsyncValue.guard(_api.shares);
    if (!ref.mounted) return;
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Makes the share and keeps its code in memory for the code sheet. Returns the share.
  Future<IssuedShare> invite({
    required String email,
    required List<String> accountIds,
    required ShareRole role,
    required bool includeBudgets,
    String? key,
  }) async {
    final issued = await _api.invite(
      email: email,
      accountIds: accountIds,
      role: role,
      includeBudgets: includeBudgets,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
    return issued;
  }

  /// A fresh code for a pending invite; the old one stops working. The code is null when the answer replays an
  /// earlier request with the same key (the server never repeats a code). The caller keeps it in [shareCodeProvider] only if
  /// something is still there to show it (a screen that went away must not leave a live code behind).
  Future<ShareCode> newCode(HouseholdShare share, {String? key}) async {
    final code = await _api.newCode(
      share.id,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    return ShareCode(shareId: share.id, email: share.member.label, code: code);
  }

  Future<void> accept(HouseholdShare invite, String code, {String? key}) async {
    await _api.accept(
      invite.id,
      code.trim(),
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
  }

  Future<void> decline(HouseholdShare invite, {String? key}) async {
    await _api.decline(invite.id, idempotencyKey: key ?? newIdempotencyKey());
    await refresh();
  }

  Future<HouseholdShare> changeAccess(
    HouseholdShare share, {
    required List<String> accountIds,
    required ShareRole role,
    required bool includeBudgets,
    String? key,
  }) async {
    final next = await _api.update(
      share.id,
      accountIds: accountIds,
      role: role,
      includeBudgets: includeBudgets,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await refresh();
    return next;
  }

  /// The owner stops sharing, or a member leaves.
  Future<void> remove(HouseholdShare share, {String? key}) async {
    await _api.remove(share.id, idempotencyKey: key ?? newIdempotencyKey());
    await refresh();
  }
}

final householdProvider =
    AsyncNotifierProvider.autoDispose<HouseholdNotifier, SharesResult>(
      HouseholdNotifier.new,
    );

/// A household's accounts, the owner's currency and what the member may do.
final sharedAccountsProvider = FutureProvider.autoDispose
    .family<SharedAccounts, String>(
      (ref, ownerId) => ref.watch(householdApiProvider).accounts(ownerId),
    );

final sharedSummaryProvider = FutureProvider.autoDispose
    .family<SharedSummary, String>(
      (ref, ownerId) => ref.watch(householdApiProvider).summary(ownerId),
    );

/// This month's budgets of a household; only asked for when the share includes them.
final sharedBudgetsProvider = FutureProvider.autoDispose
    .family<List<Budget>, String>((ref, ownerId) {
      final now = DateTime.now();
      return ref
          .watch(householdApiProvider)
          .budgets(ownerId, month: now.month, year: now.year);
    });

/// The recent rows of a shared ledger, newest first, 50 at a time.
class SharedLedger {
  const SharedLedger({required this.rows, required this.total});
  final List<SharedTransaction> rows;

  /// Every row the member may see (the server's `total`), so more can be asked for until the rows reach it.
  final int total;

  bool get hasMore => rows.length < total && rows.length < sharedSkipCap;
}

/// The server caps `skip` at 10000, so paging stops there.
const sharedSkipCap = 10000;
const sharedPage = 50;

class SharedLedgerNotifier extends AsyncNotifier<SharedLedger> {
  SharedLedgerNotifier(this.ownerId);
  final String ownerId;

  Future<SharedLedger> _first(HouseholdApi api) async {
    final page = await api.transactions(ownerId, limit: sharedPage);
    return SharedLedger(rows: page.rows, total: page.total);
  }

  @override
  Future<SharedLedger> build() => _first(ref.watch(householdApiProvider));

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final next = await AsyncValue.guard(
      () => _first(ref.read(householdApiProvider)),
    );
    if (!ref.mounted) return;
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// The next page. A failure keeps the rows and rethrows for the caller to say so.
  Future<void> more() async {
    final current = state.value;
    if (current == null || !current.hasMore) return;
    final page = await ref
        .read(householdApiProvider)
        .transactions(ownerId, skip: current.rows.length, limit: sharedPage);
    // A refresh that finished meanwhile has replaced the rows: this page would be stale.
    if (!ref.mounted || !identical(state.value, current)) return;
    final seen = {for (final r in current.rows) r.id};
    final rows = [
      ...current.rows,
      for (final r in page.rows)
        if (seen.add(r.id)) r,
    ];
    // A page that brought nothing new ends the list, whatever the total said (rows removed since).
    final grew = rows.length > current.rows.length;
    state = AsyncData(
      SharedLedger(rows: rows, total: grew ? page.total : rows.length),
    );
  }

  /// Adds income or an expense to a shared account (editors only), then reloads what it moves: the balances, the
  /// month's summary and this ledger. [key] is one per user action; a retry of the same save reuses it.
  Future<void> add({
    required String accountId,
    required String type,
    required int amount,
    required String category,
    String? description,
    String? note,
    required DateTime date,
    String? key,
  }) async {
    await ref
        .read(householdApiProvider)
        .addTransaction(
          ownerId,
          accountId: accountId,
          type: type,
          amount: amount,
          category: category,
          description: description,
          note: note,
          date: date,
          idempotencyKey: key ?? newIdempotencyKey(),
        );
    if (ref.mounted) {
      ref.invalidate(sharedAccountsProvider(ownerId));
      ref.invalidate(sharedSummaryProvider(ownerId));
      await refresh();
    }
  }
}

final sharedLedgerProvider = AsyncNotifierProvider.autoDispose
    .family<SharedLedgerNotifier, SharedLedger, String>(
      SharedLedgerNotifier.new,
    );

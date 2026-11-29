import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'analytics.dart';
import 'api/api_error.dart';
import 'api/idempotency.dart';
import 'api/refunds_api.dart';
import 'budgets.dart';
import 'home.dart';
import 'providers.dart';

final refundsApiProvider = Provider<RefundsApi>(
  (ref) => RefundsApi(ref.watch(reviewApiProvider)),
);

/// Credits that look like the money back for an earlier expense, waiting for
/// a yes or no. Reloaded by the `transactions` realtime resource (a match is
/// a field on a transaction), see `realtime_dispatcher.dart`.
final refundSuggestionsProvider =
    FutureProvider.autoDispose<List<RefundSuggestion>>((ref) {
      return ref.watch(refundsApiProvider).list();
    });

/// After a confirm or reject: a confirmed refund comes off its category in
/// reports and budgets, so everything that shows them reloads. Takes the
/// container, not a `WidgetRef`, because an Undo can run after the screen
/// that started it is gone.
void refreshAfterRefundWrite(ProviderContainer c, {bool suggestions = true}) {
  if (suggestions) c.invalidate(refundSuggestionsProvider);
  c.invalidate(reviewInboxProvider);
  c.invalidate(budgetsProvider);
  c.invalidate(analyticsProvider);
  c.invalidate(accountsProvider);
  c.invalidate(managedAccountsProvider);
  c.read(homeProvider.notifier).refresh().ignore();
}

/// Plain words for a refund call that failed. The server's own sentence says
/// which of its few conflicts it was ("That expense has already been
/// refunded"), so it is kept when there is one.
String refundErrorMessage(Object error) {
  if (error is! ApiException) return "Couldn't reach the server. Try again.";
  if (error.status == 409 || error.reason == 'INVALID_STATE') {
    final m = error.message.trim();
    return m.isEmpty ? 'This was already handled. Refreshing.' : '$m.';
  }
  if (error.code == 'NOT_FOUND') {
    return 'That payment is gone, so there is nothing to match. Refreshing.';
  }
  return error.userMessage;
}

/// What a screen runs for the two answers. One Idempotency-Key per action on
/// one credit, kept until it succeeds, so a retry after a dropped reply is
/// applied once, and a later confirm after an Undo gets a fresh key.
///
/// Holds the container, so it stays valid for an Undo after the screen that
/// made it is gone. With [refresh] false a list screen keeps its cards in
/// place (showing the answer) and reloads itself later.
class RefundActions {
  RefundActions(this._container, {this.refresh = true});
  final ProviderContainer _container;
  final bool refresh;
  final Map<String, String> _keys = {};

  String _key(String action, String id) =>
      _keys.putIfAbsent('$action:$id', newIdempotencyKey);

  Future<RefundSuggestion> confirm(
    String creditId, {
    String? originalId,
  }) async {
    final done = await _container
        .read(refundsApiProvider)
        .confirm(
          creditId,
          originalId: originalId,
          idempotencyKey: _key('confirm', creditId),
        );
    _keys.remove('confirm:$creditId');
    if (refresh) refreshAfterRefundWrite(_container);
    return done;
  }

  /// "Not a refund", and the Undo of [confirm].
  Future<RefundSuggestion> reject(String creditId) async {
    final done = await _container
        .read(refundsApiProvider)
        .reject(creditId, idempotencyKey: _key('reject', creditId));
    _keys.remove('reject:$creditId');
    if (refresh) refreshAfterRefundWrite(_container);
    return done;
  }
}

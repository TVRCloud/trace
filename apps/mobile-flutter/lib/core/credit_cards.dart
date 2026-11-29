import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/credit_cards_api.dart';
import 'providers.dart';

final creditCardsApiProvider = Provider<CreditCardsApi>(
  (ref) => CreditCardsApi(ref.watch(reviewApiProvider)),
);

/// Every card with its dues. Invalidated by the `transactions`, `accounts`
/// and `statements` realtime resources (see `realtime_dispatcher.dart`).
final creditSummaryProvider = FutureProvider.autoDispose<CreditSummary>(
  (ref) => ref.watch(creditCardsApiProvider).summary(),
);

/// One card's statements and open cycle.
final cardStatementsProvider = FutureProvider.autoDispose
    .family<CardStatements, String>(
      (ref, accountId) =>
          ref.watch(creditCardsApiProvider).statements(accountId),
    );

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/rewards_api.dart';
import 'providers.dart';

final rewardsApiProvider = Provider<RewardsApi>(
  (ref) => RewardsApi(ref.watch(reviewApiProvider)),
);

/// One card's rewards: the rule and the last three cycles. A rule is a field
/// of the account, so the `accounts` realtime resource refreshes it, and
/// spending refreshes the estimate (see `realtime_dispatcher.dart`).
final cardRewardsProvider = FutureProvider.autoDispose
    .family<CardRewards, String>(
      (ref, accountId) => ref.watch(rewardsApiProvider).forCard(accountId),
    );

/// What every card with a rule is earning this cycle. Only a hint on the
/// cards list, so a server that cannot answer simply shows nothing.
final rewardsOverviewProvider = FutureProvider.autoDispose<RewardsOverview?>((
  ref,
) async {
  try {
    return await ref.watch(rewardsApiProvider).overview();
  } catch (_) {
    return null;
  }
});

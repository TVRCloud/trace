import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/subscriptions_api.dart';
import 'providers.dart';

final subscriptionsApiProvider = Provider<SubscriptionsApi>(
  (ref) => SubscriptionsApi(ref.watch(reviewApiProvider)),
);

/// Every detected subscription, dismissed and stopped ones included. Invalidated
/// by the `subscriptions` and `transactions` realtime resources (see
/// `realtime_dispatcher.dart`), because the server finds them again from the
/// expense history on every read.
final subscriptionsProvider = FutureProvider.autoDispose<List<Subscription>>((
  ref,
) {
  return ref.watch(subscriptionsApiProvider).list();
});

/// The groups the screen shows.
class SubscriptionGroups {
  const SubscriptionGroups({
    required this.review,
    required this.confirmed,
    required this.stopped,
    required this.dismissed,
  });

  /// Found but not yet looked at, still charging.
  final List<Subscription> review;
  final List<Subscription> confirmed;

  /// Not charged for a while and not dismissed: probably cancelled.
  final List<Subscription> stopped;
  final List<Subscription> dismissed;

  /// What counts toward the cost: still charging and not dismissed.
  List<Subscription> get counted => [...review, ...confirmed];

  int get monthly => counted.fold(0, (s, x) => s + x.monthlyCost);
  int get yearly => counted.fold(0, (s, x) => s + x.yearlyCost);
  bool get isEmpty =>
      review.isEmpty &&
      confirmed.isEmpty &&
      stopped.isEmpty &&
      dismissed.isEmpty;

  /// The charge coming soonest among those that count; null when none has a date.
  Subscription? get nextUp {
    final dated = counted.where((s) => s.nextDate != null).toList()
      ..sort((a, b) => a.nextDate!.compareTo(b.nextDate!));
    return dated.isEmpty ? null : dated.first;
  }

  factory SubscriptionGroups.of(List<Subscription> all) {
    int byNext(Subscription a, Subscription b) {
      final x = a.nextDate, y = b.nextDate;
      if (x == null && y == null) return b.monthlyCost.compareTo(a.monthlyCost);
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    }

    List<Subscription> pick(bool Function(Subscription) test) =>
        all.where(test).toList()..sort(byNext);
    return SubscriptionGroups(
      review: pick((s) => s.status == SubscriptionStatus.detected && s.active),
      confirmed: pick(
        (s) => s.status == SubscriptionStatus.confirmed && s.active,
      ),
      stopped: pick(
        (s) => s.status != SubscriptionStatus.dismissed && !s.active,
      ),
      dismissed: pick((s) => s.status == SubscriptionStatus.dismissed),
    );
  }
}

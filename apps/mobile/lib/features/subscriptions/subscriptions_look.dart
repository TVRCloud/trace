import 'package:intl/intl.dart';

import '../../core/api/subscriptions_api.dart';
import '../recurring/recurring_look.dart' show daysUntil;

/// "Weekly", "Monthly", "Every 3 months", "Yearly".
String cadenceLabel(String cadence) => switch (cadence) {
  'weekly' => 'Weekly',
  'quarterly' => 'Every 3 months',
  'yearly' => 'Yearly',
  _ => 'Monthly',
};

/// When the next charge is expected, in words: "Charges tomorrow", "Next in 9
/// days", "Expected 3 days ago" for one that is late, the date once it is more
/// than a month away.
String nextText(Subscription s, DateTime now) {
  final next = s.nextDate;
  if (!s.active) return 'No charge for a while';
  if (next == null) return 'Next date unknown';
  final d = daysUntil(next, now);
  if (d < -1) return 'Expected ${-d} days ago';
  if (d == -1) return 'Expected yesterday';
  if (d == 0) return 'Charges today';
  if (d == 1) return 'Charges tomorrow';
  if (d <= 31) return 'Next in $d days';
  return 'Next ${DateFormat('d MMM yyyy').format(next)}';
}

/// "Fri, 31 Oct" (with the year when it is not this year).
String chargeDate(DateTime d, DateTime now) =>
    DateFormat(d.year == now.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy').format(d);

/// One slice of the cost bar: a name and its monthly cost.
class CostSlice {
  const CostSlice(this.label, this.monthly, this.category);
  final String label;
  final int monthly;

  /// The category the slice takes its colour from; empty for "Others".
  final String category;
}

/// The biggest [top] subscriptions by monthly cost, then the rest as one
/// "Others" slice. Empty when nothing costs anything.
List<CostSlice> costSlices(List<Subscription> counted, {int top = 4}) {
  final sorted = [...counted.where((s) => s.monthlyCost > 0)]
    ..sort((a, b) => b.monthlyCost.compareTo(a.monthlyCost));
  final slices = [
    for (final s in sorted.take(top))
      CostSlice(s.merchant, s.monthlyCost, s.category),
  ];
  final rest = sorted.skip(top).fold<int>(0, (n, s) => n + s.monthlyCost);
  if (rest > 0) slices.add(CostSlice('Others', rest, ''));
  return slices;
}

/// How much of the total a slice is, as a whole percent.
int sharePercent(CostSlice s, List<CostSlice> all) {
  final total = all.fold<int>(0, (n, x) => n + x.monthly);
  return total <= 0 ? 0 : (s.monthly * 100 / total).round();
}

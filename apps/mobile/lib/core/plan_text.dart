// The money plan's words and small sums (ADR 0036, research 3.4). The same sentences as the web
// (`apps/web/src/utils/plan-text.ts`, `plan-split.ts`, `plan-buckets.ts`, `plan-breakdown.ts`, `month-end.ts`):
// change both together. Over plan reads "₹X more than planned", never red, never blame. Pure Dart, tested by
// `test/money_plan_test.dart`.
import 'api/models.dart';
import 'api/plan_api.dart';
import 'money.dart';

/// Whole rupees, or the currency sign and dots under Hide balance (every plan sentence takes `hidden`).
String _money(int paise, [bool hidden = false]) => hidden ? hiddenMoney() : formatRupees(paise);
String _plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "2026-11" or "2026-11-30" to "November".
String planMonthName(String month) {
  final m = month.length >= 7 ? int.tryParse(month.substring(5, 7)) : null;
  return _monthNames[((m ?? 1) - 1).clamp(0, 11)];
}

/// "2026-12-15" to "15 Dec" (day first).
String dayMonth(String date) {
  if (date.length < 10) return date;
  final d = int.tryParse(date.substring(8, 10)) ?? 0;
  final m = (int.tryParse(date.substring(5, 7)) ?? 1) - 1;
  return '$d ${_shortMonths[m.clamp(0, 11)]}';
}

/// "Left to spend this month", "Left to spend in November", or "more than planned this month" under the figure
/// when it is below zero. [month] null means the current month.
String leftCaption(int left, String? month) {
  final when = month == null ? 'this month' : 'in ${planMonthName(month)}';
  return left < 0 ? 'more than planned $when' : 'Left to spend $when';
}

/// "About ₹990 a day for 12 days", "About ₹990 for today, the last day of the month"; null without a per-day figure.
String? perDayText(int? perDay, int daysLeft, {bool hidden = false}) {
  if (perDay == null || daysLeft < 1) return null;
  return daysLeft == 1
      ? 'About ${_money(perDay, hidden)} for today, the last day of the month'
      : 'About ${_money(perDay, hidden)} a day for $daysLeft days';
}

/// Over plan, instead of a per-day figure.
String nextMonthText(int daysLeft) =>
    daysLeft <= 1 ? 'Next month starts tomorrow.' : 'Next month starts in $daysLeft days.';

/// "₹2,300 more than planned this month. Next month starts in 6 days." [overBy] is the server's figure.
String overPlanText(int overBy, int daysLeft, {bool hidden = false}) => '${_money(overBy, hidden)} more than planned this month. ${nextMonthText(daysLeft)}';

/// Where the figure comes from when it is not the person's own take-home pay; null for "set".
String? basisText(PlanBasis basis) => switch (basis) {
  PlanBasis.average => 'Based on your average income over the last 3 months',
  PlanBasis.budgets => 'From your budgets',
  _ => null,
};

/// Where the confidence line leads.
enum ConfidenceTarget { review, categories, none }

/// Why the figure is rough, most useful reason first, from the server's `confidence.reasons`; null when it is good.
({String text, ConfidenceTarget to})? confidenceLine(PlanConfidence c, {String? partialFrom, bool hidden = false}) {
  if (!c.rough) return null;
  bool has(String r) => c.reasons.contains(r);
  if (has('waiting') && c.waitingCount > 0) {
    final what = c.waitingAmount > 0 ? ' (${_money(c.waitingAmount, hidden)})' : '';
    return (
      text:
          'Rough: ${_plural(c.waitingCount, 'payment')} waiting in Review$what ${c.waitingCount == 1 ? "isn't" : "aren't"} counted yet',
      to: ConfidenceTarget.review,
    );
  }
  if (has('unsorted') && c.unsorted > 0) {
    return (text: "Rough: ${_money(c.unsorted, hidden)} isn't sorted into needs, wants or savings", to: ConfidenceTarget.categories);
  }
  if (has('average')) {
    return (text: 'Rough: based on your average income. Set your take-home pay for a firmer figure', to: ConfidenceTarget.none);
  }
  if (has('noIncome')) {
    return (text: 'Rough: from your budgets only. Add your take-home pay for the full picture', to: ConfidenceTarget.none);
  }
  if (has('partial') && partialFrom != null) {
    return (text: 'Rough: counted since you started on ${dayMonth(partialFrom)}', to: ConfidenceTarget.none);
  }
  if (has('partial')) return (text: "Rough: this is your first month, so part of it isn't counted", to: ConfidenceTarget.none);
  return (text: "Rough: some of this month's money isn't counted yet", to: ConfidenceTarget.none);
}

/// "Wants: ₹17,200 left of ₹26,400", or "Wants: ₹1,200 more than the ₹26,400 planned".
String wantsLine({required int target, required int spent, bool hidden = false}) {
  final left = target - spent;
  return left >= 0
      ? 'Wants: ${_money(left, hidden)} left of ${_money(target, hidden)}'
      : 'Wants: ${_money(-left, hidden)} more than the ${_money(target, hidden)} planned';
}

/// Wants pace: the server's `ahead` (set only past 10% of the target) says so, else "on pace". No needs warnings,
/// ever.
String wantsPaceText({required int? ahead, bool hidden = false}) =>
    ahead != null && ahead > 0 ? 'Wants are ${_money(ahead, hidden)} ahead of pace.' : 'Wants are on pace.';

/// "₹5,600 still to save." or "Savings target reached." ([reached] is the server's word).
String savingsText({required int target, required int saved, bool reached = false, bool hidden = false}) {
  final toGo = target - saved;
  return reached || toGo <= 0 ? 'Savings target reached.' : '${_money(toGo, hidden)} still to save.';
}

/// The soft line when a bucket's budgets add up to more than its target; null when they fit.
String? overTargetText(String bucket, {required int inBudgets, required int target, required int percent, bool hidden = false}) {
  if (inBudgets <= target) return null;
  return 'Budgets in $bucket add up to ${_money(inBudgets, hidden)}, ${_money(inBudgets - target, hidden)} more than your $percent%.';
}

/// The weekly review's line.
String weeklySplitText({required int needs, required int wants, int? wantsShare, int? wantsPlan, bool hidden = false}) {
  final head = 'This week: ${_money(needs, hidden)} on needs, ${_money(wants, hidden)} on wants.';
  if (wantsShare == null || wantsPlan == null) return head;
  return '$head Wants are at $wantsShare% of take-home this month (plan $wantsPlan%).';
}

/// The month-end card: "November ended with ₹6,200 left. Did you move it to savings?"
String monthEndText(String month, int left, {bool hidden = false}) =>
    '${planMonthName(month)} ended with ${_money(left, hidden)} left. Did you move it to savings?';

/// Days into a month the month-end card may still show.
const monthEndDays = 7;

/// The month (YYYY-MM) the month-end card asks about, or null: only in the first week of a month, and not after
/// "Not now" (or a recorded transfer) for it. [today] is YYYY-MM-DD.
String? monthEndToAsk(String today, String? dismissed) {
  if (today.length < 10) return null;
  if ((int.tryParse(today.substring(8, 10)) ?? 99) > monthEndDays) return null;
  final y = int.parse(today.substring(0, 4));
  final m = int.parse(today.substring(5, 7));
  final last = m == 1 ? '${y - 1}-12' : '$y-${(m - 1).toString().padLeft(2, '0')}';
  return dismissed == last ? null : last;
}

// ---- The split ---------------------------------------------------------------------------------------------------

/// A preset split ("50/30/20").
typedef SplitPreset = ({String id, int needs, int wants, int savings});

const splitPresets = <SplitPreset>[
  (id: '50/30/20', needs: 50, wants: 30, savings: 20),
  (id: '60/20/20', needs: 60, wants: 20, savings: 20),
  (id: '70/20/10', needs: 70, wants: 20, savings: 10),
];

/// "50/30/20".
String splitLabel(SplitPercent s) => '${s.needs}/${s.wants}/${s.savings}';

/// The chip a saved split matches: a preset id, `custom`, or `off` for no split.
String splitChoiceOf(SplitPercent? s) {
  if (s == null) return 'off';
  final label = splitLabel(s);
  return splitPresets.any((p) => p.id == label) ? label : 'custom';
}

/// Three typed percents: whole numbers from 0 to 100 that add up to 100. Either the split or the error.
({SplitPercent? split, String? error}) parseCustomSplit(String needs, String wants, String savings) {
  final parts = [needs.trim(), wants.trim(), savings.trim()];
  if (parts.any((t) => t.isEmpty)) return (split: null, error: 'Enter a percent for needs, wants and savings.');
  if (parts.any((t) => !RegExp(r'^\d{1,3}$').hasMatch(t))) return (split: null, error: 'Use whole percents, like 50.');
  final n = [for (final p in parts) int.parse(p)];
  if (n.any((x) => x > 100)) return (split: null, error: 'Each part can be at most 100%.');
  final total = n[0] + n[1] + n[2];
  if (total != 100) return (split: null, error: 'These add up to $total%. Make them add up to 100%.');
  return (split: SplitPercent(needs: n[0], wants: n[1], savings: n[2]), error: null);
}

/// What each part of the split comes to on a take-home figure; savings takes the rounding so the parts add up.
({int needs, int wants, int savings}) splitAmounts(int income, SplitPercent s) {
  final needs = (income * s.needs / 100).round();
  final wants = (income * s.wants / 100).round();
  return (needs: needs, wants: wants, savings: income - needs - wants);
}

// ---- Buckets -----------------------------------------------------------------------------------------------------

/// A category's bucket; null (and every category from before buckets) is not sorted.
Bucket? bucketOf(Category? c) => Bucket.parse(c?.bucket);

/// Live expense categories in each bucket, in the person's order, "not sorted" last (always four groups).
List<({Bucket? bucket, List<Category> items})> categoriesByBucket(Iterable<Category> categories) {
  final live = categories.where((c) => c.kind == 'expense' && !c.isArchived).toList()
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return [
    for (final b in <Bucket?>[...Bucket.values, null]) (bucket: b, items: live.where((c) => bucketOf(c) == b).toList()),
  ];
}

/// The bucket changes the setup sheet sends in one batch: only categories whose bucket moved.
List<BucketChange> bucketChanges(Map<String, Bucket?> original, Map<String, Bucket?> edited) => [
  for (final e in edited.entries)
    if (original[e.key] != e.value) (id: e.key, bucket: e.value),
];

/// Accounts the setup offers as savings: live savings and investment accounts, and any other already counted.
List<Account> savingsCandidates(Iterable<Account> accounts) => [
  for (final a in accounts)
    if (!a.isArchived && a.type != 'credit_card' && (a.type == 'savings' || a.type == 'investment' || a.countsAsSavings))
      a,
];

/// Default categories the plan offers to existing people who lack them (never created silently).
/// [key] is what `PUT /api/categories/buckets` takes in `addDefaults`.
const planDefaults = <({String key, String name, Bucket bucket})>[
  (key: 'investments', name: 'Investments', bucket: Bucket.savings),
  (key: 'emi', name: 'EMI', bucket: Bucket.need),
];

/// Which of Investments and EMI are missing from the person's expense categories (by name, any case; archived
/// ones count as present).
List<({String key, String name, Bucket bucket})> missingPlanDefaults(Iterable<Category> categories) {
  final names = {for (final c in categories) if (c.kind == 'expense') c.name.trim().toLowerCase()};
  return [for (final d in planDefaults) if (!names.contains(d.name.toLowerCase())) d];
}

// ---- The breakdown -----------------------------------------------------------------------------------------------

/// One line of "How this is worked out". [amount] is shown without a sign; [minus] says it is taken away.
typedef BreakdownLine = ({String key, String label, int amount, bool minus, String? detail});

/// "Netflix 15 Dec, Airtel 20 Dec, +2".
String? shortList(List<String> items, [int shown = 2]) {
  if (items.isEmpty) return null;
  final head = items.take(shown).join(', ');
  return items.length > shown ? '$head, +${items.length - shown}' : head;
}

String _capitalise(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// The breakdown's lines in order, ending with Left to spend: income − savings − spent − bills − kept. Empty lines
/// are left out, except spent. [categoryName] names a category id (null for none).
List<BreakdownLine> breakdownLines(MoneyPlan plan, String Function(String? id) categoryName, {bool hidden = false}) {
  final budgetsOnly = plan.basis == PlanBasis.budgets;
  final lines = <BreakdownLine>[
    if (budgetsOnly)
      (
        key: 'income',
        label: 'Left in your budgets',
        amount: plan.leftInBudgets,
        minus: false,
        detail: 'Add your take-home pay for the full picture',
      )
    else
      (
        key: 'income',
        label: plan.basis == PlanBasis.set ? 'Take-home pay (set by you)' : 'Average income, last 3 months',
        amount: plan.incomePlan,
        minus: false,
        detail: 'Came in so far: ${_money(plan.cameIn, hidden)}',
      ),
  ];
  if (!budgetsOnly && plan.savingsSetAside > 0) {
    final toGo = plan.savingsSetAside - plan.saved;
    lines.add((
      key: 'savings',
      label: 'Savings set aside',
      amount: plan.savingsSetAside,
      minus: true,
      detail: toGo > 0 ? 'Saved ${_money(plan.saved, hidden)}, ${_money(toGo, hidden)} to go' : 'Saved ${_money(plan.saved, hidden)}',
    ));
  }
  if (!budgetsOnly) {
    final parts = [
      if (plan.spentNeeds != 0) 'needs ${_money(plan.spentNeeds, hidden)}',
      if (plan.spentWants != 0) 'wants ${_money(plan.spentWants, hidden)}',
      if (plan.spentUnsorted != 0) 'not sorted ${_money(plan.spentUnsorted, hidden)}',
    ];
    lines.add((
      key: 'spent',
      label: 'Spent so far',
      amount: plan.spent,
      minus: true,
      detail: parts.isEmpty ? null : _capitalise(parts.join(', ')),
    ));
  }
  String billName(PlanBill b) => '${b.payee.isEmpty ? categoryName(b.categoryId) : b.payee} ${dayMonth(b.date)}';
  if (budgetsOnly) {
    // A bill in a budgeted category is already inside its budget: only the rest comes off, which is the budgets'
    // left less the server's figure.
    final outside = plan.leftInBudgets - (plan.leftToSpend ?? 0);
    final budgeted = {for (final b in plan.budgets) if (b.active) b.categoryId};
    final names = [for (final b in plan.bills) if (b.categoryId == null || !budgeted.contains(b.categoryId)) billName(b)];
    if (outside != 0) {
      lines.add((key: 'bills', label: 'Bills due outside your budgets', amount: outside, minus: true, detail: shortList(names)));
    }
  } else if (plan.billsTotal > 0) {
    lines.add((
      key: 'bills',
      label: 'Bills still due',
      amount: plan.billsTotal,
      minus: true,
      detail: shortList([for (final b in plan.bills) billName(b)]),
    ));
  }
  if (!budgetsOnly && plan.keptTotal > 0) {
    lines.add((
      key: 'kept',
      label: 'Kept for needs budgets',
      amount: plan.keptTotal,
      minus: true,
      detail: shortList([for (final k in plan.kept) '${categoryName(k.categoryId)} ${_money(k.amount, hidden)}']),
    ));
  }
  // Same rule as the web's `breakdownLines`: the sign of Left to spend decides, so a plan without `overBy` reads alike.
  final left = plan.leftToSpend ?? 0;
  lines.add((key: 'left', label: left < 0 ? 'More than planned' : 'Left to spend', amount: left.abs(), minus: false, detail: null));
  return lines;
}

/// Card bills as information: "HDFC ₹22,601 on 5 Jan". Already counted when spent, so never taken away.
List<String> cardDueLines(List<PlanCardDue> cards, {bool hidden = false}) => [
  for (final c in cards)
    if (c.owed > 0) '${c.name} ${_money(c.owed, hidden)}${c.dueDate == null ? '' : ' on ${dayMonth(c.dueDate!)}'}',
];

/// A bar's fill for [value] of [target]: 0 to 1; a target of 0 fills nothing.
double barFill(int value, int target) => target <= 0 || value <= 0 ? 0 : (value / target).clamp(0.0, 1.0);

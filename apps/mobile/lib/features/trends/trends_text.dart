import '../../core/api/trends_api.dart';
import '../plan/plan_look.dart';

// The words on the Trends screen. Pure, so the tests (and TalkBack) read the same sentences. Every builder takes
// `hidden` (Hide balance): amounts become dots, spoken ones "hidden", never a regex over finished text.

const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _long = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Dec", the x label under a bar ("" for a key that is not YYYY-MM).
String shortMonth(TrendsPeriod p) => p.month >= 1 && p.month <= 12 ? _short[p.month - 1] : '';

/// "December".
String longMonth(TrendsPeriod p) => p.month >= 1 && p.month <= 12 ? _long[p.month - 1] : p.key;

/// "25 Nov" from "2026-11-25" (null when it is not a date).
String? _day(String? ymd) {
  if (ymd == null || ymd.length < 10) return null;
  final m = int.tryParse(ymd.substring(5, 7));
  final d = int.tryParse(ymd.substring(8, 10));
  if (m == null || d == null || m < 1 || m > 12) return null;
  return '$d ${_short[m - 1]}';
}

/// "25 Nov – 24 Dec", or the month's name when the dates are missing.
String periodRange(TrendsPeriod p) {
  final a = _day(p.start);
  final b = _day(p.end);
  return a == null || b == null ? longMonth(p) : '$a – $b';
}

/// "so far, 11 days left" for the current period, else null.
String? partialNote(TrendsPeriod p) {
  if (!p.current) return null;
  final n = p.daysLeft;
  if (n == null) return 'so far';
  return 'so far, $n ${n == 1 ? 'day' : 'days'} left';
}

/// "Received ₹95,000 · Spent ₹41,900 · Saved ₹5,000 (5%)". No "Received" with no income; a negative saving reads "Took
/// out ₹X from savings". Same words as the web's `summaryLine`.
String summaryLine(TrendsPeriod p, {required bool hidden}) {
  final rate = p.savingsRate == null ? '' : ' (${p.savingsRate}%)';
  return [
    if (p.income > 0) 'Received ${planMoney(p.income, hidden)}',
    'Spent ${planMoney(p.spent, hidden)}',
    if (p.saved < 0) 'Took out ${planMoney(-p.saved, hidden)} from savings' else 'Saved ${planMoney(p.saved, hidden)}$rate',
  ].join(' · ');
}

/// What a bar says to TalkBack.
String barSpoken(TrendsPeriod p, {required bool split, required bool hidden}) {
  final note = partialNote(p);
  final parts = <String>[
    '${longMonth(p)}${note == null ? '' : ', $note'}',
    if (p.income > 0) 'Received ${planSpoken(p.income, hidden)}',
    if (split)
      'Spent ${planSpoken(p.spent, hidden)}: needs ${planSpoken(p.needs, hidden)}, wants ${planSpoken(p.wants, hidden)}, '
          'not sorted ${planSpoken(p.unsorted, hidden)}'
    else
      'Spent ${planSpoken(p.spent, hidden)}',
    if (p.saved < 0)
      'Took out ${planSpoken(-p.saved, hidden)} from savings'
    else
      'Saved ${planSpoken(p.saved, hidden)}${p.savingsRate == null ? '' : ', ${p.savingsRate} percent of what you received'}',
  ];
  return parts.join('. ');
}

/// The whole chart in one sentence: how spending moved from the first period to the last.
String chartSpoken(List<TrendsPeriod> periods, {required bool hidden}) {
  if (periods.isEmpty) return 'Spending by month';
  final a = periods.first;
  final b = periods.last;
  if (periods.length == 1) {
    return 'Spending, ${longMonth(b)}: ${planSpoken(b.spent, hidden)}';
  }
  final word = b.spent > a.spent ? 'rose' : (b.spent < a.spent ? 'fell' : 'stayed');
  final tail = b.spent == a.spent
      ? 'at ${planSpoken(b.spent, hidden)}'
      : 'from ${planSpoken(a.spent, hidden)} in ${longMonth(a)} to ${planSpoken(b.spent, hidden)} in ${longMonth(b)}';
  return 'Spent $word $tail. Swipe through the bars for each month.';
}

/// "₹1,800 more than usual", "₹600 less than usual", "About the usual". Null when there is no usual to compare with.
String? changeWords(int? change, {required bool hidden}) {
  if (change == null) return null;
  if (hidden) return change == 0 ? 'About the usual' : (change > 0 ? 'More than usual' : 'Less than usual');
  if (change == 0) return 'About the usual';
  final amount = planMoney(change.abs(), false);
  return change > 0 ? '$amount more than usual' : '$amount less than usual';
}

/// A category's figure for the period: "₹8,200", or "−₹200 (refunds)" when refunds are bigger than the spend.
String categoryFigure(int paise, {required bool hidden}) {
  if (hidden) return planMoney(paise, true);
  return paise < 0 ? '${planMoney(paise, false)} (refunds)' : planMoney(paise, false);
}

/// "usual (3 months)" / "usual (1 month)", the header over the comparison.
String usualLabel(int fullPeriods) => fullPeriods <= 0
    ? 'usual'
    : 'usual ($fullPeriods ${fullPeriods == 1 ? 'month' : 'months'})';

/// "14 payments".
String paymentsLabel(int n) => '$n ${n == 1 ? 'payment' : 'payments'}';

/// "Months start on the 25th".
String monthStartNote(int day) {
  final suffix = (day % 100 >= 11 && day % 100 <= 13)
      ? 'th'
      : switch (day % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return 'Months start on the $day$suffix';
}

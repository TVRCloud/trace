/// What a spoken question asks for, worked out on the phone with plain rules
/// (no server, no model). Pure Dart so the phrase table is easy to test.
enum AskMetric { spend, income, saved, balance, budgetLeft, overBudget, biggest, recent, count }

/// A window of whole local days (both ends inclusive) and the window it is
/// compared with.
class AskRange {
  const AskRange({
    required this.from,
    required this.to,
    required this.label,
    required this.previousFrom,
    required this.previousTo,
    required this.previousLabel,
  });

  final DateTime from;
  final DateTime to;

  /// Said after the verb: "this week", "yesterday", "last month".
  final String label;
  final DateTime previousFrom;
  final DateTime previousTo;

  /// "last week", "the day before".
  final String previousLabel;

  int get days => to.difference(from).inDays + 1;
}

class AskQuery {
  const AskQuery({
    required this.metric,
    required this.range,
    this.category,
    this.merchant,
    this.heard = '',
    this.take = 5,
    this.ranged = true,
  });

  final AskMetric metric;
  final AskRange range;

  /// A category the person named, as the server spells it ("food").
  final String? category;

  /// A merchant the person named, as said (lower case).
  final String? merchant;

  /// The text this was read from.
  final String heard;

  /// How many rows a "last N transactions" question wants.
  final int take;

  /// The words named a time (or the question needs none). False for "what did I spend": more may be coming.
  final bool ranged;

  // Equal questions are one provider key, so asking again does not refetch.
  @override
  bool operator ==(Object other) =>
      other is AskQuery &&
      other.metric == metric &&
      other.category == category &&
      other.merchant == merchant &&
      other.range.from == range.from &&
      other.range.to == range.to &&
      other.heard == heard &&
      other.take == take;

  @override
  int get hashCode => Object.hash(metric, category, merchant, range.from, range.to, heard, take);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Monday on or before [d]; the same week start as Weekly review.
DateTime _weekStart(DateTime d) => _addDays(_day(d), 1 - d.weekday);

int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

AskRange _today(DateTime now) {
  final t = _day(now);
  return AskRange(
    from: t,
    to: t,
    label: 'today',
    previousFrom: _addDays(t, -1),
    previousTo: _addDays(t, -1),
    previousLabel: 'yesterday',
  );
}

AskRange _yesterday(DateTime now) {
  final y = _addDays(_day(now), -1);
  return AskRange(
    from: y,
    to: y,
    label: 'yesterday',
    previousFrom: _addDays(y, -1),
    previousTo: _addDays(y, -1),
    previousLabel: 'the day before',
  );
}

AskRange _thisWeek(DateTime now) {
  final s = _weekStart(now);
  final t = _day(now);
  final elapsed = t.difference(s).inDays;
  final prev = _addDays(s, -7);
  return AskRange(
    from: s,
    to: t,
    label: 'this week',
    previousFrom: prev,
    previousTo: _addDays(prev, elapsed),
    previousLabel: 'the same days last week',
  );
}

AskRange _lastWeek(DateTime now) {
  final s = _addDays(_weekStart(now), -7);
  return AskRange(
    from: s,
    to: _addDays(s, 6),
    label: 'last week',
    previousFrom: _addDays(s, -7),
    previousTo: _addDays(s, -1),
    previousLabel: 'the week before',
  );
}

AskRange _thisMonth(DateTime now) {
  final s = DateTime(now.year, now.month, 1);
  final t = _day(now);
  final prevStart = DateTime(now.year, now.month - 1, 1);
  final prevDays = _daysIn(prevStart.year, prevStart.month);
  final elapsed = t.day < prevDays ? t.day : prevDays;
  return AskRange(
    from: s,
    to: t,
    label: 'this month',
    previousFrom: prevStart,
    previousTo: _addDays(prevStart, elapsed - 1),
    previousLabel: 'the same days last month',
  );
}

AskRange _lastMonth(DateTime now) {
  final s = DateTime(now.year, now.month - 1, 1);
  final e = DateTime(s.year, s.month, _daysIn(s.year, s.month));
  final ps = DateTime(s.year, s.month - 1, 1);
  return AskRange(
    from: s,
    to: e,
    label: 'last month',
    previousFrom: ps,
    previousTo: DateTime(ps.year, ps.month, _daysIn(ps.year, ps.month)),
    previousLabel: 'the month before',
  );
}

AskRange _lastDays(DateTime now, int n) {
  final t = _day(now);
  final s = _addDays(t, 1 - n);
  return AskRange(
    from: s,
    to: t,
    label: 'in the last $n days',
    previousFrom: _addDays(s, -n),
    previousTo: _addDays(s, -1),
    previousLabel: 'the $n days before',
  );
}

AskRange _thisYear(DateTime now) {
  final s = DateTime(now.year, 1, 1);
  final t = _day(now);
  final elapsed = t.difference(s).inDays;
  final ps = DateTime(now.year - 1, 1, 1);
  return AskRange(
    from: s,
    to: t,
    label: 'this year',
    previousFrom: ps,
    previousTo: _addDays(ps, elapsed),
    previousLabel: 'the same days last year',
  );
}

const _weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

/// The latest [weekday] (1 to 7) that is not in the future: today if it is
/// that day.
AskRange _onWeekday(DateTime now, int weekday, {bool before = false}) {
  final t = _day(now);
  var back = (t.weekday - weekday) % 7;
  // "last Monday" said on a Monday is a week ago, not today.
  if (before && back == 0) back = 7;
  final d = _addDays(t, -back);
  return AskRange(
    from: d,
    to: d,
    label: 'on ${_weekdays[weekday - 1][0].toUpperCase()}${_weekdays[weekday - 1].substring(1)}',
    previousFrom: _addDays(d, -7),
    previousTo: _addDays(d, -7),
    previousLabel: 'the week before',
  );
}

const _numberWords = {
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'ten': 10,
  'fourteen': 14,
  'fifteen': 15,
  'thirty': 30,
};

const _moreNumbers = {'eight': 8, 'nine': 9};

const _aliases = {
  'restaurant': 'food',
  'restaurants': 'food',
  'eating': 'food',
  'eating out': 'food',
  'petrol': 'fuel',
  'diesel': 'fuel',
  'gas': 'fuel',
  'grocery': 'groceries',
  'medicine': 'health',
  'medicines': 'health',
  'doctor': 'health',
  'electricity': 'utilities',
  'movies': 'entertainment',
  'movie': 'entertainment',
  'taxi': 'transport',
  'cab': 'transport',
};

const _rangeStarts = {
  'today',
  'yesterday',
  'this',
  'last',
  'in',
  'during',
  'over',
  'the',
  'on',
  'so',
  'each',
  'every',
  'since',
  'for',
};

String _clean(String text) =>
    _heard(text.toLowerCase().replaceAll(RegExp(r"[^a-z0-9&' ]+"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim());

/// What recognisers get wrong about money questions, put right: the call-name and polite lead-ins, words split or
/// swapped for ones that sound the same ("this weak", "to day", "expanses"), and "month to date" style phrases.
/// The assistant's name and what recognisers make of it.
const _callNames = 'munshi|munchi|munshee|monshi|munchie|munshie|moonshi|mumshi|munsi|monsi|munchy|munshy|manshi|mansi';

/// Only the assistant's name was said ("hey Munshi"): a greeting, not a question, so the card keeps listening.
bool isCallNameOnly(String text) {
  final t = text.toLowerCase().replaceAll(RegExp(r"[^a-z0-9&' ]+"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (RegExp('^(?:(?:hey|hi|ok|okay) )?(?:$_callNames)\$').hasMatch(t)) return true;
  // "hey" and one word the recogniser made of the name ("hey Mumbai"): a greeting unless it already is a question.
  // Only "hey"/"hi", and not a plain reply ("hi there", "hey thanks"), so those still get the help.
  return RegExp(r'^(?:hey|hi) \w+$').hasMatch(t) &&
      !RegExp(r'\b(?:there|thanks|thank|cancel|stop|bye|yes|no|nothing)$').hasMatch(t) &&
      parseAsk(t, DateTime.now()) == null;
}

String _heard(String t) {
  var s = t
      .replaceAll(RegExp('^(?:(?:hey|hi|ok|okay) )?(?:$_callNames) '), '')
      .replaceAll(RegExp(r'^(?:hey|hi|ok|okay) \w+ (?=(?:what|how|which|show|tell|list|am|did|do|have|whats)\b)'), '')
      .replaceAll(RegExp(r'^(?:hey|hi|ok|okay) (?=(?:what|how|which|show|tell|list|am|did|do|have|whats)\b)'), '')
      .replaceAll(RegExp(r'\b(?:please|kindly|um+|uh+|er+|like|basically)\b'), ' ')
      .replaceAll(RegExp(r'\b(?:can|could|would) you (?:tell|show|give) me\b'), 'tell me')
      .replaceAll(RegExp(r'\b(?:i want|i would like|i need|i d like) to (?:know|see)\b'), 'tell me')
      .replaceAll(RegExp(r'\bto day\b'), 'today')
      .replaceAll(RegExp(r'\byester day\b'), 'yesterday')
      .replaceAllMapped(RegExp(r'\b(this|last|past|previous|current) (?:weak|wick|wiki|we k)\b'), (m) => '${m[1]} week')
      .replaceAllMapped(RegExp(r'\b(this|last|past|previous|current) (?:mount|moth|month s)\b'), (m) => '${m[1]} month')
      .replaceAll(RegExp(r'\b(?:expanse|expanses|expense s)\b'), 'expenses')
      .replaceAll(RegExp(r'\b(?:balanced|ballance)\b'), 'balance')
      .replaceAll(RegExp(r'\bmonth to date\b'), 'this month')
      .replaceAll(RegExp(r'\bweek to date\b'), 'this week')
      .replaceAll(RegExp(r'\byear to date\b'), 'this year')
      .replaceAll(RegExp(r'\b(?:rupees|rupee|rs|inr)\b'), ' ')
      .replaceAllMapped(RegExp(r'\b(?:in|during|over) the (last|past|this|current)\b'), (m) => '${m[1]}')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return s;
}

bool _has(String t, String pattern) => RegExp('\\b(?:$pattern)\\b').hasMatch(t);

const _months = [
  'january',
  'february',
  'march',
  'april',
  'may',
  'june',
  'july',
  'august',
  'september',
  'october',
  'november',
  'december',
];

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// A named month: the latest one that has begun (this year, or last year when it is still ahead).
AskRange _namedMonth(DateTime now, int month) {
  final year = month > now.month ? now.year - 1 : now.year;
  final s = DateTime(year, month, 1);
  final e = DateTime(year, month, _daysIn(year, month));
  final ps = DateTime(year, month - 1, 1);
  return AskRange(
    from: s,
    to: e.isAfter(_day(now)) ? _day(now) : e,
    label: 'in ${_cap(_months[month - 1])}',
    previousFrom: ps,
    previousTo: DateTime(ps.year, ps.month, _daysIn(ps.year, ps.month)),
    previousLabel: 'the month before',
  );
}

/// No window at all: for "last 5 transactions".
AskRange _anyTime(DateTime now) => AskRange(
  from: DateTime(2000),
  to: _day(now),
  label: '',
  previousFrom: DateTime(2000),
  previousTo: DateTime(2000),
  previousLabel: '',
);

/// The window the question names. When it names two ("this week compared to last week") the first one said wins and
/// the other becomes what it is compared with anyway.
AskRange? _rangeIn(String t, DateTime now) {
  final found = <(int, AskRange)>[];
  void look(String pattern, AskRange Function() build) {
    final m = RegExp('\\b(?:$pattern)\\b').firstMatch(t);
    if (m != null) found.add((m.start, build()));
  }

  look('yesterday', () => _yesterday(now));
  look('today|so far today', () => _today(now));
  look('last week|past week|previous week', () => _lastWeek(now));
  look('this week|current week', () => _thisWeek(now));
  look('last month|past month|previous month', () => _lastMonth(now));
  look('this month|current month', () => _thisMonth(now));
  look('this year|so far this year|current year', () => _thisYear(now));
  final days = RegExp(r'\b(?:last|past) (\d+|[a-z]+) days\b').firstMatch(t);
  if (days != null) {
    final n = int.tryParse(days.group(1)!) ?? _numberWords[days.group(1)];
    if (n != null && n >= 2 && n <= 366) found.add((days.start, _lastDays(now, n)));
  }
  for (final (i, name) in _months.indexed) {
    // "may" is also a word: only a month when something like "in" or "for" comes before it.
    final pattern = name == 'may' ? r'\b(?:in|for|during|of) may\b' : '\\b$name\\b';
    final m = RegExp(pattern).firstMatch(t);
    if (m != null) found.add((m.start, _namedMonth(now, i + 1)));
  }
  for (final (i, name) in _weekdays.indexed) {
    final m = RegExp('\\b(?:on |last )?$name\\b').firstMatch(t);
    if (m != null) found.add((m.start, _onWeekday(now, i + 1, before: t.contains('last $name'))));
  }
  if (found.isEmpty) return null;
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found.first.$2;
}

/// Reads [text] as a question about the person's money, or null when it
/// does not look like one. [categories] are the category names the person
/// has (lower case, as the server spells them).
AskQuery? parseAsk(String text, DateTime now, {Iterable<String> categories = const []}) {
  final t = _clean(text);
  if (t.isEmpty) return null;

  // Someone telling the app what they spent ("spent 200 on lunch") is not asking: adding by voice is not built, and
  // reading it as a search for "lunch" would give an answer to a question nobody asked.
  final recent = RegExp(
    r'\b(?:last|latest|recent|past) (?:(\d+|two|three|four|five|six|seven|eight|nine|ten) )?(?:transactions?|expenses?|payments?|purchases?)\b',
  ).firstMatch(t);
  // A year ("2025") and a count of days or rows ("last 10 transactions") are not amounts.
  final withoutYears = t.replaceAll(RegExp(r'\b(19|20)\d{2}\b'), ' ');
  final hasAmount = recent == null &&
      RegExp(r'\b(\d{2,}|hundred|thousand|lakh)\b').hasMatch(withoutYears) &&
      !_has(t, r'(?:last|past) \d+ days');
  final asking = _has(t, 'how|what|whats|which|show|list|tell|total|am i|did i|do i|have i');
  if (hasAmount && !asking) return null;

  AskMetric? metric;
  var take = 5;
  if (_has(t, 'over budget|overspent|overspend|exceeded|exceed|within my budget|within budget|over my budget')) {
    metric = AskMetric.overBudget;
  } else if (_has(t, 'left|remaining|remain') && _has(t, 'budget|budgets|limit|spend|spending|to spend')) {
    metric = AskMetric.budgetLeft;
  } else if (recent != null) {
    metric = AskMetric.recent;
    final n = int.tryParse(recent.group(1) ?? '') ?? _numberWords[recent.group(1) ?? ''] ?? _moreNumbers[recent.group(1) ?? ''];
    if (n != null) take = n.clamp(1, 10);
  } else if (_has(t, 'biggest|largest|highest|most expensive|top expense|priciest')) {
    metric = AskMetric.biggest;
  } else if (_has(t, 'save|saved|saving|savings')) {
    metric = AskMetric.saved;
  } else if (_has(t, 'balance|how much money do i have|how much do i have|net worth')) {
    metric = AskMetric.balance;
  } else if (_has(t, 'income|earn|earned|received|salary|got paid|credited')) {
    metric = AskMetric.income;
  } else if (_has(t, 'how many')) {
    metric = AskMetric.count;
  } else if (_has(t, 'spend|spent|spending|expense|expenses|paid|pay|cost|costs|bought|buy|how much')) {
    metric = AskMetric.spend;
  }

  // Nothing recognised: say so. A guess ("how am I doing" read as total spent) is worse than "I didn't get that".
  if (metric == null) return null;
  final range = metric == AskMetric.recent ? _anyTime(now) : _rangeIn(t, now);

  String? category;
  for (final c in categories) {
    // "income" and "salary" are what an income question is about, not a filter.
    if (metric == AskMetric.income && (c == 'income' || c == 'salary')) continue;
    final name = c.toLowerCase().replaceAll('_', ' ');
    if (name.isEmpty) continue;
    final singular = name.endsWith('s') ? name.substring(0, name.length - 1) : name;
    if (_has(t, '${RegExp.escape(name)}|${RegExp.escape(singular)}')) {
      category = c;
      break;
    }
  }
  if (category == null) {
    for (final e in _aliases.entries) {
      if (_has(t, RegExp.escape(e.key))) {
        category = e.value;
        break;
      }
    }
  }

  String? merchant;
  if (category == null && const {AskMetric.spend, AskMetric.income, AskMetric.count, AskMetric.biggest, AskMetric.saved}.contains(metric)) {
    final m = RegExp(r"\b(?:at|on|to|from|for|in) ([a-z0-9&' ]+?)(?= (?:this|last|today|yesterday|in|during|over|on|so far)\b|$)")
        .allMatches(t)
        .map((m) => m.group(1)!.trim())
        .where((s) => s.isNotEmpty && !_rangeStarts.contains(s.split(' ').first) && !_weekdays.contains(s) && !_months.contains(s.split(' ').first))
        .where((s) => !_has(s, 'spending|expenses|money|total|average'))
        .firstOrNull;
    merchant = m;
  }

  return AskQuery(
    metric: metric,
    range: range ?? _thisMonth(now),
    category: category,
    merchant: merchant,
    heard: text.trim(),
    take: take,
    ranged: range != null || const {AskMetric.balance, AskMetric.budgetLeft, AskMetric.overBudget, AskMetric.recent}.contains(metric),
  );
}

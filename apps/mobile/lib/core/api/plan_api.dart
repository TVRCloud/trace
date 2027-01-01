// The money plan (ADR 0036): `GET /api/plan?month=YYYY-MM`, the Overview's `plan` summary and the setup sheet's
// one bulk write `PUT /api/categories/buckets`. Plain Dart. Amounts are integer paise; days are YYYY-MM-DD in the
// person's time zone. Every field is read leniently: a field an older or newer server leaves out reads as nothing,
// never as a crash.
import 'api_error.dart';
import 'budgets_api.dart';
import 'review_api.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;
String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
Map<String, dynamic> _obj(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  return const {};
}

/// Where an expense category's spending counts (ADR 0036). Null is "not sorted".
enum Bucket {
  need('need', 'Need', 'Needs'),
  want('want', 'Want', 'Wants'),
  savings('savings', 'Savings', 'Savings');

  const Bucket(this.wire, this.label, this.plural);

  /// The value on the wire: `need`, `want`, `savings`.
  final String wire;

  /// One category's bucket: "Need".
  final String label;

  /// The group: "Needs".
  final String plural;

  /// Null for null, "not sorted" or anything unknown.
  static Bucket? parse(Object? v) => switch (v) {
    'need' => Bucket.need,
    'want' => Bucket.want,
    'savings' => Bucket.savings,
    _ => null,
  };
}

/// What the plan income is built on: a figure the person set, the 3-month average, only budgets, or nothing yet.
enum PlanBasis {
  set,
  average,
  budgets,
  none;

  static PlanBasis parse(Object? v) => switch (v) {
    'set' => PlanBasis.set,
    'average' => PlanBasis.average,
    'budgets' => PlanBasis.budgets,
    _ => PlanBasis.none,
  };
}

/// How much to trust the figure, with the reasons a "rough" one is rough.
class PlanConfidence {
  const PlanConfidence({
    this.rough = false,
    this.reasons = const [],
    this.waitingCount = 0,
    this.waitingAmount = 0,
    this.unsorted = 0,
  });

  factory PlanConfidence.fromJson(Object? json) {
    final m = _obj(json);
    return PlanConfidence(
      rough: m['level'] == 'rough',
      reasons: [
        if (m['reasons'] case final List r)
          for (final x in r)
            if (x is String) x,
      ],
      waitingCount: _int(m['waitingCount']),
      waitingAmount: _int(m['waitingAmount']),
      unsorted: _int(m['unsorted']),
    );
  }

  final bool rough;

  /// Why it is rough, as the server says (`waiting`, `average`, `noIncome`, `unsorted`, `partial`); the app never
  /// works the reasons out itself. Empty from a server that sends none.
  final List<String> reasons;

  /// Payments that wait in Review under "Needs an account" (not counted yet).
  final int waitingCount;
  final int waitingAmount;

  /// Spent in categories that are not sorted into a bucket.
  final int unsorted;
}

/// The Overview's `plan` (`GET /api/overview`): enough for the Left to spend card. Null when no figure can be made.
class PlanSummary {
  const PlanSummary({
    required this.leftToSpend,
    this.perDay,
    this.leftToday,
    this.daysLeft = 0,
    this.basis = PlanBasis.none,
    this.confidence = const PlanConfidence(),
    this.wants,
    this.usesDailyLimit = false,
    this.overBy,
  });

  /// Null when [json] is not a plan with a figure (an older server sends no `plan` at all).
  static PlanSummary? tryParse(Object? json) {
    if (json is! Map || json['leftToSpend'] is! num) return null;
    final w = json['wants'];
    return PlanSummary(
      leftToSpend: _int(json['leftToSpend']),
      perDay: _intOrNull(json['perDay']),
      leftToday: _intOrNull(json['leftToday']),
      daysLeft: _int(json['daysLeft']),
      basis: PlanBasis.parse(json['basis']),
      confidence: PlanConfidence.fromJson(json['confidence']),
      wants: w is Map ? (target: _int(w['target']), spent: _int(w['spent'])) : null,
      usesDailyLimit: json['usesDailyLimit'] == true,
      overBy: _intOrNull(json['overBy']),
    );
  }

  /// Below zero when the month is over plan.
  final int leftToSpend;

  /// Null when the month is past or over plan.
  final int? perDay;
  final int? leftToday;

  /// Days left in the month, today included.
  final int daysLeft;
  final PlanBasis basis;
  final PlanConfidence confidence;

  /// The wants target and what is spent in wants, while the split is on.
  final ({int target, int spent})? wants;

  /// A daily limit is set in Settings: it wins, so Overview shows the limit's card and says so.
  final bool usesDailyLimit;

  /// "₹X more than planned": set by the server (positive) only when the month is over plan.
  final int? overBy;

  bool get over => (overBy ?? 0) > 0;

  /// What is spent today against the daily figure.
  int get spentToday => perDay == null || leftToday == null ? 0 : perDay! - leftToday!;
}

/// A recurring bill still due this month.
class PlanBill {
  const PlanBill({required this.payee, required this.amount, required this.date, this.categoryId, this.bucket});
  final String payee;
  final int amount;
  final String date;
  final String? categoryId;
  final Bucket? bucket;
}

/// One bucket of the split: its target, what is spent in it, how much of it is in budgets.
class BucketFigures {
  const BucketFigures({
    this.target = 0,
    this.spent = 0,
    this.inBudgets = 0,
    this.billsDue = 0,
    this.paceSpent,
    this.ahead,
    this.reached = false,
  });

  factory BucketFigures.fromJson(Object? json) {
    final m = _obj(json);
    return BucketFigures(
      target: _int(m['target']),
      // Savings send `saved`; needs and wants `spent`.
      spent: m['spent'] is num ? _int(m['spent']) : _int(m['saved']),
      inBudgets: _int(m['inBudgets']),
      billsDue: _int(m['billsDue']),
      paceSpent: _intOrNull(m['paceSpent']),
      ahead: _intOrNull(m['ahead']),
      reached: m['reached'] == true,
    );
  }

  final int target;
  final int spent;
  final int inBudgets;
  final int billsDue;

  /// Wants only: where spending would be by today at an even pace.
  final int? paceSpent;

  /// Wants only: how far past an even pace, set by the server only beyond 10% of the target.
  final int? ahead;

  /// Savings only: the target is reached (the server's word).
  final bool reached;

  /// The part of the target no budget covers (below zero when budgets add up to more than the target).
  int get notInBudget => target - inBudgets;
}

/// The split as the plan worked it out; null while the split is off.
class PlanSplit {
  const PlanSplit({
    required this.needsPercent,
    required this.wantsPercent,
    required this.savingsPercent,
    required this.needs,
    required this.wants,
    required this.savings,
  });

  static PlanSplit? tryParse(Object? json) {
    if (json is! Map) return null;
    final p = _obj(json['percent']);
    return PlanSplit(
      needsPercent: _int(p['needs']),
      wantsPercent: _int(p['wants']),
      savingsPercent: _int(p['savings']),
      needs: BucketFigures.fromJson(json['needs']),
      wants: BucketFigures.fromJson(json['wants']),
      savings: BucketFigures.fromJson(json['savings']),
    );
  }

  final int needsPercent;
  final int wantsPercent;
  final int savingsPercent;
  final BucketFigures needs;
  final BucketFigures wants;
  final BucketFigures savings;

  /// "50/30/20".
  String get label => '$needsPercent/$wantsPercent/$savingsPercent';

  int percentOf(Bucket b) => switch (b) {
    Bucket.need => needsPercent,
    Bucket.want => wantsPercent,
    Bucket.savings => savingsPercent,
  };

  BucketFigures of(Bucket b) => switch (b) {
    Bucket.need => needs,
    Bucket.want => wants,
    Bucket.savings => savings,
  };
}

/// A card's bill, for information only: card spends already counted when they were made.
class PlanCardDue {
  const PlanCardDue({required this.name, required this.owed, this.dueDate});
  final String name;
  final int owed;
  final String? dueDate;
}

/// `GET /api/plan?month=YYYY-MM`: the month's money plan and that month's budgets.
class MoneyPlan {
  const MoneyPlan({
    required this.month,
    required this.leftToSpend,
    this.today = '',
    this.daysLeft = 0,
    this.partialFrom,
    this.incomePlan = 0,
    this.basis = PlanBasis.none,
    this.cameIn = 0,
    this.average,
    this.savingsTarget = 0,
    this.saved = 0,
    this.savingsScheduled = 0,
    this.savingsSetAside = 0,
    this.spentNeeds = 0,
    this.spentWants = 0,
    this.spentSavings = 0,
    this.spentUnsorted = 0,
    this.spentToday = 0,
    this.billsTotal = 0,
    this.bills = const [],
    this.keptTotal = 0,
    this.kept = const [],
    this.overBy,
    this.perDay,
    this.leftToday,
    this.split,
    this.cards = const [],
    this.confidence = const PlanConfidence(),
    this.budgets = const [],
  });

  factory MoneyPlan.fromJson(Object? json) {
    if (json is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final m = json.cast<String, dynamic>();
    final month = m['month'];
    if (month is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final period = _obj(m['period']);
    final income = _obj(m['income']);
    final savings = _obj(m['savings']);
    final spent = _obj(m['spent']);
    final bills = _obj(m['bills']);
    final kept = _obj(m['keptForBudgets']);
    final cards = m['cards'];
    final budgets = _obj(m['budgets'])['budgets'];
    return MoneyPlan(
      month: month,
      leftToSpend: _intOrNull(m['leftToSpend']),
      today: (period['today'] as String?) ?? '',
      daysLeft: _int(period['daysLeft']),
      partialFrom: _str(period['partialFrom']),
      incomePlan: _int(income['plan']),
      basis: PlanBasis.parse(income['basis']),
      cameIn: _int(income['cameIn']),
      average: _intOrNull(income['average']),
      savingsTarget: _int(savings['target']),
      saved: _int(savings['saved']),
      savingsScheduled: _int(savings['scheduled']),
      savingsSetAside: _int(savings['setAside']),
      spentNeeds: _int(spent['needs']),
      spentWants: _int(spent['wants']),
      spentSavings: _int(spent['savings']),
      spentUnsorted: _int(spent['unsorted']),
      spentToday: _int(spent['today']),
      billsTotal: _int(bills['total']),
      bills: [
        if (bills['items'] case final List items)
          for (final b in items)
            if (b is Map && b['amount'] is num)
              PlanBill(
                payee: (b['payee'] as String?) ?? '',
                amount: _int(b['amount']),
                date: (b['date'] as String?) ?? '',
                categoryId: _str(b['categoryId']),
                bucket: Bucket.parse(b['bucket']),
              ),
      ],
      keptTotal: _int(kept['total']),
      kept: [
        if (kept['items'] case final List items)
          for (final k in items)
            if (k is Map && k['categoryId'] is String) (categoryId: k['categoryId'] as String, amount: _int(k['amount'])),
      ],
      overBy: _intOrNull(m['overBy']),
      perDay: _intOrNull(m['perDay']),
      leftToday: _intOrNull(m['leftToday']),
      split: PlanSplit.tryParse(m['split']),
      cards: [
        if (cards is List)
          for (final c in cards)
            if (c is Map && c['owed'] is num)
              PlanCardDue(name: (c['name'] as String?) ?? '', owed: _int(c['owed']), dueDate: _str(c['dueDate'])),
      ],
      confidence: PlanConfidence.fromJson(m['confidence']),
      budgets: [
        if (budgets is List)
          for (final b in budgets)
            if (b is Map) Budget.fromJson(b),
      ],
    );
  }

  /// YYYY-MM.
  final String month;

  /// Null when no figure can be made (no take-home pay, no income history and no budgets): the invitation.
  final int? leftToSpend;

  /// Today in the person's time zone (the period's last day for a past month).
  final String today;
  final int daysLeft;

  /// The first month counts from the first transaction: that day, else null.
  final String? partialFrom;

  final int incomePlan;
  final PlanBasis basis;

  /// Income that actually came in this month (shown, never used instead of the plan).
  final int cameIn;

  /// The last 3 full months' income averaged; null when there is not enough history.
  final int? average;

  final int savingsTarget;
  final int saved;
  final int savingsScheduled;
  final int savingsSetAside;
  final int spentNeeds;
  final int spentWants;
  final int spentSavings;
  final int spentUnsorted;
  final int spentToday;
  final int billsTotal;
  final List<PlanBill> bills;
  final int keptTotal;
  final List<({String categoryId, int amount})> kept;
  /// "₹X more than planned": set by the server only when the month is over plan.
  final int? overBy;
  final int? perDay;
  final int? leftToday;
  final PlanSplit? split;
  final List<PlanCardDue> cards;
  final PlanConfidence confidence;

  /// That month's budgets (the same rows as `GET /api/budgets`; names come from the categories).
  final List<Budget> budgets;

  /// Needs, wants and not sorted: what lowers Left to spend.
  int get spent => spentNeeds + spentWants + spentUnsorted;

  bool get hasFigure => leftToSpend != null;
  bool get over => (overBy ?? 0) > 0;

  /// What is left in this month's active budgets (the breakdown's first line when there is no income; the web's
  /// `leftInBudgets`).
  int get leftInBudgets => budgets.where((b) => b.active).fold(0, (s, b) => s + b.limit - b.spent);

  /// The Overview's summary of this plan (same figures).
  PlanSummary? get summary => leftToSpend == null
      ? null
      : PlanSummary(
          leftToSpend: leftToSpend!,
          perDay: perDay,
          leftToday: leftToday,
          daysLeft: daysLeft,
          basis: basis,
          confidence: confidence,
          wants: split == null ? null : (target: split!.wants.target, spent: split!.wants.spent),
          overBy: overBy,
        );
}

/// One category's bucket for the bulk write.
typedef BucketChange = ({String id, Bucket? bucket});

/// `GET /api/plan` and `PUT /api/categories/buckets`.
class PlanApi {
  const PlanApi(this._api);
  final ReviewApi _api;

  /// The plan for [year]-[month]. Throws [ApiException]; an older server answers a plain 404 ([isOldServer]).
  Future<MoneyPlan> get({required int year, required int month}) async =>
      MoneyPlan.fromJson(await _api.getJson('/api/plan?month=${budgetMonthKey(year, month)}'));

  /// Sets many categories' buckets in one write (the setup sheet's list; at most 200). [addDefaults] adds the
  /// plan's default categories the person lacks (`investments`, `emi`), each already in its bucket.
  Future<void> putBuckets(List<BucketChange> items, {List<String> addDefaults = const []}) async {
    await _api.request(
      'PUT',
      '/api/categories/buckets',
      body: {
        'items': [for (final i in items) {'id': i.id, 'bucket': i.bucket?.wire}],
        'addDefaults': addDefaults,
      },
    );
  }
}

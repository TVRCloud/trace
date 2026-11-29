import '../money.dart' show baseCurrencyCode;
import 'api_error.dart';
import 'review_api.dart';

/// "2025" -> "2025-26": the Indian financial year that starts in April of [fy].
String fyLabel(int fy) => '$fy-${((fy + 1) % 100).toString().padLeft(2, '0')}';

/// One category and what it adds up to. Minor units of the base currency.
class TaxCategoryTotal {
  const TaxCategoryTotal({required this.category, required this.total});
  final String category;
  final int total;
}

/// One month of the financial year. [month] is `YYYY-MM`; the server sends twelve, April first.
class TaxMonth {
  const TaxMonth({
    required this.month,
    required this.income,
    required this.expense,
    required this.deductible,
  });
  final String month;
  final int income;
  final int expense;
  final int deductible;

  int get year => int.parse(month.substring(0, 4));
  int get number => int.parse(month.substring(5, 7));
}

/// The answer of `GET /api/integrations/tax?fy=`: the financial year in numbers. Amounts are minor units of the
/// base currency (paise for rupees); [count] is a row count.
class TaxSummary {
  const TaxSummary({
    required this.fy,
    required this.label,
    required this.start,
    required this.currency,
    required this.exponent,
    required this.income,
    required this.expense,
    required this.saved,
    required this.count,
    required this.deductible,
    required this.deductibleByCategory,
    required this.incomeByCategory,
    required this.expenseByCategory,
    required this.deductibleCategories,
    required this.byMonth,
    required this.availableYears,
  });

  final int fy;

  /// "2025-26".
  final String label;

  /// The instant the year starts: 1 April 00:00 in the person's time zone. Null when the server did not send it.
  final DateTime? start;
  final String currency;
  final int exponent;
  final int income;

  /// Net of refunds.
  final int expense;

  /// Income minus expense; below zero when more went out than came in.
  final int saved;
  final int count;
  final int deductible;
  final List<TaxCategoryTotal> deductibleByCategory;
  final List<TaxCategoryTotal> incomeByCategory;
  final List<TaxCategoryTotal> expenseByCategory;

  /// The names on the person's deductible list (lower case).
  final List<String> deductibleCategories;

  /// Twelve months, April first.
  final List<TaxMonth> byMonth;

  /// Newest first. May list a year that has no rows.
  final List<int> availableYears;

  /// Nothing was counted in this year.
  bool get isEmpty => count == 0 && income == 0 && expense == 0;

  /// The wall clock in the person's time zone at [instant], as a plain date and time: the year starts at local
  /// midnight on 1 April, so the gap between that and [start] is the zone's offset. A zone with daylight saving can be
  /// an hour off in the other half of the year, which only matters in the hour around a month's first midnight. With
  /// no [start] the phone's own zone is used.
  DateTime wallNow(DateTime instant) {
    final s = start;
    final offset = s == null ? instant.timeZoneOffset : DateTime.utc(fy, 4, 1).difference(s);
    return instant.toUtc().add(offset);
  }

  /// What share of the spending is deductible, 0 to 1.
  double get deductibleShare => expense <= 0 ? 0 : (deductible / expense).clamp(0.0, 1.0);

  factory TaxSummary.fromJson(Map<String, dynamic> j) {
    final fy = j['fy'];
    final income = j['income'];
    final expense = j['expense'];
    final saved = j['saved'];
    if (fy is! num || income is! num || expense is! num || saved is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final deductible = j['deductible'];
    final months = j['byMonth'];
    final years = j['availableYears'];
    final cats = j['deductibleCategories'];
    final label = j['label'];
    final exponent = j['exponent'];
    final currency = j['currency'];
    // Amounts here are shown as hundredths of the base currency; a base with another number of decimals cannot be
    // the base yet, so an answer in one is refused rather than shown 10 or 100 times off.
    if (exponent is num && exponent.toInt() != 2) {
      throw const ApiException(code: 'UNSUPPORTED_BASE_CURRENCY', message: '');
    }
    final start = j['start'];
    return TaxSummary(
      fy: fy.toInt(),
      label: label is String && label.isNotEmpty ? label : fyLabel(fy.toInt()),
      start: start is String ? DateTime.tryParse(start)?.toUtc() : null,
      currency: currency is String && currency.isNotEmpty ? currency : baseCurrencyCode,
      exponent: exponent is num ? exponent.toInt() : 2,
      income: income.toInt(),
      expense: expense.toInt(),
      saved: saved.toInt(),
      count: j['count'] is num ? (j['count'] as num).toInt() : 0,
      deductible: deductible is Map && deductible['total'] is num ? (deductible['total'] as num).toInt() : 0,
      deductibleByCategory: deductible is Map ? _totals(deductible['byCategory']) : const [],
      incomeByCategory: _totals(j['incomeByCategory']),
      expenseByCategory: _totals(j['expenseByCategory']),
      deductibleCategories: [
        if (cats is List)
          for (final c in cats)
            if (c is String) c,
      ],
      byMonth: [
        if (months is List)
          for (final m in months)
            if (m is Map) _month(m.cast<String, dynamic>()),
      ],
      availableYears: [
        if (years is List)
          for (final y in years)
            if (y is num) y.toInt(),
      ],
    );
  }

  static List<TaxCategoryTotal> _totals(Object? v) => [
    if (v is List)
      for (final e in v)
        if (e is Map && e['category'] is String && e['total'] is num)
          TaxCategoryTotal(category: e['category'] as String, total: (e['total'] as num).toInt()),
  ];

  static TaxMonth _month(Map<String, dynamic> j) {
    final month = j['month'];
    final income = j['income'];
    final expense = j['expense'];
    final deductible = j['deductible'];
    if (month is! String ||
        !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(month) ||
        income is! num ||
        expense is! num ||
        deductible is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return TaxMonth(month: month, income: income.toInt(), expense: expense.toInt(), deductible: deductible.toInt());
  }
}

/// A downloaded summary file: the CSV text, with the file name the app gives it.
class TaxExportFile {
  const TaxExportFile({required this.csv, required this.fileName});
  final String csv;
  final String fileName;
}

/// True when the server has no such route (an older server): a plain 404 without the API's own envelope code.
bool taxUnsupported(Object error) => error is ApiException && error.status == 404 && error.code != 'NOT_FOUND';

/// Words for a failed tax call, fixed copy only (nothing from the server's text).
String taxErrorMessage(Object error) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  if (taxUnsupported(error)) return 'This server is too old for this. Update the server first.';
  if (error.code == 'UNSUPPORTED_BASE_CURRENCY') return "The tax year can't show amounts in this currency yet.";
  if (error.status == 404) return 'That transaction is no longer there, or it is not an expense.';
  if (error.status == 400 && error.code == 'VALIDATION_ERROR') {
    return 'You can mark up to 50 categories as deductible. Turn one off first.';
  }
  return error.plainMessage;
}

/// The tax year over `/api/integrations/tax*`. An older server answers 404, which callers show as "update the server"
/// (see [taxUnsupported]). Writes carry the idempotency key made for the person's action.
class TaxApi {
  const TaxApi(this._api);
  final ReviewApi _api;

  static const _path = '/api/integrations/tax';

  /// The financial year starting in April of [fy]; this one when null.
  Future<TaxSummary> summary({int? fy}) async {
    final data = await _api.call('GET', fy == null ? _path : '$_path?fy=$fy');
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return TaxSummary.fromJson(data.cast<String, dynamic>());
  }

  /// The same figures as CSV. The file name follows the year.
  Future<TaxExportFile> export({required int fy}) async {
    final res = await _api.getText('$_path/export?fy=$fy');
    return TaxExportFile(csv: res.body, fileName: 'tax-summary-${fyLabel(fy)}.csv');
  }

  /// Turns categories on or off by what moved (never replaces the whole list, so two changes cannot overwrite each
  /// other). Answers the list as it now stands.
  Future<List<String>> changeCategories({
    List<String> add = const [],
    List<String> remove = const [],
    required String idempotencyKey,
  }) async {
    final data = await _api.request(
      'PATCH',
      '$_path/settings',
      body: {if (add.isNotEmpty) 'add': add, if (remove.isNotEmpty) 'remove': remove},
      idempotencyKey: idempotencyKey,
    );
    return _names(data);
  }

  /// `true` or `false` overrides the category rule for one expense; `null` goes back to the rule.
  Future<bool?> setDeductible(String transactionId, {required bool? deductible, required String idempotencyKey}) async {
    final data = await _api.request(
      'PATCH',
      '$_path/transactions/$transactionId',
      body: {'deductible': deductible},
      idempotencyKey: idempotencyKey,
    );
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final d = data['deductible'];
    return d is bool ? d : null;
  }

  static List<String> _names(Object? data) {
    final v = data is Map ? data['deductibleCategories'] : null;
    if (v is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [
      for (final c in v)
        if (c is String) c,
    ];
  }
}

import '../money.dart' show currencyExponent;
import 'api_error.dart';
import 'review_api.dart';

/// One currency the server accepts: ISO code, English name and how many
/// digits follow the point (0 for yen, 3 for dinar, 2 for most).
class CurrencyOption {
  const CurrencyOption({required this.code, required this.name, required this.exponent, this.baseFlag});
  final String code;
  final String name;
  final int exponent;

  /// What the server said about being the base currency (null on an older server).
  final bool? baseFlag;

  /// Whether this currency can be the base one. Plain amounts are kept in
  /// hundredths of the base currency, so only two-digit currencies work; the
  /// server says so with `supportedAsBase` and an older one does not, so the
  /// digits decide then.
  bool get supportedAsBase => baseFlag ?? exponent == 2;
}

/// `GET /api/integrations/currencies`: the base currency, whether it can still
/// be changed, the currencies on offer and today's rates.
///
/// [rates] is base units per one unit of each currency (`{'USD': 83.33}` on an
/// INR base). It is empty, with a null [rateDate], when the rate provider is
/// down and the server has nothing cached: not an error, the add form then asks
/// for a rate by hand. [stale] means the cached table is over a day old.
class CurrencyTable {
  const CurrencyTable({
    required this.base,
    required this.canChangeBase,
    required this.currencies,
    required this.rates,
    this.rateDate,
    this.stale = false,
  });

  final String base;
  final bool canChangeBase;
  final List<CurrencyOption> currencies;
  final Map<String, double> rates;
  final DateTime? rateDate;
  final bool stale;

  CurrencyOption? option(String code) {
    final upper = code.toUpperCase();
    for (final c in currencies) {
      if (c.code == upper) return c;
    }
    return null;
  }

  /// Base units per one unit of [code], or null when the server has no rate.
  double? rateOf(String code) => rates[code.toUpperCase()];

  bool get hasRates => rates.isNotEmpty;

  /// The base currency's own entry, when the server listed it.
  CurrencyOption? get baseOption => option(base);

  /// False when the base currency is one that plain amounts cannot be kept in
  /// (yen, dinar...): the app then adds nothing in it rather than mis-scale it.
  bool get baseSupported => baseOption?.supportedAsBase ?? currencyExponent(base) == 2;

  /// The currencies that may be chosen as the base one.
  List<CurrencyOption> get baseChoices => [for (final c in currencies) if (c.supportedAsBase) c];

  /// The same table with only [currencies], for a picker of a subset.
  CurrencyTable withCurrencies(List<CurrencyOption> currencies) => CurrencyTable(
    base: base,
    canChangeBase: canChangeBase,
    currencies: currencies,
    rates: rates,
    rateDate: rateDate,
    stale: stale,
  );

  factory CurrencyTable.fromJson(Object? json) {
    if (json is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final base = json['base'];
    if (base is! String || base.isEmpty) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final list = json['currencies'];
    final rates = json['rates'];
    final date = json['rateDate'];
    return CurrencyTable(
      base: base.toUpperCase(),
      canChangeBase: json['canChangeBase'] == true,
      currencies: [
        if (list is List)
          for (final c in list)
            if (c is Map && c['code'] is String)
              CurrencyOption(
                code: (c['code'] as String).toUpperCase(),
                name: c['name']?.toString() ?? c['code'] as String,
                exponent: c['exponent'] is num ? (c['exponent'] as num).toInt() : 2,
                baseFlag: c['supportedAsBase'] is bool ? c['supportedAsBase'] as bool : null,
              ),
      ],
      rates: {
        if (rates is Map)
          for (final e in rates.entries)
            if (e.key is String && e.value is num && (e.value as num) > 0 && (e.value as num).isFinite)
              (e.key as String).toUpperCase(): (e.value as num).toDouble(),
      },
      rateDate: date is String ? DateTime.tryParse(date) : null,
      stale: json['stale'] == true,
    );
  }
}

/// Currencies over `/api/integrations/currencies`. A server without the route
/// answers 404: callers treat that as "one currency only" (see
/// `isOldServer` in `budgets_api.dart`).
class CurrenciesApi {
  const CurrenciesApi(this._api);
  final ReviewApi _api;

  Future<CurrencyTable> get() async => CurrencyTable.fromJson(await _api.getJson('/api/integrations/currencies'));

  /// Sets the base currency. The server refuses once any money is stored (every
  /// amount is kept in the base), so this is for a fresh account only.
  Future<void> setBase(String code, {String? idempotencyKey}) async {
    await _api.write(
      'PATCH',
      '/api/integrations/currencies',
      body: {'base': code.toUpperCase()},
      idempotencyKey: idempotencyKey,
    );
  }
}

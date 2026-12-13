import 'api_error.dart';
import 'models.dart';
import 'review_api.dart';

/// The currencies Trace can count in (`CURRENCIES`), with their names.
const currencyNames = <String, String>{
  'INR': 'Indian rupee',
  'USD': 'US dollar',
  'EUR': 'Euro',
  'GBP': 'British pound',
  'JPY': 'Japanese yen',
  'CAD': 'Canadian dollar',
  'AUD': 'Australian dollar',
};

/// Settings calls (`/api/settings`): base currency, time zone, week start.
class SettingsApi {
  SettingsApi(this._api);
  final ReviewApi _api;

  Future<Settings> get() async =>
      _one(await _api.request('GET', '/api/settings'));

  /// PATCH with only what changed (baseCurrency, timezone, weekStartsOn, limits, plan). Changing the currency once
  /// money is in the app answers 409. [baseUpdatedAt]: the settings' `updatedAt` when they were read (ADR 0032): a
  /// 409 `CONFLICT` with `current` when they changed on another device since.
  Future<Settings> update(Map<String, Object?> changes, {int? baseUpdatedAt}) async => _one(
    await _api.request('PATCH', '/api/settings', body: changes, headers: ReviewApi.baseHeaders(baseUpdatedAt)),
  );

  Settings _one(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return Settings.fromJson(Map<String, dynamic>.from(data));
  }
}

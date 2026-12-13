import 'api_error.dart';
import 'models.dart';
import 'plan_api.dart' show Bucket;
import 'review_api.dart';
import 'uuid.dart';

/// The icon keys a category can use (Trace `CATEGORY_ICONS`); `category_style.dart` draws them.
const categoryIconKeys = [
  'utensils',
  'basket',
  'bag',
  'car',
  'fuel',
  'plane',
  'film',
  'repeat',
  'receipt',
  'zap',
  'home',
  'heart',
  'school',
  'gift',
  'shirt',
  'phone',
  'paw',
  'dumbbell',
  'coffee',
  'baby',
  'briefcase',
  'arrow-down',
  'tag',
  // ADR 0036's Investments and EMI defaults.
  'piggy-bank',
  'landmark', //
];

const categoryNameMax = 40;

/// Categories calls (`/api/categories`): list (archived included), add, and change (rename, icon, colour,
/// archive, restore). There is no delete: transactions keep pointing at a category.
class CategoriesApi {
  CategoriesApi(this._api);
  final ReviewApi _api;

  /// GET /api/categories: every category, archived ones included.
  Future<List<Category>> list() async {
    final m = _api.asMap(await _api.request('GET', '/api/categories'));
    final list = m['categories'];
    if (list is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [
      for (final c in list)
        if (c is Map) Category.fromJson(Map<String, dynamic>.from(c)),
    ];
  }

  /// POST /api/categories. [kind] is expense or income.
  Future<Category> create({
    required String kind,
    required String name,
    String icon = 'tag',
    String color = 'graphite',
    Bucket? bucket,
    String? id,
  }) async {
    final data = await _api.request(
      'POST',
      '/api/categories',
      body: {
        'id': id ?? newUuidV7(),
        'kind': kind,
        'name': name.trim(),
        'icon': icon,
        'color': color,
        // ADR 0036: only sent when picked, so an older server never sees the key.
        if (bucket != null) 'bucket': bucket.wire,
      },
    );
    return _one(data);
  }

  /// PATCH /api/categories/{id} with only what changed (name, icon, color, archived). [baseUpdatedAt]: the
  /// category's `updatedAt` when the edit was opened (409 `CONFLICT` with `current` when it changed elsewhere).
  Future<Category> update(String id, Map<String, Object?> changes, {int? baseUpdatedAt}) async => _one(
    await _api.request('PATCH', '/api/categories/$id', body: changes, headers: ReviewApi.baseHeaders(baseUpdatedAt)),
  );

  Category _one(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return Category.fromJson(Map<String, dynamic>.from(data));
  }
}

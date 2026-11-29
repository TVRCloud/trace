import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/categories_api.dart';
import 'api/models.dart';
import 'providers.dart';

final categoriesApiProvider = Provider<CategoriesApi>(
  (ref) => CategoriesApi(ref.watch(reviewApiProvider)),
);

/// Every category, archived ones included (rows keep pointing at an archived one, so names must resolve).
/// Pickers use [pickableCategories]. Kept for the session; writes invalidate it.
final categoriesProvider = FutureProvider<List<Category>>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(categoriesApiProvider).list();
});

/// Live categories of one kind in the person's order, for pickers.
List<Category> pickableCategories(Iterable<Category> all, String kind) =>
    all.where((c) => c.kind == kind && !c.isArchived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

/// The category with [id] among [all], or null (none, or not loaded yet).
Category? categoryById(Iterable<Category> all, String? id) {
  if (id == null) return null;
  for (final c in all) {
    if (c.id == id) return c;
  }
  return null;
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_error.dart';
import 'api/categories_api.dart';
import 'api/models.dart';
import 'home.dart';
import 'providers.dart';

final categoriesApiProvider = Provider<CategoriesApi>(
  (ref) => CategoriesApi(ref.watch(reviewApiProvider)),
);

/// Every category, archived ones included (rows keep pointing at an archived one, so names must resolve).
/// Pickers use [pickableCategories]. Kept for the session; writes invalidate it.
///
/// Each answer is also saved (encrypted, with the Home copy) so a cold start without a connection still names every
/// row: a network failure answers the saved list when there is one.
final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(sessionProvider);
  final cache = ref.watch(homeCacheProvider);
  final seen = ref.watch(_categoriesSeenProvider);
  try {
    final list = await ref.watch(categoriesApiProvider).list();
    seen.last = list;
    // A sign-out or sign-in while this was in flight rebuilt the provider: the answer belongs to no one now.
    if (ref.mounted) {
      unawaited(cache.writeSection(categoriesSection, {'categories': [for (final c in list) c.toJson()]}).catchError((_) {}));
    }
    return list;
  } on ApiException catch (e) {
    final saved = savedCategories(cache);
    // Offline: the last list this session read, else the copy saved with Home; an error only when there is none.
    if (e.isNetwork) {
      final copy = seen.last ?? saved;
      if (copy != null) return copy;
    }
    rethrow;
  }
});

class _CategoriesSeen {
  List<Category>? last;
}

/// The last list the server answered in this session (a new session starts empty).
final _categoriesSeenProvider = Provider<_CategoriesSeen>((ref) {
  ref.watch(sessionProvider);
  return _CategoriesSeen();
});

/// The categories saved by the last answer, or null.
List<Category>? savedCategories(HomeCache cache) {
  final raw = cache.readSection(categoriesSection);
  final list = raw is Map ? raw['categories'] : null;
  if (list is! List) return null;
  try {
    return [for (final c in list) Category.fromJson(Map<String, dynamic>.from(c as Map))];
  } on Object {
    return null;
  }
}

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

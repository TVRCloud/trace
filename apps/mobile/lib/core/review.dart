import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/models.dart';
import 'api/review_models.dart';
import 'categories.dart';
import 'providers.dart';

/// What waits in Review, for the tab badge and the cards on Overview and Transactions. Cheap (two counts), so it
/// is read on its own rather than from the full inbox.
final reviewCountsProvider = FutureProvider<InboxCounts>((ref) => ref.watch(reviewApiProvider).reviewCounts());

/// "Food" for a category id; empty when the id is unknown or there is none.
String categoryNameOf(List<Category> categories, String? id) => categoryById(categories, id)?.name ?? '';

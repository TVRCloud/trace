import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Icon and colour for a transaction category, so a list scans by shape
/// and hue before the eye reads a word. Unknown categories fall back to a
/// neutral tile.
class CategoryStyle {
  const CategoryStyle(this.icon, this.color);
  final IconData icon;
  final Color color;
}

const _fallback = CategoryStyle(Icons.receipt_long_rounded, RowColors.graphite);

const _styles = <String, CategoryStyle>{
  'food': CategoryStyle(Icons.restaurant_rounded, RowColors.amber),
  'dining': CategoryStyle(Icons.restaurant_rounded, RowColors.amber),
  'groceries': CategoryStyle(Icons.shopping_basket_rounded, RowColors.green),
  'shopping': CategoryStyle(Icons.shopping_bag_rounded, RowColors.purple),
  'transport': CategoryStyle(Icons.directions_car_rounded, RowColors.blue),
  'fuel': CategoryStyle(Icons.local_gas_station_rounded, RowColors.blue),
  'travel': CategoryStyle(Icons.flight_rounded, RowColors.teal),
  'entertainment': CategoryStyle(Icons.movie_rounded, RowColors.pink),
  'subscriptions': CategoryStyle(Icons.autorenew_rounded, RowColors.pink),
  'bills': CategoryStyle(Icons.receipt_rounded, RowColors.yellow),
  'utilities': CategoryStyle(Icons.bolt_rounded, RowColors.yellow),
  'rent': CategoryStyle(Icons.home_rounded, RowColors.indigo),
  'health': CategoryStyle(Icons.favorite_rounded, RowColors.red),
  'education': CategoryStyle(Icons.school_rounded, RowColors.indigo),
  'salary': CategoryStyle(Icons.arrow_downward_rounded, RowColors.green),
  'income': CategoryStyle(Icons.arrow_downward_rounded, RowColors.green),
  'transfer': CategoryStyle(Icons.swap_horiz_rounded, RowColors.graphite),
};

CategoryStyle categoryStyle(String category) => _styles[category.trim().toLowerCase()] ?? _fallback;

/// "food" -> "Food", "personal_care" -> "Personal care".
String categoryLabel(String category) {
  final c = category.trim().replaceAll('_', ' ');
  return c.isEmpty ? 'Other' : c[0].toUpperCase() + c.substring(1);
}

/// The category names that have their own look; Munshi matches spoken words
/// against these.
Iterable<String> get knownCategories => _styles.keys.where((k) => k != 'transfer');

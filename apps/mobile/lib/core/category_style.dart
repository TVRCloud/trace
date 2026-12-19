import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'api/models.dart';

/// Icon and colour for a transaction category, so a list scans by shape
/// and hue before the eye reads a word. Unknown categories fall back to a
/// neutral tile.
class CategoryStyle {
  const CategoryStyle(this.icon, this.color);
  final IconData icon;
  final Color color;
}

const _fallback = CategoryStyle(LucideIcons.receiptText, RowColors.graphite);

const _styles = <String, CategoryStyle>{
  'food': CategoryStyle(LucideIcons.utensilsCrossed, RowColors.amber),
  'dining': CategoryStyle(LucideIcons.utensilsCrossed, RowColors.amber),
  'groceries': CategoryStyle(LucideIcons.shoppingBasket, RowColors.green),
  'shopping': CategoryStyle(LucideIcons.shoppingBag, RowColors.purple),
  'transport': CategoryStyle(LucideIcons.car, RowColors.blue),
  'fuel': CategoryStyle(LucideIcons.fuel, RowColors.blue),
  'travel': CategoryStyle(LucideIcons.plane, RowColors.teal),
  'entertainment': CategoryStyle(LucideIcons.clapperboard, RowColors.pink),
  'subscriptions': CategoryStyle(LucideIcons.repeat, RowColors.pink),
  'bills': CategoryStyle(LucideIcons.receipt, RowColors.yellow),
  'utilities': CategoryStyle(LucideIcons.zap, RowColors.yellow),
  'rent': CategoryStyle(LucideIcons.house, RowColors.indigo),
  'health': CategoryStyle(LucideIcons.heartPulse, RowColors.red),
  'education': CategoryStyle(LucideIcons.graduationCap, RowColors.indigo),
  'salary': CategoryStyle(LucideIcons.arrowDownLeft, RowColors.green),
  'income': CategoryStyle(LucideIcons.arrowDownLeft, RowColors.green),
  'transfer': CategoryStyle(LucideIcons.arrowLeftRight, RowColors.graphite),
};

CategoryStyle categoryStyle(String category) =>
    _styles[category.trim().toLowerCase()] ?? _fallback;

/// "food" -> "Food", "personal_care" -> "Personal care".
String categoryLabel(String category) {
  final c = category.trim().replaceAll('_', ' ');
  return c.isEmpty ? 'Other' : c[0].toUpperCase() + c.substring(1);
}

/// The colour a colour key (Trace `ACCOUNT_COLORS`) is drawn in; an unknown key is graphite.
Color rowColorOf(String? key) => switch (key) {
  'blue' => RowColors.blue,
  'green' => RowColors.green,
  'indigo' => RowColors.indigo,
  'teal' => RowColors.teal,
  'amber' => RowColors.amber,
  'red' => RowColors.red,
  'purple' => RowColors.purple,
  'pink' => RowColors.pink,
  'yellow' => RowColors.yellow,
  _ => RowColors.graphite,
};

/// The glyph a category icon key (Trace `CATEGORY_ICONS`) is drawn as.
IconData categoryIconOf(String? key) => switch (key) {
  'utensils' => LucideIcons.utensilsCrossed,
  'basket' => LucideIcons.shoppingBasket,
  'bag' => LucideIcons.shoppingBag,
  'car' => LucideIcons.car,
  'fuel' => LucideIcons.fuel,
  'plane' => LucideIcons.plane,
  'film' => LucideIcons.clapperboard,
  'repeat' => LucideIcons.repeat,
  'receipt' => LucideIcons.receipt,
  'zap' => LucideIcons.zap,
  'home' => LucideIcons.house,
  'heart' => LucideIcons.heartPulse,
  'school' => LucideIcons.graduationCap,
  'gift' => LucideIcons.gift,
  'shirt' => LucideIcons.shirt,
  'phone' => LucideIcons.smartphone,
  'paw' => LucideIcons.pawPrint,
  'dumbbell' => LucideIcons.dumbbell,
  'coffee' => LucideIcons.coffee,
  'baby' => LucideIcons.baby,
  'briefcase' => LucideIcons.briefcaseBusiness,
  'arrow-down' => LucideIcons.arrowDownLeft,
  // ADR 0036's Investments and EMI defaults.
  'piggy-bank' => LucideIcons.piggyBank,
  'landmark' => LucideIcons.landmark,
  _ => LucideIcons.tag,
};

/// Icon and colour of a stored category; null (a transfer, or the list not loaded) is the neutral tile.
CategoryStyle categoryStyleOf(Category? c) => c == null
    ? _fallback
    : CategoryStyle(categoryIconOf(c.icon), rowColorOf(c.color));

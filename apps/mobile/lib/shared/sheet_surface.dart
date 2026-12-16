import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Set by `showAppSheet` around a sheet's content. A grouped card (`GroupedSection`, the receipt group) reads it: in
/// light the sheet is white like the card, so on a sheet the group takes `card2` and keeps an edge. Dark is unchanged
/// (a card there is a step above the sheet and has its hairline).
class SheetSurfaceScope extends InheritedWidget {
  const SheetSurfaceScope({super.key, required super.child});

  /// True inside a sheet.
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SheetSurfaceScope>() != null;

  /// The colour for a group of rows: `card2` on a sheet in light, otherwise null (the theme's card colour).
  static Color? groupColor(BuildContext context) =>
      of(context) && context.brightness == Brightness.light ? context.colors.card2 : null;

  @override
  bool updateShouldNotify(SheetSurfaceScope old) => false;
}

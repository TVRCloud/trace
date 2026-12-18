import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// Set by `showAppSheet` around a sheet's content. A grouped card (`GroupedSection`, the receipt group) reads it: the
/// sheet is the same tone as `card` in both themes (white in light, #1C1C1F in dark), so on a sheet the group takes
/// `card2` in both and, in dark, the `line` hairline (audit H17: groups were 1.05:1 against the sheet).
class SheetSurfaceScope extends InheritedWidget {
  const SheetSurfaceScope({super.key, required super.child});

  /// True inside a sheet.
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SheetSurfaceScope>() != null;

  /// The colour for a group of rows: `card2` on a sheet (light and dark), otherwise null (the theme's card colour).
  static Color? groupColor(BuildContext context) => of(context) ? context.colors.card2 : null;

  /// The edge for a group of rows: in dark on a sheet the `line` hairline (the card theme's `line2` is 1.05:1 there),
  /// otherwise null (the theme's card shape).
  static ShapeBorder? groupShape(BuildContext context) => of(context) && context.brightness == Brightness.dark
      ? RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: context.colors.line, width: 0.8),
        )
      : null;

  @override
  bool updateShouldNotify(SheetSurfaceScope old) => false;
}

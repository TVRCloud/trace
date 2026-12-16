import 'package:flutter/widgets.dart';

/// A glyph, token or disc size that grows with the user's text size (HIG and Material: meaningful icons scale with
/// type) up to [max] times [base], so it never swallows the row. At 100% text it is exactly [base].
double scaledIconSize(BuildContext context, double base, {double max = 1.6}) {
  final scaled = MediaQuery.textScalerOf(context).scale(base);
  return scaled.clamp(base, base * max).toDouble();
}

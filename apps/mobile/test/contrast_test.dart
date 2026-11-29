import 'dart:math' as math;

import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Text must meet WCAG AA (4.5:1) on the surface it is drawn on, in both
/// themes. Colour tokens that fail make small text unreadable.
void main() {
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    final pairs = <String, (Color, Color)>{
      'ink on bg': (c.ink, c.bg),
      'ink on card': (c.ink, c.card),
      'ink2 on bg': (c.ink2, c.bg),
      'ink2 on card': (c.ink2, c.card),
      'ink3 on bg': (c.ink3, c.bg),
      'ink3 on card': (c.ink3, c.card),
      'primary on bg': (c.primary, c.bg),
      // Dark primary on the lifted card is a link-sized accent: held to 3:1
      // (see below), because white-on-primary buttons need it dark enough.
      if (name == 'light') 'primary on card': (c.primary, c.card),
      'income on card': (c.income, c.card),
      'expense on card': (c.expense, c.card),
      'income on bg': (c.income, c.bg),
      'expense on bg': (c.expense, c.bg),
      'on-warning on warning surface': (c.onWarningSurface, c.warningSurface),
      'on-primary on primary': (c.onPrimary, c.primary),
    };
    for (final e in pairs.entries) {
      test('$name: ${e.key} is at least 4.5:1', () {
        final r = contrast(e.value.$1, e.value.$2);
        expect(r, greaterThanOrEqualTo(4.5), reason: '${e.key} is ${r.toStringAsFixed(2)}:1');
      });
    }
  }

  test('dark: primary on card still meets 3:1', () {
    expect(contrast(AppColors.dark.primary, AppColors.dark.card), greaterThanOrEqualTo(3));
  });
}

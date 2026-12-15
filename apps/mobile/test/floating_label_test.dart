import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/theme/app_theme.dart';

void main() {
  for (final b in Brightness.values) {
    test('floating label renders at 12 sp or more (${b.name})', () {
      final theme = buildTheme(b);
      final deco = theme.inputDecorationTheme;
      // InputDecorator draws the floating label scaled by 0.75.
      expect(deco.floatingLabelStyle!.fontSize! * 0.75, greaterThanOrEqualTo(12));
      expect(deco.labelStyle!.fontSize, deco.floatingLabelStyle!.fontSize);
    });
  }
}

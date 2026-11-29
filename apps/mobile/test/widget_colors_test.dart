import 'dart:io';
import 'dart:math' as math;

import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// The widget's colours live in Android resources, which cannot read `lib/theme/tokens.dart`. This keeps them in
/// step: a token that changes without its resource (or the other way round) fails here.
Map<String, int> _read(String path) {
  final xml = File(path).readAsStringSync();
  final out = <String, int>{};
  for (final m in RegExp(r'<color name="(widget_\w+)">#([0-9A-Fa-f]{6})</color>').allMatches(xml)) {
    out[m.group(1)!] = int.parse(m.group(2)!, radix: 16);
  }
  return out;
}

int _rgb(Color c) => c.toARGB32() & 0xFFFFFF;

void main() {
  const base = 'android/app/src/main/res';
  final light = _read('$base/values/widget_colors.xml');
  final dark = _read('$base/values-night/widget_colors.xml');

  Map<String, int> expected(AppColors c) => {
    'widget_bg': _rgb(c.card),
    'widget_line': _rgb(c.line2),
    'widget_track': _rgb(c.card2),
    'widget_ink': _rgb(c.ink),
    'widget_ink2': _rgb(c.ink2),
    'widget_ok': _rgb(c.income),
    'widget_warn': _rgb(c.amber),
    'widget_over': _rgb(c.expense),
    'widget_accent': _rgb(c.primary),
    'widget_on_accent': _rgb(c.onPrimary),
  };

  test('light widget colours are the light tokens', () {
    expect(light, expected(AppColors.light));
  });

  test('night widget colours are the dark tokens', () {
    expect(dark, expected(AppColors.dark));
  });

  test('every widget colour is defined for day and night', () {
    expect(dark.keys.toSet(), light.keys.toSet());
  });

  test('text on the widget keeps 4.5:1 against its background, day and night', () {
    double lum(int rgb) {
      double ch(int v) {
        final s = v / 255;
        return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
      }

      return 0.2126 * ch((rgb >> 16) & 255) + 0.7152 * ch((rgb >> 8) & 255) + 0.0722 * ch(rgb & 255);
    }

    double ratio(int a, int b) {
      final x = lum(a), y = lum(b);
      return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
    }

    for (final set in [light, dark]) {
      expect(ratio(set['widget_ink']!, set['widget_bg']!), greaterThanOrEqualTo(4.5));
      expect(ratio(set['widget_ink2']!, set['widget_bg']!), greaterThanOrEqualTo(4.5));
      expect(ratio(set['widget_on_accent']!, set['widget_accent']!), greaterThanOrEqualTo(4.5));
    }
  });
}

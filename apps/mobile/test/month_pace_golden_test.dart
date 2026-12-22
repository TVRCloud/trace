import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/month_pace.dart';
import 'package:trace_money/features/home/home_hero.dart';

/// The month's pace must keep reading the same way: `packages/shared/src/month-pace-golden.json` lists months and the
/// track, state and words `monthPace` gives (the web's copy went with its Home redesign).
void main() {
  final golden = jsonDecode(File('../../packages/shared/src/month-pace-golden.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = golden['cases'] as List;

  test('the golden file has cases', () => expect(cases.length, greaterThan(5)));

  for (final c in cases.cast<Map<String, dynamic>>()) {
    test(c['name'] as String, () {
      final pace = monthPace(period: periodOf(c['today'] as String), monthSpent: c['spent'] as int, leftToSpend: c['left'] as int);
      expect(pace.spentFraction * 100, closeTo((c['spentPct'] as num).toDouble(), 0.001));
      expect(pace.todayFraction * 100, closeTo((c['tickPct'] as num).toDouble(), 0.001));
      expect(pace.state.name, c['state']);
      expect(pace.rupees, c['rupees']);
      expect(HomeHeroText.paceSpoken(pace, hidden: true), c['words']);
    });
  }
}

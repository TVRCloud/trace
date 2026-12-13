import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/account_colour.dart';

/// The web and the app must pick the same colour for a new account: `packages/shared/src/account-colour-golden.json`
/// lists accounts and the colour the web's `autoAccountColor` gives.
void main() {
  final golden = jsonDecode(File('../../packages/shared/src/account-colour-golden.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = golden['cases'] as List;

  test('the golden file has cases', () => expect(cases.length, greaterThan(5)));

  for (final c in cases.cast<Map<String, dynamic>>()) {
    test(c['name'] as String, () {
      final accounts = [
        for (final a in (c['accounts'] as List).cast<Map<String, dynamic>>())
          (type: a['type'] as String, color: a['color'] as String?, archived: a['archived'] as bool),
      ];
      expect(autoAccountColour(accounts), c['expected']);
    });
  }
}

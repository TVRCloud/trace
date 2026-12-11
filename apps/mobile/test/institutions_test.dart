import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/institutions.dart';

/// The Dart list must match `packages/shared/src/institutions.ts` (ids, names, short names, hints, order), so the
/// app and the web name and guess banks the same way. Reads the TS source, so the two cannot drift.
void main() {
  final ts = File('../../packages/shared/src/institutions.ts').readAsStringSync();
  final row = RegExp(r'\{\s*id:\s*"([^"]+)",\s*name:\s*"([^"]+)",\s*short:\s*"([^"]+)",\s*hints:\s*\[([^\]]*)\]\s*\}');
  final parsed = [
    for (final m in row.allMatches(ts))
      (
        id: m[1]!,
        name: m[2]!,
        short: m[3]!,
        hints: [for (final h in RegExp(r'"([^"]+)"').allMatches(m[4]!)) h[1]!],
      ),
  ];

  test('the TS file has a list to compare with', () {
    expect(parsed.length, greaterThan(20));
  });

  test('the Dart list matches the TS list, in order', () {
    expect([for (final i in institutions) i.id], [for (final p in parsed) p.id]);
    for (var k = 0; k < parsed.length; k++) {
      final d = institutions[k], p = parsed[k];
      expect(d.name, p.name, reason: p.id);
      expect(d.short, p.short, reason: p.id);
      expect(d.hints, p.hints, reason: p.id);
    }
  });

  group('guessInstitution', () {
    test('whole words only', () {
      expect(guessInstitution('HDFC Regalia'), 'hdfc');
      expect(guessInstitution('hdfc-millennia'), 'hdfc');
      expect(guessInstitution('Taxis'), isNull);
      expect(guessInstitution('Fifty'), isNull);
      expect(guessInstitution('Fi Money'), 'fi');
      expect(guessInstitution('Coffee'), isNull);
    });

    test('the longest hint wins', () {
      expect(guessInstitution('Bank of India savings'), 'boi');
      expect(guessInstitution('Indian Overseas Bank'), 'iob');
      expect(guessInstitution('Indian Bank salary'), 'indian');
      expect(guessInstitution('Bank of Baroda'), 'bob');
    });

    test('nothing for an unknown name or an empty one', () {
      expect(guessInstitution('Wallet'), isNull);
      expect(guessInstitution(''), isNull);
    });
  });

  test('institutionById', () {
    expect(institutionById('sbi')?.short, 'SBI');
    expect(institutionById(null), isNull);
    expect(institutionById('nope'), isNull);
  });
}

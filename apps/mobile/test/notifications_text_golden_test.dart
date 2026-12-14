// The inbox's detail line must read the same on the phone and the web. `packages/shared/src/notifications-golden.json`
// holds the expected output of the web's `notificationDetail` (checked there by notifications-golden.test.ts); each case
// is run here through `lib/core/api/notifications_api.dart`. Money is written as `P<paise>` on both sides.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/notifications_api.dart';

void main() {
  final golden = jsonDecode(File('../../packages/shared/src/notifications-golden.json').readAsStringSync()) as Map;
  final cases = (golden['cases'] as List).cast<Map>();

  test('has the cases the web test has', () => expect(cases.length, greaterThanOrEqualTo(10)));

  for (final (i, c) in cases.indexed) {
    test('${c['kind']} #$i ${jsonEncode(c['data'])}', () {
      final data = c['data'] == null ? null : Map<String, dynamic>.from(c['data'] as Map);
      expect(notificationDetail(c['kind'] as String, data, (p) => 'P$p'), c['expected']);
    });
  }

  // parseAppLink: the same cases as `links` in the golden file.
  final links = (golden['links'] as List).cast<Map>();
  test('has link cases', () => expect(links.length, greaterThanOrEqualTo(10)));
  for (final c in links) {
    test('link ${jsonEncode(c['link'])}', () {
      expect(parseAppLink(c['link'] as String), (c['path'] as String, c['week'] as String?));
    });
  }
}

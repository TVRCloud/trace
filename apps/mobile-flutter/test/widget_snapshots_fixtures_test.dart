import 'dart:convert';
import 'dart:io';

import 'package:trace_money/core/api/stats_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/widget_sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// The golden cases in `test/fixtures/widget_snapshots/` are asserted here and, with the same files, by
/// `WidgetBuilderFixturesTest.kt`: the app and the background refresh must write the same widget numbers for the
/// same server answers. Change a rule on one side and these fail until the other side (and the fixture) follows.
///
/// Times in the fixtures are 12:00 UTC so the local day is the same in any time zone from UTC-11 to UTC+11.
void main() {
  final dir = Directory('test/fixtures/widget_snapshots');
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('there are fixtures', () => expect(files.length, greaterThanOrEqualTo(21)));

  for (final file in files) {
    final c = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    test('${c['name']}: ${c['description']}', () {
      final home = HomeData.fromJson(Map<String, dynamic>.from(c['home'] as Map));
      final at = DateTime.fromMillisecondsSinceEpoch(c['nowMillis'] as int, isUtc: true);
      final currency = c['currency'] as String;
      final hidden = c['hidden'] as bool;
      final expected = c['expected'] as Map<String, dynamic>;

      final left = buildWidgetData(home, fetchedAt: at, currency: currency, hidden: hidden);
      expect(
        {
          'leftTodayMinor': left.leftTodayMinor,
          'dailyLimitMinor': left.dailyLimitMinor,
          'spentMonthMinor': left.spentMonthMinor,
          'currencyCode': left.currencyCode,
          'currencyExponent': left.currencyExponent,
          'alertAtPercent': left.alertAtPercent,
          'updatedAtMillis': left.updatedAtMillis,
          'dayKey': left.dayKey,
          'hidden': left.hidden,
        },
        expected['left'],
      );

      final recent = buildRecentData(home, fetchedAt: at, currency: currency, hidden: hidden);
      expect(
        {
          'rows': [
            for (final r in recent.rows)
              {
                'title': r.title,
                'category': r.category,
                'dayKey': r.dayKey,
                'amountMinor': r.amountMinor,
                'kind': r.kind,
              },
          ],
          'currencyCode': recent.currencyCode,
          'currencyExponent': recent.currencyExponent,
          'updatedAtMillis': recent.updatedAtMillis,
          'hidden': recent.hidden,
        },
        expected['recent'],
      );

      // Some cases carry the stats answer's `daily` (the last-days strip) and how many transactions Home was asked for.
      final stats = c['statsDaily'] as List?;
      final month = buildMonthData(
        home,
        fetchedAt: at,
        currency: currency,
        hidden: hidden,
        asked: c['asked'] as int? ?? 8,
        daily: stats == null
            ? null
            : [
                for (final d in stats)
                  DayTotal(day: (d as Map)['day'] as int, income: (d['income'] as num?)?.toInt() ?? 0, expense: (d['expense'] as num).toInt()),
              ],
      );
      expect(
        {
          'spentTodayMinor': month.spentTodayMinor,
          'spentMonthMinor': month.spentMonthMinor,
          'currencyCode': month.currencyCode,
          'currencyExponent': month.currencyExponent,
          'updatedAtMillis': month.updatedAtMillis,
          'dayKey': month.dayKey,
          'monthKey': month.monthKey,
          'hidden': month.hidden,
          'leftTodayMinor': month.leftTodayMinor,
          'dailyLimitMinor': month.dailyLimitMinor,
          'alertAtPercent': month.alertAtPercent,
          'rows': [
            for (final r in month.rows) {'title': r.title, 'category': r.category, 'amountMinor': r.amountMinor},
          ],
          'rowsComplete': month.rowsComplete,
          'week': month.week,
        },
        expected['month'],
      );
    });
  }
}

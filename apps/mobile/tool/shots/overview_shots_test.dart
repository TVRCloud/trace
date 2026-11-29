// Renders the Overview tab (the ledger hero, review card, plan tiles) to PNGs, in light and dark at 1x and 2x text.
// Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/overview_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): overview_<light|dark>_<scale>x.png.
import 'dart:io';

import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/helpers/fake_native.dart';
import '../../test/helpers/harness.dart';

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final l = FontLoader(name);
    for (final f in paths) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  await family('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  final pub = '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.0/assets';
  await family('packages/lucide_icons_flutter/Lucide', ['$pub/lucide.ttf']);
  await family('Inter', [for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$f.ttf']);
  await family('BricolageGrotesque', [for (final f in ['SemiBold', 'Bold']) 'assets/fonts/BricolageGrotesque-$f.ttf']);
  await family('BricolageGrotesqueDisplay', [
    for (final f in ['SemiBold', 'Bold']) 'assets/fonts/BricolageGrotesqueDisplay-$f.ttf',
  ]);
}

SpendTrend _trend() {
  // Friday 20 November 2026; the week began on Monday 16.
  final spends = [0, 42000, 18000, 96000, 0, 31000, 12000, 54000, 8000, 0, 22000, 160000, 47000, 9000, 0, 36000, 71000, 15000, 28000, 64000];
  String d(int day) => '2026-11-${day.toString().padLeft(2, '0')}';
  return SpendTrend.fromOverview(
    Overview.fromJson({
      'today': d(20),
      'week': {
        'from': d(16),
        'spent': 15000 + 36000 + 71000 + 15000 + 28000 + 64000 - 15000,
        'income': 0,
        'previousSpent': 180000,
        'days': [
          for (var i = 16; i <= 22; i++) {'date': d(i), 'spent': i <= 20 ? spends[i - 1] : 0, 'future': i > 20},
        ],
      },
      'month': {
        'from': d(1),
        'spent': spends.fold<int>(0, (a, b) => a + b),
        'income': 8000000,
        'previousSpent': 900000,
        'usualDay': spends.fold<int>(0, (a, b) => a + b) ~/ 20,
        'days': [for (var i = 1; i <= 20; i++) {'date': d(i), 'spent': spends[i - 1], 'future': false}],
      },
    }),
  );
}

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await _loadFonts();
  });

  for (final b in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 2.0]) {
      for (final month in [false, true]) {
        final name = 'overview_${month ? 'month_' : ''}${b.name}_${scale.toInt()}x';
        testWidgets(name, (tester) async {
          usePhone(tester, logical: Size(390, scale > 1 ? 2400 : 1700));
          await tester.pumpWidget(
            harness(
              screen: const HomeScreen(),
              brightness: b,
              textScale: scale,
              native: FakeNative(),
              extra: [
                spendTrendProvider.overrideWith((ref) async => _trend()),
                overviewMonthProvider.overrideWith(() => _Month(month)),
              ],
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/$name.png'));
        });
      }
    }
  }
}

class _Month extends BoolPref {
  _Month(this.v) : super('test.overviewMonth', v);
  final bool v;
  @override
  bool build() => v;
}

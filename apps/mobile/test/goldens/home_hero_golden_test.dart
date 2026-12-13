// Pictures of Home's hero in each state ("Month pace"): flutter test --tags goldens [--update-goldens]. Same rules as
// screens_golden_test.dart: real fonts, light and dark, 1x and 2x text. PNGs are test/goldens/screens/home_hero_*.png.
@Tags(['goldens'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/features/home/home_hero.dart';
import 'package:trace_money/theme/tokens.dart';

import '../helpers/fake_native.dart';
import '../helpers/fonts.dart';
import '../helpers/harness.dart';
import '../home_hero_test.dart' as hero;

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await loadRealFonts();
  });

  final scenes = <String, Widget>{
    'on_track': hero.heroUnderTest(hero.heroOv()),
    'over_today': hero.heroUnderTest(hero.heroOv(today: -24000, left: 1068000, monthSpent: 1532000, week: 239000)),
    'over_month': hero.heroUnderTest(hero.heroOv(left: -230000, today: null, perDay: null, over: 230000, monthSpent: 2830000)),
    'own_daily': hero.heroUnderTest(hero.heroOv(ownLimit: 100000)),
    'no_plan': hero.heroUnderTest(hero.heroOv(plan: false)),
    'hidden': hero.heroUnderTest(hero.heroOv(), hidden: true),
    'loading': const Center(child: HomeHeroSkeleton()),
  };

  for (final MapEntry(key: scene, value: body) in scenes.entries) {
    for (final (brightness, scale) in variants) {
      final name = 'home_hero_${scene}_${brightness.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(390, scale > 1 ? 900 : 560);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) => Scaffold(
                backgroundColor: context.colors.bg,
                body: Padding(padding: const EdgeInsets.all(AppSpace.gutter), child: body),
              ),
            ),
            brightness: brightness,
            textScale: scale,
            disableAnimations: true,
            native: FakeNative(),
          ),
        );
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(tester.takeException(), isNull);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('screens/$name.png'));
      });
    }
  }
}

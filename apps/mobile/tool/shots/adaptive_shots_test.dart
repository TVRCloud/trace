// Renders the whole app (shell, rail or bar, a tab) at phone, landscape, iPad and Android tablet sizes, in light and
// dark, so the wide layouts can be looked at without a device. Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/adaptive_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): adaptive_<device>_<tab>_<light|dark>.png. Fonts are the real Inter files.
import 'dart:io';

import 'package:trace_money/app.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  await family('BricolageGrotesque', ['assets/fonts/BricolageGrotesque-SemiBold.ttf', 'assets/fonts/BricolageGrotesque-Bold.ttf']);
  await family('BricolageGrotesqueDisplay', [
    'assets/fonts/BricolageGrotesqueDisplay-SemiBold.ttf',
    'assets/fonts/BricolageGrotesqueDisplay-Bold.ttf',
  ]);
}

const _devices = <(String, Size, double)>[
  ('phone', Size(390, 844), 3),
  ('phone_landscape', Size(844, 390), 3),
  ('ipad11', Size(834, 1194), 2),
  ('ipad13_landscape', Size(1376, 1032), 2),
  ('android_tablet', Size(800, 1280), 2),
  ('split_third', Size(320, 1024), 2),
];

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await _loadFonts();
  });

  for (final (name, size, dpr) in _devices) {
    for (final dark in [false, true]) {
      for (final tab in ['Overview', 'Transactions', 'Accounts']) {
        testWidgets('$name $tab ${dark ? 'dark' : 'light'}', (tester) async {
          tester.view.devicePixelRatio = dpr;
          tester.view.physicalSize = size * dpr;
          tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [...defaultOverrides(FakeNative()), sessionProvider.overrideWith(() => Session(true))],
              retry: (_, _) => null,
              child: const ExpenseCompanionApp(),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 2));
          if (tab != 'Overview') {
            await tester.tap(find.byTooltip(tab).first);
            await tester.pump(const Duration(milliseconds: 500));
            await tester.pump(const Duration(seconds: 2));
          }
          await expectLater(
            find.byType(ExpenseCompanionApp),
            matchesGoldenFile('../../build/shots/adaptive_${name}_${tab.toLowerCase()}_${dark ? 'dark' : 'light'}.png'),
          );
        });
      }
    }
  }
}

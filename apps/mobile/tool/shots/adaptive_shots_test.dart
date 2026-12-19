// Renders the whole app (shell, rail or bar, a tab) at phone, landscape, iPad and Android tablet sizes, in light and
// dark, so the wide layouts can be looked at without a device. Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/adaptive_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): adaptive_<device>_<tab>_<light|dark>.png. Fonts are the real Inter files.

import 'package:trace_money/app.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/providers.dart';
import 'package:flutter/material.dart' show SizedBox;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/helpers/fake_native.dart';
import '../../test/helpers/harness.dart';
import '../../test/helpers/fonts.dart';
import 'shots_data.dart';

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
    await loadRealFonts();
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
              overrides: shotsMerge([
                ...defaultOverrides(FakeNative(), fetcher: longFetch, home: shotsHome()),
                sessionProvider.overrideWith(() => Session(true)),
                ...shotsData(),
              ]),
              retry: (_, _) => null,
              child: const TraceApp(),
            ),
          );
          // Frames of 500 ms, not pumpAndSettle: some pages keep an animation running.
          Future<void> play() async {
            for (var i = 0; i < 12; i++) {
              await tester.pump(const Duration(milliseconds: 500));
            }
          }

          await play();
          if (tab != 'Overview') {
            await tester.tap(find.byTooltip(tab).first);
            await play();
          }
          await expectLater(
            find.byType(TraceApp),
            matchesGoldenFile('../../build/shots/adaptive_${name}_${tab.toLowerCase()}_${dark ? 'dark' : 'light'}.png'),
          );
          // Unmount and let a pending timer (the Accounts tab's) fire, so the test ends clean.
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(minutes: 1));
        });
      }
    }
  }
}

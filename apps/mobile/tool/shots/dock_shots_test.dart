// Renders the phone dock (expanded, and collapsed to its pill after scrolling down) on Home and Transactions, light
// and dark, at 1x and 2x text. Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/dock_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): dock_<tab>_<expanded|collapsed>_<light|dark>_<1x|2x>.png.
import 'dart:io';

import 'package:trace_money/app.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/providers.dart';
import 'package:flutter/material.dart';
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


void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await _loadFonts();
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      for (final tab in ['Home', 'Transactions']) {
        for (final collapsed in [false, true]) {
          testWidgets('$tab ${collapsed ? 'collapsed' : 'expanded'} ${dark ? 'dark' : 'light'} ${scale}x', (tester) async {
            tester.view.devicePixelRatio = 3;
            tester.view.physicalSize = const Size(390, 844) * 3;
            tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.reset);
            addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [...defaultOverrides(FakeNative()), sessionProvider.overrideWith(() => Session(true))],
                retry: (_, _) => null,
                child: const TraceApp(),
              ),
            );
            await tester.pump(const Duration(seconds: 1));
            await tester.pump(const Duration(seconds: 2));
            if (tab != 'Home') {
              await tester.tap(find.byTooltip(tab).first);
              await tester.pump(const Duration(milliseconds: 500));
              await tester.pump(const Duration(seconds: 2));
            }
            if (collapsed) {
              await tester.drag(find.byType(Scrollable).first, Offset(0, tab == 'Home' ? -300 : -120));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            }
            await expectLater(
              find.byType(TraceApp),
              matchesGoldenFile('../../build/shots/dock_${tab.toLowerCase()}_${collapsed ? 'collapsed' : 'expanded'}_${dark ? 'dark' : 'light'}_${scale.toInt()}x.png'),
            );
          });
        }
      }
    }
  }
}

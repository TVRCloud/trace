// Renders the Transactions header in each state to PNGs, light and dark at 1x and 2x text. Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/transactions_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): transactions_<state>_<light|dark>_<scale>x.png.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/activity/activity_screen.dart';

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
  await family('Inter', [
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$f.ttf',
  ]);
  await family('BricolageGrotesque', [
    for (final f in ['SemiBold', 'Bold']) 'assets/fonts/BricolageGrotesque-$f.ttf',
  ]);
  await family('BricolageGrotesqueDisplay', [
    for (final f in ['SemiBold', 'Bold']) 'assets/fonts/BricolageGrotesqueDisplay-$f.ttf',
  ]);
}


void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  final states = <String, Future<void> Function(WidgetTester, ProviderContainer)>{
    'resting': (t, c) async {},
    'search_empty': (t, c) async {
      c.read(searchHistoryProvider.notifier)
        ..add('swiggy')
        ..add('499')
        ..add('rent');
      await t.pump();
      await t.tap(find.byKey(const Key('searchButton')));
      await t.pumpAndSettle();
    },
    'search_typing': (t, c) async {
      await t.tap(find.byKey(const Key('searchButton')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'a');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
    },
    'filters_on': (t, c) async {
      await c
          .read(activityFeedProvider.notifier)
          .setFilter(const ActivityFilter(accountId: 'acc1', categoryId: 'cat-food'));
      await t.pumpAndSettle();
    },
    'captures_on': (t, c) async {
      c.read(activityTabProvider.notifier).set(ActivityTab.captures);
      await t.pumpAndSettle();
    },
  };

  for (final MapEntry(key: state, value: setup) in states.entries) {
    for (final b in [Brightness.light, Brightness.dark]) {
      for (final scale in [1.0, 2.0]) {
        final name = 'transactions_${state}_${b.name}_${scale.toInt()}x';
        testWidgets(name, (tester) async {
          usePhone(tester, logical: Size(390, scale > 1 ? 1400 : 900));
          await tester.pumpWidget(
            harness(screen: const ActivityScreen(), brightness: b, textScale: scale, disableAnimations: true),
          );
          await tester.pumpAndSettle();
          final c = ProviderScope.containerOf(tester.element(find.byType(ActivityScreen)));
          await setup(tester, c);
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/$name.png'));
        });
      }
    }
  }
}

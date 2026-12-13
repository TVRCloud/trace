// Renders the loading and error states (skeletons, errors by cause, the stale line, the crash and not-found pages,
// and a few screens in their failed state) to PNGs, light and dark at 1x and 2x text. Not part of `flutter test`.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/states_shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): states_<scene>_<light|dark>_<scale>x.png.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/providers.dart' show accountsProvider;
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/weekly_review/weekly_review_screen.dart';
import 'package:trace_money/shared/async_view.dart';
import 'package:trace_money/shared/screen_error.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/widgets/states.dart';
import 'package:trace_money/theme/tokens.dart';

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

const _offline = ApiException(code: 'NETWORK', message: '');
const _server = ApiException(code: 'INTERNAL_ERROR', message: '', status: 500, requestId: '8f3a2c1d');

/// The shared pieces on one page.
class _Kit extends StatelessWidget {
  const _Kit();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpace.gutter),
        children: [
          const SkeletonRegion(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonHero(height: 160, ring: true),
                SizedBox(height: AppSpace.m),
                SkeletonListRow(count: 3),
              ],
            ),
          ),
          ErrorState(error: _offline, subject: 'your accounts', onRetry: () {}),
          ErrorState(error: _server, onRetry: () {}),
          InlineError(error: _offline, subject: 'your budgets', onRetry: () {}),
          const SizedBox(height: AppSpace.m),
          StaleNotice(error: _offline, onRetry: () {}),
        ],
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await _loadFonts();
  });

  final scenes = <String, Widget>{
    'kit': const _Kit(),
    'crash': const Scaffold(body: ScreenError(reference: '8f3a2c1d')),
    'notfound': const NotFoundScreen(),
    'weekly_error': const WeeklyReviewScreen(),
    'plan_error': const PlanScreen(),
  };

  for (final MapEntry(key: scene, value: screen) in scenes.entries) {
    for (final b in [Brightness.light, Brightness.dark]) {
      for (final scale in [1.0, 2.0]) {
        final name = 'states_${scene}_${b.name}_${scale.toInt()}x';
        testWidgets(name, (tester) async {
          usePhone(tester, logical: Size(390, scale > 1 ? 2000 : 1300));
          await tester.pumpWidget(
            harness(
              screen: screen,
              brightness: b,
              textScale: scale,
              disableAnimations: true,
              native: FakeNative(),
              extra: [
                weeklyReviewProvider.overrideWith((ref, week) async => throw _offline),
                budgetsProvider.overrideWith((ref, month) async => throw _offline),
                accountsProvider.overrideWith((ref) async => const []),
                managedAccountsProvider.overrideWith((ref) async => throw _offline),
              ],
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 1));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/$name.png'));
        });
      }
    }
  }
}

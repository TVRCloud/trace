// Renders Munshi (orb, listening, answer, error) over the Activity screen to
// PNGs in build/shots/ so the design can be looked at without a phone.
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/munshi_shots_test.dart --update-goldens
import 'dart:io';

import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/munshi/munshi_overlay.dart';
import 'package:trace_money/features/munshi/speech_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/helpers/fake_speech.dart';
import '../../test/helpers/harness.dart';

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final l = FontLoader(name);
    for (final f in paths) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  await family('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  final pub = '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.0/assets';
  await family('packages/lucide_icons_flutter/Lucide', ['$pub/lucide.ttf']);
  await family('Inter', [for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$f.ttf']);
  await family('BricolageGrotesque', [
    'assets/fonts/BricolageGrotesque-SemiBold.ttf',
    'assets/fonts/BricolageGrotesque-Bold.ttf',
  ]);
  await family('BricolageGrotesqueDisplay', [
    'assets/fonts/BricolageGrotesqueDisplay-SemiBold.ttf',
    'assets/fonts/BricolageGrotesqueDisplay-Bold.ttf',
  ]);
}

LedgerTransaction _t(int amount, String category, DateTime d) =>
    LedgerTransaction(id: '$amount$category', account: 'a', type: 'expense', amount: amount, category: category, date: d, description: category);

Future<TransactionPage> _fetch({
  required int skip,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? category,
  DateTime? dateFrom,
  DateTime? dateTo,
}) async {
  final d = DateTime.now();
  final rows = [_t(190000, 'food', d), _t(120000, 'travel', d), _t(97500, 'groceries', d), _t(48000, 'food', d)];
  return TransactionPage(data: rows, total: rows.length, skip: skip, limit: limit);
}

Widget _app(Brightness b, FakeSpeech speech, double scale) => harness(
  screen: Stack(children: const [ActivityScreen(), MunshiOverlay()]),
  brightness: b,
  textScale: scale,
  fetcher: _fetch,
  extra: [
    speechServiceProvider.overrideWithValue(speech),
    munshiRationaleProvider.overrideWith(() => BoolPref('s.r', true)),
  ],
);

Future<void> _pump(WidgetTester t) async {
  await t.pump();
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(_loadFonts);

  for (final b in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 2.0]) {
      final tag = '${b.name}${scale == 1 ? '' : '_2x'}';
      testWidgets('munshi $tag', (t) async {
        usePhone(t);
        final speech = FakeSpeech();
        await t.pumpWidget(_app(b, speech, scale));
        await _pump(t);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/munshi_orb_$tag.png'));

        await t.tap(find.bySemanticsLabel('Ask Munshi'));
        await t.pump();
        speech.level(0.7);
        speech.say('what did I spend this', done: false);
        await _pump(t);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/munshi_listening_$tag.png'));

        speech.say('what did I spend this week');
        await _pump(t);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/munshi_answer_$tag.png'));

        await t.tap(find.byTooltip('Ask again'));
        await t.pump();
        speech.fail(SpeechFailure.noSpeech);
        await _pump(t);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/munshi_error_$tag.png'));
      });
    }
  }
}

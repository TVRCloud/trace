import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/munshi/munshi_controller.dart';
import 'package:trace_money/features/munshi/munshi_overlay.dart';
import 'package:trace_money/features/munshi/speech_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:trace_money/core/native/munshi_native.dart';

import 'helpers/fake_speech.dart';
import 'helpers/harness.dart';

LedgerTransaction _t(int amount, String category, DateTime d) =>
    LedgerTransaction(id: '$amount$category', account: 'a', type: 'expense', amount: amount, category: category, date: d);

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
  final today = DateTime.now();
  final rows = [_t(150000, 'food', today), _t(90000, 'travel', today)];
  return TransactionPage(data: rows, total: rows.length, skip: skip, limit: limit);
}

class FakeMunshiNative implements MunshiNative {
  int settings = 0;
  final opened = <String?>[];
  int closed = 0;

  @override
  Future<void> openAppSettings() async => settings++;

  @override
  Future<void> openApp({String? action}) async => opened.add(action);

  @override
  Future<void> closeQuick() async => closed++;
}

Widget _app(FakeSpeech speech, {FakeMunshiNative? native, Brightness b = Brightness.light, double scale = 1, bool rationale = true, bool enabled = true, bool reduce = false}) =>
    harness(
      screen: const Scaffold(body: MunshiOverlay()),
      brightness: b,
      textScale: scale,
      fetcher: _fetch,
      disableAnimations: reduce,
      extra: [
        speechServiceProvider.overrideWithValue(speech),
        munshiNativeProvider.overrideWithValue(native ?? FakeMunshiNative()),
        munshiRationaleProvider.overrideWith(() => BoolPref('t.rationale', rationale)),
        munshiEnabledProvider.overrideWith(() => BoolPref('t.on', enabled)),
      ],
    );

/// The orb breathes for ever, so pumpAndSettle never ends: move time by hand.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  testWidgets('tap the orb, speak, get the answer', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);

    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    expect(speech.starts, 1);
    expect(find.text('Munshi is listening'), findsWidgets);

    speech.say('what did I spend', done: false);
    await tester.pump();
    expect(find.text('“what did I spend”'), findsOneWidget);

    speech.say('what did I spend today');
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
    expect(find.text('Show transactions'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
  });

  testWidgets('first time it explains the microphone before listening', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech, rationale: false));
    await _settle(tester);

    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await _settle(tester);
    expect(speech.starts, 0);
    expect(find.text('Allow microphone'), findsOneWidget);

    await tester.tap(find.text('Allow microphone'));
    await tester.pump();
    expect(speech.starts, 1);
  });

  testWidgets('not a money question says what it can do', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    speech.say('play some music');
    await _settle(tester);
    expect(find.text('I can help with money questions'), findsOneWidget);
    expect(find.text('Spent this week'), findsOneWidget); // a suggestion chip
  });

  testWidgets('a refused microphone says how to fix it and still offers chips', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    speech.fail(SpeechFailure.denied);
    await _settle(tester);
    expect(find.text('Microphone is off'), findsOneWidget);
  });

  testWidgets('a suggestion chip asks without speaking', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    await tester.tap(find.text('Spent this week'));
    await _settle(tester);
    expect(speech.cancels, 1);
    expect(find.text('Spent this week'), findsOneWidget);
    expect(find.text('Show transactions'), findsOneWidget);
  });

  testWidgets('tapping outside puts Munshi away', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    await tester.tapAt(const Offset(20, 120));
    await _settle(tester);
    expect(find.text('Munshi is listening'), findsNothing);
    expect(speech.cancels, 1);
  });

  testWidgets('typing stops the microphone so a late result cannot replace the field', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    await tester.tap(find.byTooltip('Type instead'));
    await _settle(tester);
    expect(speech.cancels, 1);
    // A timeout from the cancelled session arrives late: the field stays.
    speech.fail(SpeechFailure.noSpeech);
    await _settle(tester);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text("Didn't catch that"), findsNothing);
  });

  testWidgets('a recogniser that throws shows a failure, not a stuck listener', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech()..throwOnStart = true;
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await _settle(tester);
    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('hiding Munshi by dropping the orb on the X also closes the popover', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    final orb = find.bySemanticsLabel('Munshi is listening').last;
    final g = await tester.startGesture(tester.getCenter(orb));
    await g.moveBy(const Offset(-20, -20));
    await g.moveTo(Offset(180, 800 - 112 - 32));
    await g.up();
    await _settle(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MunshiOverlay)));
    expect(container.read(munshiEnabledProvider), isFalse);
    expect(container.read(munshiProvider).open, isFalse);
  });

  testWidgets('it says it is getting ready until the microphone is open', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    expect(find.text('Getting ready…'), findsOneWidget);
    expect(find.text('Munshi is listening'), findsNothing);
    speech.ready();
    await tester.pump();
    expect(find.text('Munshi is listening'), findsWidgets);
  });

  testWidgets('there is no Done button for voice, and Done when typing', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    expect(find.text('Done'), findsNothing);
    await tester.tap(find.byTooltip('Type instead'));
    await _settle(tester);
    expect(find.text('Done'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'what did I spend today');
    await tester.tap(find.text('Done'));
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
  });

  testWidgets('a question that stops changing is asked without pressing anything', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    // Half a sentence does not end it: no time named yet, so it waits longer for one.
    speech.say('what did I spend', done: false);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(speech.cancels, 0);
    // A whole question that holds still ends in under a second and answers at once, without waiting for the
    // recogniser to hand over its final words.
    speech.say('what did I spend today', done: false);
    await tester.pump(const Duration(milliseconds: 1050));
    expect(speech.cancels, 1);
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
  });

  testWidgets('words that are no question end after a short silence with help, not for ever', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    speech.say('play some music', done: false);
    await tester.pump(const Duration(milliseconds: 2100));
    await _settle(tester);
    expect(find.textContaining('money questions'), findsOneWidget);
  });

  testWidgets('a voice still going holds the end of the question off', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    // The level arrives before the ready status: the card still counts as listening.
    speech.level(0.6);
    speech.say('what did I spend today', done: false);
    await tester.pump(const Duration(milliseconds: 800));
    speech.level(0.7);
    await tester.pump(const Duration(milliseconds: 800));
    expect(speech.cancels, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(speech.cancels, 1);
  });

  testWidgets('nothing said for ten seconds ends in a message', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump(const Duration(seconds: 11));
    await _settle(tester);
    expect(speech.cancels, 1);
    expect(find.textContaining('Munshi is listening'), findsNothing);
  });

  testWidgets('saying only "hey Munshi" listens again instead of failing', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    speech.say('hey munshi');
    await tester.pump();
    expect(speech.starts, 2);
    expect(find.textContaining("didn't"), findsNothing);
  });

  testWidgets('the orb: tap while listening stops, tap after an answer asks again', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    speech.say('what did I spend today', done: false);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Munshi is listening').last);
    await _settle(tester);
    expect(speech.stops, 1);
    expect(find.text('Spent today'), findsOneWidget);
    // Answer showing: the orb listens again instead of closing the card.
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    expect(speech.starts, 2);
    expect(find.text('Getting ready…'), findsOneWidget);
  });

  testWidgets('a trailing sound after the answer does not flip the card back to listening', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    speech.say('what did I spend today');
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
    speech.level(0.9);
    speech.say('what did I spend', done: false);
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
    expect(find.text('Munshi is listening'), findsNothing);
  });

  testWidgets('a microphone that never opens ends in a message, not for ever', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    expect(find.text('Getting ready…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('a refused microphone has a button to the phone settings', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    final native = FakeMunshiNative();
    await tester.pumpWidget(_app(speech, native: native));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.fail(SpeechFailure.denied);
    await _settle(tester);
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(native.settings, 1);
  });

  testWidgets('off in Settings means no orb', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(FakeSpeech(), enabled: false));
    await _settle(tester);
    expect(find.bySemanticsLabel('Ask Munshi'), findsNothing);
  });

  testWidgets('drag the orb to the left edge and it stays there', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(FakeSpeech()));
    await _settle(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MunshiOverlay)));
    expect(container.read(orbSpotProvider).right, isTrue);

    await tester.drag(find.bySemanticsLabel('Ask Munshi'), const Offset(-300, -200));
    await _settle(tester);
    final spot = container.read(orbSpotProvider);
    expect(spot.right, isFalse);
    expect(spot.y, lessThan(1));
    expect(tester.getTopLeft(find.bySemanticsLabel('Ask Munshi')).dx, lessThan(20));
  });

  for (final (b, scale) in variants) {
    testWidgets('answer fits at ${scale}x text, $b', (tester) async {
      usePhone(tester);
      final speech = FakeSpeech();
      await tester.pumpWidget(_app(speech, b: b, scale: scale));
      await _settle(tester);
      await tester.tap(find.bySemanticsLabel('Ask Munshi'));
      await tester.pump();
      speech.say('what did I spend today');
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion still shows the answer', (tester) async {
    usePhone(tester);
    final speech = FakeSpeech();
    await tester.pumpWidget(_app(speech, reduce: true));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Ask Munshi'));
    await tester.pump();
    speech.ready();
    await tester.pump();
    speech.say('what did I spend today');
    await _settle(tester);
    expect(find.text('Spent today'), findsOneWidget);
  });
}

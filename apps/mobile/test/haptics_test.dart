import 'package:trace_money/app.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

const _channel = MethodChannel('expense_companion/haptics');

/// Records what the native haptics channel is asked to play and what falls
/// back to Flutter's own haptics.
class Recorder {
  final native = <String>[];
  final flutter = <String>[];
}

Recorder record(WidgetTester? tester, {bool nativeWorks = true, bool nativeMissing = false}) {
  final r = Recorder();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  if (!nativeMissing) {
    messenger.setMockMethodCallHandler(_channel, (call) async {
      r.native.add(call.arguments as String);
      if (!nativeWorks) throw PlatformException(code: 'unavailable');
      return null;
    });
  }
  messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
    if (c.method == 'HapticFeedback.vibrate') r.flutter.add('${c.arguments}');
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
  return r;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each kind asks the vibrator for the matching effect', () async {
    final r = record(null);
    Haptics.select();
    Haptics.success();
    Haptics.tab();
    Haptics.warn();
    Haptics.threshold();
    await Future<void>.delayed(Duration.zero);
    expect(r.native, ['select', 'success', 'success', 'heavy', 'heavy']);
    expect(r.flutter, isEmpty, reason: 'native worked, so no double buzz');
  });

  test('when the native call fails, Flutter haptics play instead', () async {
    final r = record(null, nativeWorks: false);
    Haptics.tab();
    Haptics.select();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(r.flutter, ['HapticFeedbackType.lightImpact', 'HapticFeedbackType.selectionClick']);
  });

  test('with no native side at all (a preview or test), Flutter haptics play', () async {
    final r = record(null, nativeMissing: true);
    Haptics.threshold();
    // The fallback runs after the native call fails, which can take more than
    // a couple of event-loop turns when the whole suite runs in parallel.
    for (var i = 0; i < 200 && r.flutter.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(r.flutter, ['HapticFeedbackType.mediumImpact']);
  });

  testWidgets('changing tabs plays a click, tap or scrub', (tester) async {
    usePhone(tester);
    final r = record(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...defaultOverrides(FakeNative()), sessionProvider.overrideWith(() => Session(true))],
        retry: (_, _) => null,
        child: const TraceApp(),
      ),
    );
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('tabBar'));
    await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Transactions')));
    await tester.pumpAndSettle();
    expect(r.native, ['success'], reason: 'a tab tap is one click');

    r.native.clear();
    final a = tester.getCenter(find.descendant(of: bar, matching: find.byTooltip('Transactions')));
    final accounts = tester.getCenter(find.descendant(of: bar, matching: find.byTooltip('Accounts')));
    final g = await tester.startGesture(a);
    await g.moveTo(Offset((a.dx + accounts.dx) / 2, a.dy));
    await g.moveTo(accounts);
    await g.up();
    await tester.pumpAndSettle();
    expect(r.native.first, 'select', reason: 'ticks while scrubbing');
    expect(r.native.last, 'success', reason: 'a click when the tab changes on release');
  });
}

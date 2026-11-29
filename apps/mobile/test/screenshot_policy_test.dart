import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/screenshot_policy.dart';
import 'package:trace_money/core/secure_window.dart';

class _FakeWindow implements SecureWindow {
  final calls = <bool>[];
  @override
  Future<void> set(bool on) async => calls.add(on);
}

Future<(ProviderContainer, _FakeWindow)> _rig({bool? saved, bool? answer}) async {
  SharedPreferences.setMockInitialValues({if (saved != null) 'pref.screenshotsAllowed.v1': saved});
  final prefs = await SharedPreferences.getInstance();
  final window = _FakeWindow();
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      secureWindowProvider.overrideWithValue(window),
      screenshotPolicyFetcherProvider.overrideWithValue(() async => answer),
    ],
  );
  addTearDown(container.dispose);
  return (container, window);
}

void main() {
  test('allowed until the server says otherwise (the admin default)', () async {
    final (c, _) = await _rig();
    expect(c.read(screenshotPolicyProvider), isTrue);
  });

  test('a saved block applies at start-up, before any network answer', () async {
    final (c, window) = await _rig(saved: false);
    expect(c.read(screenshotPolicyProvider), isFalse);
    await c.read(screenshotPolicyProvider.notifier).apply();
    expect(window.calls, [true]); // window made private
  });

  test('a refresh that blocks makes the window private and is remembered', () async {
    final (c, window) = await _rig(answer: false);
    await c.read(screenshotPolicyProvider.notifier).refresh();
    expect(c.read(screenshotPolicyProvider), isFalse);
    expect(window.calls, [true]);
    expect(c.read(prefsProvider)!.getBool('pref.screenshotsAllowed.v1'), isFalse);
  });

  test('a refresh that allows lifts the block', () async {
    final (c, window) = await _rig(saved: false, answer: true);
    await c.read(screenshotPolicyProvider.notifier).refresh();
    expect(c.read(screenshotPolicyProvider), isTrue);
    expect(window.calls, [false]);
  });

  test('a failed refresh never loosens a block', () async {
    final (c, window) = await _rig(saved: false, answer: null);
    await c.read(screenshotPolicyProvider.notifier).refresh();
    expect(c.read(screenshotPolicyProvider), isFalse);
    expect(window.calls, isEmpty);
  });
}

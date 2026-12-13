import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/prefs.dart';

void main() {
  test('removeRetiredPrefs drops the Munshi keys once and keeps the rest', () async {
    SharedPreferences.setMockInitialValues({
      'pref.munshiOn.v1': true,
      'pref.munshiRationale.v1': true,
      'pref.munshiRight.v1': true,
      'pref.munshiY.v1': 0.5,
      'pref.theme.v1': 'dark',
    });
    final prefs = await SharedPreferences.getInstance();
    await removeRetiredPrefs(prefs);
    expect(prefs.containsKey('pref.munshiOn.v1'), isFalse);
    expect(prefs.containsKey('pref.munshiRationale.v1'), isFalse);
    expect(prefs.containsKey('pref.munshiRight.v1'), isFalse);
    expect(prefs.containsKey('pref.munshiY.v1'), isFalse);
    expect(prefs.getString('pref.theme.v1'), 'dark');
    expect(prefs.getBool('cleanup.v20'), isTrue);

    await prefs.setBool('pref.munshiOn.v1', true);
    await removeRetiredPrefs(prefs);
    expect(prefs.getBool('pref.munshiOn.v1'), isTrue, reason: 'runs once');
  });

  test('removeRetiredPrefs accepts a missing store', () async {
    await removeRetiredPrefs(null);
  });
}

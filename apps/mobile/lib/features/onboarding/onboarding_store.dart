import 'package:shared_preferences/shared_preferences.dart';

const _key = 'onboarding.done.v1';

/// Whether the welcome tour was already seen. Any storage trouble counts as
/// "seen": a returning user must never be walled behind a tour.
Future<bool> loadOnboardingDone() async {
  try {
    return (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  } catch (_) {
    return true;
  }
}

Future<void> saveOnboardingDone() async {
  try {
    await (await SharedPreferences.getInstance()).setBool(_key, true);
  } catch (_) {
    // Worst case the tour shows once more.
  }
}

import 'package:trace_money/core/native/push_native.dart';

/// A scripted phone for push: what Firebase and Android would answer, and a log of what was asked, in order.
class FakePushNative implements PushNative {
  FakePushNative({
    this.available = true,
    this.permission = PushPermission.granted,
    this.token = 'tok-1',
    this.label = 'Pixel 8',
  });

  bool available;
  PushPermission permission;
  String? token;
  String label;

  /// What the system prompt answers when asked.
  PushPermission promptAnswer = PushPermission.granted;

  /// Runs inside [deleteToken] (to look at the app at that moment).
  void Function()? onDeleteToken;
  PushOpened? opened;
  Object? deleteError;

  /// `requestPermission`, `getToken`, `deleteToken`, `openSettings`.
  final List<String> calls = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<PushPermission> permissionState() async => permission;

  /// A token native holds even though Dart's flag is off (a half-finished setup).
  bool stored = false;

  @override
  Future<bool> hasStoredToken() async => stored;

  @override
  Future<String> deviceLabel() async => label;

  @override
  Future<PushPermission> requestPermission() async {
    calls.add('requestPermission');
    permission = promptAnswer;
    return permission;
  }

  @override
  Future<String?> getToken() async {
    calls.add('getToken');
    return token;
  }

  @override
  Future<void> deleteToken() async {
    calls.add('deleteToken');
    onDeleteToken?.call();
    if (deleteError != null) throw deleteError!;
  }

  /// The user native was last told about (null when forgotten).
  String? user;

  @override
  Future<void> setUser(String? userId) async {
    user = userId;
  }

  @override
  Future<void> openSystemSettings() async => calls.add('openSettings');

  @override
  Future<PushOpened?> takeOpened() async {
    final o = opened;
    opened = null;
    return o;
  }
}

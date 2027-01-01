import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'native/capture_native.dart';
import 'providers.dart';

/// The text of the message behind a Review item, read from this phone (never from the server: Trace does not keep
/// message text, ADR 0025). Null once it was wiped, resolved or lost with a reinstall.
final messageTextProvider = FutureProvider.autoDispose.family<String?, String>((ref, captureId) async {
  try {
    return await ref.watch(captureNativeProvider).messageText(captureId);
  } catch (_) {
    return null;
  }
});

/// Messages no parser format matched, newest first: the on-device unmatched log (Settings > Messages Trace couldn't read).
final unmatchedMessagesProvider = FutureProvider.autoDispose<List<KeptMessage>>(
  (ref) => ref.watch(captureNativeProvider).unmatchedMessages(200),
);

/// The person finished with a Review item: wipe its stored text. Best effort (the 30-day limit is the backstop), so
/// callers pass the native seam read while their widget was still alive.
Future<void> forgetMessage(CaptureNative native, String? captureId) async {
  if (captureId == null) return;
  try {
    await native.forgetMessage(captureId);
  } catch (_) {}
}

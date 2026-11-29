// On-device end-to-end check against a local backend. Needs an Android
// emulator; see docs/qa-matrix.md "Emulator E2E" and scripts/e2e_emulator.sh,
// which grants RECEIVE_SMS and sends the bank SMS with `adb emu sms send`
// while this test waits.
//
//   E2E_SERVER=http://10.0.2.2:3000 E2E_KEY=etk_... scripts/e2e_emulator.sh
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const server = String.fromEnvironment('E2E_SERVER', defaultValue: 'http://10.0.2.2:3000');
const key = String.fromEnvironment('E2E_KEY');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bank SMS reaches the backend and is acked in the capture log', (tester) async {
    if (key.isEmpty) {
      markTestSkipped('Set --dart-define=E2E_KEY=etk_... (see docs/qa-matrix.md)');
      return;
    }
    final native = PigeonCaptureNative();

    // 1. Key works (same check as the Connect screen), then stored natively.
    final summary = await ReviewApi(auth: FixedAuth(server, key)).summary();
    expect(summary.accounts, isNotNull);
    await native.setCredentials(server, key);
    expect((await native.credentialStatus()).connected, isTrue);

    // 2. SMS channel on (the script already granted RECEIVE_SMS via adb).
    await native.toggleChannel(CaptureChannel.sms, true);
    final status = await native.captureStatus();
    expect(status.sms.permissionGranted, isTrue, reason: 'run: adb shell pm grant app.trace.money android.permission.RECEIVE_SMS');

    final before = (await native.outboxLog(50)).map((e) => e.id).toSet();

    // 3. The script sends: adb emu sms send VM-HDFCBK "Rs 250.00 debited from A/c XX1234 ..."
    //    Wait up to 90 s for a new acked row from VM-HDFCBK.
    OutboxEntry? landed;
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      native.syncNow();
      final log = await native.outboxLog(50);
      landed = log.where((e) => !before.contains(e.id) && e.sender.contains('HDFCBK') && e.localStatus == 'acked').firstOrNull;
      if (landed != null) break;
    }
    expect(landed, isNotNull, reason: 'no acked capture within 90 s');
    expect(landed!.amountPaise, 25000);
    expect(landed.serverStatus, isIn(['created', 'queued', 'duplicate']));

    // 4. A personal SMS never enters the outbox (script sends one from a phone number).
    await Future<void>.delayed(const Duration(seconds: 5));
    final after = await native.outboxLog(50);
    expect(after.where((e) => e.sender.startsWith('+') || RegExp(r'^\d+$').hasMatch(e.sender)), isEmpty);
  });
}

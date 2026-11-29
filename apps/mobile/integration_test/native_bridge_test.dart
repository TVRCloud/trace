// On-device checks of the native pipeline that JVM tests can't cover:
// Pigeon wiring, Keystore-backed credentials, Room outbox, the real
// SmsReceiver + CaptureFilter, and the 401 -> "reconnect needed" path.
// No real backend or key: scripts/e2e_native.sh starts scripts/mock_backend.py
// on the host (reached as 10.0.2.2:3999), grants RECEIVE_SMS and injects SMS
// with `adb emu sms send` while this runs.
import 'package:trace_money/core/native/capture_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const server = String.fromEnvironment('E2E_SERVER', defaultValue: 'http://10.0.2.2:3999');

Future<T?> waitFor<T>(Future<T?> Function() probe, {Duration timeout = const Duration(seconds: 90)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    final v = await probe();
    if (v != null) return v;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  return null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final native = PigeonCaptureNative();
  final badKey = 'etk_${'0' * 64}'; // mock answers 401
  final goodKey = 'etk_${'1' * 64}'; // mock answers 201 created

  testWidgets('credentials: https enforced, only last 4 readable', (tester) async {
    await expectLater(native.setCredentials('http://example.com', badKey), throwsA(anything));
    await expectLater(native.setCredentials('https://example.com', 'not-a-key'), throwsA(anything));
    await native.setCredentials(server, badKey); // debug build: 10.0.2.2 cleartext allowed
    final s = await native.credentialStatus();
    expect(s.connected, isTrue);
    expect(s.keyLast4, '0000');
    expect(s.host, '10.0.2.2');
  });

  testWidgets('settings round-trip through Pigeon', (tester) async {
    await native.setSenderAllowlist(['hdfcbk', ' ']);
    expect(await native.senderAllowlist(), ['HDFCBK']);
    await native.setBankApps(['com.snapwork.hdfc']);
    expect(await native.bankApps(), ['com.snapwork.hdfc']);
    expect(await native.listInstalledApps(), isNotEmpty);
  });

  testWidgets('bank SMS captured, personal + OTP dropped, 401 -> reconnect, new key -> acked', (tester) async {
    await native.toggleChannel(CaptureChannel.sms, true);
    final st = await native.captureStatus();
    expect(st.sms.enabled, isTrue);
    expect(st.sms.permissionGranted, isTrue, reason: 'script grants RECEIVE_SMS');

    // Script sends one bank SMS and one personal SMS after this test starts.
    final row = await waitFor(() async {
      final log = await native.outboxLog(20);
      return log.where((e) => e.sender == 'VM-HDFCBK').firstOrNull;
    });
    expect(row, isNotNull, reason: 'bank SMS never reached the outbox');
    expect(row!.amountPaise, 25000);
    expect(row.direction, 'debit');

    // The server rejects the key: the worker must stop and flag reconnect.
    native.syncNow();
    final reconnect = await waitFor(() async => (await native.captureStatus()).reconnectNeeded ? true : null);
    expect(reconnect, isTrue, reason: '401 did not set reconnect-needed');
    final after = (await native.outboxLog(20)).firstWhere((e) => e.id == row.id);
    expect(after.localStatus, 'ready', reason: 'row kept for after reconnect');

    // Replacing the key clears reconnect and re-kicks the worker: the same
    // row is uploaded and acked.
    await native.setCredentials(server, goodKey);
    final acked = await waitFor(() async {
      final e = (await native.outboxLog(20)).firstWhere((x) => x.id == row.id);
      return e.localStatus == 'acked' ? e : null;
    });
    expect(acked, isNotNull, reason: 'row not acked after reconnect');
    expect(acked!.serverStatus, 'created');
    expect(acked.transactionId, isNotNull);
    expect((await native.captureStatus()).reconnectNeeded, isFalse);
    expect((await native.captureStatus()).pendingCount, 0);

    final log = await native.outboxLog(50);
    expect(log.where((e) => RegExp(r'^\+?\d+$').hasMatch(e.sender)), isEmpty, reason: 'personal SMS must never be stored');
    expect(log.where((e) => e.sender == 'VM-HDFCBK'), hasLength(1), reason: 'OTP from a bank sender must be dropped');

    // Clean up so a later real run starts fresh.
    await native.toggleChannel(CaptureChannel.sms, false);
    await native.clearCredentials();
    expect((await native.credentialStatus()).connected, isFalse);
  });
}

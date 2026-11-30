import 'dart:convert';

import 'package:trace_money/core/update.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/core/native/alerts_native.dart';
import 'package:trace_money/core/native/widget_native.dart';

class FakeNative implements CaptureNative {
  FakeNative({
    this.connected = true,
    this.smsEnabled = false,
    this.smsGranted = false,
    this.notificationEnabled = false,
    this.notificationGranted = false,
    this.reconnectNeeded = false,
    this.pending = 0,
    List<OutboxEntry>? log,
    this.manufacturer = 'xiaomi',
  }) : log = log ?? [];

  bool connected;
  bool smsEnabled;
  bool smsGranted;
  bool notificationEnabled;
  bool notificationGranted;
  bool reconnectNeeded;
  int pending;

  /// True once a sync has gone through, so a test can end with nothing waiting.
  bool syncClearsPending = false;
  bool batteryIgnored = false;
  List<OutboxEntry> log;
  String manufacturer;
  List<String> allowlist = ['HDFCBK'];
  List<String> banks = ['com.snapwork.hdfc'];
  final calls = <String>[];
  String? storedUrl;
  String? storedKey;

  @override
  Future<void> setCredentials(String serverUrl, String apiKey) async {
    calls.add('setCredentials');
    storedUrl = serverUrl;
    storedKey = apiKey;
    connected = true;
  }

  @override
  Future<void> clearCredentials() async {
    calls.add('clearCredentials');
    connected = false;
  }

  @override
  Future<CredentialStatus> credentialStatus() async => CredentialStatus(
        connected: connected,
        reconnectNeeded: reconnectNeeded,
        keyLast4: connected ? 'a91f' : null,
        host: connected ? 'money.example.com' : null,
        serverUrl: connected ? 'https://money.example.com' : null,
      );

  @override
  Future<AuthHeader?> authHeader() async =>
      connected ? AuthHeader(baseUrl: 'https://money.example.com', authorization: 'Bearer etk_test') : null;

  @override
  Future<CaptureStatus> captureStatus() async => CaptureStatus(
        sms: ChannelStatus(enabled: smsEnabled, permissionGranted: smsGranted),
        notification: ChannelStatus(enabled: notificationEnabled, permissionGranted: notificationGranted),
        pendingCount: pending,
        reconnectNeeded: reconnectNeeded,
        batteryOptimizationIgnored: batteryIgnored,
        manufacturer: manufacturer,
        skippedNotPayment: 0,
        skippedOtp: 0,
        skippedSender: 0,
        lastSyncMillis: DateTime(2026, 9, 26, 12).millisecondsSinceEpoch,
      );

  @override
  Future<List<OutboxEntry>> outboxLog(int limit) async => log.take(limit).toList();

  /// Message text by capture id (the Review preview), and the unmatched log.
  final Map<String, String> messages = {};
  final List<KeptMessage> unmatched = [];
  @override
  Future<String?> messageText(String captureId) async => messages[captureId];
  @override
  Future<void> forgetMessage(String captureId) async {
    calls.add('forget:$captureId');
    messages.remove(captureId);
  }

  @override
  Future<List<KeptMessage>> unmatchedMessages(int limit) async => unmatched.take(limit).toList();
  @override
  Future<int> clearUnmatchedMessages() async {
    calls.add('clearUnmatched');
    final n = unmatched.length;
    unmatched.clear();
    return n;
  }

  @override
  Future<void> toggleChannel(CaptureChannel channel, bool enabled) async {
    calls.add('toggle:${channel.name}:$enabled');
    if (channel == CaptureChannel.sms) {
      smsEnabled = enabled;
    } else {
      notificationEnabled = enabled;
    }
  }

  bool grantSms = true;
  @override
  Future<bool> requestSmsPermission() async {
    calls.add('requestSmsPermission');
    smsGranted = grantSms;
    return grantSms;
  }

  @override
  Future<void> openNotificationListenerSettings() async => calls.add('openNotificationListenerSettings');

  @override
  Future<List<InstalledApp>> listInstalledApps() async => [
        InstalledApp(packageName: 'com.snapwork.hdfc', label: 'HDFC Bank', selected: true),
        InstalledApp(packageName: 'com.phonepe.app', label: 'PhonePe', selected: false),
        InstalledApp(packageName: 'com.whatsapp', label: 'WhatsApp', selected: false),
      ];

  @override
  Future<List<String>> bankApps() async => banks;

  @override
  Future<void> setBankApps(List<String> packageNames) async => banks = packageNames;

  @override
  Future<List<String>> senderAllowlist() async => allowlist;

  @override
  Future<void> setSenderAllowlist(List<String> senders) async => allowlist = senders;

  bool genericSenders = false;
  @override
  Future<bool> senderGenericEnabled() async => genericSenders;

  @override
  Future<void> setSenderGenericEnabled(bool enabled) async => genericSenders = enabled;

  /// Reversible stand-in for the Keystore cipher.
  bool cacheCryptoBroken = false;
  @override
  Future<String> encryptCache(String plain) async {
    if (cacheCryptoBroken) throw Exception('keystore unavailable');
    return 'enc:${base64.encode(utf8.encode(plain))}';
  }

  @override
  Future<String> decryptCache(String blob) async {
    if (cacheCryptoBroken || !blob.startsWith('enc:')) throw Exception('cannot decrypt');
    return utf8.decode(base64.decode(blob.substring(4)));
  }

  @override
  Future<void> openBatteryOptimizationSettings() async => calls.add('battery');

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    if (syncClearsPending) pending = 0;
  }
}

OutboxEntry entry({
  required String id,
  CaptureChannel channel = CaptureChannel.sms,
  String sender = 'VM-HDFCBK',
  String local = 'acked',
  String? server = 'created',
  String? reason,
  int? amount = 25000,
  String direction = 'debit',
}) =>
    OutboxEntry(
      id: id,
      channel: channel,
      sender: sender,
      localStatus: local,
      receivedAtMillis: DateTime(2026, 9, 26, 12, 4).millisecondsSinceEpoch,
      attempts: 1,
      amountPaise: amount,
      direction: direction,
      serverStatus: server,
      serverReason: reason,
    );


/// Records what the update flow asks the platform to do.
class FakeUpdateNative implements UpdateNative {
  FakeUpdateNative({this.canInstall = true, this.error});
  bool canInstall;
  String? error;
  final calls = <String>[];
  String path = '/tmp/does-not-exist/update.apk';

  @override
  Future<bool> canInstallPackages() async => canInstall;
  @override
  Future<void> openInstallPermissionSettings() async => calls.add('openSettings');
  @override
  Future<String> prepareUpdateFile() async {
    calls.add('prepare');
    return path;
  }

  @override
  Future<void> installUpdate(String p) async => calls.add('install:$p');
  @override
  Future<int> clearUpdateFiles() async {
    calls.add('clear');
    return 0;
  }

  @override
  Future<String?> takeInstallError() async {
    final e = error;
    error = null;
    return e;
  }
}

/// Stand-in for the widget bridge: records what the app sent, like [FakeNative] does for capture.
class FakeWidgetNative implements WidgetNative {
  final calls = <String>[];
  final updates = <WidgetData>[];
  WidgetData? stored;
  final recentUpdates = <WidgetRecentData>[];
  final monthUpdates = <WidgetMonthData>[];
  WidgetRecentData? storedRecent;
  WidgetMonthData? storedMonth;
  bool? hidden;
  String? launchAction;

  @override
  Future<void> update(WidgetData data) async {
    calls.add('update');
    updates.add(data);
    stored = data;
    hidden = data.hidden;
  }

  @override
  Future<void> updateRecent(WidgetRecentData data) async {
    calls.add('updateRecent');
    recentUpdates.add(data);
    storedRecent = data;
  }

  @override
  Future<void> updateMonth(WidgetMonthData data) async {
    calls.add('updateMonth');
    monthUpdates.add(data);
    storedMonth = data;
  }

  /// What `spentTier` answers: the biggest Spent layout placed.
  int tier = 0;

  @override
  Future<int> spentTier() async => tier;

  @override
  Future<void> setFlags({required bool hidden}) async {
    calls.add('setFlags');
    this.hidden = hidden;
  }

  @override
  Future<void> clear() async {
    calls.add('clear');
    stored = null;
    storedRecent = null;
    storedMonth = null;
  }

  @override
  Future<String?> takeLaunchAction() async {
    calls.add('takeLaunchAction');
    final a = launchAction;
    launchAction = null;
    return a;
  }
}

/// Stand-in for the alerts bridge: records what the app asked and plays the phone's permission answer.
class FakeAlertsNative implements AlertsNative {
  FakeAlertsNative({this.allow = true});

  /// What the phone says to the permission prompt.
  bool allow;
  bool on = false;
  String? launchAction;
  final calls = <String>[];

  @override
  Future<bool> isEnabled() async {
    calls.add('isEnabled');
    return on && allow;
  }

  @override
  Future<bool> setEnabled(bool value) async {
    calls.add('setEnabled($value)');
    on = value && allow;
    return on;
  }

  @override
  Future<String?> takeLaunchAction() async {
    final a = launchAction;
    launchAction = null;
    return a;
  }
}

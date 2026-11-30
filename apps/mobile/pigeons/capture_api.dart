// Typed bridge between the Flutter UI and the native capture pipeline.
// Regenerate with:
//   dart run pigeon --input pigeons/capture_api.dart
//
// Rules this API encodes:
//  - The API key goes in through setCredentials and never comes back out in
//    full: credentialStatus only returns the last 4 characters and the host.
//  - authHeader() hands out a ready-made "Bearer ..." value for one review
//    API request. Dart must not store or log it.
//  - Capture and upload run entirely in Kotlin; Dart only reads status and
//    flips switches.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/native/capture_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/com/trace/app/capture/CaptureApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.trace.app.capture',
      errorClassName: 'CaptureFlutterError',
    ),
    swiftOut: 'ios/Runner/CaptureApi.g.swift',
    swiftOptions: SwiftOptions(),
    dartPackageName: 'expense_companion',
  ),
)
enum CaptureChannel { sms, notification }

class CredentialStatus {
  CredentialStatus({
    required this.connected,
    required this.reconnectNeeded,
    this.keyLast4,
    this.host,
    this.serverUrl,
  });

  bool connected;
  bool reconnectNeeded;

  /// Last 4 characters of the API key, for display ("…a91f").
  String? keyLast4;
  String? host;

  /// Full server base URL (not secret), e.g. https://money.example.com
  String? serverUrl;
}

class ChannelStatus {
  ChannelStatus({required this.enabled, required this.permissionGranted});

  /// The user switched this channel on in Settings.
  bool enabled;

  /// The OS permission / special access is currently granted.
  bool permissionGranted;
}

class CaptureStatus {
  CaptureStatus({
    required this.sms,
    required this.notification,
    required this.pendingCount,
    required this.reconnectNeeded,
    required this.batteryOptimizationIgnored,
    required this.manufacturer,
    required this.skippedNotPayment,
    required this.skippedOtp,
    required this.skippedSender,
    this.lastSyncMillis,
  });

  ChannelStatus sms;
  ChannelStatus notification;

  /// Outbox rows not yet acknowledged by the server (held + waiting).
  int pendingCount;
  int? lastSyncMillis;
  bool reconnectNeeded;
  bool batteryOptimizationIgnored;

  /// Build.MANUFACTURER, lower-cased (for OEM battery guidance).
  String manufacturer;

  /// Messages the on-device filter skipped, by reason (counts only; the
  /// text of a skipped message is never kept).
  int skippedNotPayment;
  int skippedOtp;
  int skippedSender;
}

/// One outbox row as the status log shows it. Never carries raw text.
class OutboxEntry {
  OutboxEntry({
    required this.id,
    required this.channel,
    required this.sender,
    required this.localStatus,
    required this.receivedAtMillis,
    required this.attempts,
    this.amountPaise,
    this.direction,
    this.serverStatus,
    this.serverReason,
    this.transactionId,
    this.captureId,
    this.ackedAtMillis,
  });

  String id;
  CaptureChannel channel;

  /// DLT sender ("VM-HDFCBK") or bank app label.
  String sender;

  /// held | ready | acked | merged_into_sms | failed
  String localStatus;
  int receivedAtMillis;
  int attempts;
  int? amountPaise;

  /// debit | credit
  String? direction;

  /// Server ingest status: created | updated | queued | pending | duplicate | ignored
  String? serverStatus;
  String? serverReason;
  String? transactionId;
  String? captureId;
  int? ackedAtMillis;
}

/// A message kept on the phone only, for the Review preview and the unmatched log. It is never uploaded; the text
/// is encrypted at rest and wiped when the item is resolved (Review) or after 90 days (unmatched log).
class KeptMessage {
  KeptMessage({
    required this.id,
    required this.channel,
    required this.sender,
    required this.receivedAtMillis,
    required this.text,
    this.serverReason,
  });

  /// The outbox row id, which is also the capture's id on the server.
  String id;
  CaptureChannel channel;
  String sender;
  int receivedAtMillis;
  String text;

  /// Why the server put it in Review, when it said.
  String? serverReason;
}

class InstalledApp {
  InstalledApp({
    required this.packageName,
    required this.label,
    required this.selected,
  });

  String packageName;
  String label;
  bool selected;
}

class AuthHeader {
  AuthHeader({required this.baseUrl, required this.authorization});

  String baseUrl;

  /// "Bearer etk_..." for a single request. Never store or log.
  String authorization;
}

@HostApi()
abstract class CaptureHostApi {
  /// Stores URL + key in Keystore-backed encrypted prefs and clears any
  /// "reconnect needed" state. Throws if the URL is not https (debug builds
  /// also accept http://10.0.2.2).
  @async
  void setCredentials(String serverUrl, String apiKey);

  @async
  void clearCredentials();

  @async
  CredentialStatus credentialStatus();

  @async
  AuthHeader? authHeader();

  @async
  CaptureStatus captureStatus();

  @async
  List<OutboxEntry> outboxLog(int limit);

  /// The text of the message behind a Review item (its capture id), or null once it was wiped, resolved or lost.
  @async
  String? messageText(String captureId);

  /// The person resolved or discarded the Review item: wipe its text (the unmatched log keeps its own copy).
  @async
  void forgetMessage(String captureId);

  /// Messages no parser format matched, newest first, with their text. Stays on the phone.
  @async
  List<KeptMessage> unmatchedMessages(int limit);

  /// Empties the unmatched log. Returns how many messages went.
  @async
  int clearUnmatchedMessages();

  /// Enables/disables the receiver/listener component. Does not request any
  /// permission itself.
  @async
  void toggleChannel(CaptureChannel channel, bool enabled);

  /// Shows the OS RECEIVE_SMS prompt. Returns whether it was granted.
  @async
  bool requestSmsPermission();

  /// Opens the system "Notification access" screen for this app.
  void openNotificationListenerSettings();

  @async
  List<InstalledApp> listInstalledApps();

  @async
  List<String> bankApps();

  @async
  void setBankApps(List<String> packageNames);

  @async
  List<String> senderAllowlist();

  @async
  void setSenderAllowlist(List<String> senders);

  /// Whether any "XX-NAME" header is accepted, not only known banks and the
  /// allowlist. Off by default: a header is trivial to spoof.
  @async
  bool senderGenericEnabled();

  @async
  void setSenderGenericEnabled(bool enabled);

  /// Encrypts [plain] with a non-exportable Keystore key kept for the Home
  /// cache (separate from the capture key). Returns base64.
  @async
  String encryptCache(String plain);

  /// Reverse of [encryptCache]. Throws if the blob is damaged or the key is
  /// gone; callers treat that as "nothing cached".
  @async
  String decryptCache(String blob);

  void openBatteryOptimizationSettings();

  /// Kicks the upload worker (network constraint still applies).
  void syncNow();
}

@FlutterApi()
abstract class CaptureEventsApi {
  /// Called when an outbox row changes (new capture, server ack). The UI
  /// refreshes its log; only acked rows animate in.
  void onOutboxChanged();
}

import 'capture_api.g.dart';

export 'capture_api.g.dart'
    show
        CaptureChannel,
        CaptureStatus,
        ChannelStatus,
        CredentialStatus,
        InstalledApp,
        OutboxEntry,
        KeptMessage,
        AuthHeader;

/// Seam over the Pigeon host API so widgets and tests don't depend on the
/// platform channel directly.
abstract class CaptureNative {
  Future<void> setCredentials(String serverUrl, String apiKey);
  Future<void> clearCredentials();
  Future<CredentialStatus> credentialStatus();
  Future<AuthHeader?> authHeader();
  Future<CaptureStatus> captureStatus();
  Future<List<OutboxEntry>> outboxLog(int limit);

  /// The text of the message behind a Review item (its capture id). Phone only; null once wiped.
  Future<String?> messageText(String captureId);
  Future<void> forgetMessage(String captureId);

  /// Messages no parser format matched, newest first. Phone only, never uploaded.
  Future<List<KeptMessage>> unmatchedMessages(int limit);
  Future<int> clearUnmatchedMessages();
  Future<void> toggleChannel(CaptureChannel channel, bool enabled);
  Future<bool> requestSmsPermission();
  Future<void> openNotificationListenerSettings();
  Future<List<InstalledApp>> listInstalledApps();
  Future<List<String>> bankApps();
  Future<void> setBankApps(List<String> packageNames);
  Future<List<String>> senderAllowlist();
  Future<void> setSenderAllowlist(List<String> senders);
  Future<bool> senderGenericEnabled();
  Future<void> setSenderGenericEnabled(bool enabled);
  Future<String> encryptCache(String plain);
  Future<String> decryptCache(String blob);
  Future<void> openBatteryOptimizationSettings();
  Future<void> syncNow();
}

class PigeonCaptureNative implements CaptureNative {
  PigeonCaptureNative([CaptureHostApi? api]) : _api = api ?? CaptureHostApi();
  final CaptureHostApi _api;

  @override
  Future<void> setCredentials(String serverUrl, String apiKey) =>
      _api.setCredentials(serverUrl, apiKey);
  @override
  Future<void> clearCredentials() => _api.clearCredentials();
  @override
  Future<CredentialStatus> credentialStatus() => _api.credentialStatus();
  @override
  Future<AuthHeader?> authHeader() => _api.authHeader();
  @override
  Future<CaptureStatus> captureStatus() => _api.captureStatus();
  @override
  Future<List<OutboxEntry>> outboxLog(int limit) => _api.outboxLog(limit);
  @override
  Future<String?> messageText(String captureId) => _api.messageText(captureId);
  @override
  Future<void> forgetMessage(String captureId) => _api.forgetMessage(captureId);
  @override
  Future<List<KeptMessage>> unmatchedMessages(int limit) => _api.unmatchedMessages(limit);
  @override
  Future<int> clearUnmatchedMessages() => _api.clearUnmatchedMessages();
  @override
  Future<void> toggleChannel(CaptureChannel channel, bool enabled) =>
      _api.toggleChannel(channel, enabled);
  @override
  Future<bool> requestSmsPermission() => _api.requestSmsPermission();
  @override
  Future<void> openNotificationListenerSettings() =>
      _api.openNotificationListenerSettings();
  @override
  Future<List<InstalledApp>> listInstalledApps() => _api.listInstalledApps();
  @override
  Future<List<String>> bankApps() => _api.bankApps();
  @override
  Future<void> setBankApps(List<String> packageNames) =>
      _api.setBankApps(packageNames);
  @override
  Future<List<String>> senderAllowlist() => _api.senderAllowlist();
  @override
  Future<void> setSenderAllowlist(List<String> senders) =>
      _api.setSenderAllowlist(senders);
  @override
  Future<bool> senderGenericEnabled() => _api.senderGenericEnabled();
  @override
  Future<void> setSenderGenericEnabled(bool enabled) =>
      _api.setSenderGenericEnabled(enabled);
  @override
  Future<String> encryptCache(String plain) => _api.encryptCache(plain);
  @override
  Future<String> decryptCache(String blob) => _api.decryptCache(blob);
  @override
  Future<void> openBatteryOptimizationSettings() =>
      _api.openBatteryOptimizationSettings();
  @override
  Future<void> syncNow() => _api.syncNow();
}

/// Receives "outbox changed" pushes from Kotlin.
class OutboxEvents implements CaptureEventsApi {
  OutboxEvents(this._onChanged);
  final void Function() _onChanged;

  void register() => CaptureEventsApi.setUp(this);

  @override
  void onOutboxChanged() => _onChanged();
}

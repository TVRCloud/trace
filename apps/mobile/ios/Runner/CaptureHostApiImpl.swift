import CryptoKit
import Flutter
import Foundation
import Security

/// The iOS side of `CaptureHostApi` (`pigeons/capture_api.dart`).
///
/// iOS cannot read SMS or other apps' notifications, so everything about capture answers "nothing here". What the app
/// still needs from this bridge is the same as on Android: keep the server URL and API key out of Dart (Keychain, the
/// key never comes back in full) and encrypt the Home cache with a key that stays on this phone.
final class CaptureHostApiImpl: CaptureHostApi {
  private enum Account {
    /// The URL and the key as one item, so a failed write can never leave a new server with the old key.
    static let credentials = "credentials"
    static let cacheKey = "cache_key"
  }

  private static let installMarker = "capture.installMarker.v1"

  init() {
    // The Keychain outlives the app: after a delete and reinstall the old key would still be there. Android drops it
    // with the app, so the first run of a fresh install starts with nothing, too.
    let defaults = UserDefaults.standard
    if !defaults.bool(forKey: Self.installMarker) {
      KeychainStore.deleteAll()
      defaults.set(true, forKey: Self.installMarker)
    }
  }

  // MARK: Credentials

  func setCredentials(serverUrl: String, apiKey: String) async throws {
    let url = try ServerUrl.normalize(serverUrl)
    let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard ServerUrl.isValidKey(key) else {
      throw PigeonError(code: "invalid-key", message: "That is not an API key from this app's web settings", details: nil)
    }
    let data = try JSONEncoder().encode(StoredCredentials(url: url, key: key))
    try KeychainStore.set(Account.credentials, data)
  }

  func clearCredentials() async throws {
    KeychainStore.delete(Account.credentials)
  }

  func credentialStatus() async throws -> CredentialStatus {
    guard let saved = storedCredentials() else {
      return CredentialStatus(connected: false, reconnectNeeded: false)
    }
    return CredentialStatus(
      connected: true,
      reconnectNeeded: false,
      keyLast4: String(saved.key.suffix(4)),
      host: URL(string: saved.url)?.host,
      serverUrl: saved.url
    )
  }

  func authHeader() async throws -> AuthHeader? {
    guard let saved = storedCredentials() else { return nil }
    return AuthHeader(baseUrl: saved.url, authorization: "Bearer \(saved.key)")
  }

  private func storedCredentials() -> StoredCredentials? {
    guard let data = KeychainStore.get(Account.credentials) else { return nil }
    return try? JSONDecoder().decode(StoredCredentials.self, from: data)
  }

  // MARK: Home cache

  func encryptCache(plain: String) async throws -> String {
    let sealed = try AES.GCM.seal(Data(plain.utf8), using: try cacheKey())
    guard let combined = sealed.combined else {
      throw PigeonError(code: "cache", message: "Could not seal the cache", details: nil)
    }
    return combined.base64EncodedString()
  }

  func decryptCache(blob: String) async throws -> String {
    // A damaged blob or a lost key is "nothing cached" to the caller; it only needs to throw.
    guard let data = Data(base64Encoded: blob), let key = existingCacheKey() else {
      throw PigeonError(code: "cache", message: "The saved copy cannot be read", details: nil)
    }
    do {
      let box = try AES.GCM.SealedBox(combined: data)
      let plain = try AES.GCM.open(box, using: key)
      guard let text = String(data: plain, encoding: .utf8) else {
        throw PigeonError(code: "cache", message: "The saved copy cannot be read", details: nil)
      }
      return text
    } catch {
      throw PigeonError(code: "cache", message: "The saved copy cannot be read", details: nil)
    }
  }

  private func existingCacheKey() -> SymmetricKey? {
    KeychainStore.get(Account.cacheKey).map { SymmetricKey(data: $0) }
  }

  /// Two calls at once on an empty Keychain must not each make a key: the second would replace the first and the
  /// copy sealed with the lost key could never be read.
  private let cacheKeyLock = NSLock()

  private func cacheKey() throws -> SymmetricKey {
    cacheKeyLock.lock()
    defer { cacheKeyLock.unlock() }
    if let key = existingCacheKey() { return key }
    let key = SymmetricKey(size: .bits256)
    try KeychainStore.set(Account.cacheKey, key.withUnsafeBytes { Data($0) })
    return key
  }

  // MARK: No capture on iOS

  func captureStatus() async throws -> CaptureStatus {
    let off = ChannelStatus(enabled: false, permissionGranted: false)
    return CaptureStatus(
      sms: off,
      notification: off,
      pendingCount: 0,
      lastSyncMillis: nil,
      reconnectNeeded: false,
      batteryOptimizationIgnored: true,
      manufacturer: "apple",
      skippedNotPayment: 0,
      skippedOtp: 0,
      skippedSender: 0
    )
  }

  func outboxLog(limit: Int64) async throws -> [OutboxEntry] { [] }
  // No capture on iOS: nothing is kept.
  func messageText(captureId: String) async throws -> String? { nil }
  func forgetMessage(captureId: String) async throws {}
  func unmatchedMessages(limit: Int64) async throws -> [KeptMessage] { [] }
  func clearUnmatchedMessages() async throws -> Int64 { 0 }
  func toggleChannel(channel: CaptureChannel, enabled: Bool) async throws {}
  func requestSmsPermission() async throws -> Bool { false }
  func openNotificationListenerSettings() throws {}
  func listInstalledApps() async throws -> [InstalledApp] { [] }
  func bankApps() async throws -> [String] { [] }
  func setBankApps(packageNames: [String]) async throws {}
  func senderAllowlist() async throws -> [String] { [] }
  func setSenderAllowlist(senders: [String]) async throws {}
  func senderGenericEnabled() async throws -> Bool { false }
  func setSenderGenericEnabled(enabled: Bool) async throws {}
  func openBatteryOptimizationSettings() throws {}
  func syncNow() throws {}
}

private struct StoredCredentials: Codable {
  let url: String
  let key: String
}

/// The server address rules `Secure.kt` applies on Android: https only, nothing after the host that carries a secret.
enum ServerUrl {
  static func normalize(_ raw: String) throws -> String {
    var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.hasSuffix("/") { trimmed.removeLast() }
    // A bare `?` or `#` would swallow the path the app adds after the address.
    if trimmed.hasSuffix("?") || trimmed.hasSuffix("#") {
      throw PigeonError(code: "invalid-url", message: "Server URL must not end with ? or #", details: nil)
    }
    guard let parts = URLComponents(string: trimmed), let host = parts.host, !host.isEmpty else {
      throw PigeonError(code: "invalid-url", message: "Server URL needs a host", details: nil)
    }
    guard parts.scheme?.lowercased() == "https" else {
      throw PigeonError(code: "invalid-url", message: "Server URL must start with https://", details: nil)
    }
    // An empty query or fragment (`https://host?`) is allowed, as on Android; one with content is not.
    if parts.user?.isEmpty == false || parts.password?.isEmpty == false || parts.query?.isEmpty == false
      || parts.fragment?.isEmpty == false
    {
      throw PigeonError(
        code: "invalid-url",
        message: "Server URL must not contain credentials, a query or a fragment",
        details: nil
      )
    }
    return trimmed
  }

  static func isValidKey(_ key: String) -> Bool {
    key.range(of: "^etk_[0-9a-f]{64}$", options: .regularExpression) != nil
  }
}

/// Generic-password items, kept on this phone only and readable once it has been unlocked after a restart (so a
/// background refresh could use them later).
enum KeychainStore {
  private static let service = "com.tvrcloud.expenseCompanion"

  private static func query(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
  }

  static func get(_ account: String) -> Data? {
    var q = query(account)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
    return out as? Data
  }

  static func set(_ account: String, _ data: Data) throws {
    let update = [kSecValueData as String: data]
    let status = SecItemUpdate(query(account) as CFDictionary, update as CFDictionary)
    if status == errSecSuccess { return }
    guard status == errSecItemNotFound else { throw failure(status) }
    var add = query(account)
    add[kSecValueData as String] = data
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let added = SecItemAdd(add as CFDictionary, nil)
    guard added == errSecSuccess else { throw failure(added) }
  }

  static func delete(_ account: String) {
    SecItemDelete(query(account) as CFDictionary)
  }

  static func deleteAll() {
    SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
  }

  private static func failure(_ status: OSStatus) -> PigeonError {
    PigeonError(code: "keychain", message: "The phone's secure storage refused (\(status))", details: nil)
  }
}

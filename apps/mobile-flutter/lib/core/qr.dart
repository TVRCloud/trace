import 'dart:convert';

/// What a scanned QR from web Settings > API keys gave us.
class ConnectPayload {
  const ConnectPayload({required this.key, this.url});
  final String key;
  final String? url;
}

final RegExp apiKeyPattern = RegExp(r'^etk_[0-9a-f]{64}$');

/// The QR is either the bare key string or JSON {"url": ..., "key": ...}.
/// Returns null when it is neither (never echo the raw payload anywhere).
ConnectPayload? parseConnectQr(String? raw) {
  final s = raw?.trim();
  if (s == null || s.isEmpty) return null;
  if (apiKeyPattern.hasMatch(s)) return ConnectPayload(key: s);
  if (s.startsWith('{')) {
    try {
      final j = jsonDecode(s);
      if (j is Map) {
        final key = (j['key'] ?? j['apiKey'])?.toString().trim();
        final url = j['url']?.toString().trim();
        if (key != null && apiKeyPattern.hasMatch(key)) {
          return ConnectPayload(key: key, url: (url == null || url.isEmpty) ? null : url);
        }
      }
    } on FormatException {
      return null;
    }
  }
  return null;
}

/// https only; debug builds may use the emulator host loopback.
String? validateServerUrl(String input, {required bool allowEmulatorCleartext}) {
  final s = input.trim();
  if (s.isEmpty) return 'Enter your server address';
  final uri = Uri.tryParse(s);
  if (uri == null || uri.host.isEmpty) return 'Enter a full address, like https://money.example.com';
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
    return 'Use just the server address, without a query or login';
  }
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && allowEmulatorCleartext && uri.host == '10.0.2.2') return null;
  return 'The address must start with https://';
}

String normalizeServerUrl(String input) {
  var s = input.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

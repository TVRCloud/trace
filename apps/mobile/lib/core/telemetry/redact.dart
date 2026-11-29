/// Keeps sensitive values out of everything sent to error tracking (ADR 0019). A Dart port of `redact` in
/// `packages/shared/src/telemetry.ts`: keep the two lists in step.
const _mask = '[redacted]';

/// Keys whose values are never sent, matched case-insensitively as a substring.
const _sensitiveParts = [
  'password',
  'passwd',
  'secret',
  'token',
  'authorization',
  'cookie',
  'session',
  'apikey',
  'api_key',
  'email',
  'phone',
  'amount',
  'balance',
  'account_number',
  'accountnumber',
  'iban',
  'dsn',
];

/// Short words matched as the whole key only (as a substring they would hit "spinner" or "fileName").
const _sensitiveExact = {'name', 'pin', 'otp', 'sms', 'body', 'card', 'upi', 'vpa', 'text', 'note', 'payee', 'merchant'};

/// Keys that are safe although they contain a sensitive word.
const _safeKeys = {'userId', 'user_id', 'requestId', 'route', 'screen', 'event', 'status', 'method', 'path', 'durationMs', 'platform', 'version', 'code', 'level'};

/// Values that look sensitive wherever they appear in text.
final _patterns = <(RegExp, String)>[
  (RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'), '[email]'),
  (RegExp(r'\b(?:Bearer|Basic)\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false), '[credential]'),
  (RegExp(r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+'), '[jwt]'),
  // A Better Auth session cookie, as sent in a Cookie header.
  (RegExp(r'(?:__Secure-)?better-auth\.[A-Za-z_]+=[^;\s]+'), '[cookie]'),
  // Card, account and phone numbers: 9+ digits, optionally spaced or dashed.
  (RegExp(r'\b\d(?:[ -]?\d){8,}\b'), '[number]'),
  (RegExp(r'\b[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}\b'), '[upi]'),
  // Rupee amounts: ₹1,234.50, Rs 349, INR 10.
  (RegExp(r'(?:₹|\bRs\.?|\bINR)\s?\d[\d,]*(?:\.\d+)?', caseSensitive: false), '[amount]'),
];

bool isSensitiveKey(String key) {
  if (_safeKeys.contains(key)) return false;
  final k = key.toLowerCase();
  return _sensitiveExact.contains(k) || _sensitiveParts.any(k.contains);
}

/// Masks sensitive-looking values in text.
String redactText(String text) {
  var out = text.length > 2048 ? '${text.substring(0, 2048)}…' : text;
  for (final (pattern, label) in _patterns) {
    out = out.replaceAll(pattern, label);
  }
  return out;
}

/// Deep copy with every sensitive key masked and sensitive-looking text replaced. Bounded (depth 6, 50 keys) so a
/// huge object cannot slow the app down.
Object? redact(Object? value, [int depth = 0]) {
  if (value == null || value is num || value is bool) return value;
  if (value is String) return redactText(value);
  if (depth >= 6) return '[depth]';
  if (value is Iterable) return [for (final v in value.take(50)) redact(v, depth + 1)];
  if (value is Map) {
    return {
      for (final e in value.entries.take(50))
        '${e.key}': isSensitiveKey('${e.key}') ? _mask : redact(e.value, depth + 1),
    };
  }
  return redactText(value.toString());
}

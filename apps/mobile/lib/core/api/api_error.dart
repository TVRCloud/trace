import 'package:dio/dio.dart';

/// Every failure from the Trace API, mapped from its error body
/// {code, message, issues?} (ADR 0016); a Retry-After header becomes
/// [retryAfterSeconds].
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.status,
    this.retryAfterSeconds,
    this.reason,
    this.requestId,
    this.details,
  });

  /// Backend codes: UNAUTHORIZED, VALIDATION_ERROR, NOT_FOUND, CONFLICT,
  /// IDEMPOTENCY_CONFLICT, RATE_LIMITED, INTERNAL_ERROR. Client-side: NETWORK,
  /// TIMEOUT, BAD_RESPONSE, NOT_CONNECTED.
  final String code;
  final String message;
  final int? status;
  final int? retryAfterSeconds;

  /// Service error code for 4xx review mutations (e.g. INVALID_STATE,
  /// NOT_CORRECTABLE).
  final String? reason;
  final String? requestId;

  /// The envelope's `error.details`, when the server sent an object (import answers `code`, `headers`, `missingColumns`).
  final Map<String, Object?>? details;

  /// The service's own code inside `details` (`RATE_UNAVAILABLE`, `RATE_OUT_OF_BAND`, `CONVERSION_FAILED`,
  /// `CURRENCY_MISMATCH` on a foreign-currency write), when it sends one.
  String? get errorCode => details?['errorCode']?.toString();

  bool get isUnauthorized => code == 'UNAUTHORIZED' || status == 401;
  bool get isRateLimited => code == 'RATE_LIMITED' || status == 429;
  bool get isNetwork => code == 'NETWORK' || code == 'TIMEOUT';

  /// A timeout: the request may have reached the server, so its result is unknown until a retry with the same id
  /// settles it. Never shown as a failure on its own.
  bool get isTimeout => code == 'TIMEOUT';

  /// 403 `SESSION_NOT_FRESH` (ADR 0015): a sensitive action needs a recent sign-in. Re-auth in place, then retry.
  bool get isSessionNotFresh => code == 'SESSION_NOT_FRESH';

  /// 409 `CONFLICT`: the row changed on another device since the edit was opened (`expectedUpdatedAt`).
  bool get isConflict => code == 'CONFLICT' || status == 409;

  /// The row as the server has it now, sent with a 409 `CONFLICT` (`current` in the error body), or null.
  Map<String, Object?>? get current {
    final c = details?['current'];
    return c is Map ? c.cast<String, Object?>() : null;
  }

  /// What the person is told when there is no key on the phone. The shared error widgets show nothing for this: a
  /// screen still on its way out after Disconnect must not flash it as an error.
  static const notConnectedMessage = 'Not signed in. Sign in first.';

  /// The fixed copy for failures the app understands, or null for anything else.
  String? get _knownMessage {
    if (isUnauthorized) return 'Your session ended. Sign in again.';
    if (isSessionNotFresh) return 'For your security, sign in again to continue.';
    if (isRateLimited) {
      final s = retryAfterSeconds;
      return s == null
          ? 'Too many requests. Try again shortly.'
          : 'Too many requests. Try again in ${s}s.';
    }
    if (isNetwork) return "Couldn't reach the server. Check your connection.";
    if (code == 'NOT_CONNECTED') return notConnectedMessage;
    if (errorCode == 'RATE_UNAVAILABLE') {
      return 'No exchange rate for that currency right now. Type the rate yourself, or try again later.';
    }
    if (errorCode == 'RATE_OUT_OF_BAND') {
      return 'That rate is far from today\'s rate. Check it, or clear it to use the server rate.';
    }
    if (reason == 'INVALID_STATE') {
      return 'This item was already handled elsewhere. Refreshing.';
    }
    if (reason == 'NOT_CORRECTABLE') {
      return "This transaction can't be corrected here. Use the web app.";
    }
    if (code == 'NOT_FOUND') return 'This item no longer exists.';
    if (code == 'IDEMPOTENCY_CONFLICT') {
      return 'That change is still being applied. Try again in a moment.';
    }
    if (code == 'INTERNAL_ERROR' || (status ?? 0) >= 500) {
      return 'The server had a problem. Try again.';
    }
    return null;
  }

  /// Short, human copy for inline status (never an alert). For a code the app does not know it falls back to the
  /// server's own message, so use [plainMessage] on a screen that has not checked what the server may say.
  String get userMessage =>
      _knownMessage ?? (message.isNotEmpty ? message : 'Something went wrong.');

  /// Like [userMessage] but never a raw server string: validation and any code the app does not know get fixed
  /// plain words. For screens that check their input before sending, where a server rejection is unexpected and
  /// its text (a schema message, an internal limit) would only confuse.
  String get plainMessage {
    final known = _knownMessage;
    if (known != null) return known;
    if (code == 'VALIDATION_ERROR') {
      return "That didn't go through. Check what you entered and try again.";
    }
    if (code == 'CONFLICT') {
      return current != null
          ? 'Changed on another device. The latest values are shown.'
          : 'That clashes with what is already saved. Refresh and try again.';
    }
    return 'Something went wrong. Try again.';
  }

  @override
  String toString() => 'ApiException($code, status: $status)';

  static ApiException fromEnvelope(
    Object? data,
    int? status, {
    int? retryAfter,
    String? requestId,
  }) {
    // Trace: { code, message, issues?, current? }.
    if (data is Map && data['code'] is String) {
      final details = <String, Object?>{
        if (data['issues'] is List) 'issues': data['issues'],
        if (data['current'] is Map) 'current': data['current'],
        if (data['details'] is Map) ...(data['details'] as Map).cast<String, Object?>(),
      };
      return ApiException(
        code: data['code'] as String,
        message: data['message']?.toString() ?? '',
        status: status,
        retryAfterSeconds: retryAfter,
        requestId: requestId ?? data['requestId']?.toString(),
        details: details.isEmpty ? null : details,
      );
    }
    // The old backend's envelope, kept so older clients and tests still map.
    if (data is Map && data['success'] == false && data['error'] is Map) {
      final e = data['error'] as Map;
      final retry = e['retryAfterSeconds'];
      return ApiException(
        code: e['code']?.toString() ?? 'UNKNOWN',
        message: e['message']?.toString() ?? '',
        status: status,
        retryAfterSeconds: retry is num ? retry.toInt() : null,
        reason: e['reason']?.toString(),
        requestId: data['requestId']?.toString() ?? requestId,
        details: e['details'] is Map
            ? (e['details'] as Map).cast<String, Object?>()
            : null,
      );
    }
    return ApiException(
      code: status == 401
          ? 'UNAUTHORIZED'
          : (status != null && status >= 500
                ? 'INTERNAL_ERROR'
                : 'BAD_RESPONSE'),
      message: '',
      status: status,
      retryAfterSeconds: retryAfter,
      requestId: requestId,
    );
  }

  /// Every path keeps the server's `x-request-id` (when an answer came back) as [requestId], so an error shown to
  /// the person carries the reference support needs (ADR 0019).
  static ApiException fromDio(DioException e) {
    final rid = requestIdOf(e.response?.headers);
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(code: 'TIMEOUT', message: '', requestId: rid);
      case DioExceptionType.connectionError:
        return ApiException(code: 'NETWORK', message: '', requestId: rid);
      case DioExceptionType.badResponse:
        return fromEnvelope(
          e.response?.data,
          e.response?.statusCode,
          retryAfter: retryAfterOf(e.response?.headers),
          requestId: rid,
        );
      default:
        final inner = e.error;
        if (inner is ApiException) return inner;
        return ApiException(
          code: 'NETWORK',
          message: '',
          status: e.response?.statusCode,
          requestId: rid,
        );
    }
  }
}

/// The server's `x-request-id` answer header, or null.
String? requestIdOf(Headers? headers) {
  final v = headers?.value('x-request-id');
  return v == null || v.isEmpty ? null : v;
}

/// Seconds from a Retry-After header, or null.
int? retryAfterOf(Headers? headers) =>
    int.tryParse(headers?.value('retry-after') ?? '');

/// The body of a 2xx answer as it is (Trace sends the resource itself, no wrapper);
/// throws the mapped [ApiException] for any other status. The old backend's
/// {success:true, data} wrapper is still unwrapped.
Object? unwrapEnvelope(Object? body, int? status, {int? retryAfter, String? requestId}) {
  if (body is Map && body['success'] == true && body.containsKey('data')) {
    return body['data'];
  }
  if (status != null && status >= 200 && status < 300) return body;
  throw ApiException.fromEnvelope(body, status, retryAfter: retryAfter, requestId: requestId);
}

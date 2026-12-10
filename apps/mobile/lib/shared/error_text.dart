import '../core/api/api_error.dart';

/// What kind of failure an error is, for picking the words and the way out (`docs/guidelines/states.md`, Errors).
enum ErrorCause {
  /// No connection, or the request timed out.
  offline,

  /// The server failed (5xx, INTERNAL_ERROR).
  server,

  /// The thing asked for is not there (404, NOT_FOUND).
  notFound,

  /// Anything else (a rejected request, a code the app does not know, a bug on the phone).
  other,
}

/// The cause of [error]; anything that is not an [ApiException] is [ErrorCause.other].
ErrorCause errorCauseOf(Object? error) {
  if (error is! ApiException) return ErrorCause.other;
  if (error.isNetwork) return ErrorCause.offline;
  if (error.code == 'NOT_FOUND' || error.status == 404) return ErrorCause.notFound;
  if (error.code == 'INTERNAL_ERROR' || (error.status ?? 0) >= 500) return ErrorCause.server;
  return ErrorCause.other;
}

/// One sentence for [error] that is safe to show anywhere: [ApiException.plainMessage] (never a raw server
/// string), or [fallback] for anything else. Every screen uses this, so the same failure reads the same way.
String errorText(Object? error, {String fallback = 'Something went wrong. Try again.'}) =>
    error is ApiException ? error.plainMessage : fallback;

/// The id support can find the failure by (the request id), or null. Never a stack trace.
String? errorReference(Object? error) {
  if (error is! ApiException) return null;
  final id = error.requestId;
  return id == null || id.isEmpty ? null : id;
}

/// True when there is simply no session (after Sign out): nothing failed, so nothing is shown.
bool isNotConnected(Object? error) => error is ApiException && error.code == 'NOT_CONNECTED';

/// The line over data that stayed on screen after a refresh failed.
String staleText(Object? error) => switch (errorCauseOf(error)) {
  ErrorCause.offline => "You're offline. Showing what was loaded.",
  ErrorCause.server => "Couldn't refresh: something went wrong on our side. Showing what was loaded.",
  _ => "Couldn't refresh. Showing what was loaded.",
};

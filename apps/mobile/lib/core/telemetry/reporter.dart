import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:sentry_flutter/sentry_flutter.dart';

import '../version.dart';
import 'redact.dart';

/// The Sentry project for this app (`trace-android` in org `trace-u6`). A DSN is public by design (ADR 0019). Builds
/// override it with `--dart-define=SENTRY_DSN=...`; an empty value turns error tracking off.
const sentryDsn = String.fromEnvironment(
  'SENTRY_DSN',
  defaultValue: 'https://6a12b6fe115e22d014a70e9046c3c4b0@o4512510134517760.ingest.de.sentry.io/4512510148345936',
);

/// Only release builds report: a debug run or a test never sends anything.
bool get telemetryOn => kReleaseMode && sentryDsn.startsWith('https://');

SentryEvent? _scrub(SentryEvent event, Hint hint) {
  // Only the user's id ever leaves the phone, never email, name or address.
  final id = event.user?.id;
  event.user = id == null ? null : SentryUser(id: id);
  event.request = null;
  final message = event.message;
  if (message != null) event.message = SentryMessage(redactText(message.formatted));
  final extra = event.extra;
  if (extra != null) event.extra = (redact(extra) as Map).cast<String, dynamic>();
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null) e.value = redactText(value);
  }
  return event;
}

Breadcrumb? _scrubCrumb(Breadcrumb? crumb, Hint hint) {
  if (crumb == null) return null;
  // Taps and navigation are useful; request URLs and bodies are not needed and may hold ids.
  if (crumb.category == 'http' || crumb.category == 'xhr') return null;
  final message = crumb.message;
  if (message != null) crumb.message = redactText(message);
  final data = crumb.data;
  if (data != null) crumb.data = (redact(data) as Map).cast<String, dynamic>();
  return crumb;
}

/// Starts error tracking before the app. Unhandled Flutter and platform errors, and native Android crashes, are
/// reported. No performance tracing, screenshots or view hierarchies: only the error, the stack and a short trail.
Future<void> initTelemetry() async {
  if (!telemetryOn) return;
  final parts = appVersion.split('+');
  await SentryFlutter.init((o) {
    o.dsn = sentryDsn;
    o.environment = 'production';
    // Matches the API's naming (api@x, web@x): the workflow tags the build the same way.
    o.release = 'android@${parts.first}';
    o.dist = parts.length > 1 ? parts[1] : null;
    o.sendDefaultPii = false;
    o.tracesSampleRate = 0;
    o.attachScreenshot = false;
    o.attachViewHierarchy = false;
    o.beforeSend = _scrub;
    o.beforeBreadcrumb = _scrubCrumb;
  });
}

/// The signed-in user's id (never email or name), or null after sign-out.
void setTelemetryUser(String? id) {
  if (!telemetryOn) return;
  Sentry.configureScope((s) => s.setUser(id == null ? null : SentryUser(id: id)));
}

/// Reports a handled error with a short label. Never throws.
void reportError(Object error, StackTrace? stack, {String? where}) {
  if (!telemetryOn) return;
  Sentry.captureException(error, stackTrace: stack, withScope: (s) {
    if (where != null) s.setTag('where', where);
  });
}

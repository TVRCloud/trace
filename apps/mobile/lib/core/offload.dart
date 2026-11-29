import 'dart:async';
import 'dart:isolate';

/// Whether [offload] really starts an isolate. Tests of widgets switch it off (a real isolate never finishes under
/// the fake clock a widget test runs in); one plain test keeps it on to prove the isolate path.
bool offloadToIsolate = true;

/// Runs [work] on another isolate so a big job (decoding or encoding a few megabytes of JSON) does not freeze the
/// screen. [work] and what it returns must be sendable between isolates: closures that capture only plain values
/// and results made of strings, numbers, lists and maps.
Future<R> offload<R>(FutureOr<R> Function() work) =>
    offloadToIsolate ? Isolate.run(work) : Future.sync(work);

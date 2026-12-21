import 'dart:async';

/// Collects what the API writes made inside one scope changed, so a save of several writes, a whole pending-list flush
/// or a Review send refreshes once at the end instead of once per write. Carried in a zone value (like
/// `WriteRecorder`); the API client copies it into each request's `extra` because Dio's interceptors do not run in the
/// caller's zone. No dependencies, so the API client may import it.
class WriteBatch {
  static const _zoneKey = #traceWriteBatch;

  /// The `RequestOptions.extra` key the API client stores the open batch under.
  static const extraKey = 'traceWriteBatch';

  /// The batch open in this zone, or null. A batch that has ended is not open: a timer or a follow-up run started
  /// inside a scope keeps its zone, and must open a batch of its own.
  static WriteBatch? get current {
    final b = Zone.current[_zoneKey] as WriteBatch?;
    return b == null || b._closed ? null : b;
  }

  bool _closed = false;

  /// False once the scope has ended: a late write must refresh on its own, not add to a batch nobody will read.
  bool get isOpen => !_closed;

  final Set<String> resources = {};

  void add(Iterable<String> r) => resources.addAll(r);

  /// Runs [body] with a batch open and hands what it collected to [onDone] when it ends (also when it throws). Inside
  /// a batch already open, [body] just joins it: only the outermost scope ends the round.
  static Future<T> scope<T>(Future<T> Function() body, void Function(Set<String> resources) onDone) async {
    if (current != null) return body();
    final batch = WriteBatch();
    try {
      return await runZoned(body, zoneValues: {_zoneKey: batch});
    } finally {
      batch._closed = true;
      if (batch.resources.isNotEmpty) onDone({...batch.resources});
    }
  }
}

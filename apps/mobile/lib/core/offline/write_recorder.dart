import 'dart:async';
import 'dart:convert';

/// One write as it went (or would go) to the server: enough to send it again later, byte for byte the same.
class RecordedWrite {
  const RecordedWrite({
    required this.method,
    required this.path,
    this.body,
    this.idempotencyKey,
    this.headers,
  });

  final String method;
  final String path;

  /// The JSON body as a map or list (a body that was already JSON text is decoded), or null.
  final Object? body;
  final String? idempotencyKey;

  /// Extra request headers (the edit's `X-Base-Updated-At`), sent again as they were.
  final Map<String, String>? headers;

  Map<String, Object?> toJson() => {
    'method': method,
    'path': path,
    'body': body,
    'idempotencyKey': idempotencyKey,
    'headers': headers,
  };

  static RecordedWrite fromJson(Map<String, Object?> j) => RecordedWrite(
    method: j['method']! as String,
    path: j['path']! as String,
    body: j['body'],
    idempotencyKey: j['idempotencyKey'] as String?,
    headers: (j['headers'] as Map?)?.map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
  );
}

/// Watches the writes made inside [run] (through `ReviewApi`), so the save helper can queue exactly what a sheet sent
/// when the connection is gone, and so every try of the same save reuses one Idempotency-Key per write (the API does not read it; a retry is safe by the id, `X-Base-Updated-At` or `X-Occurrence` the write carries). Carried in a
/// zone value: the sheets and API classes need no change to be recorded.
class WriteRecorder {
  static const _zoneKey = #traceWriteRecorder;

  /// The recorder of the save running in this zone, or null outside one.
  static WriteRecorder? get current => Zone.current[_zoneKey] as WriteRecorder?;

  final List<RecordedWrite> _writes = [];
  final Map<String, String> _keys = {};

  /// The writes of the last try, in the order they were sent.
  List<RecordedWrite> get writes => List.unmodifiable(_writes);

  /// Runs one try of the save. The list is cleared first: a retry sends the same writes again.
  Future<T> run<T>(Future<T> Function() body) {
    _writes.clear();
    return runZoned(body, zoneValues: {_zoneKey: this});
  }

  /// The key a write to [method] [path] carries on every try (made once by [make]).
  String keyFor(String method, String path, String Function() make) =>
      _keys.putIfAbsent('$method $path', make);

  void record(
    String method,
    String path,
    Object? body,
    String? idempotencyKey, [
    Map<String, String>? headers,
  ]) {
    Object? decoded = body;
    if (body is String) {
      try {
        decoded = jsonDecode(body);
      } on FormatException {
        decoded = null;
      }
    }
    _writes.add(
      RecordedWrite(
        method: method,
        path: path,
        body: decoded,
        idempotencyKey: idempotencyKey,
        headers: headers,
      ),
    );
  }
}

/// True when every field [sent] in a write already has that value in [current] (the row the server answered a 409
/// with): the earlier try went through and only its answer was lost, so the write is settled, not a conflict.
/// The server makes the same check itself (`alreadyApplied`, ADR 0032); this covers an older server.
bool sentMatchesCurrent(Object? sent, Map<String, Object?>? current) {
  if (sent is! Map || current == null) return false;
  for (final e in sent.entries) {
    if (!current.containsKey(e.key)) return false;
    if (!_same(e.value, current[e.key])) return false;
  }
  return true;
}

bool _same(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is Map && b is Map) {
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_same(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

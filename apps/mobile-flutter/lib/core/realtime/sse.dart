import 'dart:convert';

/// One Server-Sent Events frame.
class SseFrame {
  const SseFrame(this.event, this.data);
  final String event;
  final String data;

  @override
  String toString() => 'SseFrame($event, $data)';
}

/// Incremental SSE parser. Feed decoded text in whatever pieces the network
/// delivers; complete frames come back. Handles partial lines, CRLF / CR / LF
/// (also split across chunks), comments, and multi-line `data:`.
class SseParser {
  String _pending = '';
  bool _skipLf = false;
  String? _event;
  final List<String> _data = [];

  List<SseFrame> add(String chunk) {
    var s = chunk;
    if (_skipLf && s.isNotEmpty) {
      if (s.codeUnitAt(0) == 0x0A) s = s.substring(1);
      _skipLf = false;
    }
    if (s.isEmpty) return const [];
    s = _pending + s;
    _pending = '';
    final out = <SseFrame>[];
    var start = 0;
    var i = 0;
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x0A || c == 0x0D) {
        _line(s.substring(start, i), out);
        if (c == 0x0D) {
          if (i + 1 < s.length) {
            if (s.codeUnitAt(i + 1) == 0x0A) i++;
          } else {
            _skipLf = true;
          }
        }
        start = i + 1;
      }
      i++;
    }
    _pending = s.substring(start);
    return out;
  }

  void _line(String line, List<SseFrame> out) {
    if (line.isEmpty) {
      if (_data.isNotEmpty) {
        out.add(SseFrame(_event ?? 'message', _data.join('\n')));
      }
      _event = null;
      _data.clear();
      return;
    }
    if (line.startsWith(':')) return; // comment / keep-alive
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'event':
        _event = value;
      case 'data':
        _data.add(value);
    }
  }

  /// Parses a whole text stream into frames.
  static Stream<SseFrame> bind(Stream<String> text) {
    final p = SseParser();
    return text.expand(p.add);
  }
}

/// What the server tells the app.
sealed class RealtimeEvent {
  const RealtimeEvent();

  /// Null for frames the app does not know (ignored, forward compatible).
  static RealtimeEvent? fromFrame(SseFrame f) {
    Map<String, dynamic>? json() {
      try {
        final d = jsonDecode(f.data);
        return d is Map ? d.cast<String, dynamic>() : null;
      } on FormatException {
        return null;
      }
    }

    switch (f.event) {
      case 'ready':
        final now = json()?['now'];
        return RealtimeReady(now is num ? now.toInt() : null);
      case 'data-changed':
        final r = json()?['resource'];
        return r is String ? RealtimeDataChanged(r) : null;
      case 'ping':
        return const RealtimePing();
    }
    return null;
  }
}

class RealtimeReady extends RealtimeEvent {
  const RealtimeReady(this.now);
  final int? now;
}

class RealtimeDataChanged extends RealtimeEvent {
  const RealtimeDataChanged(this.resource);
  final String resource;
}

class RealtimePing extends RealtimeEvent {
  const RealtimePing();
}

import 'package:trace_money/features/munshi/speech_service.dart';

/// A speech recogniser a test drives by hand.
class FakeSpeech implements SpeechService {
  void Function(SpeechEvent)? out;
  int starts = 0;
  int stops = 0;
  int cancels = 0;
  bool throwOnStart = false;

  @override
  Future<void> start(void Function(SpeechEvent event) onEvent) async {
    starts++;
    if (throwOnStart) throw StateError('no recogniser');
    out = onEvent;
  }

  String _last = '';

  /// Like the plugin: stopping hands over what was heard so far as the final words.
  @override
  Future<void> stop() async {
    stops++;
    if (_last.isNotEmpty) out?.call(SpeechEvent(text: _last, isFinal: true));
  }

  @override
  Future<void> cancel() async => cancels++;

  void say(String words, {bool done = true}) {
    _last = words;
    out?.call(SpeechEvent(text: words, isFinal: done));
  }

  /// The microphone is open and hearing.
  void ready() => out?.call(const SpeechEvent(ready: true));
  void level(double v) => out?.call(SpeechEvent(level: v));
  void fail(SpeechFailure f) => out?.call(SpeechEvent(failure: f));
}

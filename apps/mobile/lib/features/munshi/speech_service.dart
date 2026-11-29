import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Why listening did not give words.
enum SpeechFailure {
  /// The microphone permission was refused.
  denied,

  /// The phone has no speech recogniser, or it could not start.
  unavailable,

  /// Nothing was said, or nothing could be made out.
  noSpeech,
  other,
}

/// One thing heard: the words so far, whether they are final, and how loud
/// the voice is (0 to 1) so the light can follow it.
class SpeechEvent {
  const SpeechEvent({this.text, this.isFinal = false, this.level, this.failure, this.ready = false});

  /// The recogniser is open and hearing: from here the person can talk.
  final bool ready;
  final String? text;
  final bool isFinal;
  final double? level;
  final SpeechFailure? failure;
}

/// The seam over the phone's speech recogniser. Tests swap it for a fake, so
/// no widget test touches the plugin.
abstract class SpeechService {
  /// Starts listening and reports through [onEvent] until a final result, a
  /// failure or [stop]. Asks for the microphone on first use.
  Future<void> start(void Function(SpeechEvent event) onEvent);

  /// Ends listening and lets the recogniser deliver what it has.
  Future<void> stop();

  /// Ends listening and drops anything heard.
  Future<void> cancel();
}

/// Android's speech recogniser through `speech_to_text`.
class PluginSpeechService implements SpeechService {
  final SpeechToText _stt = SpeechToText();
  void Function(SpeechEvent)? _out;
  var _delivered = false;

  /// Counts sessions so a late event from a cancelled one is dropped.
  var _session = 0;
  var _lastWords = '';

  /// Android's recogniser gives up after a second or two of silence, before the person has begun: listen again
  /// quietly (up to this many times) instead of showing a failure.
  static const _maxRestarts = 3;
  var _restarts = 0;

  void _emit(int session, SpeechEvent e) {
    if (session != _session) return;
    if (e.failure != null || e.isFinal) {
      if (_delivered) return;
      _delivered = true;
    }
    _out?.call(e);
  }

  void _onStatus(String status) {
    if (status == 'listening') _emit(_session, const SpeechEvent(ready: true));
  }

  void _onError(int session, SpeechRecognitionError e) {
    final m = e.errorMsg;
    final silent = m.contains('no_match') || m.contains('timeout');
    // Nothing heard yet and the recogniser quit on its own: the card is still waiting, so ask it to listen again.
    if (silent && _lastWords.isEmpty && _restarts < _maxRestarts && session == _session && !_delivered) {
      _restarts++;
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (session == _session && !_delivered) _listen(session);
      });
      return;
    }
    // The person said something and then paused: keep what was heard.
    if (silent && _lastWords.isNotEmpty) {
      _emit(session, SpeechEvent(text: _lastWords, isFinal: true));
      return;
    }
    _emit(
      session,
      SpeechEvent(
        failure: m.contains('permission')
            ? SpeechFailure.denied
            : silent
            ? SpeechFailure.noSpeech
            : SpeechFailure.other,
      ),
    );
  }

  void _onResult(int session, SpeechRecognitionResult r) {
    _lastWords = r.recognizedWords;
    _emit(session, SpeechEvent(text: r.recognizedWords, isFinal: r.finalResult));
  }

  @override
  Future<void> start(void Function(SpeechEvent event) onEvent) async {
    final session = ++_session;
    _out = onEvent;
    _delivered = false;
    _lastWords = '';
    _restarts = 0;
    try {
      final ok = await _stt.initialize(onError: (e) => _onError(_session, e), onStatus: _onStatus);
      if (!ok) {
        // initialize is false both for a refused permission and for no recogniser.
        _emit(session, SpeechEvent(failure: await _stt.hasPermission ? SpeechFailure.unavailable : SpeechFailure.denied));
        return;
      }
      await _listen(session);
    } catch (_) {
      _emit(session, const SpeechEvent(failure: SpeechFailure.unavailable));
    }
  }

  Future<void> _listen(int session) async {
    try {
      await _stt.listen(
        onResult: (r) => _onResult(session, r),
        // Android reports about -2 to 10 dB; the light wants 0 to 1.
        onSoundLevelChange: (l) {
          if (session == _session) _out?.call(SpeechEvent(level: ((l + 2) / 12).clamp(0.0, 1.0)));
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          // Dictation waits through short pauses better than search does, and its words read closer to what was said.
          listenMode: ListenMode.dictation,
          pauseFor: const Duration(seconds: 3),
          listenFor: const Duration(seconds: 40),
        ),
      );
    } catch (_) {
      _emit(session, const SpeechEvent(failure: SpeechFailure.unavailable));
    }
  }

  @override
  Future<void> stop() => _stt.stop();

  @override
  Future<void> cancel() async {
    _session++;
    _out = null;
    await _stt.cancel();
  }
}

final speechServiceProvider = Provider<SpeechService>((ref) => PluginSpeechService());

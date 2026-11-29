import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/category_style.dart';
import '../../core/prefs.dart';
import '../../shared/haptics.dart';
import 'ask_parser.dart';
import 'speech_service.dart';

/// Where Munshi is in a question.
enum MunshiPhase {
  /// Popover closed.
  closed,

  /// First time: says why the microphone is needed.
  rationale,

  /// Asked to listen; the microphone is opening (the system may be asking for permission). Words said now are lost.
  preparing,
  listening,

  /// Heard something; the answer is being worked out or shown.
  answered,

  /// Heard something that is not a question about money.
  noMatch,

  /// Listening did not give words.
  failed,
}

class MunshiState {
  const MunshiState({
    this.phase = MunshiPhase.closed,
    this.transcript = '',
    this.level = 0,
    this.query,
    this.failure,
  });

  final MunshiPhase phase;

  /// The words so far while listening, the final words after.
  final String transcript;

  /// Voice loudness, 0 to 1.
  final double level;
  final AskQuery? query;
  final SpeechFailure? failure;

  bool get open => phase != MunshiPhase.closed;
  bool get listening => phase == MunshiPhase.listening;

  /// The phone is hearing, or about to: events from the recogniser belong to the card.
  bool get hearing => phase == MunshiPhase.listening || phase == MunshiPhase.preparing;

  MunshiState copyWith({MunshiPhase? phase, String? transcript, double? level, AskQuery? query, SpeechFailure? failure}) =>
      MunshiState(
        phase: phase ?? this.phase,
        transcript: transcript ?? this.transcript,
        level: level ?? this.level,
        query: query ?? this.query,
        failure: failure ?? this.failure,
      );
}

/// Opens, listens, reads the question and holds the result. The popover only draws this state.
class MunshiController extends Notifier<MunshiState> {
  /// Counts listens so a late event from a cancelled one is ignored.
  int _turn = 0;

  // How the end of a question is found, the way Siri does it: wait as long as it takes for the person to begin, but once
  // words have come, a short silence after the last one is the end. The card answers at once; it does not wait for the
  // recogniser to finish its own sums.

  /// Silence after a question that names its time ("what did I spend today").
  static const settle = Duration(milliseconds: 1000);

  /// A little longer when no time was named yet ("what did I spend" may be about to become "... this week").
  static const settleUnranged = Duration(milliseconds: 1600);

  /// Silence after words that are not a question yet: the person may be thinking, but not for ever.
  static const settleUnparsed = Duration(milliseconds: 2000);

  /// A sound level above this (0 to 1) is a voice, not the room.
  static const voiceLevel = 0.3;

  /// Nothing was said at all after the microphone opened.
  static const quietLimit = Duration(seconds: 10);

  /// The microphone never opened: say so instead of waiting for ever.
  static const prepareLimit = Duration(seconds: 8);

  Timer? _quiet;
  Timer? _prep;
  Timer? _nothing;

  @override
  MunshiState build() {
    ref.onDispose(() {
      _quiet?.cancel();
      _prep?.cancel();
      _nothing?.cancel();
    });
    return const MunshiState();
  }

  void _stopTimers() {
    _quiet?.cancel();
    _prep?.cancel();
    _nothing?.cancel();
  }

  /// The orb was tapped: open and start listening (after the rationale the first time).
  Future<void> open() async {
    if (!ref.read(munshiRationaleProvider)) {
      state = const MunshiState(phase: MunshiPhase.rationale);
      return;
    }
    await listen();
  }

  Future<void> acceptRationale() async {
    ref.read(munshiRationaleProvider.notifier).set(true);
    await listen();
  }

  Future<void> listen() async {
    final turn = ++_turn;
    _stopTimers();
    Haptics.select();
    state = const MunshiState(phase: MunshiPhase.preparing);
    _prep = Timer(prepareLimit, () {
      if (turn == _turn && ref.mounted && state.phase == MunshiPhase.preparing) {
        ref.read(speechServiceProvider).cancel();
        state = const MunshiState(phase: MunshiPhase.failed, failure: SpeechFailure.other);
      }
    });
    try {
      await ref.read(speechServiceProvider).start((e) {
        if (turn != _turn || !ref.mounted) return;
        // A trailing sound or word from a listen that already ended (the answer is showing) is not for the card.
        if (!state.hearing) return;
        if (e.ready) {
          // The microphone is open: say so (one tick) and let them talk.
          _prep?.cancel();
          if (state.phase == MunshiPhase.preparing) {
            Haptics.select();
            state = state.copyWith(phase: MunshiPhase.listening);
            _armNothing(turn);
          }
        } else if (e.level != null) {
          // A level means it is hearing even if the status never said so.
          _prep?.cancel();
          state = state.copyWith(phase: MunshiPhase.listening, level: e.level);
          // Voice activity, as Siri reads it: a voice still going holds the end of the question off and counts as
          // someone being there, even before the recogniser has made words of it.
          if (e.level! > voiceLevel) {
            if (state.transcript.isEmpty) {
              _armNothing(turn, restart: true);
            } else {
              _watchForEnd(turn, state.transcript);
            }
          } else {
            _armNothing(turn);
          }
        } else if (e.failure != null) {
          _stopTimers();
          state = MunshiState(phase: MunshiPhase.failed, failure: e.failure);
        } else if (e.isFinal) {
          _stopTimers();
          final said = e.text ?? '';
          // "Hey Munshi" and nothing else: they are about to ask. Listen again instead of saying it was not understood.
          if (isCallNameOnly(said)) {
            unawaited(listen());
            return;
          }
          _ask(said);
        } else if (e.text != null) {
          _prep?.cancel();
          _nothing?.cancel();
          state = state.copyWith(phase: MunshiPhase.listening, transcript: e.text);
          _watchForEnd(turn, e.text!);
        }
      });
    } catch (_) {
      if (turn == _turn && ref.mounted) {
        _stopTimers();
        state = const MunshiState(phase: MunshiPhase.failed, failure: SpeechFailure.other);
      }
    }
  }

  /// Nothing said for [quietLimit] after the microphone opened ends in a message instead of listening for ever.
  /// Already running is left alone unless [restart] (a voice was heard).
  void _armNothing(int turn, {bool restart = false}) {
    if (!restart && (_nothing?.isActive ?? false)) return;
    _nothing?.cancel();
    _nothing = Timer(quietLimit, () {
      if (turn == _turn && ref.mounted && state.phase == MunshiPhase.listening && state.transcript.isEmpty) {
        ref.read(speechServiceProvider).cancel();
        state = const MunshiState(phase: MunshiPhase.failed, failure: SpeechFailure.noSpeech);
      }
    });
  }

  /// The words so far have not changed for a moment: that is the end of the question. A whole question ends sooner than
  /// half of one ("what did I spend" waits a little for a time to be named); words that are no question yet end last.
  /// Ending shows the answer at once from the words heard, and lets go of the recogniser.
  void _watchForEnd(int turn, String words) {
    _quiet?.cancel();
    final q = parseAsk(words, DateTime.now(), categories: knownCategories);
    final wait = q == null ? settleUnparsed : (q.ranged ? settle : settleUnranged);
    _quiet = Timer(wait, () {
      if (turn != _turn || !ref.mounted || state.phase != MunshiPhase.listening) return;
      _endWith(words);
    });
  }

  /// Take what was heard so far (the orb tapped while listening).
  Future<void> finish() {
    _quiet?.cancel();
    return ref.read(speechServiceProvider).stop();
  }

  /// The person chose to type: stop listening so a late result or a timeout cannot replace the field they are
  /// typing in.
  void holdForTyping() {
    _turn++;
    _stopTimers();
    ref.read(speechServiceProvider).cancel();
    state = state.copyWith(level: 0);
  }

  /// Typed instead of spoken.
  void submit(String text) => _endWith(text);

  /// Let go of the recogniser and answer from [text] now.
  void _endWith(String text) {
    _turn++;
    _stopTimers();
    ref.read(speechServiceProvider).cancel();
    _ask(text);
  }

  void _ask(String text) {
    final t = text.trim();
    if (t.isEmpty) {
      state = const MunshiState(phase: MunshiPhase.failed, failure: SpeechFailure.noSpeech);
      return;
    }
    final q = parseAsk(t, DateTime.now(), categories: knownCategories);
    if (q == null) {
      state = MunshiState(phase: MunshiPhase.noMatch, transcript: t);
      return;
    }
    Haptics.success();
    state = MunshiState(phase: MunshiPhase.answered, transcript: t, query: q);
  }

  void close() {
    _turn++;
    _stopTimers();
    ref.read(speechServiceProvider).cancel();
    state = const MunshiState();
  }
}

final munshiProvider = NotifierProvider<MunshiController, MunshiState>(MunshiController.new);

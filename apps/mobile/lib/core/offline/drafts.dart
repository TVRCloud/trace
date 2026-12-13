import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../prefs.dart';
import '../providers.dart';

/// What an open add or edit sheet holds, kept so it survives an app kill ("Restore unsaved entry?", ticket 56).
/// Encrypted with the same non-exportable Keystore key as the home cache (`CaptureNative.encryptCache`) and kept in
/// app preferences; never plain text: when the Keystore cannot encrypt, nothing is kept. Wiped on sign-out.
class DraftStore {
  DraftStore(this._ref);
  final Ref _ref;

  static const _prefix = 'draft.v1.';

  /// Drafts when there are no preferences (tests): memory only.
  final Map<String, String> _memory = {};

  /// Pending writes of [save] per key, so the last one wins.
  final Map<String, Timer> _timers = {};

  /// Bumped by [wipe]: a [saveNow] that started before a wipe must not write the old account's values after it.
  int _generation = 0;

  /// Keystore failures that mean the blob can never be read again (damaged, or its key is gone). Anything else
  /// (a busy Keystore, a channel hiccup, an IO error) may work on the next try, so the draft stays.
  static const _permanentCodes = {
    'AEADBadTagException',
    'BadPaddingException',
    'IllegalBlockSizeException',
    'KeyPermanentlyInvalidatedException',
    'UnrecoverableKeyException',
    'InvalidKeyException',
    'IllegalArgumentException',
  };

  static bool _isPermanent(Object e) =>
      e is FormatException || (e is PlatformException && _permanentCodes.contains(e.code));

  String _k(String name) => '$_prefix$name';

  /// Keeps [values] for [name] (debounced: typing writes at most every 400 ms).
  void save(String name, Map<String, Object?> values) {
    _timers[name]?.cancel();
    _timers[name] = Timer(const Duration(milliseconds: 400), () {
      _timers.remove(name);
      unawaited(saveNow(name, values));
    });
  }

  Future<void> saveNow(String name, Map<String, Object?> values) async {
    final prefs = _ref.read(prefsProvider);
    final generation = _generation;
    try {
      final blob = await _ref
          .read(captureNativeProvider)
          .encryptCache(
            jsonEncode({
              'at': DateTime.now().millisecondsSinceEpoch,
              'values': values,
            }),
          );
      if (generation != _generation) return;
      if (prefs == null) {
        _memory[name] = blob;
      } else {
        await prefs.setString(_k(name), blob);
      }
    } on Object {
      // No Keystore: keep nothing rather than plain text.
      if (generation != _generation) return;
      _memory.remove(name);
      await prefs?.remove(_k(name));
    }
  }

  /// The values kept for [name], or null.
  Future<Map<String, Object?>?> read(String name) async {
    final blob = _ref.read(prefsProvider)?.getString(_k(name)) ?? _memory[name];
    if (blob == null) return null;
    try {
      final j = jsonDecode(
        await _ref.read(captureNativeProvider).decryptCache(blob),
      );
      final v = j is Map ? j['values'] : null;
      return v is Map ? v.cast<String, Object?>() : null;
    } on Object catch (e) {
      // Only a blob that can never be read again goes; a transient Keystore failure keeps the draft for the next try.
      if (_isPermanent(e)) await clear(name);
      return null;
    }
  }

  bool has(String name) =>
      _ref.read(prefsProvider)?.getString(_k(name)) != null ||
      _memory.containsKey(name);

  /// True when any draft is kept (used to keep them through an ended session).
  bool get hasAny {
    final prefs = _ref.read(prefsProvider);
    return _memory.isNotEmpty || (prefs?.getKeys().any((k) => k.startsWith(_prefix)) ?? false);
  }

  Future<void> clear(String name) async {
    _timers.remove(name)?.cancel();
    _memory.remove(name);
    await _ref.read(prefsProvider)?.remove(_k(name));
  }

  /// Sign-out and account deletion: every draft goes.
  Future<void> wipe() async {
    _generation++;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _memory.clear();
    final prefs = _ref.read(prefsProvider);
    if (prefs == null) return;
    for (final k
        in prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await prefs.remove(k);
    }
  }
}

final draftStoreProvider = Provider<DraftStore>((ref) {
  final store = DraftStore(ref);
  ref.onDispose(() {
    for (final t in store._timers.values) {
      t.cancel();
    }
  });
  return store;
});

/// The draft name of the New entry sheet; an edit uses `txn.edit.<id>`.
const newTransactionDraft = 'txn.new';

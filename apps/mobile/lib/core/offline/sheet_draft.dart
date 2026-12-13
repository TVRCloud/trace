import 'dart:async';
import 'dart:convert';

import 'drafts.dart';

/// What the account, recurring and budget sheets share to keep an unsaved entry ("Restore unsaved entry?", ticket 56):
/// one named encrypted draft in the [DraftStore], written (debounced) as the sheet changes and cleared when it closes
/// on purpose. An app kill never closes it, so the draft survives for the next open.
class SheetDraft {
  SheetDraft(this._store, this.name);
  final DraftStore _store;

  /// `account.new`, `account.edit.<id>`, `recurring.new`, ...
  final String name;
  String _sig = '';

  /// The draft left by an earlier run (an app kill), or null.
  Future<Map<String, Object?>?> found() async => _store.has(name) ? _store.read(name) : null;

  /// Keeps [values] when [dirty] (the person typed something), unless they are what was kept last.
  void keep(Map<String, Object?> values, {required bool dirty}) {
    if (!dirty) return;
    final sig = jsonEncode(values);
    if (sig == _sig) return;
    _sig = sig;
    _store.save(name, values);
  }

  /// The sheet closed on purpose (saved, cancelled, kept for later), or "Discard" was chosen.
  void drop() {
    try {
      unawaited(_store.clear(name).catchError((Object _) {}));
    } on Object {
      // The app scope is already gone (the process is ending): nothing to clear.
    }
  }
}

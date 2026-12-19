// ignore_for_file: invalid_use_of_protected_member
// Part of the account sheet's State: it calls setState from an extension on that State.
part of 'account_sheet.dart';

extension _AccountFormSave on _AccountFormState {
  /// Runs one write through the shared save helper (retries, weak-connection words, every error caught, busy always
  /// reset). [queueable] lets a create or edit that cannot reach the server be kept for later; an archive or delete is
  /// never queued (states.md section 4). [deleting] makes "not found" a success.
  Future<void> _run(
    Future<void> Function() action, {
    bool queueable = false,
    bool deleting = false,
    VoidCallback? afterSaved,
  }) async {
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await action();
          return null;
        },
        deleting: deleting,
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<Object?>():
          Haptics.success();
          _refresh();
          afterSaved?.call();
          _replaceWaiting();
          SheetDiscardGuard.setDirty(context, false);
          setState(() => _phase = SubmitPhase.done);
          await Future<void>.delayed(doneHold(context));
          if (mounted) Navigator.of(context).pop(true);
        case SaveOffline<Object?>():
          Haptics.warn();
          setState(() {
            if (queueable) {
              _offline = result;
            } else {
              _error = "Couldn't reach the server. Check your connection and try again.";
            }
          });
        case SaveConflict<Object?>():
          Haptics.warn();
          _refresh();
          setState(() => _error = 'Changed on another device. Close this and open the account again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          Haptics.warn();
          final shareIssue = _issueAt(error, 'card.shareLimitWith');
          if (shareIssue != null) {
            setState(() {
              _shareError = shareIssue;
              _error = 'Check the shared limit.';
            });
            break;
          }
          // A bank id this server does not know (an older server's list): its own sentence.
          final bankIssue = _issueAt(error, 'institution');
          if (bankIssue != null) {
            setState(() {
              _bankError = bankIssue;
              _error = 'Check the bank.';
            });
            break;
          }
          setState(() {
            final e = error is ApiException ? error : null;
            _error = e != null && (e.status == 404 || e.code == 'NOT_FOUND')
                ? 'That account no longer exists. Pull to refresh and try again.'
                : result.message;
            // The API's own sentence for a rule it enforces (the 100 account limit, "has transactions").
            if (e != null && e.status == 409 && e.message.isNotEmpty) _error = e.message;
          });
      }
    } finally {
      if (mounted && _phase == SubmitPhase.busy) {
        setState(() {
          _phase = SubmitPhase.idle;
          _slow = false;
        });
      }
    }
  }

  void _refresh() {
    if (ref.read(accountsLoaderProvider.exists)) ref.read(accountsLoaderProvider).clear();
    ref.invalidate(managedAccountsProvider);
    ref.invalidate(accountsProvider);
    ref.read(homeProvider.notifier).refresh().ignore();
  }

  /// "Save when connection is back" for a create or edit: kept encrypted on the phone and sent later, in order (a
  /// transaction that names this new account waits for it).
  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'account',
      label: _editing ? 'Changes to $name' : 'New account $name',
      writes: offline.writes,
      draft: _draftValues(),
    );
    if (!mounted) return;
    _replaceWaiting();
    SheetDiscardGuard.setDirty(context, false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  /// A refused pending save was fixed here (saved, or kept again as a new entry): the old entry leaves the list.
  void _replaceWaiting() {
    final id = widget.pendingId;
    if (id != null) unawaited(ref.read(pendingWritesProvider.notifier).remove(id));
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      Haptics.warn();
      setState(() => _error = problem);
      return;
    }
    final api = ref.read(accountsApiProvider);
    if (!_editing) {
      final card = _credit ? _cardNow() : null;
      final digits = _digitsNow();
      final f =
          '${_name.text.trim()}|$_type|$_color|$_institution|${_openingNow()}|${card == null ? null : cardToJson(card)}|$digits|$_countsAsSavings';
      if (f != _lastFingerprint) {
        _lastFingerprint = f;
        _createId = newUuidV7();
      }
      await _run(
        () => api.create(
          id: _createId,
          name: _name.text.trim(),
          type: _type,
          openingBalance: _openingNow() ?? 0,
          color: _color,
          card: card,
          matchDigits: digits,
          institution: _institution,
          countsAsSavings: _savingsSwitchShown ? _countsAsSavings : null,
        ),
        queueable: true,
      );
      return;
    }
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    await _run(() => api.update(a!.id, changes, baseUpdatedAt: a!.updatedAt), queueable: true);
  }

  /// Archiving is undoable (the history stays and restore brings it back), so there is no "are you sure" step: it
  /// happens at once and the snackbar offers Undo, as a budget's delete does.
  Future<void> _archive() async {
    final account = a!;
    final api = ref.read(accountsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    await _run(
      () => api.archive(account.id),
      afterSaved: () {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Archived ${account.name}'),
              action: SnackBarAction(label: 'Undo', onPressed: () => _undoArchive(account, api, container, messenger)),
            ),
          );
      },
    );
  }

  /// After the sheet is gone: restore the account and refresh through the container (this state's `ref` is disposed).
  static Future<void> _undoArchive(
    Account account,
    AccountsApi api,
    ProviderContainer container,
    ScaffoldMessengerState messenger,
  ) async {
    try {
      await api.restore(account.id);
      Haptics.success();
    } on Object catch (e) {
      // Any failure (offline, a timeout, an API error) is told, never lost; the lists are refreshed either way.
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (container.read(accountsLoaderProvider.exists)) container.read(accountsLoaderProvider).clear();
      container.invalidate(managedAccountsProvider);
      container.invalidate(accountsProvider);
      container.read(homeProvider.notifier).refresh().ignore();
    }
  }

  Future<void> _restore() => _run(() => ref.read(accountsApiProvider).restore(a!.id));

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete ${a!.name}?',
      body: 'No transaction uses this account, so it is removed for good.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    await _run(() => ref.read(accountsApiProvider).delete(a!.id), deleting: true);
  }
}

/// The message of a 400 issue at [path] ("card.shareLimitWith"); the path may come as text or as a list of keys.
String? _issueAt(Object error, String path) {
  if (error is! ApiException || error.status != 400) return null;
  final issues = error.details?['issues'];
  if (issues is! List) return null;
  for (final i in issues) {
    if (i is! Map || i['message'] is! String) continue;
    final p = i['path'];
    final joined = p is List ? p.join('.') : p;
    if (joined == path) return i['message'] as String;
  }
  return null;
}

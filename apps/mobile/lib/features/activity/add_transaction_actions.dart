// ignore_for_file: invalid_use_of_protected_member
// Part of _AddTransactionSheetState: methods on the State, split out to keep files short.
part of 'add_transaction_sheet.dart';

extension _AddTransactionActions on _AddTransactionSheetState {
  int? get _amount => parseRupeesToPaise(_amountCtrl.text);



  /// The moment to store, as the web's `occurredAtFor`: the real current instant when the day is today in the settings
  /// zone (so it is never shifted by the zone difference), else the picked day at the phone's current time of day.
  DateTime _instant() {
    final now = DateTime.now();
    if (_sameDay(_date, ref.read(zonedNowProvider))) return now;
    return DateTime(_date.year, _date.month, _date.day, now.hour, now.minute, now.second);
  }



  /// What an edit would change, against the row as it was opened.
  Map<String, Object?> _changes() => _changesFrom(_base!);

  Map<String, Object?> _changesFrom(LedgerTransaction e) {
    final out = <String, Object?>{};
    final typeChanged = _kind != e.type;
    if (typeChanged) out['type'] = _kind;
    if (_amount != e.amount) out['amount'] = _amount;
    if (_accountId != e.accountId) out['accountId'] = _accountId;
    if (_transfer) {
      if (typeChanged || _toId != e.toAccountId) out['toAccountId'] = _toId;
      if (typeChanged) out['categoryId'] = null;
    } else {
      if (typeChanged || _categoryId != e.categoryId) out['categoryId'] = _categoryId;
      if (typeChanged) out['toAccountId'] = null;
    }
    if (!_sameDay(_date, _dayOf(e))) {
      out['occurredAt'] = _instant().millisecondsSinceEpoch;
      out['localDate'] = localDateOf(_date);
    }
    final payee = _payeeCtrl.text.trim();
    if (payee != (e.payee ?? '')) out['payee'] = payee.isEmpty ? null : payee;
    final note = _noteCtrl.text.trim();
    if (note != (e.note ?? '')) out['note'] = note.isEmpty ? null : note;
    return out;
  }

  bool get _dirty => _editing
      ? _changes().isNotEmpty
      : _amountCtrl.text.isNotEmpty || _noteCtrl.text.trim().isNotEmpty || _payeeCtrl.text.trim().isNotEmpty || _categoryId != null;

  void _onChanged() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() {});
  }

  bool get _canSave {
    final amount = _amount;
    if (_busy || amount == null || amount <= 0 || _accountId == null) return false;
    if (_transfer) {
      if (_toId == null || _toId == _accountId) return false;
    } else if (_categoryId == null) {
      return false;
    }
    return !_editing || _changes().isNotEmpty;
  }

  String _signature() =>
      '$_kind|$_amount|$_accountId|$_toId|$_categoryId|${_noteCtrl.text.trim()}|${_payeeCtrl.text.trim()}|${_date.toIso8601String()}';

  void _pressKey(String k) {
    final next = applyKeypadGrouped(_amountCtrl.text, k);
    if (next != _amountCtrl.text) {
      _amountCtrl.text = next;
    } else if (k != '<') {
      // Too many digits or decimals: say no with a shake, not silence.
      Haptics.warn();
      setState(() => _rejected++);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final sig = _signature();
    if (_idFor != sig) {
      _idFor = sig;
      // After a try that may have landed (timed out) the id stays: a new one could add the entry twice. If the first
      // try did land, the create answers that row and an edit below puts the changed fields on it (audit D9).
      if (_unknownId != _id) _id = newUuidV7();
    }
    final amend = _unknownId == _id;
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    final api = ref.read(transactionsApiProvider);
    final base = _base;
    final changes = base == null ? null : _changes();
    // Fixed before the first try, so a retry sends the same instant and day.
    final at = _instant();
    final day = localDateOf(_date);
    try {
      final result = await ref.read(saveRunnerProvider).run<LedgerTransaction>(
        () async {
          if (base != null) return api.update(base.id, changes!, baseUpdatedAt: base.updatedAt);
          final row = await api.create(
            id: _id,
            type: _kind,
            amount: _amount!,
            accountId: _accountId!,
            toAccountId: _toId,
            categoryId: _categoryId,
            date: at,
            localDate: day,
            payee: _payeeCtrl.text,
            note: _noteCtrl.text,
          );
          if (!amend) return row;
          final fix = _changesFrom(row);
          return fix.isEmpty ? row : api.update(row.id, fix, baseUpdatedAt: row.updatedAt);
        },
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<LedgerTransaction>(:final value):
          _unknownId = null;
          await _saved(value);
        case SaveOffline<LedgerTransaction>():
          Haptics.warn();
          if (result.unknown) _unknownId = _id;
          setState(() => _offline = result);
        case SaveConflict<LedgerTransaction>(:final current):
          Haptics.warn();
          setState(() {
            if (current != null) {
              _base = LedgerTransaction.fromJson(Map<String, dynamic>.from(current));
              _loadRow(_base!);
            }
            _error = 'Changed on another device. These are the latest values; make your change again.';
          });
        case SaveFailed<LedgerTransaction>():
          Haptics.warn();
          setState(() => _error = result.message);
      }
    } finally {
      // Whatever happened, the button never stays spinning.
      if (mounted && _phase == SubmitPhase.busy) {
        setState(() {
          _phase = SubmitPhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _saved(LedgerTransaction? saved) async {
    Haptics.success();
    SheetDiscardGuard.setDirty(context, false);
    setState(() => _phase = SubmitPhase.done);
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final toName = accounts.where((a) => a.id == _toId).firstOrNull?.name;
    final Object result = _editing
        ? true
        : AddedTransaction(
            id: saved?.id ?? _id,
            amount: saved?.amount ?? _amount ?? 0,
            type: saved?.type ?? _kind,
            toName: toName,
          );
    await Future<void>.delayed(doneHold(context));
    if (mounted) Navigator.of(context).pop(result);
  }

  /// "Save when connection is back": the exact writes go to the encrypted pending list on the phone and the sheet
  /// closes. They are sent when the connection returns, on app resume or by the background job.
  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final amount = _amount ?? 0;
    final what = _transfer ? 'Moved' : (_income ? 'Received' : 'Spent');
    final payee = _payeeCtrl.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'transaction',
      label: '$what ${formatPaise(amount)}${payee.isEmpty ? '' : '${_income ? ' from ' : ' at '}$payee'}',
      writes: [
        ...offline.writes,
        // After a try that may have landed with older values the create only answers that row: an edit with every
        // field follows it in the same entry, so the values on screen are what ends up saved (audit D9).
        if (!_editing && _unknownId == _id)
          RecordedWrite(
            method: 'PATCH',
            path: '/api/transactions/$_id',
            body: {
              'type': _kind,
              'amount': _amount,
              'accountId': _accountId,
              'toAccountId': _transfer ? _toId : null,
              'categoryId': _transfer ? null : _categoryId,
              'occurredAt': _instant().millisecondsSinceEpoch,
              'localDate': localDateOf(_date),
              'payee': _payeeCtrl.text.trim().isEmpty ? null : _payeeCtrl.text.trim(),
              'note': _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
            },
          ),
      ],
      draft: _draftValues(),
    );
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    final Object result = _editing
        ? true
        : AddedTransaction(id: _id, amount: amount, type: _kind, queued: true);
    if (_editing) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(queuedText)));
    }
    Navigator.of(context).pop(result);
  }

  /// "Add an account" from inside the sheet: the account sheet opens over it, and once saved this one goes on with
  /// the new account picked and everything typed still there.
  Future<void> _addAccount() async {
    FocusScope.of(context).unfocus();
    final before = {for (final a in ref.read(accountsProvider).value ?? const <Account>[]) a.id};
    if (await showAccountSheet(context) != true || !mounted) return;
    final List<Account> now;
    try {
      now = await ref.refresh(accountsProvider.future);
    } on Object {
      return; // The list reads again on its own; what was typed stays.
    }
    final added = now.where((a) => !before.contains(a.id)).firstOrNull;
    if (added == null || !mounted) return;
    setState(() {
      final ends = placeNewAccount(added.id, transfer: _transfer, accountId: _accountId, toId: _toId);
      _accountId = ends.accountId;
      _toId = ends.toId;
    });
  }

  void _setKind(String kind) {
    if (_kind == kind) return;
    // A category of one kind is not one for the other.
    if (kind == 'transfer' || _kind == 'transfer' || kind != _kind) _categoryId = null;
    setState(() {
      _kind = kind;
      _error = null;
    });
  }

  /// Picking the account already on the other end swaps the two, so the two ends are never the same.
  Future<void> _pickEnd(List<Account> accounts, {required bool from}) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: from ? _accountId : _toId,
      title: from ? 'Move money from' : 'Move money to',
    );
    final id = choice?.id;
    if (id == null) return;
    final other = from ? _toId : _accountId;
    final mine = from ? _accountId : _toId;
    final newOther = id == other ? mine : other;
    setState(() {
      _accountId = from ? id : newOther;
      _toId = from ? newOther : id;
    });
  }

  void _swapEnds() {
    setState(() {
      final a = _accountId;
      _accountId = _toId;
      _toId = a;
      _swaps++;
    });
  }

  Future<void> _pickDate() async {
    final picked = await pickTxnDate(context, _date);
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showAccountPicker(context, accounts: accounts, selectedId: _accountId);
    if (choice?.id != null && mounted) setState(() => _accountId = choice!.id);
  }

  String _dateLabel() {
    final now = ref.watch(zonedNowProvider);
    if (_sameDay(_date, now)) return 'Today';
    if (_sameDay(_date, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return shortDay(_date, now: now);
  }
}

DateTime _dayOf(LedgerTransaction e) => DateTime.tryParse(e.localDate) ?? e.date;

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

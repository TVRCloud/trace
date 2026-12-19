// ignore_for_file: invalid_use_of_protected_member
// Part of _RecurringSheetState: methods on the State, split out to keep files short.
part of 'recurring_sheet.dart';

extension _RecurringSheetActions on _RecurringSheetState {
  /// Sends one write through the shared save helper (ticket 56): retries a weak connection with the same id, catches
  /// every error and always resets the button. True when it went through.
  Future<bool> _write(Future<void> Function() call, {bool queueable = false, bool deleting = false}) async {
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
      _issues = const {};
      _offline = null;
      _slow = false;
    });
    var ok = false;
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await call();
          return null;
        },
        deleting: deleting,
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return false;
      switch (result) {
        case Saved<Object?>():
          ok = true;
          return true;
        case SaveOffline<Object?>():
          if (queueable) {
            Haptics.warn();
            setState(() {
              _phase = SavePhase.idle;
              _offline = result;
            });
          } else {
            _fail(message: "Couldn't reach the server. Check your connection and try again.");
          }
        case SaveConflict<Object?>():
          ref.invalidate(recurringProvider);
          _fail(message: 'Changed on another device. Close this and open it again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          _failFrom(error);
      }
      return false;
    } finally {
      if (mounted && !ok) {
        setState(() {
          if (_phase == SavePhase.busy) _phase = SavePhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final amount = parseRupeesToPaise(_amount.text) ?? 0;
    final payee = _payee.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'recurring',
      label: '${_editing ? 'Changes to bill' : 'Bill'} ${formatPaise(amount)}${payee.isEmpty ? '' : ' $payee'}',
      writes: offline.writes,
      draft: _draftValues(),
    );
    if (!mounted) return;
    _replaceWaiting();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  /// Today in the settings time zone.
  DateTime _today() {
    final n = ref.read(zonedNowProvider);
    return DateTime(n.year, n.month, n.day);
  }


  void _touch(String field) {
    if (_error == null && !_issues.containsKey(field)) return;
    setState(() {
      _error = null;
      _issues = {..._issues}..remove(field);
    });
  }

  /// What is missing before the button can be used: one short line, null when the required fields are filled (audit
  /// H16). The finer checks (repeat count, end date, a different To account) stay in [_validate] and show under their field.
  String? get _missing {
    final amount = parseRupeesToPaise(_amount.text);
    if (amount == null || amount <= 0) return 'Enter an amount to ${_editing ? 'save' : 'add'} it.';
    if (_accountId == null) return 'Choose an account to ${_editing ? 'save' : 'add'} it.';
    if (_transfer) {
      if (_toId == null) return 'Choose the account the money goes to.';
    } else if (_categoryId == null) {
      return 'Choose a category to ${_editing ? 'save' : 'add'} it.';
    }
    return null;
  }

  /// The same checks the web makes, by field name.
  Map<String, String> _validate() {
    final out = <String, String>{};
    final amount = parseRupeesToPaise(_amount.text);
    if (amount == null || amount <= 0) {
      out['amount'] = 'Enter an amount like 250 or 250.50.';
    }
    if (_accountId == null) out['accountId'] = 'Pick an account.';
    if (_transfer) {
      if (_toId == null) {
        out['toAccountId'] = 'Pick the account the money goes to.';
      } else if (_toId == _accountId) {
        out['toAccountId'] = 'Pick a different account to move money to.';
      }
    } else if (_categoryId == null) {
      out['categoryId'] = 'Pick a category.';
    }
    final n = _everyN;
    if (n == null || n < 1 || n > 365) out['every'] = 'Repeat every 1 to 365.';
    final end = _end;
    if (end != null && end.isBefore(_start)) {
      out['endDate'] = 'The end date is before the start date.';
    }
    return out;
  }

  Map<String, Object?> _changes() {
    final s = widget.series!;
    final out = <String, Object?>{};
    final typeChanged = _kind != s.type;
    if (typeChanged) out['type'] = _kind;
    final amount = parseRupeesToPaise(_amount.text);
    if (amount != s.amount) out['amount'] = amount;
    if (_accountId != s.accountId) out['accountId'] = _accountId;
    if (_transfer) {
      if (typeChanged || _toId != s.toAccountId) out['toAccountId'] = _toId;
      if (typeChanged) out['categoryId'] = null;
    } else {
      if (typeChanged || _categoryId != s.categoryId) {
        out['categoryId'] = _categoryId;
      }
      if (typeChanged) out['toAccountId'] = null;
    }
    final payee = _payee.text.trim();
    if (payee != (s.payee ?? '')) out['payee'] = payee.isEmpty ? null : payee;
    if (_everyN != s.every) out['every'] = _everyN;
    if (_unit != s.unit) out['unit'] = _unit;
    if (localDateOf(_start) != s.startDate) {
      out['startDate'] = localDateOf(_start);
    }
    final end = _end == null ? null : localDateOf(_end!);
    if (end != s.endDate) out['endDate'] = end;
    if (_autoPost != s.autoPost) out['autoPost'] = _autoPost;
    return out;
  }

  void _fail({Map<String, String> issues = const {}, String? message}) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _issues = issues;
      _error = message;
      _shake++;
    });
  }

  Future<void> _finish() async {
    _replaceWaiting();
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _save() async {
    final problems = _validate();
    if (problems.isNotEmpty) {
      _fail(issues: problems, message: 'Check the highlighted fields.');
      return;
    }
    // Validation above already refused a bad amount; this is a guard, not a crash, if the two ever drift apart.
    final amount = parseRupeesToPaise(_amount.text);
    if (amount == null) {
      _fail(issues: {'amount': 'Enter an amount like 250 or 250.50.'}, message: 'Check the highlighted fields.');
      return;
    }
    FocusScope.of(context).unfocus();
    if (_editing) {
      final changes = _changes();
      if (changes.isEmpty) {
        Navigator.of(context).pop(false);
        return;
      }
      final base = widget.series!;
      if (await _write(
        () => ref.read(recurringApiProvider).update(base.id, changes, baseUpdatedAt: base.updatedAt),
        queueable: true,
      )) {
        ref.invalidate(recurringProvider);
        if (mounted) await _finish();
      }
      return;
    }
    final saved = await _write(
      () => ref
          .read(recurringApiProvider)
          .create(
            id: _id,
            type: _kind,
            amount: amount,
            accountId: _accountId!,
            categoryId: _categoryId,
            toAccountId: _toId,
            payee: _payee.text,
            every: _everyN!,
            unit: _unit,
            startDate: localDateOf(_start),
            endDate: _end == null ? null : localDateOf(_end!),
            autoPost: _autoPost,
          ),
      queueable: true,
    );
    if (!saved) return;
    ref.invalidate(recurringProvider);
    if (mounted) await _finish();
  }


  void _failFrom(Object e) {
    final issues = fieldIssues(e);
    if (issues.isNotEmpty) {
      final other = [
        for (final en in issues.entries)
          if (!_fields.contains(en.key)) en.value,
      ];
      _fail(
        issues: issues,
        message: other.isEmpty
            ? 'Check the highlighted fields.'
            : other.join(' '),
      );
      return;
    }
    _fail(
      message: e is ApiException
          ? e.plainMessage
          : 'Something went wrong. Try again.',
    );
  }

  Future<void> _togglePause() async {
    final s = widget.series!;
    if (!await _write(() => ref.read(recurringApiProvider).update(s.id, {'paused': !s.paused}))) return;
    ref.invalidate(recurringProvider);
    Haptics.success();
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final s = widget.series!;
    final name = seriesName(
      s,
      ref.read(categoriesProvider).value ?? const <Category>[],
    );
    final ok = await confirmDestructive(
      context,
      title: 'Delete "$name"?',
      body: 'It stops adding entries. What it already added stays. This cannot be undone.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // A repeated delete that finds it already gone counts as done.
    if (!await _write(() => ref.read(recurringApiProvider).delete(s.id), deleting: true)) return;
    ref.invalidate(recurringProvider);
    Haptics.success();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Deleted $name')));
    if (mounted) Navigator.of(context).pop(true);
  }
}

DateTime? _parse(String? s) {
  final d = s == null ? null : DateTime.tryParse(s);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

const _fields = {
  'amount',
  'accountId',
  'toAccountId',
  'categoryId',
  'every',
  'startDate',
  'endDate',
  'payee',
};

// ignore_for_file: invalid_use_of_protected_member
// Part of _AddTransactionSheetState: methods on the State, split out to keep files short.
part of 'add_transaction_sheet.dart';

extension _AddTransactionDraft on _AddTransactionSheetState {
  void _loadRow(LedgerTransaction e) {
    _kind = e.type;
    _accountId = e.accountId;
    _toId = e.toAccountId;
    _categoryId = e.categoryId;
    // The day the row was filed under (the settings zone's), not the phone's reading of the instant.
    _date = _dayOf(e);
    _amountCtrl.text = paiseToInput(e.amount);
    _noteCtrl.text = e.note ?? '';
    _payeeCtrl.text = e.payee ?? '';
  }

  /// What the sheet holds, for a draft or a pending save.
  Map<String, Object?> _draftValues() => {
    'kind': _kind,
    'amount': _amountCtrl.text,
    'accountId': _accountId,
    'toId': _toId,
    'categoryId': _categoryId,
    'date': _date.millisecondsSinceEpoch,
    'note': _noteCtrl.text,
    'payee': _payeeCtrl.text,
    'id': _id,
  };

  void _applyDraft(Map<String, Object?> v) {
    final kind = v['kind'];
    if (kind is String && const ['expense', 'income', 'transfer'].contains(kind)) _kind = kind;
    _accountId = v['accountId'] as String? ?? _accountId;
    _toId = v['toId'] as String?;
    _categoryId = v['categoryId'] as String?;
    final date = v['date'];
    if (date is num) _date = DateTime.fromMillisecondsSinceEpoch(date.toInt());
    _amountCtrl.text = v['amount'] as String? ?? '';
    _noteCtrl.text = v['note'] as String? ?? '';
    _payeeCtrl.text = v['payee'] as String? ?? '';
    final id = v['id'];
    if (id is String && id.isNotEmpty && !_editing) {
      _id = id;
      _idFor = _signature();
    }
  }

  void _restoreDraft() {
    final v = _restorable;
    if (v == null) return;
    setState(() {
      _applyDraft(v);
      _restorable = null;
    });
    _onChanged();
  }

  void _dropDraft() {
    setState(() => _restorable = null);
    unawaited(_drafts.clear(_draftName));
  }

  /// Keeps the draft in step with what is on the sheet (debounced in the store), once something was typed.
  void _keepDraft() {
    if (_busy || _restorable != null) return;
    final sig = '${_signature()}|$_id';
    if (sig == _draftSig) return;
    _draftSig = sig;
    if (_dirty) _drafts.save(_draftName, _draftValues());
  }
}

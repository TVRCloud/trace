// ignore_for_file: invalid_use_of_protected_member
// Part of _RecurringSheetState: methods on the State, split out to keep files short.
part of 'recurring_sheet.dart';

extension _RecurringSheetDraft on _RecurringSheetState {
  String get _draftName => _editing ? 'recurring.edit.${widget.series!.id}' : 'recurring.new';

  /// What the sheet holds, for a draft or a pending save.
  Map<String, Object?> _draftValues() => {
    'kind': _kind,
    'amount': _amount.text,
    'accountId': _accountId,
    'toId': _toId,
    'categoryId': _categoryId,
    'payee': _payee.text,
    'every': _every.text,
    'unit': _unit,
    'start': localDateOf(_start),
    'end': _end == null ? null : localDateOf(_end!),
    'autoPost': _autoPost,
    if (!_editing) 'id': _id,
    // Which series an edit was made on, so "tap to fix" can open the same one.
    if (_editing) 'editId': widget.series!.id,
  };

  void _applyDraft(Map<String, Object?> v) {
    final kind = v['kind'];
    if (kind is String && const ['expense', 'income', 'transfer'].contains(kind)) _kind = kind;
    _amount.text = v['amount'] as String? ?? '';
    _accountId = v['accountId'] as String? ?? _accountId;
    _toId = v['toId'] as String?;
    _categoryId = v['categoryId'] as String?;
    _payee.text = v['payee'] as String? ?? '';
    _every.text = v['every'] as String? ?? '1';
    final unit = v['unit'];
    if (unit is String && recurringUnits.contains(unit)) _unit = unit;
    _start = _parse(v['start'] as String?) ?? _start;
    _end = _parse(v['end'] as String?);
    _autoPost = v['autoPost'] == true;
    final id = v['id'];
    if (!_editing && id is String && id.isNotEmpty) _id = id;
  }

  void _restoreDraft() {
    final v = _restorable;
    if (v == null) return;
    setState(() {
      _applyDraft(v);
      _restorable = null;
    });
  }

  void _dropDraft() {
    setState(() => _restorable = null);
    _draft.drop();
  }

  /// Kept in step with the sheet (debounced in the store) once something was typed.
  void _keepDraft() {
    if (_busy || _restorable != null) return;
    _draft.keep(
      _draftValues(),
      dirty: _editing ? _changes().isNotEmpty : _amount.text.isNotEmpty || _payee.text.trim().isNotEmpty || _categoryId != null,
    );
  }

  /// A refused pending save was fixed here (saved, or kept again as a new entry): the old entry leaves the list.
  void _replaceWaiting() {
    final id = widget.pendingId;
    if (id != null) unawaited(ref.read(pendingWritesProvider.notifier).remove(id));
  }
}

// ignore_for_file: invalid_use_of_protected_member
// Part of the account sheet's State: it calls setState from an extension on that State.
part of 'account_sheet.dart';

extension _AccountFormDraft on _AccountFormState {
  String get _draftName => _editing ? 'account.edit.${a!.id}' : 'account.new';

  /// What the sheet holds, for a draft or a pending save.
  Map<String, Object?> _draftValues() => {
    'name': _name.text,
    'opening': _opening.text,
    'available': _available.text,
    'byAvailable': _byAvailable,
    'last4': _last4.text,
    'digits': _digits.text,
    'holder': _holder.text,
    'limit': _limit.text,
    'billing': _billing.text,
    'due': _due.text,
    if (!_editing) 'type': _type,
    'network': _network,
    'color': _colorChoice,
    'bankChosen': _bankChosen,
    'bankChoice': _bankChoice,
    'savingsChoice': _savingsChoice,
    'shareChosen': _shareChosen,
    'shareChoice': _shareChoice,
    'togetherChosen': _togetherChosen,
    'togetherChoice': _togetherChoice,
    if (!_editing) 'id': _createId,
    // Which account an edit was made on, so "tap to fix" can open the same one.
    if (_editing) 'editId': a!.id,
  };

  void _applyDraft(Map<String, Object?> v) {
    String s(String k) => v[k] as String? ?? '';
    bool b(String k) => v[k] == true;
    _name.text = s('name');
    _opening.text = s('opening');
    _available.text = s('available');
    _byAvailable = b('byAvailable');
    _last4.text = s('last4');
    _digits.text = s('digits');
    _holder.text = s('holder');
    _limit.text = s('limit');
    _billing.text = s('billing');
    _due.text = s('due');
    final type = v['type'];
    if (!_editing && type is String && accountTypes.contains(type)) _type = type;
    _network = v['network'] as String?;
    _colorChoice = v['color'] as String?;
    _bankChosen = b('bankChosen');
    _bankChoice = v['bankChoice'] as String?;
    _savingsChoice = v['savingsChoice'] as bool?;
    _shareChosen = b('shareChosen');
    _shareChoice = v['shareChoice'] as String?;
    _togetherChosen = b('togetherChosen');
    _togetherChoice = b('togetherChoice');
    final id = v['id'];
    if (!_editing && id is String && id.isNotEmpty) _createId = id;
    _ownLimit = _limit.text;
  }

  void _restoreDraft() {
    final v = _restorable;
    if (v == null) return;
    setState(() {
      _applyDraft(v);
      _restorable = null;
    });
    _touched();
  }

  void _dropDraft() {
    setState(() => _restorable = null);
    _draft.drop();
  }

  /// Kept in step with the sheet (debounced in the store) once something was typed.
  void _keepDraft() {
    if (_busy || _restorable != null) return;
    _draft.keep(_draftValues(), dirty: _editing ? _changes().isNotEmpty : _name.text.trim().isNotEmpty);
  }
}

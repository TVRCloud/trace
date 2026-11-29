import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/accounts.dart';
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'account_style.dart';

/// A sheet to put the live accounts in the order they show everywhere: drag a row by its handle. Saved with
/// `PUT /api/accounts/order`. True when the order was saved.
Future<bool?> showAccountOrderSheet(BuildContext context, List<Account> accounts) =>
    showAppSheet<bool>(context, builder: (_) => AccountOrderSheet(accounts: accounts));

class AccountOrderSheet extends ConsumerStatefulWidget {
  const AccountOrderSheet({super.key, required this.accounts});
  final List<Account> accounts;

  @override
  ConsumerState<AccountOrderSheet> createState() => _AccountOrderSheetState();
}

class _AccountOrderSheetState extends ConsumerState<AccountOrderSheet> {
  late final List<Account> _order = [...widget.accounts];
  bool _busy = false;
  String? _error;

  bool get _changed {
    for (var i = 0; i < _order.length; i++) {
      if (_order[i].id != widget.accounts[i].id) return true;
    }
    return false;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(accountsApiProvider).reorder([for (final a in _order) a.id]);
      Haptics.success();
      ref.invalidate(managedAccountsProvider);
      ref.invalidate(accountsProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.plainMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Order',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).pop()),
          trailing: SheetAction('Save', strong: true, onPressed: _busy || !_changed ? null : _save),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.all(AppSpace.gutter), child: InlineMessage(message: _error!, warn: true)),
        Flexible(
          child: ReorderableListView(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            onReorderItem: (from, to) {
              if (_busy) return;
              setState(() {
                final item = _order.removeAt(from);
                _order.insert(to, item);
              });
            },
            children: [
              for (final (i, a) in _order.indexed)
                ListTile(
                  key: ValueKey(a.id),
                  contentPadding: EdgeInsets.zero,
                  leading: RowIcon(accountRowIcon(a), color: accountRowColor(a)),
                  title: Text(a.name),
                  subtitle: Text(accountSubtitle(a)),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s),
                      child: Icon(Icons.drag_handle_rounded, color: c.ink3, semanticLabel: 'Drag to reorder'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

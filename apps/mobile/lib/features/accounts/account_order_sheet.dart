import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/account_identity.dart';
import '../../core/accounts.dart';
import '../../core/api/models.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import 'account_style.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
  bool _slow = false;
  String? _error;
  SaveOffline<void>? _offline;

  bool get _changed {
    for (var i = 0; i < _order.length; i++) {
      if (_order[i].id != widget.accounts[i].id) return true;
    }
    return false;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _slow = false;
      _error = null;
      _offline = null;
    });
    try {
      final result = await ref.read(saveRunnerProvider).run<void>(
        () => ref.read(accountsApiProvider).reorder([for (final a in _order) a.id]),
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<void>():
          Haptics.success();
          // The order shows on Home and the pickers too: one refresh of all of them.
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.accounts]));
          Navigator.of(context).pop(true);
        case SaveOffline<void>():
          Haptics.warn();
          setState(() => _offline = result);
        case SaveConflict<void>():
        case SaveFailed<void>():
          Haptics.warn();
          setState(() => _error = result is SaveFailed<void> ? result.message : 'Changed on another device. Try again.');
      }
    } finally {
      // Never left spinning, whatever went wrong.
      if (mounted && _busy) {
        setState(() {
          _busy = false;
          _slow = false;
        });
      }
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    await ref.read(pendingWritesProvider.notifier).add(kind: 'account', label: 'Account order', writes: offline.writes);
    if (mounted) Navigator.of(context).pop(false);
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
        if (_slow && _busy)
          const Padding(
            padding: EdgeInsets.all(AppSpace.gutter),
            child: InlineMessage(message: 'Weak connection, still saving…', icon: LucideIcons.cloud),
          ),
        if (_error != null) Padding(padding: const EdgeInsets.all(AppSpace.gutter), child: InlineMessage(message: _error!, warn: true)),
        if (_offline != null)
          Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: InlineMessage(
              key: const Key('saveOffline'),
              icon: LucideIcons.cloudOff,
              message: "You're offline. The new order is still here.",
              action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
            ),
          ),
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
                  leading: RowIcon(accountRowIcon(a), color: accountRowColor(a), meaningful: true),
                  title: Text(a.name),
                  subtitle: Text(accountSubtitle(a)),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s),
                      child: Icon(LucideIcons.gripVertical, color: c.ink3, semanticLabel: 'Drag to reorder'),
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

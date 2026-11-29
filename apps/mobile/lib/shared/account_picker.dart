import 'package:flutter/material.dart';

import '../core/api/models.dart';
import '../core/labels.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'sheets.dart';
import 'widgets.dart';

/// Result of [showAccountPicker]; [id] null means "All accounts".
class AccountChoice {
  const AccountChoice(this.id);
  final String? id;
}

/// Short sheet listing accounts with a check on the current one. Returns
/// null when dismissed.
Future<AccountChoice?> showAccountPicker(
  BuildContext context, {
  required List<Account> accounts,
  required String? selectedId,
  bool allowAll = false,
  String allLabel = 'All accounts',
  String title = 'Choose account',
}) {
  return showAppSheet<AccountChoice>(
    context,
    detents: false,
    builder: (ctx) {
      Widget row(String? id, String name, IconData icon) {
        final on = id == selectedId;
        return Semantics(
          selected: on,
          child: ListRow(
            leading: RowIcon(icon, color: id == null ? RowColors.graphite : RowColors.blue),
            title: name,
            trailing: SizedBox(width: 24, child: on ? Icon(Icons.check_rounded, color: ctx.colors.ink, size: 22) : null),
            onTap: () {
              Haptics.select();
              Navigator.of(ctx).pop(AccountChoice(id));
            },
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: title,
            leading: SheetAction('Cancel', onPressed: () => Navigator.of(ctx).pop()),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                GroupedSection(
                  children: [
                    if (allowAll) row(null, allLabel, Icons.layers_rounded),
                    for (final a in accounts) row(a.id, a.name, accountIcon(a.type)),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

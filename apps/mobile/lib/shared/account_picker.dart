import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/account_identity.dart';
import '../core/api/models.dart';
import '../core/labels.dart';
import '../core/money_display.dart';
import '../core/providers.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'sheets.dart';
import 'widgets/rows.dart';

/// Result of [showAccountPicker]; [id] null means "All accounts".
class AccountChoice {
  const AccountChoice(this.id);
  final String? id;
}

/// Above this many accounts the picker gets a search field.
const accountSearchFrom = 7;

/// The one account picker (new entry, transfer ends, recurring, review, the Transactions filter). Each row says which
/// account it is: the type icon in the account's colour, the name, "HDFC · •• 4321" under it and the balance on the
/// right (dots while Hide balance is on). Rows are grouped Bank accounts, Cards, Cash and wallets, Other; archived
/// accounts are left out; a search field shows from [accountSearchFrom] accounts. Returns null when dismissed.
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
    builder: (_) => AccountPickerSheet(
      accounts: accounts,
      selectedId: selectedId,
      allowAll: allowAll,
      allLabel: allLabel,
      title: title,
    ),
  );
}

class AccountPickerSheet extends ConsumerStatefulWidget {
  const AccountPickerSheet({
    super.key,
    required this.accounts,
    required this.selectedId,
    this.allowAll = false,
    this.allLabel = 'All accounts',
    this.title = 'Choose account',
  });
  final List<Account> accounts;
  final String? selectedId;
  final bool allowAll;
  final String allLabel;
  final String title;

  @override
  ConsumerState<AccountPickerSheet> createState() => _AccountPickerSheetState();
}

class _AccountPickerSheetState extends ConsumerState<AccountPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(String? id) {
    Haptics.select();
    Navigator.of(context).pop(AccountChoice(id));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    final live = [for (final a in widget.accounts) if (!a.isArchived) a];
    final searchable = live.length >= accountSearchFrom;
    final query = searchable ? _search.text : '';
    final shown = [for (final a in live) if (accountMatches(a, query)) a];

    Widget check(bool on) => SizedBox(
      width: 24,
      child: on ? Icon(LucideIcons.check, color: context.colors.ink, size: 20) : null,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: widget.title,
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
        ),
        if (searchable)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.m),
            child: TextField(
              key: const Key('accountSearch'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search accounts',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(LucideIcons.circleX, size: 18),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            children: [
              if (widget.allowAll && query.trim().isEmpty) ...[
                GroupedSection(
                  children: [
                    Semantics(
                      selected: widget.selectedId == null,
                      child: ListRow(
                        leading: const RowIcon(LucideIcons.layers, color: RowColors.graphite),
                        title: widget.allLabel,
                        trailing: check(widget.selectedId == null),
                        onTap: () => _pick(null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
              ],
              for (final g in AccountGroup.values)
                if (shown.any((a) => accountGroupOf(a.type) == g)) ...[
                  GroupedSection(
                    header: g.label,
                    children: [
                      for (final a in shown)
                        if (accountGroupOf(a.type) == g)
                          AccountPickRow(
                            key: ValueKey('pick-${a.id}'),
                            account: a,
                            hidden: hidden,
                            selected: a.id == widget.selectedId,
                            onTap: () => _pick(a.id),
                          ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.m),
                ],
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.l),
                  child: Text(
                    live.isEmpty ? 'No accounts yet. Add one in Accounts.' : 'No account matches "${query.trim()}".',
                    textAlign: TextAlign.center,
                    style: t.bodyMedium,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One account in the picker: the type icon in the account's colour, the name, its bank and last digits under it,
/// the balance on the right (dots when [hidden]) and a check when [selected].
class AccountPickRow extends StatelessWidget {
  const AccountPickRow({
    super.key,
    required this.account,
    required this.hidden,
    required this.selected,
    required this.onTap,
  });
  final Account account;
  final bool hidden;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = account;
    final spokenId = accountIdentitySpoken(a);
    return Semantics(
      selected: selected,
      button: true,
      label: [
        a.name,
        ?spokenId,
        hidden
            ? 'balance hidden'
            : spokenBalance(a.balance, credit: a.isCredit),
      ].join(', '),
      excludeSemantics: true,
      child: ListRow(
        leading: RowIcon(accountIcon(a.type), color: accountRowColor(a)),
        title: a.name,
        subtitle: accountIdentityLine(a),
        // A card reads "₹22,601 owed", never a minus sign (`lib/core/money_display.dart`).
        value: hidden ? '••••' : balanceText(a.balance, credit: a.isCredit),
        tabularValue: true,
        trailing: SizedBox(
          width: 24,
          child: selected ? Icon(LucideIcons.check, color: context.colors.ink, size: 20) : null,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// The trigger for an account in a form sheet (recurring, review): what the field is ([label]), then the account
/// the same way the picker shows it, its colour, name and "HDFC · •• 4321", with a chevron. [account] null shows
/// [placeholder]. At large text everything stacks and wraps instead of cutting.
class AccountFieldRow extends StatelessWidget {
  const AccountFieldRow({
    super.key,
    required this.label,
    required this.account,
    required this.onTap,
    this.placeholder = 'Choose',
  });
  final String label;
  final Account? account;
  final VoidCallback? onTap;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    final line = a == null ? null : accountIdentityLine(a);
    final spokenId = a == null ? null : accountIdentitySpoken(a);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ListRow.minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
        child: Row(
          children: [
            RowIcon(
              a == null ? LucideIcons.wallet : accountIcon(a.type),
              color: a == null ? RowColors.graphite : accountRowColor(a),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: t.bodySmall),
                  Text(
                    a?.name ?? placeholder,
                    style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: a == null ? c.ink3 : c.ink),
                  ),
                  if (line != null) Text(line, style: t.bodySmall?.copyWith(color: c.ink2)),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: AppSpace.s),
              Icon(Icons.chevron_right_rounded, color: c.ink3, size: 22),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: a == null ? '$label, not set. Choose' : '$label, ${a.name}${spokenId == null ? '' : ', $spokenId'}. Change',
      excludeSemantics: true,
      child: onTap == null
          ? row
          : InkWell(
              onTap: () {
                Haptics.select();
                onTap!();
              },
              child: row,
            ),
    );
  }
}

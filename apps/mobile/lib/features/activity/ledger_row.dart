import 'package:flutter/material.dart';

import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart' show PendingStatus;
import '../../theme/app_theme.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/tokens.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The row's name: the payee, else the note, else the category's name ("Moved" for a move).
String ledgerTitle(LedgerTransaction t, {Category? category}) {
  if (t.description.isNotEmpty) return t.description;
  return t.type == 'transfer' ? 'Moved' : (category?.name ?? 'Transaction');
}

/// "HDFC to Wallet": the two ends of a transfer, in words so a screen reader
/// reads the direction too. Either name may be unknown (an archived account).
String transferPath(String? from, String? to) => '${from ?? 'Account'} to ${to ?? 'account'}';

/// One ledger transaction as a row inside a [GroupedSection] (pass
/// [LedgerRow.dividerIndent]): avatar, name, status ("Paid · SMS"),
/// signed amount. Income avatars carry a soft green tint so a list scans
/// by direction, never by colour alone (the sign and label carry it too).
class LedgerRow extends StatelessWidget {
  const LedgerRow({super.key, required this.txn, this.category, this.accountName, this.transferToName, this.onTap, this.highlight, this.hidden = false, this.pending});
  final LedgerTransaction txn;

  /// The row's category (null for a transfer, or while categories load).
  final Category? category;
  final String? accountName;

  /// For a transfer: the account the money went to. The subtitle then reads
  /// "Transfer · HDFC to Wallet".
  final String? transferToName;
  final VoidCallback? onTap;

  /// Search text to set bold in the title.
  final String? highlight;

  /// Hide balance is on: the amount shows as dots and TalkBack says "amount hidden".
  final bool hidden;

  /// This row has a save waiting on the phone ("Sending…") or one the server refused ("Couldn't save"): a line under
  /// it says so (ticket 56). Null for every other row.
  final PendingStatus? pending;

  /// Row text starts at 16 + 44 + 12.
  static const dividerIndent = TxnRow.dividerIndent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = ledgerTitle(txn, category: category);
    final transfer = txn.type == 'transfer';
    final credit = txn.type == 'income';
    final status = ledgerStatus(txn.type);
    final amount = hidden
        ? Semantics(
            label: transfer
                ? 'Moved ${transferPath(accountName, transferToName)}, amount hidden'
                : '${credit ? 'Received' : 'Spent'}, amount hidden, $title',
            excludeSemantics: true,
            child: Text(hiddenMoney(), style: moneyFor(context, MoneySize.row, color: transfer ? c.ink : (credit ? c.income : c.expense))),
          )
        : transfer
        ? Semantics(
            label: 'Moved ${transferPath(accountName, transferToName)}, ${spokenPaise(txn.amount)}',
            excludeSemantics: true,
            child: AmountText(paise: txn.amount, isCredit: false, showSign: false),
          )
        : AmountText(paise: txn.amount, isCredit: credit, counterparty: title);

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: TxnRow.verticalPadding),
      child: TxnRow(
        leading: transfer
            ? const LedgerToken(icon: LucideIcons.arrowLeftRight)
            : LedgerToken(
                category: category,
                icon: credit ? LucideIcons.arrowDownLeft : null,
                color: credit ? c.income : null,
              ),
        title: title,
        highlight: highlight,
        subtitle: transfer
            // The title already says "Moved" when there is no note.
            ? (title == 'Moved'
                  ? transferPath(accountName, transferToName)
                  : '$status · ${transferPath(accountName, transferToName)}')
            : (accountName == null ? status : '$status · $accountName'),
        subtitleIcon: txn.source == 'manual' ? null : channelIcon(txn.source),
        subtitleIconLabel: txn.source == 'manual' ? null : channelShort(txn.source),
        trailing: amount,
        extra: [
          if (pending != null)
            Padding(
              key: ValueKey(pending == PendingStatus.failed ? 'rowFailed' : 'rowSending'),
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      pending == PendingStatus.failed ? LucideIcons.circleAlert : LucideIcons.clockArrowUp,
                      size: 14,
                      color: pending == PendingStatus.failed ? c.expense : c.ink2,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: Text(
                      pending == PendingStatus.failed ? "Couldn't save, tap to fix" : 'Sending…',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: pending == PendingStatus.failed ? c.expense : c.ink2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return MergeSemantics(
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// The round token that leads a ledger row: the category's glyph on a soft tint of its colour, like the app's
/// [RowIcon] but at row size. Decorative: the row's text names the category.
class LedgerToken extends StatelessWidget {
  const LedgerToken({super.key, this.category, this.icon, this.color});

  /// Null draws the neutral tile (a transfer, or categories not loaded yet).
  final Category? category;
  final IconData? icon;
  final Color? color;

  static const size = 44.0;

  @override
  Widget build(BuildContext context) {
    final st = categoryStyleOf(category);
    final tone = color ?? st.color;
    final light = context.brightness == Brightness.light;
    final glyph = light ? Color.lerp(tone, context.colors.ink, 0.22)! : tone;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tone.withValues(alpha: light ? 0.15 : 0.2),
        ),
        child: Icon(icon ?? st.icon, size: 21, color: glyph),
      ),
    );
  }
}

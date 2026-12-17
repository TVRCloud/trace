import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/money.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../scale.dart';

/// Signed amount (tabular figures) with a spoken label for TalkBack:
/// "Debit, 250 rupees, Swiggy". Direction is carried by the sign and the
/// semantic label, colour is only a supplement.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.paise,
    required this.isCredit,
    this.counterparty,
    this.money = MoneySize.row,
    this.showSign = true,
    this.neutral = false,
  });

  final int paise;
  final bool isCredit;
  final String? counterparty;
  final MoneySize money;
  final bool showSign;

  /// Ink colour instead of green/red (e.g. balances).
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = showSign ? formatSignedPaise(paise, isCredit: isCredit) : formatPaise(paise);
    return Semantics(
      label: showSign
          ? amountSemantics(paise: paise, isCredit: isCredit, counterparty: counterparty)
          : spokenPaise(paise),
      excludeSemantics: true,
      child: Text(
        text,
        style: moneyFor(context, money, color: neutral ? c.ink : (isCredit ? c.income : c.expense)),
      ),
    );
  }
}

/// Solid content card.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

/// Past this text scale a section header puts its action under the title instead of beside it, so the title keeps
/// the full width and never breaks inside a word.
const double kStackedHeaderScale = 1.3;

/// A [SectionHeader] title (and its skeleton) grows with the person's text size only up to this scale, so at 200%
/// the 20 sp title (40 sp unclamped) stays well under the page title (34 sp, capped at 1.3x, about 44) (audit T4 to T8).
const double kSectionTitleCap = 1.6;

/// [child] with the text scale held to [kSectionTitleCap].
Widget capSectionTitle(Widget child) => MediaQuery.withClampedTextScaling(maxScaleFactor: kSectionTitleCap, child: child);

/// Whether a [SectionHeader] with an action stacks it under the title at the current text scale.
bool stackSectionAction(BuildContext context) => MediaQuery.textScalerOf(context).scale(20) / 20 > kStackedHeaderScale;

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.actionLabel, this.onAction});
  final String title;
  final Widget? trailing;

  /// Right-aligned text link, e.g. "See all". Under the title at large text (see [stackSectionAction]).
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final titleRow = Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: capSectionTitle(Text(title, style: t.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ),
        ),
        ?trailing,
      ],
    );
    final action = actionLabel == null
        ? null
        // Capped so a long label never squeezes the title to nothing.
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: TextButton(
              onPressed: onAction,
              // Ink at 500 with a trailing chevron: a navigation link, not the ember (audit K3).
              style: TextButton.styleFrom(
                foregroundColor: context.colors.ink,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      actionLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelLarge?.copyWith(color: context.colors.ink, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: 2),
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons.chevronRight,
                      key: const ValueKey('sectionActionChevron'),
                      size: scaledIconSize(context, 16),
                      color: context.colors.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpace.l, 0, AppSpace.s),
      child: action == null
          ? titleRow
          : stackSectionAction(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [titleRow, Align(alignment: Alignment.centerLeft, child: action)],
            )
          : Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: capSectionTitle(Text(title, style: t.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ),
                ),
                ?trailing,
                action,
              ],
            ),
    );
  }
}

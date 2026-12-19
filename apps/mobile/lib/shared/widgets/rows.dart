import 'package:flutter/material.dart';
import '../../theme/app_theme.dart' show rowTitleStyle;
import '../../theme/tokens.dart';
import '../motion.dart';
import '../scale.dart';
import '../sheet_surface.dart';
import '../top_bar.dart';
import 'time_labels.dart';
import 'trailing_share_row.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Circular icon button on a card-coloured disc (nav bar actions).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badge = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Small dot, e.g. "items to review".
  final bool badge;

  /// The glyph: 22 at 100% text, growing with the text size up to 26 (so it never reads as a dot beside a big title).
  static double iconSizeOf(BuildContext context) => MediaQuery.textScalerOf(context).scale(22).clamp(22.0, 26.0);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final glyph = iconSizeOf(context);
    // 44 at rest, 48 once the glyph has grown to 26 (the Material tap target is never under 48 either way).
    final box = glyph + 22;
    return Badge(
      isLabelVisible: badge,
      smallSize: 9,
      backgroundColor: c.expense,
      offset: const Offset(-6, 6),
      child: Pressable(
        scale: 0.9,
        // In a bar the glass fades as the bar collapses (TopBarScope); elsewhere it stays.
        child: TopBarGlass(
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: tooltip,
            onPressed: onPressed,
            style: IconButton.styleFrom(foregroundColor: c.ink, fixedSize: Size(box, box), minimumSize: Size(box, box)),
            icon: Icon(icon, size: glyph),
          ),
        ),
      ),
    );
  }
}

/// [text] that may wrap after the dots inside a host or address ("money.example.com" breaks after "money." and "example."),
/// so a long host never splits in the middle of a word. Zero-width, so nothing shows at rest; pass the plain text to
/// TalkBack (`semanticsLabel`) when the row speaks for itself.
String wrapAtDots(String text) => text.replaceAllMapped(RegExp(r'(?<=[A-Za-z])\.(?=[A-Za-z])'), (m) => '.\u200B');

/// A standalone rounded row tile (the reference lists: one card per row).
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(AppSpace.gutter),
    this.color,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(AppRadii.row);
    return Pressable(
      enabled: onTap != null || onLongPress != null,
      scale: 0.975,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: AppShadows.sm(context.brightness)),
        child: Material(
          color: color ?? c.card,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Money row (chip 44 = [AppSizes.tile], gap 12, 64 high with two lines): leading avatar/icon, bold title, grey status line, amount on
/// the right. The amount drops under the title at large text sizes.
class TxnRow extends StatelessWidget {
  const TxnRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.subtitleIcon,
    this.subtitleIconLabel,
    this.trailing,
    this.extra = const [],
    this.highlight,
  });
  final Widget leading;
  final String title;

  /// Search text to set bold inside the title.
  final String? highlight;
  final String? subtitle;
  final IconData? subtitleIcon;

  /// Spoken for the icon (e.g. "SMS"), since it carries meaning.
  final String? subtitleIconLabel;
  final Widget? trailing;

  /// Extra lines under the subtitle (chips, reasons).
  final List<Widget> extra;

  /// Vertical padding that makes a row with the 44 chip [ListRow.twoLineHeight] (64) high.
  static const verticalPadding = (ListRow.twoLineHeight - AppSizes.tile) / 2;

  /// Where the row's text starts: padding 16 + the 44 chip + the 12 gap. The divider of a money row starts here.
  static const dividerIndent = AppSpace.gutter + AppSizes.tile + AppSpace.m;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Row(
      crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        leading,
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                highlightMatches(title, highlight ?? '', style: rowTitleStyle(context)),
                maxLines: stacked ? null : 1,
                overflow: stacked ? null : TextOverflow.ellipsis,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    text: subtitle,
                    children: [
                      if (subtitleIcon != null) ...[
                        const TextSpan(text: ' '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Icon(subtitleIcon, size: 13, color: c.ink3, semanticLabel: subtitleIconLabel),
                        ),
                      ],
                    ],
                  ),
                  style: t.bodySmall,
                  maxLines: stacked ? null : 1,
                  overflow: stacked ? null : TextOverflow.ellipsis,
                ),
              ],
              if (stacked && trailing != null) ...[const SizedBox(height: 4), trailing!],
              ...extra,
            ],
          ),
        ),
        if (!stacked && trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// iOS inset grouped list: small header, one rounded card, hairline
/// separators inset to where row text starts ([ListRow.textInset] by
/// default; pass [dividerIndent] for rows with a different leading width).
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    this.header,
    required this.children,
    this.footer,
    this.dividerIndent,
    this.headerTop = AppSpace.l,
  });
  final String? header;

  /// Room above the label (24, the gap between groups). A first group right under a page title passes 0: the page
  /// already leaves 16 under the title baseline, so the built-in 24 would double it (spacing re-audit R5). A caller
  /// that wants more room than 24 adds it here, never as its own spacer above the group.
  final double headerTop;
  final List<Widget> children;
  final String? footer;
  /// Where the hairlines start; null is where [ListRow] text starts at the current text size.
  final double? dividerIndent;

  /// The group label's style: the theme's `labelMedium` (13/500) in ink2, sentence case. A skeleton for this header
  /// measures the same style. [DayHeader] uses it too.
  static TextStyle? headerStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelMedium?.copyWith(color: context.colors.ink2);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null)
          Padding(
            padding: EdgeInsets.fromLTRB(AppSpace.gutter, headerTop, AppSpace.gutter, AppSpace.s),
            child: Semantics(
              header: true,
              child: Text(header!, style: headerStyle(context)),
            ),
          ),
        Card(
          // On a sheet the card would vanish into the sheet (same tone in both themes): [SheetSurfaceScope] asks for card2
          // and, in dark, the line hairline.
          color: SheetSurfaceScope.groupColor(context),
          shape: SheetSurfaceScope.groupShape(context),
          child: Card2GroupScope.wrap(
            context,
            Column(
            children: [
              for (final (i, w) in children.indexed) ...[
                // On a sheet the group is `card2`, where the theme's `line2` hairline is about 1.04:1 (invisible): use `line` there.
                if (i > 0)
                  Divider(
                    indent: dividerIndent ?? ListRow.textInsetOf(context),
                    color: SheetSurfaceScope.of(context) ? c.line : null,
                  ),
                w,
              ],
            ],
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, 0),
            child: Text(footer!, style: t.bodySmall?.copyWith(color: c.ink3)),
          ),
      ],
    );
  }
}

/// The leading icon of a [ListRow]: a round neutral token (`card2` fill, `ink2` glyph, both themes). Chrome icons carry no
/// colour of their own (design.md, colour rules), so [color] is ignored unless [meaningful] is true (or the token is built
/// with [RowIcon.tinted]): use that only where the colour says something, an income or expense mark, a colour the person
/// chose for a category, or a warning / error status. One colour per row.
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, this.color = RowColors.graphite, this.letter, this.meaningful = false});

  /// A token whose colour carries meaning (income or expense, a person's own category colour, warning or error).
  const RowIcon.tinted(this.icon, {super.key, required this.color, this.letter}) : meaningful = true;
  final IconData? icon;

  /// The meaningful colour; ignored while [meaningful] is false.
  final Color color;

  /// Shown instead of [icon] (e.g. an app's initial).
  final String? letter;

  /// Draw [color] (a tint behind the glyph) instead of the neutral token.
  final bool meaningful;

  /// The token at 100% text; [sizeOf] grows it with the text size.
  static const size = AppSizes.tileSm;

  /// The token's diameter at the current text size: [size] at 100%, up to 1.6x.
  static double sizeOf(BuildContext context) => scaledIconSize(context, size);

  @override
  Widget build(BuildContext context) {
    final light = context.brightness == Brightness.light;
    final c = context.colors;
    final glyph = !meaningful ? c.ink2 : (light ? Color.lerp(color, c.ink, 0.28)! : color);
    // In a `card2` group (a group on a sheet, [Card2GroupScope]) the group behind the token is `card2` too, so the neutral disc steps off it: `card` (white) in light,
    // `bg` (darker than the group) in dark (spacing re-audit R6).
    final onSheet = Card2GroupScope.of(context);
    final neutral = onSheet ? (light ? c.card : c.bg) : c.card2;
    final fill = !meaningful ? neutral : color.withValues(alpha: light ? 0.16 : 0.2);
    final box = sizeOf(context);
    return ExcludeSemantics(
      child: Container(
        width: box,
        height: box,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: letter != null
            // The letter is text, so the text scaler already grows it; a box sized from the same scale holds it.
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(letter!, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: glyph, fontWeight: FontWeight.w600, height: 1)),
              )
            : Icon(icon, size: scaledIconSize(context, 17), color: glyph),
      ),
    );
  }
}

/// One row primitive for settings, pickers, forms and facts: optional
/// leading [RowIcon], a one-line title, and on the right a value, a
/// control or a chevron. Every row is the same height; at large text
/// sizes the value drops under the title instead of truncating.
///
/// [warn] draws an amber alert glyph before the value (or before the
/// subtitle when there is no value): status that needs action is never
/// shown as plain "On". [destructive] is red text; it is centred only on a row
/// with no icon, chevron or trailing widget (a lone button row in its own group,
/// like Disconnect). With an icon or chevron it starts where the other rows do.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.value,
    this.trailing,
    this.chevron = false,
    this.warn = false,
    this.destructive = false,
    this.onTap,
    this.semanticsLabel,
    this.tabularValue = false,
    this.valueBelow = false,
    this.valueColor,
    this.valueBeforeSubtitle = false,
  });

  final String title;
  final Widget? leading;
  final String? subtitle;
  final String? value;

  /// Put [value] under the title (and subtitle) at every text size, as it already is past 1.3x text: for a long value or an
  /// action ("Check again") that would squeeze the text column.
  final bool valueBelow;

  /// The value's colour when it is an action, not a fact (a fix link: pass `context.colors.link`, 4.5:1 on a card in both
  /// themes). Null is ink3; [warn] keeps its own warning colour.
  final Color? valueColor;

  /// When [value] is stacked under the title (large text or [valueBelow]), put it before the subtitle instead of after
  /// it: title, value, subtitle (an account field: "Account / Salary / HDFC · •• 4321").
  final bool valueBeforeSubtitle;

  /// Draw [value] with tabular figures (money in a list, so the digits line up row to row).
  final bool tabularValue;
  final Widget? trailing;
  final bool chevron;
  final bool warn;
  final bool destructive;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  /// Where title text starts when [leading] is a [RowIcon]: 16 + 36 + 12 = 64 from the card edge.
  static const textInset = AppSpace.gutter + RowIcon.size + AppSpace.m;

  /// [textInset] at the current text size (the [RowIcon] grows with it).
  static double textInsetOf(BuildContext context) => AppSpace.gutter + RowIcon.sizeOf(context) + AppSpace.m;

  /// The most of the row a trailing value may take at normal text sizes (the one trailing rule, as in [TxnRow]; past 1.3x
  /// text the value stacks under the title instead).
  static const trailingShare = 0.4;

  /// A one-line row is 52 high, a row with a subtitle 64 (see [minHeightFor]).
  static const minHeight = 52.0;
  static const twoLineHeight = 64.0;

  /// The row's minimum height: [twoLineHeight] with a subtitle, else [minHeight].
  static double minHeightFor({required bool subtitle}) => subtitle ? twoLineHeight : minHeight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // Title and subtitle take two lines at every size (a cut line hides the useful half); [large] lets them run on.
    final titleLines = large ? null : 2;
    final titleStyle = t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: destructive ? c.expense : c.ink);
    final stackValue = large || valueBelow;
    final centred = destructive && leading == null && !chevron && trailing == null && value == null;

    final valueWidget = value == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (warn) ...[
                Icon(LucideIcons.circleAlert, size: scaledIconSize(context, 17), color: c.amberText),
                const SizedBox(width: AppSpace.xs),
              ],
              Flexible(
                child: Text(
                  value!,
                  // One word (an email, a host) is never split across lines: it ellipsizes, TalkBack still reads it all.
                  maxLines: large && value!.contains(' ') ? null : 1,
                  overflow: large && value!.contains(' ') ? null : TextOverflow.ellipsis,
                  style: t.bodyLarge?.copyWith(
                    color: warn ? c.onWarningSurface : (valueColor ?? c.ink3),
                    fontFeatures: tabularValue ? const [FontFeature.tabularFigures()] : null,
                  ),
                ),
              ),
            ],
          );

    Widget titleBlock = Column(
      crossAxisAlignment: centred ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: titleStyle,
          textAlign: centred ? TextAlign.center : null,
          maxLines: titleLines,
          overflow: large ? null : TextOverflow.ellipsis,
        ),
        if (stackValue && valueBeforeSubtitle && valueWidget != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: valueWidget),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                // With no value, the alert glyph marks the subtitle instead.
                if (warn && value == null) ...[
                  Icon(LucideIcons.circleAlert, size: scaledIconSize(context, 14), color: c.amberText),
                  const SizedBox(width: AppSpace.xs),
                ],
                Flexible(
                  child: Text(
                    subtitle!,
                    style: warn && value == null ? t.bodySmall?.copyWith(color: c.onWarningSurface) : t.bodySmall,
                    maxLines: titleLines,
                    overflow: large ? null : TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (stackValue && !valueBeforeSubtitle && valueWidget != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: valueWidget),
      ],
    );

    // A Switch keeps its 48 dp touch height otherwise, which made a switch row 64: it shrink-wraps, and the whole row is
    // the touch target instead (the Switch still carries the toggled state for TalkBack).
    final toggle = trailing is Switch ? trailing as Switch : null;
    final shrunk = toggle == null
        ? trailing
        : Theme(data: Theme.of(context).copyWith(materialTapTargetSize: MaterialTapTargetSize.shrinkWrap), child: toggle);
    final tap = onTap ?? (toggle?.onChanged == null ? null : () => toggle!.onChanged!(!toggle.value));
    final hasSide = (!stackValue && valueWidget != null) || shrunk != null || chevron;
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeightFor(subtitle: subtitle != null)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: toggle == null || subtitle != null ? AppSpace.s : AppSpace.xs),
        // The value, switch and chevron together take at most [trailingShare] of the row (never a fixed width, so a
        // narrow window cannot overflow), and the title keeps the rest.
        child: hasSide
            ? TrailingShareRow(
                share: trailingShare,
                main: Row(
                  children: [
                    if (leading != null) ...[leading!, const SizedBox(width: AppSpace.m)],
                    Expanded(child: titleBlock),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!stackValue && valueWidget != null) ...[const SizedBox(width: AppSpace.m), Flexible(child: valueWidget)],
                    if (shrunk != null) ...[const SizedBox(width: AppSpace.s), shrunk],
                    if (chevron) ...[
                      const SizedBox(width: AppSpace.xs),
                      Icon(LucideIcons.chevronRight, color: c.ink3, size: scaledIconSize(context, 22)),
                    ],
                  ],
                ),
              )
            : Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: AppSpace.m)],
                  Expanded(child: titleBlock),
                ],
              ),
      ),
    );

    final tappable = tap == null ? row : InkWell(onTap: tap, excludeFromSemantics: onTap == null, child: row);
    // A switch row with no tap of its own is ONE node for TalkBack: the label, the toggled state and the toggle action
    // (the Switch inside is hidden, so it never reads as a second control).
    if (toggle != null && onTap == null) {
      return Semantics(
        container: true,
        excludeSemantics: true,
        label: semanticsLabel ?? [title, ?subtitle].join(', '),
        toggled: toggle.value,
        enabled: tap != null,
        onTap: tap,
        child: tappable,
      );
    }
    return Semantics(button: onTap != null, label: semanticsLabel, child: tappable);
  }
}

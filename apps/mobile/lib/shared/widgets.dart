import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../core/api/api_error.dart' show ApiException;
import '../core/api/models.dart' show Category;
import '../core/category_style.dart';
import '../core/mask.dart';
import '../core/money.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'liquid_glass.dart';
import 'error_text.dart';
import 'motion.dart';
import 'skeleton.dart';

/// Signed amount (tabular figures) with a spoken label for TalkBack:
/// "Debit, 250 rupees, Swiggy". Direction is carried by the sign and the
/// semantic label, colour is only a supplement.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.paise,
    required this.isCredit,
    this.counterparty,
    this.size = 15,
    this.showSign = true,
    this.neutral = false,
  });

  final int paise;
  final bool isCredit;
  final String? counterparty;
  final double size;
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
        style: moneyStyle(context, size: size, color: neutral ? c.ink : (isCredit ? c.income : c.expense)),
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

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.actionLabel, this.onAction});
  final String title;
  final Widget? trailing;

  /// Right-aligned text link, e.g. "See all".
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpace.l, 0, AppSpace.s),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: t.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          ?trailing,
          if (actionLabel != null)
            // Capped so a long label never squeezes the title to nothing.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.link,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  actionLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelMedium?.copyWith(color: context.colors.link, fontSize: 15),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round tinted badge behind a leading icon (list rows, status tiles).
/// [tint] null draws the neutral card-2 fill. [brand] draws the brand
/// gradient with a white glyph, reserved for account icons.
class TileIcon extends StatelessWidget {
  const TileIcon(this.icon, {super.key, this.tint, this.size = 40, this.square = false, this.brand = false});
  final IconData icon;
  final Color? tint;
  final double size;

  /// Rounded square (settings rows, tiles) instead of a circle.
  final bool square;

  /// Brand gradient fill instead of a flat tint.
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(size * 0.3) : null,
        color: brand ? null : (tint == null ? c.card2 : tint!.withValues(alpha: 0.14)),
        gradient: brand ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c.brand) : null,
      ),
      child: Icon(icon, size: size * 0.48, color: brand ? c.onHero : (tint ?? c.ink2)),
    );
  }
}

/// Squircle with the category's glyph on a soft tint of its own colour
/// (Apple Wallet / Health style). Decorative: the row's text names the
/// category, so it is hidden from TalkBack.
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, this.size = 44, this.icon, this.color}) : styled = null;

  /// A tile for a stored Trace category (null: the neutral tile, as for a transfer).
  CategoryTile.of(Category? category, {super.key, this.size = 44, this.icon, this.color})
      : category = category?.name ?? '',
        styled = categoryStyleOf(category);
  final String category;
  final CategoryStyle? styled;
  final double size;

  /// Overrides the category glyph/colour (e.g. income arrow, transfer).
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final st = styled ?? categoryStyle(category);
    final tone = color ?? st.color;
    final light = context.brightness == Brightness.light;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.32),
          color: tone.withValues(alpha: light ? 0.14 : 0.2),
        ),
        child: Icon(icon ?? st.icon, size: size * 0.5, color: tone),
      ),
    );
  }
}

/// Initials avatar: a soft gradient picked from the name (stable per
/// merchant, like Contacts), or a [tint] fill (e.g. income rows).
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 40, this.tint});
  final String name;
  final double size;
  final Color? tint;

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts[0][0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final light = context.brightness == Brightness.light;
    final pair = AppGradients.avatars[name.codeUnits.fold(0, (a, b) => a + b) % AppGradients.avatars.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tint?.withValues(alpha: light ? 0.14 : 0.2),
          gradient: tint != null
              ? null
              : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: pair),
        ),
        // Sized to the circle, not the text setting: it is decorative and
        // hidden from TalkBack, and scaling it would overflow the circle.
        child: Text(
          initialsOf(name),
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: size * 0.38, color: tint ?? Colors.white, height: 1),
        ),
      ),
    );
  }
}

/// Icon + text pill. Never colour alone.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.icon, required this.label, this.tone = PillTone.neutral});
  final IconData icon;
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (tone) {
      PillTone.good => (c.income.withValues(alpha: 0.12), c.ink),
      PillTone.bad => (c.expense.withValues(alpha: 0.12), c.ink),
      PillTone.warn => (c.warningSurface, c.onWarningSurface),
      PillTone.neutral => (Color.alphaBlend(c.card2, c.bg), c.ink2),
    };
    final iconColor = switch (tone) {
      PillTone.good => c.income,
      PillTone.bad => c.expense,
      PillTone.warn => c.onWarningSurface,
      PillTone.neutral => c.ink2,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

enum PillTone { good, bad, warn, neutral }

/// Inline status/error line (status lives in the UI, not in alerts).
class InlineMessage extends StatelessWidget {
  const InlineMessage({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
    this.warn = false,
    this.action,
  });
  final String message;
  final IconData icon;
  final bool warn;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (message == ApiException.notConnectedMessage) return const SizedBox.shrink(); // see ErrorState
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: warn ? c.warningSurface : Color.alphaBlend(c.card2, c.bg),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: warn ? c.onWarningSurface : c.ink2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: warn ? c.onWarningSurface : c.ink),
                  ),
                ),
              ],
            ),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 8), child: action),
          ],
        ),
      ),
    );
  }
}

/// Mono block for raw message text.
class RawTextBlock extends StatefulWidget {
  const RawTextBlock({super.key, required this.text, this.label, this.mask = false});
  final String? text;
  final String? label;

  /// Hide long digit runs (card and account numbers) until the person asks
  /// to see the whole message. Used next to the parsed fields in review.
  final bool mask;

  @override
  State<RawTextBlock> createState() => _RawTextBlockState();
}

class _RawTextBlockState extends State<RawTextBlock> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final raw = widget.text;
    final masked = raw != null && widget.mask && !_revealed ? maskSensitiveDigits(raw) : raw;
    final canReveal = raw != null && widget.mask && maskSensitiveDigits(raw) != raw;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(c.card2, c.bg),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: c.line2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(widget.label!, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c.ink2)),
            ),
          SelectableText(
            masked ?? 'Original message unavailable.',
            style: TextStyle(fontFamily: kMoneyFamily, fontSize: 13, height: 1.4, color: raw == null ? c.ink3 : c.ink),
          ),
          if (canReveal)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  Haptics.select();
                  setState(() => _revealed = !_revealed);
                },
                child: Text(_revealed ? 'Hide numbers' : 'Show full message'),
              ),
            ),
        ],
      ),
    );
  }
}

String relativeTime(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = n.difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return '${t.day}/${t.month}/${t.year}';
}

/// "Today" / "Yesterday" / "19 November" (year added when not this year).
String dayLabel(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final local = t.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(n.year, n.month, n.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat(local.year == n.year ? 'd MMMM' : 'd MMMM y').format(local);
}

/// Groups [items] (already newest first) into consecutive day buckets.
List<({String label, List<T> items})> groupByDay<T>(Iterable<T> items, DateTime Function(T) dateOf, {DateTime? now}) {
  final out = <({String label, List<T> items})>[];
  for (final it in items) {
    final label = dayLabel(dateOf(it), now: now);
    if (out.isNotEmpty && out.last.label == label) {
      out.last.items.add(it);
    } else {
      out.add((label: label, items: [it]));
    }
  }
  return out;
}

/// Day header above a group of rows, aligned with the group's text inset.
class DayHeader extends StatelessWidget {
  const DayHeader(this.label, {super.key, this.trailing, this.action});
  final String label;

  /// A text action on the right (e.g. "Confirm all" on the first day).
  final Widget? action;

  /// Right-aligned note, e.g. the day's net amount.
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = t.labelLarge?.copyWith(color: context.colors.ink2, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.l, AppSpace.gutter, AppSpace.s),
      child: Row(
        // Both ends may wrap at large text instead of overflowing the row.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Semantics(header: true, child: Text(label, style: style)),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: moneyStyle(context, size: 13, weight: FontWeight.w500, color: context.colors.ink3),
            ),
          if (action != null) Flexible(child: action!),
        ],
      ),
    );
  }
}

/// [text] with every case-insensitive match of [query] set bold.
TextSpan highlightMatches(String text, String query, {TextStyle? style}) {
  final q = query.trim();
  if (q.isEmpty) return TextSpan(text: text, style: style);
  final lower = text.toLowerCase();
  final needle = q.toLowerCase();
  final spans = <TextSpan>[];
  var i = 0;
  while (true) {
    final at = lower.indexOf(needle, i);
    if (at < 0) {
      spans.add(TextSpan(text: text.substring(i)));
      break;
    }
    if (at > i) spans.add(TextSpan(text: text.substring(i, at)));
    spans.add(TextSpan(text: text.substring(at, at + needle.length), style: const TextStyle(fontWeight: FontWeight.w800)));
    i = at + needle.length;
  }
  return TextSpan(style: style, children: spans);
}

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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Badge(
      isLabelVisible: badge,
      smallSize: 9,
      backgroundColor: c.expense,
      offset: const Offset(-6, 6),
      child: Pressable(
        scale: 0.9,
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: AppShadows.sm(context.brightness)),
          child: LiquidGlass(
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              style: IconButton.styleFrom(foregroundColor: c.ink, fixedSize: const Size(44, 44)),
              icon: Icon(icon, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

/// A standalone rounded row tile (the reference lists: one card per row).
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(14),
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

/// Row content: leading avatar/icon, bold title, grey status line, amount on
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Row(
      crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                highlightMatches(title, highlight ?? '', style: t.titleSmall),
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
    this.dividerIndent = ListRow.textInset,
  });
  final String? header;
  final List<Widget> children;
  final String? footer;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.l, AppSpace.gutter, AppSpace.s),
            child: Semantics(
              header: true,
              child: Text(header!, style: t.titleSmall?.copyWith(color: c.ink2)),
            ),
          ),
        Card(
          child: Column(
            children: [
              for (final (i, w) in children.indexed) ...[if (i > 0) Divider(indent: dividerIndent), w],
            ],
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

/// A round token tinted with the row's colour and its glyph in that colour (deepened a touch in light so it reads on
/// white): the leading icon of a [ListRow]. One colour per row, from [RowColors].
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, this.color = RowColors.graphite, this.letter});
  final IconData? icon;
  final Color color;

  /// Shown instead of [icon] (e.g. an app's initial).
  final String? letter;

  static const size = 32.0;

  @override
  Widget build(BuildContext context) {
    final light = context.brightness == Brightness.light;
    final glyph = light ? Color.lerp(color, context.colors.ink, 0.28)! : color;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: light ? 0.16 : 0.2), shape: BoxShape.circle),
        child: letter != null
            ? Text(letter!, style: TextStyle(color: glyph, fontWeight: FontWeight.w700, fontSize: 15, height: 1))
            : Icon(icon, size: 17, color: glyph),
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
  });

  final String title;
  final Widget? leading;
  final String? subtitle;
  final String? value;

  /// Draw [value] with tabular figures (money in a list, so the digits line up row to row).
  final bool tabularValue;
  final Widget? trailing;
  final bool chevron;
  final bool warn;
  final bool destructive;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  /// Where title text starts when [leading] is a [RowIcon]: 16 + 30 + 14.
  static const textInset = AppSpace.gutter + RowIcon.size + 14;
  static const minHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final titleStyle = t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: destructive ? c.expense : c.ink);
    final centred = destructive && leading == null && !chevron && trailing == null && value == null;

    final valueWidget = value == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (warn) ...[
                Icon(Icons.error_rounded, size: 17, color: RowColors.amber),
                const SizedBox(width: AppSpace.xs),
              ],
              Flexible(
                child: Text(
                  value!,
                  maxLines: large ? null : 1,
                  overflow: large ? null : TextOverflow.ellipsis,
                  style: t.bodyLarge?.copyWith(
                    color: warn ? c.onWarningSurface : c.ink3,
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
          maxLines: large ? null : 1,
          overflow: large ? null : TextOverflow.ellipsis,
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                // With no value, the alert glyph marks the subtitle instead.
                if (warn && value == null) ...[
                  Icon(Icons.error_rounded, size: 14, color: RowColors.amber),
                  const SizedBox(width: AppSpace.xs),
                ],
                Flexible(
                  child: Text(
                    subtitle!,
                    style: warn && value == null ? t.bodySmall?.copyWith(color: c.onWarningSurface) : t.bodySmall,
                    maxLines: large ? null : 1,
                    overflow: large ? null : TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (large && valueWidget != null) Padding(padding: const EdgeInsets.only(top: 2), child: valueWidget),
      ],
    );

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 14)],
            Expanded(child: titleBlock),
            if (!large && valueWidget != null) ...[
              const SizedBox(width: AppSpace.m),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: valueWidget),
            ],
            if (trailing != null) ...[const SizedBox(width: AppSpace.s), trailing!],
            if (chevron) ...[
              const SizedBox(width: AppSpace.xs),
              Icon(Icons.chevron_right_rounded, color: c.ink3, size: 22),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      label: semanticsLabel,
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// Loading placeholder block, its own "Loading" node. Inside a [SkeletonRegion] use [SkeletonBox] instead.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, required this.height, this.radius = AppRadii.row});
  final double height;
  final double radius;
  @override
  Widget build(BuildContext context) => SkeletonRegion(child: SkeletonBox(height: height, radius: radius));
}

/// Loading placeholder shaped like a list of transaction rows (avatar,
/// two text lines, an amount), so the real rows land where the placeholder
/// was and nothing jumps. [standalone] draws one tile per row (Review),
/// otherwise one grouped card with dividers (Home, Activity).
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.count = 3, this.standalone = false});
  final int count;
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = Color.alphaBlend(c.card2, c.bg);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(h / 2)),
    );
    Widget row() => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: standalone ? AppSpace.m + 2 : AppSpace.gutter,
        vertical: standalone ? 14 : AppSpace.m,
      ),
      child: Row(
        children: [
          Container(width: AppSizes.tile, height: AppSizes.tile, decoration: BoxDecoration(color: fill, shape: BoxShape.circle)),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [bar(120, 14), const SizedBox(height: AppSpace.s), bar(80, 11)],
            ),
          ),
          bar(56, 14),
        ],
      ),
    );
    Widget tile(Widget child) => DecoratedBox(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
      child: child,
    );
    return SkeletonRegion(
        child: standalone
            ? Column(
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.rowGap),
                    tile(row()),
                  ],
                ],
              )
            : tile(
                Column(
                  children: [
                    for (var i = 0; i < count; i++) ...[
                      if (i > 0) Divider(indent: AppSpace.gutter + AppSizes.tile + AppSpace.m, height: 1),
                      row(),
                    ],
                  ],
                ),
              ),
    );
  }
}

/// Friendly empty state: icon, title, one line, optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.l),
      child: Column(
        children: [
          TileIcon(icon, size: 56),
          const SizedBox(height: AppSpace.m),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(message!, style: t.bodyMedium, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: AppSpace.gutter), action!],
        ],
      ),
    );
  }
}

/// The words for a failed load, by cause (`docs/guidelines/states.md`, Errors): what happened and what to do.
({String title, String message}) errorCopy(Object? error, {String? subject, String? message}) {
  final couldnt = subject == null ? "Couldn't load" : "Couldn't load $subject";
  return switch (errorCauseOf(error)) {
    ErrorCause.offline => (title: couldnt, message: 'Check your connection and try again.'),
    ErrorCause.server => (
      title: 'Something went wrong on our side',
      message: 'Your data is safe. Try again in a minute.',
    ),
    ErrorCause.notFound => (title: "This isn't here any more", message: 'It may have moved or been deleted.'),
    ErrorCause.other => (title: couldnt, message: message ?? errorText(error)),
  };
}

/// "Reference 8f3a2c1d" in small secondary text with a copy button, so support can find the log line.
class ErrorReference extends StatelessWidget {
  const ErrorReference(this.reference, {super.key, this.center = true});
  final String reference;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        Flexible(child: SelectableText('Reference $reference', style: t.bodySmall)),
        IconButton(
          tooltip: 'Copy reference',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: Icon(Icons.copy_rounded, color: context.colors.ink2),
          onPressed: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            await Clipboard.setData(ClipboardData(text: reference));
            messenger
              ?..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Reference copied')));
          },
        ),
      ],
    );
  }
}

/// A page region that failed to load: an icon, a title and a line per cause (offline, server, not found, other),
/// Retry, and the reference when there is one. Pass [error] for the copy by cause; [message] alone keeps the old
/// single-line form. Shows nothing when there is simply no session (after Sign out). Announced when it appears.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.message,
    this.error,
    required this.onRetry,
    this.subject,
    this.reference,
    this.action,
  });

  /// Overrides the line under the title for an error the copy by cause does not know.
  final String? message;
  final Object? error;
  final VoidCallback? onRetry;

  /// What failed to load, for the title: "your accounts" reads "Couldn't load your accounts".
  final String? subject;

  /// Shown under the button; [error]'s request id when null.
  final String? reference;

  /// A way out instead of Retry (a not-found page: "Back to cards").
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (message == ApiException.notConnectedMessage || isNotConnected(error)) {
      return const SizedBox.shrink(); // no key (after Disconnect): nothing to retry, nothing to flash
    }
    final t = Theme.of(context).textTheme;
    final copy = errorCopy(error, subject: subject, message: message);
    final cause = errorCauseOf(error);
    final ref = reference ?? errorReference(error);
    final retry = onRetry == null || (cause == ErrorCause.notFound && action != null)
        ? null
        : OutlinedButton(onPressed: onRetry, child: const Text('Retry'));
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.l),
        child: Column(
          children: [
            TileIcon(
              switch (cause) {
                ErrorCause.offline => Icons.cloud_off_outlined,
                ErrorCause.notFound => Icons.search_off_rounded,
                _ => Icons.error_outline_rounded,
              },
              size: 56,
            ),
            const SizedBox(height: AppSpace.m),
            Semantics(header: true, child: Text(copy.title, style: t.titleMedium, textAlign: TextAlign.center)),
            const SizedBox(height: AppSpace.xs),
            Text(copy.message, style: t.bodyMedium, textAlign: TextAlign.center),
            if (retry != null || action != null) ...[
              const SizedBox(height: AppSpace.gutter),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpace.s,
                runSpacing: AppSpace.s,
                children: [?action, ?retry],
              ),
            ],
            if (ref != null) ...[const SizedBox(height: AppSpace.s), ErrorReference(ref)],
          ],
        ),
      ),
    );
  }
}

/// The card-sized form of [ErrorState], for one part of a page that failed while the rest stands (a hero, a group of
/// rows): an icon, a title and a line by cause, and Retry, in a quiet warning card.
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.error, required this.onRetry, this.subject, this.message});
  final Object? error;
  final VoidCallback? onRetry;
  final String? subject;
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (isNotConnected(error)) return const SizedBox.shrink();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final copy = errorCopy(error, subject: subject, message: message);
    final ref = errorReference(error);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.gutter, AppSpace.gutter, AppSpace.s),
        decoration: BoxDecoration(color: c.warningSurface, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  errorCauseOf(error) == ErrorCause.offline ? Icons.cloud_off_outlined : Icons.error_outline_rounded,
                  size: 20,
                  color: c.onWarningSurface,
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(copy.title, style: t.titleSmall?.copyWith(color: c.onWarningSurface)),
                      const SizedBox(height: 2),
                      Text(copy.message, style: t.bodyMedium?.copyWith(color: c.onWarningSurface)),
                      if (ref != null) ErrorReference(ref, center: false),
                    ],
                  ),
                ),
              ],
            ),
            if (onRetry != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(foregroundColor: c.onWarningSurface),
                  child: const Text('Retry'),
                ),
              )
            else
              const SizedBox(height: AppSpace.s),
          ],
        ),
      ),
    );
  }
}

/// Tinted filter chip with a chevron, used to pick an account. Quiet by
/// design: it filters the list, it is not the page's primary action. [detail]
/// is a quieter second part after the label (an account's "HDFC · •• 4321").
/// The pill draws 36 tall but takes taps over [AppSizes.fieldTarget].
class AccountPill extends StatelessWidget {
  const AccountPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = Icons.account_balance_wallet_outlined,
    this.semanticsHint,
    this.detail,
    this.semanticsLabel,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData icon;
  final String? semanticsHint;
  final String? detail;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final fg = c.ink;
    final labelStyle = t.labelLarge?.copyWith(color: fg, fontSize: 14, fontWeight: FontWeight.w600);
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      hint: semanticsHint,
      excludeSemantics: true,
      child: GestureDetector(
        // The space around the pill up to 48 tall is part of its target.
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Pressable(
              child: Material(
                color: Color.alphaBlend(c.card2, c.bg),
                // A picker trigger: the outline holds 3:1 on the page (WCAG 1.4.11).
                shape: StadiumBorder(side: BorderSide(color: c.fieldBorder)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.m, 6, AppSpace.s, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: c.ink2),
                          const SizedBox(width: AppSpace.s),
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                text: label,
                                children: [
                                  if (detail != null)
                                    TextSpan(
                                      text: '  $detail',
                                      style: t.bodySmall?.copyWith(color: c.ink2),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: labelStyle,
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: c.ink2),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks what sits on the hero card ([HeroCard] puts it there), so a control can pick the colours that read on that
/// surface instead of the page's.
class HeroSurfaceScope extends InheritedWidget {
  const HeroSurfaceScope({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<HeroSurfaceScope>() != null;

  @override
  bool updateShouldNotify(HeroSurfaceScope old) => false;
}

/// iOS segmented control: capsule track, raised thumb on the selection.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.countOf,
  });
  final List<T> values;
  final String Function(T) labelOf;
  final int? Function(T)? countOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final index = values.indexOf(selected);
    final light = context.brightness == Brightness.light;
    // Light: grey track, white thumb. Dark: the thumb must be the lighter
    // of the two, so the track drops to the card tone.
    final thumb = BoxDecoration(
      color: light ? c.card : AppFixed.segmentThumbDark,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      boxShadow: AppShadows.sm(context.brightness),
    );

    Widget seg(T v, {bool drawThumb = false}) {
      final on = v == selected;
      final n = countOf?.call(v);
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (on) return;
            Haptics.select();
            onChanged(v);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            alignment: Alignment.center,
            decoration: drawThumb && on ? thumb : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AnimatedDefaultTextStyle(
                    duration: Motion.of(context, Motion.fast),
                    style: t.labelMedium!.copyWith(color: on ? c.ink : c.ink2, fontWeight: FontWeight.w700),
                    child: Text(labelOf(v), textAlign: TextAlign.center),
                  ),
                ),
                if (n != null && n > 0) ...[
                  const SizedBox(width: 6),
                  Pop(
                    value: n,
                    child: Text(
                      '$n',
                      style: t.labelMedium?.copyWith(color: c.ink3, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // Dark on the hero card: the card tone almost matches the lifted hero surface, so the track sinks to the page tone
    // (a recessed well) with the hero's hairline round it; the thumb then stands clear of it (test/contrast_test.dart).
    final onHero = !light && HeroSurfaceScope.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      // Wrapped onto several lines at large text, a pill radius would make an oval: a card radius there.
      decoration: BoxDecoration(
        color: light ? c.card2 : (onHero ? c.bg : c.card),
        border: onHero ? Border.all(color: c.heroLine) : null,
        borderRadius: BorderRadius.circular(large ? AppRadii.lg : AppRadii.pill),
      ),
      child: large
          ? Wrap(alignment: WrapAlignment.center, children: [for (final v in values) seg(v, drawThumb: true)])
          // Thumb slides under the labels with a soft spring.
          : Stack(
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: Alignment(values.length == 1 ? 0 : -1 + 2 * index / (values.length - 1), 0),
                    duration: Motion.of(context, Motion.base),
                    curve: Motion.settle,
                    child: FractionallySizedBox(
                      widthFactor: 1 / values.length,
                      heightFactor: 1,
                      child: DecoratedBox(decoration: thumb),
                    ),
                  ),
                ),
                Row(children: [for (final v in values) Expanded(child: seg(v))]),
              ],
            ),
    );
  }
}

/// Applies one keypad press to an amount string: digits, one '.', at most
/// [decimals] decimals (2 for rupees; 0 for yen, so '.' does nothing; 3 for
/// dinar) and 9 whole digits; '<' deletes.
String applyKeypad(String current, String key, {int decimals = 2}) {
  if (key == '<') return current.isEmpty ? current : current.substring(0, current.length - 1);
  if (key == '.') {
    if (decimals == 0 || current.contains('.')) return current;
    return current.isEmpty ? '0.' : '$current.';
  }
  final dot = current.indexOf('.');
  if (dot >= 0 && current.length - dot > decimals) return current;
  if (dot < 0 && current.replaceAll(RegExp('^0+'), '').length >= 9) return current;
  if (current == '0') return key;
  return '$current$key';
}

/// 3x4 rounded number pad (the reference Pay screen).
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({super.key, required this.onKey, this.enabled = true});
  final ValueChanged<String> onKey;
  final bool enabled;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', '<'],
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget key(String k) {
      final label = switch (k) {
        '<' => 'Delete',
        '.' => 'Decimal point',
        _ => k,
      };
      return Padding(
        padding: const EdgeInsets.all(4),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            scale: 0.9,
            child: Material(
              color: Color.alphaBlend(c.card2, c.bg),
              borderRadius: BorderRadius.circular(AppRadii.md),
              child: InkWell(
                key: ValueKey('keypad-$k'),
                borderRadius: BorderRadius.circular(AppRadii.md),
                onTap: enabled
                    ? () {
                        Haptics.select();
                        onKey(k);
                      }
                    : null,
                child: SizedBox(
                  height: 50,
                  child: Center(
                    child: k == '<'
                        ? Icon(Icons.backspace_outlined, size: 20, color: c.ink)
                        : Text(k, style: moneyStyle(context, size: 20, weight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final r in _rows) Row(children: [for (final k in r) Expanded(child: key(k))]),
      ],
    );
  }
}

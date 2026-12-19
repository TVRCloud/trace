import 'package:flutter/material.dart';
import '../../core/api/models.dart' show Category;
import '../../core/category_style.dart';
import '../../theme/tokens.dart';
import '../scale.dart';

/// Badge behind a leading icon (list rows, status tiles): neutral `card2` fill with an `ink2` glyph. [tint] and [brand]
/// are drawn only when [meaningful] is true (colour that says something: status, income or expense); otherwise they are
/// ignored so chrome stays quiet.
class TileIcon extends StatelessWidget {
  const TileIcon(this.icon, {super.key, this.tint, this.size = AppSizes.tile, this.square = false, this.brand = false, this.meaningful = false});
  final IconData icon;
  final Color? tint;
  final double size;

  /// Rounded square instead of a circle. Kept for compatibility: money and settings rows are round (audit S3).
  final bool square;

  /// Brand gradient fill instead of a flat tint.
  final bool brand;

  /// Draw [tint] / [brand] instead of the neutral tile.
  final bool meaningful;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The tile and its glyph grow with the text size (up to 1.6x); 100% text draws [size] exactly.
    final size = scaledIconSize(context, this.size);
    final brand = meaningful && this.brand;
    final tint = meaningful ? this.tint : null;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(size * 0.3) : null,
        color: brand ? null : (tint == null ? c.card2 : tint.withValues(alpha: 0.14)),
        gradient: brand ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c.brand) : null,
      ),
      child: Icon(icon, size: size * 0.48, color: brand ? c.onHero : (tint ?? c.ink2)),
    );
  }
}

/// Round tile with the category's glyph on a soft tint of its own colour
/// (Apple Wallet / Health style). Decorative: the row's text names the
/// category, so it is hidden from TalkBack.
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, this.size = AppSizes.tile, this.icon, this.color, this.scales = true})
      : styled = null;

  /// A tile for a stored Trace category (null: the neutral tile, as for a transfer).
  CategoryTile.of(Category? category, {super.key, this.size = AppSizes.tile, this.icon, this.color, this.scales = true})
      : category = category?.name ?? '',
        styled = categoryStyleOf(category);
  final String category;
  final CategoryStyle? styled;
  final double size;

  /// Grows with the text size (up to 1.6x). Turn off only inside a fixed-extent parent (a picker cell, a placeholder
  /// of the same size, a decorative tour card).
  final bool scales;

  /// Overrides the category glyph/colour (e.g. income arrow, transfer).
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final st = styled ?? categoryStyle(category);
    final tone = color ?? st.color;
    final light = context.brightness == Brightness.light;
    // The chip grows with the text size (up to 1.6x), so its glyph keeps its share of the row at 200% (audit L1 / P1).
    final box = scales ? scaledIconSize(context, size) : size;
    return ExcludeSemantics(
      child: Container(
        width: box,
        height: box,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tone.withValues(alpha: light ? 0.14 : 0.2),
        ),
        child: Icon(icon ?? st.icon, size: box * 0.5, color: tone),
      ),
    );
  }
}

/// Initials avatar: a quiet `card2` disc with an `ink2` initial, or a [tint] fill when the colour means something (e.g.
/// income rows). No gradient: colour is not picked from the name.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = AppSizes.tile, this.tint});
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
    final c = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tint == null ? c.card2 : tint!.withValues(alpha: light ? 0.14 : 0.2),
        ),
        // Sized to the circle, not the text setting: it is decorative and
        // hidden from TalkBack, and scaling it would overflow the circle.
        child: Text(
          initialsOf(name),
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: size * 0.38, color: tint ?? c.ink2, height: 1),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/api/models.dart' show Category;
import '../../core/category_style.dart';
import '../../theme/tokens.dart';
import '../scale.dart';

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
    // The tile and its glyph grow with the text size (up to 1.6x); 100% text draws [size] exactly.
    final size = scaledIconSize(context, this.size);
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

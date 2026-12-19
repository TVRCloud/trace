import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// A selectable tile (icon over a label): a ring and a lift when chosen.
class AccountPickTile extends StatelessWidget {
  const AccountPickTile({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final light = context.brightness == Brightness.light;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            padding: const EdgeInsets.symmetric(
              vertical: AppSpace.m,
              horizontal: AppSpace.s,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              color: selected
                  ? color.withValues(alpha: light ? 0.14 : 0.22)
                  : c.card2,
              border: Border.all(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: selected ? color : c.ink2),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: t.labelMedium?.copyWith(
                      color: selected ? c.ink : c.ink2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A selectable text pill (card networks).
class AccountPickPill extends StatelessWidget {
  const AccountPickPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                color: selected ? c.link.withValues(alpha: 0.16) : c.card2,
                border: Border.all(
                  color: selected ? c.link : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Text(
                label,
                style: t.labelLarge?.copyWith(
                  color: selected ? c.link : c.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A field that opens a list instead of taking typing (the Bank row): drawn by the theme's own field decoration, so
/// its outline, label and helper match the text fields around it, with a chevron for the list.
class AccountFieldTrigger extends StatelessWidget {
  const AccountFieldTrigger({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.muted = false,
    this.helper,
    this.error,
  });
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool muted;
  final String? helper;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$label, $value${error == null ? '' : '. $error'}${helper == null ? '' : '. $helper'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.row),
        onTap: onTap == null
            ? null
            : () {
                Haptics.select();
                onTap!();
              },
        child: InputDecorator(
          isEmpty: false,
          // No floating label: the heading above the field already names it ([label] stays for TalkBack).
          decoration: InputDecoration(
            helperText: helper,
            helperMaxLines: 3,
            errorText: error,
            errorMaxLines: 3,
            enabled: onTap != null,
            suffixIcon: Icon(LucideIcons.chevronsUpDown, size: 18, color: c.ink2),
          ),
          child: Text(value, style: t.bodyLarge?.copyWith(color: muted ? c.ink2 : c.ink)),
        ),
      ),
    );
  }
}

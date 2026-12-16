import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/tokens.dart';

/// A quiet navigating link on Plan: ink at 500 with a trailing chevron. The ember is for the screen's one primary
/// action and "today", so a link like "Sort these" or "Edit budgets" never takes it.
class InkLink extends StatelessWidget {
  const InkLink({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label)),
          const SizedBox(width: 2),
          Icon(LucideIcons.chevronRight, size: 16, color: c.ink),
        ],
      ),
    );
  }
}

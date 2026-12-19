import 'package:flutter/material.dart';

import '../../features/activity/add_transaction_flow.dart';
import '../../theme/tokens.dart';
import '../haptics.dart';
import '../motion.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The round primary button beside the dock (under the rail on a wide window): a new expense, income, transfer
/// or loan entry. Presses in on touch-down; the sheet rises from the bottom edge it sits on. [size] shrinks with
/// the collapsed dock.
class NewEntryButton extends StatelessWidget {
  const NewEntryButton({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'New entry',
      excludeSemantics: true,
      child: Tooltip(
        message: 'New entry',
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            key: const Key('newEntry'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              addTransactionFlow(context);
            },
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary,
                // Light: a small, soft neutral lift (the large tier read as a grey disc under the button). Dark: a black shadow vanishes on the near-black page, so a faint halo of the
                // button's own off-white gives it depth instead.
                boxShadow: context.brightness == Brightness.light
                    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 12, offset: const Offset(0, 4))]
                    : [BoxShadow(color: c.primary.withValues(alpha: 0.14), blurRadius: 18, spreadRadius: 1)],
              ),
              child: Icon(LucideIcons.plus, size: size * 0.47, color: c.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

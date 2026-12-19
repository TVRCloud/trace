import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/session.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The person's initial on a quiet graphite disc, inside the trailing [TopBarCapsule] of every tab root. Opens Settings.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  /// The visible disc; the tap target is the whole 48 high capsule slot.
  static const size = 36.0;
  static const hit = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(signedInUserProvider.select((u) => u?.name.trim() ?? ''));
    return Semantics(
      button: true,
      label: 'Settings',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Settings',
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              context.push('/settings');
            },
            child: SizedBox(
              width: hit,
              height: hit,
              child: Center(child: ProfileAvatar(name: name, size: size, quiet: true)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round disc with the first letter of [name] (a person glyph when there is no name). It is always the quiet graphite disc:
/// `card2`, a hairline and an ink initial (the top bar and the Settings card). [quiet] is kept only so callers compile.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, this.size = 44, this.quiet = false});
  final String name;
  final double size;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final letter = name.isEmpty ? null : String.fromCharCode(name.runes.first).toUpperCase();
    final ink = c.ink;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.card2,
        border: Border.all(color: c.line, width: 0.5),
      ),
      alignment: Alignment.center,
      child: MediaQuery.withNoTextScaling(
        child: letter == null
            ? Icon(LucideIcons.user, color: ink, size: size * 0.5)
            : Text(
                letter,
                style: TextStyle(
                  fontFamily: kDisplayFamily,
                  fontWeight: FontWeight.w600,
                  fontSize: size * 0.42,
                  height: 1,
                  color: ink,
                ),
              ),
      ),
    );
  }
}

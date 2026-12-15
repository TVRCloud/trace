import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/session.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';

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

/// A round disc with the first letter of [name] (a person glyph when there is no name). [quiet] is a graphite disc
/// with a hairline and an ink initial (the top bar); otherwise one of the avatar gradients chosen by the name, with a
/// thin ring (the Settings card, where the avatar is the content).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, this.size = 44, this.quiet = false});
  final String name;
  final double size;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pair = AppGradients.avatars[name.codeUnits.fold(0, (a, b) => a + b) % AppGradients.avatars.length];
    final letter = name.isEmpty ? null : String.fromCharCode(name.runes.first).toUpperCase();
    final ink = quiet ? c.ink : AppFixed.white;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: quiet ? c.card2 : null,
        gradient: quiet ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: pair),
        border: quiet ? Border.all(color: c.line, width: 0.5) : Border.all(color: c.bg, width: 2),
        boxShadow: quiet ? null : AppShadows.sm(context.brightness),
      ),
      alignment: Alignment.center,
      child: MediaQuery.withNoTextScaling(
        child: letter == null
            ? Icon(Icons.person_rounded, color: ink, size: size * 0.5)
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

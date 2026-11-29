import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/home.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';

/// The person's initial on a round coloured disc, the last button of every tab's top bar. Opens Profile (everything
/// that used to be the Settings tab). The colour is picked from the name, so it stays the same between launches.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  static const size = 44.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(homeProvider.select((h) => h.value?.summary.userName?.trim() ?? ''));
    return Semantics(
      button: true,
      label: 'Profile',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Profile',
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              context.push('/settings');
            },
            child: ProfileAvatar(name: name, size: size),
          ),
        ),
      ),
    );
  }
}

/// A round disc with the first letter of [name] (a person glyph when there is no name), in one of the avatar
/// gradients chosen by the name. A thin light ring keeps it apart from a dark bar.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, this.size = 44});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pair = AppGradients.avatars[name.codeUnits.fold(0, (a, b) => a + b) % AppGradients.avatars.length];
    final letter = name.isEmpty ? null : String.fromCharCode(name.runes.first).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: pair),
        border: Border.all(color: c.bg, width: 2),
        boxShadow: AppShadows.sm(context.brightness),
      ),
      alignment: Alignment.center,
      child: MediaQuery.withNoTextScaling(
        child: letter == null
            ? Icon(Icons.person_rounded, color: AppFixed.white, size: size * 0.5)
            : Text(
                letter,
                style: TextStyle(
                  fontFamily: kDisplayFamily,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.42,
                  height: 1,
                  color: AppFixed.white,
                ),
              ),
      ),
    );
  }
}

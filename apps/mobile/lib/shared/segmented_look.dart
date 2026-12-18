import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'widgets/pills.dart' show HeroSurfaceScope;

/// The one look of every single-choice segmented control (audit H13): a grey capsule track and a raised thumb on the
/// selection, in ink. `SegmentedPills` draws it, and a control that builds its own [GlideSegments] (the Activity kind
/// switch, the entry kind switch, Debit / Credit) takes the track and thumb from here instead of inventing a tint, a
/// border or a grey fill. A kind colour belongs on the amount, not on the thumb.
abstract final class SegmentedLook {
  /// The capsule behind the segments. Light: `card2`. Dark: `card`, or the page tone on the dark hero card (a recessed
  /// well, so the thumb stands clear of it; `test/contrast_test.dart`).
  static Color track(BuildContext context) {
    final c = context.colors;
    if (context.brightness == Brightness.light) return c.card2;
    return HeroSurfaceScope.of(context) ? c.bg : c.card;
  }

  /// The track as a decoration: a capsule, or a card radius when segments wrap onto several rows at large text.
  static BoxDecoration trackDecoration(BuildContext context, {bool wrapped = false}) {
    final onHero = context.brightness == Brightness.dark && HeroSurfaceScope.of(context);
    return BoxDecoration(
      color: track(context),
      border: onHero ? Border.all(color: context.colors.heroLine) : null,
      borderRadius: BorderRadius.circular(wrapped ? AppRadii.lg : AppRadii.pill),
    );
  }

  /// The raised thumb. Light: white `card`. Dark: the lighter step ([AppFixed.segmentThumbDark]).
  static BoxDecoration thumb(BuildContext context) => BoxDecoration(
    color: context.brightness == Brightness.light ? context.colors.card : AppFixed.segmentThumbDark,
    borderRadius: BorderRadius.circular(AppRadii.pill),
    boxShadow: AppShadows.sm(context.brightness),
  );

  /// The thumb as a widget that fills the box the glide gives it.
  static Widget thumbPill(BuildContext context) => DecoratedBox(decoration: thumb(context));
}

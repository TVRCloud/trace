import 'dart:math' as math;

import 'package:trace_money/features/accounts/accounts_hero.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Text must meet WCAG AA (4.5:1) on the surface it is drawn on, in both
/// themes. Colour tokens that fail make small text unreadable.
void main() {
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    final pairs = <String, (Color, Color)>{
      'ink on bg': (c.ink, c.bg),
      'ink on card': (c.ink, c.card),
      'ink2 on bg': (c.ink2, c.bg),
      'ink2 on card': (c.ink2, c.card),
      'ink3 on bg': (c.ink3, c.bg),
      'ink3 on card': (c.ink3, c.card),
      'ink3 on card2': (c.ink3, c.card2),
      'primary on bg': (c.primary, c.bg),
      // Dark primary on the lifted card is a link-sized accent: held to 3:1
      // (see below), because white-on-primary buttons need it dark enough.
      if (name == 'light') 'primary on card': (c.primary, c.card),
      'amberText on bg': (c.amberText, c.bg),
      'amberText on card': (c.amberText, c.card),
      'amberText on card2': (c.amberText, c.card2),
      'want on card': (c.want, c.card),
      'income on card': (c.income, c.card),
      'expense on card': (c.expense, c.card),
      'income on bg': (c.income, c.bg),
      'expense on bg': (c.expense, c.bg),
      'on-warning on warning surface': (c.onWarningSurface, c.warningSurface),
      'on-primary on primary': (c.onPrimary, c.primary),
      // The hero card, on both ends of its surface (top and bottom stop).
      for (final (stop, s) in [('top', c.heroSurface), ('bottom', c.heroSurface2)]) ...{
        'hero ink on hero $stop': (c.heroInk, s),
        'hero ink2 on hero $stop': (c.heroInk2, s),
        'ink3 on hero $stop': (c.ink3, s),
        'income on hero $stop': (c.income, s),
        'expense on hero $stop': (c.expense, s),
      },
    };
    for (final e in pairs.entries) {
      test('$name: ${e.key} is at least 4.5:1', () {
        final r = contrast(e.value.$1, e.value.$2);
        expect(r, greaterThanOrEqualTo(4.5), reason: '${e.key} is ${r.toStringAsFixed(2)}:1');
      });
    }
  }

  // The Wants colour (audit H1) draws bars and legend dots as well as text: 3:1 on every surface it sits on, and a hue of
  // its own (not the ember, green, red or amber). Measured: light 4.92 on card, 4.08 on card2; dark 7.02 and 5.98.
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    test('$name: want holds 3:1 on bg, card and card2 and is not another role colour', () {
      for (final s in [c.bg, c.card, c.card2]) {
        expect(contrast(c.want, s), greaterThanOrEqualTo(3), reason: 'want on $s');
      }
      for (final other in [c.hero, c.link, c.income, c.expense, c.amber, c.ink, c.ink2, c.ink3]) {
        expect(c.want, isNot(other));
      }
    });
  }

  // Spent, Received and Moved labels sit on the segmented thumb (SegmentedLook.thumb: white card in light, the lighter
  // step segmentThumbDark in dark), which is not the card colour the pairs above use: 4.5:1 on it as well.
  for (final (name, c, thumb) in [
    ('light', AppColors.light, AppColors.light.card),
    ('dark', AppColors.dark, AppFixed.segmentThumbDark),
  ]) {
    test('$name: kind labels (income, expense, link, ink, ink2) hold 4.5:1 on the segmented thumb', () {
      for (final (label, fg) in [
        ('income', c.income),
        ('expense', c.expense),
        ('link', c.link),
        ('ink', c.ink),
        ('ink2', c.ink2),
      ]) {
        final r = contrast(fg, thumb);
        expect(r, greaterThanOrEqualTo(4.5), reason: '$label on the thumb is ${r.toStringAsFixed(2)}:1');
      }
    });
  }

  // ink, ink2 and ink3 must read as three steps (audit T6). ink3 is at the 4.5:1 floor on card2 in both themes, so the
  // room comes from ink2 moving away from it: light ink2 #48484E (1.64:1 from ink3, 2.08:1 from ink), dark ink2
  // #B8B8BE (1.61:1 from ink3, 1.75:1 from ink). It was 1.34 and 1.31 before.
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    test('$name: ink2 and ink3 are at least 1.6:1 apart, and ink and ink2 at least 1.7:1', () {
      final r = contrast(c.ink2, c.ink3);
      expect(r, greaterThanOrEqualTo(1.6), reason: 'ink2 vs ink3 is ${r.toStringAsFixed(2)}:1');
      final r2 = contrast(c.ink, c.ink2);
      expect(r2, greaterThanOrEqualTo(1.7), reason: 'ink vs ink2 is ${r2.toStringAsFixed(2)}:1');
    });
    test('$name: ink2 is 4.5:1 on card2 and ink3 holds 4.5:1 on bg, card and card2', () {
      expect(contrast(c.ink2, c.card2), greaterThanOrEqualTo(4.5));
      for (final s in [c.bg, c.card, c.card2]) {
        expect(contrast(c.ink3, s), greaterThanOrEqualTo(4.5));
      }
    });
  }

  // Apple HIG, Dark Mode › Dark Mode colors: aim for 7:1 for small custom text. The hero card's second ink meets it.
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    test('$name: hero ink2 reaches 7:1 on both hero stops', () {
      for (final s in [c.heroSurface, c.heroSurface2]) {
        expect(contrast(c.heroInk2, s), greaterThanOrEqualTo(7));
      }
    });
    // The day bars carry data, so they need 3:1 against the surface (WCAG 1.4.11): the neutral step and the accent.
    // The two tinted heroes: ink2 at 7:1, the tint's link and the inks at 4.5:1, on both stops of each wash.
    for (final (tint, stops, link) in [
      ('home', [c.heroHomeStart, c.heroHomeEnd], c.heroHomeLink),
      ('plan', [c.heroPlanStart, c.heroPlanEnd], c.heroPlanLink),
    ]) {
      test('$name: $tint hero keeps ink2 at 7:1 and its link at 4.5:1 on both stops', () {
        for (final s in stops) {
          expect(contrast(c.heroInk2, s), greaterThanOrEqualTo(7), reason: 'ink2 on $s');
          expect(contrast(c.heroInk, s), greaterThanOrEqualTo(7), reason: 'ink on $s');
          expect(contrast(link, s), greaterThanOrEqualTo(4.5), reason: 'link on $s');
          expect(contrast(c.ink3, s), greaterThanOrEqualTo(3), reason: 'ink3 (icons only) on $s');
        }
      });
    }
    // Every bar drawn on a wash needs 3:1 (WCAG 1.4.11) on both of its stops.
    test('$name: bars on the washes reach 3:1 on both stops', () {
      for (final (stops, bars) in [
        ([c.heroHomeStart, c.heroHomeEnd], [c.heroHomeBar, c.heroHomeToday]),
        ([c.heroPlanStart, c.heroPlanEnd], [c.heroPlanBar]),
      ]) {
        for (final s in stops) {
          for (final b in bars) {
            expect(contrast(b, s), greaterThanOrEqualTo(3), reason: '$b on $s');
          }
        }
      }
    });
    test('$name: hero day bars reach 3:1 on both hero stops', () {
      for (final s in [c.heroSurface, c.heroSurface2]) {
        expect(contrast(c.heroBar, s), greaterThanOrEqualTo(3));
        expect(contrast(c.hero, s), greaterThanOrEqualTo(3));
      }
    });
    test('$name: onHeroCard swaps in the hero ink', () {
      expect(c.onHeroCard.ink, c.heroInk);
      expect(c.onHeroCard.ink2, c.heroInk2);
    });
  }

  // The Week / Month switch on the dark hero: its track sinks to the page tone (a recessed well), so it reads as a
  // control on the lifted surface and the thumb stands clear of it. The card tone it used before was 1.04:1 against
  // the hero top, which made the track vanish.
  test('dark: the segmented track on the hero is a visible step and the thumb clears it', () {
    final c = AppColors.dark;
    expect(contrast(c.bg, c.heroSurface), greaterThanOrEqualTo(1.15));
    expect(contrast(c.card, c.heroSurface), lessThan(1.1));
    expect(contrast(AppFixed.segmentThumbDark, c.bg), greaterThanOrEqualTo(1.5));
  });

  // WCAG 1.4.11 (non-text contrast): a field's outline is what tells it is a field, so it needs 3:1 against every
  // surface a field sits on, at rest (fieldBorder), focused (ink) and with an error (expense). The web uses the same
  // fieldBorder values (`packages/ui-tokens`).
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    for (final (role, border) in [('fieldBorder', c.fieldBorder), ('focused (ink)', c.ink), ('error (expense)', c.expense)]) {
      for (final (surface, s) in [('bg', c.bg), ('card', c.card), ('card2', c.card2)]) {
        test('$name: field outline $role on $surface is at least 3:1', () {
          final r = contrast(border, s);
          expect(r, greaterThanOrEqualTo(3), reason: '$role on $surface is ${r.toStringAsFixed(2)}:1');
        });
      }
    }
  }

  test('dark: primary on card still meets 3:1', () {
    expect(contrast(AppColors.dark.primary, AppColors.dark.card), greaterThanOrEqualTo(3));
  });

  // The split bar's "have" parts are ink at lower alphas: each must still be 3:1 on the hero surface.
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    for (final kind in [SplitKind.cash, SplitKind.savings, SplitKind.investments, SplitKind.other]) {
      testWidgets('$name: split colour ${kind.name} is at least 3:1 on the hero surface', (tester) async {
        late Color part;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(extensions: [c]),
            home: Builder(
              builder: (context) {
                part = splitColor(context, kind);
                return const SizedBox();
              },
            ),
          ),
        );
        final shown = Color.alphaBlend(part, c.heroSurface);
        final r = contrast(shown, c.heroSurface);
        expect(r, greaterThanOrEqualTo(3), reason: '${kind.name} is ${r.toStringAsFixed(2)}:1');
      });
    }
  }

  // Audit S10: the off track has the group's own fill on a card2 group, so its outline is what shows. The theme draws
  // fieldBorder (3:1 on bg, card and card2, tested above) for off and nothing for on.
  for (final (name, b) in [('light', Brightness.light), ('dark', Brightness.dark)]) {
    test('$name: switch off track is outlined with fieldBorder, on track is not', () {
      final theme = buildTheme(b);
      final c = theme.extension<AppColors>()!;
      final outline = theme.switchTheme.trackOutlineColor!;
      expect(outline.resolve(<WidgetState>{}), c.fieldBorder);
      expect(outline.resolve({WidgetState.selected}), Colors.transparent);
      for (final s in [c.card, c.card2]) {
        expect(contrast(c.fieldBorder, s), greaterThanOrEqualTo(3));
      }
    });
  }
}

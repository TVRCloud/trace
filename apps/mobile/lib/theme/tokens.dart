import 'package:flutter/material.dart';

/// Which wash a [HeroCard] wears: Home's warm ember, Plan's sea green, or the plain neutral surface (Accounts,
/// Profile, the tour).
enum HeroTint { home, plan, neutral }

/// Colour roles, tuned to Apple's system palette: grouped backgrounds
/// (#F2F2F7 / true black), elevated surfaces (white / #1C1C1E), the system
/// label ramp, and system blue / green / red. Dark is true black so OLED
/// panels read as one surface with the bezel.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.card,
    required this.card2,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.line2,
    required this.primary,
    required this.onPrimary,
    required this.link,
    required this.toast,
    required this.onToast,
    required this.toastAction,
    required this.income,
    required this.expense,
    required this.amber,
    required this.amberText,
    required this.want,
    required this.glassBorder,
    required this.warningSurface,
    required this.onWarningSurface,
    required this.hero,
    required this.onHero,
    required this.heroSurface,
    required this.heroSurface2,
    required this.heroInk,
    required this.heroInk2,
    required this.heroLine,
    required this.heroBar,
    required this.heroHomeStart,
    required this.heroHomeEnd,
    required this.heroHomeLink,
    required this.heroPlanStart,
    required this.heroPlanEnd,
    required this.heroPlanLink,
    required this.heroHomeBar,
    required this.heroHomeToday,
    required this.heroPlanBar,
    required this.brand,
    required this.fieldBorder,
  });

  final Color bg;
  final Color card;
  final Color card2;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color line;
  final Color line2;
  final Color primary;
  final Color onPrimary;

  /// Accent used as TEXT or a text-button label (links, "Confirm all",
  /// dialog actions). [primary] is tuned to carry white text as a fill, so
  /// in dark it is too deep to read as text on the lifted surfaces; this one
  /// holds 4.5:1 on bg, card and card2 in both themes.
  final Color link;

  /// Toast / snackbar: its own surface, its message ink and its action
  /// label. Never derive these from ink/bg (they swap per theme, which put
  /// white Undo text on a white bar in dark).
  final Color toast;
  final Color onToast;
  final Color toastAction;

  /// WCAG-AA tuned in the web source; reuse exactly.
  final Color income;
  final Color expense;

  /// Gold accent, hero touchpoints only (balance figure accent, active tab).
  final Color amber;

  /// Amber for text: [amber] is 3.99:1 on white, so words use this darker step (4.5:1 on bg, card and card2).
  final Color amberText;

  /// The Wants bucket (Plan split bar, Trends bar and legend, Budgets): a slate-violet data colour, so the ember
  /// [hero] means only today and the primary action (audit H1). Fill and text: 4.92:1 (light) / 7.02:1 (dark) on
  /// [card], 4.08 / 5.98 on [card2]. Distinct from ink, [income] and [expense].
  final Color want;
  final Color glassBorder;

  /// Neutral-warm surface for "lower priority, verify" banners. Always paired
  /// with an icon and text, never used alone.
  final Color warningSurface;
  final Color onWarningSurface;

  /// The warm ember accent as a fill (today's day bar, rings, small fills) and the ink drawn on it. As text use
  /// [link].
  final Color hero;
  final Color onHero;

  /// The hero card ([HeroCard]): it follows the theme and is one solid surface (no wash, no gradient). Light: a raised
  /// white card with a hairline ([heroLine], ink at 9%) and a small neutral shadow. Dark: one lifted step above [card]
  /// with a top hairline highlight ([heroLine], white at 8%) and no shadow. No glow, no grain. [heroSurface2] equals
  /// [heroSurface] (kept so older checks of "both stops" still hold).
  final Color heroSurface;
  final Color heroSurface2;

  /// Text on the hero card. [heroInk2] holds 7:1 on both surface stops (Apple HIG, Dark Mode colors).
  final Color heroInk;
  final Color heroInk2;
  final Color heroLine;

  /// Day bars that are not today or the picked day: a neutral step at 3:1 on the surface.
  final Color heroBar;

  /// Retired washes ([HeroTint]): Start and End now equal the solid hero surface, so a screen that still passes a tint
  /// gets the plain card. [heroPlanLink] is ink; [heroHomeLink] the ember. Kept only until the feature screens stop
  /// reading them; do not add new uses. [heroHomeEnd] is the card's colour (the today dot's ring).
  final Color heroHomeStart;
  final Color heroHomeEnd;
  final Color heroHomeLink;
  final Color heroPlanStart;
  final Color heroPlanEnd;
  final Color heroPlanLink;

  /// Day bars on the washes: the neutral step ([heroHomeBar], [heroPlanBar]) and Home's today bar and month-track tick
  /// ([heroHomeToday]), each at 3:1 on both stops of its wash.
  final Color heroHomeBar;
  final Color heroHomeToday;
  final Color heroPlanBar;

  /// Brand gradient (violet, blue, cyan): the hero card, onboarding and
  /// the splash mark. The one place saturated colour is spent; never on
  /// buttons, chips or plain icons.
  final List<Color> brand;

  /// The outline of every field and picker trigger (text fields, search, the entry panel, account and bank
  /// triggers). WCAG 1.4.11: at least 3:1 against bg, card and card2 in both themes (`test/contrast_test.dart`), so a
  /// field reads as a field on any surface. Focused fields draw [ink] at 2px, fields with an error [expense]. Mirrors
  /// `packages/ui-tokens` (`fieldBorder`).
  final Color fieldBorder;

  static const light = AppColors(
    bg: Color(0xFFF4F4F2),
    card: Color(0xFFFFFFFF),
    card2: Color(0xFFEAEAE7),
    ink: Color(0xFF111113),
    ink2: Color(0xFF48484E),
    ink3: Color(0xFF686870),
    line: Color(0x29111113),
    line2: Color(0xFFE4E4E1),
    primary: Color(0xFF111113),
    onPrimary: Color(0xFFF4F4F2),
    link: Color(0xFF9A4A12),
    toast: Color(0xFF1C1C1F),
    onToast: Color(0xFFF2F1EE),
    toastAction: Color(0xFFF0A86A),
    income: Color(0xFF12723F),
    expense: Color(0xFFC0352A),
    amber: Color(0xFFB86E00),
    amberText: Color(0xFF935800),
    want: Color(0xFF6C63C9),
    glassBorder: Color(0x99FFFFFF),
    warningSurface: Color(0xFFFFF1DC),
    onWarningSurface: Color(0xFF6B4A00),
    hero: Color(0xFFD9773A),
    onHero: Color(0xFF111113),
    heroSurface: Color(0xFFFFFFFF),
    heroSurface2: Color(0xFFFFFFFF),
    heroInk: Color(0xFF111113),
    heroInk2: Color(0xFF4A4A50),
    heroLine: Color(0x17111113),
    heroBar: Color(0xFF8E8E93),
    heroHomeStart: Color(0xFFFFFFFF),
    heroHomeEnd: Color(0xFFFFFFFF),
    heroHomeLink: Color(0xFFA64F1A),
    heroPlanStart: Color(0xFFFFFFFF),
    heroPlanEnd: Color(0xFFFFFFFF),
    heroPlanLink: Color(0xFF111113),
    heroHomeBar: Color(0xFF7F7F85),
    heroHomeToday: Color(0xFFC4631F),
    heroPlanBar: Color(0xFF7F7F85),
    brand: [Color(0xFF2A2A2E), Color(0xFF4A3426), Color(0xFF7A4322)],
    fieldBorder: Color(0xFF7E7E84),
  );

  static const dark = AppColors(
    bg: Color(0xFF101011),
    card: Color(0xFF1C1C1F),
    card2: Color(0xFF29292D),
    ink: Color(0xFFF2F1EE),
    ink2: Color(0xFFB8B8BE),
    ink3: Color(0xFF909096),
    line: Color(0x59505056),
    line2: Color(0xFF242428),
    primary: Color(0xFFEEEDE8),
    onPrimary: Color(0xFF111113),
    link: Color(0xFFF0A86A),
    toast: Color(0xFF29292D),
    onToast: Color(0xFFF2F1EE),
    toastAction: Color(0xFFF0A86A),
    income: Color(0xFF3DD68C),
    expense: Color(0xFFFF7B6E),
    amber: Color(0xFFFFB547),
    amberText: Color(0xFFFFB547),
    want: Color(0xFFA59CF5),
    glassBorder: Color(0x1AFFFFFF),
    warningSurface: Color(0xFF2A2312),
    onWarningSurface: Color(0xFFFFD98A),
    hero: Color(0xFFE58A4B),
    onHero: Color(0xFF111113),
    heroSurface: Color(0xFF202023),
    heroSurface2: Color(0xFF202023),
    heroInk: Color(0xFFF2F1EE),
    heroInk2: Color(0xFFC0C0C6),
    heroLine: Color(0x14FFFFFF),
    heroBar: Color(0xFF6E6E74),
    heroHomeStart: Color(0xFF202023),
    heroHomeEnd: Color(0xFF202023),
    heroHomeLink: Color(0xFFF0A06B),
    heroPlanStart: Color(0xFF202023),
    heroPlanEnd: Color(0xFF202023),
    heroPlanLink: Color(0xFFF2F1EE),
    heroHomeBar: Color(0xFF808086),
    heroHomeToday: Color(0xFFE58A4B),
    heroPlanBar: Color(0xFF808086),
    brand: [Color(0xFF2A2A2E), Color(0xFF4A3426), Color(0xFF7A4322)],
    fieldBorder: Color(0xFF77777D),
  );

  @override
  AppColors copyWith({Color? ink, Color? ink2, Color? link}) => AppColors(
    bg: bg,
    card: card,
    card2: card2,
    ink: ink ?? this.ink,
    ink2: ink2 ?? this.ink2,
    ink3: ink3,
    line: line,
    line2: line2,
    primary: primary,
    onPrimary: onPrimary,
    link: link ?? this.link,
    toast: toast,
    onToast: onToast,
    toastAction: toastAction,
    income: income,
    expense: expense,
    amber: amber,
    amberText: amberText,
    want: want,
    glassBorder: glassBorder,
    warningSurface: warningSurface,
    onWarningSurface: onWarningSurface,
    hero: hero,
    onHero: onHero,
    heroSurface: heroSurface,
    heroSurface2: heroSurface2,
    heroInk: heroInk,
    heroInk2: heroInk2,
    heroLine: heroLine,
    heroBar: heroBar,
    heroHomeStart: heroHomeStart,
    heroHomeEnd: heroHomeEnd,
    heroHomeLink: heroHomeLink,
    heroPlanStart: heroPlanStart,
    heroPlanEnd: heroPlanEnd,
    heroPlanLink: heroPlanLink,
    heroHomeBar: heroHomeBar,
    heroHomeToday: heroHomeToday,
    heroPlanBar: heroPlanBar,
    brand: brand,
    fieldBorder: fieldBorder,
  );

  /// The roles as the hero card draws them: its own ink for text, the rest unchanged.
  AppColors get onHeroCard => copyWith(ink: heroInk, ink2: heroInk2);

  /// The hero card's surface (a tint no longer changes it): both stops are [heroSurface].
  (Color, Color) heroStops(HeroTint tint) => (heroSurface, heroSurface);

  /// [onHeroCard] whatever the [tint]: the accent text colour is the page's own [link].
  AppColors onHeroTint(HeroTint tint) => onHeroCard;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bg: l(bg, other.bg),
      card: l(card, other.card),
      card2: l(card2, other.card2),
      ink: l(ink, other.ink),
      ink2: l(ink2, other.ink2),
      ink3: l(ink3, other.ink3),
      line: l(line, other.line),
      line2: l(line2, other.line2),
      primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary),
      link: l(link, other.link),
      toast: l(toast, other.toast),
      onToast: l(onToast, other.onToast),
      toastAction: l(toastAction, other.toastAction),
      income: l(income, other.income),
      expense: l(expense, other.expense),
      amber: l(amber, other.amber),
      amberText: l(amberText, other.amberText),
      want: l(want, other.want),
      glassBorder: l(glassBorder, other.glassBorder),
      warningSurface: l(warningSurface, other.warningSurface),
      onWarningSurface: l(onWarningSurface, other.onWarningSurface),
      hero: l(hero, other.hero),
      onHero: l(onHero, other.onHero),
      heroSurface: l(heroSurface, other.heroSurface),
      heroSurface2: l(heroSurface2, other.heroSurface2),
      heroInk: l(heroInk, other.heroInk),
      heroInk2: l(heroInk2, other.heroInk2),
      heroLine: l(heroLine, other.heroLine),
      heroBar: l(heroBar, other.heroBar),
      heroHomeStart: l(heroHomeStart, other.heroHomeStart),
      heroHomeEnd: l(heroHomeEnd, other.heroHomeEnd),
      heroHomeLink: l(heroHomeLink, other.heroHomeLink),
      heroPlanStart: l(heroPlanStart, other.heroPlanStart),
      heroPlanEnd: l(heroPlanEnd, other.heroPlanEnd),
      heroPlanLink: l(heroPlanLink, other.heroPlanLink),
      heroHomeBar: l(heroHomeBar, other.heroHomeBar),
      heroHomeToday: l(heroHomeToday, other.heroHomeToday),
      heroPlanBar: l(heroPlanBar, other.heroPlanBar),
      brand: [for (var i = 0; i < brand.length; i++) l(brand[i], other.brand[i])],
      fieldBorder: l(fieldBorder, other.fieldBorder),
    );
  }
}

/// Radii. Apple's continuous corners read rounder than plain circular
/// arcs, so the values run a little high: big soft cards, standalone row
/// tiles, pill controls.
abstract final class AppRadii {
  /// Hero, sheets, large cards.
  static const double xl = 32;
  static const double lg = 26;

  /// Standalone list rows and tiles.
  static const double row = 22;
  static const double md = 18;
  static const double sm = 12;
  static const double pill = 999;
}

/// Ten iOS system hues, once the tints of every list-row icon.
///
/// Deprecated for chips: [RowIcon] and [TileIcon] are neutral (`card2` fill, `ink2` glyph) and ignore a colour unless
/// they are marked meaningful (income or expense, a category colour the person chose, warning or error status). Do not
/// pass a [RowColors] hue to chrome icons; features still reference it until they are cleaned up, then it goes
/// (audit K1).
abstract final class RowColors {
  static const green = Color(0xFF34C759);
  static const amber = Color(0xFFFF9500);
  static const blue = Color(0xFF007AFF);
  static const indigo = Color(0xFF5856D6);
  static const teal = Color(0xFF30B0C7);
  static const red = Color(0xFFFF3B30);
  static const graphite = Color(0xFF8E8E93);
  static const purple = Color(0xFFAF52DE);
  static const pink = Color(0xFFFF2D55);
  static const yellow = Color(0xFFFFCC00);
}

/// Colours that do not change with the theme: ink drawn on saturated
/// surfaces (gradients, solid fills) and the violet light that pools on
/// brand gradients.
abstract final class AppFixed {
  static const white = Color(0xFFFFFFFF);

  /// Ink on light-toned fills in dark mode (e.g. the dark-theme green).
  static const nearBlack = Color(0xFF0A0A0B);
  static const glowViolet = Color(0xFF9B5CFF);

  /// Dark-mode thumb of the segmented control (lighter than its track; dark expense red is 4.6:1 on it, see contrast_test).
  static const segmentThumbDark = Color(0xFF38383D);

  /// The always-dark sign-in look (`AuthBackdrop`): graphite at the top of its backdrop.
  static const graphite = Color(0xFF2B2B2F);

  /// Warm light in the always-dark sign-in backdrop and the "sheet" look's pulsing rings. Never on the hero card.
  static const glowEmber = Color(0xFFE58A4B);

  /// Cool light in the sign-in backdrop and low on the welcome tour's page. Never on the hero card.
  static const glowSlate = Color(0xFF6E7380);
}

/// Gradient pairs (light stop, deep stop). Avatars pick one by name; account
/// cards pick one by account type.
abstract final class AppGradients {
  static const avatars = [
    [Color(0xFFFF9F0A), Color(0xFFFF6B00)],
    [Color(0xFF5E9BFF), Color(0xFF2F6BFF)],
    [Color(0xFFBF5AF2), Color(0xFF8E3FD6)],
    [Color(0xFF30D158), Color(0xFF1FA84A)],
    [Color(0xFFFF6482), Color(0xFFE23A5E)],
    [Color(0xFF40C8E0), Color(0xFF1E9DB8)],
  ];

  /// Card colours per account type: dark metals and jewel tones, light end
  /// first. White text sits on both ends, so every stop keeps 4.5:1 against
  /// white (`test/account_card_test.dart`). No default blue.
  static List<Color> account(String type) => switch (type) {
    'credit_card' || 'credit' => const [Color(0xFF7A3566), Color(0xFF34163A)],
    'cash' => const [Color(0xFF55723A), Color(0xFF28401F)],
    'wallet' => const [Color(0xFFA8481F), Color(0xFF5C2210)],
    'loan' => const [Color(0xFF9B2C45), Color(0xFF4D1224)],
    'investment' => const [Color(0xFF8F6418), Color(0xFF4A320A)],
    'savings' => const [Color(0xFF1F6B57), Color(0xFF0A3A33)],
    _ => const [Color(0xFF3A3A40), Color(0xFF151518)],
  };

  /// Card networks: tinted metals, none of them the old system blue.
  static List<Color>? network(String? network) => switch (network) {
    'visa' => const [Color(0xFF2F6B73), Color(0xFF0F2F36)],
    'mastercard' => const [Color(0xFF5A3A3A), Color(0xFF211416)],
    'amex' => const [Color(0xFF7C5E2E), Color(0xFF3A2A12)],
    'rupay' => const [Color(0xFF2E6B45), Color(0xFF123322)],
    'diners' => const [Color(0xFF5E4A52), Color(0xFF2A1C22)],
    'discover' => const [Color(0xFFA8501C), Color(0xFF5A2A0C)],
    _ => null,
  };
}

abstract final class CardArt {
  static const chipLight = Color(0xFFF1D58A);
  static const chipDeep = Color(0xFFB8903A);
  static const chipLine = Color(0x66000000);

  /// Mastercard-style pair of discs.
  static const discRed = Color(0xFFEB001B);
  static const discAmber = Color(0xFFF79E1B);
}

/// Fixed dimensions shared by many screens. Change here, every screen follows.
abstract final class AppSizes {
  /// Minimum touch target: Android's 48 dp (iOS's 44 is too small here).
  static const double tapTarget = 48;

  /// The Transactions header's control row (kind switch, Search, Filters), 48 so every control is a full tap target. Fixed in every state so the list never
  /// moves; it grows only with the text size (`activityControlHeight`).
  static const double controlRow = 48;

  /// The Transactions header's info line (a count, filter chips or recent searches): one line, never wraps.
  static const double infoLine = 48;

  /// Minimum height of a field or picker trigger (account and bank pickers, the filter pills): Material's 48dp.
  static const double fieldTarget = 48;

  /// Primary and secondary button height.
  static const double button = 56;

  /// Leading tiles: compact list tile, list row, hero tile.
  static const double tileSm = 36;
  static const double tile = 44;
  static const double tileLg = 64;

  /// Wallet-style account card.
  static const double accountCardWidth = 188;
  static const double accountCardHeight = 120;
}

/// Spacing scale (4pt grid). Side gutter is [gutter].
abstract final class AppSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double gutter = 16;
  static const double l = 24;
  static const double xl = 32;

  /// Gap between standalone row tiles.
  static const double rowGap = 8;

  /// Horizontal padding of a dialog's text buttons (fixed, not scaled with the text); the dialog theme's actions
  /// padding is this much short of 24 on the end side so the last label ends on the body text's edge.
  static const double dialogActionPad = 12;

  /// Room under content (on top of the bottom safe area) so the floating dock never covers it: its height, the gap
  /// under it and one group gap (24), so the last card ends a full gap above the dock (audit S10).
  static const double tabBarClearance = AppLayout.dockHeight + AppLayout.dockBottom + AppSpace.l;
}

/// Window width classes (Material 3 window size classes). Layout follows the width of the window, never the kind of
/// device: a phone in landscape, an iPad in split view and a tablet in portrait all land in the class their width says.
/// The class itself is `windowClassOf` in `lib/shared/window_class.dart`.
abstract final class AppBreakpoints {
  /// From this width up the tab bar becomes a side rail and sheets stop spanning the window.
  static const double medium = 600;

  /// From this width up there is room for two panes.
  static const double expanded = 840;

  /// A window shorter than this (a phone on its side) gives a sheet its full height.
  static const double shortHeight = 480;
}

/// Widths that depend on the window class. Change here, every screen follows.
abstract final class AppLayout {
  /// Widest a page's column grows, by class (compact has no cap: the gutter is the margin).
  static const double contentMedium = 640;
  static const double contentExpanded = 720;

  /// A page that lays out two columns (Home) grows to this on an expanded window.
  static const double contentTwoColumn = 1040;

  /// Activity on an expanded window: the width of the details pane beside the list.
  static const double detailPane = 400;

  /// Widest a form sheet grows (an iPad form sheet is about this wide).
  static const double sheetMaxWidth = 560;

  /// The side rail: width of the glass column, the gap around it and the height of one tab in it.
  static const double railWidth = 76;
  static const double railInset = 12;
  static const double railTab = 64;

  /// The phone dock (`lib/shared/dock/`): height of the glass capsule and of the New entry button beside it, the gap
  /// between them, the gap above the bottom safe area, the capsule's inner padding, and the size of both while
  /// the dock is collapsed to its pill.
  static const double dockHeight = 62;
  static const double dockGap = 10;
  static const double dockBottom = 26;
  static const double dockPad = 5;
  static const double dockCollapsed = 52;

  /// Room kept under content when there is no floating bar (medium and expanded).
  static const double bottomRoom = 32;
}

/// Elevation tiers. Light uses soft, wide, low-opacity shadows (never a
/// hard edge). Dark carries depth by surface tone alone (true black, then
/// #1C1C1E, then #2C2C2E), so it only adds a faint ambient shadow for the
/// biggest floating layers.
abstract final class AppShadows {
  static List<BoxShadow> sm(Brightness b) => b == Brightness.light
      ? const [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 2))]
      : const [];

  static List<BoxShadow> lg(Brightness b) => b == Brightness.light
      ? const [
          BoxShadow(color: Color(0x24000000), blurRadius: 36, offset: Offset(0, 14)),
          BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 1)),
        ]
      : const [BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(0, 12))];

  /// The hero card: soft, small and neutral in light (ink at 4% and 12%, the web's `HeroSurface` shadow); none in
  /// dark, where the surface step and the top hairline lift it.
  static List<BoxShadow> hero(Brightness b) => b == Brightness.light
      ? const [
          BoxShadow(color: Color(0x0A111113), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x1F111113), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -12),
        ]
      : const [];
}

extension AppThemeX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  Brightness get brightness => Theme.of(this).brightness;
}

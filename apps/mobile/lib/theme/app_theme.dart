import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'page_transitions.dart';
import 'tokens.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const kTextFamily = 'Inter';

/// Bricolage Grotesque at optical size 36: large titles and mid-size figures.
const kDisplayFamily = 'BricolageGrotesque';

/// Bricolage Grotesque at optical size 96, slightly narrow: hero figures (40 and up).
const kHeroFamily = 'BricolageGrotesqueDisplay';
/// JetBrains Mono, Regular only: the raw text of a bank message and nothing else.
const kMonoFamily = 'JetBrainsMono';

/// The money sizes. Every figure is tabular so widths never jitter. Weight 600 only on the three page figures
/// (home, hero, display) and on `large`, which is Bricolage and has no Medium file (500 would fall back to 600
/// anyway); 500 below that; never bolder. Use `moneyFor(context, MoneySize.row)`.
enum MoneySize {
  /// Home hero only (the one exception to "page figures top out at 48").
  home(56, kHeroFamily, FontWeight.w600, -0.5, 1.05),

  /// Plan hero, Accounts net worth, the amount field in sheets.
  hero(48, kHeroFamily, FontWeight.w600, -0.4, 1.05),

  /// Page figures: Plan month, Budgets, card detail, Weekly recap, receipt. Never smaller than the 34 page title.
  display(40, kHeroFamily, FontWeight.w600, -0.2, 1.05),

  /// Figures inside cards and sheets.
  large(28, kDisplayFamily, FontWeight.w600, -0.2, 1.15),

  /// Card face balance, month sheet, keypad.
  medium(20, kTextFamily, FontWeight.w500, 0, 1.2),

  /// Every row amount: the same size as a row title ([rowTitleStyle], 16), at the same 500.
  row(16, kTextFamily, FontWeight.w500, 0, 1.2),

  /// Day totals, field hints.
  small(13, kTextFamily, FontWeight.w500, 0, 1.2);

  const MoneySize(this.size, this.family, this.weight, this.tracking, this.height);
  final double size;
  final String family;
  final FontWeight weight;
  final double tracking;
  final double height;

  TextStyle style(Color color, {FontWeight? weight}) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight ?? this.weight,
    height: height,
    letterSpacing: tracking,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// The title of a row in a list (a ledger or recurring row, a capture or category line): 16 sp at 500, the same as
/// [ListRow]'s title, so every row reads one size (audit T7). Subtitles stay `bodySmall`.
TextStyle? rowTitleStyle(BuildContext context, {Color? color}) =>
    Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500, height: 1.3, color: color);

/// Money text: `moneyFor(context, MoneySize.row, color: c.income)`. Tabular figures always,
/// default colour ink, weight from the [MoneySize] unless `weight` is given.
TextStyle moneyFor(BuildContext context, MoneySize money, {Color? color, FontWeight? weight}) =>
    money.style(color ?? context.colors.ink, weight: weight);

/// Round back chevron, as on the reference nav bars.
class _RoundBack extends StatelessWidget {
  const _RoundBack();
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(shape: BoxShape.circle, color: c.card, boxShadow: AppShadows.sm(context.brightness)),
      child: Icon(LucideIcons.chevronLeft, size: 26, color: c.ink),
    );
  }
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? AppColors.light : AppColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.ink2,
    onSecondary: c.bg,
    tertiary: c.amber,
    onTertiary: AppFixed.nearBlack,
    error: c.expense,
    onError: brightness == Brightness.light ? AppFixed.white : AppFixed.nearBlack,
    // Every role Material would otherwise derive on its own is pinned to a
    // token, so no widget can pick up a colour nobody checked. The pairs are
    // held to 4.5:1 in test/theme_audit_test.dart.
    primaryContainer: c.card2,
    onPrimaryContainer: c.ink,
    secondaryContainer: c.card2,
    onSecondaryContainer: c.ink,
    tertiaryContainer: c.warningSurface,
    onTertiaryContainer: c.onWarningSurface,
    errorContainer: c.warningSurface,
    onErrorContainer: c.onWarningSurface,
    inverseSurface: c.toast,
    onInverseSurface: c.onToast,
    inversePrimary: c.toastAction,
    surfaceTint: Colors.transparent,
    shadow: AppFixed.nearBlack,
    scrim: AppFixed.nearBlack,
    surface: c.bg,
    onSurface: c.ink,
    onSurfaceVariant: c.ink2,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.card,
    surfaceContainer: c.card,
    surfaceContainerHigh: c.card2,
    surfaceContainerHighest: c.card2,
    outline: c.ink3,
    outlineVariant: c.line2,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: kTextFamily,
    scaffoldBackgroundColor: c.bg,
    extensions: [c],
  );

  // One scale (docs/guidelines/design.md section 4, mobile): 34 / 24 / 20 / 17 / 16 / 15 / 13 / 12.
  // Bricolage only at 24 and up. Tracking 0 at 17 and below. Weights 400, 500, 600; 600 only on the page title and the three page figures. headlineSmall stays 600: it is Bricolage, which ships no Medium file.
  final t = base.textTheme;
  TextStyle? s(
    TextStyle? x,
    double size,
    double height,
    FontWeight w,
    Color color, {
    double tracking = 0,
    bool display = false,
  }) => x?.copyWith(
    fontFamily: display ? kDisplayFamily : kTextFamily,
    fontSize: size,
    fontWeight: w,
    color: color,
    letterSpacing: tracking,
    height: height,
  );
  final pageTitle = s(t.displaySmall, 34, 1.1, FontWeight.w600, c.ink, tracking: -0.4, display: true);
  final text = t.copyWith(
    // displayLarge, displayMedium, headlineLarge and headlineMedium are never used: copies of the page title,
    // so a stray use never shows a Material default.
    displayLarge: pageTitle,
    displayMedium: pageTitle,
    displaySmall: pageTitle,
    headlineLarge: pageTitle,
    headlineMedium: pageTitle,
    headlineSmall: s(t.headlineSmall, 24, 1.2, FontWeight.w600, c.ink, tracking: -0.3, display: true),
    titleLarge: s(t.titleLarge, 20, 1.25, FontWeight.w500, c.ink, tracking: -0.2),
    titleMedium: s(t.titleMedium, 17, 1.3, FontWeight.w500, c.ink),
    titleSmall: s(t.titleSmall, 15, 1.3, FontWeight.w500, c.ink),
    bodyLarge: s(t.bodyLarge, 16, 1.45, FontWeight.w400, c.ink),
    bodyMedium: s(t.bodyMedium, 15, 1.45, FontWeight.w400, c.ink2),
    bodySmall: s(t.bodySmall, 13, 1.4, FontWeight.w400, c.ink3),
    labelLarge: s(t.labelLarge, 16, 1.25, FontWeight.w500, c.ink),
    labelMedium: s(t.labelMedium, 13, 1.3, FontWeight.w500, c.ink2),
    labelSmall: s(t.labelSmall, 12, 1.3, FontWeight.w500, c.ink3),
  );

  final minTarget = WidgetStateProperty.all(const Size.square(AppSizes.tapTarget));
  const stadium = StadiumBorder();
  final light = brightness == Brightness.light;
  final fieldFill = c.card;
  // Every field shows its outline (WCAG 1.4.11, 3:1 on bg, card and card2): fieldBorder at rest, ink at 2px when
  // focused, the error red when wrong. A field on a sheet (card on card) no longer vanishes.
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadii.row), borderSide: BorderSide(color: color, width: width));
  final fieldShape = field(c.fieldBorder);

  return base.copyWith(
    textTheme: text,
    // Android touch feedback: the native ripple (cheap, unlike the sparkle shader) over a soft highlight. Cards and
    // buttons also scale on press (Pressable), so a tap answers on the first frame.
    splashFactory: InkRipple.splashFactory,
    splashColor: c.ink.withValues(alpha: light ? 0.08 : 0.12),
    highlightColor: c.ink.withValues(alpha: light ? 0.05 : 0.08),
    // Material 3 fade-forwards push with the system predictive back (lib/theme/page_transitions.dart); iOS keeps its
    // own slide and edge swipe.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: AppPageTransitionsBuilder(backgroundColor: c.bg),
        TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
      },
    ),
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (_) => const _RoundBack()),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: c.ink,
      elevation: 0,
      // A hairline shows once content scrolls under the bar.
      scrolledUnderElevation: 0.5,
      shadowColor: c.line,
      centerTitle: true,
      toolbarHeight: 56,
      titleTextStyle: text.titleMedium,
    ),
    cardTheme: CardThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      // Dark cards get a hairline edge: tone alone barely parts graphite card from graphite page.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: light ? BorderSide.none : BorderSide(color: c.line2, width: 0.8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(AppSizes.tapTarget, AppSizes.button)),
        padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 16)),
        shape: WidgetStateProperty.all(stadium),
        elevation: WidgetStateProperty.all(0),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.primary.withValues(alpha: 0.35) : c.primary,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.onPrimary.withValues(alpha: 0.7) : c.onPrimary,
        ),
        textStyle: WidgetStateProperty.all(text.labelLarge),
      ),
    ),
    // Secondary buttons are a quiet filled capsule (iOS "gray" style), not
    // an outlined box.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(AppSizes.tapTarget, AppSizes.button)),
        padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 16)),
        shape: WidgetStateProperty.all(stadium),
        backgroundColor: WidgetStateProperty.all(c.card2),
        foregroundColor: WidgetStateProperty.all(c.ink),
        side: WidgetStateProperty.all(BorderSide.none),
        textStyle: WidgetStateProperty.all(text.labelLarge),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: minTarget,
        shape: WidgetStateProperty.all(stadium),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.ink3 : c.ink,
        ),
        textStyle: WidgetStateProperty.all(text.labelLarge),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: ButtonStyle(minimumSize: minTarget)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStateProperty.all(stadium),
        minimumSize: WidgetStateProperty.all(const Size.square(AppSizes.tapTarget)),
        side: WidgetStateProperty.all(BorderSide(color: c.line2)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: text.bodyLarge?.copyWith(color: c.ink2),
      // InputDecorator draws the floating label at 0.75 of this size, so 16 renders at 12 sp (the floor).
      floatingLabelStyle: text.bodyLarge?.copyWith(color: c.ink2, fontWeight: FontWeight.w500),
      border: fieldShape,
      enabledBorder: fieldShape,
      // A field that cannot be used (a save in flight) steps back; WCAG 1.4.11 does not cover inactive controls.
      disabledBorder: field(c.fieldBorder.withValues(alpha: 0.4)),
      focusedBorder: field(c.ink, 2),
      errorBorder: field(c.expense, 1.5),
      focusedErrorBorder: field(c.expense, 2),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: stadium,
      side: BorderSide(color: c.line2),
      labelStyle: text.labelMedium?.copyWith(color: c.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.card,
      // 24 dp all round and not shrunk by the text size; the title and content paddings are fixed by
      // `AppAlertDialog` (Flutter scales those two itself).
      // The end side is 12 short of 24: a [TextButton] pads its label by 12, so the last label ends at 24.
      actionsPadding: const EdgeInsets.fromLTRB(AppSpace.l, 0, AppSpace.l - AppSpace.dialogActionPad, AppSpace.l),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.lg)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.ink2,
      textColor: c.ink,
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      horizontalTitleGap: 14,
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
    ),
    // Toast: a dark, slightly lifted surface in both themes (no white bar
    // flashing on true black). Message, action and close icon are explicit.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.toast,
      elevation: 0,
      contentTextStyle: text.labelLarge?.copyWith(color: c.onToast),
      actionTextColor: c.toastAction,
      disabledActionTextColor: c.onToast.withValues(alpha: 0.6),
      closeIconColor: c.onToast,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.row)),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.link,
      selectionColor: c.link.withValues(alpha: 0.28),
      selectionHandleColor: c.link,
    ),
    dividerTheme: DividerThemeData(color: c.line2, space: 1, thickness: 0.8),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.ink2),
    switchTheme: SwitchThemeData(
      // Off draws [fieldBorder] (3:1 on bg, card and card2) so the track shows on a card2 group, where its fill is the
      // group's own tone (audit S10); on has no outline.
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : c.fieldBorder,
      ),
      // On is the primary pair (off-white track and a dark thumb in dark, the reverse in light); off is quiet.
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.ink3),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.card2),
    ),
  );
}

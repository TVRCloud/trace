import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'tokens.dart';

const kTextFamily = 'Inter';

/// Bricolage Grotesque at optical size 36: large titles and mid-size figures.
const kDisplayFamily = 'BricolageGrotesque';

/// Bricolage Grotesque at optical size 96, slightly narrow: hero figures (40 and up).
const kHeroFamily = 'BricolageGrotesqueDisplay';
const kMoneyFamily = 'JetBrainsMono';

/// Every money figure uses tabular digits so widths never jitter. From 24 up
/// figures are set in Bricolage (its hero cut from 40), below that in Inter;
/// tracking tightens as the size grows.
TextStyle moneyStyle(BuildContext context, {double size = 15, FontWeight weight = FontWeight.w700, Color? color}) =>
    TextStyle(
      fontFamily: size >= 40 ? kHeroFamily : (size >= 24 ? kDisplayFamily : kTextFamily),
      fontSize: size,
      fontWeight: weight,
      height: size >= 40 ? 1.05 : 1.2,
      letterSpacing: size >= 40 ? -1.2 : (size >= 28 ? -0.7 : (size >= 20 ? -0.4 : -0.1)),
      color: color ?? context.colors.ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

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
      child: Icon(Icons.chevron_left_rounded, size: 26, color: c.ink),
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

  // iOS-like scale: largeTitle 34, title1 28, title2 22, title3 20,
  // headline 17, body 17, callout 16, subhead 15, footnote 13, caption 12.
  final t = base.textTheme;
  // Hierarchy comes from weight + size + leading together: heavy only for
  // large titles (and money, via moneyStyle), regular body. Leading
  // tightens and tracking goes negative as size grows.
  TextStyle? s(
    TextStyle? x,
    double size,
    FontWeight w,
    Color color, {
    double tracking = 0,
    double height = 1.35,
    bool display = false,
  }) => x?.copyWith(
    fontFamily: display ? kDisplayFamily : kTextFamily,
    fontSize: size,
    fontWeight: w,
    color: color,
    letterSpacing: tracking,
    height: height,
  );
  final text = t.copyWith(
    displaySmall: s(t.displaySmall, 34, FontWeight.w700, c.ink, tracking: -0.8, height: 1.08, display: true),
    headlineMedium: s(t.headlineMedium, 28, FontWeight.w700, c.ink, tracking: -0.6, height: 1.12, display: true),
    headlineSmall: s(t.headlineSmall, 22, FontWeight.w600, c.ink, tracking: -0.4, height: 1.2, display: true),
    titleLarge: s(t.titleLarge, 20, FontWeight.w600, c.ink, tracking: -0.3, height: 1.2, display: true),
    titleMedium: s(t.titleMedium, 17, FontWeight.w600, c.ink, tracking: -0.4, height: 1.25),
    titleSmall: s(t.titleSmall, 15, FontWeight.w600, c.ink, tracking: -0.2, height: 1.3),
    bodyLarge: s(t.bodyLarge, 17, FontWeight.w400, c.ink, tracking: -0.4),
    bodyMedium: s(t.bodyMedium, 15, FontWeight.w400, c.ink2, tracking: -0.2),
    bodySmall: s(t.bodySmall, 13, FontWeight.w400, c.ink3, tracking: -0.1),
    labelLarge: s(t.labelLarge, 17, FontWeight.w600, c.ink, tracking: -0.4),
    labelMedium: s(t.labelMedium, 13, FontWeight.w500, c.ink2),
    labelSmall: s(t.labelSmall, 12, FontWeight.w500, c.ink3),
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
    // iOS-style touch feedback: a soft highlight (plus Pressable's scale),
    // no Material ink ripple.
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.ink.withValues(alpha: light ? 0.05 : 0.08),
    // iOS push + edge swipe-back on every platform.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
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
        textStyle: WidgetStateProperty.all(text.labelLarge?.copyWith(fontSize: 16)),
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
        textStyle: WidgetStateProperty.all(text.labelLarge?.copyWith(fontSize: 16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: minTarget,
        shape: WidgetStateProperty.all(stadium),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.ink3 : c.link,
        ),
        textStyle: WidgetStateProperty.all(text.labelLarge?.copyWith(fontSize: 16)),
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
      floatingLabelStyle: text.labelMedium?.copyWith(color: c.ink2),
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
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      // On is the primary pair (off-white track and a dark thumb in dark, the reverse in light); off is quiet.
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.ink3),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.card2),
    ),
  );
}

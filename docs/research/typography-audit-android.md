# Android typography hierarchy audit (2026-12-15)

Read-only audit of `apps/mobile` against current typography hierarchy practice. Verdict: **partly followed, about 6/10**.

## Standard used
1. One type scale of about 6–9 steps (Material 3 roles; Flutter 2021 TextTheme values).
2. Hierarchy from size and colour before weight; 2–3 weights (400, 500, 600).
3. One page title per screen; levels about 1.2x apart, not split by weight alone.
4. 12 sp minimum (11 only for very short labels).
5. Contrast 4.5:1 for body text, 3:1 for large text.
6. Survives 200% text (Android 14 non-linear scaling).
7. Sentence case; no uppercase tracked labels; no italic for emphasis.
8. Tighten tracking only on display sizes.
9. Tabular money figures, with money as the focal element.
10. Three visibly different text colour roles.

Sources:
- Material 3 type scale: https://m3.material.io/styles/typography/type-scale-tokens
- Flutter `TextTheme`: https://api.flutter.dev/flutter/material/TextTheme-class.html
- Apple HIG typography: https://developer.apple.com/design/human-interface-guidelines/typography
- WCAG 1.4.3 contrast: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
- WCAG 1.4.4 resize text: https://www.w3.org/WAI/WCAG22/Understanding/resize-text.html
- Android 14 non-linear font scaling: https://developer.android.com/about/versions/14/features#non-linear-font-scaling
- Inter dynamic metrics: https://rsms.me/inter/dynmetrics/

## What works
- **Page titles:** every screen gets one from `LargeTitleScaffold` (`displaySmall`, 34, w700, Bricolage).
- **Section headers:** `titleLarge`, 20.
- **Hero figures:** larger than the title (56, 48, 40).
- **Money:** `moneyStyle` always sets tabular figures.
- **Case:** no uppercase labels.
- **Contrast:** passes everywhere.
- **Large text:** about 30 layouts stack above 1.3x text.

## Problems, ranked by how visible they are
1. **Home hero:** the inner text is all 14 or 15 px, with levels set only by weight, and the axis labels are 11 px (`home_hero.dart:236-260`, `home_hero_parts.dart:121`).
2. **Figures the same size as the page title:** the Budgets and card-detail hero figures are 34 (`budgets_screen.dart:372`, `card_detail_screen.dart:232`).
3. **17 px means three things:** `titleMedium`, `bodyLarge` and `labelLarge` are all 17, so sheet titles, body text and buttons blur together.
4. **ink2 and ink3 are nearly the same:** 1.15:1 apart in light and 1.31:1 in dark (`tokens.dart:145-146,187-188`). In practice there are only 2 visible text roles.
5. **Labels and day totals shout:** w700 and w800 labels and day totals (`pills.dart`, `activity_widgets.dart:52`, `credit_cards_screen.dart:123`, `plan_screen.dart:266,513`).
6. **Transactions header:** hand-sized at 13 and 14, and the filter badge uses `TextScaler.noScaling`.
7. **Too many sizes and weights:** 17 distinct sizes, 5 weights, and 8 hero sizes (26–56). The overrides: 35 `fontSize:`, 73 `fontWeight:` and 23 raw `TextStyle(`.
8. **Tracking and an unused font:**
   - Negative tracking at 13 and 15 px, which contradicts `design.md:58`.
   - JetBrains Mono is bundled (about 1.3 MB) but used only for raw SMS text.
   - `design.md:56` still describes the Expo API.

## Target scale
| Role | Size / line height | Weight | Use |
|---|---|---|---|
| displaySmall (Bricolage) | 34/1.1 | 700 | Page title |
| headlineSmall (Bricolage) | 24/1.2 | 600 | Sheet title, Settings name |
| titleLarge (Bricolage) | 20/1.25 | 600 | Section header |
| titleMedium | 17/1.3 | 600 | Row and card title |
| bodyLarge | 16/1.4 | 400 | Body, inputs |
| labelLarge | 16/1.25 | 600 | Buttons |
| bodyMedium | 14/1.4 | 400, ink2 | Secondary line |
| labelMedium | 13/1.3 | 500, ink2 | Chips, captions |
| bodySmall | 12/1.35 | 400, ink3 | Meta (12 is the floor) |

**Money:** five sizes only (hero 48, with Home's 56 as the one exception; display 40; large 28; row 16; small 14). Weight 600, or 700 for heroes. No tracking below 20 px.

**Other changes:**
- Tracking 0 on every role at 17 px or smaller.
- ink3 visibly lighter than ink2 while keeping 4.5:1.
- Rename `kMoneyFamily` to `kMonoFamily` and keep one weight.

## Plan
- **Agent A:** `lib/theme`, plus `features/home`, `activity`, `onboarding` and `auth`.
- **Agent B:** the other features.
- **After the loading work:** the `lib/shared` widgets (section header `maxLines: 2`, pills, rows, sheet title, dock labels, time labels).
- **Same commits:** fix `design.md` and the mobile design-system doc, and redraw the goldens.

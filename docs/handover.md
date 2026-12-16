# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

Shipping v0.36.0 (owner said "ship now", 2026-12-16): ship PR from develop; after merge check Release, Android APK and Deploy, then record the release. Owner merges (or says "merge").

### On develop since v0.35.0 (goes out in this ship)
- **Android design audit** (`docs/research/mobile-design-audit.md`; every route and sheet drawn by `tool/shots/audit_shots_test.dart`). Rating Needs work. Fixed so far: C1 to C4 and T1 to T3. Next in the report order: P2, P3, P8, P10 and P5 (shared widgets), then K1 to K4 (colour), T4 to T7, then per screen.
- **C2, sign in again keeps waiting entries** (0f8c6c71): "Sign out instead" uses `keepSaves: true` and tears push down locally. The send-or-delete dialog answers only by its buttons. qa-matrix row 333.
- **C1, C3, C4** (24c908d5): the `amberText` token; `SheetHeader` and `DayHeader` stack instead of splitting words; at large text the New entry keypad sits in the scroll and the bill repeat unit is a dropdown. qa-matrix row 334.
- **T1 to T3** (f16448dc): 600 only on the page title and the main figure; two heading roles (section title 20/500, group label 13/500 ink2); Home title "Home"; large titles capped at 1.3x; Bold font files removed.
- Open: at 2x a section title nearly matches the capped page title. The web minor dependency updates (vite, @hookform/resolvers, @types/react, oxlint, typescript-eslint) were left for the next web ship.

### Shipped in v0.35.0
- **Workflow names by stage** (6e8648b, shipped without a release in PR #77): `Pre-check:`, `PR:`, `Ship:`; main ruleset requires `Pre-check: web, API and SMS parser`.
- **Review shows the message for booked payments** (f4bc9c2): created acks and created re-reads keep the encrypted text until the item is finished, 30 days at most (ADR 0027 amendment 2026-12-16). Gap: confirming from Activity or the web does not forget the text (no capture id on `LedgerTransaction`); the 30-day limit wipes it.
- **One Trace in Recents after an update** (f4bc9c2, 6abda01): MainActivity `singleTask`, `taskAffinity=""` kept against task hijacking (minSdk 26). Phone check: `apps/mobile/docs/updates.md` row U11.
- **HDFC card UPI names the payee's UPI id** (acb499a): merchant `*8224@ybl`; "At NA" stays empty. Parser v9 (TS, Kotlin, golden). Kept Review messages already read as money do not gain it on re-read (`isBetterRead` ignores a merchant alone).
- **Smoother opens on Android**: motion tokens in `lib/shared/motion.dart` (open 350, close 220, M3 emphasized curves), Android page transition `lib/theme/page_transitions.dart` (predictive-back fade-forwards, 350 ms), tab switches fade in 150 ms (`lib/shared/branch_fade.dart`), ink ripple on rows, dialogs fade and grow (`showAppDialog`), menus on tokens; all off under reduce motion. design.md section 11. Not done: `android:enableOnBackInvokedCallback` (predictive-back peek; needs PopScope checks).
- Owner checks on the phone: Recents after the update (U11), a booked SMS shows its text in Review, an HDFC card UPI payment shows the UPI id, the feel of opens and tab switches (and that "Remove animations" or battery saver is off).

### Shipped in v0.34.0
- **Android typography** (plan `docs/research/typography-plan-android.md`). Owner said "go" without picking, so the recommendations apply: page title 34/700 (the only 700), money 600 everywhere, light ink3 `#686870`, dark ink3 unchanged. Commits `56baac0` (theme, `MoneySize`/`moneyFor`, shared widgets, fonts, tests, docs), `e57f40a` (Home, Transactions, Review, auth, onboarding), `bc84894` (money screens, Settings), `1e3ceb1` (old money APIs and Inter Bold removed, typography test over all of `lib`, section header stacks its action above 1.3x, Trends reserves its heading), `92e56ca` (review fixes: sheet titles measured, Trends cache, floating labels 12 sp), goldens redrawn.
- Owner phone check still open: qa-matrix rows 328 and 329 (largest font on Android 14+).
- Known gaps: at 1.3x and more on a 360 dp phone a long one-word sheet title ("Edit transaction") ellipsizes inside its two lines; web dark ink3 `#9A9AA0` is closer to ink2 than the Android one (decide whether the web follows); the design-system artifact page still shows the old scale.

### Shipped in v0.33.0
- **Web hide-balance eye on every money page** (ba26aaa): `PageHeader money` prop puts the eye beside the bell on Home, Transactions, Accounts, account detail, Cards, Plan, Trends, Weekly recap, Bills, Review.
- **Android month sheet** (d70b55d): card rows show what their shared line owes (`cardFigure` + `balanceAtLine`).
- **Android screens load without layout shift** (411e981, 23d2976, 22e2e69; audit `docs/research/mobile-loading-shift-audit.md`):
  - Shared pieces in `lib/shared`: `AsyncView` reserves the skeleton's height during its 300 ms delay and has `keepPrevious` (last value dimmed on month/week/filter change); skeletons measured from the real rows (`SkeletonListRow`, `SkeletonLedgerRow`, `SkeletonSectionHeader`, `SkeletonDayHeader`); `ReservedSlot`; `SizedSkeleton` (real widget from sample data, laid out invisibly); the offline banner waits 2 s at start-up; the slow-connection line overlays the skeleton.
  - Every screen reworked (Home, Transactions, Accounts, Credit cards, Plan, Budgets, Bills, Trends, Weekly recap, Review, Notifications, Settings and sub-screens, Update sheet, category grids).
  - Tests: `test/helpers/no_shift.dart` (`expectNoShift`, `ShiftProbe`), `no_shift_test.dart`, `no_shift_home_activity_test.dart`, `no_shift_money_test.dart`, `no_shift_lists_test.dart`, `skeleton_match_test.dart`, `load_fixes_test.dart`. Rule written in `docs/guidelines/states.md` section 2 (mobile).
  - Owner decision 2026-12-15: Home's "Needs you" sits **below Latest transactions** in one column (under the hero in two). Home has a fixed status slot above the hero ("Updated", stale, failed).
  - Review fixes in: filter dim can't stick, card figures from one `creditCardSummaries` function, "Sign in again" reads `credentialStatusProvider`, Needs you waits at most 4 s, Plan settings row retries on error, hidden placeholders take no focus or taps.
  - Known gaps: Trends and Review real data can differ from the skeleton shape (one change when data lands); the Transactions review card can pop in if Home hasn't loaded; Settings reconnect banner and the failed-refresh stale notice still push; the plan setup sheet form skeleton not reshaped.
- **Web typography hierarchy** (b7228c2; audit `docs/research/typography-audit-web.md`): page title `text-title1` 1.75rem Bricolage (h1 only), h2/h3 Inter, section and card titles `text-title3`, row title 500 and amount 600, figures never smaller than h1, 0.75rem floor, dialog titles `text-title2`, no `text-sm/xs/base`; light amber `#965800`, ink3 light `#686870` and dark `#9A9AA0` pass 4.5:1; `label`, `caption`, `callout` are deprecated aliases (`badge.tsx` still uses `text-caption`); routes-render test checks no skipped heading level. design.md section 4 rewritten. **Not seen in a browser yet**: the owner should look at Home, Transactions, Plan and a dialog in `pnpm dev`.

### Android typography: background (superseded by the plan above)
Audit in `docs/research/typography-audit-android.md` (verdict 6/10). Its draft summary, refined in the plan:
- One 9-role scale in `lib/theme/app_theme.dart` (displaySmall 34/700 page title, headlineSmall 24/600 sheet title, titleLarge 20/600 section, titleMedium 17/600 row title, bodyLarge 16/400, labelLarge 16/600 buttons, bodyMedium 14/400 ink2, labelMedium 13/500 ink2, bodySmall 12/400 ink3 floor); set displayLarge/displayMedium/headlineLarge; drop the button 16 overrides; tracking 0 at 17 px and below.
- Money in five sizes (`MoneySize`: hero 48, Home 56 exception, display 40, large 28, row 16, small 14), weight 600 (700 hero).
- Make ink3 visibly lighter than ink2 (`tokens.dart:145-146,187-188`), keep 4.5:1 (`test/contrast_test.dart`).
- Fix: Home hero inner 14/15 weight-only levels and 11 px axis labels; Budgets and card detail figures equal to the title (34 to 40); w700/w800 labels and day totals; Transactions header hand sizes and the `noScaling` filter badge; `SectionHeader` maxLines 2; dock labels 11 to 12; sheet title to headlineSmall.
- Rename `kMoneyFamily` to `kMonoFamily`, ship one JetBrains Mono weight (about 1.3 MB saved).
- Fix `docs/guidelines/design.md:56-58` (still describes Expo) and the mobile design-system doc; redraw goldens; split into two Sonnet agents (theme + home/activity/onboarding/auth; the other features), shared widgets last.
- The web scale is now 28/20/17/15/13/12; keep Android's page title at 34 (native large title) unless the owner wants parity.

### Other open items
- Owner phone checks: v0.32.0 Transactions header (keyboard, back, TalkBack, dark; qa-matrix rows 324 to 327), update sheet "See all changes", glass dock, shared-card figures, and the new loading behaviour once shipped.
- Web: `not-found.tsx` and `route-error.tsx` h1s are `text-title2`; decide whether they move to `text-title1`.
- Google Play build still waits on the owner choosing a Play Console account; web push next after that.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.

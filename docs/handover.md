# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-21

## Current task

**Web Home redesign, in progress (2026-12-22):** owner approved the dashboard mockup (canvas https://claude.ai/artifact/RqtEHWUwxbErwn1N6wXfYX; copy in `docs/research/home-redesign-mockup.html`): layout from the owner's reference shots, colours and fonts from the app's Graphite theme, Lucide icons, squircle corners, account card carousel. Owner: "design approved redesign the home page now other pages we will do after this". A Sonnet agent is building the new shell (sidebar, header) and Home from existing endpoints only; then review, checks, commit. Other pages follow later.

None in flight. **v0.39.2 shipped 2026-12-22** (PR #90 merged at a39685bb, APK `trace-0.39.2-52.apk`; Release on Node 26, Deploy and Android APK green). What shipped (owner: "do the small items and ship, close the issues"): web money rule (`wholeOrSmall`, totals summed from shown figures, `cardOwedShown`), ink2 to Android values, error page h1 `text-title1`, capture re-read twin check (API `duplicate` outcome, phone `Outcome.Duplicate`), `rollup:check` prints JSON, `popDialog` guard; hono 5 deploys with it. Issues: #52 closed (superseded by DetailDialog), #49 trimmed to forecast and anomaly alerts, #50 to web push. Sentry TRACE-API-5 and TRACE-ANDROID-1 resolved. Next: owner checks in progress.md Open items.

**v0.39.1 shipped 2026-12-21** (PR #89 merged at 8f7d05c3, APK `trace-0.39.1-51.apk`; Release, Deploy and Android APK green). Next (owner): dependency majors (hono 5, TypeScript 7, semantic-release 26, conventional-changelog-conventionalcommits 10), one at a time, and a clean-up of stale Open items in progress.md.

Before that: **Web wording follow-up, shipped in v0.39.1 (2026-12-21; reviewed, checks green):** web and shared now match the Android HIG wave 3 wording (this time last week, Received, Moved, Move money, waiting entries, one short date format `shortDay` / `dayRangeText` in `packages/shared/src/dates.ts`, Wants violet `want` in `ui-tokens`) and both apps drop the "Rough:" prefix and say "Received so far" (`plan-text-golden.json`). Next: owner review, then commit and ship (web, shared and Android: a `feat` or `fix` type decides the release).

None in flight. **v0.39.0 shipped 2026-12-21** (PR #88 merged at 4d7ce66b, APK `trace-0.39.0-50.apk`; Release, Deploy and Android APK green; issue #44 closed). Android only: the Today home screen widget (`docs/research/today-widget.md`; Left today or Spent today hero, week strip, month line, wallpaper colours on Android 12+, Hide balance masks amounts, refresh on capture, hourly, midnight and tap; old Left today widget data wiped by UpgradeCleanup v44). Next: owner phone checks qa-matrix 352 to 361 (heights, resize, 200% font, SMS speed, midnight), then the web wording follow-up, issue #87 when speed needs it, #46.

Before that: **Research, 2026-12-21: #44 Today widget** (owner asked for good UI research, then a full market study: 30 apps, Google tiers, glanceability research). Note: `docs/research/today-widget.md`; mockup canvas https://claude.ai/artifact/DQ3PQbGZYxtLNccdYCaA5G. Owner said go ("looks good", 2026-12-21). Building: Sonnet agent for native (Pigeon, Kotlin, layouts, refresh jobs, capture hook, Left today removal) and one for Dart (buildTodayData, WidgetSync, pin offer, Settings row, tests, qa-matrix) in parallel; shared fixture test/fixtures/widget_today_*.json keeps both parsers equal. Built, reviewed twice (2 high, 4 medium, 4 low, then 1 medium and 4 low; all fixed), checks green: analyze 0, 2665 Flutter tests, Android unit tests and assembleDebug, feature docs check. Committed on develop. Next: owner's phone checks qa-matrix 352 to 361 (heights at 2x1/2x2 and 200% font, resize to 4x2 on a Pixel, SMS within seconds, midnight); ship is a feat release (v0.39.0) on "ship". No code yet.

Before that: None in flight. **v0.38.0 shipped 2026-12-21** (PR #86 merged at 0aebc1f9, APK `trace-0.38.0-49.apk`; Release, Deploy and Android APK green). Next: phone checks qa-matrix 349 to 351; issue #87 when speed needs it; web wording follow-up. What shipped: data freshness fixes (owner: "fix all"; audit `docs/research/data-freshness-audit.md`, D1 to D33 except D30, left by choice). Server and web: 3d3a335a (recurring post takes `X-Occurrence`, review confirm one batch, web query keys and pending-until-refetch). Android: `RealtimeDispatcher.afterWrite` after every save, Home and accounts fetch generations, offline last-good fallback, Review actions in `reviewPendingProvider` (sent on leave and on background, reset on account change), midnight rollover, kept id after an unknown create (create plus a follow-up PATCH when queued), save-at-once for Extra SMS senders and Bank apps, docs say the API ignores `Idempotency-Key`. Three review rounds. Checks: analyze 0, 2516 tests, 104 goldens unchanged, docs check. Phone checks: qa-matrix 349 to 351. Next ship is a fix release (v0.37.4). Follow-up after a web research check (owner: "do all that is best"): the app refreshes after every write from one table of API paths (`write_resources.dart`, interceptor, one round per save, flush or Review batch; a test fails on an unmapped write path); every API write route declares its retry safety (`write-safety.ts`, test); request keys with stored answers (migration 0022 `idempotency_keys`) only on routes marked `idempotency-key` (the admin announcement send), pass-through elsewhere so released apps are unaffected; `POST /api/review/transactions/{id}/unconfirm`; Review confirm and remove commit at once with a server Undo (web and app). Migration 0022 applies to production on the next ship's deploy (additive table).

**v0.37.3 shipped 2026-12-19** (PR #85 merged at 4802e9cf, APK `trace-0.37.3-48.apk`; Release, Deploy and Android APK green): spacing groups 3 to 6, the Apple guidelines audit waves 1 to 4 and the spacing re-audit fixes. Next: web follow-up for the pinned wording (Plan "Rough:", "Came in so far", Trends "Came in", "by now last week", receipt date format, ui-tokens `want` mirror); open decision on Accounts' swipeable wallet (L5); phone checks qa-matrix 337 to 348. Before that:

None in flight. **v0.37.2 shipped 2026-12-18** (PR #84 merged at dae798d7, APK `trace-0.37.2-47.apk`; Release, Deploy and Android APK green): Home status line at the foot, spacing groups 1 and 2. Next: spacing group 3 (Home: Needs you as money rows, hero bars, hero padding, inner radius 12), then 4 (sheets), 5 (large text, plus turning the 7 skipped overflow checks in `test/wide_screens_test.dart` back on), 6 (small items); phone checks qa-matrix 337 to 339. Before that:

**Done on develop 2026-12-18, not shipped: spacing fix group 2, page top** (S5): tab roots put the bell and avatar capsule on the large-title row (no empty 52 dp bar; title width reserves the capsule; small title fades in over the second half of the collapse; refresh offset at the real content top), pushed pages 12 dp from the back button to the title glyphs (scales with the title up to 1.3x), 16 from the title to content, pushed pages end 24 above the bottom (no dock clearance), TalkBack reads Back, then the page action, then the title on pushed pages; Check capture and Keep capture running are pushed large-title pages with `PinnedActionBar`; Settings, Bank messages and Unmatched paddings; wide Transactions pane level with the title row; qa-matrix row 339. Left: Plan month stepper reads about 32 under the title (stepper row itself is tall), Bills first header about 36.

**Done on develop 2026-12-18, not shipped: spacing fix group 1** from `docs/research/mobile-spacing-audit.md` ("Order to fix" 1: S1 to S4, S7). One rhythm: 32 above a section title, 8 under it (a link no longer stretches the header; `TapTargetLink` / `TouchSlop` keep a 48 dp touch and TalkBack target without layout height), headings on the 16 edge, new shared `FieldHeading`, settings rows 36 chip / 12 gap / 52 (64 two-line, switch rows 52, one TalkBack node with toggled state), money rows 44 / 12 / 64 (`TxnRow.verticalPadding`, `TxnRow.dividerIndent`), card padding 16, heroes 24/24/24/16, siblings 12; skeletons follow; goldens redrawn; qa-matrix row 338. Next: spacing group 3 (Home), 4 (sheets), 5 (large text), 6 (small items). Also unshipped: Home status line at the foot (ec7b43fc). Both are fixes, so the next ship is v0.37.2.

Before that: None in flight. v0.37.1 shipped 2026-12-17 (PR #83, APK `trace-0.37.1-46.apk`; Release 34 s, Deploy 50 s, APK about 5 min after the merge, all green): design audit group 3, formats and type (one money format, looser figure tracking, clearer ink2, 16 sp row titles, section titles capped at 1.6x). Next: audit group 4 (layout and consistency), the web money rule and ink2 follow-up, phone checks (qa-matrix 328 to 336). Before that: v0.37.0 shipped 2026-12-16 (PR #82, APK `trace-0.37.0-45.apk`; Release 1.5 min, Deploy 2.5 min, APK 7.8 min after the merge, all green): every tab and segment switch glides like the dock (`GlideSegments`) and no tap flash on the dock. Next: audit group 3, phone checks (qa-matrix 328 to 336). Before that: v0.36.2 shipped 2026-12-16 (PR #81 merged at fb4c935c, APK `trace-0.36.2-44.apk`; Release, Android APK and Deploy green): tabs switch at once and only the dock pill glides (`TabStack`), design audit group 2 (colour), and the faster CI (first ship under it: Release 52 s, then Deploy, web live about 2 min after the merge). On develop, not shipped: every tab and segment switch glides like the dock (`GlideSegments`, 4cb39985, a feat, so the next ship is v0.37.0). Next: ship that, audit group 3, phone checks (qa-matrix 328 to 336). Before that: v0.36.1 shipped 2026-12-16 (PR #80, APK `trace-0.36.1-43.apk`; Release, Android APK and Deploy green): the dock fix (tab switch slides with the lens via `TabFlow`, steady collapse) and audit group 1. CI after it (af4e3eb3, on develop, takes effect at the next ship): Pre-check on PRs only, Deploy after Release, the Android pre-check in three parallel jobs. Next: audit group 2 (colour), and the phone checks (qa-matrix 328 to 335). Before that: v0.36.0 shipped 2026-12-16 (PR #79, APK `trace-0.36.0-42.apk`; Pre-check, Release, Android APK and Deploy green). Next: the audit fixes left (below), and the owner's phone checks (qa-matrix 328, 329, 333, 334).

### Shipped in v0.36.0
- **Android design audit** (`docs/research/mobile-design-audit.md`; every route and sheet drawn by `tool/shots/audit_shots_test.dart`). Rating Needs work. Fixed so far: C1 to C4 and T1 to T3. Next in the report order: P2, P3, P8, P10 and P5 (shared widgets), then K1 to K4 (colour), T4 to T7, then per screen.
- **C2, sign in again keeps waiting entries** (0f8c6c71): "Sign out instead" uses `keepSaves: true` and tears push down locally. The send-or-delete dialog answers only by its buttons. qa-matrix row 333.
- **C1, C3, C4** (24c908d5): the `amberText` token; `SheetHeader` and `DayHeader` stack instead of splitting words; at large text the New entry keypad sits in the scroll and the bill repeat unit is a dropdown. qa-matrix row 334.
- **T1 to T3** (f16448dc): 600 only on the page title and the main figure; two heading roles (section title 20/500, group label 13/500 ink2); Home title "Home"; large titles capped at 1.3x; Bold font files removed.
- Open: at 2x a section title nearly matches the capped page title. The web minor dependency updates (vite, @hookform/resolvers, @types/react, oxlint, typescript-eslint) were left for the next web ship.

### Next: Android design audit, fixes left (status 2026-12-16)
Source: `docs/research/mobile-design-audit.md` (ids below match it). Done and shipped in v0.36.0: C1 to C4, T1 to T3. Left, in the report's order; groups 1 and 2 give the biggest visible change for the least work. Code by Sonnet agents; after each group redraw the goldens (`flutter test --tags goldens --update-goldens`) and the audit pictures (`tool/shots/audit_shots_test.dart`), look at them, review, commit.

1. **Shared widgets: done on develop 2026-12-16** (P1 partly: dock icons, Home trend arrow, rationale bullets, category chips, Credit cards ring, Trends axis labels and account card height still to scale). Also done: the dock (tab switch slides with the lens via `TabFlow`; collapse only on user scrolls, timer after scroll end, end-of-list block, `reset()` on tab change), qa-matrix row 335. Was:
   - P2: `ListRow` subtitles cut to one line at 1x (`rows.dart:355`); allow 2 lines.
   - P3: grouped sections invisible on sheets in light (white on white); `card2` for groups on sheets.
   - P8: `AppSizes.tapTarget` 44 (iOS) to 48 (Android).
   - P10: dialogs colour Cancel in the ember (in dark it matches Sign out); padding drops to about 8 dp at 2x. `dialogTheme` with fixed 24 dp padding, Cancel in ink.
   - P5: delete transaction confirms and also offers Undo (drop the dialog); Delete account's final button is black (make it red).
   - P1: icons, rings and discs don't grow at 2x (battery step numbers, Bank apps letters and "80 / %" overflow); one `scaledIcon` helper.
2. **Colour: done on develop 2026-12-16** (neutral chips with a `meaningful` flag, solid hero, no glows or washes, ink links with chevrons, bucket colours Needs ink / Wants ember / Saved green on the selected month only, Sign out and Archive not red, Check capture optional problems neutral; left: `ProgressRing` soft glow, the web mirror in `packages/ui-tokens` still has the washes). Was:
   - K1: `RowColors`, 10 hard-coded iOS hues on icon chips, 169 uses; neutral chips.
   - K2: peach, teal and red washes, gradient avatars, brand-mark violet glow, budget glow pulse.
   - K3: the ember on every link; links in ink, ember only for today and one primary action.
   - K4: indigo and blue charts; Wants in warning amber.
   - P4: one meaning per colour (red: money out and permanent deletes only; "On" good on Bank messages but bad on Battery).
3. **Formats and type: done on develop 2026-12-17** (one money rule: whole rupees for balances and totals, paise for transactions, a non-zero amount under ₹0.50 keeps its paise, totals built from the shown figures, TalkBack says what is shown; money tracking loosened; ink2 moved so ink2 and ink3 are 1.6:1 apart; row titles 16; Weekly recap and Trends fixes; section titles capped at 1.6x). Web left to match: account rows and account detail still show paise, the web `cardFigure` and `packages/shared/src/money-golden.json` still read a balance under ₹0.50 as ₹0, and `packages/ui-tokens` has the old ink2. Was:
   - T4: three money formats (`₹4,500.00 owed` on Home vs `₹4,500 owed` on Accounts); whole rupees for balances, paise for transactions.
   - T5: tight tracking, the minus touches the ₹.
   - T6: ink2 and ink3 only 1.3:1 apart.
   - T7: rows 15 sp, try 16.
   - T8: small Weekly recap and Trends layout issues.
   - New: at 2x a section title (40 sp) nearly matches the capped page title (about 44); cap section titles at about 1.6x.
4. **Layout and consistency:**
   - L1: account cards keep their height at 2x and cut the name.
   - L2 and P7: three month steppers, three Retry styles, three date formats.
   - L3: one-row groups in Settings.
   - L4: the crowded All / Spent / Income / Moved control.
   - L5: accounts shown twice on Accounts.
   - P9: icon-only dock tabs (add labels), gesture-only actions (Review swipe, sender remove, drag to reorder) need a visible or TalkBack alternative.
   - P6: missing data looks like data ("Due day not set", "Bank: Not listed"); make it a tappable "Add …".
   - W1: copy ("Rough:", "Debit / Credit", "₹260 less than by now last week"). Done on web and Android 2026-12-21.
5. **Per screen** (Part 3, about 100 smaller findings; many go with 1 to 4). Ones that stand alone:
   - Month sheet "Spent ₹0" next to "Spent this month ₹26,741" (two sources).
   - The Credit cards ring shows one card's limit beside the total.
   - Check capture styles optional and required problems the same.
   - The dark sign-in fields are about 1.2:1.
   - Plan and Bills day counts disagree.
6. **Before the next audit:** fix the test fixtures. Plan your month (skeleton only), Settings preferences, tablet Accounts and iPad Transactions couldn't be judged.

### Shipped in v0.35.0
- **Workflow names by stage** (6e8648b, shipped without a release in PR #77): `Pre-check:`, `PR:`, `Ship:`; main ruleset requires `Pre-check: web, API and SMS parser`.
- **Review shows the message for booked payments** (f4bc9c2): created acks and created re-reads keep the encrypted text until the item is finished, 30 days at most (ADR 0027 amendment 2026-12-16). Gap: confirming from Activity or the web does not forget the text (no capture id on `LedgerTransaction`); the 30-day limit wipes it.
- **One Trace in Recents after an update** (f4bc9c2, 6abda01): MainActivity `singleTask`, `taskAffinity=""` kept against task hijacking (minSdk 26). Phone check: `apps/mobile/docs/updates.md` row U11.
- **HDFC card UPI names the payee's UPI id** (acb499a): merchant `*8224@ybl`; "At NA" stays empty. Parser v9 (TS, Kotlin, golden). Kept Review messages already read as money do not gain it on re-read (`isBetterRead` ignores a merchant alone).
- **Smoother opens on Android**: motion tokens in `lib/shared/motion.dart` (open 350, close 220, M3 emphasized curves), Android page transition `lib/theme/page_transitions.dart` (predictive-back fade-forwards, 350 ms), tab switches slide the way the dock lens travels (`lib/shared/tab_flow.dart`, replaced the 150 ms fade of v0.35.0), ink ripple on rows, dialogs fade and grow (`showAppDialog`), menus on tokens; all off under reduce motion. design.md section 11. Not done: `android:enableOnBackInvokedCallback` (predictive-back peek; needs PopScope checks).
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

See progress.md "Open items" (cleaned up 2026-12-21).

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.

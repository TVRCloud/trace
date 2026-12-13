# Code structure audit (2026-12-13)

Read-only audit of how the code is organised after v0.19.0 (`develop` at `53a93e3`). Scope: `apps/api`, `apps/web`, `apps/mobile` (Dart and Kotlin), `packages/*`, docs and tooling. Rules checked: [structure.md](../guidelines/structure.md), [coding.md](../guidelines/coding.md), [ADR 0018](../adr/0018-app-folder-structure.md), `apps/mobile/CLAUDE.md`, `apps/mobile/docs/feature-map.md`. Nothing was changed.

## Verdict

The TypeScript side has held up well as features piled up:
- `pnpm lint` has 0 warnings and `pnpm typecheck` passes.
- `pnpm test` runs 2,815 tests in 159 files in 11.4 s, all passing.
- On web there are 0 cross-feature imports, 0 cases of shared code importing a feature, 0 `../../` imports and 0 barrel files.
- API routes are thin: no database access in any `*.routes.ts`.

The debt sits in three places:
1. **Logic that exists in two languages with nothing tying them together.** The plan sentences are written in both TS and Dart with no golden test. The Dart drift tests that do exist never run in CI.
2. **The inherited Android code still carries removed features.** Munshi, the Spent and Left-today widgets, Alerts, and SSE calls to `/api/integrations/*` are hidden or unregistered, not deleted. The docs still describe them as live.
3. **Docs drift.** The guidelines still describe Expo. `progress.md` open items are a changelog with zero-padded numbering.

Size today:

| Area | Files | Lines |
|---|---|---|
| apps/api/src | 111 | 10,967 |
| apps/web/src | 373 | 20,953 |
| apps/mobile/lib | 210 | 50,793 (6,144 of it is `models.freezed.dart`) |
| apps/mobile/android/app/src/main | 132 | 12,846 |
| packages/shared/src | 49 | 5,767 |
| packages/sms-parser | 146 | 13,539 (4,333 source) |
| packages/sms-parser-kotlin | 86 | 4,697 (3,941 source) |

## Ranked findings

Effort: S = under half a day, M = 1 to 2 days, L = more than 2 days.

### High

**H1. CI never runs the Android checks.** Effort S.
- **Evidence:**
  - `.github/workflows/ci.yml` runs `pnpm lint`, `typecheck`, `test` and `./gradlew test` for `packages/sms-parser-kotlin` only.
  - `android.yml` builds the release APK and runs no tests.
  - No workflow runs `flutter analyze`, `flutter test` or the app's Kotlin unit tests (`testDebugUnitTest`, 22 files, 3,254 lines).
  - So the three cross-language drift tests are enforced only when someone runs them locally:
    - `test/institutions_test.dart:9` parses `packages/shared/src/institutions.ts`.
    - `test/money_golden_test.dart:11` reads `money-golden.json`.
    - `test/money_plan_test.dart:692` reads `money-plan-golden.json`.
- **Fix:** add a `mobile` job to `ci.yml` with `flutter analyze --fatal-warnings`, `flutter test` and `./gradlew testDebugUnitTest`, filtered by path to `apps/mobile/**` and `packages/shared/src/*golden*`, `institutions.ts`.

**H2. The plan sentences and sums are duplicated TS to Dart with no drift test.** Effort M.
- **Evidence:**
  - About 800 lines of web-only code: `apps/web/src/utils/plan-text.ts`, `plan-split.ts`, `plan-buckets.ts`, `plan-breakdown.ts`, `month-end.ts`.
  - `apps/mobile/lib/core/plan_text.dart` (328 lines) copies them by hand. Its header says "change both together".
  - Money formatting and the plan engine already have goldens; the plan wording does not.
- **Fix:**
  - Move the pure TS functions to `packages/shared/src/plan-text.ts`, so the web imports them from shared.
  - Generate `plan-text-golden.json` (inputs to sentences) from the TS tests, the same way `money-golden.json` is made.
  - Add a Dart test that reads it, like `money_golden_test.dart`.

**H3. Removed Android features are still in the build.** Effort M, after H1. Verified by `rg`; full list in the delete list.
- **Munshi:**
  - `MunshiChannel.kt` is still registered at `MainActivity.kt:64,78`. Nothing in Dart uses the channel.
  - `MunshiQuickActivity.kt` is not declared in the manifest, so it would crash if launched.
  - `MunshiWidgetProvider.kt` is not in the manifest.
  - Also: layouts, strings, a style, 3 Dart providers with no reader (`prefs.dart:130-172`) and tokens (`glowGold`, `orbInk`, `AppSizes.orb`).
- **Spent and Left-today widgets:**
  - The manifest registers only `QuickAddWidgetProvider` (`AndroidManifest.xml:84`), `RecentWidgetProvider` (`:97`) and `RecentWidgetService` (`:110`).
  - The other providers are still there: `MonthWidgetProvider` 252, `MonthWidgetService` 47, `MonthSnapshot` 101 and `ExpenseWidgetProvider` 111 lines, plus about 1,500 lines of `widget_month*.xml`.
  - `WidgetRefresher.kt:87,105,118` calls `/api/integrations/currencies`, `/home` and `/stats`. It is turned off by `LegacyBackend.AVAILABLE = false`.
- **Alerts:**
  - Turned off on every platform (`platform_capabilities.dart:25,36`), but all of it remains: Dart `alerts.dart`, `alerts_native.dart`, `alerts_api.g.dart`, the rationale branch (`router.dart:46,163`), and launch handling in `app.dart:87-177`.
  - Kotlin `alerts/` (about 470 lines) polls `/api/integrations/notifications` (`AlertsCore.kt:126`).
  - `apps/mobile/CLAUDE.md` calls this "done". It is hidden, not removed.
- **SSE:** `review_api.dart:270-325`, `changes()` and `eventStream()`, call `/api/integrations/changes` and `/events`. They have no callers, and those routes don't exist in `apps/api`.
- **Fix:** delete in the order of the phased plan. Delete only behind the Kotlin and Dart tests, and remove the tests that cover only dead code.

### Medium

**M1. API services repeat each other's logic, and modules reach into each other.** Effort M.
- **Duplicated logic:**
  - `overview.service.ts` works out the budget totals by hand (`active.reduce(...)`). Shared `monthTotals` (`packages/shared/src/budgets.ts:89`) already does this.
  - `insights.service.ts:76` re-does the "near limit" rule from `budgetLevel` (`budgets.ts:76`).
  - The two disagree: `monthTotals` uses a fixed 80%, while `budgetLevel` uses each budget's `alertPercent`.
- **Double reads:**
  - `overview` and `insights` call `getDaySettings` and then `loadPlan`, which reads settings again inside its batch.
  - `insights` also makes a second database round trip after its `Promise.all`.
- **Fragile batch:** `plan.service.ts` takes its batch apart by position (`Batch[9]`, an 11-element destructure). Reordering `plan.reads.ts` silently breaks it.
- **Module coupling:**
  - 9 modules import each other's internals. Examples: `review.service.ts:9-12` imports from `captures` and `transactions`; `overview.service.ts:7-10` from 4 modules.
  - `plan.routes.ts:6` imports `BudgetSchema` from `budgets.routes.ts` (one route file importing another).
  - `captures` has no route file; its endpoints are in `review.routes.ts:21,35`.
  - Nothing lints API module boundaries (`eslint.config.js:10`, `APPS = ["web"]`).
- **Fix:**
  - Use `monthTotals` and `budgetLevel`, and decide whether the month uses `alertPercent`.
  - Let `loadPlan` return the settings it read.
  - Name the batch parts with an object map.
  - Move `BudgetSchema` to `packages/shared/src/budgets.ts`.
  - Add `captures.routes.ts`.
  - Write down the allowed module dependencies in structure.md: `settings`, `transactions` and `budgets` are base modules; `plan`, `overview`, `insights` and `review` compose them.

**M2. Date helpers are scattered over packages/shared and the web.** Effort S.
- **In `packages/shared`:**
  - `addDays` and `localDate` sit in `accounts.ts:283,290` (18 import sites take date helpers from `@trace/shared/accounts`).
  - `todayIn` is in `overview.ts:106`, `currentMonthIn` in `budgets.ts:57`.
  - `dates.ts` holds the rest.
- **On web:**
  - Month-name arrays are defined 5 times: `lib/recurring-view.ts:5`, `utils/plan-text.ts:95`, `features/weekly-review/utils/review-text.ts:5`, `features/overview/components/overview-hero.tsx:11`, and shared `transactions.ts:129`.
  - There are 3 to 4 "1 Jan" formatters: `dayMonth` twice, `shortDay`, `dayName`.
- **In the API:** inline month maths in `plan.service.ts:73`.
- **Fix:**
  - Move every date helper into `packages/shared/src/dates.ts` and re-point the imports.
  - Add `MONTHS`, `SHORT_MONTHS`, `dayMonth` and `shortDay` there.

**M3. zod and the shared root barrel are in the web entry chunk.** Effort S.
- **Evidence:**
  - From the existing `apps/web/dist` (Dec 11 build, may be stale), the entry chunk is 452 KB raw, about 141 KB gzipped, and contains `ZodError`.
  - Path 1: `lib/api-error.ts:1` imports `@trace/shared`, whose root `index.ts` re-exports `schemas/auth`, `app-config` and `telemetry`.
  - Path 2: zod `validateSearch` in `routes/_app/transactions.tsx:2` and `weekly-review.tsx:2`; those parts are not split out.
- **Fix:**
  - Import from a subpath (add `./errors` to the shared exports).
  - Use plain validators in the two routes, as `reset-password.tsx` already does.
  - Re-measure with a build.

**M4. Seven D1 tests set up their own database instead of using the harness.** Effort S.
- **Evidence:**
  - 15 `*.d1.test.ts` files exist. 8 use `startD1` from `lib/d1-test-harness.ts`.
  - The other 7 repeat the `getPlatformProxy` and migration bootstrap inline: `institution`, `credit-lines`, `migration-0017`, `capture-formats`, `auth-mail`, `account-deletion`, `auth-delete`.
  - `auth-mail.d1.test.ts` is the slowest test file (6.8 s). Next are `recurring-cron` (4.2 s) and `credit-lines` (3.4 s).
  - The harness lives in `lib/`, beside Worker code.
- **Fix:** move the harness to `apps/api/src/test/d1-harness.ts` and switch the 7 tests to `startD1`. Each file should then be faster.

**M5. The guidelines and READMEs describe code that no longer exists.** Effort S.
- **Root docs:**
  - `docs/guidelines/coding.md:45-54,64,107`: Reanimated worklets, Expo Go, `expo-sqlite`, SecureStore via Better Auth's Expo plugin.
  - `structure.md:18,102,115`: sms-parser "(Phase 2)", Expo's `app/sign-in.tsx`, features "most are placeholders".
  - `states.md:194-195`: `expo-haptics`, Reanimated.
  - `design.md:245`: `expo-font`.
  - `architecture.md:11,26,68`: "Phase 2".
  - `README.md:16` says recurring isn't built (it shipped).
  - `ADR 0018` says mobile tests run in Vitest; `vitest.config.ts` has no mobile project.
  - The `eslint.config.js:6` comment says the rules cover "both apps"; only web is covered.
- **Mobile docs:**
  - `docs/realtime.md` (60 lines) describes SSE that doesn't exist.
  - `docs/feature-map.md` names about 20 files that don't exist (`forecast_api`, `tax_api`, `goals_api`, `loans_api`, `stats_api`, `backup_api`, `realtime_service`, `sse`, `alerts_bell`, ...). Its widgets row lists removed widgets with `api/home/route.ts`. Its scripts row names 4 scripts that don't exist.
  - Missing files listed in folder CLAUDE.md files:
    - `lib/core/api/CLAUDE.md`: 23 `*_api.dart` files, plus a section on `/api/integrations/`.
    - `lib/core/realtime/CLAUDE.md`: `realtime_service`, `sse`, refreshes for goals, loans and tax.
    - `lib/core/native/CLAUDE.md:8`: `munshi_native.dart`.
    - `lib/shared/CLAUDE.md:9-10`: `alerts_bell.dart`.
    - `features/home/CLAUDE.md`: `hero_balance.dart`.
    - `features/review/CLAUDE.md`: `refund_widgets.dart`.
    - `features/settings/CLAUDE.md:8`: a Munshi switch and `lib/features/munshi/`.
    - `android/.../widget/CLAUDE.md`: all 5 widgets as live.
  - `bash scripts/check_feature_docs.sh` only checks that docs were touched, not that the listed files exist.
- **Fix:**
  - Rewrite the stale sections.
  - Extend `check_feature_docs.sh` to fail when a backticked `*.dart` or `*.kt` path in a CLAUDE.md or the feature map does not exist.

**M6. The open-items list in `docs/progress.md` is really a changelog.** Effort S.
- **Evidence:**
  - Items are numbered `00000000000000.` down to `0.`, then `0a`, `0b`, `0c`, `0e`, `0d` (out of order), then `1` to `6`.
  - Markdown renders this as one list starting at 0, so the numbers carry no meaning.
  - Items say "on `develop`, not shipped" although they shipped in v0.12 to v0.19.
  - "forgot password (needs an email provider)" is still under Later (it shipped in v0.18.0).
  - The file is 36 KB; 30 lines are over 400 characters.
- **Fix:**
  - Split it into "Open items" (a plain numbered list of what is still open, one line each, linking the issue) and "Shipped log" (newest first, one paragraph per release), or move the log to `CHANGELOG.md` and the release notes.
  - Keep `progress.md` under about 150 short lines.

**M7. `lib/core` on mobile is a dumping ground, and the big Dart files hold several widgets each.** Effort L, incremental.
- **`lib/core`:**
  - 45 files mix platform and API code (`app_lock`, `secure_window`, `api/`, `auth/`) with feature state (`home.dart` 368, `plan.dart`, `budgets.dart`, `review.dart`, `providers.dart` 538) and text (`plan_text.dart`, `labels.dart`).
  - Features import their own state from `core`, so `core` depends on every feature's domain.
- **Hand-written Dart files over 600 lines:**

  | File | Lines |
  |---|---|
  | `accounts/account_sheet.dart` | 1,523 (one State spans `:58-1341`) |
  | `shared/widgets.dart` | 1,443 (27 classes) |
  | `activity/txn_sheet_parts.dart` | 1,023 (11 classes) |
  | `plan/plan_setup_sheet.dart` | 906 |
  | `recurring/recurring_sheet.dart` | 865 |
  | `activity/add_transaction_sheet.dart` | 862 |
  | `activity/activity_screen.dart` | 808 |
  | `shared/premium.dart` | 780 |
  | `settings/settings_screen.dart` | 734 |
  | `home/home_screen.dart` | 733 |
  | `accounts/accounts_screen.dart` | 707 |
  | `onboarding/onboarding_screen.dart` | 675 |
  | `shared/app_shell.dart` | 639 |
  | `plan/plan_screen.dart` | 622 |
  | `budgets/budget_sheet.dart` | 611 |
  | `budgets/budgets_screen.dart` | 604 |

- **Fix:** see the target layout. Split the top 3 first, at the natural seams:
  - `account_sheet`: save and archive logic `:382-570` into a controller; bank and opening-balance fields `:710-884`; card-sharing pills `:884-1011`; the private tiles `:1341+`.
  - `widgets.dart`: rows, states (`:861-1155`), pills, `AmountKeypad` (`:1381`).
  - `txn_sheet_parts`: type and kind switch, amount hero, category grid, transfer ends.
- **Rule to add:** an `apps/mobile` size guideline (warn at 400 lines, matching the web's 250 in spirit) and a check in `check_feature_docs.sh`.

### Low

**L1. Web duplicates.** Effort S to M.
- **Hooks:** `features/admin/hooks/use-debounced.ts` and `features/transactions/hooks/use-debounced.ts` are the same apart from the delay.
- **Components:**
  - `recurring-kind-switch.tsx` vs `transactions/components/kind-switch.tsx`: they differ only in a label.
  - `recurring-account-select.tsx` vs `transaction-account-select.tsx`.
  - `accounts/components/confirm-dialog.tsx` vs `admin/components/confirm-change-dialog.tsx`.
- **Constants and formatters:**
  - `PLAN_DEFAULTS` (`utils/plan-buckets.ts:58`) copies shared `PLAN_DEFAULT_NAMES` (`categories.ts:68`).
  - `groupedRupees` (`utils/plan-setup.ts:28`) hard-codes `en-IN` beside shared money code.
  - `const money = (p) => formatMoney(p, { whole: true })` is defined in 3 files.
- **Fix:** move the hooks to `hooks/` and the components to `components/pickers` and `components/feedback`, and build the constants from shared.

**L2. Web placement nits.** Effort S.
- **Pure helpers inside component files**, about 9, e.g. `transaction-row.tsx` `transactionTitle`, `account-detail-page.tsx:176`, `overview-page.tsx:117`, `budget-groups.tsx:12`.
- **Hooks in `lib/`:** `useSessionExpired` (`lib/session-expired.ts:46`), `useOutbox` (`lib/outbox.ts:72`).
- **One-user utils:** `utils/month-end.ts` is used only by plan.
- **Shell logic in a route:** `routes/_app.tsx` (54 lines) works out the review badge (`counts.needsReview + counts.couldntMatch`); a `useShellProps()` hook would hold it.
- **Domain code in the shared layer:** the money-plan code spans `components/money-plan`, `utils/plan-*`, `hooks/use-plan-setup-save.ts` and `lib/money-plan.ts`. `lib/recurring.ts`, `lib/transactions.ts`, `use-transaction-actions.ts` and `use-recurring-actions.ts` are domain code in shared folders. This is legitimate (each is used by 2 or more features), but undocumented.

**L3. Untested stateful web code.** Effort M. `lib/outbox.ts` (207 lines: flush and retry) and `lib/drafts.ts` have no tests, although coding.md §10 requires tests for anything with branches.

**L4. The 250-line rule is weaker than it reads.** Effort S.
- `max-lines` skips blank lines and comments and is only a warning.
- 5 source files are over 250 physical lines and pass: `packages/shared/src/accounts.ts` 353, `packages/ui-tokens/src/index.ts` 305, `apps/api/src/modules/accounts/accounts.service.ts` 302, `packages/db/src/schema/app.ts` 281 (7 tables), `apps/web/src/features/plan/components/budget-form.tsx` 259.
- **Fix:** split `shared/accounts.ts` into schemas, display and date parts (M2 removes the date part), and `schema/app.ts` per table group.

**L5. The TS SMS parser has no runtime user.** Effort: a decision, no code.
- `packages/sms-parser` (4,333 lines of source) is imported by no app. It exists to produce `golden/parse-golden.json`, which the Kotlin port (3,941 lines) must match (`GoldenTest.kt`, run in CI).
- That is two hand-kept parsers, each change ported once. It is fine if TS stays the specification, but no ADR says so.
- **Fix:** add a line to ADR 0026, or a new ADR, naming TS as the reference and Kotlin as the port.

**L6. Over-exported symbols.** Effort S.
- About 50 API and shared exports are used only inside their own file, e.g. `toSeries`, `cardsOnLine`, `runJob`, `PAGE_SIZE`, `ACCOUNT_TYPE_COLORS`.
- `firstUpcomingIndex` (`packages/shared/src/recurring.ts`) is used nowhere.
- **Fix:** drop the `export` keywords. Consider `knip` in CI later (it needs a dependency, so ask first).

**L7. 39 `flutter analyze` issues (the accepted baseline).** Effort S.

| Count | Rule |
|---|---|
| 26 | `curly_braces_in_flow_control_structures` (mostly `lib/core/api/*`, `api_error.dart`) |
| 4 | `unused_import` (warnings): `lib/core/api/review_api.dart:13`, `test/review_test.dart:2`, `test/ui_polish_test.dart:1`, `test/widget_sync_test.dart:2` |
| 3 | `unnecessary_import` (tests) |
| 2 | `library_private_types_in_public_api` (tests) |
| 2 | `deprecated_member_use`: Sentry `extra`, `lib/core/telemetry/reporter.dart:56-57` (move to Contexts) |
| 1 | `use_null_aware_elements` |
| 1 | `prefer_initializing_formals` (`features/review/txn_form.dart:26`) |

- **Fix:** `dart fix --apply`, plus the two Sentry lines by hand. Then make the analyzer fatal in CI (H1).

**L8. Misnamed live code.** Effort S.
- `lib/core/realtime/realtime_dispatcher.dart` is live: it groups refreshes together after writes, on resume and after captures (`:23`, "Trace has no change stream"). The folder name and its CLAUDE.md suggest SSE.
- **Fix:** rename it to `core/refresh/refresh_dispatcher.dart` and rewrite its CLAUDE.md.

## Delete list

"No callers" was checked with `rg -w <symbol>` over `apps/mobile/lib`, `test` and `android/app/src` (generated files excluded), and against `AndroidManifest.xml` for Android components.

### High confidence

| Item | Evidence of no callers |
|---|---|
| `apps/mobile/lib/core/api/review_api.dart:270-325` `changes()`, `eventStream()` | `eventStream`: 1 hit (its definition). No `.changes(` call on the review API. `/api/integrations/*` is not mounted in `apps/api/src/index.ts:39-53` |
| `android/.../MunshiWidgetProvider.kt` | Not in the manifest; referenced only by itself and the widget CLAUDE.md |
| `android/.../MunshiQuickActivity.kt`, `WidgetIntents.openMunshiWindow` | Activity not declared in the manifest; only callers are `MunshiWidgetProvider` and `MunshiChannel` |
| `android/.../MunshiChannel.kt` and its registration at `MainActivity.kt:64,78` | No `munshi` code in `lib/` (only comments and the dead providers below) |
| `res/layout/widget_munshi.xml`, `res/xml/munshi_widget_info.xml`, `widget_ic_mic.xml`, `widget_munshi_preview.xml`, the `widget_munshi_*` strings (`values/widget_more_strings.xml:49-51`), the Munshi window style (`values/styles.xml:18`) | Used only by the Munshi classes above |
| `MonthWidgetProvider.kt`, `MonthWidgetService.kt` | Not in the manifest; each referenced only by the other and `WidgetSectionStores.kt` |
| `res/layout/widget_month.xml`, `_tall`, `_wide`, `_full`, `_list_row`, `res/xml/month_widget_info.xml`, `widget_month_preview_image.xml`, the `widget_month_*` strings | Used only by `MonthWidgetProvider`; `month_widget_info` has 0 references |
| `lib/core/prefs.dart:13-16,129-174`: `munshiEnabledProvider`, `munshiRationaleProvider`, `orbSpotProvider` (with `OrbSpot`, `OrbSpotState`) | 1 hit in Dart each (the definition) |
| `lib/theme/tokens.dart:295,298,369`: `glowGold`, `orbInk`, `AppSizes.orb` | Definition plus CLAUDE.md only |
| `PlatformCapabilities.quickWindow` (`platform_capabilities.dart:16,33,57`) | Set, never read |
| `lib/core/money.dart`: `baseCurrencyWord`, `groupWhole`, `groupTypedAmount`, `paiseFraction`, `formatSignedMinor`, `minorToInput` | Definition only (`groupTypedAmount` is also named in `features/home/CLAUDE.md:34`, which is stale) |
| `lib/core/labels.dart`: `queueReasonCopy` (with the `no_matching_loan` copy); `sourceBanner` once its test goes | Definition only, or test only |
| `lib/core/telemetry/reporter.dart:103` `reportError`, `lib/shared/unsent_prompt.dart:12` `sameServer`, `features/recurring/recurring_actions.dart:12` `seriesTitle` | Definition only |
| `apps/mobile/docs/realtime.md` | Describes SSE and `/api/integrations/events`, which don't exist |
| Missing-file entries in the feature map and folder CLAUDE.md files (M5) | Each named path checked; no such file |
| `apps/web/src/components/ui/card.tsx`, `components/ui/avatar.tsx` | 0 imports |
| `recharts` in `apps/web/package.json` | 0 imports |
| `BudgetRing` in `apps/web/src/features/plan/components/budget-ring.tsx` (keep `LEVEL_COLOR` or move it to `budget-tile.tsx`) | Only `LEVEL_COLOR` is imported (`budget-tile.tsx:6`) |
| Web `getTransaction` (`lib/transactions.ts:80`), `okEmpty` (`lib/api-error.ts:123`), `isApiError` (`lib/api-error.ts:53`) | Definition only |
| `firstUpcomingIndex` (`packages/shared/src/recurring.ts`) | 0 uses in apps, packages or tests |
| One of the two web `use-debounced.ts` files (after moving one to `hooks/`) | Duplicate |

### Medium confidence (needs a refactor or a product decision first)

| Item | Why medium |
|---|---|
| The whole Alerts feature: Dart `core/alerts.dart`, `core/native/alerts_native.dart`, `alerts_api.g.dart`, `pigeons/alerts_api.dart`, the `rationale/alerts` branch (`router.dart:46,163`, `rationale_screen.dart:69`), the alerts launch code in `app.dart`, Kotlin `alerts/`, `alerts_test.dart`, `AlertsCoreTest.kt` | Off on every platform and its only endpoint doesn't exist, but the code says it is kept "for when a Trace route exists". The owner decides; git history keeps it either way |
| `ExpenseWidgetProvider.kt`, `widget_2x2.xml`, `widget_4x1.xml`, `expense_widget_info.xml`, `MonthSnapshot.kt`, `WidgetPresenter.kt`, the `update` / `updateMonth` Pigeon messages (`widget_native.dart:15,21`), `WidgetRefresher.kt` (calls `/api/integrations/*`, turned off), `WidgetSpentTiersTest.kt`, most of `WidgetRefresherTest.kt`, the Spent and limit fixtures in `test/fixtures/widget_snapshots/` | Dead behaviour, but `WidgetHostApiImpl` and `WidgetRefreshWorker` use `ExpenseWidgetProvider` as a store and refresh hub. Move what Quick add and Recent need first, then delete |
| `labels.dart:118-141` `aa` and `n8n` channels | Trace never sends them, as far as `apps/api` and `packages/shared` show |
| `private_files.dart:11,13,124` `etbackup-` cleanup | Removed feature, but may still clean old installs; harmless |

### Low confidence (check before touching)

- `activitySearchRequestProvider`: its only producer may have been Munshi.
- The `loan` gradient (`tokens.dart:332`) and icon (`labels.dart:170`).
- The legacy `/plan/accounts` redirect to `/accounts` (`router.dart:78`).

## Target layout (only where it differs from today)

```
apps/api/src/
├── lib/
│   ├── auth/               auth.ts, session.ts, session-policy.ts, password.ts, email-check.ts,
│   │                       user-name.ts, account-deletion.ts (now 7 loose files in lib/)
│   ├── mail/, telemetry/   unchanged
│   └── …                   db, errors, router, origin, rate-limit, saves, admin, app-config, api-headers
├── modules/
│   ├── captures/captures.routes.ts   /captures/sync and /captures/reread move out of review.routes.ts
│   └── …                             base modules (settings, transactions, budgets, categories, accounts)
│                                     may be imported; composite modules (plan, overview, insights, review)
│                                     may not be imported by base ones (documented in structure.md)
└── test/d1-harness.ts      was lib/d1-test-harness.ts

packages/shared/src/
├── dates.ts                every date helper (addDays, localDate, todayIn, currentMonthIn, MONTHS, dayMonth)
├── plan-text.ts            plan sentences, now in apps/web/src/utils/plan-*.ts
├── plan-text-golden.json   read by the Dart test (like money-golden.json)
├── budgets.ts              + BudgetSchema (now in budgets.routes.ts)
└── index.ts                errors and ids only, so the web entry never pulls zod

apps/web/src/
├── hooks/use-debounced.ts
├── components/pickers/     + account-select, kind-switch
└── components/feedback/    + confirm-dialog

apps/mobile/lib/
├── core/                   platform and transport only: api/, auth/, offline/, native/, telemetry/,
│                           refresh/ (was realtime/), app_lock, secure_window, prefs, money, update
├── features/<f>/
│   ├── <f>_state.dart      feature providers, now in core/home.dart, core/plan.dart, core/budgets.dart …
│   └── widgets/            split sheets: account_sheet → form fields, card section, controller
└── shared/widgets/         widgets.dart split into rows.dart, states.dart, pills.dart, keypad.dart
```

## Phased clean-up plan

Each phase is its own commit (or a few). Every phase must keep `pnpm check`, `flutter analyze`, `flutter test` and `gradlew testDebugUnitTest` green. No behaviour changes until phase 5.

1. **Safety net first (S).**
   - Add the mobile CI job (H1).
   - Fix the 39 analyzer issues and make the analyzer fatal (L7).
   - Add tests for `lib/outbox.ts` and `lib/drafts.ts` (L3).
   - Add the plan-text golden from the current TS output and a Dart test that reads it (H2, test half). It should pass against today's Dart; if not, record the differences before changing anything.
2. **Delete the high-confidence dead code (S to M).**
   - Mobile Munshi, the Month widget, SSE methods and dead functions.
   - Web `card`, `avatar`, `recharts`, `BudgetRing`, dead exports; `firstUpcomingIndex`.
   - Fix the matching docs in the same commit (feature map, folder CLAUDE.md files, `realtime.md`), per `apps/mobile/CLAUDE.md`.
   - Build the APK once to confirm resources still link.
3. **Docs (S).**
   - Remove the Expo text from the guidelines.
   - Fix README and ADR 0018.
   - Restructure `progress.md` into open items plus a shipped log (M6).
   - Extend `check_feature_docs.sh` to check that listed paths exist (M5).
4. **Moves with no logic change (M).** Behind the existing tests:
   - dates into `shared/dates.ts` (M2);
   - plan text into shared (H2);
   - `BudgetSchema` into shared;
   - `captures.routes.ts`;
   - the D1 harness move plus the 7 tests switched to `startD1` (M4);
   - web duplicate hooks and components (L1, L2);
   - `realtime` renamed to `refresh` (L8).
5. **Small behaviour-preserving refactors (M).**
   - API: `monthTotals` and `budgetLevel` reuse, settings from `loadPlan`, a named batch map (M1). The overview, insights and plan D1 tests pin the output; check row counts with `meter`.
   - Web entry: subpath imports, plain `validateSearch` (M3). Measure the entry chunk before and after.
6. **Product decisions, then medium-confidence deletions (M).**
   - The owner decides whether Alerts stays.
   - Move what Quick add and Recent need out of `ExpenseWidgetProvider`, then delete Left today and Spent with their tests and fixtures.
7. **Mobile layout (L, gradual).** Split `account_sheet.dart`, `shared/widgets.dart` and `txn_sheet_parts.dart`. Move feature state out of `core/` one feature at a time, starting with the screens you are already changing. Golden shots (`tool/shots`) guard the UI.

## How this was measured

- `pnpm lint`: 0 warnings, 2.2 s.
- `pnpm typecheck`: passes.
- `pnpm vitest run --reporter=json`: 2,815 passed, 0 failed, 159 files, 11.4 s wall.
- `flutter analyze`: 39 issues, 4 of them warnings.
- `rg` for imports, symbols and API paths; `wc -l` for sizes.
- `git log --since=2026-11-01 --name-only` for churn. The most-changed code files are `apps/api/src/index.ts` (23), `lib/auth.ts` (16), `packages/db/src/schema/app.ts` (18), `transactions-page.tsx` and `plan-page.tsx` (11 each).
- Web bundle figures come from an existing `apps/web/dist` (not rebuilt). Nothing was edited apart from this file.

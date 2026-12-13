# Plan
Purpose: the Plan tab (`/plan`, a `StatefulShellRoute` branch, third in the bar; Budgets and Bills under `/plan/*` and the Weekly recap `/weekly-review` are pushed over it; `LargeTitleScaffold(showProfile: true)`; ADR 0037): the money plan (ADR 0036: Left to spend, the needs / wants / savings split, the Budgets tile as the one summary of the budgets) over the money tools beyond the daily view. Three tiles are listed: Budgets, Bills, Weekly recap (Credit cards moved into Accounts at `/accounts/cards`; the old `/plan/credit-cards` paths redirect) (Accounts is a tab, and `/plan/accounts` redirects to it). The rest of the old Plan list was removed (ADR 0026) and returns as each backend ships.

## Files
- plan_screen.dart (ADR 0036 part, `_top`): reads `planProvider(planMonthProvider)` (`GET /api/plan`). With a plan: `PlanMonthBar`, `PlanLeftHero` (or `PlanInviteHero` when there is no figure), `MonthEndCard` (this month only), `SplitCard` (or `SplitInviteRow` while the split is off and the figure is income-based), then the tool tiles. An older server (`planProvider` answers null) keeps the budgets `_Hero` below; a failed plan is an `InlineError` with Retry; loading is the hero skeleton.
- plan_hero.dart: `PlanLeftHero` (Left to spend, per day, basis, `RoughLine`, "How this is worked out"; tap opens the breakdown), `RoughLine` (tappable to Review, or the setup for money not sorted), `PlanInviteHero` ("See what's left to spend"), `PlanMonthBar` (forward stops at this month).
- breakdown_sheet.dart: `showPlanBreakdown(context, month:)`, `PlanBreakdownSheet`: the receipt from `breakdownLines` and `cardDueLines` (`lib/core/plan_text.dart`) in an `AsyncView`; Change take-home pay and Change split open the setup.
- split_card.dart: `SplitCard` (three `GlowBar`s in bucket colours, the wants pace tick on the current month, Not sorted with Sort these, pace and savings line, the soft over-target line with Change split and Edit budgets), `SplitInviteRow`.
- (bucket_budgets.dart moved to `lib/features/budgets/bucket_header.dart`: one budgets list, grouped by bucket on the Budgets screen while the split is on.) Was: `BucketBudgets`: the month's budgets (from `MoneyPlan.budgets`) grouped Needs, Wants, Savings, Not sorted by their category's bucket, a subtotal line each, the month ring in the header; empty offers "Set a monthly budget".
- month_end_card.dart: `MonthEndCard`: in the first 7 days of a month, when last month's plan ended above zero; Record a transfer (`addTransactionFlow` on transfer with the amount and the first account that counts as savings) or Not now, remembered in `monthEndDismissedProvider`.
- plan_setup_sheet.dart: `showPlanSetup`, `PlanSetupSheet` ("Plan your month": take-home pay with "Use that" for the 3-month average, preset chips, Custom (three whole percents adding up to 100), Don't split, the split preview; the category list (`BucketPicker` per category, Add Investments and EMI) and the savings accounts list push inside the sheet), `BucketPicker` (shared with the category sheet). One `SaveRunner` run: `PATCH /api/settings`, `PUT /api/categories/buckets` (with `addDefaults`), `PATCH /api/accounts/{id}` per changed switch; offline "Save when connection is back" keeps all of them as one pending entry (`kind: plan`). Toast "Plan started" the first time, else "Plan saved".
- plan_setup_save.dart, plan_setup_pages.dart: `part` files of `plan_setup_sheet.dart` (the save and queue, the main, categories and accounts pages). `plan_setup_widgets.dart`: `BucketPicker` (shared with the category sheet), `PlanSetupChip`, `PlanSetupSplitPreview`, `PlanSetupNavRow`, `PlanSetupBucketRow`.
- plan_setup_sheet.dart also holds "My own daily amount" (wave 2.5): a `spendLimitRow` (`lib/features/settings/preference_rows.dart`, key `dailyLimit`) at the foot of the main page, the daily limit (`PATCH /api/settings` `dailyLimit`). It opens its own amount sheet and saves at once (not with Save plan); the server then makes Left to spend today follow it (`usesDailyLimit`). Settings has one "Plan settings" link that opens this sheet.
- plan_look.dart: `bucketColor` (needs indigo, wants amber, savings green, not sorted graphite: the web's row keys, always with words), `planMoney`, `planSpoken`.
- plan_screen.dart: `PlanScreen`, `PlanEntry` (with its `PlanSection`: budgets, recurring, weekly) and the `planGroups` list. A big card leads with what is left to spend this month (falls back to the accounts total, then to an invitation to set a budget); each entry is a `Slab` tile with a live figure (Budgets ring and amount left, Bills and recurring the number due now in amber, else the next due date). Every tile `push`es its page.
- plan_figures.dart: `BudgetTotals`, `AccountTotals`: the sums behind the hero and tiles (pure, tested).

## Talks to
- `planProvider`, `planMonthProvider`, `monthEndDismissedProvider`, `planApiProvider` (`lib/core/plan.dart`), models in `lib/core/api/plan_api.dart`, words and sums in `lib/core/plan_text.dart` (the web's `apps/web/src/utils/plan-*.ts` strings: change both together).
- Router: `/plan`, `/plan/budgets`, `/plan/recurring` in `lib/router.dart`.
- Reads `budgetsProvider` (this month, same key as the Budgets screen), `accountsProvider`, `recurringProvider` and `balanceHiddenProvider`; pull to refresh invalidates them.

## Rules and gotchas
- One engine (ADR 0036): every plan figure and decision comes from the server (`overBy`, `split.wants.ahead`, `split.savings.reached`, `confidence.reasons`, `usesDailyLimit`); the app only formats them (`lib/core/plan_text.dart`, mirroring the web's sentence per reason). Parsed as optional, so a missing field reads as nothing. Display-only sums stay local: the pace tick's position, today's spent (per day less left today), the breakdown's budgets-only first line (`leftInBudgets`, as the web does).
- Over plan never reads red: "₹2,300 / more than planned this month", "Next month starts in N days.", no per-day line. Only wants get a pace tick; no needs warning ever.
- Hide balance masks every plan figure, spoken labels included: every sentence builder in `lib/core/plan_text.dart` takes `hidden` (amounts become `hiddenMoney()`), never a regex over finished text. The setup sheet shows the 3-month average and the split preview as dots, and with a saved take-home pay it leaves the field empty with a dots hint (an untouched field keeps the saved figure). `expectNoFigures` in `test/money_plan_test.dart` checks text and semantics.
- `planProvider` is invalidated by realtime (transactions, accounts, budgets) and after the setup saves; pull to refresh invalidates it too.
- When budgets fail and there is no net worth to show, the hero is an `InlineError` with Retry (budgets and accounts again), never the "Plan your month" invite (that is only for no budgets). A tile whose figures failed says "Couldn't load" (spoken too); it still opens its tool, which has its own Retry.
- To add a tool: build it in its own `lib/features/<name>/` against a real Trace endpoint, add its route in `lib/router.dart`, then add an entry here. No "Soon" rows and no mock data.
- Tiles stack to one column above 130% text; ring labels stop growing at 120%. Hidden balances (`balanceHiddenProvider`) show dots and never count up. A loading tile shows `Skeleton`s; an error or no data shows the plain subtitle.
- Built from `Slab`, `ProgressRing` and `HeroFigure` in `lib/shared/premium.dart`.

- Ring labels come from `BudgetTotals.percentLabel` (`lib/core/percent.dart`), never from the clamped ring value, so an over-limit month reads 112%, not 100%.

## Tests
- `test/money_plan_test.dart` (models, words, breakdown, Plan screen states and 1x/2x light/dark, Overview card, the setup sheet's writes), `test/plan_test.dart`, `test/recurring_test.dart`, `test/wide_screens_test.dart`, `test/app_test.dart`.

## Last changed
ADR 0036 v1 (Left to spend hero, breakdown, split card, budgets by bucket, month-end card, the "Plan your month" sheet, month bar).
Percent labels from `lib/core/percent.dart` (labels not clamped, "<1%").
States audit (hero error with Retry instead of the invite; tiles say Couldn't load; skeleton region).

# Plan
Purpose: a pushed page (`/plan`, opened with `context.push` from Overview): the home of money tools beyond the daily view. Today four tools have a Trace backend: Accounts, Budgets, Credit cards, Bills and recurring. The rest of the old Plan list was removed (ADR 0026) and returns as each backend ships.

## Files
- plan_screen.dart: `PlanScreen`, `PlanEntry` (with its `PlanSection`: accounts, budgets, cards, recurring) and the `planGroups` list. A big card leads with what is left to spend this month (falls back to the accounts total, then to an invitation to set a budget); each entry is a `Slab` tile with a live figure (Accounts total, Budgets ring and amount left, Credit cards total owed and a ring of limits in use, Bills and recurring the number due now in amber, else the next due date). Accounts goes to `/accounts` (`context.go`, the tab), the others `push`.
- plan_figures.dart: `BudgetTotals`, `AccountTotals`: the sums behind the hero and tiles (pure, tested).

## Talks to
- Router: `/plan`, `/plan/budgets`, `/plan/credit-cards` (+ `:id`), `/plan/recurring` in `lib/router.dart`.
- Reads `budgetsProvider` (this month, same key as the Budgets screen), `accountsProvider`, `creditSummaryProvider`, `recurringProvider` and `balanceHiddenProvider`; pull to refresh invalidates them.

## Rules and gotchas
- When budgets fail and there is no net worth to show, the hero is an `InlineError` with Retry (budgets and accounts again), never the "Plan your month" invite (that is only for no budgets). A tile whose figures failed says "Couldn't load" (spoken too); it still opens its tool, which has its own Retry.
- To add a tool: build it in its own `lib/features/<name>/` against a real Trace endpoint, add its route in `lib/router.dart`, then add an entry here. No "Soon" rows and no mock data.
- Tiles stack to one column above 130% text; ring labels stop growing at 120%. Hidden balances (`balanceHiddenProvider`) show dots and never count up. A loading tile shows `Skeleton`s; an error or no data shows the plain subtitle.
- Built from `Slab`, `ProgressRing` and `HeroFigure` in `lib/shared/premium.dart`.

- Ring labels come from `BudgetTotals.percentLabel` and `CreditSummary.usedLabel` (`lib/core/percent.dart`), never from the clamped ring value, so an over-limit month reads 112%, not 100%.

## Tests
- `test/plan_test.dart`, `test/recurring_test.dart`, `test/wide_screens_test.dart`, `test/app_test.dart`.

## Last changed
Percent labels from `lib/core/percent.dart` (labels not clamped, "<1%").
States audit (hero error with Retry instead of the invite; tiles say Couldn't load; skeleton region).

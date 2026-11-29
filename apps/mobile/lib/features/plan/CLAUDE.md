# Plan
Purpose: a pushed page (`/plan`, no longer a tab; opened with `context.push`); the home of everything beyond the daily view (accounts, budgets, goals, sinking funds, cash, net worth, loans, credit cards, recurring, subscriptions, bills, analytics, forecast, weekly review).

## Files
- plan_screen.dart: `PlanScreen`, `PlanEntry` (with its `PlanSection`) and the `planGroups` list. A big card leads with what is left to spend this month (falls back to the accounts total, then to an invitation to set a budget); each ready entry is a `Slab` tile with a live figure (Accounts total, Budgets ring and amount left, Goals nearest ring, Spend limit ring and what is left today, Loans net owed, Credit cards total due and a ring of limits in use); entries with no `route` sit in one quiet block under "Soon" and do nothing. Live: Accounts (`/accounts`, the Accounts tab: the tile uses `context.go` for any route outside `/plan`, `push` for the rest), Budgets (`/plan/budgets`), Envelopes (`/plan/envelopes`, plain subtitle, no live figure: the mode is optional), Goals (`/plan/goals`), Investments (`/plan/investments`, what the holdings are worth now and which way, in the gain's colour with the percent in words), Sinking funds (`/plan/funds`, what to set aside each month and a ring of how full the funds are together), Spend limit (`/plan/spend-limit`, the only place the limit is changed; screen in `lib/features/home/spend_limit_screen.dart`), Loans (`/plan/loans`), Credit cards (`/plan/credit-cards`), Recurring (`/plan/recurring`, plain subtitle, no live figure yet), Subscriptions (`/plan/subscriptions`, monthly cost and how many are active), Bills (`/plan/bills`, total due in the next 14 days and how many are overdue), Analytics (`/plan/analytics`), Forecast (`/plan/forecast`, the balance in 30 days, or "short by <day>" in the expense colour), Weekly review (`/plan/weekly-review`, last week's spend and which way it moved), Bank sync (`/settings/bank-sync`, plain subtitle, no live figure; the screen lives in `lib/features/bank_sync/`), Unusual spending (`/plan/anomalies`, how many alerts wait: "N to check" in amber, or "nothing to check"; the plain subtitle on an error or an older server), Household (`/plan/household`, a plain row with no live figure: the screen is in `lib/features/household/`), Tax year (`/plan/tax`; a plain row, with no request, until the Tax screen has been opened once in the session, then what is deductible this financial year and its label; the plain subtitle for an empty year or an older server).
- `DetailScaffold(title: 'Plan')` with a back button. The top bar has the shared Alerts bell (`AlertsBell`, added by `LargeTitleScaffold` by default; see `lib/shared/CLAUDE.md` and `lib/features/notifications/`). Every Plan section screen has it too, except Household and Unusual spending, which are Settings pages as well.
- plan_figures.dart: `BudgetTotals`, `AccountTotals`, `nearestGoal`: the sums behind the hero and tiles (pure, tested).

## Talks to
- Router: the `/plan` branch in `lib/router.dart`; a section's screen is a child route pushed on the root navigator (`parentNavigatorKey: _rootKey`), like Settings subpages.
- Reads `cashProvider` (the Cash tile), `netWorthProvider` (the Net worth tile), `budgetsProvider` (this month, same key as the Budgets screen), `managedAccountsProvider`, `goalsProvider`, `creditSummaryProvider`, `loansProvider`, `subscriptionsProvider`, `sinkingFundsProvider`, `holdingsProvider`, `homeProvider` (the Spend limit tile), `billsProvider`, `forecastProvider(30)` (the Forecast tile), `weeklyReviewProvider`, `taxSummaryProvider(null)`, `anomalyOpenCountProvider` (the Unusual spending tile) and `balanceHiddenProvider`; pull to refresh invalidates them. Realtime already refreshes them.
- No web API of its own. Each section's own feature directory talks to the server (see `docs/feature-map.md`).

## Rules and gotchas
- To ship a section: build its screen in its own `lib/features/<name>/`, add its route in `lib/router.dart`, then set `route:` on its entry here. Nothing else on this screen changes.
- The bar has three tabs (Overview, Transactions, Accounts). New sections go here, not into the tab bar.
- Tiles carry no corner arrow (Ledger rule: no arrows on labels); a full-row tile and the invite hero end in a quiet chevron. Tile figures are 24pt so they set in Bricolage.
- Built from `Slab`, `ProgressRing` and `HeroFigure` in `lib/shared/premium.dart` (see the direction in `docs/design-system.md`). Tiles and the hero stack to one column above 130% text; ring labels stop growing at 120%.
- A tile whose data is loading shows `Skeleton`s; on an error or with nothing yet it shows its plain subtitle, so the tool stays reachable.
- Hidden balances (`balanceHiddenProvider`) show dots and never count up.

## Tests
- `test/wide_screens_test.dart` (three tiles in a row on expanded, two on a phone).
- `test/plan_test.dart` (sums, hero and live tiles, over budget in words, hidden dots, invite and error fallbacks, skeletons, Soon rows do nothing, fits at 1x and 2x text in both themes, animations removed), `test/app_test.dart` (five tabs fit at 200% text, Plan opens, back returns Home).

## Gotchas: wide windows
- `_Tiles` puts three tiles in a row on an expanded window (two on a phone or medium window, one at big text); a tile left alone takes the full row.

## Last changed
Ticket 194 (Plan is a pushed page with a back button; Accounts goes to the Accounts tab; tiles lose the corner arrow, figures at 24pt);
Ticket 184 (three tiles to a row on an expanded window);
Ticket 154 (the bell is the shared `AlertsBell`); Ticket 69 (Unusual spending tile and route); Ticket 68 (Envelopes tile and route); Ticket 66 (Bank sync tile); Ticket 65 (Household row and route); Ticket 64 (Investments tile and route); Ticket 63 (Tax year tile and route); Ticket 56 (Forecast tile and route); Ticket 55 (Sinking funds tile and route); Ticket 57 (Weekly review tile and route); Ticket 54 (Net worth tile and route); Bug 120 (Spend limit tile and route); Ticket 50 (Subscriptions tile and route); Ticket 51 (Bills tile and route); Ticket 44 (Recurring gets its route); Ticket 42 (Loans tile and route); Ticket 46 (alerts bell); ticket 43 (Credit cards tile); ticket 87 (Plan tab redesign); ticket 36 (Plan tab).

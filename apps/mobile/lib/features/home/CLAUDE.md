# Home
Purpose: first tab, labelled Home (the title stays the greeting), calm since ADR 0037 wave 2.5: one hero (Left to spend today plus spent this week, or the week's spending with a "Plan your month" link), a "Needs you" list that is hidden when empty, the latest 5 transactions.

## Files
- home_screen.dart: the Home tab (`LargeTitleScaffold(showProfile: true)`: the avatar, opens Settings). Order: `UpdatedToast`, the stale banner and "Updated ..." line, `HomeHero` (skeleton in its shape while loading, `InlineMessage` with Retry on error), the swipeable accounts strip (`_AccountTiles`: an Accounts header with See all, then `AccountCard`s in a sideways list; a tap opens Transactions filtered to that account; hide balance masks them; a card-sized skeleton (`_AccountTilesSkeleton`, same height) while Home loads, absent with no accounts; same in the left column on a wide window), `NeedsYou` (only once Home has data), Latest transactions (up to 5 rows (`_latestShown`; `HomeData.latest` holds 8 for the widget, 3 only if that read failed), See all goes to the Transactions tab; empty state for a new user; skeleton rows; Retry on error). Nothing else: no spending card, Due this week, limit cards, capture status row, plan doors (Plan and Accounts own them). Adding is the round New entry button (`lib/shared/app_shell.dart`). The greeting uses `signedInUserProvider`. `homeStaleText` is the stale line.
- home_hero.dart: `HomeHero` on the `HeroCard`; `HomeHeroText.of(overview, hidden:)` holds the wording (pure, tested). With `overview.plan`: label "Left to spend today" and the day's figure with "₹X left this month" under it ("Past today's amount" once spent past it, "More than planned this month" when `overBy`, "Left to spend this month" with no per-day figure), then a hairline and "Spent this week". Without a plan: "Spent this week", the comparison with the same days last week (direction icon) and the "Plan your month" button (`context.go('/plan')`). Tap: the plan breakdown (`showPlanBreakdown`) with a plan, `showMonthSheet` without. The eye button toggles `balanceHiddenProvider` (also masks the widgets). Hidden blanks every figure.
- needs_you.dart: `NeedsYou` (a `ConsumerWidget`) and the pure parts `needsYouItems`, `captureIssue`, `isRecapDay`, `billsLine`. Rows (keys `need-<kind>`), in order: session (Sign in again, `/sign-in?again=1`), capture (after setup only: permission taken away, both channels off, or Android may pause it; one row, `/settings/bank-messages` or `/settings/battery`), review (`/review`), bills (`dueThisWeek(series, today, days: 3)`, `/plan/recurring`), setup ("Finish setup, N of 5", opens the sheet; gone when done or hidden), recap (first day of the person's week from `settingsProvider.weekStartsOn`, `/weekly-review`; no "seen" memory, so it shows all that day), update (Update available, `showUpdateSheet`). Setup, capture and update rows only where `platformCapabilitiesProvider` says so. When all five steps are done it sets `checklistDoneProvider` so the row never comes back.
- finish_setup_sheet.dart: `setupSteps` (pure) and `showFinishSetup` / `FinishSetupSheet`: the five capture steps with ticks, a step closes the sheet and pushes its page, Hide sets `checklistDoneProvider`.
- account_card.dart, account_card_art.dart: wallet-style card per account kind (`CardFace`), chip, contactless, network mark. Optional `tint` recolours the card (used by the account sheet preview only). A credit card's face and TalkBack label read `cardFigure` ("₹22,601.00 owed", never a minus). Colours come from `AppGradients.account` / `.network`: graphite, plum, emerald, terracotta, sage, gold, petrol; no blue metal (`test/home_redesign_test.dart` checks that and 4.5:1 for white text).
- spending_card.dart: `SpendingCard`, used by the month sheet and the style guide (no longer on Home): a `Slab` of the month's top categories with a stacked bar.
- month_sheet.dart: income, spent, net, categories and accounts for the month; opened by the hero when there is no plan.
- capture_log.dart: recent captures; a row animates in only when the server acks it. `SkippedSummary` shows skip counts.

## Talks to
- Providers: `homeProvider` (`lib/core/home.dart`), `spendTrendProvider` (`lib/core/spend_trend.dart`, no longer read by Home), `recurringProvider`, `settingsProvider` (week start), `captureCheckedProvider`, `homeStaleProvider`, `homeUpdatedProvider`, `balanceHiddenProvider`, `checklistDoneProvider`, `captureStatusProvider`, `outboxLogProvider`, `appUpdateProvider`, `updateBannerProvider`, `justUpdatedProvider`, `signedInUserProvider`.
- Trace API (via `homeFetcherProvider`, in parallel): `GET /api/overview` (today, week and month with daily bars, `previousSpent`, `usualDay`, `byCategory` by id, the latest 3 transactions, budget totals, `reviewCount`, `limits` daily and weekly), `GET /api/accounts` (balance and cards; archived ones are dropped), `GET /api/categories` (names for the spending rows), and `GET /api/transactions?limit=N` only while a widget wants more than 3 rows. Models: `lib/core/api/overview_api.dart` (`Overview`, `OverviewApi`).

## Rules and gotchas
- The stale banner says why by cause: offline (`connectivityProvider` says the last request could not reach the server) "You're offline. Showing numbers from …", otherwise "Couldn't refresh: something went wrong on our side. …" (`homeStaleText`). Every error line's button is Retry. The payments-to-review slab has no corner glow (it read as a brown smudge under the dark hero).
- The Finish setup row, the capture row and the update row appear only where `platformCapabilitiesProvider` says the phone has them (`lib/core/platform_capabilities.dart`); on iOS Home has none of them and the empty state says "Add a transaction to get started."
- The Hide balance toggle on Home (`balanceHiddenProvider`) reaches the home screen widgets at once through `WidgetSync` (only Hide balance masks them; the app lock does not).
- The overview carries only 3 latest rows (`homeRecentShown`). The Recent activity widget wants 8 (`homeLatestCount`, 20 while a large Spent widget is placed, `homeLatestWantedProvider`), so then the fetcher also reads `GET /api/transactions?limit=N`; the answer remembers its count as `HomeData.asked`.
- Recent activity rows pass the row's `Category` and the account names, so a transfer reads "HDFC to Wallet" (same as the Activity tab).
- Home shows the cached copy on the first frame and refreshes in the background; a failed refresh keeps the cache. No skeletons on a normal launch.
- The capture-log landing animation runs only on the transition to acked, never on first paint, never with animations disabled.
- Setup has a fifth step, Check capture (`/settings/check`). After setup is done or hidden, one capture row stays for a taken-away permission, capture switched off, or Android pausing the app (battery).
- Every error banner offers Retry; the stale banner says how old the saved numbers are and why (offline or the server).
- Hiding the balance also hides the card number and masks spending amounts.
- Skip counts are counts only; skipped text is never kept (`docs/architecture.md`).
- Realtime: transactions, accounts and captures refresh Home (and `recurringProvider`).
- The base currency (`baseCurrencyProvider`, `lib/core/currencies.dart`) is watched at the app root (`lib/app.dart`), not here: the first load of `GET /currencies` tells the app the user's base currency and every widget is asked to rebuild (state kept: an open sheet and its typed figure survive) when it changes, so a non-rupee account shows its own sign everywhere (`formatPaise`, `currencySymbol(baseCurrencyCode)`); the sign is remembered for the next launch's first frame. An older server has no such route and nothing changes.

## Tests
- `test/needs_you_test.dart` (the rows, their order, capture issue, recap day, bills wording, setup steps), `test/overview_test.dart` (`SpendTrend.fromOverview`, `HomeHeroText`, hero at 1x and 2x, hidden amounts), `test/home_data_test.dart` (the three requests, the extra list read, archived accounts, named spending, review count), `test/home_redesign_test.dart`, `test/spending_card_test.dart`, `test/account_card_test.dart`, `test/home_cache_test.dart`, `test/screens_test.dart`, `test/settings_features_test.dart`, `test/hardening_ui_test.dart`, `test/update_test.dart`.
- `test/recurring_test.dart` (the bills row on Home), `test/wide_screens_test.dart` (two columns on expanded, one on medium and phone).
- `docs/qa-matrix.md` rows 260, 298, 307, 308.

## Gotchas: top bar
- Home has the profile avatar (`showProfile: true`); only the three tab roots show the avatar.

## Gotchas: wide windows
- On an expanded window (840 and up) the screen builds two lists, `left` (hero, Needs you) and `right` (latest transactions), side by side in a column widened to `AppLayout.contentTwoColumn`; on every other width they are one column in the same order as before. The banners stay full width above.

## Last changed
ADR 0037 wave 2.5 (calm Home: one hero, Needs you, latest 5; `OverviewHero`, `SpendLimitCard`, `LeftToSpendCard`, `DueThisWeekCard`, spending and capture rows removed; widgets keep the same `homeProvider` data);
ADR 0036 (Left to spend card from the overview's `plan`, merged with the daily limit);
Card figures (the card face says "owed" or "in credit" through `cardFigure`, no minus sign);
States audit (stale banner by cause, Retry, no glow on the review slab);
Ticket 55 (the hero card follows the theme; bars in `heroBar` with the accent on today); The Trace overview (`GET /api/overview`; spend limit and streak removed); Ticket 196 (Graphite colours on the hero card);
Ticket 194 (Overview: ledger hero with day bars, review card, plan tiles, avatar; Add moved to the shell; `hero_balance.dart` removed);
Ticket 184 (two columns on an expanded window);
Ticket 173 (capture-only parts hidden where the phone has no capture, update or battery help);
PR for the Home spending card fix; PR for bug 120 (limit changes apply from today, edit only from Plan); PR for ticket 47 (pause and streaks on the spend limit); PR for ticket 103 (Home redesign, card palette); PR for ticket 91 (spend limit card and sheet redesign); PR for ticket 41 (daily spend limit card); PR #73 (battery warning, Try again, Check capture step); PR #28 (real-world account cards).

## Not on Home (Trace cannot feed it)
- The daily and weekly spend limit card, its screen and sheet, and the no-spend streak were removed: Trace has no spend-limit endpoint and the streak counted days against that limit. The Plan tiles for Goals and Lent and borrowed were removed from Home too (no endpoints).
- `HomeData.raw` is cached encrypted under `home.v3`; `home.v2` (the old API's shape) is ignored and replaced on the next refresh.

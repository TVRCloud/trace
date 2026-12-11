# Home (Overview tab)
Purpose: first tab, labelled Overview; the hero card (spent this week or month, day bars, came in, a usual day, balance), payments to review, account cards, plan doors, spending, capture log, setup checklist, update banner.

## Files
- home_screen.dart: the Overview tab (`LargeTitleScaffold(showProfile: true)`: the Alerts bell, then the profile avatar). Reconnect and turn-on cards, setup checklist, capture status row, update banner. Under the hero: `_ReviewCard` (a slab with a warm glow, "N payments to review", pushes `/review`; only when something waits), Accounts (See all goes to the Accounts tab with `context.go('/accounts')`), `_PlanTiles` (Budgets with this month's left or over figure from the overview, and All of Plan; two by two, one column at large text; each pushes its `/plan/...` page), then latest transactions, spending and capture. There is no Add button here any more: adding is the round New entry button beside the tabs (`lib/shared/app_shell.dart`). The greeting uses the signed-in name (`signedInUserProvider`). Mounts `UpdatedToast`.
- overview_hero.dart: `OverviewHero` on the `HeroCard`: Week / Month switch (`overviewMonthProvider`, remembered), the spent figure counting up (Bricolage hero cut), one caption line (the same days last week or last month, with a direction icon; the picked day while scrubbing), day bars (`_BarsPainter`: today, or the picked day, in the ember accent `hero`, other days the neutral `heroBar`, days to come a stub, grow in left to right; press and drag picks a day with a haptic tick), then Came in, A usual day and Balance split by hairlines (a column at 200% text). Hidden amounts blank every figure; the bars keep their shape. Tapping the page opens the month sheet.
- account_card.dart, account_card_art.dart: wallet-style card per account kind (`CardFace`), chip, contactless, network mark. Optional `tint` recolours the card (used by the account sheet preview only). A credit card's face and TalkBack label read `cardFigure` ("₹22,601.00 owed", never a minus). Colours come from `AppGradients.account` / `.network`: graphite, plum, emerald, terracotta, sage, gold, petrol; no blue metal (`test/home_redesign_test.dart` checks that and 4.5:1 for white text).
- spending_card.dart: `SpendingCard`, a `Slab` tinted by the top category: "Spent this month" caption, the figure counting up (`HeroFigure`), a rounded stacked bar (segments grow in), then the top categories as rows with the amount over its share (right-aligned on one edge; the amount column is capped at 150 so the name keeps the rest) and an "Everything else" row for what the bar's grey piece stands for.
- spend_limit_card.dart: `SpendLimitCard`, a `Slab` with a Today and a This week row (left or "over" in the expense colour, thin `GlowBar`, spent of limit); shown under the review card only when `overview.limits` has a limit; Hide balance masks every figure. `_WeeklyReviewRow` in `home_screen.dart` under the plan tiles pushes `/weekly-review`.
- left_to_spend_card.dart: `LeftToSpendCard` (ADR 0036), shown in place of the Spend limit card once `overview.plan` is there: left today ("₹610 left today" or "₹200 past today's ₹990") and this month, today's bar against the day's figure, "About ₹X a day for N days", the wants line with the split on, the basis when not rough, `RoughLine` from the server's `confidence.reasons`; over plan (the server's `overBy`) "₹2,300 more than planned", "This month. Next month starts in N days.", no per-day line, never red. Tap opens `showPlanBreakdown`. When the server says `usesDailyLimit` (and a daily limit is there) Overview shows the `SpendLimitCard` instead with `planLimitNote` ("Your daily limit is used here instead of your plan. ₹11,530 left to spend this month.", tap opens the breakdown), as on the web. A weekly limit keeps its own `SpendLimitCard`. Every figure comes from the server; the card only formats. Hide balance masks every figure.
- spend_limit_card.dart also takes `note` and `onNoteTap` (the plan's line while a daily limit wins).
- due_this_week_card.dart: `DueThisWeekCard`, a "Due this week" header with See all (`/plan/recurring`) over a group of compact `RecurringRow`s: up to 5 series due today, overdue or within 7 days (`dueThisWeek`), Add and Skip on the due ones, tap opens the edit sheet. `home_screen.dart` shows it under the Spend limit card only when `recurringProvider` has something to list; while loading, on an error or with nothing due it is absent. Hide balance masks the amounts.
- month_sheet.dart: income, spent, net, categories and accounts for the month.
- capture_log.dart: recent captures; a row animates in only when the server acks it. `SkippedSummary` shows skip counts.

## Talks to
- Providers: `homeProvider` (`lib/core/home.dart`), `spendTrendProvider` and `overviewMonthProvider` (`lib/core/spend_trend.dart`, built from the overview, no extra request), `captureCheckedProvider`, `homeStaleProvider`, `homeUpdatedProvider`, `balanceHiddenProvider`, `checklistDoneProvider`, `captureStatusProvider`, `outboxLogProvider`, `appUpdateProvider`, `updateBannerProvider`, `justUpdatedProvider`, `signedInUserProvider`.
- Trace API (via `homeFetcherProvider`, in parallel): `GET /api/overview` (today, week and month with daily bars, `previousSpent`, `usualDay`, `byCategory` by id, the latest 3 transactions, budget totals, `reviewCount`, `limits` daily and weekly), `GET /api/accounts` (balance and cards; archived ones are dropped), `GET /api/categories` (names for the spending rows), and `GET /api/transactions?limit=N` only while a widget wants more than 3 rows. Models: `lib/core/api/overview_api.dart` (`Overview`, `OverviewApi`).

## Rules and gotchas
- The stale banner says why by cause: offline (`connectivityProvider` says the last request could not reach the server) "You're offline. Showing numbers from …", otherwise "Couldn't refresh: something went wrong on our side. …" (`homeStaleText`). Every error line's button is Retry. The payments-to-review slab has no corner glow (it read as a brown smudge under the dark hero).
- The setup checklist, the Capture section, the Turn on capture card, the battery warning and the update banner appear only where `platformCapabilitiesProvider` says the phone has them (`lib/core/platform_capabilities.dart`); on iOS Home has none of them and the empty state says "Add a transaction to get started."
- The Hide balance toggle on Home (`balanceHiddenProvider`) reaches the home screen widgets at once through `WidgetSync` (only Hide balance masks them; the app lock does not).
- The overview carries only 3 latest rows (`homeRecentShown`). The Recent activity widget wants 8 (`homeLatestCount`, 20 while a large Spent widget is placed, `homeLatestWantedProvider`), so then the fetcher also reads `GET /api/transactions?limit=N`; the answer remembers its count as `HomeData.asked`.
- Recent activity rows pass the row's `Category` and the account names, so a transfer reads "HDFC to Wallet" (same as the Activity tab).
- Home shows the cached copy on the first frame and refreshes in the background; a failed refresh keeps the cache. No skeletons on a normal launch.
- The capture-log landing animation runs only on the transition to acked, never on first paint, never with animations disabled.
- The checklist has a fifth step, Check capture (`/settings/check`). After the checklist is hidden, a battery warning with a Fix button stays while capture is on and Android may pause the app.
- Every error banner offers Retry; the stale banner says how old the saved numbers are and why (offline or the server).
- Hiding the balance also hides the card number and masks spending amounts.
- Skip counts are counts only; skipped text is never kept (`docs/architecture.md`).
- Realtime: transactions, accounts and captures refresh Home (and `recurringProvider`) (`docs/realtime.md`).
- The base currency (`baseCurrencyProvider`, `lib/core/currencies.dart`) is watched at the app root (`lib/app.dart`), not here: the first load of `GET /currencies` tells the app the user's base currency and every widget is asked to rebuild (state kept: an open sheet and its typed figure survive) when it changes, so a non-rupee account shows its own sign everywhere (`formatPaise`, `currencySymbol(baseCurrencyCode)`); the sign is remembered for the next launch's first frame. An older server has no such route and nothing changes.
- Typed amounts are grouped by `groupTypedAmount` in `lib/core/money.dart` (lakhs in rupees, thousands on another base currency; `groupTyped` here is that function) and spoken with `baseCurrencyWord()` ("rupees" or the currency code).

## Tests
- `test/overview_test.dart` (`SpendTrend.fromOverview`, hero at 1x and 2x, switch, hidden amounts, no day figures), `test/home_data_test.dart` (the three requests, the extra list read, archived accounts, named spending, review count), `test/home_redesign_test.dart`, `test/spending_card_test.dart`, `test/account_card_test.dart`, `test/home_cache_test.dart`, `test/screens_test.dart`, `test/settings_features_test.dart`, `test/hardening_ui_test.dart`, `test/update_test.dart`.
- `test/recurring_test.dart` (the Due this week card and its show or hide on Overview), `test/wide_screens_test.dart` (two columns on expanded, one on medium and phone).
- `docs/qa-matrix.md` rows 260, 100, 37, 38, 55, 65, 67, 85, 90, 95.

## Gotchas: top bar
- Overview has the Alerts bell and the profile avatar (`showProfile: true`); only the three tab roots show the avatar.
- The trend is built from Home's overview (`SpendTrend.fromOverview`), so the bars and the figures never disagree and a new transaction moves both. The month's bars run to the last day of the month; days after today are stubs. While Home has not loaded the month figure comes from the summary and the week shows a dash.

## Gotchas: wide windows
- On an expanded window (840 and up) the screen builds two lists, `left` (hero, review card, setup, accounts, plan tiles) and `right` (latest transactions, spending, capture), side by side in a column widened to `AppLayout.contentTwoColumn`; on every other width they are one column in the same order as before. The banners stay full width above.

## Last changed
ADR 0036 (Left to spend card from the overview's `plan`, merged with the daily limit);
Card figures (the card face says "owed" or "in credit" through `cardFigure`, no minus sign);
States audit (stale banner by cause, Retry, no glow on the review slab);
Ticket 55 (the hero card follows the theme; bars in `heroBar` with the accent on today); The Trace overview (`GET /api/overview`; spend limit and streak removed); Ticket 196 (Graphite colours on the hero card);
Ticket 194 (Overview: ledger hero with day bars, review card, plan tiles, avatar; Add moved to the shell; `hero_balance.dart` removed);
Ticket 184 (two columns on an expanded window);
Ticket 173 (capture-only parts hidden where the phone has no capture, update or battery help);
Ticket 154 (opted out of the Alerts bell); PR for the Home spending card fix; PR for bug 120 (limit changes apply from today, edit only from Plan); PR for ticket 47 (pause and streaks on the spend limit); PR for ticket 103 (Home redesign, card palette); PR for ticket 91 (spend limit card and sheet redesign); PR for ticket 41 (daily spend limit card); PR #73 (battery warning, Try again, Check capture step); PR #28 (real-world account cards).

## Not on Home (Trace cannot feed it)
- The daily and weekly spend limit card, its screen and sheet, and the no-spend streak were removed: Trace has no spend-limit endpoint and the streak counted days against that limit. The Plan tiles for Goals and Lent and borrowed were removed from Home too (no endpoints).
- `HomeData.raw` is cached encrypted under `home.v3`; `home.v2` (the old API's shape) is ignored and replaced on the next refresh.

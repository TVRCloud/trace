# Weekly review
Purpose: one week looked back on, as a short story on the phone: what was spent and how that compares with the week before, the days, where the money went, how budgets and the daily limit held, and what waits in Review. The weekly nudge (an alert) is switched on here.

## Files
- weekly_review_screen.dart: `WeeklyReviewScreen` (Plan > Weekly review) on `DetailScaffold`. `WeekSwitcher` (previous and next week round the week's name; next rests while the next week has not started), then the story, which slides sideways along the direction of travel when the week changes: `WeekHero` (what was spent, counts up, with the change against the week before in words and an arrow, tinted green when less was spent and amber when more), `Highlights` (the server's one or two plain lines), `DayStrip` (seven bars through the shared `SpendChart`: press and slide to read a day, biggest day lit, no-spend days counted underneath), `WhereItWent` (the shared `CategoryBars`, the rest folded into Other), `TopMerchants`, `BiggestCard`, `BudgetsCard` (a sentence and the three closest to their limit), `LimitCard` (a ring of days inside the daily limit), `ReviewQueueRow` ("N to review", opens `/review`), `NudgeStrip` (on or off, opens the settings). A week with nothing in it shows "A quiet week"; skeleton, error and "update the server" states. The bell in the bar opens the same settings.
- weekly_settings_sheet.dart: `showWeeklySettingsSheet`, `WeeklySettingsSheet`: a switch and the weekday (Monday first; the server stores 0 for Sunday), with a sentence saying what will happen. Saves only what changed, with one Idempotency-Key per choice.
- Data: `lib/core/weekly_review.dart` (`weeklyReviewProvider` family keyed by any `yyyy-mm-dd` inside the week, null being the last completed week; `shiftWeek`, `canGoNext`, `weekTitle`, `dayPoints`, `peakDay`, `WeekChange`, `reviewDays`) and `lib/core/api/weekly_review_api.dart` (`WeeklyReview`, `WeekInfo`, `WeekTotals`, `WeeklySettings`, `WeeklyReviewApi`, ...).

## Talks to
- Web API: `GET /api/integrations/weekly-review?week=yyyy-mm-dd` (without `week` the last completed Monday to Sunday week in the person's time zone), `GET` and `PATCH .../weekly-review/settings` `{enabled, day}` (`src/lib/weekly-review.ts`, `src/lib/weekly-review-settings.ts`). A week that has not started is a 400 (`FUTURE_WEEK`), so the arrows never ask for one.
- Route: `/plan/weekly-review`, a child of the Plan branch on the root navigator; the Plan entry and its live tile (last week's spend and which way it moved) are in `lib/features/plan/plan_screen.dart`. A weekly alert in `lib/features/notifications/` has an "Open the weekly review" button.
- Realtime: a `transactions` event reloads an open review (`realtime_dispatcher.dart`).
- Reuses `SpendChart` and `CategoryBars` from `lib/features/analytics/`.

## Rules and gotchas
- Amounts are paise. The phone never works the week out itself, it only moves the server's `startDate` by whole weeks.
- A confirmed refund already comes off `spent` on the server.
- `budgets` is month to date as of `asOf`, so it can include spending after the week; the card says "as of" that day. `unreviewed` is the queue size now, not then.
- A week in progress (`isComplete` false) judges finished days only, and days still to come draw as nothing.
- The nudge is off until the person turns it on. On Vercel it needs an external scheduler for `/api/cron/weekly-review`; the app only shows the setting.
- A plain 404 (no `NOT_FOUND` envelope) is an older server: say "Update the server", never crash (`isOldServer`).
- `Slab` does not stretch its content: the hero wraps its column in a full-width `SizedBox`. The weekday pills are `Center(widthFactor: 1)` inside the `AnimatedContainer`, because a container with an alignment grows to fill a `Wrap` row.
- Hidden balances (`balanceHiddenProvider`) show dots and never count up.

## Tests
- `test/weekly_review_test.dart` (models, week helpers, API calls and keys, realtime, the story at 1x and 2x text in both themes, hidden dots, quiet and in-progress weeks, week switching, loading, error, old server, animations removed, "to review" navigation, the settings sheet, the Plan tile, the weekly alert kind), `test/notifications_test.dart` (the weekly alert's button), `test/plan_test.dart`.
- `docs/qa-matrix.md` row 117.

## Last changed
Ticket 194 (the Review row pushes `/review` over the tabs; Review is no longer a tab);
Ticket 57 (Weekly review).

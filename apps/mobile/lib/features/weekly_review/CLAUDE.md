# Weekly review
Purpose: a pushed page (`/weekly-review`, from the Weekly recap tile on the Plan tab; titled Weekly recap, path unchanged): how a week went, with arrows to move a week back or forward (never past the current week).

## Files
- weekly_review_screen.dart: `WeeklyReviewScreen({initialWeek})` (the router passes `?week=` when valid, from a recap notification; null is the running week) (`DetailScaffold`): week range bar, a hero slab (spent, the change against the week before in words, "so far" while the week runs, came in), Top categories with share bars, Biggest payments, Days over your daily limit (only when the server sends `daysOverLimit`), Budgets close to the limit (only when there are some). Helpers `weekRangeLabel`, `shiftWeek`, `weekChangeText`.
- The Weekly limit row (`spendLimitRow`, key `weeklyLimit`) sits under the week's content once `settingsProvider` has loaded: the only place to set the weekly limit (moved from Settings in wave 2.5); saving refreshes the recap and Home.

- ADR 0036: with the split on (`WeeklyReview.split`), one line under the hero from `weeklySplitText` ("This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%)."), masked by Hide balance.

## Talks to
- `weeklyReviewProvider(week)` (`lib/core/weekly_review.dart`, `GET /api/insights/weekly`), `categoriesProvider` (names and `categoryStyleOf`), `balanceHiddenProvider`.

## Rules and gotchas
- The week is an `AsyncView` (stale line on a failed refresh, `ErrorState` by cause with Retry when nothing loaded). The arrows work in every state: while a week loads or fails they step from the day asked for (today for this week, `_step`), and forward never passes the current week. A past week with nothing in it offers **Go to the week before**.
- States: skeleton while loading, an error with Retry, an empty-week card. Pull to refresh reloads.
- Hide balance masks every amount. A payment with no payee shows its category name; a null category reads "No category".
- Next week is disabled while the shown week is running.

## Tests
- `test/weekly_review_test.dart`.

## Last changed
ADR 0036 (the split line);
States audit (`AsyncView`; arrows usable on error; Go to the week before on an empty past week).

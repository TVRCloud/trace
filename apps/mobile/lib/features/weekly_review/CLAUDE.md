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
- No layout shift while loading: the Weekly limit section is a `ReservedSlot` (key `weeklyLimitSlot`) holding a `GroupedSection` with a `SkeletonListRow` from the first frame, so `settingsProvider` arriving later pushes nothing; the week arrows use `AsyncView(keepPrevious: true)` (the old week dimmed). The week bar has key `weekBar`.

## Tests
- `test/weekly_review_test.dart`.
- `test/no_shift_lists_test.dart` (the slot holds still when settings arrive late; a week change keeps the page).

## Last changed
Spacing group 1 (S4): hero pads 24/24/24/16 (was 20 all round).
Whole-rupee rule (`wholeOrSmall`): the spent figure, categories and budget rows read whole rupees in text and in TalkBack (`spokenWhole`); a budget's left or over is the shown limit minus the shown spent (`shownLeft`), under ₹0.50 it keeps its paise.
Design audit T4/T8: every figure is whole rupees; "days went over" is a `MoneySize.medium` ink numeral (none at 0) beside body text; the category share sits on the label line after the amount.
Design audit K2: hero card is solid (no corner wash).
Design audit C1: a budget's "left" text uses `amberText` (amber was 3.99:1 on white);
ADR 0036 (the split line);
States audit (`AsyncView`; arrows usable on error; Go to the week before on an empty past week).
- Type: the headline figure is `MoneySize.display`, the days-left figure `MoneySize.large`.

HIG audit wave 2 (H2, H12, H25): "less/more than the week before" is ink with a trend arrow (green is money in, red a limit passed); the section reads "Daily limit" over "2 days over it" (no repeated sentence); category rows and Biggest payments use `CategoryTile` (same tile as every list); Lucide icons replace Material `Icons.*`.

HIG audit wave 3 (H8, H12, H19, P7, W1): "Received" (was Came in), week range "2 Nov – 8 Nov" (was "2 Nov to 8 Nov"), payment dates use `shortDay` (no weekday), empty week "No spending or money received in this week."

HIG audit wave 3 follow-up: payment rows keep the weekday ("Mon 3 Nov"); the range uses the settings-zone today.
Spacing re-audit (R27): the Weekly limit row has no group label (the row names itself) and sits 32 under the recap.

# Goals
Purpose: savings goals with progress: list, add a goal, add money, edit, delete. Opened from Plan > Goals.

## Files
- goals_screen.dart: `GoalsScreen` (`DetailScaffold`; hero, open goals, then a Reached group; empty, error and "update the server" states; pull to refresh), `GoalCard` (a `Slab` with the goal ring, amounts, due date, menu; stacks under the ring past 130% text), the confetti, haptic and toast when a goal is reached.
- goal_hero.dart: `GoalHero` (total saved counting up over a still field of colour, one overall bar), `GoalRing` (emoji in a `ProgressRing`, gold when reached), `GoalsEmpty`, `GoalsSkeleton`.
- goal_sheets.dart: `GoalFormSheet` (create and edit: ring with the emoji, name, big target figure, 5 x 2 emoji picker, target date), `ContributeSheet` (add money on the in-app keypad with a ring that fills as you type), `showGoalForm`, `showContributeSheet`, `amountInput` (digits, one dot, two decimals). Both end in a pinned `ProgressButton`: spinner, then a check ("Goal added", "Saved", "Added") for about 0.4 s before the sheet closes.

## Talks to
- Providers: `goalsProvider`, `goalsApiProvider` (`lib/core/goals.dart`); the client is `GoalsApi` in `lib/core/api/goals_api.dart` on top of `ReviewApi.call`.
- Web API: GET and POST `/api/integrations/goals`, PATCH and DELETE `/api/integrations/goals/{id}` (web `src/lib/goal-service.ts`).
- Realtime: the `goals` resource refreshes the list if it was opened (`lib/core/realtime/realtime_dispatcher.dart`).
- Route: `/plan/goals`, pushed on the root navigator from the Plan tab.

## Rules and gotchas
- Amounts are paise. A goal is reached when saved >= target: the server flags `isCompleted` in a second write, so the answer to the write that completes it can still say false (`SavingsGoal.reached`).
- Add money reads the saved amount and sends the new total; two phones adding at once can overwrite each other (the API has no increment).
- The server cannot clear a target date, so the form can change it but not remove it.
- Every write sends an idempotency key; the sheets keep one key per distinct save so a retry applies once.
- A 404 means the server has no goals routes: show "update the server", never crash.
- Reached: a haptic, a toast and one `ConfettiBurst` on that card (skipped under "remove animations"); the ring turns gold and the goal moves under "Reached". Any add of money also gives a light haptic.
- The hero backdrop is still on purpose: `AuroraBackdrop` loops forever and stops `pumpAndSettle` in tests.
- Hide balance applies here too (`balanceHiddenProvider`): amounts show as dots and the spoken label says "amount hidden".
- The emoji inside the ring ignores the text size (a drawing in a fixed ring).
- The contribute sheet has no text field: the amount is a string edited by `applyKeypad` and shown with Indian grouping. Tests type it with the `keypad-<digit>` keys.
- A failed save shakes the message and plays the warning haptic; the form stays open and a retry reuses the same key.
- Round-up goals exist on the web and are not shown or changed here.

## Tests
- `test/goals_test.dart` (list, hero total and ordering, hidden balances, loading shape, create, retry with the same key, add money and reaching the target, animations off, edit, delete, errors, realtime refresh, 1x and 2x text in both themes), `test/api_client_test.dart` (goals api group), `test/app_test.dart` (Plan opens Goals).
- `docs/qa-matrix.md` rows 87 and 90.

## Last changed
PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); PR for ticket 92 (sheets redesign); ticket 40 (Goals); redesign for ticket 90.

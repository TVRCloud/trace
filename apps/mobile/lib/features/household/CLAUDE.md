# Household
Purpose: share chosen accounts (and optionally budgets) with a partner or family, and see what others share with you.

## Files
- household_screen.dart: `HouseholdScreen` (Settings > Household and Plan > Household, route `/plan/household`) on `DetailScaffold`: Invites for you (tap to join), Shared with you (tap to open), You share (a row per invite or member with a Waiting or Active pill; tap for Change access, New invite code, Stop sharing or Cancel invite with a confirm). `HouseholdEmpty`, skeleton, error and "Update the server" states.
- invite_sheet.dart: `showInviteSheet` / `InviteSheet`: invite by email (or change access when given a share): account picker, role (Viewer or Editor with plain words), the budgets switch with its warning, one idempotency key per action.
- code_sheet.dart: `showCodeSheet` / `CodeSheet`: the one-time code, copy, "give this code to them yourself, it is not emailed", and a new code. With no code (a replayed answer) it says to make a new one.
- accept_sheet.dart: `showAcceptSheet` / `AcceptSheet`: type the code to join, or decline (no code).
- shared_household_screen.dart: `SharedHouseholdScreen` (route `/plan/household/:ownerId`): `SharedHero` (shared balance, this month in and out, role pill), accounts, `SharedBudgets` (when included), `SharedTxnRow` list with who added, Show more, an add button for editors, Leave.
- add_shared_sheet.dart: `showAddSharedSheet`: an editor adds income or an expense to one shared account.
- household_look.dart: role words, the budgets warning and code note, `sharedMoney` (owner's currency, masked when hidden), email and code cleaning.
- Data: `lib/core/household.dart` (`householdProvider`, `shareCodeProvider`, `sharedAccountsProvider`, `sharedSummaryProvider`, `sharedBudgetsProvider`, `sharedLedgerProvider`, `householdMessage`) and `lib/core/api/household_api.dart`.

## Talks to
- Web API under `/api/integrations/`: `GET`/`POST shares`, `PATCH`/`DELETE shares/{id}`, `POST shares/{id}/code`, `/accept`, `/decline`, `GET shared/{ownerId}/accounts|transactions|budgets|summary`, `POST shared/{ownerId}/transactions` (web PR 143).
- Routes: `/plan/household` and `/plan/household/:ownerId` under the Plan branch on the root navigator; entries in Plan and Settings.

## Rules and gotchas
- The server shows the invite code once, in the first answer to creating a share (or a new code). The invite sheet (or the screen, for a new code) puts it in `shareCodeProvider` (memory only) only while still mounted, so a dismissed sheet never leaves a live code behind; the code sheet shows it and clears it, and takes the copied text off the clipboard if still there, when it closes; Disconnect clears it too. It is never written to prefs, files or logs (`ShareCode.toString` leaves it out).
- A retry of `POST shares` with the same key replays the share without a code. The invite sheet reuses its key until the form changes; if the answer has no code, the code sheet says so and offers a new code.
- 404 `NOT_FOUND` is the same for everything the caller may not see: one neutral line, "This invite or share is not available.", no attempt to tell the cases apart. A plain 404 without the envelope is an older server: "Update the server" (`isOldServer`).
- 403 is only an active viewer writing; 409 has `reason` `ALREADY_SHARED` or `LIMIT_REACHED`; 429 is ten wrong codes in ten minutes (the message says how long). All words in `householdMessage`.
- Shared amounts are minor units in the owner's currency (`currency` on the accounts answer), formatted with `formatMinor`, not the phone's base. Hide balance masks them everywhere here.
- The server has no realtime for shared data: it loads when a screen opens and on pull-down only.
- Budget totals include the owner's spending across all accounts, not only shared ones: the invite sheet and the shared budgets section say so. The budgets route is only asked for when the share includes budgets.
- An account with no stored balance comes without one: it counts as zero.
- Rows have no note. The unshared side of a transfer is null and shows as "Transfer" only.
- Editors can add income or an expense only (no edit, delete, tags, splits, transfers or foreign currency).
- The owner is not a member of their own share: `shared/...` routes answer them 404.
- The answers are parsed exactly as the server sends them (`docs/api-contracts.md`, Household sharing in the web repo): a field the app needs that is missing is a `BAD_RESPONSE`, never a guess. Owned shares have `member {email, name}` and `accountIds`; received ones `owner {id, name}`, `accountCount` and `accountIds` (empty until active). The ledger is `{currency, data, total, skip, limit}` with account ids (names come from the shared accounts list) and `addedBy {id, name}`; the summary is a top-level `balance` and `month {year, month, income, expense}`; the budgets are `{currency, month, year, budgets}`. Accept and decline answers are not read (a replayed accept carries only the id): the list reloads.
- An owned invite can be `expired` (7 days): it shows "Expired" and can still be given a new code. A reload keeps the old figures on screen (skeleton only on the first load); `more()` asks from the server's `total` and drops its page if a refresh landed meanwhile.
- A 429 on accept with `reason: RATE_LIMITED` (ten wrong codes) locks Join and the code field for `retryAfterSeconds` with a countdown (counted by ticks, not the clock); a generic 429 without that reason only says "Too many tries" with the wait and locks nothing. A 404 on join is the one neutral line.
- Writes that can be retried (stop sharing, leave) keep one idempotency key until the server gives a definite answer (no answer, a 5xx or a conflict while the first try runs keep it; `ActionKeys`, held by `actionKeysProvider` for the account so a retry after reopening the screen still reuses it; wiped on Disconnect): a retried stop that already went through is answered as done. A new code always uses a fresh key: the server leaves the code out of a replayed answer and the old code may already be dead, so a repeat would show nothing.
- A budget row of a share has no alert threshold from the server: the app uses the limit itself for "near".
- While a save is in flight the invite, add and code sheets cannot be dismissed, neither by back nor by dragging down (`guardDiscard: true` turns the drag off; the old code is already dead during a renew). The code sheet keeps the window out of screenshots with `secureWindowProvider`.
- All providers are auto-disposed (except the code holder) and are dropped by `resetAccountData`.

## Tests
- `test/household_test.dart` (models, error words, API routes and keys, providers, code kept in memory and never in prefs, replay without a code, screens, sheets, editor add, hidden balances, 404 and old server, Disconnect wipe, layouts at 1x and 2x in light and dark).
- `docs/qa-matrix.md` rows 180 to 189.

## Last changed
Ticket 194 (a shared budget row's state word wraps at large text instead of overflowing);
Ticket 154 (no Alerts bell: it is opened from Settings); Ticket 65 (household sharing).

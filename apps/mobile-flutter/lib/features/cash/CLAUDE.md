# Cash
Purpose: the cash account: what is in hand against a low-cash line, the last 30 days (withdrawn from banks, spent in cash, ATM trips), recent ATM withdrawals, and setting the account up. Opened from Plan > Cash and from "Cash details" on a cash card in Accounts.

## Files
- cash_screen.dart: `CashScreen` (`DetailScaffold`; hero, the month, the withdrawals; empty, error and "update the server" states; pull to refresh; a settings button once an account exists), `CashHero` (balance as a counting figure over a `GlowBar` with the low-cash line ticked at the half way mark; amber glow and "Running low" at or under the line; a plain sentence and a Change action), `CashMonth` (withdrawn, spent in cash, trips; stacks past 130% text), `WithdrawalList` (one `Slab`, neither green nor red: money changed pockets), `CashNoWithdrawals`, `CashEmpty` (an empty ring and one Set up cash button), `CashSkeleton`.
- cash_sheets.dart: `showCashSetup` and `showCashSettings` over `CashFormSheet` (set up: name and the cash in hand now; settings: name and the low-cash line, with Use the default line). Pinned `ProgressButton`, one idempotency key per distinct save.

## Talks to
- Providers: `cashProvider`, `cashApiProvider` (`lib/core/cash.dart`); the client is `CashApi` in `lib/core/api/cash_api.dart` on top of `ReviewApi.call`. Bank names in the withdrawal rows come from `accountsProvider`. Creating the account refreshes accounts and Home.
- Web API: GET and POST `/api/integrations/cash` (web `src/lib/cash-service.ts`). ATM withdrawal messages become unreviewed transfers into the cash account on the server (`src/lib/capture/ingest.ts`).
- Realtime: `transactions` and `accounts` refresh it if it was opened (`lib/core/realtime/realtime_dispatcher.dart`).
- Route: `/plan/cash`, pushed on the root navigator. Plan has a Cash tile with the balance; `lib/features/accounts/wallet.dart` has a Cash details action on a cash card.

## Rules and gotchas
- Amounts are paise. `account` is null until a cash account exists: the screen then shows `CashEmpty`. With no cash account an ATM message stays an expense, so the empty state says what setting it up does.
- POST creates the account on the first call (201, `openingBalance` counts only then) and only changes the name and the low-cash line afterwards (200). `lowBalanceAt: null` puts the default (500 rupees) back; leave the key out to change nothing (`CashApi.save(useDefaultLine: true)` sends the null).
- The low-cash line sits at the half way mark of the bar: a balance at the line reads half full, double the line full (`CashSummary.level`).
- The warning buzz plays only when the balance drops under the line while the screen is open, never on arriving at a low balance.
- Edit or delete an ATM transfer through the ledger (the transfers feature), not here.
- Every write sends an idempotency key; a 404 that is not `NOT_FOUND` means the server has no cash route: show "update the server" (`isOldServer`).
- Hide balance applies here (`balanceHiddenProvider`): dots, no count-up, "amount hidden" spoken.
- No looping animation on this screen (it would stop `pumpAndSettle`).

## Tests
- `test/cash_test.dart` (model and level, API requests and keys, provider, screen states, low warning and haptic, set-up and settings sheets, retry with the same key, realtime refresh, hidden balances, 1x and 2x text in both themes, Plan tile).
- `docs/qa-matrix.md` row 109.

## Last changed
Ticket 53 (Cash account and ATM withdrawals).

# Credit cards
Purpose: credit card dues and rewards. A list of cards with what is due, when, and how much of each limit is used; a card detail with the statement for every closed billing cycle and what the card earns. Dues are read only; the rewards rule (cashback or points) is set up and removed from the app. Opened from Plan > Credit cards.

## Files
- credit_cards_screen.dart: `CreditCardsScreen` (`DetailScaffold`; most urgent card first; empty, error and "update the server" states; pull to refresh), `CardsHero` (what is due across all cards, counting up, a ring of every limit in use), `CardTile` (a `Slab` per card: drawn mini card, what is owed, a due pill, a glow bar for the limit used), `MiniCard`, `CardsSkeleton`.
- card_detail_screen.dart: `CardDetailScreen` (the card art with the limit ring and what is available, a "To pay now" slab with the due pill and the minimum, not billed yet and the limit, the open cycle, then the statements), `StatementRow` (month, state pill, what is left, a bar when partly paid).
- rewards_section.dart: `RewardsSection` on the card detail (an invitation when there is no rule; with a rule the cycle's estimate counting up, a cap bar with a "Cap reached" pill, the by-category breakdown, `CycleBars` for the last cycles that you press and slide along with a tick, the rule in one line and Edit rewards; "Update the server" and retry states).
- rewards_sheet.dart: `showRewardsSheet` and `RewardsSheet` (cashback or points switch, a big rate with a live "Spend ₹10,000, earn ..." line, extra rates per category, an optional cap, the value of a point; saves with PUT and one idempotency key per form; Remove rewards with Undo).
- reward_labels.dart: pure helpers: `trimRate`, `rateWords`, `ruleSummary`, `pointsLabel`, `earnedWords`, `capWords`, `parseRate`, `parsePoints`, `exampleEarned`, `barFractions`.
- due_labels.dart: pure helpers: `dueWords`, `dueLine`, `utilTone` (under 30% green, under 70% amber, above red, as on the web), `dueTone`, `shortDay`, `shortMonth`.

## Talks to
- Providers: `creditSummaryProvider`, `cardStatementsProvider(accountId)`, `creditCardsApiProvider` (`lib/core/credit_cards.dart`); the client is `CreditCardsApi` in `lib/core/api/credit_cards_api.dart` on top of `ReviewApi.getJson`.
- Web API: GET `/api/integrations/credit-cards/summary` and GET `/api/integrations/credit-cards/{accountId}/statements` (web `src/lib/credit-card-service.ts`, shared with the browser routes); GET `/api/integrations/credit-cards/rewards` and GET, PUT, DELETE `/api/integrations/credit-cards/{accountId}/rewards` (rewards, `RewardsApi` in `lib/core/api/rewards_api.dart`, providers in `lib/core/rewards.dart`).
- Realtime: `transactions`, `accounts` and `statements` refresh the summary and statements if the cards screen was opened (`lib/core/realtime/realtime_dispatcher.dart`).
- Plan tile: `lib/features/plan/plan_screen.dart` shows what is due on cards.
- Routes: `/plan/credit-cards` and `/plan/credit-cards/:id`, pushed on the root navigator.

## Rules and gotchas
- Saving, removing or undoing a rewards rule, and pull to refresh on the cards list, also invalidate `rewardsOverviewProvider` (the list reads it for its badge and total). Removing a rule holds one key in sheet state (a retry after a lost answer is not a 404), and Undo of a removal keeps its own key. Errors use `ApiException.plainMessage`.
- Dues are read only. Only the rewards rule is written (PUT and DELETE, always with an Idempotency-Key; a retry of the same form reuses its key, a changed form gets a new one).
- The estimate is the server's: rounding, caps and refunds are its job, the app never redoes the maths. Units: cashback rates are a percent of spend (0 to 100), points rates are points per ₹100 (0 to 1000), up to two decimals; the cap is paise for cashback and points for points, per billing cycle; a point is worth ₹0.25 when the card has no value set.
- `reason` is `no_rule` (invite to set up) or `billing_cycle_not_set` (keep the rule, say to set a billing day on the web); there is no estimate then.
- The cards list asks for the rewards overview as a hint only: if the server cannot answer, the list shows nothing extra.
- A 404 on rewards from an older server shows "Update the server to see what this card earns" in the section only; the rest of the detail still loads.
- Amounts are paise. The tile figures use whole rupees; the detail uses exact paise.
- Asking for a card's statements makes the server create the record of any closed cycle that lacks one (it writes on a read), so only the detail asks, never the list.
- A card with no billing or due day (`status: unconfigured`) has no dues: say so and point to the web, never show a made-up 0.
- Statement state is worked out from what is left (`remainingDue`), not only the stored status: nothing left means paid.
- The minimum shown on the detail is the next unpaid statement's.
- A 404 without the API's own `NOT_FOUND` is an old server: show "update the server", never crash (`isOldServer`).
- Hide balance applies (`balanceHiddenProvider`): amounts show as dots and the spoken labels say "amount hidden".
- Amber is for icons and fills only; text that carries a state uses the pills, which keep 4.5:1 contrast.

## Tests
- `test/rewards_test.dart` (rewards parsing, requests and idempotency, labels and maths, the section and its states, the setup sheet, the list row, realtime), `test/helpers/rewards_fixtures.dart`; `test/credit_cards_test.dart` (parsing, requests, labels, list states, ordering, hidden balances, empty, old server, failure, skeleton, detail with statements, unconfigured card, no statements, missing card, 1x and 2x text in both themes, animations off, realtime refresh), `test/plan_test.dart` (the Credit cards tile).
- `docs/qa-matrix.md` rows 101 and 114.

## Last changed
Ticket 194 (the Accounts link opens the Accounts tab with `context.go('/accounts')`; `/plan/accounts` is gone);
PR for ticket 61 (the sign in reward labels and examples follows the base currency); Ticket 58 (card rewards and cashback); ticket 43 (Credit cards and statements).

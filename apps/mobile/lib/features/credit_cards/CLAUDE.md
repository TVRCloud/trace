# Credit cards
Purpose: credit card dues and limits. A list of cards with what is owed, when the due day falls and how much of each limit is used; a card detail with the same and the billing and due days. Everything is worked out from the card accounts (ADR 0024: card details are part of an account). Opened from the Credit cards row in Accounts (Cards).

## Files
- credit_cards_screen.dart: `CreditCardsScreen` (`DetailScaffold`; the card with something owed and the soonest due day first; empty, error and loading states; pull to refresh), `CardsHero` (what is owed across all cards, counting up, a ring of every limit in use), `CardTile` (a `Slab` per card: drawn mini card, what is owed, a due pill, a glow bar for the limit used), `MiniCard`, `CardsSkeleton` (the real `CardsHero` and two real `CardTile`s laid out invisibly from `sampleCardSummary`, bars drawn over them; `SkeletonPill`).
- card_detail_screen.dart: `CardDetailScreen` (the card art with the limit ring and what is available, an "Owed now" slab with the due pill, the limit, bill day and due day, and Edit card which opens the account sheet).
- due_labels.dart: pure helpers: `ordinalDay`, `dueWords`, `dueLine`, `utilTone` (under 30% green, under 70% amber, above red), `dueTone`.

## Shared limits (ADR 0028)
- Cards with the same `creditLineId` share one limit. Owed follows the line (amendment 2026-12-14): on a shared limit `CardSummary.balance` and `owed` are the line's (every live card's balance added; the cards screen and Home use live cards only, the Accounts rows add archived cards to the line figure, the web's mixed rule; `lineBalances`, `CreditLines` in `lib/core/credit_lines.dart`, mirror of `@trace/shared`), `ownBalance` is the card's own, `lineOwed`/`utilization`/`available` use the line; `sharedWith` names the other live cards. A card is due only when its line owes. `CreditSummary` counts each line once (`totalOwed`, `totalLimit`, `totalAvailable`, `used`). The tile and the detail say "across N cards" and "Shares its limit and what is owed with ..."; the detail's main figure is the line's, with "This card: ₹X owed/in credit" under it. A card saved with no card details is its own line keyed by its account id with no limit (`CardSummary.lineId`), and says "Add the limit on the account to see how much is used.", and show "Shared bill day" for a card on one bill.

## Talks to
- `creditSummaryProvider` (`lib/core/credit_cards.dart`): the live `credit_card` accounts from `managedAccountsProvider`, as `CardSummary` and `CreditSummary`. No API of its own; Trace has no statements or rewards endpoints.
- Realtime: `transactions` and `accounts` refresh the summary if the cards screen was opened (`lib/core/realtime/realtime_dispatcher.dart`).
- Door: the Credit cards row in `lib/features/accounts/accounts_screen.dart` (owed total). Plan has no cards tile.
- Routes: `/accounts/cards` and `/accounts/cards/:id`, pushed on the root navigator over the Accounts tab; the old `/plan/credit-cards` and `/plan/credit-cards/:id` redirect (`lib/router.dart`).

## Rules and gotchas
- Both screens are `AsyncView`s over `creditSummaryProvider`: invalidating the accounts (an edit anywhere) keeps the cards on screen instead of flashing `CardsSkeleton`. Card detail: a card that is gone is "Card not found" with **Back to cards** (pops, or goes to `/accounts/cards` when opened by a link).
- Owed is the (line) balance below zero (`CardSummary.owed`); a line in credit owes nothing. Utilisation is owed over the limit and can pass 100%.
- The due date is the next time the due day of the month falls (today counts; a day past the month's end lands on its last day). Trace keeps no statements, so there is no "statement due", minimum payment, overdue state or closed-cycle history: do not invent them.
- A card with no due day says "Due day not set" in the list and the detail offers a tappable "Add a due day"; one with no limit shows no bar.
- Rewards (cashback and points rules) are not part of Trace and were removed.
- Hide balance applies (`balanceHiddenProvider`): amounts show as dots and the spoken labels say "amount hidden".
- Amber is for icons and fills only; text that carries a state uses the pills, which keep 4.5:1 contrast.

- Every card figure goes through `cardFigure` (`lib/core/money_display.dart`): a plain amount with "owed" or "in credit", "₹0" when settled, never a minus. The tile uses whole rupees, the detail paise. Percent labels come from `lib/core/percent.dart` (`usedLabel`: "<1%" for a little, rounded down under the limit and up over it, never clamped: 112% over the limit reads 112%); only rings and bars clamp (`barFill`, `CreditSummary.used`).

## Tests
- `test/no_shift_money_test.dart` (the cards list and the card detail: the slab and the Edit button land where the skeleton had them, at 1x and 2x text).
- `test/credit_lines_test.dart` (netting cases mirroring `packages/shared/src/accounts.test.ts`, cards with no details), `test/credit_cards_test.dart` (the figures and due dates, the provider, list states, hidden balances, empty, detail, no due day, missing card, 1x and 2x text in both themes), `test/plan_test.dart` (the Credit cards tile).
- `docs/qa-matrix.md` rows 101 and 114.

## Last changed
Apple audit wave 2 (2026-12-18): H3 utilisation said in words next to the percentage ("36% of ₹1,50,000 used · worth a look · ₹96,000 available", a warning glyph at "high"; `utilWords`, `utilHigh` in `due_labels.dart`, the TalkBack label too); H1 the owed rings are ink (`ringTone`: amber only with a payment due within five days), never the ember accent; P6 a card with no due day shows "Add a due day" and no limit "Add a limit" as tappable buttons on the detail, the list tile says "No limit yet. Open the card to add one."
Spacing group 1 (S4, S7): Cards hero and the card detail dues card pad 24/24/24/16 (the `HeroCard` rule); hero to first card 12 (`AppSpace.m`), skeleton too.
Whole-rupee rule (`wholeOrSmall`): a card owed or in credit under ₹0.50 is never settled (settled only at a raw 0), so the heading, the figure and the due pill agree; list and detail figures use `formatWhole`.
Design audit T4: the detail's figure, "This card", limit and available are whole rupees (`cardBalance`, `formatWhole`).
Owed follows the line, cards without details are their own line (2026-12-15);
Card figures and percent labels (`cardFigure`, "<1%", over-limit labels not clamped; the detail says "In credit" for a card paid beyond its bill);
States audit (`AsyncView` on the list and the detail: no skeleton flash when the accounts reload; Back to cards on a missing card);
Trace conversion: dues and limits from the card accounts; statements and rewards removed.
- Type: the detail figure and the cards total are `MoneySize.display`, card row figures `MoneySize.large`, row amounts `MoneySize.row`; the used-limit ring label is `labelLarge` (600, tabular).

# 0028. Credit lines: cards that share one limit

- Status: Accepted
- Date: 2026-12-01

## Context

A credit card's limit belongs to the bank's credit line, not to one card. A Mastercard and its RuPay variant from the same bank often draw on one limit; other cards from the same bank have a limit of their own. Trace kept a limit on every card, so two linked cards each showed the full limit: use looked low and "Credit available" counted the same limit twice (a 30,000 limit used for 20,000 showed 40,000 available). Issue #34.

What the research found (sources in the issue):
- HDFC's terms say a RuPay variant held with a Visa or Mastercard shares the common limit and comes on a single statement. IDFC FIRST's digital RuPay card has the same limit as the primary card. SBI's Combined Credit Limit is opt-in, with a shared cash limit and optional per-card spend caps.
- A second card from one bank may or may not share its limit; it depends on the bank, the card and the customer.
- Bills differ: some banks send one statement for the whole line, others one per card.
- The cash limit is part of the total, not extra.
- Family and add-on cards were left out on purpose (owner decision).

## Decision

Separate the card (an instrument: last 4 digits, network) from the credit line (the bank's limit).

- A new table `credit_lines` holds the limit and, for cards on one statement, the bill and due day. Every credit card (`account_cards.credit_line_id`, required) is on exactly one line. A card that shares nothing has a line of its own, so there is one model, not two.
- A card chooses its line with `shareLimitWith`, another of the person's credit cards: it joins that card's line and the limit sent with it is ignored. With none it gets a line of its own holding the limit sent. Editing the limit on a card of a shared line edits it for every card on that line.
- Per card, `bill_together`: false keeps the card's own bill and due day (as before); true uses the line's, so every card on that bill follows one date.
- Spend and payments stay on the card, so SMS matching by last 4 digits does not change. Balances add up, so what a line owes is the sum of its cards' balances, wherever a payment was booked.
- Used is the line's total owed, archived cards included (the money is still owed); available is the limit minus used. Totals count each line once (`creditLines()` in `@trace/shared/accounts`).
- The API still returns `card.creditLimit`, `billDay` and `dueDay` as the effective values, plus `creditLineId` and `billTogether`. Clients show cards with the same `creditLineId` as sharing.
- A card that leaves a shared line gets a new line; a line left with no card is deleted in the same batch. Deleting the last card deletes its line.
- Migration 0007 gives every existing card a line of its own (the card's account id) with its limit and days; 0008 makes the link required and drops `account_cards.credit_limit`. Nothing changes for anyone until they link two cards.
- Unknown answers default to separate, so Trace never shows a shared limit the person did not choose.

## Consequences

- Utilisation and available credit are right for linked cards; the Accounts totals no longer double-count.
- Phases that build on the line: a cash limit (2); the bank's own "available limit" from SMS kept on the line as a check on the tracked figure, and a suggestion to link two cards whose alerts show the same available limit (3). The SMS parser already reads that figure for several issuers; the capture sync does not send it yet.
- Credit bureaus may show per-card limits (HDFC says it reports the limit "at individual card level"), so the figure here is the bank's line, not a bureau's.
- Two cards on one line that come on separate bills still have separate due days; one bill makes them one entry.
- The bill choice and the card's days are edited through the card, and one-bill days live on the line, so editing them on one card changes them for the others on that bill.

## Amendment (2026-12-10): one bank per shared limit

A credit line belongs to one bank, so linking cards of two banks is always a mistake. Accounts now carry their bank: `accounts.institution`, an id from `INSTITUTION_IDS` in `@trace/shared/institutions` (the Android app keeps the same list), or null when not known. Migration 0015 adds it and fills it from the name for bank, savings and card accounts on the clearest hints only; everything else stays null.

- A card may share a limit only with credit cards of the same institution. When the card and a live card on the target line both have an institution and they differ, the API answers 400 `VALIDATION_ERROR` with an issue on `card.shareLimitWith`: "Cards share a limit only with a card from the same bank."
- Null on either side is allowed, so older cards with no bank keep working; the apps steer people to same-bank cards (`shareableCards(accounts, selfId, institution)`).
- Changing a card's institution while it stays on a shared line with a card of another bank is the same 400, unless the same edit takes it off the line (`card.shareLimitWith: null`).
- The check runs when a card joins a line or changes bank, not on every edit of a card already on a line, so a mismatch left by the backfill never blocks an unrelated edit.
- The check reads the line before the write batch, so two edits racing from two devices could still leave a mixed line. Accepted: the data is one person's, edited from their own devices, and a mixed line still works.
- Migration 0015 guesses on whole words only and then clears the bank on every card of a line that would hold two banks, so no line starts out mixed.

## Amendment (2026-12-14): owed follows the line

The limit was already the line's, but "owed" was still worked out per card. Two cards on one line, the whole statement paid from card A: card A read "₹12,190 in credit" (counted as money you have) and card B "₹12,190 owed" (counted as owed), when the line owes nothing. The owner: if the limit is shared, what is owed is shared too.

- A line's balance is the sum of its cards' balances (`lineBalances()` in `@trace/shared/accounts`, `CreditLine.balance`). Owed is that balance below zero, in credit above zero, settled at zero (the same `cardFigure` rules).
- Totals count each line once: `cardsOwedTotal` sums `cardOwedShown(line balance)`; `netWorthOf` adds a line to `owed` when it owes and to `other` when it is in credit. A card with no line is its own line, so single cards are unchanged. `total` still equals the sum of the live balances.
- Web: a card on a shared line (more than one live card) shows the line's figure on its row, face, mini card and status (`atLineBalance`), with a note that the limit and what is owed are shared. The detail page's big figure is the line's; "This card: ..." keeps the card's own balance visible. Spend and payments stay on the card.
- Archived cards: the line balance used for display and "used" includes them (the money is still owed); `netWorthOf` still leaves archived accounts out, as before. A shared line with an archived card holding a balance can therefore differ by that card between its row and the net worth figures. Accepted edge.
- The API had no per-card owed sums: the plan's card dues already group by line (`plan.service.ts`). Android follows the line too (2026-12-15: `lib/core/credit_lines.dart`); the Credit cards screen goldens changed only for the "Add the limit on the account" wording.

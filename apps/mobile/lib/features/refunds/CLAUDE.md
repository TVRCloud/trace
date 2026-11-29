# Refunds
Purpose: credits that look like the money back for an earlier expense, each tied to that expense with a yes or no, so a refund comes off its category instead of counting as income.

## Files
- refunds_screen.dart: `RefundsScreen` (Review > Possible refunds, `/review/refunds`) on `DetailScaffold`: a line with the count and one `RefundMatchCard` per suggestion, skeleton, empty, error and "update the server" states, pull to refresh. A card stays in place after the answer (so the answer is seen and a yes can be undone); the list reloads on pull and when the screen closes (`PopScope`), not while cards are on screen.
- The card and the inbox hint live in `lib/features/review/refund_widgets.dart`; data in `lib/core/refunds.dart` (`refundSuggestionsProvider`, `RefundActions`, `refreshAfterRefundWrite`, `refundErrorMessage`) and `lib/core/api/refunds_api.dart` (`RefundsApi`, `RefundSuggestion`, `RefundStatus`).

## Talks to
- Web API: `GET /api/integrations/refunds`, `POST .../refunds/{creditId}/confirm` (optional `originalId`) and `.../reject` (`src/app/api/integrations/refunds/**`, `src/lib/refund-service.ts`).
- Route: `/review/refunds`, a child of the Review branch on the root navigator.
- Realtime: a `transactions` event reloads an open `refundSuggestionsProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. The server matches same merchant, the same or a smaller amount, an expense up to 60 days before the credit that is not already refunded up to its amount. Confirming carries the expense's category to the refund; balances never move.
- Conflicts (409) say what happened in the server's own words (`refundErrorMessage`): already linked, already refunded up to its amount.
- "Not a refund" is permanent for that credit (it is not suggested again) and is also the Undo of a yes.
- The daily spend limit does not net refunds, and deleting the original expense does not unlink its refunds (both server-side, by design for now).
- A plain 404 is an older server: "Update the server", never a crash (`isOldServer`).
- The thread animation and the card's size change are skipped under "remove animations" (`AnimatedSize` with no duration re-dirties itself in layout).

## Tests
- `test/refunds_test.dart` (API calls and keys, parsing, error words, list states, yes, Undo, no, a conflict, 1x and 2x text in both themes with and without animations, the inbox hint and the way in).
- `docs/qa-matrix.md` row 112.

## Last changed
Ticket 52 (refund and reversal matching).

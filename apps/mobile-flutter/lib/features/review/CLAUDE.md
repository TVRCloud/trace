# Review
Purpose: inbox for auto-captured transactions to confirm, fix or remove, and for captures the server could not match.

## Files
- review_screen.dart: Review, a pushed page (`/review`, `DetailScaffold` with a back button; no longer a tab); "Needs review" and "Couldn't match" sections, swipe right to confirm, swipe left to remove, Confirm all, Undo snackbar.
- review_widgets.dart: `SourceBanner`, `SourceChip`, `ReviewTxnTile`, `CaptureTile`, `FieldDiff`, `AlsoSeenIn`.
- txn_review_sheet.dart: detail sheet for one unreviewed transaction (confirm, correct, void).
- capture_resolve_sheet.dart: sheet for a queued capture (create, link, keep mine, use SMS, discard).
- refund_widgets.dart: `RefundMatchCard` (a credit and the expense it probably refunds tied by a thread that draws itself in; Yes turns the thread green, Undo unlinks; used in the review sheet and on the Refunds screen), `RefundHint` (the same question in one line under an inbox row, Yes and No), `refundEffectLine`, `originalTitle`, `RefundOutcome`.
- txn_form.dart: shared editable fields (`TxnDraft`, `TxnFields`) with keypad and balance preview, and `pickTxnDate` (date sheet also used by the add and edit sheets in `features/activity`).

## Talks to
- Providers: `reviewInboxProvider`, `reviewApiProvider`, `accountsProvider`, `homeProvider`, `rulesApiProvider` (the "Always do this" rule).
- Web API: `GET /api/integrations/review`, `GET /api/integrations/review/transactions/{id}`, `POST .../transactions/{id}/confirm`, `POST .../transactions/{id}/corrections`, `POST /api/integrations/review/captures/{id}/resolve`, `DELETE /api/integrations/review/captures/{id}`; refund matching: `refundSuggestion` on each `needsReview` item, `POST /api/integrations/refunds/{creditId}/confirm` and `/reject` (`lib/core/api/refunds_api.dart`, `lib/core/refunds.dart`). The list of suggestions is `lib/features/refunds/`.

## Rules and gotchas
- A swipe does not send at once: the call waits until the Undo snackbar closes (`reviewUndoWindow`, 8 s). Undo needs no server-side undo.
- A swipe commits only past half the row width (`reviewSwipeThreshold = 0.5`).
- One Idempotency-Key per action and body, kept in a map so a retry is applied once (`lib/core/api/idempotency.dart`).
- "Not mine" sends a correction with `reason: 'not_a_transaction'`.
- Source banner text must stay icon + words, never colour alone (`docs/architecture.md`, Outcome chips).
- The original message next to the parsed fields is masked (`RawTextBlock(mask: true)`, `lib/core/mask.dart`): digit runs of 9 or more show the last four until Show full message.
- Balance preview mirrors the backend's reverse-then-apply math (`lib/core/balance_preview.dart`).

- A credit with a `refundSuggestion` shows `RefundHint` under its row and a `RefundMatchCard` in the review sheet. Yes sends `confirm` with the suggested expense, No sends `reject`; Undo of a yes is a `reject` (it unlinks and restores the category, and the credit is not suggested again). Each answer has its own Idempotency-Key (`RefundActions`), dropped once it succeeds so a later yes after an Undo is a new action. The actions hold the provider container, so a snackbar Undo works after the screen is gone.
- `_MoreRefunds` links to `/review/refunds` when the server lists more suggestions than the inbox rows show; it shows nothing on an old server.
- The ledger rows the server sends carry no refund fields, so a "refunded" badge on the original expense is not possible yet.

## Tests
- `test/refunds_test.dart` (the refund hint, the card and its states), `test/rules_test.dart` (the "Always do this" switch), `test/hardening_ui_test.dart` (masking), `test/screens_test.dart`, `test/ui_polish_test.dart` (swipe to confirm), `test/api_client_test.dart`, `test/labels_test.dart`.
- `docs/qa-matrix.md` rows 22, 26, 27, 29 to 31, 43, 44, 58, 66, 105, 111.

## Last changed
Ticket 194 (Review is a pushed page with a back button);
PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); Ticket 52 (refund matching); PR #73 (masked original message); PR #32 (longer Undo window, firmer swipe threshold).

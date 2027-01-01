# Review
Purpose: inbox for captured bank messages (ADR 0025): payments to confirm, fix or remove, and messages that need an account before they count.

## Files
- `lib/core/review_pending.dart`: the app-level notifier for confirm, remove and Confirm all (see Rules).
- review_screen.dart: Review, a pushed page (`/review`, `DetailScaffold` with a back button); "Needs review" and "Needs an account" sections, swipe right to confirm, swipe left for "Not mine", Confirm all, Undo snackbar (reverses on the server).
- review_widgets.dart: `SourceBanner`, `SourceChip`, `ReviewTxnTile` (merchant, account and time, source chip), `CaptureTile` (merchant or sender, amount, the reason in words), `formatWhen`.
- txn_review_sheet.dart: detail sheet for one captured payment: Looks right (confirm), or edit amount, type, account, category, date, merchant and Save and confirm (a `PATCH /api/transactions/{id}` then confirm); "Always do this for {merchant}" confirms with `remember: true`; Not mine and Duplicate delete the transaction (the list offers Undo).
- capture_resolve_sheet.dart: sheet for a message that could not be matched: add it as a transaction (account, category, amount, merchant; the message's own time is used), or with "Paid my card bill" (on at first for reason `card_payment`, offered when there is a card and another account) a transfer from a bank ("Paid from", the shared account picker with no cards) to a card ("Card paid", preselected from `suggestedToAccountId`, else unpicked and required: never a silent default, since "Match this account next time" saves the digits on it) with no category; match the digits next time (on a bill: on the card), or discard it. A 400's issues show at their field (`accountId`, `toAccountId`, `amount`, `categoryId`).
- message_preview.dart: `MessagePreview(captureId)`, the bank message behind an item (from the phone through `messageTextProvider`, never the server), shown in both sheets. `forgetMessage` runs when the item is resolved, confirmed, removed or discarded.
- txn_form.dart: shared editable fields (`TxnDraft` with a `categoryId`, `TxnFields` with keypad (`transferRows`: only the amount and the given rows, for a card bill), balance preview, a category picker over the person's own categories and an optional date row), and `pickTxnDate`.
- refund_widgets.dart: the old refund cards; Trace has no refund matching and Review no longer uses them (kept only until the Refunds feature is removed).

## Talks to
- Providers: `reviewInboxProvider` (`lib/core/providers.dart`), `reviewCountsProvider` (`lib/core/review.dart`), `categoriesProvider` (`lib/core/categories.dart`), `accountsProvider`, `homeProvider` (`setReviewCount`).
- Models: `lib/core/api/review_models.dart` (`Inbox`, `InboxItem`, `InboxCapture`, `InboxCounts`, `captureReasonCopy`).
- Trace API (`ReviewApi`): `GET /api/review`, `GET /api/review/counts`, `POST /api/review/transactions/{id}/confirm` `{remember}`, `POST /api/review/transactions/{id}/unconfirm` (Undo of a confirm), `POST /api/review/confirm-all`, `POST /api/review/captures/{id}/resolve`, `DELETE /api/review/captures/{id}`; corrections and removals are ordinary transaction calls: `PATCH`, `DELETE` and `POST .../restore` on `/api/transactions/{id}`; `GET /api/categories` for names.

## Rules and gotchas
- Confirm, remove and Confirm all live in `lib/core/review_pending.dart` (`reviewPendingProvider`, kept alive), not in the screen (audit D1): `commit` sends at once (no delay window, so a killed app or a left screen loses nothing), and an id is `sending`, then `sent` (hidden until the inbox stops listing it). The Review list is filtered through it wherever Review is opened, a repeat action on a tracked id is ignored (no second request), and the whole send is one `WriteBatch`: the writes refresh once through the API client, a good send waits on `dispatcher.settled()`, and only a failed row asks `afterWrite([Resource.transactions])` itself to bring it back. Opening Review reads the inbox again while the old list stays up. Home's Needs you count is the overview's `reviewCount`, so it drops when the send finishes. A failed confirm or remove releases the id, replaces the Undo bar with the failure (no Undo for a failed send), tells it through the messenger kept from before, even after leaving, and says "Couldn't confirm 2 payments. <reason> They're back in Review.". First load: one `SkeletonRegion`; failure: `ErrorState` by cause with Retry.
- Undo reverses on the server, through `SaveRunner`: a confirm (swipe, menu, check, Confirm all) is `POST /api/review/transactions/{id}/unconfirm` per id (`ReviewApi.unconfirm`; a category rule saved by "remember" is kept), a remove is `restoreCaptured` (`POST /transactions/{id}/restore`). The snackbar shows at once ("Confirmed Swiggy", "Removed Swiggy", "Confirmed 2 payments") with the normal duration (`persist` under accessible navigation). Undo tapped while the send is still out waits for it, then reverses what went through. The row comes back only after the undo succeeded and the inbox was read again; a failed Undo leaves it hidden (the server still has it confirmed) and says "Couldn't undo. <reason>" (a 404 reads "It may already be gone, or Trace needs an update."). The kept raw message is not wiped at send: it is wiped when the snackbar closes without Undo (timeout, replaced by another bar), so an Undo leaves it on the phone; the 30-day limit is the backstop if the app dies first. A failure or Undo-failure message hides only the bar that is the batch's own (another batch's Undo bar stays, the message queues behind it); an account reset closes the old account's Undo bar; a failed Undo wipes the kept messages of rows still confirmed or removed and reads the lists again (`afterWrite`), since an Undo that timed out may have landed. A mixed send (some rows refused) shows "Confirmed 3, couldn't confirm 2. They're back in Review." with an Undo for the rows that went through; a send where nothing went through shows the failure with no Undo.
- A swipe commits only past half the row width (`reviewSwipeThreshold = 0.5`).
- The API does not read `Idempotency-Key` (the header is kept and does nothing): a create carries an id the app made (`resolveCapture` takes a UUIDv7 made once per sheet, so a retry cannot add it twice). Confirm, edit and remove are idempotent by nature.
- An edit does not confirm by itself: the sheet PATCHes and then confirms. If the confirm fails after the edit, the item stays in the inbox with the new values.
- Categories are rows with ids: the picker lists the live categories of the draft's type, and flipping Debit or Credit drops a category of the other kind.
- Messages in another currency arrive with the amount in that currency's minor units, so the resolve sheet leaves the amount empty for the person to type.
- The raw message text stays on the phone (ADR 0025, 0027): the sheets show it through `messageText(captureId)` (the outbox row id is the capture id). It is kept for items the server queued and for payments it booked straight away that wait here for a check, 30 days at most, and wiped when the item is finished (the sheet, a swipe or Confirm all; a confirm made from Activity or the web cannot name the capture, so the 30-day limit wipes it), so after a reinstall or a phone change the sheet says it is not on this phone any more.
- Source banner text must stay icon + words, never colour alone (`docs/architecture.md`, Outcome chips).
- Balance preview mirrors the server's reverse-then-apply math (`lib/core/balance_preview.dart`).
- (Ticket 56) Confirm, remove (Review list), the review sheet's confirm and fix, and the resolve sheet's add and discard go through `SaveRunner` with the same transaction id (and a kept Idempotency-Key header, which the API ignores) on every try; a remove or discard of something already gone counts as done; every error, not only `ApiException`, resets the sheet.

- A card bill is `POST .../resolve` with `{ type: "transfer", accountId: <bank>, toAccountId: <card> }` and no `categoryId`; it has its own transaction id, so switching after a failed try never replays the other body. `InboxCapture.suggestedToAccountId` is optional (an older server leaves it out).
- The balance preview says "goes down by ₹500.00": the words carry the direction, so the amount has no sign; the balance line reads a card through `balanceText`.
- No layout shift while loading: the skeleton is the real `SegmentedPills` (the switch), a `SkeletonDayHeader` and `ReviewTileSkeleton`s (`review_widgets.dart`: an `AppTile` with the 44 avatar (16 padding, 12 gap), title, status line, amount and the source chip line, the amount dropping under at large text), as tall as `ReviewTxnTile`. The switch has key `reviewSwitch`.

## Tests
- `test/api_client_test.dart` (review group), `test/ui_polish_test.dart` (swipe to confirm), `test/screens_test.dart`, `test/hardening_ui_test.dart`, the preview cases in `test/review_test.dart`.
- `docs/qa-matrix.md` rows 22, 26, 27, 29 to 31, 43, 44, 58, 66, 105, 111.
- `test/no_shift_lists_test.dart` (the switch stays put; the tile skeleton is as tall as `ReviewTxnTile` at 1x and 2x).

## Last changed
Commit at once, Undo on the server: no 15 s delay, no flush on leave or background; `unconfirm` added; a failed send shows no Undo.
Automatic refresh: the Undo of a removed row no longer calls `afterWrite`; the API client does. `reviewPendingProvider` sends inside one batch and waits on `settled()` (rows stay hidden until the inbox stops listing them); it calls `afterWrite` only after a failure.
Data freshness audit (D1, D4): confirm and remove moved to `reviewPendingProvider`; sheets and reload paths use `afterWrite([Resource.transactions])`; open refetches the inbox.

Spacing re-audit group B (R5, R9, R12, R18): "Confirm all" uses `inlineLinkStyle(edge: end)`; the extra spacers above "From your phone" are gone in both sheets; the capture-resolve heading is `FieldHeading(inGroup: true)` with 24 above; the Spent / Received pills in `TxnFields` are `SegmentedPills(form: true)` (56). R22: the Account row is `AccountFieldRow`: label, name in ink, chevron, and the "HDFC · •• 4321" identity under the label in ink3 (it tells two accounts at one bank apart).
HIG audit wave 2 (H8, H10): the Review type pills say Spent / Received and the payee field is "Paid to" ("From" for money in); no timeout under accessible navigation (the Undo window was later replaced by a server Undo).
HIG audit wave 1: the amount keypad uses `applyKeypadGrouped` (keypad output grouped like every amount field, "12,505").
Design audit T4/T7: the balance line is whole rupees (`balanceText`); the tile skeleton title is `rowTitleStyle`.
Design audit K2: sender avatars are the quiet ink-tinted disc.
Card bill payments ("Paid my card bill", a transfer with no category; `suggestedToAccountId`); unsigned preview amounts;
Ticket 56 (saves that survive a weak connection: the shared `SaveRunner`, "Save when connection is back", base `updatedAt` on edits; ADR 0032);
States audit (failure told after leaving Review; errorText; skeleton region; Retry);
Trace Review (ADR 0025): the new inbox, confirm, correct as a transaction edit, remove with Undo, resolve and discard; refund matching, correction reasons and the original-message peek removed.

Type: row amounts `MoneySize.row`, the edit form's amount `MoneySize.hero` (600), "Confirm all" `labelLarge` in link colour; no hand-set sizes or w700/w800.

HIG audit wave 3 (H8, H12, H19, P7, W1): Source chip reads "From a notification" (was "Notification · verify"); the date row and "received at" use `shortDay`; every `Icons.*` is `LucideIcons.*`.

HIG audit wave 3 follow-up: capture time and date field use the settings-zone today.

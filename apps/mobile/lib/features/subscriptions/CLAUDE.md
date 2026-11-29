# Subscriptions
Purpose: the charges that repeat, found by the server from the expense history, with what they cost a year: confirm or dismiss each one, see where the money goes and what charges next.

## Files
- subscriptions_screen.dart: `SubscriptionsScreen` (Plan > Subscriptions) on `DetailScaffold`: a hero `Slab` (yearly cost counting up, monthly cost and count, a `CostBar` of the biggest subscriptions with a key, what charges next), then To review (Confirm and Dismiss under each card), Confirmed, Stopped charging (dimmed, not counted) and a folded Dismissed row (Put back). A choice shows at once (a local copy of the status until the list reloads), with a toast and Undo. Skeleton, empty, error and "update the server" states.
- subscription_sheet.dart: `showSubscriptionSheet`, `SubscriptionSheet`: yearly cost, facts (each charge, latest charge when the price moved, per month, how often, seen, since, last, next) and the choice for that subscription (Confirm, Dismiss, Move back to review, Put back).
- subscriptions_look.dart: pure helpers: `cadenceLabel`, `nextText`, `chargeDate`, `costSlices` (four biggest plus Others), `sharePercent`.
- Data: `lib/core/subscriptions.dart` (`subscriptionsProvider`, `subscriptionsApiProvider`, `SubscriptionGroups`) and `lib/core/api/subscriptions_api.dart` (`Subscription`, `SubscriptionStatus`, `SubscriptionsApi`).

## Talks to
- Web API: `GET /api/integrations/subscriptions?status=all&includeLapsed=true` and `PATCH /api/integrations/subscriptions/{id}` with `{status}` and an Idempotency-Key (`src/app/api/integrations/subscriptions/**`, `src/lib/subscription-service.ts`, `src/lib/subscription-detector.ts`).
- Route: `/plan/subscriptions`, a child of the Plan branch on the root navigator; the Plan entry and its live tile (monthly cost) are in `lib/features/plan/plan_screen.dart`.
- Realtime: a `subscriptions` or `transactions` event reloads an open `subscriptionsProvider` (`realtime_dispatcher.dart`).

## Rules and gotchas
- Amounts are paise. The server finds subscriptions again on every read from 24 months of expenses and keeps only the person's decisions, so an id lasts only while the merchant and the cadence stay the same. A PATCH for an id that no longer exists is a `NOT_FOUND` envelope: say the list changed and reload.
- Recurring series the person tracks are not detected (they are on Plan > Recurring).
- What counts toward the cost: still charging (`active`) and not dismissed. A subscription that has not charged for a while is "Stopped charging" and left out.
- The cost bar colours are by position (purple, teal, amber, indigo, grey for Others), never red or green, which mean over and fine elsewhere.
- Cards for review carry their own buttons, so the card is not one big button: the info row opens the details, the buttons are separate targets.
- A plain 404 (no `NOT_FOUND` envelope) is an older server: "Update the server", never crash (`isOldServer`).
- The large title "Subscriptions" breaks mid-word at 200% text (the title scaffold wraps by letter when a word does not fit).

## Tests
- `test/subscriptions_test.dart` (models, groups and wording, API calls and keys, realtime, screen states at 1x and 2x text in both themes, confirm with Undo, dismiss, optimistic move, put back, details sheet, refused change, changed-on-server, hidden balances, empty, skeleton, error, old server, animations removed, Plan tile), `test/plan_test.dart`.
- `docs/qa-matrix.md` row 105.

## Last changed
Ticket 50 (Subscription detector).

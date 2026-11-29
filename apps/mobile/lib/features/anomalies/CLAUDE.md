# Unusual spending (anomaly alerts)
Purpose: the server's rules-only alerts (a very large spend, a possible double charge, a category far above its usual month) in an inbox the person can answer: This was me, Report, Dismiss. Opened from Plan > Unusual spending, Settings > Sources, or an anomaly alert in the Alerts inbox.

## Files
- anomalies_screen.dart: `AnomaliesScreen` (`DetailScaffold` "Unusual spending"; a count that counts up, then "To check" (open, raised `Slab`s with a glow in the kind's colour) and "Answered" (flat, with a status pill); Show earlier; gear opens the settings sheet; pull to refresh; skeleton, empty, "alerts are off", old server and error states), `AnomalyTile` (headline, one line of detail, category and time, the answers it can still be given: all three when open, the other two once answered because the last answer wins; tap opens the payment when there is one), `_AnswerChip`.
- anomaly_copy.dart: plain-words headline and detail per kind (`anomalyTitle`, `anomalyDetail`), `ratioText`, icons and colours, status and toast copy. Amounts go through `anomalyAmount` so Hide balances shows dots.
- anomaly_settings_sheet.dart: `showAnomalySettingsSheet`, `AnomalySettingsSheet`: loads the saved settings, a switch with a plain explainer, muted categories as chips (tap to unmute), quick chips from the alerts on screen, an input to mute any name. Saves only the difference (`enabled`, `add`, `remove`) in one PATCH with one key per choice.
- Data: `lib/core/anomalies.dart` (`anomaliesProvider`, `anomalyOpenCountProvider`, `anomalySettingsProvider`, `findAnomalyTransaction`) and `lib/core/api/anomalies_api.dart` (`AnomaliesApi`, `Anomaly`, `AnomalyPage`, `AnomalyReply`, `AnomalySettings`, `muteName`).

## Talks to
- Web API: GET `/api/integrations/anomalies?status=all&limit&skip` (`{data, total, openCount}`; open first with `all`), PATCH `.../{id}` `{status: this_was_me|report|dismiss}` (answers the alert and `tagged`), GET and PATCH `.../anomalies/settings` (`{enabled, mutedCategories}`; PATCH `{enabled?, add?, remove?}`). Server: web `src/lib/anomaly-service.ts`, `anomaly-settings.ts`, `anomaly-rules.ts`.
- Routes: `/plan/anomalies`, a child of the Plan branch on the root navigator. Entry points: the Plan tile (`plan_screen.dart`, live count "N to check"), Settings > Sources > Unusual spending alerts, and the "See unusual spending" button on an anomaly alert in `lib/features/notifications/` (a tap there opens the inbox and marks the alert read).
- Realtime: the `anomalies` resource reloads the inbox and the Plan count while either is alive (`realtime_dispatcher.dart`).
- Opening a payment: the server has no read by transaction id, so `findAnomalyTransaction` lists `transactions` in the alert's category around the day it was raised (3 days, then 60, up to 5 pages of 100 each) and matches the id. The list hides future-dated rows. Not found says "Couldn't find that payment in the last 60 days." Ask for `GET /transactions/{id}` and swap it in.

## Rules and gotchas
- An answer is optimistic and sent at once: the row moves to Answered, the request goes with one Idempotency-Key per tap, and a failure puts the row back to what it was and shows why. There is no hold and no Undo (the server cannot reopen an alert); the last answer wins, so an answered alert shows the other two answers and can be changed. While an alert's answer is on its way a second tap is refused with "Still saving your last answer" (`AnomalyBusyException`). The key is kept only across a failure to reach the server (same answer tapped again is the same request); any answer from the server, or a Disconnect or new key, drops it.
- A realtime `anomalies` event reloads with `refresh()`, which overlays answers still on their way so a row does not flip back to open. `refresh()` rebuilds what is on screen in pieces of at most 50 (the server's limit; more is a 400) using skip, throws on failure and leaves the list; pull to refresh says why in a toast. The client is read again for each piece and every await checks an epoch (bumped when the provider is rebuilt or dropped by Disconnect or a new key), so a reload or load-more that started for the old account writes nothing and sends nothing more. A piece with no new rows ends the loop.
- `report` also tags the expense `anomaly-reported` when it has room; the reply's `tagged` (true only when a report left the tag on the expense; false for this_was_me and dismiss; optional, an older server omits it) is false when the tag was refused (a linked loan, repayment or statement row) or the expense's tag list is full, and the screen says "Reported. This payment can't be tagged." this_was_me and dismiss never touch the tag (so it stays after a later answer); no copy promises it goes away.
- A 404 (not `NOT_FOUND`) means an older server: "Update the server", never a crash.
- Money is minor units of the base currency; format with `formatPaise`, speak with `spokenPaise`. Never colour alone: every state has an icon and words.
- Every provider here is autoDispose and wiped by `resetAccountData` (Disconnect, replace key). Nothing is stored on the phone.
- Alerts are on by default for every user once the server is deployed; muted names are lower case, 1 to 40 characters, up to 50.

## Tests
- `test/anomalies_test.dart` (API parsing and requests, kinds from a newer server, copy, hidden balances, optimistic answers, a second answer in flight, key kept only across network failures, failure rollback, replace-key, refresh above 50 rows, paging, realtime, Disconnect wipe, screen at 1x and 2x text in both themes, empty, old server, error retry, payment lookup, settings sheet and its diff save, the notification tap).
- `docs/qa-matrix.md` rows 160 to 163.

## Last changed
Ticket 154 (no Alerts bell: it is opened from Settings); Ticket 69 (anomaly alerts).

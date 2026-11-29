# Alerts (notifications inbox)
Purpose: the server's alerts (budget limits, goals reached, loan, card and EMI dues) in one inbox with read and unread. Opened from the Alerts bell in the top bar of every screen except Profile and its pages (Overview has it, beside the avatar).

## Files
- notifications_screen.dart: `NotificationsScreen` (`DetailScaffold` titled "Alerts"; an unread figure that counts up, then days (Today, Yesterday, a date) of `NotificationTile`s; Show earlier; mark all read; empty, error and "update the server" states; pull to refresh), `NotificationTile` (unread: a `Slab` with a glow in the kind's colour and a dot on the icon; read: flat and quieter; tap marks read, press and hold flips it either way; swaps with a soft height ease and cross-fade).
- notification_style.dart: icon and colour for each `NotificationKind`. The weekly review nudge (a `system` alert whose `meta.kind` is `weekly_review`) is its own kind, `weekly`, and its tile has an "Open the weekly review" button that opens `/plan/weekly-review`.

- An unusual-spending alert (a `system` alert whose `meta.kind` is `anomaly`) is its own kind, `anomaly`: a tap opens `/plan/anomalies` and marks it read, and its tile has a "See unusual spending" button.

## Talks to
- Providers: `notificationsProvider` (`AsyncNotifier`, first page of 30, optimistic read changes that roll back on failure, `loadMore`, `markAllRead`), `unreadNotificationsProvider` (the bell's count), `notificationsApiProvider` (`lib/core/notifications.dart`). The client is `NotificationsApi`, `AppNotification` and `NotificationsPage` in `lib/core/api/notifications_api.dart`.
- Web API: GET `/api/integrations/notifications?skip&limit` (items, total, unreadCount), PATCH `.../{id}` `{isRead}`, POST `.../read-all` (web `src/lib/notification-service.ts`). There is no delete from the app.
- Realtime: the `notifications` resource reloads the inbox (and so the bell count) while signed in, since the app keeps it alive (`lib/core/realtime/realtime_dispatcher.dart`).
- Route: `/plan/notifications`, pushed on the root navigator. The entry point is `AlertsBell` (`lib/shared/alerts_bell.dart`), mounted by `LargeTitleScaffold` and `DetailScaffold` in every top bar except Profile and its pages, and this screen: a badge dot and "Alerts, N unread" while any are unread. The count is loaded app-wide while signed in (`lib/app.dart` listens to `unreadNotificationsProvider` while signed in; both providers are autoDispose, so signing out drops the old account's inbox) and refreshed by the `notifications` realtime event and by the full refresh on resume; it reuses the inbox's first page, so opening Alerts costs no second request. The count is 0 when signed out, while the inbox reloads and whenever the last load failed (an older server, offline, a new account's first load failing), so a previous account's badge never lingers. The bell stays, with no error.

## Rules and gotchas
- The title is "Alerts" because "Notifications" breaks mid-word in the large title at 200% text.
- Unknown `type` values from a newer server still show (a plain bell); never drop a row.
- Every write sends an idempotency key. A failed write puts the row back and shows the error in a toast.
- A 404 (not `NOT_FOUND`) means the server has no notification routes: show "update the server", never crash.
- Phone delivery is native, not in this directory: Settings > Alerts on this phone switches on a WorkManager poll (`android/.../alerts/`, see its `CLAUDE.md`). No FCM: the app is sideloaded and may lack Google Play services. Every 15 minutes or so, on a network, it reads `GET /api/integrations/notifications?unread=true&skip=0&limit=50` with the stored key and posts one system notification per alert newer than a stored time. Off by default; switching it on starts from now, so old unread alerts stay quiet.
- Limits: at most 5 notifications per check, then one "N more alerts" line; a remembered set of 100 ids stops doubles. 401 or 404 stops quietly (the reconnect flow handles keys, an old server has no route); network or 5xx retries with WorkManager's backoff.
- Privacy: alert text can hold amounts, so each notification is private on the lock screen (the public version says only "New alert"). Nothing about an alert is logged or put in the tap intent.
- A tap opens the app with action `OPEN_ALERTS`; `lib/core/alerts.dart` (`alertsLaunchProvider`) asks native on start and resume and `lib/app.dart` pushes `/plan/notifications` once the app is unlocked and signed in (dropped when signed out or older than 30 seconds).
- Haptics: a tick on marking one, a click on mark all. Reduced motion makes the swap instant.

## Tests
- `test/notifications_test.dart` (API parsing and requests, kinds, optimistic read and rollback, mark all, load more without doubles, count floor, realtime reload, day groups, tap and long press, empty, old server, retry, 1x and 2x text in both themes, animations off, the bell label).
- `test/alerts_test.dart` (the Settings row, the launch tap). `test/alerts_bell_test.dart` (bell states and label, which screens have it, large text, app-wide count, old server). `docs/qa-matrix.md` row 99, rows 201 to 207 and the bell rows 209 to 214.

## Last changed
Ticket 194 (Overview now has the bell; Profile and its pages do not);
Ticket 154 (the bell moved to the shared scaffolds, count loaded app-wide); Ticket 146 (phone notifications for alerts); Ticket 69 (anomaly alerts open their inbox); ticket 46 (notifications inbox).

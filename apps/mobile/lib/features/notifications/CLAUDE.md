# Notifications
Purpose: the inbox and its switches (ADR 0038, releases 1 and 2: the inbox and Android push). The bell in the top-bar capsule of every tab root opens `/notifications` (pushed over the tabs); Settings > Notifications opens `/settings/notifications`.

## Files
- notifications_screen.dart: `NotificationsScreen` (`DetailScaffold`, title Notifications): newest first in one grouped card, `NotificationRow` (kind token with an ember dot while unread, title, body, detail line with amounts, relative time, a ••• `AppMenuButton` with Delete), "Load more" button (cursor), "Mark all read" `TopBarAction` (only while something is unread). Tap marks read and opens the link: `/recurring` to `/plan/recurring`, `/plan`, `/review`, `/weekly-review`, unknown to `/home` (Home and Plan are tabs so `go`, the rest `push`).
- notification_settings_screen.dart: `NotificationSettingsScreen`: one switch per kind (bill_due, budget_near, budget_over, review_digest, weekly_recap), saved one kind at a time through `SaveRunner` with `X-Base-Updated-At`; a conflict says `changedElsewhereText` and reloads; offline offers "Save when back". Above them "On this phone" (push): the master row, Android notification settings (`_pushSection`); below them Quiet from/until (`showTimePicker`, minutes after midnight) and Show amounts, only where push is available. Turning on asks first in a dialog ("Turn on phone notifications?"), then Android; never at launch. Back from Android settings the status reloads.
- `lib/core/push.dart`: `pushNativeProvider`, `pushEnabledProvider`, `pushStatusProvider`/`PushStatus`/`PushRowState`, `PushService` (`sync` once a day or on a changed token, `turnOn`, `turnOff`, `teardownForSignOut`), `PushLaunchPending` (a tap opened the app), `openNotificationLink`, `markOpenedRead`. Bridge: `lib/core/native/push_native.dart`.
- Core: `lib/core/api/notifications_api.dart` (models, `notificationRoute`, `notificationDetail`, `NotificationsApi`), `lib/core/notifications.dart` (`hasUnreadProvider`, `notificationsProvider`, `notificationSettingsProvider`), `lib/shared/notification_bell.dart` (`NotificationBell`).

## Talks to
- `GET /api/notifications?cursor`, `GET /unread`, `POST /{id}/read`, `POST /read-all`, `DELETE /{id}`, `GET`/`PATCH /settings`; `GET /api/overview` `hasUnread`.

## Rules and gotchas
- Account switch: push is bound to the user it was turned on for (`pref.push.owner.v1`, and native keeps a one-way mark via `PushHostApi.setUser`). `completeSignIn` calls `PushService.beforeSignIn(userId)` before the cookie is stored: a different user tears push down (token deleted, flag off, nothing sent), so a new account starts with it off. Only the same user's sign-in re-sends the token. Native drops any push whose `u` mark is missing or not the signed-in user's.
- Announcements: kind `announcement` ("Messages from Trace", megaphone, channel `messages`) has its own switch; its link may be `/`, `/transactions`, `/accounts`, `/settings` or `/notifications` besides the usual ones (`notificationRoute`; tabs open with `go`, see `notificationTabRoutes`).
- App lock: a push tap or widget button reaches Dart before the resume is handled, so `_lockBlocks()` in `app.dart` (locked, or `AppLockController.isLockDue()` from the time away) holds the tap; it opens after the unlock (`onResume` retries after the lifecycle is processed). Test: `test/push_lock_test.dart`.
- Push: `PUT /endpoints` (`registerEndpoint`), `DELETE /endpoints/current` (the app has no Send a test row; the server's `POST /test` is unused by it). `connectivityProvider` is true while OFFLINE: never read it as "online". Sign-out order (`endSession`, before the session is cleared): `DELETE endpoints/current` (only with a live session), `deleteToken`, flag off. A session that only ended (`keepSaves`) keeps the token; `completeSignIn`/`reauthenticate` send it again. The token is never in Dart prefs (only a 32-bit mark and a time, `pref.push.sent.v1`). A tap is applied in `app.dart` (`_openPushIfReady`) after unlock and sign-in, like the widget launch.
- `hasUnreadProvider` is fed by Home's overview (every Home load and refresh, so resume and realtime too) and by the inbox after its own changes (`GET /unread`). A tab switch asks nothing. Reset on sign-out in `resetAccountData`.
- `notificationDetail` is the web's function (`packages/shared/src/notifications.ts`), pinned by `packages/shared/src/notifications-golden.json` (vitest and `test/notifications_text_golden_test.dart`). Title and body never hold amounts; only the detail line does, so Hide balance masks it (text and TalkBack "amount hidden").
- The inbox is in memory only (rows carry amounts in `data`; nothing in plain text on disk). Offline shows the loaded list with the stale line; a cold offline start shows the error state.
- A failed mark-read puts the row back and the tap still opens the screen; a failed delete restores the row and says so.

## Tests
- `test/notifications_test.dart`, `test/notifications_text_golden_test.dart`, `test/top_bar_test.dart` (bell), `test/route_table_test.dart`, `test/route_smoke_test.dart`, `test/goldens/screens/notifications_*.png`.

## Last changed
Release 1 (inbox, bell, switches).

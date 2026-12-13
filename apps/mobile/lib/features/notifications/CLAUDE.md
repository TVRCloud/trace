# Notifications
Purpose: the inbox and its switches (ADR 0038, release 1; no push yet). The bell in the top-bar capsule of every tab root opens `/notifications` (pushed over the tabs); Settings > Notifications opens `/settings/notifications`.

## Files
- notifications_screen.dart: `NotificationsScreen` (`DetailScaffold`, title Notifications): newest first in one grouped card, `NotificationRow` (kind token with an ember dot while unread, title, body, detail line with amounts, relative time, a ••• `AppMenuButton` with Delete), "Load more" button (cursor), "Mark all read" `TopBarAction` (only while something is unread). Tap marks read and opens the link: `/recurring` to `/plan/recurring`, `/plan`, `/review`, `/weekly-review`, unknown to `/home` (Home and Plan are tabs so `go`, the rest `push`).
- notification_settings_screen.dart: `NotificationSettingsScreen`: one switch per kind (bill_due, budget_near, budget_over, review_digest, weekly_recap), saved one kind at a time through `SaveRunner` with `X-Base-Updated-At`; a conflict says `changedElsewhereText` and reloads; offline offers "Save when back". No quiet hours or "show amounts" yet (release 2).
- Core: `lib/core/api/notifications_api.dart` (models, `notificationRoute`, `notificationDetail`, `NotificationsApi`), `lib/core/notifications.dart` (`hasUnreadProvider`, `notificationsProvider`, `notificationSettingsProvider`), `lib/shared/notification_bell.dart` (`NotificationBell`).

## Talks to
- `GET /api/notifications?cursor`, `GET /unread`, `POST /{id}/read`, `POST /read-all`, `DELETE /{id}`, `GET`/`PATCH /settings`; `GET /api/overview` `hasUnread`.

## Rules and gotchas
- `hasUnreadProvider` is fed by Home's overview (every Home load and refresh, so resume and realtime too) and by the inbox after its own changes (`GET /unread`). A tab switch asks nothing. Reset on sign-out in `resetAccountData`.
- `notificationDetail` is the web's function (`packages/shared/src/notifications.ts`), pinned by `packages/shared/src/notifications-golden.json` (vitest and `test/notifications_text_golden_test.dart`). Title and body never hold amounts; only the detail line does, so Hide balance masks it (text and TalkBack "amount hidden").
- The inbox is in memory only (rows carry amounts in `data`; nothing in plain text on disk). Offline shows the loaded list with the stale line; a cold offline start shows the error state.
- A failed mark-read puts the row back and the tap still opens the screen; a failed delete restores the row and says so.

## Tests
- `test/notifications_test.dart`, `test/notifications_text_golden_test.dart`, `test/top_bar_test.dart` (bell), `test/route_table_test.dart`, `test/route_smoke_test.dart`, `test/goldens/screens/notifications_*.png`.

## Last changed
Release 1 (inbox, bell, switches).

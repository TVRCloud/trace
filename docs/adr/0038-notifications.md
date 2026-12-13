# 0038. Notifications: an inbox first, then push

- Status: Accepted (2026-12-13, owner approved the ten recommendations in docs/research/notifications.md)
- Date: 2026-12-13
- Amends: ADR 0029 ("no FCM")

## Context

People need to hear about bills due, budgets near or over their limit, payments waiting in Review and the weekly recap without opening the app. Trace is on the Cloudflare free tier (10 ms CPU per request, 50 subrequests per invocation including D1 queries, 5 cron triggers per account), the Android app is sideloaded (never on Play), and phone alerts that polled were removed in wave 2.2. Research, options and sources: [docs/research/notifications.md](../research/notifications.md).

## Decision

1. **Inbox first.** A `notifications` table, filled by a scheduled run, is the source of truth; push only delivers a row that already exists. Release 1 is the inbox with no Google dependency.
2. **Android push through FCM** (data-only messages, a native `FirebaseMessagingService`, Firebase set up by hand without the Flutter plugin). This reverses ADR 0029's "no FCM". No polling, no UnifiedPush for now.
3. **Web push through VAPID** with `@pushforge/builder`, pinned to an exact version after its source is read (fallback: RFC 8291 written in-house). A push-only service worker and a manifest are added.
4. **No amounts in push payloads by default**; a "Show amounts" setting turns them on. The lock screen shows only "Trace: New alert". Hide balance is applied on the phone.
5. **The inbox is a bell in the top bar capsule** (ADR 0037 top bar, direction A), not a fifth tab.
6. **v1 notifications:** bill due (the day before, and on the due day if unpaid), budget near, budget over, a daily review digest at 20:00, the weekly recap. Large spend comes later, off by default. No daily spend summary in v1.
7. **Quiet hours 22:00 to 08:00** in the person's time zone: a push is delayed, never dropped.
8. **At most 4 pushes a day**, then one summary.
9. **Its own cron expression** (`15,45 * * * *`), separate from the recurring run, so each run has its own CPU and subrequest budget.
10. **Push endpoints are tied to the session**, so signing out removes that device's registration (once Better Auth's session deletion on sign-out and expiry is confirmed).

Releases: (1) inbox, (2) Android push, (3) web push, (4) extras (encrypted FCM payloads, large spend, card bill due).

## Consequences

- New tables `notifications`, `push_endpoints`, `notification_settings`, `push_state`; delete account cascades through them. Dedupe keys use a unique index.
- New secrets (names only): `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY`; the reserved `VAPID_*` names are used for web push. The owner creates the Firebase project before release 2.
- Google can read FCM payloads, which is why amounts are off by default until payloads are encrypted (release 4).
- The CPU figures for RSA signing and Web Push encryption are estimates; they are measured before releases 2 and 3.

## Amendment (2026-12-14): release 2 and admin messages

- Release 2 (Android push) is built as decided: FCM data-only messages, Firebase started by hand from public values, no google-services plugin, no Analytics. The owner chose real push over phone-side checking after polling and Cloudflare options were compared (no Cloudflare product can wake a closed Android app).
- Every push carries a user mark (`u`, first 16 hex of SHA-256 of the user id); the phone shows only pushes for the signed-in person, and a different account starts with push off. The server pushes only to endpoints whose session is still live.
- A device is removed only for its own errors (404 UNREGISTERED, a 400 naming the token, 403 SENDER_ID_MISMATCH); outages and our credential errors never remove devices. No `collapse_key` (the phone replaces by notification id).
- New kind `announcement`: admins with `notifications.send` send plain-text messages to everyone or chosen people from Admin > Messages (web only, ADR 0021). Each person has a "Messages from Trace" switch; quiet hours and the daily cap apply. Fan-out is one `INSERT ... SELECT`.

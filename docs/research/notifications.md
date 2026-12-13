# Notifications: push and in-app inbox (issue #50), research and plan

Status: plan for the owner, no code yet. Date: 2026-12-13.
Scope: what Trace should notify, how notifications reach Android and the web on free tiers with a sideloaded APK, the server and client design, privacy, cost, testing and releases. Builds on [ADR 0011](../adr/0011-separate-app-and-api-workers.md) (two Workers), [ADR 0014](../adr/0014-fast-session-check.md) to [ADR 0016](../adr/0016-api-response-format.md) (sessions and responses), [ADR 0026](../adr/0026-flutter-android-app.md) (Flutter app), [ADR 0029](../adr/0029-recurring-weekly-review-limits.md) (recurring, weekly review, cron), [ADR 0031](../adr/0031-delete-account.md) (delete account), [ADR 0036](../adr/0036-spending-split.md) (plan) and [ADR 0037](../adr/0037-navigation-four-tabs.md) (four tabs).

## Summary

- **Build the inbox first, then push.** A `notifications` table filled by the cron is the source of truth. The inbox works on web and Android with no Google service. Push is only a way to deliver a row that already exists.
- **Android: Firebase Cloud Messaging (FCM).** It is free, works on a sideloaded APK on any phone with Google Play services, and survives Doze. Polling (what "Alerts on this phone" did) is slow and unreliable on Indian OEM phones. UnifiedPush makes the person install a second app.
- **Web: standard Web Push (VAPID)** with a small WebCrypto library (`@pushforge/builder`, no dependencies, runs on Workers). It needs a service worker, and on iPhone the site must be added to the Home Screen (iOS 16.4+).
- **Five v1 notifications:** bill due, budget near its limit, budget over, payments waiting for review (one daily digest), weekly recap. Large spend comes later and is off by default.
- **Privacy by default:** lock screen shows "Trace: new alert" only. Push payloads carry no amounts unless the person turns on "Show amounts". FCM payloads are readable by Google, Web Push payloads are end-to-end encrypted.
- **A second cron expression for notifications.** Workers Free allows 10 ms CPU and 50 subrequests per invocation, and D1 queries count as subrequests. The recurring job already uses up to 40, so notifications run at :15 and :45 in their own invocation.
- **Cost is small:** about 1 to 2 ms CPU per run plus about 0.5 ms per push. A few thousand D1 rows read per run. Fits the free tier for many more people than Trace has.
- **Four releases:** (1) inbox and triggers, (2) Android push, (3) web push, (4) extras (encrypted payloads, large spend, card-due nudge).

---

## 1. Where Trace is today

- **Ticket #50:** "Budget warnings, bill reminders and the weekly review need delivery. Web push needs a WebCrypto library on Workers; the app polls (no FCM). Plus an in-app inbox. Phase 5."
- **Cron:** one trigger, `*/30 * * * *` (`apps/api/wrangler.jsonc`), runs `runScheduledJobs` (`apps/api/src/jobs/index.ts`). Today it has one job, `recurring.post`, which spends up to 40 D1 queries a run (ADR 0029).
- **Alerts on this phone (removed in wave 2.2, commit `6f09e98`):** a WorkManager job polled the old server's `/api/notifications` every 15 minutes. It showed one private notification per new alert, at most 5 and then a summary. The lock screen showed only "New alert", and a tap opened the Alerts inbox. It was removed because Trace has no notifications backend, so its switch did nothing (`apps/mobile/CLAUDE.md`: no dead controls). The old QA rows 201 to 212 (permission prompt, delivery, lock screen, tap, off and disconnect, reboot, no doubles) are still a good device checklist.
- **Old web app (`../expense-tracker`):** used `web-push` (Node crypto, which does not run on Workers). It had a `notifications` collection with `type`, `title`, `body`, `meta.dedupKey`, `isRead`, a 90-day TTL and a unique dedupe index for the weekly review. Alert types were `budget_alert`, `loan_due`, `goal_reached`, `system` and `transaction`. Its spend-limit copy ("Close to your daily limit", "Over your weekly limit", the 21:00 "Today: ₹X of ₹Y" summary) is a useful reference.
- **Already decided:** `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` and `VAPID_SUBJECT` are reserved in `docs/environment.md`. ADR 0029 said "No FCM" for bill reminders. That was a placeholder until push existed. This plan asks to change it (decision D1).
- **Web app:** no service worker and no web app manifest yet. The CSP is `default-src 'self'`, which already allows a same-origin service worker.
- **Android:** `minSdk 26`, target is Flutter's default (35 or later), and WorkManager is already a dependency. `POST_NOTIFICATIONS` was removed with Alerts.

## 2. Research

### 2a. Android delivery without Google Play

| Option | How it works | Free? | Works sideloaded? | Delay and battery | Verdict |
|---|---|---|---|---|---|
| **FCM** | Google keeps one shared connection per phone. Our Worker posts to `fcm.googleapis.com/v1/projects/<id>/messages:send` | Yes. FCM is listed as "No-cost" ([Firebase pricing](https://firebase.google.com/pricing)) | Yes on phones with Google Play services. The SDK needs Play services, not Play Store distribution ([Firebase: Play services dependencies](https://firebase.google.com/docs/android/android-play-services)). Phones without Play services (Huawei, some custom ROMs) get nothing | Seconds. `HIGH` priority wakes a phone in Doze ([FCM message reference](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages)) | **Pick** |
| **UnifiedPush + ntfy** | The person installs a "distributor" app (ntfy). Our server posts encrypted Web Push to the distributor's endpoint | ntfy.sh is free with rate limits. One third-party review says 250 messages a day on the free tier (unverified) ([ntfy terms](https://docs.ntfy.sh/terms/), [ntfy FAQ](https://docs.ntfy.sh/faq/)). Self-hosting needs a server, which Cloudflare's free tier cannot run | Yes, no Google needed | Good when the distributor keeps its connection. That depends on the phone's battery settings | Not for v1: everyone has to install a second app. **Note:** UnifiedPush messages are RFC 8291 Web Push, so the web push sender (2b) serves them almost free later ([F-Droid: 5 years of UnifiedPush](https://f-droid.org/hr/2026/01/08/unifiedpush-5-years.html)) |
| **WorkManager polling** | The phone asks our API on a timer | Yes | Yes | 15-minute minimum ([Android: define work](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work)). It is pushed back further by Doze, App Standby buckets (a rarely opened app runs about once a day) and OEM battery killers. It also costs 96 requests a day per phone even when nothing is new | Rejected. The old Alerts QA allowed "15 to 20 minutes", and that was in good conditions |

**FCM from a Worker, step by step:**
- Auth: a Google service account signs a JWT with RS256. The Worker swaps it at `oauth2.googleapis.com/token` for an access token with scope `https://www.googleapis.com/auth/firebase.messaging`, valid about an hour ([FCM: authorize send requests](https://firebase.google.com/docs/cloud-messaging/auth-server)). The legacy server-key API is gone ([migrate to v1](https://firebase.google.com/docs/cloud-messaging/migrate-v1)).
- On Workers: `crypto.subtle.importKey('pkcs8', ...)` with `RSASSA-PKCS1-v1_5` / `SHA-256`, then `sign`. Workers' WebCrypto is native and much faster than JS crypto ([Workers Web Crypto](https://developers.cloudflare.com/workers/runtime-apis/web-crypto/)). Importing the key is the costly step, so do it once per isolate ([worker_jwt notes](https://docs.rs/crate/worker_jwt/0.2.0/source/README.md)). `@sagi.io/workers-jwt` does this too ([GitHub](https://github.com/sagi/workers-jwt)), but about 40 lines of our own code avoids a dependency.
- **CPU:** no published number. One RSA-2048 sign is commonly about 1 ms of native time. It happens once an hour if the access token is cached, so it is negligible. **Measure it** in `wrangler dev` before release.
- **Token caching:** cron isolates do not reliably survive between runs. Keep the access token in module memory and also in one D1 row (`push_state`). It expires within an hour, so no extra encryption is needed, but it is never logged or returned. Refresh when it has under 5 minutes left.
- **Device tokens:** store a `last_seen_at`. The app re-sends its token on every start, at most once a day. Treat tokens unseen for 30 days as stale and delete them. Android tokens expire after 270 days of inactivity. Delete a token on `UNREGISTERED` (404), and on `INVALID_ARGUMENT` (400) once the payload is known good ([FCM: manage tokens](https://firebase.google.com/docs/cloud-messaging/manage-tokens)). Retry 429 with backoff, and never ask for a quota exemption ([FCM troubleshooting](https://firebase.google.com/docs/cloud-messaging/troubleshooting)).
- **Message shape:** send a **data-only** message with `priority: HIGH` and a `ttl` (bill: 12 h, recap: 24 h). A native Kotlin `FirebaseMessagingService` builds the notification, so the app (not Google's renderer) controls lock-screen privacy, Hide balance and channels. A notification message would be auto-rendered from the payload ([FCM reference](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages)). Use `collapse_key` per type so an offline phone gets only the latest recap.
- **Client SDK:** add only `com.google.firebase:firebase-messaging` in Gradle, initialise `FirebaseApp` by hand with `FirebaseOptions` (project id, app id, sender id, API key: public values via `--dart-define`), and bridge the token to Dart with Pigeon. This skips the `firebase_messaging` Flutter plugin and its background isolate. Turn off Analytics in the Firebase project. Restrict the API key to the Android app and the FCM API. Expect roughly 1 to 2 MB more APK (estimate).

### 2b. Web Push (VAPID) from Workers

- **Library:** the Node `web-push` package fails on Workers ("crypto.createECDH is not a function"). WebCrypto options:
  - [`@pushforge/builder`](https://github.com/draphy/pushforge): zero dependencies, MIT, a Cloudflare Workers example. `buildPushHTTPRequest({ privateJWK, subscription, message })` returns `{ endpoint, headers, body }` for one `fetch` ([README](https://cdn.jsdelivr.net/npm/@pushforge/builder@2.0.4/README.md)). **Recommended**, but pin the version and read its source before adding it (no tagged releases on GitHub).
  - [`web-push-neo`](https://github.com/ryoppippi/web-push-neo): a TypeScript fork of `web-push` on WebCrypto, `aes128gcm` only. It has a small user base.
  - [`@block65/webcrypto-web-push`](https://www.npmjs.com/package/%40block65%2Fwebcrypto-web-push), [`web-push-browser`](https://cdn.jsdelivr.net/npm/web-push-browser@1.4.2/README.md), [`webpush-webcrypto`](https://github.com/rtedge-net/webpush-webcrypto) (Workers untested by its author).
- **CPU per message:** one ECDH P-256 derive, two HKDF steps and one AES-GCM encrypt (RFC 8291 `aes128gcm`), plus one ES256 VAPID signature. That is a few native operations, estimated well under 1 ms. The VAPID JWT can be reused per push-service origin for up to 24 hours. **Measure it.**
- **Payload:** encrypted end to end, so Google, Mozilla and Apple's push services cannot read it. Keep it under about 3 KB.
- **Errors:** 404 or 410 means the subscription is gone, so delete it. Handle 429 like FCM.
- **Browser support:** Chrome, Edge and Firefox (desktop and Android) are fine. Safari on macOS works. **iPhone and iPad need iOS 16.4+, the site added to the Home Screen, a manifest with `display: standalone`, and the permission asked from a tap.** Push service URLs are under `*.push.apple.com` ([WebKit: Web Push on iOS](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/)).
- **Web app work:** a tiny `sw.js` that handles only `push` and `notificationclick`, with no caching (ADR 0007 keeps the data cache in IndexedDB), plus `manifest.webmanifest`. It is not in the entry chunk, so the bundle budget does not change.

### 2c. Scheduling and limits on the free plan

| Limit (Workers Free) | Value | What it means for Trace |
|---|---|---|
| CPU per Cron Trigger run | 10 ms | Same as a request. Cap pushes per run |
| Cron Triggers per account | 5 | We use 1. Adding a second expression is fine |
| Subrequests per invocation | 50, and **D1 queries count** ("requests ... to Cloudflare services like R2, KV, or D1") | The recurring job already spends up to 40. Notifications need their own invocation |
| Requests per day | 100,000 | The cron is 48 runs a day. The inbox adds about one GET per app open |

Source: [Workers limits](https://developers.cloudflare.com/workers/platform/limits/). Changing a trigger takes up to 15 minutes to propagate. Test locally with `curl "http://localhost:8787/cdn-cgi/local/scheduled?cron=15,45+*+*+*+*"` ([Cron Triggers](https://developers.cloudflare.com/workers/configuration/cron-triggers/)).

- **Queues** are on the free plan: 10,000 operations a day and 24-hour retention ([Queues pricing](https://developers.cloudflare.com/queues/platform/pricing/)). A message costs about 3 operations (write, read, ack), so about 3,000 messages a day. **Not needed for v1.** They are the upgrade path if one cron run cannot send everything: each consumer batch gets its own CPU budget.
- **D1:** 5 million rows read a day and 50 queries per invocation (`docs/performance.md`). Section 6 has the estimates.
- **`waitUntil`:** the limits page does not say whether `waitUntil` work shares the request's CPU budget. Do not send pushes from a request handler in v1. The cron sends them.

### 2d. Android permission, channels and privacy

- **`POST_NOTIFICATIONS` (Android 13+):** notifications are off on a fresh install until granted. Ask in context, from a tap, after a short explanation. Show the explanation screen only when `shouldShowRequestPermissionRationale()` is true or before the first ask. After two denials the system stops showing the dialog, so the row has to link to system settings. Check `areNotificationsEnabled()` before relying on delivery ([Android: notification permission](https://developer.android.com/develop/ui/views/notifications/notification-permission)).
- **Channels:** one per type so the person can mute each in system settings. Importance and sound cannot be changed by the app after the channel is created. Only the name and description can change, so choose them right first time. Link to `ACTION_CHANNEL_NOTIFICATION_SETTINGS` from the app ([Android: channels](https://developer.android.com/develop/ui/views/notifications/channels)).
- **Lock screen:** set `VISIBILITY_PRIVATE` with a public version that says only "Trace" and "New alert", and set the channel's `lockscreenVisibility` to private as well, because on Android 8+ the channel setting decides ([discussion](https://github.com/Quantus-Network/quantus-apps/pull/578), [example](https://theluckystrike.github.io/privacy-tools-guide/android-notification-privacy-how-to-hide-sensitive-content-o)). This is the same rule as old QA row 203.
- **Hide balance** (phone pref `pref.hideBalance.v1`): when on, the phone drops any amount from the shown text even if the payload has one. The server does not know this pref, so the server-side "Show amounts" switch (default off) decides what leaves the server.
- **Quiet hours:** default 22:00 to 08:00 in the person's time zone. A notification due in quiet hours waits until they end. Nothing in v1 is urgent enough to break through.

### 2e. What finance apps notify, and how they avoid spam

- **Common types:** bill or payment due, budget near and over, unusual or large transaction, low balance, weekly or monthly summary, items needing review ([Quicken Simplifi: managing notifications](https://info.quicken.com/sim/managing-notifications-in-quicken-simplifi), [Monarch: budget](https://monarchmoney.com/features/budget), [MX PFM notifications](https://docs.mx.com/products/experience/pfm/notifications)).
- **Anti-spam practices:**
  - Make every notification actionable, and let people turn each type off.
  - Use thresholds and summaries instead of one alert per event ([Simplifi](https://info.quicken.com/sim/managing-notifications-in-quicken-simplifi)).
  - Cap frequency and let people customise. Lock-screen text should be able to hide personal detail ([Latinia](https://latinia.com/en/resources/how-to-prevent-push-notification-fatigue-in-banking), [Pushwoosh](https://www.pushwoosh.com/blog/push-notifications-fintech/)).
  - Back off when people ignore a type ([Built In](https://builtin.com/articles/weird-push-notification-belitsky)).
  - Ask for permission late, once the value is clear ([Toptal](https://www.toptal.com/designers/ux/push-notification-best-practices)).
- These sources are mostly vendor blogs, so use them as direction, not data.

---

## 3. Proposal: which notifications

### v1 list

| # | Type (`type`) | Trigger (cron at :15 and :45) | Default | Dedupe key | Opens |
|---|---|---|---|---|---|
| 1 | Bill due (`bill_due`) | A live, unpaused series that does not auto-post, whose `next_due` is tomorrow, sent at 09:00 local. Also on the due day if still unpaid. An auto-post series gets no reminder, because it posts itself | On | `bill:{seriesId}:{dueDate}:{t-1\|t0}` | Bills (`recurring`) |
| 2 | Budget near (`budget_near`) | This month's spend in a budget's category reaches its "Warn me at" percent (default 80) | On | `budget:{budgetId}:{month}:near` | Plan (`budgets`) |
| 3 | Budget over (`budget_over`) | Spend reaches 100% | On | `budget:{budgetId}:{month}:over` | Plan (`budgets`) |
| 4 | Payments to review (`review_waiting`) | At 20:00 local, if there are unreviewed captures newer than the last digest | On | `review:{localDate}` | Review |
| 5 | Weekly recap (`weekly_recap`) | First morning of the person's week (09:00 local, `week_starts_on`), about the week just ended, only if it had any transactions | On | `recap:{weekStart}` | Weekly recap |

Later (release 4, all off by default): large spend over a chosen amount, a card bill due soon (from ADR 0028 credit lines), and an auto-posted bill as a quiet FYI.

### Copy (plain, no blame; amounts only with "Show amounts" on)

| Type | Title | Body (amounts off) | Body (amounts on) |
|---|---|---|---|
| Bill due, day before | Rent is due tomorrow | Tap to add it or skip it. | ₹15,000 from HDFC Savings. Tap to add or skip. |
| Bill due, today | Rent is due today | Not added yet. Tap to add it or skip it. | ₹15,000, not added yet. |
| Budget near | Food budget at 82% | 18 days left in December. | ₹1,800 left for 18 days. |
| Budget over | Food budget is used up | Tap to see where it went. | Over by ₹650 this month. |
| Review | 3 payments to check | Trace wasn't sure about these. | (same) |
| Weekly recap | Your week in Trace | Spending was 12% lower than the week before. | You spent ₹8,450, 12% less than the week before. |

The rules live in one shared module (`packages/shared`, like the plan wording) so web, Android and the server use the same words. The inbox always shows the full text inside the app, where Hide balance still applies.

### Spam guards

- **Dedupe:** a unique index on `(user_id, dedupe_key)`. Insert with `on conflict do nothing`, so two overlapping runs cannot double up.
- **At most 4 pushes per person per day.** Extra rows still land in the inbox, and the next run sends one summary instead ("3 new in Trace").
- **Quiet hours** delay a push (`deliver_after`). They never drop it.
- **Stale rows are not pushed:** a bill row whose due date has passed, or a recap older than 2 days, goes to the inbox only.
- **One near and one over per budget per month.** Changing the limit does not re-send in the same month.

## 4. Proposal: delivery

| | Android | Web |
|---|---|---|
| **Pick** | FCM, data-only, native Kotlin service | Web Push, VAPID, `@pushforge/builder` |
| Good | Free, seconds, works in Doze, no second app, works sideloaded | Standard, end-to-end encrypted, no Google account, the same code later serves UnifiedPush |
| Costs | A Firebase project and a service-account key (new secret). Google can read payloads (hence amounts off). Phones without Play services get inbox only. About 1 to 2 MB of APK | A service worker and a manifest. iPhone only from the Home Screen. Each browser profile subscribes separately |
| Fallback | The inbox, refreshed on app open. UnifiedPush later if someone needs it | The inbox |

**Recommendation:** FCM for Android and Web Push for web, both behind one `sendPush(endpoint, message)` in `apps/api/src/lib/push/` with two small senders. Do not rebuild polling.

## 5. Server design

### Tables (migration 0019 or next free; all with `user_id` cascade, checked by `schema-cascade.test.ts`)

**`notifications`** (the inbox)
- `id` (UUIDv7), `user_id`, `type`, `title`, `body`, `body_with_amounts` (nullable), `target` (`budgets`, `recurring`, `review`, `weekly_recap`), `target_id` (nullable)
- `dedupe_key`, `created_at`, `read_at`, `deliver_after`, `pushed_at`, `push_state` (`pending`, `sent`, `skipped`, `failed`)
- Index unique `(user_id, dedupe_key)`. Index `(user_id, created_at desc, id)` for the inbox (keyset paging). Partial index `(deliver_after, id) where push_state = 'pending'` for the sender queue.
- Kept 90 days. The cron deletes old rows in batches of at most 200 per run.

**`push_endpoints`**
- `id`, `user_id`, `session_id` (FK to `session` with cascade, so signing out or revoking a session stops its pushes; check Better Auth's session deletion first)
- `kind` (`fcm`, `webpush`), `token` (FCM token or Web Push endpoint URL), `p256dh` and `auth` (web only), `label` ("Pixel 8", "Chrome on Mac")
- `created_at`, `last_seen_at`, `fail_count`
- Unique `(kind, token)`: a token that moves to another account is re-pointed, never shared.

**`notification_settings`** (one row per person, created on first save, defaults in code)
- One switch per type (`bill_due`, `budget_near`, `budget_over`, `review_waiting`, `weekly_recap`), all default on
- `show_amounts` (default off), `quiet_start` and `quiet_end` (minutes, default 1320 and 480)
- `last_review_digest_at`, `next_recap_at` (UTC ms, indexed, so the recap job reads only people who are due instead of scanning `user_settings`)

**`push_state`** (one row): the cached FCM access token and its expiry. It is never returned or logged.

### Cron

- `wrangler.jsonc` crons: `["*/30 * * * *", "15,45 * * * *"]`. `runScheduledJobs` branches on `controller.cron`: the first runs `recurring.post` as today, the second runs `notify.*`. Each invocation has its own 10 ms and 50-subrequest budget.
- **`notify.*` order and budget (at most 45 subrequests):**
  1. `notify.create`, about 6 queries, each a single statement that inserts with `on conflict do nothing`:
     - bills due tomorrow or today, from the `recurring_series (next_due, id)` index
     - budgets crossing a threshold, from `budgets` joined to the `category_month_totals` rollup for the current month
     - review digests, for people whose local time is 20:00 or later and who have unreviewed captures since `last_review_digest_at`
     - recaps, `next_recap_at <= now`
  2. `notify.send`: read up to 20 pending rows due now with their endpoints (1 query), the FCM token (1 query, plus 1 fetch about once an hour), one `fetch` per endpoint (cap 20), then one batch to mark `pushed_at` and delete dead endpoints.
  3. `notify.prune`: 1 query, every 6th run.
- "Local time" follows `user_settings.timezone`, the same way the recurring cron judges "due" (ADR 0029). The 30-minute grid means "09:00" lands between 09:15 and 09:44.

### API (Hono, ADR 0016 errors via `apiError()`, Bruno in `bruno/notifications/`)

| Method and path | What |
|---|---|
| `GET /api/notifications?cursor=` | Inbox, 30 a page, keyset, plus an `unread` flag (`exists`, not a count) |
| `POST /api/notifications/read` | `{ ids }` or `{ all: true }` marks read |
| `GET /api/notifications/settings`, `PATCH` | The switches, quiet hours and "Show amounts" |
| `PUT /api/notifications/endpoints` | Register or refresh this device (`kind`, `token`, keys, `label`). Idempotent. Rate limit 10 an hour per person |
| `DELETE /api/notifications/endpoints/current` | Called by the app on sign-out and when the person turns push off |
| `GET /api/notifications/vapid-key` | The public VAPID key (public by design) |
| `POST /api/notifications/test` | Sends "Notifications work" to the caller's devices. 3 an hour |

Home's existing endpoint gains one `hasUnread` boolean, so no extra request is needed (performance rule 2).

### Secrets (dotenvx, names only)

- New: `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY` (the service account's PKCS#8 PEM, newlines escaped). The account gets only the Firebase Cloud Messaging role. Rotate the key yearly and on any leak.
- Existing: `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` (P-256, as JWK or base64url) and `VAPID_SUBJECT` (a real `mailto:`, replacing `REPLACE_ME`).
- Add each to `secrets.required` in `wrangler.jsonc` in the release that uses it, and update `docs/environment.md`.
- Client values are public and not secrets: the Firebase app id, sender id and API key (Android, via `--dart-define`), and the VAPID public key.

## 6. Cost estimates (to measure in `*.d1.test.ts` with `meter()` and in `wrangler dev`)

Assume 50 people, 2 endpoints each, about 3 notifications a person a day.

| Work | CPU | D1 rows read | Subrequests |
|---|---|---|---|
| `notify.create` per run | under 1 ms (SQL does the work) | bills: rows due in a 2-day window, about 10; budgets: about 500 budgets plus their rollup rows, about 2,000; review and recap: index range reads, tens | about 6 |
| `notify.send` per run (up to 20 pushes) | about 0.2 ms per FCM send, under 1 ms per Web Push, plus 1 ms RSA once an hour | about 40 | about 23 |
| A day (48 notification runs) | well under 10 ms per run | about 100,000 (2% of 5 million) | n/a |
| Inbox GET | under 1 ms | 30 | 1 |

At 150 sends a day, each run sends about 3, so the cap of 20 has wide headroom. When one run cannot keep up (about 1,000 people), the first fix is one more cron expression and the second is Queues.

## 7. Client design

### Android (Flutter + native Kotlin)

- **Settings, "Notifications" group:**
  - A master row. Its states are "Off", "On" and "Blocked in Android settings" (the last opens system settings).
  - One switch per type, quiet hours, and "Show amounts in notifications" with a line saying that amounts pass through Google's servers.
  - "Send a test" and "Android notification settings".
  - A row is hidden when the phone cannot do push (no Play services). The inbox stays.
- **Permission flow:**
  - Never at launch. Offer it in context: after saving the first bill ("Remind me the day before?"), the first budget ("Tell me at 80%?") and from the Settings row.
  - The explanation screen comes first, then the system dialog. A denial leaves the switches off and shows the system-settings link.
  - Below Android 13 no prompt is needed.
  - Reuse the old rationale screen route (`/settings/rationale/alerts`, which now redirects to `/home`).
- **Channels:** `bills`, `budgets`, `review`, `recap`, all at default importance, private on the lock screen. They live in one channel group "Trace".
- **Receiving:**
  - The Kotlin `FirebaseMessagingService` reads the data payload (`id`, `type`, `title`, `body`, `target`, `targetId`).
  - It applies Hide balance from the existing `widget_meta` flag (as the widget worker did): with Hide balance on or unknown, it uses `body` without amounts.
  - It posts with the public version "Trace: New alert". Notification id = hash of `id`, so a re-delivery replaces instead of doubling.
  - `onNewToken` saves the token, and the app sends it on next start.
- **Tap:**
  - A `PendingIntent` to `MainActivity` with `target`. The app lock comes first, then the screen (old QA row 204). Mark the row read on open.
  - Targets map to existing routes: `budgets` goes to `/plan/budgets`, `recurring` to `/plan/recurring`, `review` to `/review`, `weekly_recap` to `/weekly-review`.
  - The server sends a target name, not a path, so each client keeps its own routes.
- **Sign-out and Disconnect:** call `DELETE /endpoints/current`, then `FirebaseMessaging.deleteToken()`, then clear the flag. A different account never receives the old account's pushes.
- **Inbox:** a list screen (`/notifications`) reached from a bell on Home's top bar, which shows a dot when `hasUnread`. It is not a fifth tab (ADR 0037). Swipe or tap marks read, and there is "Mark all read". It is cached in local storage like other lists, with empty, loading, error and offline states per `docs/guidelines/states.md`.

### Web

- **Settings, "Notifications" section:** the same switches. "Turn on for this browser" registers the service worker, calls `Notification.requestPermission()` from the click, subscribes with the VAPID key and sends `PUT /endpoints`.
  - If the permission is `denied`, show how to unblock it.
  - On iPhone outside the Home Screen, show "Add Trace to your Home Screen to get notifications".
- **Service worker (`public/sw.js`):**
  - `push`: show the notification, tag = `id`.
  - `notificationclick`: focus or open the target route. Routes: `budgets` goes to `/plan`, `recurring` to `/recurring`, `review` to `/review`, `weekly_recap` to `/weekly-review`.
  - No fetch handler and no cache.
- **Inbox:** a bell in the top bar opens a sheet (desktop) or `/notifications` (narrow), with shadcn components and tokens only.
- **Sign-out:** unsubscribe and delete the endpoint before clearing the session.

## 8. Privacy and security

- **What leaves Trace:**
  - FCM payloads are readable by Google (TLS in transit only). They carry category and bill names, and amounts only with "Show amounts" on.
  - Web Push payloads are end-to-end encrypted.
  - Release 4 can encrypt FCM payloads with the same RFC 8291 code (the phone keeps a P-256 key, and Tink's `apps-webpush` decrypts). After that, amounts are safe to send.
- **Tokens:** FCM tokens and Web Push endpoints are credentials that let a sender reach a device. Store them in D1 (encrypted at rest by Cloudflare). Never return them in API responses except to the device that owns them, and never log them (add them to the log redaction list). The FCM private key is only in the dotenvx file and the Worker secret.
- **Unsubscribe:** the switch per type, the master off, sign-out (endpoint deleted, plus the session cascade), revoking permission in the OS (the next send fails with 404 or 410 and the endpoint is deleted), and 30 days unseen (pruned).
- **Delete account (ADR 0031):** all three tables cascade from `user`, so one delete removes the inbox, the endpoints and the settings. The app also deletes its local FCM token. Nothing is left on our side. Google drops the token on its own after inactivity.
- **Logs and Sentry:** log `notify.sent` with counts only, never titles, bodies or tokens.
- **Abuse:** endpoint registration is rate limited. One person can register at most 10 endpoints (the oldest is dropped). `/test` is limited to 3 an hour.

## 9. Testing plan

- **Unit:**
  - copy builders (amounts on and off, Hide balance)
  - quiet hours and time zones (Asia/Kolkata, a DST zone)
  - the dedupe-key builder, the daily cap and summary logic
  - the target-to-route maps on web and Android, with golden tests that read the shared copy as the plan wording does
- **Crypto:**
  - Web Push encryption against the RFC 8291 Appendix A test vector
  - the VAPID JWT shape
  - an FCM JWT signed with a throwaway test key, checked with `crypto.subtle.verify`
- **D1 (`*.d1.test.ts`, `meter()`):**
  - each `notify.create` query: rows read and query count under budget
  - two overlapping runs create no duplicates
  - deleting the account leaves zero rows (extend `account-deletion.d1.test.ts`)
  - the cascade test covers the new tables
- **Sender with mocked `fetch`:** 200, 404, 410 (endpoint deleted), 400 `INVALID_ARGUMENT`, 429 (kept pending, retried next run), and an expired access token (refreshed once).
- **Local cron:** `curl "http://localhost:8787/cdn-cgi/local/scheduled?cron=15,45+*+*+*+*"`. The owner runs servers; agents verify with tests.
- **Bruno:** every endpoint in `bruno/notifications/` with docs and tests.
- **Device checklist (owner):** bring back the old QA rows 201 to 207 for FCM:
  - permission (allow, deny, deny twice)
  - delivery with the app closed and after a reboot
  - the lock screen shows only "New alert"
  - a tap with the app lock on
  - Disconnect stops pushes
  - no doubles
  - Xiaomi or Samsung battery saver on
- **Browser checklist:** Chrome desktop, Firefox, Chrome on Android, and iPhone Home Screen (iOS 16.4+): subscribe, deny, receive, click opens the right page, sign-out stops it.
- **Before ship:** run the new migration on a copy of production D1 and check Sentry after deploy (the "run on real D1" rule).

## 10. Releases

1. **Inbox and triggers (server, web, Android, no push).**
   - The three tables, `notify.create` and prune on the second cron, the inbox API, the bell and inbox on both apps, and Settings switches (quiet hours hidden until push).
   - It already gives value: "Needs you" can link to it, and the five types show up in-app.
   - New ADR: "Notifications: inbox first, FCM and Web Push".
2. **Android push.**
   - Firebase project, secrets, the FCM sender, the Kotlin service, channels, the permission flow, endpoint register and delete, and the test button.
   - Update `apps/mobile/CLAUDE.md` (permissions list: `POST_NOTIFICATIONS` back with a use) and run the "Inherited code" audit.
3. **Web push.** VAPID keys, the pushforge sender, `sw.js`, manifest, Settings section, iPhone hint.
4. **Extras.** Encrypted FCM payloads (then amounts are allowed by default), large spend, card bill due, auto-post FYI, an optional UnifiedPush endpoint kind, and backing off types the person never opens.

Each release updates `docs/features.md` (Push notifications and inbox rows), `docs/database.md`, `docs/progress.md` and Bruno in the same commit.

## 11. Open decisions for the owner

| # | Decision | Recommendation |
|---|---|---|
| D1 | Use FCM for Android? It reverses "No FCM" in ADR 0029 and adds a Google dependency (a Firebase project, a service-account key, the SDK) | **Yes.** Polling cannot be made reliable, and UnifiedPush needs a second app. Phones without Play services keep the inbox |
| D2 | Amounts in push payloads? | **Off by default** ("Show amounts" switch), until release 4 encrypts FCM payloads |
| D3 | Inbox placement | **A bell on Home's top bar** (Android) and in the web top bar, not a fifth tab. "Needs you" keeps showing review and bills |
| D4 | v1 types | **The five in section 3**, all on by default but only sent once push is allowed. Large spend later, off by default |
| D5 | Quiet hours default | **22:00 to 08:00**, editable. Delay, never drop |
| D6 | Daily push cap | **4 a day**, then one summary |
| D7 | Second cron expression (`15,45 * * * *`) instead of sharing the recurring run | **Yes.** It doubles the per-run budget at no cost |
| D8 | Web push library | **`@pushforge/builder`, pinned**, after reading its source. Fallback: write RFC 8291 ourselves (about 150 lines on WebCrypto) |
| D9 | Bring back the daily spend summary (old 21:00 "Today: ₹X of ₹Y")? | **Not in v1.** The daily amount now lives in Plan (ADR 0029 amendment). Revisit once v1 shows how much people read |
| D10 | Tie endpoints to the session (cascade) | **Yes**, if Better Auth deletes session rows on sign-out and expiry. Otherwise rely on the explicit `DELETE` plus pruning |

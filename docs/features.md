# Feature tracker

Single source of truth for scope. Each feature from the old app (`expense-tracker` and `expense-tracker-mobile`) is listed with a decision. A feature isn't carried over by default: it has to earn its place.

Status values: `proposed` (needs owner sign-off) · `planned` · `in progress` · `done` · `dropped`.

Update this file in the same commit as the work.

## Phase 1 — Core money (web and mobile)

Database tables for this phase are done ([database.md](database.md)). Feature work starts when the owner says go.

| Feature | Status | Notes |
|---|---|---|
| In-app updates (Android) | done | ADR 0023. Checks `GET /api/app/update` (latest GitHub release) at launch and on resume, at most every 12 h, and from Profile. Overview banner, update sheet, SHA-256 check, Android installer, one-time "Updated to" toast. Bruno `app/` |
| App controls (admin) | done | ADR 0020, 0021. Admins (database role, `pnpm --filter @trace/api admin:grant`) change app-wide settings in the web `/admin` area (Overview, App controls, Activity), with permission checks, origin check, conflict detection, a write limit and a permanent activity log: Android sign-in look (dark or sheet) and whether screenshots are allowed. `GET /api/config` (public), `/api/admin/*` (admin); Bruno `config/`, `admin/` |
| Logging and error tracking | done | ADR 0019. API: request id, user id, platform and version on every redacted log line; audit events for account actions; crashes to Sentry via a fetch envelope. Web and Android: Sentry behind one switchable `ErrorReporter`, crash screens with a reference, user id only. Needs the Sentry DSNs set to start sending |
| App navigation shell | done | Mobile: original tab shell (glass tab bar with scrubbing, side rail, large-title pages, New entry). Web: sidebar from 1024 px, app-style bottom tab bar below. Placeholder pages for every section |
| Privacy policy and terms (web, app) | done | `/privacy` and `/terms` on the web (`features/legal`), linked from the landing footer, the sign-in shell and sign-up ("By creating an account you agree..."); the app opens them in the browser from Settings > About and the last sign-up step. Contact is the GitHub issue tracker until a monitored email exists (`legal-info.ts`). States that you can delete your account yourself and that an anonymous outline of unreadable messages is kept (ADR 0030, 0031). Not lawyer-reviewed |
| Saves that survive a weak connection | in progress (server done) | Issue #56, ADR 0032. Server: a create sent twice (same id) returns the row, even when two tries race (never a 500); another person's id is 409; a repeated delete is a success; `X-Base-Updated-At` on a PATCH (transactions, accounts, categories, budgets, recurring) answers 409 `CONFLICT` with `current` when the row changed on another device; per-person write limits (120 a minute, capture sync 30) with 429 and `Retry-After`. Still to build: retries, "still saving", pending list, drafts and the conflict prompt on web and Android. Bruno `transactions/update-stale`, `*/delete-again` |
| API hardening | done | `nosniff` and `no-store` on every JSON answer (routes with their own caching keep it); `/api/openapi.json` only on a local API; account balances from a trigger-kept rollup (ADR 0033); capture format cap checked in one row |
| Delete account | done (web; needs a browser check) | Issue #43, ADR 0031. `POST /api/auth/delete-user` with the password: immediate and permanent, no grace period. Every table cascades from the user, so one delete removes all data (proven on a real D1). Refused for the only admin (403 `ONLY_ADMIN`). 5 tries a minute. After the delete, the person's rate-limit counters and verification rows (no foreign key) are removed too. Web: Settings > Delete account (lists what goes, password and typing DELETE, clears the cache, back to the home page). Android has its own screen. Privacy policy and terms updated (10 December 2026). Bruno `auth/delete-account/` |
| Unreadable-message formats | done (needs the phone to send `format`) | ADR 0030. For captures queued for Review the phone may send `format`, a masked template (digits as 9, amounts as `{amt}`, never the text). The server masks it again and counts it in `capture_formats` (no user link, capped at 5000 rows) with a `capture.unmatched` log line, so parsers can be improved from real failures |
| Side panel for opened items (web) | done (needs a browser check) | Issue #38. From 1280 px the item you open shows in a panel instead of a popup: Transactions and Categories beside the list (empty state when nothing is open), Accounts and Plan in place of the hero card. Under 1280 px it is the dialog or bottom sheet as before. Transactions keep the open row in the URL (`?open=`). Every form asks before unsaved edits are dropped (close, Escape, click outside, opening another item) |
| Landing page (web) | done | `/`: hero, how it works, features, privacy, call to action; light and dark (ADR 0017) |
| Sign-up, sign-in, sign-out, password reset, email verification | in progress | Better Auth email and password. API done and hardened (ADR 0014–0016; Bruno `auth/`). Web UI done (`/sign-up`, `/sign-in`, guarded `/app`). Mobile UI built (splash, first-run tour, stepped sign-up with an email-taken check at the email step via `POST /api/auth/sign-up/check-email`, sign-in, home placeholder); bundles and the API side is verified, on-device run pending (emulator image broken). **Password reset and email verification (ADR 0034):** mail goes through Gmail SMTP (app password) behind one `sendMail` in `apps/api/src/lib/mail/transport.ts`, sent after the response (waitUntil); until `GMAIL_USER` and `GMAIL_APP_PASSWORD` are set nothing is sent (`mail.not_configured`) and every answer stays the same. Reset: `POST /api/auth/request-password-reset` (same answer for unknown emails), link to web `/reset-password?token=` (1 hour, once), `POST /api/auth/reset-password` ends every session. Verification: sent on sign-up, link `/api/auth/verify-email` marks the email verified (never signs anyone in) and lands on web `/verify-email`; soft (no lockout); accounts made before it are verified (migration 0016); resend `POST /api/auth/send-verification-email` (400 `EMAIL_ALREADY_VERIFIED` once verified). Limits: 3 per 15 minutes per IP on both, plus at most one email a minute per person and kind (`RESEND_COOLDOWN_SECONDS`; a second ask answers the same and sends nothing), plus 3 emails per 15 minutes per person, plus for all of Trace 400 a UTC day (verify mails stop at 300 so resets keep 100; `mail.capped` with `scope` cooldown, person or day); sign-up 5 an hour per IP; one send gives up after 20 s (`mail.failed` `timeout`). Names over 100 characters are refused on sign-up and profile edits (400 `VALIDATION_ERROR` on `name`). Web: `/forgot-password` (link under the sign-in password), `/reset-password`, `/verify-email`, a "Verify your email" card with **Resend email** in Settings; after a send (or a 429) **Resend email** and Forgot password's **Send again** read "Resend in 0:59" and count down (Retry-After on a 429), kept across reloads in localStorage per kind and email. Bruno `auth/request-password-reset`, `auth/reset-password`, `auth/send-verification-email`, `auth/errors/reset-password-invalid-token` |
| User settings | done | Issue #17. Made with defaults at sign-up (and on first read for earlier accounts; reads never write otherwise). `GET`/`PATCH /api/settings`; currency fixed once money is in the app. Web: Settings → Currency and region. Mobile: Profile → Preferences. Every amount shows in the base currency (`setDefaultCurrency`). Bruno `settings/` |
| Credit lines (shared card limits) | done (needs a device check) | ADR 0028, issue #34. Cards that share one limit (a Mastercard and its RuPay variant) sit on one credit line: one limit, one used and one available figure, and "Credit available" counts the line once. Per card: own bill or one bill with the line. Add or edit a card: "Same limit as..." and "Bill". Web and Android; migration gives every existing card a line of its own. Accounts carry their bank (`institution`, migration 0015, filled from clear names); a card shares a limit only with a card of the same bank (400 `VALIDATION_ERROR` on `card.shareLimitWith` otherwise; a card with no bank may still share). API and shared rules done. Web: the account form has an optional, searchable Bank picker (on a new account guessed from the name until picked; a saved account's bank never changes on rename; "None or other"), and a card asks "Shares its limit with another card" (no by default; a yes lists only that bank's cards, or every card with "Pick the bank to see only its cards." when no bank is set; hidden when no card qualifies; saying no to a saved pair keeps the shared limit as the card's own); one account picker everywhere an account is chosen (type icon in the account's colour, name, "HDFC · •• 4321", balance; grouped Bank accounts, Cards, Cash and wallets, Other; search past 6 accounts); form fields have a 3:1 outline (`fieldBorder` token). Android: same bank picker, shared-limit switch and account picker (grouped, search past 6, bank and last digits on the filter pill); fields have the same 3:1 outline. Later: cash limit, the bank's available limit from SMS, link suggestions |
| Accounts | in progress | ADR 0024, issue #18. Bank, cash, wallet, savings, investment, credit card; settable opening balance; card details (network, name, last 4, limit, bill and due day); bank-message digits; archive with Undo; delete only when no live transaction uses it (exactly `hasTransactions`; its own deleted expenses and income go with it, deleted transfers stay but can't be restored onto a deleted account); drag to reorder; net worth hero with 1M/3M/1Y/All trend from daily changes. API `/api/accounts` (list, create, update, archive, reorder, net-worth, delete); Bruno `accounts/`. Web: `/accounts` (hero, totals, filters, own/owe lists, archived, add/edit dialog with card preview) and `/accounts/:id`. Mobile: Accounts tab (hero, own/owe, Lent and borrowed, Wallet pager with detail panel, Archived; long press archives with Undo; change order; pull to refresh) and the account form sheet. Phone check in Expo Go pending |
| Categories | done | Issue #19. A real table (the old app used free text and three lists). 14 expense and 2 income defaults from the old style map, made at sign-up. Add, rename, recolour, icon, archive and restore; no delete. `GET`/`POST /api/categories`, `PATCH /api/categories/{id}`. Web `/categories` (from Settings); mobile Profile → Categories. Shared `CategoryToken` in both apps. Bruno `categories/` |
| Transactions | done | Issue #20. Expense, income, transfer. `GET`/`POST /api/transactions` (keyset pages, filters by dates, type, account incl. money moved in, category, payee/note search), `GET`/`PATCH`/`DELETE /api/transactions/{id}`, `POST .../restore` (Undo). Every field editable (balances are derived; the old app locked amount, type and account). Web: `/transactions` (search, type, account, category, date filters, days with net, endless list, edit dialog) and the New entry dialog. Mobile: Transactions tab and the New entry sheet (account and date chips, big amount, keypad with shake, Spent/Received/Moved, category grid with Custom, From/To with swap, done tick, discard guard, last account remembered), delete with Undo. Bruno `transactions/` |
| Budgets | done | Issue #22. Monthly limit per spending category, "Warn me at" 50–100% (default 80), rollover of last month's leftover, Active switch (migration 0005), delete with Undo. A budget repeats into each new month until deleted (ADR 0035): the first read of the person's current month, when it has no budgets, copies the latest earlier month's (live categories only; past and future months are never written); a month whose budgets were all deleted stays empty. `GET /api/budgets?month=`, `POST`, `PATCH`/`DELETE /api/budgets/{id}`. Web `/plan` and mobile Plan: month bar, ring hero with what's left and "About ₹X a day", tiles sorted by use with the warning tick, other plans as coming soon. Overview Budgets tile shows left or over. Alerts and notifications come with push (Phase 5). Bruno `budgets/` |
| Dashboard (Overview) | done | Issue #21. `GET /api/overview`: this week and month (your week start and time zone), the same stretch last week or month, daily bars, a usual day, spending by category, the latest 3, review count, in one D1 batch. Web and mobile: "Hi, name", spending hero with Week/Month (remembered), bars you can hover or scrub, Came in / A usual day / Balance; payments to review; accounts strip; Your plan tiles; latest transactions; Spending by category. Bruno `overview/` |

## Phase 2 — Mobile capture and sync

| Feature | Status | Notes |
|---|---|---|
| Offline storage and sync | planned | local mirror of the user's rows (Flutter app); design first ([architecture](architecture.md#offline-sync)) |
| Biometric lock | planned | The Flutter app already has an app lock (local_auth); keep it |
| SMS capture | done (needs a device check) | ADR 0025. Native Kotlin in the Flutter app (`apps/mobile/android/.../capture`): SMS receiver, privacy filter ported from the old app, Keystore-encrypted outbox (30 days, 5-minute repeat check), the full parser on the phone (`packages/sms-parser-kotlin`, a Kotlin port checked against the TypeScript one) reads each message and sends batches: a confident payment (0.8 or more, rupees) is booked by the server, the rest waits in Review; offers, reminders, failed attempts and mandate or fund notices never leave the phone; plus a sync whenever the app opens. Profile → Bank messages: switches, SMS permission, "Allow restricted settings" help, notification access, bank apps, battery, Send now. Only in the APK, not Expo Go. Re-read (ADR 0027 amendment; server done, phone side in progress): after an app update the phone parses the kept text of items still in Review again and sends only the new parse to `POST /api/captures/reread`; a newer, better read replaces the stored one and goes through the same decision as sync (book it or keep waiting with the new reason), anything else is skipped. Bruno `captures/` |
| Bank-app notification capture | done (needs a device check) | Same module: `NotificationListenerService` for the picked bank apps (old list of 16), text from every notification field |
| SMS parser | done | `packages/sms-parser`: port of the old app's production parser (v6): 50 bank and app parsers, OTP/promo/reminder ignore rules, mandate and fund-house notices, confidence with auto-create at 0.8; 645 fixtures. Pure TS (Workers, tests) plus a Kotlin port in `packages/sms-parser-kotlin` that the Android app runs; every test message is exported to `packages/sms-parser/golden/parse-golden.json` and the Kotlin port must give the same answer for all of them ([README](../packages/sms-parser/README.md)) |
| Message preview and unmatched log (Android) | done (needs a device check) | Issue #33, ADR 0027. The text of a message the server queued for Review stays encrypted on the phone until the item is finished (30 days at most) and shows in the Review sheets; messages no parser format matched go to Settings > Unmatched messages (90 days, 200 at most), shared only as a masked copy by the owner. Never uploaded |
| Review inbox (reconcile) | done | ADR 0025. Web `/review` and mobile Review: "Needs review" (confirm, change category, "Always do this for {merchant}", Not mine, Mark duplicate, Confirm all) and "Couldn't match" (pick account and category to add the payment, digits remembered on the account; or discard). Badge on Transactions (web) and a card on Overview. API: `POST /api/captures/sync`, `POST /api/captures/reread`, `/api/review/*`. Bruno `review/`, `captures/` |
| Card bill payment from Review | server done (web and Android in progress) | ADR 0025 amendment. A `card_payment` message is resolved as a transfer: `POST /api/review/captures/{id}/resolve` with `type: "transfer"`, `accountId` (the bank it was paid from) and `toAccountId` (the credit card: yours, live, not archived, not the same account), no `categoryId`; the paid-from account must not be a credit card; else 400 `VALIDATION_ERROR` with issues on `accountId` / `toAccountId` / `categoryId`. `rememberDigits` saves the digits on the card. `GET /api/review` gives every `couldntMatch` item `suggestedToAccountId`: for a card payment the one live credit card whose card last 4 or saved digits match, else null. Resolve is one guarded write batch (capture still pending, then the transaction): a double tap or another device never makes two transactions; the same `transactionId` again answers the landed transaction (200), another id on a resolved message is 404 `NOT_FOUND`, a used `transactionId` is 409 `CONFLICT` and the message keeps waiting. Amount at most `AMOUNT_MAX`. Bruno `review/resolve-transfer*`, `review/errors/` |
| Categorise rules | in progress | "Always do this for {merchant}" from Review saves a rule (`category_rules`); captured payments use it. A rules manager comes later |
| Correction history | planned | Old `transaction_corrections` |

## Phase 3 — Planning

| Feature | Status | Notes |
|---|---|---|
| Credit cards and statements | planned | Card details (limit, bill and due day) are done with Accounts (ADR 0024); this adds statements, dues, pay, rewards |
| Recurring transactions and bills | done (needs a device check) | Issue #41, ADR 0029. Own table `recurring_series` (migration 0010); every N days, weeks, months or years from a start date, optional end, auto-post or wait as "Due". Posted occurrences are ordinary transactions tagged with the series and date (unique, so never twice). The 30-minute cron posts auto-post series (12 missed at most per run); `POST /api/recurring/{id}/post` and `/skip` for a tap. Web `/recurring` and Android "Bills and recurring" (Plan door), a "Due this week" card on Overview and Home with Add and Skip. The cron reads its queue in due order and judges "due" in each owner's time zone in the query (not-yet-due series are not touched); a series whose account is deleted or archived, whose category is deleted, or whose post failed 3 times in a row is marked `blocked` and stays due for a tap until edited, tapped or its account restored; at most 40 D1 queries a run. Resuming a pause restarts from the next date. A post racing a skip, pause, edit or delete is rolled back (the cron skips it, a tap gets 409 with the current series) |
| Bill reminders | planned | |
| Goals | planned | |
| Sinking funds | planned | |
| Daily and weekly spend limit | done (needs a device check) | Issue #42, ADR 0029. Two optional limits in Settings (`dailyLimit`, `weeklyLimit`, paise, null clears; migration 0009). `GET /api/overview` returns `limits.daily` and `limits.weekly` with `limit`, `spent`, `left`. Web: Settings > Spend limits, an Overview card. Android: Settings rows and a Home card |
| Loans and repayments | planned | |
| Subscription detection | planned | Derived from transactions; store only the user's decision |

## Phase 4 — Insights

| Feature | Status | Notes |
|---|---|---|
| Analytics and charts | planned | Recharts on web |
| Net worth (holdings, manual assets, daily snapshots) | planned | |
| Weekly review | done (needs a device check) | Issue #42, ADR 0029. `GET /api/insights/weekly?week=`: spent, income, change from the week before, top 5 categories, 3 biggest payments, days over the daily limit, budgets near their limit. Worked out on request, never stored. Web `/weekly-review` and an Android screen, both with a week switcher |
| Anomaly alerts | planned | |
| Cash flow forecast | planned | |
| Tax year summary | planned | |

## Phase 5 — Extras

| Feature | Status | Notes |
|---|---|---|
| Tags | planned | Join table, not an array column |
| Split transactions | planned | |
| Receipts | planned | Images in R2, metadata in D1 |
| CSV import and export | planned | |
| Push notifications | planned | Web push needs a WebCrypto library on Workers |
| In-app notification inbox | planned | |
| Multi-currency spend | planned | |
| Household sharing | planned | |
| Envelope budgeting | planned | |
| Weekly R2 backup export | planned | |
| Home-screen widgets, QR scan, voice entry, self-update | planned | Mobile extras |

## Dropped

| Feature | Why |
|---|---|
| API keys and n8n integration | Owner decision: the app signs in with a normal account; no separate API-key surface |
| Hash-chained ledger and TOTP log viewer | Heavy for a personal app; D1 Time Travel covers recovery |
| Realtime SSE and change streams | TanStack Query refetching on web and sync on mobile cover it |
| Persistent idempotency records | Client-made UUIDv7 ids make retries safe by design |
| Import locks, custom security rate limits | Replaced by D1 constraints and Better Auth's rate limit |
| Admin user panel | Not needed for now; revisit if the app gets other users |
| Account Aggregator bank link | Deferred: needs a provider whose SDK runs on Workers. Revisit after Phase 5 |

## Maintenance backlog

Dependency updates held back on purpose. Apply on `develop` and ship once compatible and tested.

| Update | Status | Why it waits |
|---|---|---|
| semantic-release 25 → 26 | planned | Untested with our release setup |
| TypeScript 6 → 7 | blocked | typescript-eslint supports TypeScript up to 6.0 |
| conventional-changelog-conventionalcommits 9 → 10 | blocked | Needs a newer changelog writer than semantic-release ships |

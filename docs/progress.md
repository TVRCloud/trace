# Progress and handoff

Where Trace stands and what's next. Written so a new Claude session (or person) can pick up the work without the old chat. Read this after `CLAUDE.md`, then the guidelines in `docs/guidelines/`.

Last updated: 2026-12-10 (delete account and unmatched-message formats on `develop`), after release **v0.11.2** (`develop` and `main` level). 2026-11-30: the owner ran the Flutter app on a phone and checked every screen's UI; no data was entered yet (adding, editing and syncing data is still untested). Before that, at v0.10.0 (`7706824`): v0.10.0 is deployed (Phase 1 money features, migrations 0004 to 0006) and the first Flutter APK is built: `trace-0.10.0-8.apk` (24 MB, build 8, above the Expo build 6, so an installed Expo app can update in place). The Flutter app has still never been run on a phone.

**Keep this file current:** update it in the same commit as any change that moves the project, and before every ship (`CLAUDE.md` rule).

## How the owner works (follow these)

- **Before every implementation:** research best practice on the web, report the plan with sources, and wait for "go". Small fixes the owner asks for directly can just be done.
- **Shipping:**
  - Work happens on `develop`.
  - "ship" means opening a PR from `develop` to `main`.
  - Merge only when the owner says "merge" (or "merge #N"), after its checks pass. Use a merge commit, never squash.
- **GitHub:** use only the personal account: `GH_TOKEN=$(gh auth token --user amegh-ts) gh ...`. Never the work account.
- **Attribution:** no Claude attribution anywhere: commits, PRs, comments.
- **Local servers:** don't start dev servers, the emulator or a browser unless the owner asks. The owner runs `pnpm dev:all`.
- **Wrangler:** only through `pnpm --filter @trace/api wrangler <args>`, with no `--` (pnpm 12 passes it on). Never bare `npx wrangler`.
- **Cost:** free tiers only. The Workers Free limit is 10 ms CPU per request.
- **Style:** replies are short and plain. UI must use tokens only. Web is fluid, with no fixed px widths. Mobile keeps the old Flutter app's layout.
- **Docs in the same commit:** update `docs/features.md`, `docs/database.md`, the ADRs and Bruno with every change.

## What's built and live

| Area | State | Where |
|---|---|---|
| Monorepo, CI, deploy, releases | Live | ADR 0001, 0011, 0013; `.github/workflows/` |
| Auth (email + password), hardened sessions | Live | ADR 0014–0016; Bruno `auth/` |
| Web landing, sign-in/up, navigation shell | Live | `apps/web` |
| Mobile (Flutter, ADR 0026): splash, tour, sign-in/up (two looks, admin switch), Overview, Transactions, Accounts, Budgets, credit cards, Review, Settings and categories, in-app update | Shipped in v0.10.0; never run on a phone | `apps/mobile` |
| Squircle corners (web CSS; mobile has its own Flutter shapes) | Done | `docs/guidelines/design.md` |
| Logging, audit events, Sentry (api, web) | Live for api and web. Android: `sentry_flutter` built in, awaiting the first phone test (item 0d) | ADR 0019 |
| App controls (sign-in look, screenshots) | Live | ADR 0020 |
| Admin area (role in DB, permissions, users list, activity log) | Live | ADR 0021, `docs/admin.md` |
| Android release APK after each app-changing release, or by hand | Live | ADR 0022, `.github/workflows/android.yml` |
| In-app updates from GitHub releases | Live in the APK | ADR 0023 |
| Accounts (#18): six types, card details, match digits, archive, delete when unused, reorder, net worth trend | On `develop`, web and mobile | ADR 0024, Bruno `accounts/` |
| Settings (#17), categories (#19), transactions and New entry (#20), Overview (#21), budgets (#22) | On `develop`, web and mobile | `docs/features.md`; Bruno `settings/`, `categories/`, `transactions/`, `overview/`, `budgets/` |
| Review inbox and capture sync API (#25, server side) | On `develop`: `POST /api/captures/sync`, `/api/review/*`, web and mobile Review screens | ADR 0025, Bruno `review/` |
| SMS parser (#24) | On `develop`: v6 port, 645 fixtures; Kotlin port in `packages/sms-parser-kotlin` (all 2837 golden cases equal to the TypeScript answers) now runs in the Android app's capture upload, so confident payments auto-create | `packages/sms-parser`, `packages/sms-parser-kotlin` |
| UI states guideline (empty, loading, error, offline...) | Written; applied as pages get built | `docs/guidelines/states.md` |

Not yet checked by hand: none of the Phase 1 screens have been opened in a browser or on a phone yet, and Bruno hasn't run against them. The native capture module (#25) is written but has never been compiled or run on a device.

## Production

- **Web:** https://app.trace-money.workers.dev
- **API:** https://api.trace-money.workers.dev
- **Database:** Cloudflare D1 `trace-db`. View it in the Cloudflare dashboard → D1 → Console, or take a read-only snapshot for DBeaver (`wrangler d1 export`, then delete the copy afterwards).
- **Admins:** `pnpm --filter @trace/api admin:grant <email> --remote` (or `admin:revoke`). The owner's account is admin.
- **Sentry:** org `trace-u6`, projects `trace-api`, `trace-web`, `trace-android`, with IP storage off and scrubbing on.
- **APK:** attached to GitHub releases as `trace-<version>-<versionCode>.apk`. First one: v0.8.0, build 6.

## Secrets (names only; never put values in files or chat)

- **GitHub `production` environment:**
  - `CLOUDFLARE_API_TOKEN`
  - `DOTENV_PRIVATE_KEY_PRODUCTION`
  - `SENTRY_AUTH_TOKEN`
  - `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`
- **Android signing key backup:** on the owner's Mac at `~/Documents/trace-android-signing/`, outside the repo. Losing it means users can't update.
- **Env files:** encrypted with dotenvx (`docs/environment.md`). Never commit `.env.keys`.

## Open items and next steps

0000000000. **HDFC credit card on UPI (on `develop`, not shipped):** "Txn Rs.40.00 On HDFC Bank Card 1234 At *9978@ybl by UPI <ref> On 10-12" went to Review as "Couldn't find an amount" (13 such messages on production, 1 to 10 Dec, before v0.17.0 saved formats). The HDFC parser (TS and Kotlin) now reads it as a confident card expense with the UPI ref and no merchant (the bank masks the payee's UPI id); parser version 7. Items already waiting in Review are not re-read: resolve them by hand.

000000000. **Banks on accounts, same-bank shared limits, one account picker, visible field outlines (on `develop`, not shipped, nothing seen in a browser or on a phone yet):** accounts carry `institution` (a bank id from `packages/shared/src/institutions.ts`, mirrored in `apps/mobile/lib/core/institutions.dart`; `institutions_test.dart` fails when they drift). A card shares a limit only with a card of the same bank (null on either side allowed). Web and Android: optional searchable Bank picker guessed from the name until picked; "Shares its limit with another card" yes/no listing only same-bank cards; one account picker everywhere (icon in the account colour, name, "HDFC · •• 4321", balance, grouped by type, search past 6); `fieldBorder` `#7E7E84` light / `#77777D` dark, at least 3:1 on bg, card and card2 (contrast tests on both).
   - **Migration at deploy:** 0015 adds `accounts.institution` and fills it from whole words in the name (hdfc, icici, sbi, axis, kotak, idfc, indusind, amex or "american express", hsbc), then clears the bank on any existing shared line whose cards would end up with different banks. A local D1 that applied the earlier draft of 0015 keeps its old fill (harmless; re-run `db:migrate:local` on a fresh local DB to see the final one). After deploy run `select institution, count(*) from accounts group by institution` on production and check Sentry.
   - **To check by hand:** add an HDFC card and confirm only HDFC cards (and old cards with no bank) are offered for a shared limit; the picker in light, dark and at 200% text on a phone; field outlines on every form.
   - **Open:** Accounts page rows do not show the bank yet; the bank list has no logos. Accepted: the bank check runs before the write batch, so two of the owner's devices changing one pair at the same moment could make a mixed-bank line (ADR 0028 amendment).

00000000. **Audit batch: states, weak-network saves (#56), cost, security (on `develop`, not shipped, nothing seen in a browser or on a phone yet):** four read-only audits (security, traffic, web states, Android states) and their fixes.
   - **Migrations at deploy:** 0014 (`recurring_series.fail_count`), 0012 (`account_balances`, `recurring_series.blocked_reason`, cron index on `(next_due, id)`) and 0013 (balance triggers on `transactions` plus a one-time backfill that reads every transaction). **Checked 2026-12-10 on a copy of the production data:** 0011 to 0014 apply cleanly after 0010 and every account's rollup matches a full recount (0 mismatches). Still after deploy check `select count(*) from account_balances` equals the number of accounts, compare a few balances with the old sum, and check Sentry. A migration that rebuilds `transactions` must recreate the triggers (`account-balances.d1.test.ts` fails otherwise). ADR 0033. **Checked on production D1 (2026-12-10):** `changes()` carries across the statements of one request, so `GUARD_MISSED` raises `malformed JSON` on a miss and stays quiet on a hit.
   - **Saves (ADR 0032):** repeated creates return the row, repeated deletes succeed, edits send `X-Base-Updated-At` and get 409 `CONFLICT` with `current`; 120 writes and 30 capture syncs a minute per person (429 with `Retry-After`; watch `rate_limit.hit`). Web and Android retry with the same request, say "Weak connection, still saving…", queue what still fails (Android: encrypted native file plus a WorkManager job; web: localStorage, plain text, per user, wiped on sign-out, account delete, session end and another user signing in; 429 and 5xx retried with Retry-After or backoff, dependents fail together), keep drafts and show "Changed on another device".
   - **Open:** web sign-out drops saves still waiting without asking; web drafts come back only when the form is reopened; on Android drafts exist only for the transaction sheet and "tap to fix" reopens only transactions; "Sending…" is a banner on Android, not a mark on list rows; settings have no conflict check; recurring Skip is not retried; a start-up with a dead session still wipes Android's pending saves; the Android background job stops on a 401 until the next launch; toasts are top-centre on web while states.md says bottom-right; the Review list's first skeleton has no delay; the web account form's type and colour pickers cannot take error focus.
   - **To check by hand:** DevTools "Slow 3G" and "Offline" on web (add an expense, banner, pending row, reload with a draft), an expired session on web and Android, the Android re-auth sheet and offline banner (not rendered), the real `session_data` Set-Cookie size, the WorkManager send, the crash screen in a release build (Sentry `reference` tag), qa-matrix rows 278 to 290.
   - **Cost after the fixes (measured on local D1, 3,000 transactions):** balances 6,002 rows to 9, settings 3,004 to 2 (no write on GET), one account the whole list to 2, the format cap check 5,000 to 1. Android resume refreshes at most every 90 s after a real return; config fetched once per 5 minutes. Still open from the traffic audit: web Overview makes several requests (bundle account balances and bills due into `/api/overview`), no web persisted cache, a text search with no date range scans the whole history.
   - **Security audit (no Critical or High):** fixed: query-error params out of logs and Sentry, outline masking for every script and every non-vocabulary word, anonymous outline log lines, per-person write limits, `nosniff` and `no-store`, `openapi.json` hidden in production, leftover Android `<queries>`. Still open: PBKDF2 60k iterations, update checksum skipped when GitHub gives no digest, revocation reaches the fast session check within 5 minutes, `admin:revoke` by hand can still remove the last admin, web pending saves and drafts are plain text in localStorage while signed in, `use-last-account` keeps an account id under a fixed key. Fixed after review: the only-admin race (step-down guard), account and category conflicts (guard in the UPDATE, `GUARD_MISSED` rollback), edits write only the fields sent, recurring posts racing a skip or pause roll back, the cron blocks only after 3 failures, Android pending list never overwritten after a failed read, web pending-save merge and backoff bugs.
0000000. **Delete account (#43, ADR 0031) and unmatched-message formats (ADR 0030), on `develop`, not shipped:** migration 0011 (`capture_formats`) runs at deploy. Delete is immediate and permanent: `POST /api/auth/delete-user` with the password, one `delete from user` cascades (proven on a real local D1; `schema-cascade.test.ts` guards future tables), the only admin is refused, 5 tries a minute. Web: Settings > Delete account (not seen in a browser yet). Android has its own screen (mobile agent). Legal pages bumped to 10 December 2026 (self-serve delete, the anonymous format outline). **To do:** (1) tell existing users about the privacy policy change and the new delete option (a notice in the apps; not built); (2) done: the phone sends a masked `format` for messages it cannot read (`MessageFormat.kt`); (3) after deploy: run Bruno `auth/delete-account` on Local, check Sentry, and after the first phone sends formats read them with `pnpm --filter @trace/api wrangler d1 execute DB --remote --command "select reason,sender,format,count from capture_formats order by count desc limit 50"`; (4) `CONTACT_URL` is still the GitHub tracker (owner's call for now); (5) a deleted person's old session cookie passes the fast check for up to 5 minutes but cannot write (foreign key).
000000. **Spend limits, weekly review, recurring (issues #41, #42, ADR 0029, on `develop`, not shipped):** migrations 0009 (limits) and 0010 (recurring series) run at deploy. The cron now posts auto-post series every 30 minutes. Not seen on a phone or in a browser yet. Open: (1) "today" on the web and Android is the device day while the server judges due in the person's time zone, so near midnight a bill can look due slightly early or late (fix: return `today` from `GET /api/recurring`); (2) a skip, pause or delete landing between the cron's read and its write can still post that one occurrence (the insert is not guarded by the series state); (3) a cron-posted transaction does not refresh an open app until it next refetches; (4) deleting an account that a live series uses is not refused (the cron stops posting to it and the series stays due); (5) a "missed bill" history is not kept (ADR 0029).

00000. **Side panel instead of popups on wide web windows (issue #38, on `develop`, not shipped, not seen in a browser yet):** from 1280 px the opened item shows in a panel: beside the list for Transactions (`?open=<id>` in the URL) and Categories, in place of the hero card for Accounts and Plan. Narrower windows keep the dialog (bottom sheet on a phone). Shared pieces: `components/layout/{master-detail,detail-panel,detail-dialog,discard-notice}.tsx`, `hooks/use-close-guard.ts`. Kept as dialogs: New entry (opens from anywhere) and the confirm dialogs. Every form (Transactions, Categories, Accounts, Plan) asks "Your edits will be lost" before the close button, Escape, a click outside or opening another item leaves it (`hooks/use-unsaved-gate.ts`, `use-report-dirty.ts`). Open: widening the window past 1280 px, or browser back or forward, with a form open drops its edits; a panel for the account detail page and the Review inbox; a check at 1280 to 1440 px.

0000. **Credit lines (issue #34, on `develop`, not shipped):** cards that share one limit sit on one credit line (ADR 0028): one limit, one used and one available figure, "Credit available" counts the line once; per card an own bill or one bill with the line. Migrations 0007 and 0008 give every existing card a line of its own: **verified on a real local D1 with old-shape data** (`credit-lines.d1.test.ts`); still to run on the production D1 at deploy, then check Sentry. Web and Android forms ask "Same limit as..." and "Bill". To check on a phone and in a browser: add a Mastercard and its RuPay variant on one limit and look at the Credit cards screen and Accounts totals. Next phases: cash limit, the bank's available limit from SMS (the parser already reads it; the capture sync drops it), link suggestions. Known and accepted: a form open on a stale copy can write back an older limit or bill day for the line (one person, rare); a card deleted in the moment another card joins it fails with a server error instead of a field message.
000. **Messages kept on the phone (issue #33, on `develop`, not shipped):** Review sheets show the message behind an item (kept encrypted on the phone until the item is finished, 30 days at most) and Settings > Unmatched messages lists messages no parser format matched (90 days, 200 at most; Share sends a masked copy). ADR 0027. Room database goes to version 2 (`MIGRATION_1_2`): **check the first start after updating over v0.12.0 on a phone** (qa-matrix 272), and check a real unreadable message end to end (270, 271). Web Review page fixed (styled selects, amount field when none was read, add-an-account step; `NativeSelect`). Root README rewritten. Open: the web cannot show the message (it lives on the phone only); masking is pattern based; the Room migration has no instrumented test (check on a phone); if the wipe after resolving fails the text stays until the 30-day limit.
00. **Web polish (issue #31, shipped in v0.12.0):** unslop pass on the web: one shared `HeroSurface`, flat logo and avatars, no colour washes or glows outside the hero, type weight 600 and zero tracking on small text, landing hero trimmed (no badge, no second button, no floating card), `transition-all` removed. Owner to check light and dark at 360, 1024 and 1440 px before ship. Lint no longer fails on Gradle `build/` output or on the Node globals in `packages/sms-parser/scripts`.
0. **Flutter app on a phone:** UI of every screen checked on a phone by the owner (2026-11-30). Still to test with data, when the owner is ready: the conversion has only been checked by `flutter analyze`, `flutter test` and Kotlin unit tests. Before "ship": build a debug APK against the local API (`flutter run --dart-define=API_URL=http://10.0.2.2:8787`), sign in, and walk Overview, Transactions (add, edit, delete, undo), Accounts, Budgets, credit cards, Review, Settings, categories, sign out. Then run the Bruno folders on Local. The first Flutter release build ran green (v0.10.0). Install `trace-0.10.0-8.apk` (or update from the Expo app through Check for updates) and walk the screens.
0a. **Privacy policy and terms (on `develop`, not shipped):** web pages `/privacy` and `/terms` (`apps/web/src/features/legal`), linked from the web footer, sign-in and sign-up, and from the app (Settings > About, last sign-up step; `url_launcher`). Open: the contact is the GitHub issue tracker (swap `CONTACT_URL` for a monitored email); the text is not lawyer-reviewed; the app does not yet tell existing users the policy changed.
0b. **Package id (changed 2026-12-01):** the application id is now `app.tracemoney.android` (was `com.trace.app`) so the app can be registered with Google's Android developer verification (limited distribution account, Play Protect warning). It installs as a separate app: **install the first APK by hand, sign in again, uninstall the old Trace**; in-app updates work from then on. Kotlin package and `namespace` stay `com.trace.app` on purpose. The package is registered as a draft in the Android Developer Console; add the release key (the certificate of the CI upload key, SHA-256 `0ccc320c...97ee`) to finish. Check on a phone: install, capture, widgets, update.
0c. **Removed for lack of a Trace backend** (come back as each backend ships, in this order of likely value): recurring and subscriptions, bills, goals, loans, envelopes, tax, forecast, net worth page, investments, sinking funds, analytics, weekly review, rules (auto-category), notifications and phone alerts, Left today and Spent widgets, spend limit and streak, CSV export and import, backup, household, bank sync, Munshi. The old code is in git history (commit before `f58da24`) and in `../expense-tracker-mobile`.
0e. **Mobile audit findings still open** (from the first pass, see `apps/mobile/CLAUDE.md` "Inherited code"): (1) dead Kotlin and layouts of removed features (Munshi, Spent, Left today widgets, the alerts and widget refresh code behind `LegacyBackend.AVAILABLE = false`): delete or rebuild when the backend exists; (2) R8 `mapping.txt` is not uploaded to Sentry; (3) about 19 Dart packages have newer versions (mostly minor); (4) a build warning about a missing CupertinoIcons font; (5) no pub advisory check in CI yet. Done in the first pass: screenshots control honoured, dead Alerts switch hidden, admin options removed.
0d. **Sentry for Android (built, not yet proven):** `sentry_flutter` is in the app and CI uploads Dart symbols. The app has no admin or test-error row (admin is web only). Proof: a real crash from the release APK, or one temporary release-only trigger that is removed again; then `sentry issue list trace-u6/trace-android` must show it with a readable stack. R8 mapping for Kotlin frames is not uploaded yet.
1. **Check on a phone:** see 0.
2. **First real in-app update:** the next app-changing release will be the first time the update flow (download, check, install) runs for real. Watch it.
3. **Responsive pass (mobile):** (Flutter app: layouts are already tested at 200% text; this item is mostly resolved, confirm on a phone)  write "no fixed widths" rules into `design.md` and fix the fixed-width decorative pieces (spend card, donut, onboarding visuals). The owner asked for this; it waits until the screens are confirmed good.
4. **Sentry end-to-end test:** never done. The owner chose to rely on real errors. If wanted: a temporary admin-only test endpoint, confirm the error in Sentry, then remove the endpoint.
5. **Phase 1 issues:** #17–#24 are built on `develop` (#23 is answered by ADR 0025: sideloaded APK keeps SMS capture). #25 has its server side and Review screens; the phone's capture module is item 0b. Close the issues after the ship.
5b. **Security headers (new, unverified in production):** `apps/web/public/_headers` sets CSP, frame-ancestors, nosniff, referrer, permissions and HSTS for the static web app. After the first deploy, open the site, check the browser console for CSP violations (fonts, Sentry, sign-in) and `curl -I` for the headers. The CSP hash covers the inline theme script in `index.html`; `security-headers.test.ts` fails if the script changes without updating the hash. From the 2026-11-29 security audit, still open: PBKDF2 is 60k iterations (ADR 0009 tradeoff, no rehash on login), no rate limit outside auth, add a `Sec-Fetch-Site` check to `rejectCrossOrigin`, update checksum is skipped when GitHub gives no digest.
6. **Later:**
   - forgot password (needs an email provider);
   - Google sign-in and passkeys;
   - Play Store build (AAB, without the self-updater);
   - optional GitHub tag protection for `v*`.

## Gotchas learned the hard way

- **Web layout:** a grid with only breakpoint columns needs `grid-cols-1`, and a CSS variable never goes in an SVG attribute (design.md, section 6).
- **Updates:** `GET /api/app/update` offers the newest release that has an APK (web-only releases build none); it reads the 20 newest releases, not `releases/latest`.

- **D1:** at most 100 bound values per statement (seed category rows in chunks), and no raw `db.all/get/run` inside `db.batch` (use `Promise.all` for reads). Both broke v0.10.0 in production; Sentry showed them within minutes. Check Sentry after every deploy: `sentry issue list trace-u6/trace-api --period 1d`.
- **Hono client headers:** extra headers go in `createApiClient`'s third argument, never in the `RequestInit`. `init.headers` replaces Hono's own headers, drops `Content-Type: application/json`, and the API's JSON-only write guards then refuse every write (web writes were all broken from v0.7.0 to v0.11.1 because of this). `packages/api-client/src/index.test.ts` covers it.
- **R2:** not used. No binding exists; receipts and weekly backup are only planned.

- **Flutter app auth:** the API strips the session token from JSON bodies, so the app takes the session cookie from `Set-Cookie`, stores it as the native "credential" string and sends it as `Cookie` with `expo-origin: trace://` (Better Auth's Expo plugin is what makes the API accept a non-browser origin; do not remove it from `apps/api` while the app depends on it).
- **Two languages:** the Dart clients in `apps/mobile/lib/core/api/` mirror the API by hand. Change an endpoint shape and the Dart client and its tests in the same change.
- **pnpm blocks install scripts** (`allowBuilds`). `@sentry/cli` has no binary in the repo, so CI downloads the pinned, checksum-verified sentry-cli binary.
- **Shared queries:** data queries (accounts, categories, settings, transactions) live in each app's `lib/`, because features can't import each other.
- **`@trace/shared`:** import its root only where zod is fine. In the web's first-load code, use the subpath exports (`@trace/shared/telemetry`, `@trace/shared/admin`) to keep the bundle small.
- **Hono route chains:** `.use()` returns a plain Hono and loses OpenAPI types. Register middleware on the router first, then chain `.openapi()`.
- **CI runs** on PRs and `main` only (not `develop` pushes). Run `pnpm check` locally before every commit.

## Where things are

- **Rules:**
  - `CLAUDE.md`
  - `docs/guidelines/` (design, states, structure, coding)
  - `docs/conventions.md`
- **Decisions:** `docs/adr/` (0001–0031)
- **Feature tracker:** `docs/features.md`
- **Database:** `docs/database.md`
- **Admin guide:** `docs/admin.md`
- **API requests:** `bruno/` (auth, config, admin, app, accounts, settings, categories, transactions, overview, budgets, review, auth/delete-account)
- **Old apps** (behaviour reference only, don't copy structure): `../expense-tracker`, `../expense-tracker-mobile`

## On-device SMS parser (Kotlin port)

- `packages/sms-parser-kotlin` is a plain JVM Kotlin library (own Gradle wrapper) that the Android app builds through a composite `includeBuild` (`apps/mobile/android/settings.gradle.kts`, dependency `com.trace:sms-parser`). The golden file `packages/sms-parser/golden/parse-golden.json` (made by `pnpm --filter @trace/sms-parser golden`; `pnpm test` fails if it is stale) holds every message the TS tests parse with the TS answer; CI runs `./gradlew test` there. After changing the TS parser: regenerate the golden file, then port the change until the Kotlin test passes.
- Upload (`capture/Upload.kt`): `CaptureParsing` parses each outbox row (SMS by sender header, notification by app package). Money goes up with parserId, version 6, fields and confidence; not-a-payment results (offer, reminder, failed attempt, mandate or fund notice) stay on the phone and show in the capture log as ignored; a loan EMI goes up at 0.5 (Review).
- **Open:** not yet run on a real phone. Android's regex engine (ICU) differs from the JVM's: run the capture flow on a device (qa-matrix) and check a few real bank messages auto-create. Server-side `captures.parse` has no kinds for mandates or funds: they are dropped on the phone for now.

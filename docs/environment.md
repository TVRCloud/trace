# Environment and secrets

Env files are encrypted with [dotenvx](https://dotenvx.com) and committed to git. Only the private keys stay out of git.

The maintainer holds the keys. Contributors don't need them: set your own `BETTER_AUTH_SECRET` and `BETTER_AUTH_URL` in the terminal and run `pnpm dev --env-mode=loose` ([CONTRIBUTING.md](../CONTRIBUTING.md#set-up)). Values already in the environment win over the encrypted file.

## Files

| File | Committed | What |
|---|---|---|
| `apps/api/.env.dev` | Yes, encrypted | Secrets for local `wrangler dev` |
| `apps/api/.env.production` | Yes, encrypted | Production secrets, uploaded to Cloudflare on deploy |
| `apps/api/.env.keys` | **Never** (gitignored) | Private keys for dev and production (one per file) |

## Variables

| Name | App | In use | Notes |
|---|---|---|---|
| `BETTER_AUTH_SECRET` | api | yes | Random, different per environment |
| `BETTER_AUTH_URL` | api | yes | Public URL users open. Dev: `http://localhost:5173` (Vite, which forwards `/api` to the Worker). Production: `https://app.trace-money.workers.dev` (the `app` Worker) |
| `CAPTURE_ENCRYPTION_KEY` | api | Phase 2 | 32 random bytes, base64. Encrypts captured SMS text |
| `GMAIL_USER` | api | password reset, email verification (ADR 0034) | The Gmail address mail is sent from (full address). Optional: unset, nothing is sent and the API logs `mail.not_configured` |
| `GMAIL_APP_PASSWORD` | api | same | That account's 16-character app password (Google Account > Security > 2-Step Verification on > App passwords). Spaces are ignored. Never the account's own password |
| `MAIL_FROM_NAME` | api | same | Optional sender name in the inbox; default `Trace` |
| `SENTRY_DSN` | api | yes (ADR 0019) | API error tracking, Sentry project `trace-api` (org `trace-u6`). Set in `.env.production` only; not loaded by local `wrangler dev`, so development sends nothing |
| `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY` | api | Android push (ADR 0038, release 2) | The Firebase project id and the service account's email and PKCS#8 private key (newlines stored as `\n` or real; both are read). Optional in `Env` and not in `secrets.required`: any unset and nothing is pushed (rows wait, then expire after two days; `POST /api/notifications/test` answers 503 `PUSH_NOT_CONFIGURED`). The service account needs only the Firebase Cloud Messaging role |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` | api | Phase 5 | P-256 key pair for web push, generated per environment |
| `VAPID_SUBJECT` | api | Phase 5 | `mailto:` contact for push services; `REPLACE_ME` for now |
| `VITE_SENTRY_DSN` | web | yes (ADR 0019) | Web error tracking, Sentry project `trace-web`, in `apps/web/.env.production` (plain). Empty turns it off. Public by design |
| `API_URL` | mobile | yes | Not an env file: a build setting, `flutter run --dart-define=API_URL=http://10.0.2.2:8787` (`10.0.2.2` is the computer from the Android emulator; on a real phone use its LAN IP). Release builds default to production. Public by design |

The web app calls `/api` on its own origin; its only env value is the public Sentry DSN. Production: web app `https://app.trace-money.workers.dev`, API `https://api.trace-money.workers.dev` (Trace account subdomain `trace-money`). Only keys listed in `secrets.required` in `wrangler.jsonc` are loaded by Wrangler; add a key there when its feature ships.

Each value in an env file looks like `KEY=encrypted:...`. The `DOTENV_PUBLIC_KEY_*` line at the top is public: anyone can add or change a value, but only a private key holder can read one.

Web and mobile have no secrets. Anything shipped in a client bundle (`VITE_*`, `--dart-define`) is public by design.

## Scheduled runs (Cron Triggers)

No secrets, but three expressions in `apps/api/wrangler.jsonc` (`triggers.crons`), each its own invocation with its own CPU and query budget on the free plan: `*/30 * * * *` runs the recurring jobs (`jobs/index.ts`, `postDueSeries`), `15,45 * * * *` makes the notifications (`createNotifications`; `NOTIFY_CRON` in `modules/notifications/notifications.cron.ts` must equal it, because `runScheduledJobs` branches on `controller.cron`). The notifications job looks at no more than 40 time zones per kind per run (`NOTIFY_ZONES_MAX`), in turns: the start moves by 40 every 30 minutes from the run's time, so no cursor is stored and with Z zones every one is served within ceil(Z/40)+1 runs (a `notifications.zones_rotated` warning in the logs says more than 40 are in use). Each run also prunes one 400-row window of the `notifications` table and push devices unseen for 30 days. Pushes go out from their own run, `* * * * *` (`PUSH_CRON`, `sendNotifications`), every minute, so a push leaves within about a minute and the create run and the send run never touch the same rows; each run has its own 50-subrequest budget and the send run plans within 45 (D1 queries and fetches both count). A minute with nothing due costs one D1 query (two every tenth minute, for the sweep of rows whose device is gone) and no token read or fetch. Workers Free allows 5 cron triggers per account; the app uses 3. A changed trigger takes up to 15 minutes to propagate. Try one locally with `curl "http://localhost:8787/cdn-cgi/handler/scheduled?cron=15,45+*+*+*+*"` (the owner runs servers).

## How the API gets its secrets

The Worker never decrypts anything, so there's no runtime cost:
- **Local dev:** `pnpm --filter @trace/api dev` runs `dotenvx run -f .env.dev -- wrangler dev` with `CLOUDFLARE_INCLUDE_PROCESS_ENV=true`, so Wrangler reads the decrypted values from the process environment.
- **Production:** the Deploy workflow decrypts `.env.production` into a temporary JSON file and runs `wrangler deploy --secrets-file`, so code and secrets go live together. The file is deleted at the end of the job.

## Cloudflare login (this repo only)

Trace has its own Cloudflare account. Its Wrangler login is stored inside the repo in `.cloudflare/` (gitignored), not in the global Wrangler config, so other projects on the machine keep their own login.

- Every Wrangler script in `apps/api/package.json` sets `XDG_CONFIG_HOME` to `.cloudflare/`.
- Log in once: `pnpm --filter @trace/api cf:login`. Check: `pnpm --filter @trace/api cf:whoami`.
- Ad-hoc commands: `pnpm --filter @trace/api wrangler <args>` (no `--`: pnpm 12 would pass it to Wrangler, which then fails). Never run a bare `npx wrangler` or global `wrangler` for Trace: it would use the global login and another account.

## GitHub settings for deploys

Stored in the GitHub environment **production**, which only `main` can deploy to:

| Name | Kind | What |
|---|---|---|
| `CLOUDFLARE_API_TOKEN` | secret | Token with Workers Scripts Edit, D1 Edit, Account Settings Read |
| `DOTENV_PRIVATE_KEY_PRODUCTION` | secret | From `apps/api/.env.keys` |
| `ANDROID_KEYSTORE_BASE64` | secret | The Android upload key (PKCS12), base64 (ADR 0022). Backup kept offline by the owner; losing it means users can't update |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD` | secret | Its passwords |
| `ANDROID_KEY_ALIAS` | secret | `upload` |
| `SENTRY_AUTH_TOKEN` | secret | Sentry organization token (CI scope) for uploading web source maps in the deploy. Production environment only: never in env files or develop. Without it the deploy skips the upload |
| `CLOUDFLARE_ACCOUNT_ID` | variable | Not secret |
| `PRODUCTION_URL` | variable | The Worker URL, shown on each deployment |

`wrangler.jsonc` lists the required secrets under `secrets.required`, so a missing one fails fast.

## Common tasks

```sh
# Add or change a secret (encrypts in place; needs no private key)
pnpm exec dotenvx set NAME value -f apps/api/.env.dev

# Read one (needs .env.keys)
pnpm exec dotenvx get NAME -f apps/api/.env.dev

# Encrypt a new plaintext file
pnpm exec dotenvx encrypt -f apps/api/.env.production
```

## Turning on email (Gmail)

Password reset and verification email go out through Gmail SMTP (ADR 0034). Until both keys are set, the flows still answer normally and nothing is sent.

1. On the Gmail account that will send (a dedicated one is best): turn on 2-Step Verification, then create an app password named Trace at https://myaccount.google.com/apppasswords.
2. Store both keys, encrypted (needs no private key). `read -s` keeps the password out of shell history and the terminal:

```sh
pnpm exec dotenvx set GMAIL_USER "<sender>@gmail.com" -f apps/api/.env.production
read -rs GMAIL_PW && pnpm exec dotenvx set GMAIL_APP_PASSWORD "$GMAIL_PW" -f apps/api/.env.production; unset GMAIL_PW
# Same two lines with -f apps/api/.env.dev to send from local development too.
```

3. Production picks them up on the next deploy (the deploy uploads every key in `.env.production`). Check the API logs for `mail.sent` after a test reset; `mail.failed` with `errorClass: "auth"` means a wrong app password.
4. Local `wrangler dev` loads only keys in `secrets.required`. To send mail locally, set them in `.env.dev` and add `GMAIL_USER` and `GMAIL_APP_PASSWORD` to `secrets.required` in `apps/api/wrangler.jsonc` (only once both env files hold them, since a required key that's missing fails the deploy).

Gmail allows about 500 messages a day. To rotate the app password: revoke it in the Google account, create a new one, and run step 2 again.

## Cloudflare logs

Both Workers keep Workers Logs on (`observability.enabled`) for `console` and error output, and turn the automatic per-request invocation log off (`observability.logs.invocation_logs: false` in `apps/api/wrangler.jsonc` and `apps/web/wrangler.jsonc`). Request context already rides on every app log line (ADR 0019), so the invocation log only used up the free log quota.

## Rules

- **Back up `.env.keys`** in a password manager. If it's lost, the encrypted files can't be read and every secret must be recreated.
- `pnpm check:env` (also run in CI) fails if any committed `.env*` file holds a plaintext value. Public `VITE_*` and `--dart-define` values are allowed in plain text.
- Don't run `dotenvx protect`. It installs git filters into your **global** git config, which affects every repo on the machine.
- The repo is public, so the encrypted files are public too. If a private key ever leaks, rotate every secret in that file. Git history can't be cleaned of the old values.
- Use a separate key per environment (dev, production), so a leaked dev key exposes nothing in production.

Sources: [dotenvx encryption](https://dotenvx.com/encryption), [Cloudflare: environment variables and secrets in local dev](https://developers.cloudflare.com/workers/local-development/environment-variables/), [Cloudflare: secrets](https://developers.cloudflare.com/workers/configuration/secrets/).

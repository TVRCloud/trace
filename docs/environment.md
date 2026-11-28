# Environment and secrets

Env files are encrypted with [dotenvx](https://dotenvx.com) and committed to git. Only the private keys stay out of git.

## Files

| File | Committed | What |
|---|---|---|
| `apps/api/.env.dev` | Yes, encrypted | Secrets for local `wrangler dev` |
| `apps/api/.env.production` | Yes, encrypted | Production secrets, uploaded to Cloudflare on deploy |
| `apps/api/.env.keys` | **Never** (gitignored) | Private keys for dev and production (one per file) |
| `apps/mobile/.env`, `apps/mobile/.env.production` | Yes, plain | Public `EXPO_PUBLIC_*` values |

## Variables

| Name | App | In use | Notes |
|---|---|---|---|
| `BETTER_AUTH_SECRET` | api | yes | Random, different per environment |
| `BETTER_AUTH_URL` | api | yes | Public URL users open. Dev: `http://localhost:5173` (Vite, which forwards `/api` to the Worker). Production: `https://app.trace-money.workers.dev` (the `app` Worker) |
| `CAPTURE_ENCRYPTION_KEY` | api | Phase 2 | 32 random bytes, base64. Encrypts captured SMS text |
| `RESEND_API_KEY` | api | password reset | Resend free tier. `REPLACE_ME` until the account exists |
| `SENTRY_DSN` | api | yes (ADR 0019) | API error tracking, Sentry project `trace-api` (org `trace-u6`). Set in `.env.production` only; not loaded by local `wrangler dev`, so development sends nothing |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` | api | Phase 5 | P-256 key pair for web push, generated per environment |
| `VAPID_SUBJECT` | api | Phase 5 | `mailto:` contact for push services; `REPLACE_ME` for now |
| `EXPO_PUBLIC_SENTRY_DSN` | mobile | yes (ADR 0019) | Android error tracking, Sentry project `trace-android`, in `.env.production`. Empty turns it off. Public by design |
| `VITE_SENTRY_DSN` | web | yes (ADR 0019) | Web error tracking, Sentry project `trace-web`, in `apps/web/.env.production` (plain). Empty turns it off. Public by design |
| `EXPO_PUBLIC_API_URL` | mobile | yes | API URL. Dev default `10.0.2.2` is the host machine from the Android emulator; on a real phone use your computer's LAN IP |

The web app calls `/api` on its own origin; its only env value is the public Sentry DSN. Production: web app `https://app.trace-money.workers.dev`, API `https://api.trace-money.workers.dev` (Trace account subdomain `trace-money`). Only keys listed in `secrets.required` in `wrangler.jsonc` are loaded by Wrangler; add a key there when its feature ships.

Each value in an env file looks like `KEY=encrypted:...`. The `DOTENV_PUBLIC_KEY_*` line at the top is public: anyone can add or change a value, but only a private key holder can read one.

Web and mobile have no secrets. Anything shipped in a client bundle (`VITE_*`, `EXPO_PUBLIC_*`) is public by design.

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

## Rules

- **Back up `.env.keys`** in a password manager. If it's lost, the encrypted files can't be read and every secret must be recreated.
- `pnpm check:env` (also run in CI) fails if any committed `.env*` file holds a plaintext value. Public `VITE_*` and `EXPO_PUBLIC_*` values are allowed in plain text.
- Don't run `dotenvx protect`. It installs git filters into your **global** git config, which affects every repo on the machine.
- The repo is public, so the encrypted files are public too. If a private key ever leaks, rotate every secret in that file. Git history can't be cleaned of the old values.
- Use a separate key per environment (dev, production), so a leaked dev key exposes nothing in production.

Sources: [dotenvx encryption](https://dotenvx.com/encryption), [Cloudflare: environment variables and secrets in local dev](https://developers.cloudflare.com/workers/local-development/environment-variables/), [Cloudflare: secrets](https://developers.cloudflare.com/workers/configuration/secrets/).

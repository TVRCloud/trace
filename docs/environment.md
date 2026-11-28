# Environment and secrets

Env files are encrypted with [dotenvx](https://dotenvx.com) and committed to git. Only the private keys stay out of git.

## Files

| File | Committed | What |
|---|---|---|
| `apps/api/.env.dev` | Yes, encrypted | Secrets for local `wrangler dev` |
| `apps/api/.env.production` | Yes, encrypted (added at first deploy) | Production secrets, uploaded to Cloudflare |
| `apps/api/.env.keys` | **Never** (gitignored) | Private keys that decrypt the files above |

Each value in an env file looks like `KEY=encrypted:...`. The `DOTENV_PUBLIC_KEY_*` line at the top is public: anyone can add or change a value, but only a private key holder can read one.

Web and mobile have no secrets. Anything shipped in their bundles (`VITE_*`, `EXPO_PUBLIC_*`) is public by design.

## How the API gets its secrets

The Worker never decrypts anything, so there's no runtime cost:
- **Local dev:** `npm run dev -w @trace/api` runs `dotenvx run -f .env.dev -- wrangler dev` with `CLOUDFLARE_INCLUDE_PROCESS_ENV=true`, so Wrangler reads the decrypted values from the process environment.
- **Production:** the decrypted values are uploaded as Cloudflare secrets: `npx dotenvx get -f .env.production --format json | npx wrangler secret bulk`.

`wrangler.jsonc` lists the required secrets under `secrets.required`, so a missing one fails fast.

## Common tasks

```sh
# Add or change a secret (encrypts in place; needs no private key)
npx dotenvx set NAME value -f apps/api/.env.dev

# Read one (needs .env.keys)
npx dotenvx get NAME -f apps/api/.env.dev

# Encrypt a new plaintext file
npx dotenvx encrypt -f apps/api/.env.production
```

## Rules

- **Back up `.env.keys`** in a password manager. If it's lost, the encrypted files can't be read and every secret must be recreated.
- `npm run check:env` (also run in CI) fails if any committed `.env*` file holds a plaintext value.
- Don't run `dotenvx protect`. It installs git filters into your **global** git config, which affects every repo on the machine.
- The repo is public, so the encrypted files are public too. If a private key ever leaks, rotate every secret in that file. Git history can't be cleaned of the old values.
- Use a separate key per environment (dev, production), so a leaked dev key exposes nothing in production.

Sources: [dotenvx encryption](https://dotenvx.com/encryption), [Cloudflare: environment variables and secrets in local dev](https://developers.cloudflare.com/workers/local-development/environment-variables/), [Cloudflare: secrets](https://developers.cloudflare.com/workers/configuration/secrets/).

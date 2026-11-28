# 0008. Encrypted env files with dotenvx

- Status: Accepted
- Date: 2026-11-28

## Context

The owner wants env files in git so setup is one step and history shows when a secret changed. Plain `.env` files can't be committed, least of all to a public repo.

## Decision

- Encrypt env files with dotenvx (public-key encryption per value) and commit them. Keep `.env.keys` out of git.
- Decrypt only in tooling: `dotenvx run` for `wrangler dev`, and `wrangler deploy --secrets-file` with values from `dotenvx get` for production. We don't use dotenvx's runtime decryption inside the Worker: it would add the SDK to the bundle and decryption work to every cold start, against [performance rule 10](../performance.md#rules).
- A CI check (`scripts/check-env-encrypted.sh`) blocks plaintext values. We don't use `dotenvx protect`, because it writes machine-specific filters into global git config.

## Consequences

- One shared, versioned source for secrets; adding a secret needs no private key.
- The private key becomes the single point of failure: lose it and all values are gone; leak it and all values are exposed (and stay in public history). Back it up, keep one key per environment, and rotate on any leak.
- Production deploys need `DOTENV_PRIVATE_KEY_PRODUCTION` wherever they run (a GitHub Actions secret if deploys move to CI).

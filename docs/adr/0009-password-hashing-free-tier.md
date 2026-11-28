# 0009. Password hashing sized for the Workers Free plan

- Status: Accepted
- Date: 2026-11-28

## Context

The owner wants to stay on Cloudflare's free plan for now. Workers Free allows 10 ms of CPU per request. Better Auth hashes passwords with scrypt in JavaScript, which takes far longer, and other developers report "exceeded CPU" errors on sign-up and sign-in with this exact stack.

## Decision

- Hash passwords with PBKDF2-SHA256 through WebCrypto (`crypto.subtle`), which runs natively in the Workers runtime. Plugged into Better Auth's `emailAndPassword.password` option (`apps/api/src/password.ts`).
- Start at 60,000 iterations (about 4.6 ms on a fast laptop). Measure CPU time on the deployed Worker and set the highest count that stays within budget.
- Store each hash as `pbkdf2_sha256$<iterations>$<salt>$<hash>`, with a 16-byte random salt and a constant-time comparison.
- Compensate for the lower work factor: login rate limit in D1, passwords of 10 to 128 characters.

## Consequences

- Sign-up and sign-in fit the free plan.
- The work factor is well below OWASP's 600,000 iterations for PBKDF2-SHA256, so a stolen database would be cheaper to brute-force. The rate limit protects the live login, not a leaked database.
- Because the iteration count is stored per hash, raising it later (e.g. on a paid plan) is a one-line change. Old hashes still verify; rehashing on next login can be added then.
- Optional later: Better Auth's Have I Been Pwned check to reject breached passwords at sign-up.

Sources: [Better Auth security (custom hash)](https://better-auth.com/docs/reference/security), [Better Auth Cloudflare guide](https://better-auth.com/docs/guides/cloudflare), [forum: CPU exceeded on auth](https://answeroverflow.com/m/1344293536778031144), [email and password auth on Workers](https://flaviocopes.com/native-email-password-authentication-cloudflare-workers/), [Cloudflare Workers limits](https://developers.cloudflare.com/workers/platform/limits).

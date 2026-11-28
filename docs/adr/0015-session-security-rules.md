# 0015. Session security rules on top of Better Auth

- Status: Accepted
- Date: 2026-11-28
- Builds on: [0014](0014-fast-session-check.md)

## Context

We compared Better Auth 1.7.28's session defaults, as configured, with the OWASP Session Management Cheat Sheet. The basics already met it:
- 32-character random tokens (about 190 bits).
- A new session on every sign-in.
- HttpOnly, Secure and SameSite=Lax cookies, with the token cookie HMAC-signed.
- Server-side invalidation on sign-out.
- An origin check on POSTs, and rate limiting.

Five gaps remained:

1. **No absolute timeout.** Better Auth's expiry slides by `expiresIn` on use and has no maximum lifetime option, so an active session (or a stolen token) never has to sign in again. OWASP requires an absolute timeout, enforced on the server.
2. **Session token in JSON bodies.** `get-session`, `sign-in`, `sign-up`, `change-password` and `update-session` return the token, and `list-sessions` returns every session's token. That undoes HttpOnly: an injected script can read them. OWASP: session IDs must not be reachable by JavaScript.
3. **Password change keeps other sessions** unless the client passes `revokeOtherSessions: true`. OWASP requires a new session ID after a privilege change, password change included.
4. **The cookie cache delays revocation by up to 5 minutes.** Better Auth documents this and suggests checking the database for sensitive operations.
5. **Session tokens are stored in D1 in plain text.** OWASP accepts this "in a tightly controlled session store", and otherwise recommends storing a SHA-256 verifier.

## Decision

Rules live in `apps/api/src/lib/session-policy.ts` (pure, unit-tested) and are wired up in `lib/auth.ts`, `lib/session.ts` and `index.ts`:

1. **7 days idle, 30 days absolute.** `expiresIn` stays a 7-day sliding window. A `databaseHooks.session.update.before` hook caps every refresh at `createdAt + 30 days`. The hook isn't given `createdAt`, so it reads the row, but only on refresh, at most once a day per session. Better Auth then enforces the cap everywhere (the cookie cache carries `expiresAt`), and `lib/session.ts` also rejects sessions past 30 days.
2. **Tokens are stripped** from the JSON bodies of the paths in `TOKEN_BEARING_PATHS`, by `secureAuthResponse` in our Hono layer. Better Auth's `customSession` would run on every session read, and its docs don't confirm an after-hook can replace the `get-session` response. The token stays in the HttpOnly cookie.
3. **Password change always revokes other sessions**, through a `hooks.before` that sets `revokeOtherSessions: true` on `/change-password`, the same pattern as OWOX PR #1297. Better Auth then deletes all of the user's sessions and issues this device a new one. `revokeSessionsOnPasswordReset: true` does the same for the reset flow when it ships.
4. **Sensitive actions check the database.** Better Auth's own sensitive endpoints already do (`sensitiveSessionMiddleware`: change-password, change-email, delete-user, the revoke endpoints). Our routes use `requireAuth({ fresh: true })`, which skips the cache and needs a sign-in within `freshAge` (1 day), else 403 `session_not_fresh`.
5. **Plain-text tokens are accepted for now.** D1 is reachable only through the Cloudflare account and the deploy token, and Better Auth has no hashing option; wrapping its adapter would risk subtle bugs. Revisit if anyone else ever gets database access.

Also: sign-out sends `Clear-Site-Data: "cookies", "storage"`. Storage holds the web app's cached financial data. We leave out `"cache"`, which would force every app file to download again.

Not adopted: a JWT access and refresh token pair with rotation (RFC 9700). That pattern is for OAuth clients of a separate authorization server. Our first-party server sessions, plus the 5-minute signed cache, already give a short-lived credential and a revocable long-lived one.

## Consequences

- Hooks run only on sign-in, refresh, sign-out and password change. Session reads are unchanged, at about 1 ms.
- `list-sessions` has no tokens, so Better Auth's `revoke-session` (which takes a token) can't be called from clients. The planned devices screen needs our own revoke-by-session-id endpoint.
- `TOKEN_BEARING_PATHS` was checked against Better Auth 1.7.28's routes. Re-check it on every Better Auth upgrade, and when enabling a plugin.
- Mobile (Better Auth's Expo plugin) reads sessions from cookie headers, not bodies. Confirm when mobile auth is built.
- If we adopt versioned secrets (`BETTER_AUTH_SECRETS`), `readCachedSession` must accept every version.
- Verified locally: token absent from all five responses; password change rotated this device's token and revoked another device; `Clear-Site-Data` on sign-out; a back-dated session's refresh capped at exactly 30 days.

Sources:
- [OWASP Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
- [Better Auth: session management](https://better-auth.com/docs/concepts/session-management)
- [Better Auth: hooks](https://better-auth.com/docs/concepts/hooks)
- [Better Auth: options](https://better-auth.com/docs/reference/options)
- [OWOX PR #1297](https://github.com/OWOX/owox-data-marts/pull/1297)
- [MDN: Clear-Site-Data](https://developer.mozilla.org/docs/Web/HTTP/Headers/Clear-Site-Data)

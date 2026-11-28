# 0014. Session checks verify the signed cookie cache without Better Auth

- Status: Accepted
- Date: 2026-11-28

## Context

On 2026-11-28 we measured production CPU time with `wrangler tail` after the auth instance was cached per isolate:

| Request | CPU |
|---|---|
| health | 0–4 ms |
| get-session, warm isolate | 6–15 ms |
| get-session, fresh isolate | 36–92 ms |
| sign-in | 28–73 ms |

The free plan allows 10 ms CPU per request. A session check runs on every signed-in request, so it is the request that most needs to be cheap. Most of its cost is running Better Auth itself (its first run in a fresh isolate in particular), not the work a session check needs.

Better Auth's cookie cache (`session.cookieCache`, 5 minutes, default "compact" strategy) already stores the session and user, signed with HMAC-SHA256 using our secret. Better Auth exports `getCookieCache` from `better-auth/cookies` so middleware can read it without the full instance.

## Decision

- `apps/api/src/lib/session.ts` reads the session from the cookie cache: it verifies the HMAC and expiry, and requires the session token cookie with a matching token, so a signed-out browser never passes. That is one WebCrypto call, under 1 ms.
- Only when the cache is missing, expired or invalid does it call Better Auth's `getSession`, which reads the database and sets a fresh cache cookie.
- `GET /api/auth/get-session` answers from the cache when it can, with the same JSON Better Auth returns. Requests with query options (`disableCookieCache`, ...) always go to Better Auth.
- API modules protect routes with the `requireAuth` middleware from the same file.
- Sign-in, sign-up and sign-out still go through Better Auth.

## Consequences

- Session checks cost about 1 ms instead of 6–92 ms. Better Auth runs at most once per 5 minutes per signed-in browser for session checks.
- A revoked session (sign-out elsewhere, revoke-sessions, or a password change, which always revokes other sessions per [ADR 0015](0015-session-security-rules.md)) stays valid for up to 5 minutes on cached reads, until that browser's cache expires. Better Auth's own cookie cache has the same window. Sensitive actions check the database (ADR 0015).
- The check depends on Better Auth's compact cookie format. `session.test.ts` builds cookies in that format, so a Better Auth upgrade that changes it fails the tests.
- The mobile app sends the same cookies, so it gets the same fast path.

# 0016. One response format for every API endpoint

- Status: Accepted
- Date: 2026-11-28

## Context

Before this, errors came in several shapes:
- Our routes returned `400 {error, issues}` for invalid input, and `{error: "unauthorized"}` for a missing session.
- Better Auth returned `{code, message}`, except that its rate limiter's 429 had no `code`, and validation problems came as one combined string.
- Unknown routes got Hono's plain-text "404 Not Found"; an unknown auth route got an empty 404.
- A crash got a plain-text 500.
- The OpenAPI document listed success responses only.

Clients (the web and mobile auth screens first) need one way to read errors and stable codes to branch on.

Options considered:
- **RFC 9457 Problem Details** (`application/problem+json`: `type`, `title`, `status`, `detail`). It's the IETF standard. But Better Auth doesn't use it, so we'd have to rewrite every auth error, and its benefits are mostly for third-party consumers. Our only clients are our own apps.
- **`{ code, message }`, the shape Better Auth already uses.** Aligning our routes with it costs nothing, and clients parse one shape everywhere.

## Decision

**Errors.** Every error is JSON in this shape:

```json
{ "code": "VALIDATION_ERROR", "message": "Some details are missing or not valid.", "issues": [{ "path": "email", "message": "Invalid email address" }] }
```

- `code`: a stable UPPER_SNAKE value; clients branch on it. Our codes live in `ErrorCode` (`packages/shared/src/errors.ts`). Better Auth's (`INVALID_EMAIL_OR_PASSWORD`, `USER_ALREADY_EXISTS`, ...) pass through, and the ones the apps handle are listed in `AuthErrorCode`.
- `message`: readable and safe to show. It never includes internals.
- `issues`: present only with `VALIDATION_ERROR`, one entry per field.

| Status | Code | When |
|---|---|---|
| 400 | `VALIDATION_ERROR` (with `issues`), or a specific Better Auth code such as `PASSWORD_TOO_SHORT` | Invalid input |
| 401 | `UNAUTHORIZED`, `INVALID_EMAIL_OR_PASSWORD` | No session, wrong credentials |
| 403 | `FORBIDDEN`, `SESSION_NOT_FRESH`, `INVALID_ORIGIN` | Not allowed, sign-in too old for a sensitive action, cross-site request |
| 404 | `NOT_FOUND` | Unknown route, or a record that isn't the caller's (never 403, so record ids can't be probed) |
| 409 | `CONFLICT` | Duplicate or stale write. A stale edit (ADR 0032) also carries `current`: the row as it is now |
| 429 | `RATE_LIMITED`, plus a `Retry-After` header | Too many attempts (sign-in, and per-person writes: ADR 0032) |
| 500 | `INTERNAL_ERROR` | Anything unexpected. Details go to Workers logs only |

**Success.**
- 200 with the resource itself, no `{data: ...}` wrapper.
- 201 for a create.
- 204 for a delete.
- Lists return `{ items, nextCursor }` (keyset paging, performance.md rule 6).

**How:**
- `apps/api/src/lib/errors.ts`:
  - `apiError()` builds every error our routes send.
  - `app.notFound` and `app.onError` return the JSON shape globally.
  - `normalizeAuthError()` brings Better Auth errors into it: it adds `RATE_LIMITED` and a standard `Retry-After` to the 429, fills empty bodies, and splits its combined validation message into `issues`.
- `createRouter()`'s validation hook returns `VALIDATION_ERROR` with `issues`.
- Routes list their error statuses in OpenAPI with `...errorResponses(400, 401)` (the shared `Error` schema).

## Consequences

- One error parser on web and mobile. Forms put `issues` next to their fields, and toasts show `message`.
- Error handling costs CPU only when an error happens.
- Each new endpoint must declare its error statuses in OpenAPI, and get Bruno cases for them (`bruno/README.md`).
- The Better Auth normalizer depends on its message format `[body.field] message`. `errors.test.ts` pins it, so an upgrade that changes it fails the tests.

Sources:
- [RFC 9457](https://datatracker.ietf.org/doc/html/rfc9457)
- [Hono error handling](https://hono.dev/docs/api/hono#error-handling)
- Better Auth error bodies, recorded from the local Worker on 2026-11-28

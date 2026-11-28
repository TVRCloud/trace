# 0021. A secured admin area on the web

- Status: Accepted
- Date: 2026-11-28

## Context

Admins change app-wide behaviour (ADR 0020), so a mistake or a stolen session affects every user.

Guidance:
- OWASP's Authorization Cheat Sheet and Top 10 2025 (A01 Broken Access Control): deny by default, check on the server for every request, least privilege, and log authorization failures and admin actions.
- Older OWASP guidance: separate admin functions from normal ones.
- Common admin-panel checklists add a second factor, re-authentication before sensitive actions, CSRF protection, and an access test that runs every admin operation as an ordinary account.

The owner chose to skip two-step sign-in (TOTP) for now (option B).

## Decision

**Where:** a separate `/admin` area in the web app (Overview, App controls, Users, Activity), its own lazily loaded chunk, `noindex`. Settings links to it for admins only. Non-admins who open the URL get "You don't have access to this" with a way home.

**Server checks, in order, for every `/api/admin/*` request** (`apps/api/src/lib/admin.ts`):
1. **`requireAdmin`** on `/admin/*` (deny by default, so new routes are covered).
   - Session and role come from the database, not the cookie cache, so a revoked session or role stops working at once.
   - Answers are `no-store` and `noindex`. 401 signed out, 403 otherwise; denials are logged as `admin.denied`.
2. **`requirePermission`:** each route names its permission (`config.read`, `config.write`, `audit.read`, `users.read`). Roles map to permissions in `@trace/shared` `admin.ts`, and an unknown role grants nothing. A narrower role can be added later without touching routes.
3. **For changes:**
   - **`requireSameOrigin`:** `Origin` must be the web app's and the body JSON, else 403 (CSRF).
   - **`requireStepUp`:** the password confirmed in the last 10 minutes for this session, else 428 `STEP_UP_REQUIRED`.
   - **`limitAdminWrites`:** at most 30 changes a minute per admin, else 429.
4. **Concurrency:** every change sends `expectedUpdatedAt`. If the control changed since, the answer is 409 `CONFLICT` and nothing is overwritten.

**User list:** `GET /api/admin/users` shows every user's name, email, role, joined and last active, and never their accounts or money. Because it exposes everyone's email, it needs `users.read` and a password confirmed in the last 10 minutes, like changes do, and every view is recorded permanently (`users.view`).

**Password confirmation (step-up):**
- `POST /api/auth/admin/step-up` is a Better Auth plugin endpoint. That gives it the session check, the origin check and the D1 rate limiter: 5 tries per 5 minutes per IP.
- It re-reads the role from the database and verifies the password against the credential account.
- On success it stores `admin_step_up` (session id, verified_at). The row is deleted with its session.
- The web asks only when the server answers 428, then retries the change.

**Activity log:** the `admin_audit` table is permanent, unlike Workers Logs' 7 days. It records who (user id; the name is shown by join), action, target, before and after, request id and time, with no emails or IP addresses. It covers changes and password confirmations, successful and failed. The web lists it newest first, 50 at a time.

**Impactful changes:** a control can declare `confirm` in `APP_CONTROLS` (blocking screenshots does), and the web names the consequence before saving.

**Tests:**
- `admin.access.test.ts` finds every `/api/admin` route from the OpenAPI document and checks 401 signed out and 403 for a user, plus the origin and JSON checks.
- Bruno `admin/` covers 200, 400, 401, 403, 404, 409 and the wrong password.

## Consequences

- Admin changes cost one extra D1 read (step-up) and one count (write limit), on rare requests only.
- Admins re-enter their password at most every 10 minutes while changing things.
- **Not yet:** TOTP for admins (Better Auth's twoFactor plugin can be added and required in `requireAdmin` later), and IP allow-listing.

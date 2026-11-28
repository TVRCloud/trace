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
   - **`limitAdminWrites`:** at most 30 changes a minute per admin, else 429.
4. **Concurrency:** every change sends `expectedUpdatedAt`. If the control changed since, the answer is 409 `CONFLICT` and nothing is overwritten.

**User list:** `GET /api/admin/users` shows every user's name, email, role, joined and last active, and never their accounts or money. It needs `users.read`, and every view is recorded permanently (`users.view`).

**No password re-check (revised 2026-11-28):** the first version asked admins to re-enter their password (step-up, 10 minutes per session) before changes and before the user list. The owner removed it: a signed-in admin isn't asked again. The session cookie is HttpOnly, so scripts can't read it. The remaining risk is someone using an admin's unlocked, signed-in device. Every admin action is still role-checked from the database, limited to our origin, rate limited and logged permanently. The `admin_step_up` table was dropped (migration 0003); older `step_up.*` log entries still display.

**Activity log:** the `admin_audit` table is permanent, unlike Workers Logs' 7 days. It records who (user id; the name is shown by join), action, target, before and after, request id and time, with no emails or IP addresses. It covers changes and user-list views. The web lists it newest first, 50 at a time.

**Impactful changes:** a control can declare `confirm` in `APP_CONTROLS` (blocking screenshots does), and the web names the consequence before saving.

**Tests:**
- `admin.access.test.ts` finds every `/api/admin` route from the OpenAPI document and checks 401 signed out and 403 for a user, plus the origin and JSON checks.
- Bruno `admin/` covers 200, 400, 401, 403, 404 and 409.

## Consequences

- Admin changes cost one extra count (write limit), on rare requests only.
- **Not yet:** TOTP for admins (Better Auth's twoFactor plugin can be added and required in `requireAdmin` later), and IP allow-listing.

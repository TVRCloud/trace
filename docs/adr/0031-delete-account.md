# 0031. Deleting your account: immediate and permanent

- Status: Accepted
- Date: 2026-12-10

## Context

The privacy policy said "ask us" to delete an account. People should be able to do it themselves (issue #43, and a requirement for Play listing). Options: a grace period (soft delete, restore within N days) or an immediate hard delete.

## Decision

- **Immediate and permanent, no grace period.** Better Auth's `user.deleteUser` is enabled (`POST /api/auth/delete-user`, body `{ password }`). A grace period needs a second state, a restore path and a cron to purge; for a one-person finance app the extra surface is not worth it, and the confirmation (below) is the safety net.
- **The password is always required** (fresh re-authentication), and no token flow exists. Better Auth alone accepts a fresh session instead of a password; a `before` hook (`deleteRequestProblem`) refuses a request without one with 400 `PASSWORD_REQUIRED`. A wrong password is 400 `INVALID_PASSWORD`.
- **Rate limit:** a custom rule of 5 a minute per address on `/delete-user` (the default 100 a 10 seconds would let someone guess passwords here). Origin rules are Better Auth's, the same as every other auth write.
- **The only admin cannot delete themselves** (`beforeDelete`, `stepDownAdmin`): 403 `ONLY_ADMIN` with a clear message, so the admin controls are never orphaned. An admin first steps down to a normal user in one guarded `UPDATE` that only matches while another admin exists; D1 runs one statement at a time, so two admins deleting at the same moment cannot both pass (the second gets 403).
- **One statement removes everything.** Every table with a `user_id` has `ON DELETE CASCADE` to `user`, so `delete from user` removes accounts, transactions, recurring series, captures, budgets, categories, rules, credit lines, card details, settings, sessions and sign-in records. `transactions` and `recurring_series` point at `accounts` with no cascade, but SQLite checks foreign keys at the end of the statement, after the cascade has removed both sides: proven on a real local D1 in `account-deletion.d1.test.ts` with foreign keys enforced. `admin_audit.actor_id` and `app_config.updated_by` are set to null (the admin log stays). A test (`schema-cascade.test.ts`) fails when a new table gets a `user_id` without a cascade, so future tables cannot leak.
- **What stays:** the anonymous `capture_formats` rows (ADR 0030, no user link) and the admin log lines without an actor. Logs in Workers Logs and Sentry keep a user id for their normal retention (7 days for Workers Logs).
- **Response:** on success the server expires the session cookies and sends `Clear-Site-Data: "cookies", "storage"` like sign-out. The audit event `auth.account_delete` was already mapped.
- **Clients:** the web shows a "Delete account" section at the bottom of Settings: what is deleted, "cannot be undone", the password and the word DELETE typed. It clears the query cache like sign-out and returns to the home page. The Android app has its own screen on the same endpoint.

## Consequences

- No undo. A mistaken delete is gone; the confirmation steps are the only protection.
- Another device holding a signed session cookie keeps passing the fast session check for up to 5 minutes (ADR 0014); its writes then fail on the foreign key to a user that no longer exists, so nothing is orphaned.
- An admin whose delete fails after stepping down (rare: the delete itself erroring) stays as a normal user; `admin:grant` restores the role. `admin:revoke` is now guarded too (2026-12-13): its update only matches while another admin exists and the script exits with an error when the role did not change.
- Existing users are not told about the new option or the privacy policy change yet (listed in `docs/progress.md`).

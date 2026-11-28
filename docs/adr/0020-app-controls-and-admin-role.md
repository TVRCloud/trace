# 0020. App controls and an admin role in the database

- Status: Accepted
- Date: 2026-11-28

## Context

The owner wants to change some app behaviour without shipping a new build, from the web app's Settings, and only as an admin. The first two controls are:
- **Sign-in look:** which of two designs the Android sign-in and sign-up screens use (mock-ups C and D).
- **Screenshots:** whether Android allows screenshots of Trace.

Constraints:
- Free tier: no paid flag service, and the 10 ms CPU limit.
- Changes must not flicker a screen that is already open, and must work offline.
- Nobody may be able to make themselves an admin.

Options considered:
- **A hosted flag service** (Firebase Remote Config, LaunchDarkly, Statsig). Firebase is free, but it's a second backend and SDK for two values; LaunchDarkly and Statsig cost money at scale.
- **Workers KV.** Free tier writes are limited, and it would be one more binding beside D1.
- **A D1 table plus our own small endpoint.** One indexed read, same database, same auth.
- **Who is an admin:**
  - An env list of user ids: simple, but changing it needs a deploy.
  - Better Auth's admin plugin: also adds ban, impersonate and user-management endpoints we don't need, more surface and more CPU.
  - A `role` column on `user`: what the owner asked for.

## Decision

- **Defined once:** every control is defined in `@trace/shared` `APP_CONTROLS`: zod schema, default, label, description and options. API validation, the web admin screen and the apps' defaults all come from it. Adding a control is one entry there plus the behaviour in the app.
- **Stored in D1:** table `app_config` (key, JSON value, updated_at, updated_by). Reads go through `parseAppConfig`: unknown keys are dropped, and missing or invalid values fall back to defaults, so an old app or a bad row never breaks anything.
- **Endpoints:**
  - `GET /api/config`: public, because the sign-in screen needs it before sign-in. It returns every control, cached 60 s.
  - `GET /api/admin/config` returns values plus who changed each and when.
  - `PUT /api/admin/config/{key}` with `{ value }` validates the value and saves it. Errors: 400, 401, 403, 404. Each change is logged as `admin.config_change`.
- **Admin role:**
  - `user.role` is `user` or `admin`.
  - Better Auth declares it `input: false`, so sign-up and update-user can't set it.
  - It's set only from the terminal: `pnpm --filter @trace/api admin:grant <email> [--remote]`, or `admin:revoke`.
  - Admin routes read session and role from the database (not the cookie cache), so a revoked role or session loses access at once. Denials are logged as `admin.denied`.
- **Web:** Settings shows an **App controls** section only when the session's role is `admin`; the API enforces it again. Choices save optimistically, with a toast, and roll back on failure.
- **Android** works the Firebase Remote Config way:
  - It starts from the values cached last time (defaults on first run), so nothing flickers.
  - It fetches `GET /api/config` at launch and when the app returns to the foreground: at most once a minute, with a 3 s timeout. Values are saved for next time; offline keeps the last ones.
  - The sign-in screen reads the look once when it opens, so a change applies the next time it opens, never mid-screen.
  - `screenshots_allowed` applies at once through `expo-screen-capture` (`FLAG_SECURE`).

## Consequences

- Two sign-in looks are maintained side by side (`AuthLayout` picks one: `dark` = C, `sheet` = D; never mixed).
- `app_config` is the one table without `user_id`.
- Promoting someone to admin needs terminal access to the Cloudflare account, which is deliberate.
- New controls later: per-user targeting, rollout percentages or scheduling would be new decisions; this design is global on and off values only.

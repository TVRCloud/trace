# Admins

An admin is a normal Trace user with extra options. They keep every feature a user has (their own money, accounts, settings), and also get the admin area. Nothing is taken away.

| | User | Admin |
|---|---|---|
| The app (web and Android) | Yes | Yes |
| Their own data | Yes | Yes (admins can't see other users' money) |
| Web `/admin`: Overview, App controls, Users, Activity | No | Yes |
| `/api/admin/*` | 403 | Yes |

The only difference is `user.role`: `user` (default) or `admin`. No screen or API call can change it. Decisions: [ADR 0020](adr/0020-app-controls-and-admin-role.md), [ADR 0021](adr/0021-admin-area-security.md).

## Make someone an admin

**Local database** (DBeaver on the local D1 file, or the script):

```sql
UPDATE user SET role = 'admin' WHERE email = 'you@example.com';
```

```sh
pnpm --filter @trace/api admin:grant you@example.com
```

**Production:** DBeaver can't reach Cloudflare D1, so use the script (or the same SQL through Wrangler):

```sh
pnpm --filter @trace/api admin:grant you@example.com --remote
```

**Remove admin:** set `role = 'user'`, or `pnpm --filter @trace/api admin:revoke you@example.com [--remote]`.

## When a change takes effect

- **Admin pages and API:** at once. They read the role from the database on every request, so a removed role stops working immediately.
- **The "Admin" link in Settings:** within 5 minutes. It uses the signed-in session, which refreshes every 5 minutes. Sign out and in again to see it straight away, or open `/admin` directly.

## Using the admin area

- **App controls:** each change asks for your password once every 10 minutes. Changes that affect every user (blocking screenshots) ask you to confirm first. If someone else changed a control since you opened the page, saving tells you instead of overwriting it.
- **Users:** everyone's name, email, role, when they joined and were last active (never their accounts or money). Search by name or email. Asks for your password like changes do, and each view is recorded in Activity.
- **Activity:** every change, user-list view and password confirmation, permanently: who, what, before and after, when, and a reference. No emails or IP addresses.
- **API by hand:** Bruno `admin/` (sign in as an admin first).

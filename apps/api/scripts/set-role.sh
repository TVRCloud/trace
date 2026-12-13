#!/bin/sh
# Grants or removes the admin role (ADR 0020). The role lives only in the
# database; no API call can change it.
#   pnpm --filter @trace/api admin:grant you@example.com            (local D1)
#   pnpm --filter @trace/api admin:grant you@example.com --remote   (production)
#   pnpm --filter @trace/api admin:revoke you@example.com [--remote]
set -eu
role="$1"
email=$(printf '%s' "${2:-}" | tr '[:upper:]' '[:lower:]')
where="${3:---local}"
case "$role" in admin|user) ;; *) echo "role must be admin or user" >&2; exit 1 ;; esac
case "$where" in --local|--remote) ;; *) echo "third argument must be --local or --remote" >&2; exit 1 ;; esac
# Plain email characters only, so the value can't break out of the SQL string.
if ! printf '%s' "$email" | grep -Eq '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'; then
  echo "usage: admin:grant <email> [--remote]" >&2
  exit 1
fi
# Revoking never removes the last admin (the same rule as deleting an admin account): the update only matches while
# another admin exists, then the new role is read back and a revoke that did not take is an error.
if [ "$role" = "user" ]; then
  change="UPDATE user SET role = 'user' WHERE lower(email) = '$email' AND (role <> 'admin' OR EXISTS (SELECT 1 FROM user other WHERE other.role = 'admin' AND lower(other.email) <> '$email'));"
else
  change="UPDATE user SET role = 'admin' WHERE lower(email) = '$email';"
fi
out=$(XDG_CONFIG_HOME="$PWD/../../.cloudflare" wrangler d1 execute trace-db "$where" \
  --command "$change SELECT email, role, 'role_now=' || role AS check_role FROM user WHERE lower(email) = '$email';")
printf '%s\n' "$out"
if [ "$role" = "user" ] && printf '%s' "$out" | grep -q 'role_now=admin'; then
  echo "Refused: this is the last admin. Make another admin first (admin:grant), then revoke this one." >&2
  exit 1
fi
echo "Signed-in sessions see the change at once on admin routes (they read the role from the database)."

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
XDG_CONFIG_HOME="$PWD/../../.cloudflare" wrangler d1 execute trace-db "$where" \
  --command "UPDATE user SET role = '$role' WHERE lower(email) = '$email'; SELECT email, role FROM user WHERE lower(email) = '$email';"
echo "Signed-in sessions see the change at once on admin routes (they read the role from the database)."

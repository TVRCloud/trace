#!/usr/bin/env sh
# Fails if any committed .env file holds a plaintext value.
# dotenvx encrypted values start with "encrypted:". DOTENV_PUBLIC_KEY lines and
# VITE_ / EXPO_PUBLIC_ values are public by design (they ship in the client bundle).
# Empty values (NAME=) hold nothing, e.g. in bruno/.env.sample.
set -eu
status=0
for file in $(git ls-files | grep -E '(^|/)\.env[^/]*$' || true); do
  bad=$(grep -nE '^[A-Za-z_][A-Za-z0-9_]*=' "$file" \
    | grep -vE '^[0-9]+:DOTENV_PUBLIC_KEY[A-Z0-9_]*=' \
    | grep -vE '^[0-9]+:(VITE_|EXPO_PUBLIC_)[A-Z0-9_]*=' \
    | grep -vE '^[0-9]+:[A-Za-z_][A-Za-z0-9_]*=$' \
    | grep -vE '^[0-9]+:[A-Za-z_][A-Za-z0-9_]*="?encrypted:' || true)
  if [ -n "$bad" ]; then
    echo "Plaintext value in $file (encrypt with: npx dotenvx encrypt -f $file):"
    echo "$bad" | cut -d= -f1
    status=1
  fi
done
exit $status

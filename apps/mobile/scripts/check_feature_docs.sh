#!/usr/bin/env bash
# Feature docs gate. Usage: scripts/check_feature_docs.sh [base-ref]   (default origin/main)
#
# Fails when
#  1. a file changed in `git diff --relative --name-only <base>...HEAD` sits under a
#     directory that has a CLAUDE.md, but that CLAUDE.md did not change; or
#  2. a lib/features/* directory has no CLAUDE.md.
#
# Set INCLUDE_WORKTREE=1 to also count uncommitted and untracked files (useful
# before committing).
#
# The nearest CLAUDE.md going up from the file counts; the repo-root CLAUDE.md
# does not. Ignored: CLAUDE.md files themselves, *.g.dart, *.freezed.dart,
# *.g.kt, and anything under a test directory (test/, integration_test/,
# src/test/, src/androidTest/).
set -euo pipefail
cd "$(dirname "$0")/.."

base=${1:-origin/main}
if ! git rev-parse --verify --quiet "$base" >/dev/null; then
  echo "check_feature_docs: base ref '$base' not found (try: git fetch origin main)" >&2
  exit 2
fi

changed=$(git diff --relative --name-only "$base"...HEAD)
if [[ ${INCLUDE_WORKTREE:-0} == 1 ]]; then
  changed=$(printf '%s\n%s\n%s\n' "$changed" "$(git diff --relative --name-only HEAD)" "$(git ls-files --others --exclude-standard)")
fi
fail=0

# 2. every lib/features/* dir needs a CLAUDE.md
missing=()
for d in lib/features/*/; do
  [[ -f ${d}CLAUDE.md ]] || missing+=("${d%/}")
done
if ((${#missing[@]})); then
  fail=1
  echo "Missing CLAUDE.md in feature dirs:"
  printf '  %s\n' "${missing[@]}"
fi

# 1. changed code needs its dir's CLAUDE.md in the same diff
stale=()
while IFS= read -r f; do
  [[ -z $f ]] && continue
  case $f in
    */CLAUDE.md|CLAUDE.md|*.g.dart|*.freezed.dart|*.g.kt) continue ;;
    test/*|integration_test/*|*/test/*|*/androidTest/*) continue ;;
  esac
  dir=$(dirname "$f")
  owner=""
  while [[ $dir != "." && $dir != "/" ]]; do
    if [[ -f $dir/CLAUDE.md ]]; then owner=$dir; break; fi
    dir=$(dirname "$dir")
  done
  [[ -z $owner ]] && continue
  if ! grep -qxF "$owner/CLAUDE.md" <<<"$changed"; then
    stale+=("$owner")
  fi
done <<<"$changed"

if ((${#stale[@]})); then
  fail=1
  echo "Changed without updating their CLAUDE.md (also check the row in docs/feature-map.md):"
  printf '%s\n' "${stale[@]}" | sort -u | sed 's/^/  /'
fi

if ((fail)); then
  echo "Feature docs check failed against $base." >&2
  exit 1
fi
echo "Feature docs check passed against $base."

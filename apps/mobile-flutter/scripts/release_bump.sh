#!/usr/bin/env bash
# Decides the release bump from a merged PR's title and labels (CLAUDE.md,
# "Versioning: slow, readable version numbers").
#
#   scripts/release_bump.sh "<pr title>" "<comma separated labels>" <current version name> [releases at this name]
#   scripts/release_bump.sh "feat: in-app update" "minor" 1.3.0   # prints: minor 1.4.0
#
# Prints "<level> <next version name>". The level is major, minor, patch,
# build or none. none means no release. build keeps the version name (only
# the build number rises; build_release.sh raises it on every release and it
# never resets, because Android and the in-app update need it to rise).
#
# The rules:
#   - Only a label picks major or minor: `major` when the owner asks for it,
#     `minor` for a big update. A title prefix never does.
#   - Every other release is a build. The fourth argument is how many
#     releases already carry the current version name; at 9 or more the next
#     release raises the patch number instead (1.8.0 gets nine builds, then
#     1.8.1).
#   - docs, chore, ci, test, style and build titles, and the no-release label,
#     skip the release. A patch label forces a patch bump, build-only forces
#     a plain build.
#   - Labels, in order: no-release, major, minor, patch, build-only.
set -euo pipefail

title=${1:-}
labels=${2:-}
current=${3:-}
count=${4:-0}

if ! [[ $current =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "Current version name must look like 1.2.0, got: $current" >&2
  exit 2
fi
major=${BASH_REMATCH[1]}
minor=${BASH_REMATCH[2]}
patch=${BASH_REMATCH[3]}
if ! [[ $count =~ ^[0-9]+$ ]]; then
  echo "Release count must be a number, got: $count" >&2
  exit 2
fi
BUILDS_PER_PATCH=9

wrapped=",$(printf '%s' "$labels" | tr '[:upper:]' '[:lower:]' | tr -d ' '),"
level=
if [[ $wrapped == *,no-release,* ]]; then
  level=none
elif [[ $wrapped == *,major,* ]]; then
  level=major
elif [[ $wrapped == *,minor,* ]]; then
  level=minor
elif [[ $wrapped == *,patch,* ]]; then
  level=patch
elif [[ $wrapped == *,build-only,* ]]; then
  level=build
else
  pattern='^([A-Za-z]+)(\([^)]*\))?(!)?:'
  level=build
  if [[ $title =~ $pattern ]]; then
    type=$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')
    case $type in
      docs | chore | ci | test | style | build) level=none ;;
    esac
  fi
fi

# Nine builds under one name, then the patch number moves.
if [[ $level == build ]] && ((count >= BUILDS_PER_PATCH)); then
  level=patch
fi

case $level in
  major) next="$((major + 1)).0.0" ;;
  minor) next="$major.$((minor + 1)).0" ;;
  patch) next="$major.$minor.$((patch + 1))" ;;
  build | none) next=$current ;;
esac
echo "$level $next"

#!/usr/bin/env bash
# Builds a release that installs over the previous one as an update.
# Asks which platform to build for.
#
#   scripts/build_release.sh          # bump build number only (1.0.0+4 -> 1.0.0+5)
#   scripts/build_release.sh 1.1.0    # set version name, bump build number
#
# Without a terminal (CI) it builds Android without asking; set PLATFORM to
# Android, iOS or "Android + iOS" to override. OUT_DIR sets where the builds
# are copied (default ~/Desktop).
#
# Android installs an APK as an update only when the package name and signing
# key match and the versionCode (the number after "+") is not lower than the
# installed one, so every build gets a new, higher build number.
set -euo pipefail
cd "$(dirname "$0")/.."

platform=${PLATFORM:-}
if [[ -z $platform && -t 0 ]]; then
  echo "Platform:"
  PS3="Choose [1-3]: "
  select platform in Android iOS "Android + iOS"; do
    [[ -n $platform ]] && break
    echo "Enter a number from 1 to 3."
  done
fi
platform=${platform:-Android}

if [[ $platform == *iOS* && ! -d ios ]]; then
  echo "No ios/ folder. Run: flutter create --platforms=ios ." >&2
  exit 1
fi

current=$(sed -n 's/^version: *//p' pubspec.yaml)
name=${current%%+*}
code=${current##*+}
new_name=${1:-$name}
new_code=$((code + 1))
version="$new_name+$new_code"

# -i.bak works on both macOS and GNU sed.
sed -i.bak "s/^version: .*/version: $version/" pubspec.yaml && rm pubspec.yaml.bak
cat > lib/core/version.dart <<EOF
/// Written by scripts/build_release.sh from \`version:\` in pubspec.yaml.
const appVersion = '$version';
EOF
echo "Version $current -> $version"

flutter pub get >/dev/null
out_dir=${OUT_DIR:-$HOME/Desktop}
mkdir -p "$out_dir"
outputs=()

if [[ $platform == Android* ]]; then
  # After a pubspec edit the first release build fails on the dev-only
  # integration_test plugin; a config-only pass refreshes Gradle's plugin list.
  flutter build apk --release --config-only >/dev/null
  # Obfuscated Dart plus R8 on the Kotlin side. Keep the symbols and the R8
  # mapping for this build: without them a crash trace cannot be read.
  symbols=build/symbols/$new_name-$new_code
  rm -rf "$symbols"
  flutter build apk --release --obfuscate --split-debug-info="$symbols"

  out=$out_dir/ExpenseCompanion-$new_name-$new_code.apk
  cp build/app/outputs/flutter-apk/app-release.apk "$out"
  echo "APK: $out"
  outputs+=("$out")

  # Not part of the release files: the APK is the only release asset.
  keep=$out_dir/ExpenseCompanion-$new_name-$new_code-symbols
  rm -rf "$keep"
  mkdir -p "$keep"
  cp -R "$symbols"/. "$keep"/
  cp build/app/outputs/mapping/release/mapping.txt "$keep"/ 2>/dev/null || echo "No R8 mapping.txt found"
  echo "Symbols: $keep"
  if [[ -n ${GITHUB_OUTPUT:-} ]]; then echo "symbols=$keep" >>"$GITHUB_OUTPUT"; fi
fi

if [[ $platform == *iOS* ]]; then
  flutter build ipa --release

  ipa=$(ls build/ios/ipa/*.ipa | head -n 1)
  out=$out_dir/ExpenseCompanion-$new_name-$new_code.ipa
  cp "$ipa" "$out"
  echo "IPA: $out"
  outputs+=("$out")
fi

# Hand the version and files to the GitHub Actions release step.
if [[ -n ${GITHUB_OUTPUT:-} ]]; then
  {
    echo "version=$version"
    echo "files<<EOF"
    printf '%s\n' "${outputs[@]}"
    echo "EOF"
  } >>"$GITHUB_OUTPUT"
fi

# Reveal the build in Finder (local Mac runs only).
if [[ -t 0 ]] && command -v open >/dev/null; then
  open -R "${outputs[0]}"
fi

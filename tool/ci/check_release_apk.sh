#!/usr/bin/env bash
# Checks the release APKs that CI built, before they are uploaded.
#
# For each APK given (default: build/app/outputs/flutter-apk/app-*-release.apk):
#   - prints minSdk / targetSdk (from `aapt2 dump badging`),
#   - fails if targetSdk is below MIN_TARGET_SDK (36: what Google Play asks for),
#   - fails if the APK asks for android.permission.INTERNET (LudoRank is
#     offline-only; only the debug/profile manifests add it, for hot reload),
#   - fails if `zipalign -c -P 16` finds the APK misaligned (native libraries
#     must be aligned to 16 KB pages for Android 15+ devices).
#
# Needs the Android SDK build-tools: found under $ANDROID_HOME or
# $ANDROID_SDK_ROOT (the newest build-tools version installed).
#
# Usage: tool/ci/check_release_apk.sh [apk...]
set -euo pipefail

MIN_TARGET_SDK=${MIN_TARGET_SDK:-36}

find_build_tools() {
  local sdk dir
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}"; do
    [ -n "$sdk" ] && [ -d "$sdk/build-tools" ] || continue
    dir=$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' |
      sort -V | tail -n 1)
    if [ -n "$dir" ]; then
      printf '%s\n' "$sdk/build-tools/$dir"
      return 0
    fi
  done
  return 1
}

# Reads `aapt2 dump badging` output on stdin and prints "minSdk targetSdk
# hasInternet" (hasInternet is yes or no). Split out so it can be tested
# without an APK.
parse_badging() {
  awk '
    # Older aapt2 prints sdkVersion:, newer ones minSdkVersion:.
    /^(min)?[sS]dkVersion:/ { v = $0; sub(/^(min)?[sS]dkVersion:\047/, "", v); sub(/\047.*$/, "", v); min = v }
    /^targetSdkVersion:/ { v = $0; sub(/^targetSdkVersion:\047/, "", v); sub(/\047.*$/, "", v); target = v }
    /^uses-permission(-sdk-23)?: name=\047android\.permission\.INTERNET\047/ { internet = "yes" }
    END {
      if (min == "") min = "?"
      if (target == "") target = "?"
      if (internet == "") internet = "no"
      print min, target, internet
    }
  '
}

main() {
  local build_tools aapt zipalign apk badging min target internet failed=0
  local -a apks

  if [ "$#" -gt 0 ]; then
    apks=("$@")
  else
    shopt -s nullglob
    apks=(build/app/outputs/flutter-apk/app-*-release.apk)
    shopt -u nullglob
  fi
  if [ "${#apks[@]}" -eq 0 ]; then
    echo "::error::No release APK found to check"
    return 1
  fi

  if ! build_tools=$(find_build_tools); then
    echo "::error::Android build-tools not found (ANDROID_HOME / ANDROID_SDK_ROOT)"
    return 1
  fi
  echo "Using build-tools: $build_tools"

  if [ -x "$build_tools/aapt2" ]; then
    aapt="$build_tools/aapt2"
  elif [ -x "$build_tools/aapt" ]; then
    aapt="$build_tools/aapt"
  else
    echo "::error::Neither aapt2 nor aapt in $build_tools"
    return 1
  fi
  zipalign="$build_tools/zipalign"
  if [ ! -x "$zipalign" ]; then
    echo "::error::zipalign not found in $build_tools"
    return 1
  fi

  for apk in "${apks[@]}"; do
    echo "== $apk"
    if [ ! -f "$apk" ]; then
      echo "::error::$apk does not exist"
      failed=1
      continue
    fi

    badging=$("$aapt" dump badging "$apk")
    read -r min target internet < <(printf '%s\n' "$badging" | parse_badging)
    echo "minSdk=$min targetSdk=$target"

    if ! [[ "$target" =~ ^[0-9]+$ ]] || [ "$target" -lt "$MIN_TARGET_SDK" ]; then
      echo "::error::$apk: targetSdk is $target, needs $MIN_TARGET_SDK or higher"
      failed=1
    fi
    if [ "$internet" = yes ]; then
      echo "::error::$apk asks for android.permission.INTERNET (the app is offline-only)"
      failed=1
    fi

    if ! "$zipalign" -c -P 16 -v 4 "$apk"; then
      echo "::error::$apk is not aligned (zipalign -c -P 16 -v 4)"
      failed=1
    fi
  done

  return "$failed"
}

# Sourcing the file (for a test) only defines the functions.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi

#!/usr/bin/env bash
# Tests parse_badging in check_release_apk.sh with sample
# `aapt2 dump badging` output (no APK or Android SDK needed).
#
# Usage: tool/ci/check_release_apk_test.sh
set -euo pipefail

# Sourcing only defines the functions: main runs only when the script is
# executed directly.
# shellcheck source=tool/ci/check_release_apk.sh
source "$(dirname "${BASH_SOURCE[0]}")/check_release_apk.sh"

failures=0

check() {
  local name=$1 expected=$2 badging=$3 actual
  actual=$(printf '%s\n' "$badging" | parse_badging)
  if [ "$actual" = "$expected" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: expected '$expected', got '$actual'"
    failures=$((failures + 1))
  fi
}

check "release APK" "21 36 no" "package: name='com.ludorank.app' versionCode='42' versionName='1.0.0' platformBuildVersionName='16'
sdkVersion:'21'
targetSdkVersion:'36'
uses-permission: name='android.permission.VIBRATE'
uses-permission: name='android.permission.WAKE_LOCK' maxSdkVersion='32'
application-label:'LudoRank'
native-code: 'arm64-v8a'"

check "INTERNET permission" "24 36 yes" "sdkVersion:'24'
targetSdkVersion:'36'
uses-permission: name='android.permission.INTERNET'"

check "INTERNET for API 23+" "24 36 yes" "sdkVersion:'24'
targetSdkVersion:'36'
uses-permission-sdk-23: name='android.permission.INTERNET'"

check "similar names are not INTERNET" "24 35 no" "sdkVersion:'24'
targetSdkVersion:'35'
uses-permission: name='android.permission.ACCESS_NETWORK_STATE'
uses-permission: name='android.permission.INTERNET_EXTRA'
uses-permission: name='com.example.android.permission.INTERNET'"

check "newer aapt2 minSdkVersion" "24 36 no" "minSdkVersion:'24'
targetSdkVersion:'36'"
check "missing targetSdk" "21 ? no" "sdkVersion:'21'"

check "empty output" "? ? no" ""

# The real versionCode, from the package line (split-per-abi: ABI * 1000 + run).
check_vc() {
  local name=$1 expected=$2 input=$3 got
  got=$(printf '%s\n' "$input" | parse_version_code)
  if [ "$got" = "$expected" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: expected '$expected', got '$got'"
    failures=$((failures + 1))
  fi
}

check_vc "arm64 versionCode" "2122" "package: name='com.ludorank.ludo_rank' versionCode='2122' versionName='1.0.0' platformBuildVersionName='16'"
check_vc "no package line" "?" "sdkVersion:'24'"

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All parse_badging checks passed"

#!/usr/bin/env bash
# Tests tool/ci/release_version.sh with sample pubspecs, tags and changelogs
# (no git, network or Flutter needed).
#
# Usage: tool/ci/release_version_test.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release_version.sh"
# shellcheck source=tool/ci/release_version.sh
source "$script"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0

expect() {
  local name=$1 expected=$2 actual=$3
  if [ "$actual" = "$expected" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: expected '$expected', got '$actual'"
    failures=$((failures + 1))
  fi
}

# --- pubspec_version
pv() { printf '%s\n' "$1" | pubspec_version; }
expect "version with build" "1.2.3" "$(pv 'version: 1.2.3+45')"
expect "version without build" "1.2.3" "$(pv 'version: 1.2.3')"
expect "quoted, comment" "2.0.10" "$(pv 'version: "2.0.10+1" # bump me')"
expect "not X.Y.Z" "" "$(pv 'version: 1.2')"
expect "pre-release refused" "" "$(pv 'version: 1.2.3-beta+1')"
expect "indented is not the app version" "" "$(pv '  version: 1.2.3')"
expect "first version line" "1.0.0" "$(printf 'name: x\nversion: 1.0.0+1\nversion: 9.9.9\n' | pubspec_version)"

# --- version_gt (numbers, not text)
gt() { if version_gt "$1" "$2"; then echo yes; else echo no; fi; }
expect "1.0.10 > 1.0.9" yes "$(gt 1.0.10 1.0.9)"
expect "1.0.9 > 1.0.10" no "$(gt 1.0.9 1.0.10)"
expect "2.0.0 > 1.99.99" yes "$(gt 2.0.0 1.99.99)"
expect "equal is not higher" no "$(gt 1.2.3 1.2.3)"
expect "leading zero is decimal" yes "$(gt 1.0.10 1.0.08)"

# --- latest_tag
expect "highest by number" v1.0.10 "$(printf 'refs/tags/v1.0.9\nrefs/tags/v1.0.10\nrefs/tags/v1.0.2\n' | latest_tag)"
expect "other tags ignored" v1.1.0 "$(printf '1\nrefs/tags/1\nv1.1.0\nv2.0.0-rc1\nrelease-3\n' | latest_tag)"
expect "no release tags" "" "$(printf 'refs/tags/1\n' | latest_tag)"
expect "empty" "" "$(printf '' | latest_tag)"

# --- changelog_section
cat >"$tmp/changelog.md" <<'EOF'
# Changelog

## v1.0.10: big one

- ten

## 2026-12-20: a dated entry

- not part of a release section

## v1.0.1: fixes

- fix one
- fix two

## v1.0.0

First.
EOF
cs() { changelog_section "$1" "$tmp/changelog.md"; }
expect "section until the next heading" "- ten" "$(cs 1.0.10)"
expect "v1.0.1 is not v1.0.10" "$(printf -- '- fix one\n- fix two')" "$(cs 1.0.1)"
expect "bare heading, last section" "First." "$(cs 1.0.0)"
expect "missing section" "" "$(cs 1.0.2)"
expect "dots are not wildcards" "" "$(cs 1x0x1)"

# --- check / plan, run as the CI runs them
printf 'name: ludo\nversion: 1.0.1+1\n' >"$tmp/pubspec.yaml"
printf 'name: ludo\nversion: 1.0.0+1\n' >"$tmp/base.yaml"
printf 'name: ludo\nversion: 1.0.2+1\n' >"$tmp/higher.yaml"
printf 'refs/tags/1\nrefs/tags/v1.0.0\n' >"$tmp/tags-100"
printf 'refs/tags/v1.0.1\nrefs/tags/v1.0.0\n' >"$tmp/tags-101"
printf 'refs/tags/v1.1.0\n' >"$tmp/tags-110"
: >"$tmp/tags-none"
printf '# Changelog\n\n## 2026-12-20: x\n\n- y\n' >"$tmp/no-section.md"

run() {
  local pubspec=$1 changelog=$2
  shift 2
  if PUBSPEC=$pubspec CHANGELOG=$changelog "$script" "$@" >"$tmp/out" 2>"$tmp/err"; then
    echo pass
  else
    echo fail
  fi
}

expect "check: bump with section" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check "$tmp/tags-100" "$tmp/base.yaml")"
expect "check: bump without section" fail "$(run "$tmp/pubspec.yaml" "$tmp/no-section.md" check "$tmp/tags-100" "$tmp/base.yaml")"
expect "check: error names the heading" yes "$(grep -q "## v1.0.1" "$tmp/err" && echo yes || echo no)"
expect "check: already released needs no section" pass "$(run "$tmp/pubspec.yaml" "$tmp/no-section.md" check "$tmp/tags-101" "$tmp/pubspec.yaml")"
expect "check: lower than base" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check "$tmp/tags-100" "$tmp/higher.yaml")"
expect "check: lower than last release" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check "$tmp/tags-110")"
expect "check: first release needs a section" fail "$(run "$tmp/base.yaml" "$tmp/no-section.md" check "$tmp/tags-none")"
expect "check: first release with section" pass "$(run "$tmp/base.yaml" "$tmp/changelog.md" check "$tmp/tags-none")"
printf 'name: ludo\nversion: 1.0\n' >"$tmp/bad.yaml"
expect "check: bad version" fail "$(run "$tmp/bad.yaml" "$tmp/changelog.md" check "$tmp/tags-none")"
expect "check: needs a tags file" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check)"

expect "plan: bump" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100")"
expect "plan: bump output" "$(printf 'release=true\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.0')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-101" >/dev/null
expect "plan: already released" "$(printf 'release=false\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.1')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-110" >/dev/null
expect "plan: lower than last release" "release=false" "$(head -n 1 "$tmp/out")"
expect "plan: lower warns" yes "$(grep -q '::warning::' "$tmp/err" && echo yes || echo no)"
run "$tmp/base.yaml" "$tmp/changelog.md" plan "$tmp/tags-none" >/dev/null
expect "plan: first release" "$(printf 'release=true\nversion=1.0.0\ntag=v1.0.0\nprevious_tag=')" "$(cat "$tmp/out")"
expect "plan: no section fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/no-section.md" plan "$tmp/tags-100")"

expect "notes" "$(printf -- '- fix one\n- fix two')" "$(CHANGELOG=$tmp/changelog.md "$script" notes 1.0.1)"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"

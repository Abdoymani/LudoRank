#!/usr/bin/env bash
# Tests tool/ci/release_version.sh with sample pubspecs, tags and changelogs
# (no git, network or Flutter needed), and the release step of ci.yml with a
# fake `gh`.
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
printf 'v1.1.0\nv1.0.1\nv1.0.0\n1\n' >"$tmp/releases"
printf 'v1.0.0\n' >"$tmp/releases-without-101"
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

expect "plan: bump" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases")"
expect "plan: bump output" "$(printf 'release=true\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.0')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-101" "$tmp/releases" >/dev/null
expect "plan: already released" "$(printf 'release=false\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.1')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-110" "$tmp/releases" >/dev/null
expect "plan: lower than last release" "release=false" "$(head -n 1 "$tmp/out")"
expect "plan: lower warns" yes "$(grep -q '::warning::' "$tmp/err" && echo yes || echo no)"
run "$tmp/base.yaml" "$tmp/changelog.md" plan "$tmp/tags-none" "$tmp/releases" >/dev/null
expect "plan: first release" "$(printf 'release=true\nversion=1.0.0\ntag=v1.0.0\nprevious_tag=')" "$(cat "$tmp/out")"
expect "plan: no section fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/no-section.md" plan "$tmp/tags-100" "$tmp/releases")"

expect "plan: tag without a release fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-101" "$tmp/releases-without-101")"
expect "plan: that error names the tag" yes "$(grep -q "tag v1.0.1 exists" "$tmp/err" && echo yes || echo no)"
expect "plan: a higher tag without a release fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-110" "$tmp/releases-without-101")"
expect "plan: a bump needs no release yet" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases-without-101")"
expect "plan: needs a releases file" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100")"

# --- The "Is this a new version?" step of ci.yml, run with the shell the
# workflow gives it and a fake `gh`: a failure must turn the step red.
# (GitHub's default shell is `bash -e`, without pipefail; `shell: bash` is
# `bash --noprofile --norc -eo pipefail`.)
root="$(cd "$(dirname "$script")/../.." && pwd)"
workflow="$root/.github/workflows/ci.yml"
awk '
  /^      - / { in_step = 0; in_run = 0 }
  /^        id: plan$/ { in_step = 1 }
  in_run { sub(/^          /, ""); print }
  in_step && /^        run: \|$/ { in_run = 1 }
' "$workflow" >"$tmp/step.sh"
expect "ci: the plan step was found" yes "$(grep -q 'release_version.sh plan' "$tmp/step.sh" && echo yes || echo no)"
step_shell=(bash -e)
if awk '/^[^ #]/ { top = $0 } top == "defaults:" && /^    shell: bash$/ { found = 1 } END { exit !found }' "$workflow"; then
  step_shell=(bash --noprofile --norc -eo pipefail)
fi

mkdir -p "$tmp/bin" "$tmp/repo/docs" "$tmp/runner"
ln -s "$root/tool" "$tmp/repo/tool"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Any `gh api .../<name> ...`: prints $FAKE_GH/tags or $FAKE_GH/releases.
case "$*" in
  *matching-refs/tags*) cat "$FAKE_GH/tags" ;;
  *releases*) cat "$FAKE_GH/releases" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# step <pubspec> <changelog> <tags> <releases>
step() {
  mkdir -p "$tmp/gh"
  rm -f "$tmp/gh/"*
  cp "$1" "$tmp/repo/pubspec.yaml"
  cp "$2" "$tmp/repo/docs/09_Changelog.md"
  if [ -n "$3" ]; then cp "$3" "$tmp/gh/tags"; fi
  if [ -n "$4" ]; then cp "$4" "$tmp/gh/releases"; fi
  : >"$tmp/github_output"
  if (
    cd "$tmp/repo"
    PATH="$tmp/bin:$PATH" FAKE_GH="$tmp/gh" GITHUB_REPOSITORY=o/r \
      RUNNER_TEMP="$tmp/runner" GITHUB_OUTPUT="$tmp/github_output" \
      "${step_shell[@]}" "$tmp/step.sh"
  ) >/dev/null 2>&1; then echo green; else echo red; fi
}
expect "ci: a new version is green" green "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-100" "$tmp/releases")"
expect "ci: and asks for a release" "release=true" "$(head -n 1 "$tmp/github_output")"
expect "ci: nothing new is green" green "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-101" "$tmp/releases")"
expect "ci: and asks for no release" "release=false" "$(head -n 1 "$tmp/github_output")"
expect "ci: no changelog section is red" red "$(step "$tmp/pubspec.yaml" "$tmp/no-section.md" "$tmp/tags-100" "$tmp/releases")"
expect "ci: a bad pubspec is red" red "$(step "$tmp/bad.yaml" "$tmp/changelog.md" "$tmp/tags-100" "$tmp/releases")"
expect "ci: tags that cannot be read are red" red "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "" "$tmp/releases")"
expect "ci: releases that cannot be read are red" red "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-100" "")"
expect "ci: a tag without a release is red" red "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-101" "$tmp/releases-without-101")"

expect "notes" "$(printf -- '- fix one\n- fix two')" "$(CHANGELOG=$tmp/changelog.md "$script" notes 1.0.1)"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"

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
expect "check: the base already has the version" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check "$tmp/tags-100" "$tmp/pubspec.yaml")"
expect "check: that merge releases nothing" yes "$(grep -q 'makes no release' "$tmp/out" && echo yes || echo no)"
expect "check: bad version" fail "$(run "$tmp/bad.yaml" "$tmp/changelog.md" check "$tmp/tags-none")"
expect "check: needs a tags file" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" check)"

expect "plan: bump" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases" "$tmp/base.yaml")"
expect "plan: bump output" "$(printf 'release=true\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.0')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-101" "$tmp/releases" "$tmp/base.yaml" >/dev/null
expect "plan: already released" "$(printf 'release=false\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.1')" "$(cat "$tmp/out")"
run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-110" "$tmp/releases" "$tmp/base.yaml" >/dev/null
expect "plan: lower than last release" "release=false" "$(head -n 1 "$tmp/out")"
expect "plan: lower warns" yes "$(grep -q '::warning::' "$tmp/err" && echo yes || echo no)"
printf 'version: 0.9.0+1\n' >"$tmp/older.yaml"
run "$tmp/base.yaml" "$tmp/changelog.md" plan "$tmp/tags-none" "$tmp/releases" "$tmp/older.yaml" >/dev/null
expect "plan: first release" "$(printf 'release=true\nversion=1.0.0\ntag=v1.0.0\nprevious_tag=')" "$(cat "$tmp/out")"
expect "plan: no section fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/no-section.md" plan "$tmp/tags-100" "$tmp/releases" "$tmp/base.yaml")"

expect "plan: tag without a release fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-101" "$tmp/releases-without-101" "$tmp/base.yaml")"
expect "plan: that error names the tag" yes "$(grep -q "tag v1.0.1 exists" "$tmp/err" && echo yes || echo no)"
expect "plan: a higher tag without a release fails" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-110" "$tmp/releases-without-101" "$tmp/base.yaml")"
expect "plan: a bump needs no release yet" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases-without-101" "$tmp/base.yaml")"
expect "plan: needs a releases file" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100")"
expect "plan: needs the pubspec before the push" fail "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases")"

# Only the push that raised the version releases it.
run "$tmp/pubspec.yaml" "$tmp/no-section.md" plan "$tmp/tags-100" "$tmp/releases" "$tmp/pubspec.yaml" >/dev/null
expect "plan: raised by an earlier push" "$(printf 'release=false\nversion=1.0.1\ntag=v1.0.1\nprevious_tag=v1.0.0')" "$(cat "$tmp/out")"
expect "plan: that says which run to re-run" yes "$(grep -q '::warning::.*re-run' "$tmp/err" && echo yes || echo no)"
: >"$tmp/no-push.yaml"
expect "plan: a manual run is green" pass "$(run "$tmp/pubspec.yaml" "$tmp/changelog.md" plan "$tmp/tags-100" "$tmp/releases" "$tmp/no-push.yaml")"
expect "plan: and releases nothing" "release=false" "$(head -n 1 "$tmp/out")"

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
# Any `gh api .../<name> ...`: prints $FAKE_GH/tags, $FAKE_GH/releases or
# the pubspec of a commit, $FAKE_GH/pubspec-<commit>.
case "$*" in
  *contents/pubspec.yaml?ref=*) ref=${2##*ref=}; cat "$FAKE_GH/pubspec-$ref" ;;
  *matching-refs/tags*) cat "$FAKE_GH/tags" ;;
  *releases*) cat "$FAKE_GH/releases" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# step <pubspec> <changelog> <tags> <releases> [<commit before the push>]
step() {
  mkdir -p "$tmp/gh"
  rm -f "$tmp/gh/"*
  cp "$1" "$tmp/repo/pubspec.yaml"
  cp "$2" "$tmp/repo/docs/09_Changelog.md"
  if [ -n "$3" ]; then cp "$3" "$tmp/gh/tags"; fi
  if [ -n "$4" ]; then cp "$4" "$tmp/gh/releases"; fi
  cp "$tmp/base.yaml" "$tmp/gh/pubspec-main100"
  : >"$tmp/github_output"
  if (
    cd "$tmp/repo"
    PATH="$tmp/bin:$PATH" FAKE_GH="$tmp/gh" GITHUB_REPOSITORY=o/r \
      BEFORE=${5-main100} RUNNER_TEMP="$tmp/runner" GITHUB_OUTPUT="$tmp/github_output" \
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
expect "ci: the commit before the push that cannot be read is red" red "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-100" "$tmp/releases" gone)"
expect "ci: a manual run is green" green "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-100" "$tmp/releases" "")"
expect "ci: and asks for no release" "release=false" "$(head -n 1 "$tmp/github_output")"
expect "ci: a tag without a release is red" red "$(step "$tmp/pubspec.yaml" "$tmp/changelog.md" "$tmp/tags-101" "$tmp/releases-without-101")"

# --- The release job as a whole (its two `run:` steps from ci.yml), for a
# few merges in different orders. The fake `gh` remembers what was published:
# $FAKE_GH/tags, $FAKE_GH/releases and $FAKE_GH/published/<tag>/ (the commit,
# the notes and the files).
# This does not cover what only GitHub does: the order jobs wait in
# (`queue: max`) and where the artifacts come from (the same run).
awk '
  /^      - / { in_step = 0; in_run = 0 }
  /^      - name: Create the release$/ { in_step = 1 }
  in_run { sub(/^          /, ""); print }
  in_step && /^        run: \|$/ { in_run = 1 }
' "$workflow" >"$tmp/create.sh"
expect "ci: the create step was found" yes "$(grep -q 'gh release create' "$tmp/create.sh" && echo yes || echo no)"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  *contents/pubspec.yaml?ref=*) ref=${2##*ref=}; echo "version: $ref+1"; exit ;;
  *matching-refs/tags*) cat "$FAKE_GH/tags"; exit ;;
  *"/releases "*) cat "$FAKE_GH/releases"; exit ;;
  "release create "*) ;;
  *) exit 1 ;;
esac
# Like gh 2.89: a draft until every file is uploaded, deleted when an upload
# fails, so neither the tag nor the release is published. (A job killed
# meanwhile can leave the draft: docs/11.)
if [ -e "$FAKE_GH/upload-fails" ]; then exit 1; fi
tag=$3
shift 3
out=$FAKE_GH/published/$tag
mkdir -p "$(dirname "$out")"
mkdir "$out"
while [ $# -gt 0 ]; do
  case "$1" in
    --target) echo "$2" >"$out/commit"; shift 2 ;;
    --notes-file) cp "$2" "$out/notes"; shift 2 ;;
    --notes-start-tag) echo "$2" >"$out/previous"; shift 2 ;;
    --generate-notes) shift ;;
    --*) shift 2 ;;
    *) cp "$1" "$out/"; shift ;;
  esac
done
echo "refs/tags/$tag" >>"$FAKE_GH/tags"
echo "$tag" >>"$FAKE_GH/releases"
EOF

# scenario: nothing published yet but v1.0.0.
scenario() {
  rm -rf "$tmp/gh"
  mkdir -p "$tmp/gh"
  echo refs/tags/v1.0.0 >"$tmp/gh/tags"
  echo v1.0.0 >"$tmp/gh/releases"
}
# release <commit> <version> <version before>: the release job of the run
# that built <commit>, pushed on a main that had <version before>. Prints
# released, nothing or red. (The fake `gh` reads the version from the name of
# the commit before the push.)
release() {
  local commit=$1 version=$2 before=$3 dir abi
  dir=$(mktemp -d "$tmp/run.XXXX")
  mkdir -p "$dir/docs" "$dir/runner" "$dir/dist/apk" "$dir/dist/symbols"
  ln -s "$root/tool" "$dir/tool"
  printf 'version: %s+1\n' "$version" >"$dir/pubspec.yaml"
  printf '## v%s: x\n\n- notes from %s\n' "$version" "$commit" >"$dir/docs/09_Changelog.md"
  for abi in arm64-v8a armeabi-v7a x86_64; do
    echo "apk $abi from $commit" >"$dir/dist/apk/app-$abi-release.apk"
  done
  echo "symbols from $commit" >"$dir/dist/symbols/app.android-arm64.symbols"
  export PATH="$tmp/bin:$PATH" FAKE_GH="$tmp/gh" GITHUB_REPOSITORY=o/r \
    GITHUB_SERVER_URL=https://example.test GITHUB_SHA=$commit BEFORE=$before \
    RUNNER_TEMP="$dir/runner" GITHUB_OUTPUT="$dir/output" \
    GITHUB_STEP_SUMMARY="$dir/summary"
  out() { sed -n "s/^$1=//p" "$dir/output"; }
  if ! (cd "$dir" && "${step_shell[@]}" "$tmp/step.sh") >/dev/null 2>&1; then
    echo red
  elif [ "$(out release)" != true ]; then
    echo nothing
  elif (cd "$dir" && VERSION=$(out version) TAG=$(out tag) PREVIOUS_TAG=$(out previous_tag) BUILD=7 \
    "${step_shell[@]}" "$tmp/create.sh") >/dev/null 2>&1; then
    echo released
  else
    echo red
  fi
}
published() { cat "$tmp/gh/published/$1/commit" 2>/dev/null || echo none; }

scenario
expect "merges: A raised the version, built first" released "$(release A 1.0.1 1.0.0)"
expect "merges: B, same version, releases nothing" nothing "$(release B 1.0.1 1.0.1)"
expect "merges: v1.0.1 is A" A "$(published v1.0.1)"

scenario
expect "merges: B, same version, built first, waits for A" nothing "$(release B 1.0.1 1.0.1)"
expect "merges: then A (or A re-run) releases it" released "$(release A 1.0.1 1.0.0)"
expect "merges: v1.0.1 is A, not B" A "$(published v1.0.1)"
files=$tmp/gh/published/v1.0.1
expect "merges: its APKs, symbols and notes are all A's" "3 1 1" \
  "$(cat "$files"/*.apk | grep -c 'from A$') $(unzip -p "$files/ludorank-v1.0.1-symbols.zip" | grep -c 'from A$') $(grep -c 'from A$' "$files/notes")"
expect "merges: the checksums match the files" yes "$(cd "$files" && sha256sum --quiet -c SHA256SUMS.txt >/dev/null 2>&1 && echo yes || echo no)"

scenario
expect "A never built: its version is not released by B" nothing "$(release B 1.0.1 1.0.1)"
expect "A never built: raising it again releases" released "$(release C 1.0.2 1.0.1)"
expect "A never built: notes since the last release" v1.0.0 "$(cat "$tmp/gh/published/v1.0.2/previous")"

scenario
expect "two versions in order: the first" released "$(release A 1.0.1 1.0.0)"
expect "two versions in order: the second" released "$(release C 1.0.2 1.0.1)"
expect "two versions in order: notes since the first" v1.0.1 "$(cat "$tmp/gh/published/v1.0.2/previous")"

scenario
expect "two versions, the higher built first" released "$(release C 1.0.2 1.0.1)"
expect "two versions: the lower is skipped" nothing "$(release A 1.0.1 1.0.0)"
expect "two versions: and never published" none "$(published v1.0.1)"

scenario
touch "$tmp/gh/upload-fails"
expect "an upload that fails is red" red "$(release A 1.0.1 1.0.0)"
rm "$tmp/gh/upload-fails"
expect "and a re-run releases it" released "$(release A 1.0.1 1.0.0)"

scenario
echo refs/tags/v1.0.1 >>"$tmp/gh/tags"
expect "a tag without a release is red" red "$(release A 1.0.1 1.0.0)"
expect "and stays red for the next version" red "$(release C 1.0.2 1.0.1)"

expect "notes" "$(printf -- '- fix one\n- fix two')" "$(CHANGELOG=$tmp/changelog.md "$script" notes 1.0.1)"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"

#!/usr/bin/env bash
# The app's version (pubspec.yaml) decides when CI makes a GitHub Release.
#
# A release is made by the push that raises the version in pubspec.yaml
# (without the +build part) above the highest vX.Y.Z tag: merging a pull
# request that raises it releases that merge, every other merge to main
# builds as usual, even while that release is still on its way.
# Its notes are its own section in docs/09_Changelog.md, under a heading
# `## vX.Y.Z...` (until the next `## ` heading).
#
# Usage:
#   tool/ci/release_version.sh check <tags-file> [<base-pubspec>]
#       Pull requests. Fails if the version is not X.Y.Z, is lower than the
#       base branch's or the highest tag's, or is about to be released without
#       a changelog section.
#   tool/ci/release_version.sh plan <tags-file> <releases-file> <previous-pubspec>
#       Release job. Prints release=true|false, version=, tag=,
#       previous_tag= (lines for $GITHUB_OUTPUT). Fails if the highest tag
#       has no published release (<releases-file>: the tag name of every
#       published release, one per line). <previous-pubspec>: pubspec.yaml as
#       it was before this push; empty for a manual run (no push, so never a
#       release).
#   tool/ci/release_version.sh notes <version>
#       Prints the changelog section of that version.
#
# <tags-file> holds one tag or ref per line (refs/tags/ is dropped; anything
# that is not vX.Y.Z is ignored). PUBSPEC and CHANGELOG can point to other
# files (tests).
set -euo pipefail

PUBSPEC=${PUBSPEC:-pubspec.yaml}
CHANGELOG=${CHANGELOG:-docs/09_Changelog.md}

# Prints the X.Y.Z of the `version:` line of a pubspec (on stdin), or
# nothing if there is no valid one.
pubspec_version() {
  sed -n -E 's/^version:[[:space:]]*["'\'']?([0-9]+\.[0-9]+\.[0-9]+)(\+[0-9]+)?["'\'']?[[:space:]]*(#.*)?$/\1/p' |
    head -n 1
}

# Succeeds if X.Y.Z $1 is higher than X.Y.Z $2 (numbers, not text: 1.0.10 >
# 1.0.9).
version_gt() {
  local a b i
  IFS=. read -r -a a <<<"$1"
  IFS=. read -r -a b <<<"$2"
  for i in 0 1 2; do
    if ((10#${a[i]} > 10#${b[i]})); then return 0; fi
    if ((10#${a[i]} < 10#${b[i]})); then return 1; fi
  done
  return 1
}

# Reads tags or refs on stdin, prints the highest vX.Y.Z tag (or nothing).
latest_tag() {
  local best='' ref version
  while IFS= read -r ref; do
    ref=${ref#refs/tags/}
    [[ $ref =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || continue
    version=${BASH_REMATCH[1]}
    if [ -z "$best" ] || version_gt "$version" "${best#v}"; then
      best=v$version
    fi
  done
  printf '%s' "$best"
}

# Prints the changelog section of version $1 (from $CHANGELOG, or stdin if
# given -), without its heading and without leading or trailing blank lines.
changelog_section() {
  local version=$1 file=${2:-$CHANGELOG}
  awk -v heading="## v$version" '
    found && /^## / { exit }
    found { lines[n++] = $0; next }
    index($0, heading) == 1 {
      rest = substr($0, length(heading) + 1)
      if (rest == "" || rest ~ /^[^0-9.]/) found = 1
    }
    END {
      first = 0; while (first < n && lines[first] ~ /^[[:space:]]*$/) first++
      last = n - 1; while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
      for (i = first; i <= last; i++) print lines[i]
    }
  ' "$file"
}

current_version() {
  local version
  version=$(pubspec_version <"$PUBSPEC")
  if [ -z "$version" ]; then
    echo "::error file=$PUBSPEC::version must look like 1.2.3+4 (X.Y.Z, then an optional +build)" >&2
    return 1
  fi
  printf '%s' "$version"
}

cmd_check() {
  local tags_file=$1 base_pubspec=${2:-} version latest base
  version=$(current_version)
  latest=$(latest_tag <"$tags_file")

  if [ -n "$base_pubspec" ]; then
    base=$(pubspec_version <"$base_pubspec")
    if [ -n "$base" ] && version_gt "$base" "$version"; then
      echo "::error file=$PUBSPEC::version $version is lower than $base on the base branch" >&2
      return 1
    fi
  fi

  if [ -n "$latest" ] && version_gt "${latest#v}" "$version"; then
    echo "::error file=$PUBSPEC::version $version is lower than the last release $latest" >&2
    return 1
  fi
  if [ -n "$latest" ] && [ "v$version" = "$latest" ]; then
    echo "Version $version is already released ($latest): merging makes no release."
    return 0
  fi

  if [ -n "${base:-}" ] && [ "$base" = "$version" ]; then
    echo "The base branch already has version $version: merging makes no release (the push that raised it does)."
    return 0
  fi

  if [ -z "$(changelog_section "$version")" ]; then
    echo "::error file=$CHANGELOG::merging releases v$version: add its section to $CHANGELOG (a '## v$version: ...' heading with what changed under it)" >&2
    return 1
  fi
  echo "Merging this releases v$version (last release: ${latest:-none})."
}

cmd_plan() {
  local tags_file=$1 releases_file=$2 previous_pubspec=$3 version latest previous
  version=$(current_version)
  latest=$(latest_tag <"$tags_file")

  # Made by hand, or left by a release that failed half way. Never "already
  # released": that would skip this version (and any lower one) for good,
  # with a green run.
  if [ -n "$latest" ] && ! grep -qxF "$latest" "$releases_file"; then
    echo "::error::tag $latest exists but has no published release. Delete the tag, then re-run all the jobs of the run that raised the version" >&2
    return 1
  fi
  if [ -n "$latest" ] && ! version_gt "$version" "${latest#v}"; then
    if [ "v$version" != "$latest" ]; then
      echo "::warning::version $version is lower than the last release $latest: no release" >&2
    fi
    printf 'release=false\nversion=%s\ntag=v%s\nprevious_tag=%s\n' "$version" "$version" "$latest"
    return 0
  fi
  # Raised by an earlier push whose release is not out (yet, or its run
  # failed). That run releases it, so nothing merged later gets in.
  previous=$(pubspec_version <"$previous_pubspec")
  if [ -z "$previous" ] || ! version_gt "$version" "$previous"; then
    echo "::warning::v$version is not released yet, and this push did not raise the version: no release here. If the run of the push that raised it failed, re-run that run" >&2
    printf 'release=false\nversion=%s\ntag=v%s\nprevious_tag=%s\n' "$version" "$version" "$latest"
    return 0
  fi
  if [ -z "$(changelog_section "$version")" ]; then
    echo "::error file=$CHANGELOG::no '## v$version' section in $CHANGELOG: no release notes" >&2
    return 1
  fi
  printf 'release=true\nversion=%s\ntag=v%s\nprevious_tag=%s\n' "$version" "$version" "$latest"
}

main() {
  case "${1:-}" in
    check) [ $# -ge 2 ] || { echo "usage: $0 check <tags-file> [<base-pubspec>]" >&2; return 2; }; cmd_check "$2" "${3:-}" ;;
    plan) [ $# -eq 4 ] || { echo "usage: $0 plan <tags-file> <releases-file> <previous-pubspec>" >&2; return 2; }; cmd_plan "$2" "$3" "$4" ;;
    notes) [ $# -eq 2 ] || { echo "usage: $0 notes <version>" >&2; return 2; }; changelog_section "$2" ;;
    *) echo "usage: $0 check|plan|notes ..." >&2; return 2 ;;
  esac
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi

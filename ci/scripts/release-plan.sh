#!/usr/bin/env bash
# Decides which release path a run takes and for which version. Run in the plugin repo's checkout
# (full history and tags). Inputs come from the environment:
#   EVENT           github.event_name: push or workflow_dispatch
#   REF_TYPE        github.ref_type: tag or branch
#   REF_NAME        github.ref_name
#   DEFAULT_BRANCH  the repo's default branch
#   HEAD_MESSAGE    the pushed head commit's message (push to a branch)
#   INPUT_VERSION   manual run: the version to release (X.Y.Z or vX.Y.Z); wins over INPUT_BUMP
#   INPUT_BUMP      manual run: patch (default), minor or major
#   MANIFEST        the plugin manifest that holds "version"
#   CHANGELOG       the changelog file (default CHANGELOG.md)
# Prints mode=, version= and tag= lines (to $GITHUB_OUTPUT when set, else to stdout):
#   tag       a release tag was pushed: publish it
#   commit    a "chore(release): vX.Y.Z" commit was pushed to the default branch: tag it, publish
#   dispatch  a manual run: make the release commit, tag it, publish
#   none      the release commit is already tagged: nothing to do
set -euo pipefail

: "${EVENT:?}" "${REF_TYPE:?}" "${REF_NAME:?}" "${DEFAULT_BRANCH:?}" "${MANIFEST:?}"
head_message="${HEAD_MESSAGE:-}"
input_version="${INPUT_VERSION:-}"
input_bump="${INPUT_BUMP:-}"
changelog="${CHANGELOG:-CHANGELOG.md}"
version_re='^[0-9]+\.[0-9]+\.[0-9]+$'

die() {
  echo "::error::$1"
  exit 1
}

# gt A B: true when version A is above version B.
gt() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]
}

[ -f "$MANIFEST" ] || die "no plugin manifest at $MANIFEST"
manifest_version="$(jq -r '.version // empty' "$MANIFEST")"
[[ "$manifest_version" =~ $version_re ]] || die "no X.Y.Z version in $MANIFEST"

# The newest release among the tags (vX.Y.Z or X.Y.Z), without the "v"; empty when there is none.
newest="$(git tag -l | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' | sed 's/^v//' | sort -V | tail -1 || true)"

on_default_branch() {
  if [ "$REF_TYPE" != branch ] || [ "$REF_NAME" != "$DEFAULT_BRANCH" ]; then
    die "releases are made from $DEFAULT_BRANCH, not from $REF_TYPE $REF_NAME"
  fi
}

mode=""
version=""
case "$EVENT/$REF_TYPE" in
  push/tag)
    [[ "$REF_NAME" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "not a release tag: $REF_NAME"
    version="${REF_NAME#v}"
    [ "$version" = "$manifest_version" ] \
      || die "tag $REF_NAME does not match version $manifest_version in $MANIFEST"
    mode=tag
    ;;
  push/branch)
    on_default_branch
    first_line="${head_message%%$'\n'*}"
    [[ "$first_line" =~ ^chore\(release\):\ v([0-9]+\.[0-9]+\.[0-9]+)$ ]] \
      || die "the head commit is not a release commit (chore(release): vX.Y.Z): $first_line"
    version="${BASH_REMATCH[1]}"
    [ "$version" = "$manifest_version" ] \
      || die "the commit says v$version but $MANIFEST says $manifest_version"
    if git rev-parse -q --verify "refs/tags/v$version" > /dev/null; then
      if [ "$(git rev-parse "refs/tags/v$version^{commit}")" = "$(git rev-parse HEAD)" ]; then
        echo "::notice::v$version is already tagged at this commit; nothing to do" >&2
        mode=none
      else
        die "tag v$version already exists on another commit"
      fi
    else
      if [ -n "$newest" ] && ! gt "$version" "$newest"; then
        die "v$version is not above the newest release tag ($newest)"
      fi
      grep -qF "## [$version]" "$changelog" 2> /dev/null \
        || die "$changelog has no section for $version; regenerate it for the release"
      mode=commit
    fi
    ;;
  workflow_dispatch/*)
    on_default_branch
    if [ -n "$input_version" ]; then
      version="${input_version#v}"
      [[ "$version" =~ $version_re ]] || die "not a version (X.Y.Z): $input_version"
    else
      # Bump from whichever is ahead: the newest tag, or a manifest version that was never tagged.
      base="$manifest_version"
      if [ -n "$newest" ] && gt "$newest" "$base"; then base="$newest"; fi
      IFS=. read -r major minor patch <<< "$base"
      case "${input_bump:-patch}" in
        patch) version="$major.$minor.$((patch + 1))" ;;
        minor) version="$major.$((minor + 1)).0" ;;
        major) version="$((major + 1)).0.0" ;;
        *) die "unknown bump: $input_bump (patch, minor or major)" ;;
      esac
    fi
    if git rev-parse -q --verify "refs/tags/v$version" > /dev/null; then
      die "tag v$version already exists"
    fi
    if [ -n "$newest" ] && ! gt "$version" "$newest"; then
      die "v$version is not above the newest release tag ($newest)"
    fi
    mode=dispatch
    ;;
  *)
    die "release.yml does not handle a $EVENT event on a $REF_TYPE"
    ;;
esac

echo "release plan: mode $mode, version $version" >&2
printf 'mode=%s\nversion=%s\ntag=v%s\n' "$mode" "$version" "$version" >> "${GITHUB_OUTPUT:-/dev/stdout}"

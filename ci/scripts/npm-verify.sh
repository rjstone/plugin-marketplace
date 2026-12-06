#!/usr/bin/env bash
# Checks that a run may publish an npm package: the ref is a vX.Y.Z tag, the tagged commit is a
# "chore(release): vX.Y.Z" commit on the default branch, and the tag equals the package version.
# Stands in for a tag ruleset (which can't exempt GITHUB_TOKEN): a stray tag on any other commit
# must not publish. Run in a full-history checkout of the tag.
#   npm-verify.sh PACKAGE_DIR
# Env: REF_TYPE (tag or branch), REF_NAME (the tag), DEFAULT_BRANCH.
set -euo pipefail

dir="${1:?usage: npm-verify.sh PACKAGE_DIR}"
: "${REF_TYPE:?}" "${REF_NAME:?}" "${DEFAULT_BRANCH:?}"

if [ "$REF_TYPE" != tag ] || ! [[ "$REF_NAME" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "run this workflow on a vX.Y.Z tag, not on $REF_TYPE $REF_NAME" >&2
  exit 1
fi

subject=$(git log -1 --format=%s HEAD)
if [ "$subject" != "chore(release): $REF_NAME" ]; then
  echo "::error::$REF_NAME is not on a release commit (subject: $subject)"
  exit 1
fi
if ! git merge-base --is-ancestor HEAD "origin/$DEFAULT_BRANCH"; then
  echo "::error::$REF_NAME is not on $DEFAULT_BRANCH's history"
  exit 1
fi
echo "$REF_NAME: release commit on $DEFAULT_BRANCH"

version=$(node -p 'require("./" + process.argv[1] + "/package.json").version' "$dir")
if [ "v$version" != "$REF_NAME" ]; then
  echo "tag $REF_NAME != $dir/package.json version $version" >&2
  exit 1
fi

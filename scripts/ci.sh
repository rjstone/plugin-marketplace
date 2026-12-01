#!/usr/bin/env bash
# This repo's own checks. The shared check workflow (plugin-check.yml) runs it in CI; run it
# by hand before committing. Claude Code validation is separate (see CLAUDE.md).
set -euo pipefail
cd "$(dirname "$0")/.."

npm test
node scripts/build.ts --check
npm run typecheck
# The shared CI's script tests. shellcheck and actionlint run in ci-self-test.yml instead,
# because the runner of the check workflow doesn't install them.
bash ci/tests/run.sh

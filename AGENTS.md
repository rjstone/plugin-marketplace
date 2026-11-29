# AGENTS.md

Instructions for coding agents (any harness) working in this repository. `CLAUDE.md` imports
this file.

## What this repo is

Shared GitHub Actions CI for the maintainer's plugin repos: four reusable workflows, one
composite action and the bash scripts they run. `README.md` documents the callers, the inputs and
the `scripts/ci.sh` contract.

## Layout

| Path | What it is |
|---|---|
| `.github/workflows/check.yml`, `badges.yml`, `release.yml`, `notify-marketplace.yml` | the reusable workflows (`workflow_call`); `check.yml` calls `badges.yml`, `release.yml` calls `notify-marketplace.yml` |
| `.github/workflows/self-test.yml` | this repo's own CI |
| `actions/validate/` | composite action and `validate.sh`: `claude plugin validate` at the version pinned in its `package.json` |
| `scripts/` | `count-tests.sh`, `badge-spec.sh`, `badges.sh`, `release-plan.sh`, `release-prepare.sh`, `run-template-drift.sh`; `badges/` holds the npm project that locks badge-maker, `render-logo.cjs` and `logos/` (Simple Icons SVGs a badge line can name) |
| `tests/` | `test-*.sh` (source `tests/lib.sh`), `run.sh`, fixture logs and a fixture plugin |

## Rules

- No plugin-specific logic anywhere in this repo.
- Never `${{ }}` inside a `run:` block: pass values through `env:`.
- Every workflow has a top-level `permissions:`; jobs grant the least they need. Every checkout
  sets `persist-credentials: false`.
- Third-party actions are pinned to a commit SHA with the version in a trailing comment. Look the
  SHA up, never write it from memory.
- Pins live here and nowhere else: `@anthropic-ai/claude-code` (an exact version) in
  `actions/validate/package.json`, which `validate.sh` reads and runs with npx,
  `badge-maker` (an exact version) in `scripts/badges/package.json`, with every dependency locked
  in `scripts/badges/package-lock.json`, the Node version in `check.yml`, actionlint in
  `self-test.yml`. To change badge-maker, edit `package.json` and regenerate the lockfile with
  `npm install --package-lock-only --ignore-scripts` in `scripts/badges`; never edit the lockfile
  by hand.
- Dependabot (`.github/dependabot.yml`) opens pull requests for the action pins (one grouped PR),
  badge-maker and the Claude Code CLI version. Read the `self-test` run on such a PR before
  merging: a merge reaches every plugin repo at once. actionlint (a tarball and its sha256) and
  the Node version are updated by hand.
- npm packages never run in a job that holds a write token: `badges.yml` renders badges in
  `render-badges` (read-only) and pushes them from `push-badges`, which runs only git (no
  checkout, no plugin-ci scripts, no npm, npx or node).
  `release.yml` follows the same split: `plan` runs the repo's `scripts/release.sh` and npm tools
  under a read-only token and hands over a patch; `push` holds the write token and runs only git.
- The shared workflows fetch their scripts from `job.workflow_repository` at `job.workflow_sha`
  (the workflow file's own repo and commit), falling back to this repo's `main` if a value is
  empty; the step prints which it used. There is no ref input. `.github/actionlint.yaml`
  ignores actionlint's complaint about those two properties until a release knows them.
- The "Fetch plugin-ci scripts" step is copied into `check.yml`, `badges.yml` and `release.yml`
  (once each) and must stay byte-identical; `tests/test-workflows.sh` checks
  it. Change all copies together.
- Scripts start with `#!/usr/bin/env bash` and `set -euo pipefail` and pass `shellcheck`.
- No em dashes in any file; use "-" or rephrase.
- This repo is public: no secrets, account names or home-directory paths in any file.

## Releases: there are none

Callers use `@main`, so `main` must always work. Change scripts test-first (a failing
`tests/test-*.sh` case, then the fix). Read the `self-test` run before you start and after every
push to `main`; a red `main` breaks every plugin repo's CI. To try a risky change on a branch,
call it from a plugin repo with `@<branch>` (see `README.md`).

## Checks before committing

```sh
bash tests/run.sh
shellcheck scripts/*.sh actions/validate/*.sh tests/*.sh
actionlint
```

## Commits

Conventional commits (`feat:`, `fix:`, `test:`, `docs:`, `ci:`, `chore:`). Commit straight to
`main` unless a change is large enough to want review on a branch. Cloud agent sessions cannot
push tags.

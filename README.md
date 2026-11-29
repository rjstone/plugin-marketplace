# plugin-ci

Shared GitHub Actions CI for the plugin repos of one maintainer. Instead of copying the same
workflows into every plugin repo, each repo keeps three small caller files that point here:

- `check.yml`: the repo's own checks, Claude Code plugin validation at a pinned CLI version,
  test counts and README badges.
- `release.yml`: a GitHub Release from git-cliff notes, after a check that the tag matches the
  plugin manifest's version.
- `notify-marketplace.yml`: starts the marketplace repo's update workflow after a release.

There are no releases here: callers use `@main`, so `main` must always work. The action pins
(`actions/checkout`, `actions/setup-node`, `actions/upload-artifact`,
`actions/download-artifact`, `actions/create-github-app-token`, `orhun/git-cliff-action`,
`softprops/action-gh-release`), the Claude Code CLI version, `badge-maker` (an exact version in
`scripts/badges/package.json`, with every dependency locked by integrity hash in
`scripts/badges/package-lock.json`) and the Node version live in this repo and nowhere else. The
scripts have no plugin-specific logic.

## Callers

Copy these into a plugin repo as `.github/workflows/<name>.yml`.

`check.yml`:

```yaml
name: check
on: [push, pull_request]
permissions:
  contents: read
jobs:
  check:
    permissions:
      contents: write   # for the nested badges job; the nested check job lowers it to read
    uses: rjstone/plugin-ci/.github/workflows/check.yml@main
```

Every caller of `check.yml` must grant `contents: write` to the call. GitHub rejects a call
whose nested jobs ask for more than the caller grants, even when the job that asks
(`push-badges`) is skipped on that run. Every other nested job lowers its own token to
`contents: read`, and only `push-badges` uses the write grant.

`release.yml`:

```yaml
name: release
on:
  push:
    tags: ['v[0-9]+.[0-9]+.[0-9]+']
permissions: {}
jobs:
  release:
    permissions:
      contents: write
    uses: rjstone/plugin-ci/.github/workflows/release.yml@main
```

`notify-marketplace.yml`:

```yaml
name: notify-marketplace
on:
  push:
    tags: ['v*.*.*', '[0-9]*.[0-9]*.[0-9]*']
  workflow_dispatch:
    inputs:
      tag:
        description: Release tag to report (empty = the latest vX.Y.Z tag)
        required: false
        type: string
permissions:
  contents: read
jobs:
  notify:
    uses: rjstone/plugin-ci/.github/workflows/notify-marketplace.yml@main
    with:
      tag: ${{ inputs.tag }}
      client-id: ${{ vars.MARKETPLACE_APP_CLIENT_ID }}
    secrets:
      private-key: ${{ secrets.MARKETPLACE_APP_PRIVATE_KEY }}
```

## Inputs

### check.yml

| Input | Type | Default | Meaning |
|---|---|---|---|
| `plugin-path` | string | `.` | Folder that holds `.claude-plugin/plugin.json`. |
| `validate-directory` | boolean | `true` | Also validate with the plugin-directory profile. |
| `plugin-tests` | boolean | `false` | Also run `claude plugin test` on the plugin folder. |
| `fetch-depth` | number | `1` | Checkout depth (`0` = full history). |
| `badges` | boolean | `true` | Render and push badges on pushes to the default branch. |
| `template-repo` | string | empty | `owner/repo` of the template the repo was made from; empty = no drift report (see "Template drift"). |
| `repository` | string | empty | Repository to check out (empty = the caller's). Only this repo's self-test sets it. |
| `ref` | string | empty | Ref to check out (empty = the caller's). Only this repo's self-test sets it. |

With `badges` on, a push to the default branch then calls `badges.yml` (below) with the badge
lines for the run: `check` (with the GitHub Actions logo), `tests`, `version` and `license` from
the plugin manifest, then the lines `scripts/ci.sh` appended to `$CI_BADGES`.

#### Template drift

With `template-repo` set, the `check` job runs `scripts/run-template-drift.sh` after validation.
It fetches the `maintenance` branch of that repository and runs its `scripts/template-drift.sh`
from the repo root; that script compares the repo's shared files with the template's default
branch and prints one warning per differing file. The template owns the script and the list of
shared files, so plugin repos carry no copy of either.

- In a plugin repo the step never fails the run: a branch that can't be fetched, a missing
  script and a script that exits non-zero are all warnings.
- In the template itself (the calling repository is `template-repo`) the script's exit code is
  passed on, so the template's own check fails when its list names a path it no longer has.
- The step runs code from the template's `maintenance` branch with the `check` job's read-only
  token. Only name a template you control.

### badges.yml

Renders badge lines and publishes them on the calling repo's orphan branch `badges`. `check.yml`
calls it; a repo that runs its own test workflow can call it directly:

```yaml
  badges:
    needs: test
    if: ${{ always() && github.event_name == 'push' && github.ref == 'refs/heads/main' }}
    permissions:
      contents: write
    uses: rjstone/plugin-ci/.github/workflows/badges.yml@main
    with:
      spec: ${{ needs.test.outputs.badge-spec }}
      keep-others: true
```

| Input | Type | Default | Meaning |
|---|---|---|---|
| `spec` | string (required) | none | Badge lines, one per line: `name\|label\|message\|color`, with an optional fifth field naming a logo in `scripts/badges/logos/`. Each becomes `<name>.svg`. |
| `keep-others` | boolean | `false` | Keep the badges already on the branch that this call does not render. Set it in every caller when several workflows of one repo publish badges. |

The caller decides when to publish: only for pushes or scheduled runs on the default branch,
never for pull requests (a fork's pull request must not publish its numbers).

- `render-badges` (token `contents: read`) renders the lines with badge-maker, installed by
  `npm ci --ignore-scripts` from the lockfile in `scripts/badges`, and uploads the SVG files as
  the artifact `plugin-ci-badges` (kept for 1 day).
- `push-badges` (token `contents: write`) checks out nothing, fetches no plugin-ci scripts and
  runs no npm, npx or node: it downloads the artifact, refuses it unless it holds at least one
  file and every file is a `<name>.svg` (lowercase letters, digits and hyphens) that starts with
  `<svg`, and pushes the files as the single commit of the branch. With `keep-others` it first
  carries over the badges already there, and pushes only if the branch has not moved since it
  read them (three tries).

So third-party npm code never runs in the job that holds the write token.

### release.yml

| Input | Type | Default | Meaning |
|---|---|---|---|
| `plugin-path` | string | `.` | Folder that holds `.claude-plugin/plugin.json`. |
| `cliff-config` | string | `cliff.toml` | git-cliff configuration file. |

The caller's job must grant `contents: write`. A tag (without its `v`) that differs from
`version` in the manifest fails the job.

### notify-marketplace.yml

| Input | Type | Default | Meaning |
|---|---|---|---|
| `tag` | string | empty | Release tag to report (empty = the pushed tag, else the latest `vX.Y.Z` tag). |
| `client-id` | string (required) | none | Client ID of the GitHub App installed on the marketplace repo. |
| `marketplace-owner` | string | `rjstone` | Owner of the marketplace repo. |
| `marketplace-repo` | string | `plugin-marketplace` | Name of the marketplace repo. |

Secret `private-key` (required): a private key (`.pem`) generated for the App. The App needs only
"Actions: Read and write". The workflow checks out nothing and runs no repo code.

## The `scripts/ci.sh` contract

`check.yml` runs `bash scripts/ci.sh` from the repo root if the file exists. The script:

- holds every check that is the repo's own: tests, generated-file freshness, type check, icon
  copies, skill version bumps, pins;
- does not run `claude plugin validate`: the shared workflow does, at its pinned version;
- needs no secrets and gets none (a read-only token);
- works with `CI_BASE_SHA` and `CI_BADGES` unset, so it also runs by hand.

Environment it gets:

- `CI_BASE_SHA`: the pull request base commit, else the commit before the push. It is all zeros on
  the first push of a branch or tag, and with the default `fetch-depth: 1` the commit it names is
  usually not in the clone. A script that compares against it must treat a missing or all-zero
  base as "nothing to compare"; a caller that needs history sets `fetch-depth: 0`.
- `CI_BADGES`: a file the script may append extra badge lines to, one `name|label|message|color`
  per line.

Test counts come from the combined log of `scripts/ci.sh` and the validation step. Three summary
forms are recognised, every summary in the log is added up, and skipped tests count as neither
passed nor failed:

- node:test (TAP, as printed when output is piped): `# pass N` and `# fail N`.
- unittest: `Ran N tests`, then `OK` or `FAILED (failures=F, errors=E, skipped=S)`.
- `claude plugin test`: `N pass` and `N fail`.

## Trying a branch

A called workflow fetches this repo's scripts from its own repository and commit
(`job.workflow_repository` and `job.workflow_sha`), so the workflow and its scripts always come
from the same commit. To try a branch of plugin-ci from a plugin repo, change only the ref:

```yaml
    uses: rjstone/plugin-ci/.github/workflows/check.yml@my-branch
```

This repo's own `self-test.yml` calls `./.github/workflows/check.yml`, so every push here tests
the workflow and the scripts of that commit together. Those two context properties exist on
GitHub.com, not on GitHub Enterprise Server.

## Running the tests locally

```sh
bash tests/run.sh
shellcheck scripts/*.sh actions/validate/*.sh tests/*.sh
actionlint
```

The tests are bash, need no network and use fixture logs and a fixture plugin under
`tests/fixtures/`.

## The validate action

`actions/validate` is a composite action for workflows that are not the shared ones and need the
same pinned `claude plugin validate`: `uses: rjstone/plugin-ci/actions/validate@main`.

| Input | Default | What it does |
|---|---|---|
| `plugin-path` | `.` | Folder of the plugin, relative to the working directory. |
| `validate-directory` | `true` | Also validate with the plugin-directory profile. |
| `plugin-tests` | `false` | Also run the plugin's unit tests. |
| `working-directory` | `.` | Folder to run in (the repository root, normally). |

The caller must have Node available (run `actions/setup-node` first), because the script uses `npx`.

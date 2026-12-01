# Move plugin-ci into plugin-marketplace: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move everything in `rjstone/plugin-ci` into `rjstone/plugin-marketplace`, so that every reference to the CI repo comes from one config value per repo, then switch plugins over and retire plugin-ci.

**Architecture:**
- plugin-ci is imported with history under `ci/`. Its four reusable workflows move to `.github/workflows/plugin-*.yml`.
- The marketplace generator keeps a set of "CI reference" lines in step with `ci: {repo, ref}` in `marketplace.config.ts`:
  - every cross-repo `uses:` line that names a shared workflow or the validate action
  - the script-fetch fallback
- The template generator writes its three caller workflows from `ci` in `plugin.config.json`.

**Tech Stack:** Node ≥ 22.18 TypeScript (erasable syntax, `node:test`), bash + shellcheck, actionlint, GitHub Actions reusable workflows.

**Spec:** `docs/superpowers/specs/2026-12-01-ci-into-marketplace-design.md`

**Deviation from the spec:** the spec's step 1 spike (how `./` resolves inside a called workflow) is dropped. Inner calls between shared workflows use full `owner/repo/...@ref` references that the generator rewrites. That works whichever way `./` resolves, so the spike can't change anything.

## Global Constraints

- Reusable workflows sit directly in `.github/workflows/`. A job's `uses:` is a literal string.
- Never `${{ }}` inside `run:`. Pass values through `env:`.
- Every workflow has a top-level `permissions:`. Every checkout sets `persist-credentials: false`.
- Third-party actions stay SHA-pinned, with the version in a trailing comment. Never write a SHA from memory.
- npm never runs in a job that holds a write token (the badges and release split stays as it is).
- The "Fetch plugin-ci scripts" step stays byte-identical across `plugin-check.yml`, `plugin-badges.yml` and `plugin-release.yml`.
- Scripts start with `#!/usr/bin/env bash` and `set -euo pipefail`, and pass shellcheck.
- No em dashes in any file from plugin-ci (its rule carries over to `ci/`).
- Generated files are never edited by hand. `node scripts/build.ts --check` fails when they're stale.
- Marketplace commits go to `main` (repo rule; the user approved). Template commits go to `main`.
- plugin-ci's `main` keeps working until Task 7 is done.

## Review Focus

1. **A fork changes `ci.repo`** in either config. Expect every CI reference line (marketplace) or caller (template) to change after a rebuild, `--check` to pass, and no `rjstone/plugin-ci` or old-owner string left in a generated or rewritten line. Tested in Task 3 (`rewrites every reference on fork`) and Task 5 (`callers follow ci.repo`).
2. **A hand edit to one rewritten `uses:` line.** Expect `--check` to fail and name the file. Task 3 (`check flags a hand-edited reference`).
3. **A `ci.repo` that isn't `owner/repo`, or an empty `ci.ref`.** Expect a config error, not a broken workflow. Tasks 3 and 5 (`rejects bad ci values`).
4. **A plugin that deleted `notify-marketplace.yml`.** Expect the rebuild not to bring it back unless `ci.notifyMarketplace` is true. Task 5 (`notify caller only when asked`).
5. **CI runs from the marketplace while plugin-ci still exists.** Expect the fetch step to print the marketplace repo and SHA, never plugin-ci. Task 4 (the self-test run's log).

---

### Task 1: Import plugin-ci with history

**Files:**
- Create (by subtree): `ci/**` from plugin-ci `main`
- Move: `ci/.github/workflows/{check,badges,release,notify-marketplace}.yml` to `.github/workflows/plugin-{check,badges,release,notify-marketplace}.yml`; `ci/.github/workflows/self-test.yml` to `.github/workflows/ci-self-test.yml`; `ci/.github/actionlint.yaml` to `.github/actionlint.yaml`
- Delete: `ci/CLAUDE.md`, `ci/LICENSE` (same MIT owner as the root `LICENSE`; check before deleting), `ci/.gitignore` (merge its lines into the root `.gitignore`), `ci/.github/dependabot.yml` (its entries move in Task 4)
- Keep: `ci/AGENTS.md` and `ci/README.md` for now (rewritten in Task 4)

- [ ] **Step 1:** `git remote add plugin-ci https://github.com/rjstone/plugin-ci && git fetch plugin-ci main && git subtree add --prefix=ci plugin-ci main`. Expected: one merge commit, and `git log --oneline -- ci/scripts/badges.sh` shows plugin-ci history.
- [ ] **Step 2:** Make the moves and deletes above with `git mv` / `git rm`. Commit as `chore(ci): move plugin-ci workflows into place`. Nothing is fixed up yet, so the paths are broken at this commit. Push only after Task 2.

### Task 2: Make the moved CI work at its new paths

**Files:**
- Modify: `.github/workflows/plugin-*.yml`, `.github/workflows/ci-self-test.yml`, `ci/scripts/*.sh`, `ci/actions/validate/*`, `ci/tests/*.sh`

**Interfaces:**
- Produces: scripts run from `$RUNNER_TEMP/plugin-ci/ci/scripts/...`. The validate action is `<repo>/ci/actions/validate@<ref>`. Shared workflows are `<repo>/.github/workflows/plugin-<name>.yml@<ref>`. Placeholder until Task 3: `<repo>` = `rjstone/plugin-marketplace`, `<ref>` = `main`.

- [ ] **Step 1: Write the failing test.** Extend `ci/tests/test-workflows.sh`:
  - every `uses: rjstone/...` line in `.github/workflows/plugin-*.yml` names `rjstone/plugin-marketplace/.github/workflows/plugin-*.yml@main` or `rjstone/plugin-marketplace/ci/actions/validate@main`
  - no file under `.github/workflows/plugin-*.yml`, `ci/` or `ci-self-test.yml` contains `rjstone/plugin-ci` (outside `ci/README.md`'s history note)
- [ ] **Step 2:** `bash ci/tests/run.sh`. Expected: FAIL, with the old paths and names listed.
- [ ] **Step 3:** Update the paths:
  - `scripts/` becomes `ci/scripts/`, and `actions/validate` becomes `ci/actions/validate`
  - inner `uses:` and `|| 'rjstone/plugin-ci'` become `rjstone/plugin-marketplace`
  - in `ci-self-test.yml`: local `./ci/actions/validate`, `./.github/workflows/plugin-check.yml`, and `shellcheck ci/scripts/*.sh ci/actions/validate/*.sh ci/tests/*.sh`
  - `ci/tests/lib.sh` resolves the repo root as `ci/`'s parent
- [ ] **Step 4:** `bash ci/tests/run.sh && shellcheck ci/scripts/*.sh ci/actions/validate/*.sh ci/tests/*.sh && actionlint`. Expected: all pass.
- [ ] **Step 5:** Commit `fix(ci): paths and names for the new home`.

### Task 3: `ci` config and the reference rewriter (marketplace)

**Files:**
- Create: `scripts/ci-refs.ts`, `tests/ci-refs.test.ts`
- Modify: `scripts/types.ts` (`MarketplaceConfig.ci`), `scripts/build.ts` (`validateConfig`, `buildOutputs`), `marketplace.config.ts` (add `ci`), `.github/workflows/check.yml`, `.github/workflows/update.yml`, `docs/plugin-repo-release-workflow.yml`

**Interfaces:**
- Produces:
  - `interface CiOptions { repo: string; ref: string }` (in `types.ts`); `MarketplaceConfig.ci?: CiOptions`. When it's missing, the default is `{repo: 'rjstone/plugin-marketplace', ref: 'main'}`, the constant `DEFAULT_CI`.
  - `CI_REF_FILES: string[]`: every `.github/workflows/plugin-*.yml`, plus `.github/workflows/check.yml`, `.github/workflows/update.yml` and `docs/plugin-repo-release-workflow.yml`
  - `rewriteCiRefs(text: string, ci: CiOptions): string`, which rewrites:
    - `uses:\s+[\w.-]+/[\w.-]+/(\.github/workflows/plugin-[\w-]+\.yml|ci/actions/validate)@[\w./-]+` to `uses: <repo>/<path>@<ref>`
    - `job.workflow_repository || '<anything>'` to `|| '<repo>'`
    - `job.workflow_sha || '<anything>'` to `|| '<ref>'`
  - `buildOutputs` adds, for each file in `CI_REF_FILES` that exists, `rewriteCiRefs(current, ci)`. So the files are hand-written, but `--check` keeps these lines in step.
- [ ] **Step 1: Write failing tests** in `tests/ci-refs.test.ts`:
  - `rewrites every reference on fork`: with a fixture of the three `uses:` forms and the two fallbacks, and `ci = {repo: 'alice/market', ref: 'v2'}`, every line names `alice/market` and `@v2`, and other lines are unchanged byte for byte
  - `leaves third-party uses alone`: `actions/checkout@<sha> # v7` is unchanged
  - `check flags a hand-edited reference`: in a temp root built by `tests/helpers.ts`, edit one `uses:` line, run `build.ts --check`, expect exit 1 and the file name in the output
  - `rejects bad ci values`: `validateConfig` errors on `repo: 'nope'`, `repo: 'a/b/c'` and `ref: ''`
- [ ] **Step 2:** `npm test`. Expected: FAIL (`ci-refs.ts` missing).
- [ ] **Step 3:** Implement as specified above.
  - Point `check.yml`, `update.yml` and `docs/plugin-repo-release-workflow.yml` at `rjstone/plugin-marketplace/.github/workflows/plugin-*.yml@main` and `.../ci/actions/validate@main`.
  - Update their comments to say the lines are kept in step by `build.ts`.
- [ ] **Step 4:** `node scripts/build.ts && bash scripts/ci.sh`. Expected: pass, with no diff on a second `build.ts`.
- [ ] **Step 5:** Commit `feat(build): keep CI references in step with ci config`.

### Task 4: Checks, Dependabot, docs; push and prove it on GitHub

**Files:**
- Modify: `scripts/ci.sh`, `.github/dependabot.yml` (create it if it doesn't exist), `AGENTS.md`, `README.md`, `ci/README.md`
- Delete: `ci/AGENTS.md` (its rules move into the root AGENTS.md)

- [ ] **Step 1:** Add `bash ci/tests/run.sh` to `scripts/ci.sh`. shellcheck and actionlint stay in `ci-self-test.yml`, because the marketplace's `check` runner doesn't install them; mention that in `ci.sh`'s comment.
- [ ] **Step 2:** Copy plugin-ci's Dependabot entries, with paths updated:
  - github-actions (grouped) at `/`
  - npm at `/ci/scripts/badges`
  - npm at `/ci/actions/validate`
- [ ] **Step 3:** Update the docs:
  - **Root `AGENTS.md`:** add a "Shared CI (`ci/`)" section carrying over plugin-ci's Rules, "Releases: there are none" and the before-commit checks. Note that `update.yml`'s bot also pushes to this `main`, but only generated catalog files. Add the new layout rows and a `ci` config line to "Generator".
  - **`ci/README.md`:** becomes the callers' docs, with the new `uses:` paths.
  - **Root `README.md`:** one paragraph and a link.
- [ ] **Step 4:** `bash scripts/ci.sh && claude plugin validate .`. Expected: pass.
- [ ] **Step 5:** Commit `docs(ci): rules and docs for the shared CI`, then push `main`.
- [ ] **Step 6:** Read the GitHub runs for this push. They must be green:
  - `ci-self-test` (actionlint, shellcheck, script tests, validate, `plugin-check` against the fixture)
  - `check` (now calling `plugin-check.yml` in this repo)

  Look for `plugin-ci scripts: rjstone/plugin-marketplace at <sha>` in the check log. If anything is red, fix it before Task 5 (`github-ninja:diagnose-ci-gate`).

### Task 5: Generated callers in the template

Repo: `rjstone/harness-plugin-template`, branch `main`.

**Files:**
- Modify: `scripts/types.ts` (`ci` field, `validateConfig`), `scripts/generate.ts` (three outputs), `tests/build.test.ts`, `plugin.config.json`, `.github/workflows/{check,release,notify-marketplace}.yml` (now generated), `AGENTS.md`, `README.md`, `TODO.md`, `scripts/ci.sh` (comment only)

**Interfaces:**
- Produces:
  - `plugin.config.json` gets `"ci": {"repo": "rjstone/plugin-marketplace", "ref": "main", "templateRepo": "rjstone/harness-plugin-template", "notifyMarketplace": true}`
  - type `CiConfig { repo: string; ref: string; templateRepo?: string; notifyMarketplace?: boolean }`
  - `plan()` writes:
    - `.github/workflows/check.yml`
    - `.github/workflows/release.yml`
    - `.github/workflows/notify-marketplace.yml`, only when `notifyMarketplace` is true; otherwise it's left alone (not deleted), so an optional hand-kept copy is never removed
  - The body of each output is the current file's text. Only the `uses:` lines (`<repo>/.github/workflows/plugin-<name>.yml@<ref>`) and `template-repo:` (left out when `templateRepo` is missing) are substituted.
- [ ] **Step 1: Write failing tests** in `tests/build.test.ts`:
  - `callers follow ci.repo`: with `ci.repo = 'alice/market'`, all three files' `uses:` start with `alice/market/.github/workflows/plugin-` and end with `@main`
  - `template-repo follows ci.templateRepo`, and the line is absent when it's unset
  - `notify caller only when asked`: with `notifyMarketplace` false, the plan has no `notify-marketplace.yml`, and an existing one survives `write`
  - `rejects bad ci values`: same cases as marketplace Task 3
  - `ci is required`: missing `ci` is a config error naming the field
- [ ] **Step 2:** `npm test`. Expected: FAIL.
- [ ] **Step 3:** Implement as specified above. Move the three callers' text into `generate.ts` as template strings.
- [ ] **Step 4:** `node scripts/build.ts && bash scripts/ci.sh && claude plugin validate . && claude plugin validate . --profile directory`. Expected: pass, and the regenerated callers are identical to the hand-written ones apart from the `plugin-` file names and the repo name.
- [ ] **Step 5:** Update the docs:
  - Replace `plugin-ci` with the marketplace in `AGENTS.md` ("Checks", "Badges", "Commits, versions and releases"), `README.md` and `TODO.md`.
  - Add to "Making a plugin from the template": "set `ci.repo` to your copy of the marketplace and rebuild".
- [ ] **Step 6:** Commit `feat(build): generate CI callers from ci config` and push `main`. Read the `check` run: green, and the fetch step names `rjstone/plugin-marketplace`.
- [ ] **Step 7:** Release (minor): `bash scripts/release.sh X.Y.0`, commit `chore(release): vX.Y.0`, push. Read the `release` run: tagged, and the marketplace notice was sent.

### Task 6: Drift list on `maintenance`

Repo: `rjstone/harness-plugin-template`, branch `maintenance`. Do this only after Task 5 is on `main`.

**Files:** Modify `scripts/template-files.txt`.

- [ ] **Step 1:** Remove `.github/workflows/check.yml`, `.github/workflows/release.yml` and `? .github/workflows/notify-marketplace.yml`.
- [ ] **Step 2:** Run the branch's own test (`bash tests/test-template-drift.sh` or whatever its README names). Expected: pass, with no listed path missing on `main`.
- [ ] **Step 3:** Commit `chore(drift): callers are generated now` and push `maintenance`.

### Task 7: Switch plugins over and retire plugin-ci

- [ ] **Step 1: Find every caller.** Search all branches, not just default-branch code search: `gh api -X GET search/code -f q='plugin-ci user:rjstone'`, then for each repo found, `git grep plugin-ci $(git for-each-ref --format='%(refname)' refs/remotes)`. Known so far: `rjstone/github-ninja-plugin`. Repos outside this session need `add_repo` first.
- [ ] **Step 2: Switch each plugin repo, one at a time:**
  1. Run the drift `--apply` command from the template AGENTS.md.
  2. Add `ci` to `plugin.config.json`. Set `notifyMarketplace` from whether the repo has `notify-marketplace.yml` today.
  3. `node scripts/build.ts`, `bash scripts/ci.sh`, commit `ci: move to the marketplace's shared CI`, push.
  4. Read its `check` run. It must be green before the next repo.
- [ ] **Step 3: Retire plugin-ci.** Do this only after every caller is switched and green.
  1. Replace plugin-ci's `README.md` with a pointer to `rjstone/plugin-marketplace/ci/`, and push. Leave the workflows in place.
  2. After a grace period the user picks, the user archives the repo. Archiving is the user's action; don't do it from a session.

# Design: move plugin-ci into plugin-marketplace

Date: 2026-12-01. Status: draft for approval.

## Intent

Make the plugin tooling easy for someone else to adopt. Today they would copy three repos:
`harness-plugin-template` (once per plugin), `plugin-marketplace` and `plugin-ci`. After this
change they copy two: the template for each plugin, and the marketplace once. The marketplace
then holds the shared CI that their plugins call. `rjstone/plugin-ci` is retired once every
plugin has switched.

Someone who copies these repos should point everything at **their own copy**. Changing the
owner, or renaming the repo that holds the CI, should take one config value and a rebuild.

## Goals

- Everything plugin-ci holds today lives in plugin-marketplace: the reusable workflows, the
  `validate` composite action, the scripts, the badge npm project, the tests, the self-test and
  the Dependabot entries.
- Every file that calls the shared CI is **generated** from one config value per repo:
  - the template: `plugin.config.json` gets `ci: {repo, ref}`
  - the marketplace: `marketplace.config.ts` gets `ci: {repo, ref}`, defaulting to the
    marketplace's own repo
- A fork changes the owner or repo name by editing that value and rebuilding. No hand edits.
- plugin-ci keeps working until the last caller has moved. Then it is archived.

## Non-goals

- No change to what the checks, badges or release steps do. Moving a file is not a chance to
  redesign it.
- Not turning the marketplace into a published template repo yet. This only makes that
  possible later.
- Not supporting private plugin repos.

## Anti-goals (a failure even if it works)

- A fork has to hunt through files for `rjstone` strings to make its CI run.
- Plugin CI goes red during the switch.
- The rules plugin-ci enforces get weaker in their new home. These include: no npm in a job
  that holds a write token, third-party actions pinned by SHA, and no `${{ }}` inside `run:`.

## Constraints (GitHub facts)

- A reusable workflow must sit directly in `.github/workflows/` (no subfolders). It is called as
  `owner/repo/.github/workflows/f.yml@ref`.
- A job's `uses:` must be a literal string, with no `vars`, `env` or expressions. That's why the
  callers are generated rather than parameterised.
- **Unverified:** what a `./.github/workflows/x.yml` reference means *inside* a reusable workflow
  that another repo calls. My understanding is that it points at the top-level caller's repo
  (the plugin), not the repo the workflow lives in. If so, the shared workflows can't call each
  other with `./`. (Today `check.yml` calls `badges.yml`, and `release.yml` calls
  `notify-marketplace.yml`.) Step 1 of the plan settles this with a test.
- Repo-rename redirects aren't assumed to work for `uses:`. A rename means a rebuild.

## Approaches considered

1. **Into the marketplace (chosen).** People copy the marketplace anyway. It already generates
   files from a config, and the marketplace and the CI change together (`notify-marketplace`,
   `validate`).
2. **Into the template, on the `maintenance` branch, called `@maintenance`.** Rejected. The drift
   tooling and every plugin's CI would share one branch, and a template user would need a second
   copy of the template.
3. **Keep plugin-ci, make it forkable.** Rejected. It leaves three repos to copy, which is the
   problem this design exists to fix.

Parameterising `uses:` with a repo variable was asked about and isn't possible (see
Constraints). Generating the callers replaces it.

## Design

### In plugin-marketplace

- **Moved files.** The workflows keep their names but get a `plugin-` prefix:
  - `plugin-check.yml`, `plugin-badges.yml`, `plugin-release.yml` and
    `plugin-notify-marketplace.yml` go in `.github/workflows/`
  - `self-test.yml` becomes `ci-self-test.yml`
  - The prefix avoids a clash with the marketplace's own `check.yml` and `update.yml`.
  - Everything else goes under `ci/`: `ci/actions/validate/`, `ci/scripts/` (including
    `badges/`) and `ci/tests/`.
- **History.** Bring plugin-ci's history across with a subtree-style merge, so `git log` on the
  moved files still works. If that's awkward, a plain copy with a commit naming plugin-ci's last
  SHA is the fallback.
- **Inner calls between shared workflows**, depending on the Step 1 result:
  - If `./` resolves to the workflow's own repo, use `./.github/workflows/plugin-badges.yml`.
  - Otherwise, write them as `<ci.repo>/.github/workflows/...@<ci.ref>`, generated from the same
    marketplace config. `build.ts --check` then keeps those literals honest after a fork.
- **The script-fetch step.** Its fallback `|| 'rjstone/plugin-ci'` becomes `ci.repo`, again
  generated or substituted at build time. Its scripts path becomes `ci/scripts/`. The three
  copies of the step must still be byte-identical (`ci/tests/test-workflows.sh` checks this).
- **Generated callers** (new outputs of `scripts/build.ts`, so `--check` fails if they're stale):
  - the marketplace's own `check.yml`
  - the `validate` step in `update.yml`. `update.yml` is hand-written today, so it either
    becomes partly generated, or that one line moves into a small generated caller workflow
    (builder's call)
  - `docs/plugin-repo-release-workflow.yml`
- **Checks.** `scripts/ci.sh` also runs `ci/tests/run.sh`, `shellcheck` and `actionlint` (the
  checks plugin-ci runs today). `ci-self-test.yml` keeps its role of exercising the shared
  workflows against the fixture plugin.
- **Dependabot.** Add the plugin-ci entries (action pins, `ci/scripts/badges`,
  `ci/actions/validate`) to the marketplace's `.github/dependabot.yml`.
- **AGENTS.md.** Add a "Shared CI (`ci/`)" section that carries over plugin-ci's rules. Note
  that the update bot also pushes to `main`. It touches only generated catalog files, but every
  plugin's CI runs from this `main`.

### In harness-plugin-template

- **Config.** `plugin.config.json` gets `ci: {repo: "rjstone/plugin-marketplace", ref: "main"}`.
  The template's validation requires `owner/repo` and a ref.
- **Generated callers.** `scripts/generate.ts` writes `.github/workflows/check.yml`,
  `release.yml` and `notify-marketplace.yml` from that value.
  - `notify-marketplace.yml` stays optional. Write it only when the config asks for it
    (for example `ci.notifyMarketplace: true`), so a plugin outside the marketplace can drop it.
  - `template-repo` (the drift input) comes from the config too, so it also changes in a fork.
- **Drift list.** The three callers come off `scripts/template-files.txt` on `maintenance`.
  Rebuilding keeps them right, so other owners' copies no longer show as drift. Order matters:
  the callers must be generated on `main` before they leave the list.
- **Docs.** Update the template's AGENTS.md ("Checks", "Badges", "Commits, versions and
  releases"), README and TODO.md to name the marketplace, plus a one-line "point CI at your
  copy" step in "Making a plugin from the template".

### Switch-over order

1. **Spike** (throwaway): settle the `./` question with a test reusable workflow called from
   another repo.
2. Land the moved CI in the marketplace. Its self-test must be green, with the marketplace
   calling its own copy.
3. Release the template with the generated callers pointing at the marketplace.
4. Apply the change to each plugin repo (`template-drift.sh --apply`, then rebuild), one at a
   time, reading each one's CI:
   - `github-ninja-plugin`
   - any others found by searching all branches, not just default-branch code search
5. Replace plugin-ci's README with a pointer to the new home and leave `main` working for a
   grace period. Then archive it. Don't assume an archived repo's workflows still run for
   callers.

## Left to the builder

- Subtree merge vs copy, if the subtree merge is awkward.
- Whether `update.yml` becomes partly generated or gets a small generated caller.
- Exact config field names (`ci.repo`, `ci.ref`, `ci.notifyMarketplace`).
- Test layout under `ci/tests/`.

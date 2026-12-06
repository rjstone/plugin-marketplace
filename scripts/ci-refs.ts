// Keeps the references to the shared CI (the reusable workflows and the validate action that
// live in this repo) in step with the `ci` setting in marketplace.config.ts. The files are
// hand-written; build.ts rewrites only these lines and --check flags a mismatch, so a fork
// changes `ci` once and the lines follow. Every other line is left byte for byte.

import type { CiOptions } from './types.ts';

export const DEFAULT_CI: CiOptions = { repo: 'rjstone/plugin-marketplace', ref: 'main' };

/** Files that hold references to the shared CI, by path relative to the repo root. */
export const CI_REF_FILES: string[] = [
  '.github/workflows/plugin-badges.yml',
  '.github/workflows/plugin-check.yml',
  '.github/workflows/plugin-notify-marketplace.yml',
  '.github/workflows/plugin-release.yml',
  '.github/workflows/plugin-npm-publish.yml',
  '.github/workflows/plugin-mcp-registry.yml',
  '.github/workflows/check.yml',
  '.github/workflows/update.yml',
  'docs/plugin-repo-release-workflow.yml',
];

const USES = /uses:(\s+)[\w.-]+\/[\w.-]+\/(\.github\/workflows\/plugin-[\w-]+\.yml|ci\/actions\/validate)@[\w./-]+/g;
const FALLBACK_REPO = /(job\.workflow_repository \|\| )'[^']*'/g;
const FALLBACK_SHA = /(job\.workflow_sha \|\| )'[^']*'/g;

// The `default:` of the marketplace-owner / marketplace-repo inputs: the CI repo is the marketplace
// that gets notified. Matches only the input's own block (no blank or dedented line in between).
const INPUT_DEFAULT = (name: string) =>
  new RegExp(`(^[ \\t]+${name}:[ \\t]*\\n(?:[ \\t]+[^\\n]*\\n)*?[ \\t]+default:[ \\t]+)[^\\n#]*?([ \\t]*(?:#[^\\n]*)?$)`, 'm');

export function rewriteCiRefs(text: string, ci: CiOptions): string {
  const [owner, name] = ci.repo.split('/');
  return text
    .replace(INPUT_DEFAULT('marketplace-owner'), (_m, pre: string, post: string) => `${pre}${owner}${post}`)
    .replace(INPUT_DEFAULT('marketplace-repo'), (_m, pre: string, post: string) => `${pre}${name}${post}`)
    .replace(USES, (_m, sp: string, p: string) => `uses:${sp}${ci.repo}/${p}@${ci.ref}`)
    .replace(FALLBACK_REPO, (_m, pre: string) => `${pre}'${ci.repo}'`)
    .replace(FALLBACK_SHA, (_m, pre: string) => `${pre}'${ci.ref}'`);
}

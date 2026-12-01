import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { mkdir, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';
import { validateConfig } from '../scripts/build.ts';
import { rewriteCiRefs } from '../scripts/ci-refs.ts';
import type { MarketplaceConfig } from '../scripts/types.ts';

const run = promisify(execFile);
const BUILD = path.resolve(import.meta.dirname, '../scripts/build.ts');

const FIXTURE = [
  '# keep me: rjstone/plugin-marketplace stays in comments',
  '    uses: rjstone/plugin-marketplace/.github/workflows/plugin-check.yml@main',
  '    uses:   other/repo/.github/workflows/plugin-notify-marketplace.yml@v1.2',
  '        uses: rjstone/plugin-ci/ci/actions/validate@main',
  "          CI_REPO: ${{ job.workflow_repository || 'rjstone/plugin-marketplace' }}",
  "          CI_SHA: ${{ job.workflow_sha || 'main' }}",
  '        uses: actions/checkout@0123456789abcdef0123456789abcdef01234567 # v7',
  '',
].join('\n');

test('rewrites every reference on fork', () => {
  const out = rewriteCiRefs(FIXTURE, { repo: 'alice/market', ref: 'v2' }).split('\n');
  const orig = FIXTURE.split('\n');
  assert.equal(out[0], orig[0]);
  assert.equal(out[1], '    uses: alice/market/.github/workflows/plugin-check.yml@v2');
  assert.equal(out[2], '    uses:   alice/market/.github/workflows/plugin-notify-marketplace.yml@v2');
  assert.equal(out[3], '        uses: alice/market/ci/actions/validate@v2');
  assert.equal(out[4], "          CI_REPO: ${{ job.workflow_repository || 'alice/market' }}");
  assert.equal(out[5], "          CI_SHA: ${{ job.workflow_sha || 'v2' }}");
  assert.equal(out[6], orig[6]);
  assert.equal(out[7], orig[7]);
});

test('leaves third-party uses alone', () => {
  const line = '        uses: actions/checkout@0123456789abcdef0123456789abcdef01234567 # v7\n';
  assert.equal(rewriteCiRefs(line, { repo: 'alice/market', ref: 'v2' }), line);
});

test('rewriting with the current settings is a no-op', () => {
  const ci = { repo: 'rjstone/plugin-marketplace', ref: 'main' };
  const once = rewriteCiRefs(FIXTURE, ci);
  assert.equal(rewriteCiRefs(once, ci), once);
});

test('check flags a hand-edited reference', async () => {
  const r = await mkdtemp(path.join(os.tmpdir(), 'ci-refs-'));
  await mkdir(path.join(r, '.github/workflows'), { recursive: true });
  await writeFile(path.join(r, 'marketplace.config.ts'),
    "export default { name: 'm', owner: { name: 'o' }, ci: { repo: 'alice/market', ref: 'v2' }, plugins: [] };\n");
  const wf = path.join(r, '.github/workflows/check.yml');
  await writeFile(wf, 'jobs:\n  check:\n    uses: rjstone/plugin-marketplace/.github/workflows/plugin-check.yml@main\n');
  await run('node', [BUILD, '--root', r]);
  assert.match(await readFile(wf, 'utf8'), /uses: alice\/market\/\.github\/workflows\/plugin-check\.yml@v2/);
  await run('node', [BUILD, '--root', r, '--check']);
  await writeFile(wf, (await readFile(wf, 'utf8')).replace('@v2', '@main'));
  await assert.rejects(run('node', [BUILD, '--root', r, '--check']), (e: { code?: number; stderr?: string }) =>
    e.code === 1 && /\.github\/workflows\/check\.yml/.test(e.stderr ?? ''));
});

test('rejects bad ci values', () => {
  const base: MarketplaceConfig = { name: 'm', owner: { name: 'o' }, plugins: [] };
  assert.deepEqual(validateConfig(base, '/').errors, []);
  for (const ci of [{ repo: 'nope', ref: 'main' }, { repo: 'a/b/c', ref: 'main' }, { repo: 'a/b', ref: '' }]) {
    assert.ok(validateConfig({ ...base, ci }, '/').errors.length > 0, JSON.stringify(ci));
  }
});

const INPUTS = [
  '    inputs:',
  '      marketplace-owner:',
  '        description: Owner of the marketplace repo',
  '        type: string',
  '        default: rjstone',
  '      marketplace-repo:',
  '        description: Name of the marketplace repo',
  '        type: string',
  '        default: plugin-marketplace',
  '      other:',
  '        type: string',
  '        default: rjstone',
  '',
].join('\n');

test('fork rewrites the marketplace-owner and marketplace-repo defaults', () => {
  const out = rewriteCiRefs(INPUTS, { repo: 'alice/market', ref: 'v2' }).split('\n');
  assert.equal(out[4], '        default: alice');
  assert.equal(out[8], '        default: market');
});

test('an unrelated input default is untouched', () => {
  const out = rewriteCiRefs(INPUTS, { repo: 'alice/market', ref: 'v2' }).split('\n');
  assert.equal(out[11], '        default: rjstone');
  const only = '  other:\n    default: rjstone\n';
  assert.equal(rewriteCiRefs(only, { repo: 'alice/market', ref: 'v2' }), only);
});

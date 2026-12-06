import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { rewriteLinks } from '../ci/scripts/npm-readme.mjs';

const repo = 'https://github.com/o/r';
const cli = join(import.meta.dirname, '..', 'ci', 'scripts', 'npm-readme.mjs');

test('relative file link becomes a blob URL pinned to the tag', () => {
  assert.equal(rewriteLinks('See [LICENSE](LICENSE).', repo, 'v1.2.3'), `See [LICENSE](${repo}/blob/v1.2.3/LICENSE).`);
});

test('relative image becomes a raw URL', () => {
  assert.equal(rewriteLinks('![logo](assets/icon.png)', repo, 'v1.2.3'), `![logo](${repo}/raw/v1.2.3/assets/icon.png)`);
});

test('absolute http(s) and mailto targets stay', () => {
  const s = '[a](https://example.com/x) [b](http://example.com) [c](mailto:a@example.com)';
  assert.equal(rewriteLinks(s, repo, 'v1.2.3'), s);
});

test('pure anchors stay', () => {
  assert.equal(rewriteLinks('[keys](#keys)', repo, 'v1.2.3'), '[keys](#keys)');
});

test('./x paths lose the ./ prefix; titles and fenced code are kept', () => {
  assert.equal(rewriteLinks('[d](./docs/x.md "T")', repo, 'v1.2.3'), `[d](${repo}/blob/v1.2.3/docs/x.md "T")`);
  const fenced = '```\n[x](y)\n```';
  assert.equal(rewriteLinks(fenced, repo, 'v1.2.3'), fenced);
});

function run(args: string[]) {
  return spawnSync(process.execPath, [cli, ...args], { encoding: 'utf8' });
}

function withTemp(fn: (root: string) => void) {
  const root = mkdtempSync(join(tmpdir(), 'npm-readme-'));
  try {
    writeFileSync(join(root, 'README.md'), 'See [ref](REFERENCE.md).\n');
    mkdirSync(join(root, 'mcp'));
    fn(root);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

test('CLI writes <package-dir>/README.md from the root README', () => {
  withTemp((root) => {
    const r = run([repo, root, 'mcp', 'v1.2.3']);
    assert.equal(r.status, 0, r.stderr);
    assert.match(readFileSync(join(root, 'mcp', 'README.md'), 'utf8'), /https:\/\/github\.com\/o\/r\/blob\/v1\.2\.3\/REFERENCE\.md/);
  });
});

test('CLI rejects a tag that is not vX.Y.Z', () => {
  withTemp((root) => {
    assert.equal(run([repo, root, 'mcp', '1.2.3']).status, 2);
    assert.equal(run([repo, root, 'mcp', 'v1.2']).status, 2);
    assert.equal(run([repo, root, 'mcp']).status, 2);
  });
});

test('CLI rejects package-dir "." or one containing ".."', () => {
  withTemp((root) => {
    assert.equal(run([repo, root, '.', 'v1.2.3']).status, 2);
    assert.equal(run([repo, root, '../x', 'v1.2.3']).status, 2);
    assert.equal(run([repo, root, 'a/../b', 'v1.2.3']).status, 2);
  });
});

test('CLI rejects a repo URL that is not https://github.com/<owner>/<repo>', () => {
  withTemp((root) => {
    assert.equal(run(['https://example.com/o/r', root, 'mcp', 'v1.2.3']).status, 2);
    assert.equal(run(['https://github.com/o/r/extra', root, 'mcp', 'v1.2.3']).status, 2);
  });
});

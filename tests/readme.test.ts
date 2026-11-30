import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildOutputs } from '../scripts/build.ts';
import { pluginTable, spliceReadme } from '../scripts/readme.ts';
import type { LockFile } from '../scripts/lock.ts';
import type { MarketplaceConfig, PluginDef } from '../scripts/types.ts';

const c = (ch: string) => ch.repeat(40);
const START = '<?start name="plugin_table" comment="Automatically generated: do not edit between these tags." ?>';
const END = '<?end name="plugin_table" comment="End auto-generated section. Can edit below." ?>';
const readme = (body: string) => `# Title\n\nintro | text\n\n${START}\n${body}\n${END}\n\n## After\n\ntail\n`;

const pa: PluginDef = { name: 'a', description: 'Does a | b.', source: { type: 'github', repo: 'o/a' }, pi: true };
const pb: PluginDef = { name: 'b', source: { type: 'github', repo: 'o/b', path: 'sub/b' }, exclude: ['codex'] };
const pu: PluginDef = { name: 'unlocked', source: { type: 'github', repo: 'o/u' } };
const lock: LockFile = { plugins: {
  a: { url: 'https://github.com/o/a.git', tag: 'v1.2.0', commit: c('1'), override: false },
  b: { url: 'https://github.com/o/b.git', path: 'sub/b', tag: 'v0.3.0', commit: c('2'), override: false },
} };
const cfg = (...plugins: PluginDef[]): MarketplaceConfig => ({ name: 'm', owner: { name: 'o' }, plugins });

test('splice replaces only the lines between the markers', () => {
  const out = spliceReadme(readme('old\nstuff'), 'NEW');
  assert.equal(out, readme('\nNEW\n'));
});

test('splice is idempotent', () => {
  const once = spliceReadme(readme('old'), 'T');
  assert.equal(spliceReadme(once, 'T'), once);
});

test('splice preserves CRLF-free text outside markers byte for byte', () => {
  const src = `a  \n\t b\n${START}\nx\n${END}\nz—“q”\n`;
  const out = spliceReadme(src, 'T');
  assert.ok(out.startsWith(`a  \n\t b\n${START}\n`));
  assert.ok(out.endsWith(`\n${END}\nz—“q”\n`));
});

test('splice rejects missing, duplicate and reversed markers', () => {
  assert.throws(() => spliceReadme('no markers\n', 'T'), /start marker/);
  assert.throws(() => spliceReadme(`${START}\nx\n`, 'T'), /end marker/);
  assert.throws(() => spliceReadme(`${START}\n${START}\n${END}\n`, 'T'), /start marker/);
  assert.throws(() => spliceReadme(`${END}\n${START}\n`, 'T'), /before/);
});

test('table lists install commands for supported harnesses only', () => {
  const t = pluginTable(cfg(pa, pb, pu), lock);
  const rowA = t.split('\n').find((l) => l.startsWith('| [a]'))!;
  const rowB = t.split('\n').find((l) => l.startsWith('| [b]'))!;
  assert.match(rowA, /\[a\]\(https:\/\/github\.com\/o\/a\)<br>`v1\.2\.0`/);
  assert.match(rowA, /Does a \\\| b\./);
  assert.match(rowA, /`\/plugin install a@m`/);
  assert.match(rowA, /`copilot plugin install a@m`/);
  assert.match(rowA, /Codex:/);
  assert.match(rowA, /`pi install git:github\.com\/o\/a@v1\.2\.0`/);
  assert.match(rowB, /\[b\]\(https:\/\/github\.com\/o\/b\/tree\/v0\.3\.0\/sub\/b\)/);
  assert.doesNotMatch(rowB, /Codex|pi install/);
  assert.doesNotMatch(t, /unlocked/);
});

test('buildOutputs emits README.md only when given the current README', () => {
  assert.equal(buildOutputs(cfg(pa), lock).has('README.md'), false);
  const out = buildOutputs(cfg(pa), lock, new Set(), readme('x')).get('README.md')!;
  assert.match(out, /\/plugin install a@m/);
  assert.ok(out.endsWith(`${END}\n\n## After\n\ntail\n`));
});

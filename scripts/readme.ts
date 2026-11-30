// The README plugin table: generated between the plugin_table marker lines in README.md.
// Only the lines between the markers are replaced; the markers and everything else are kept
// byte for byte. Needs Node >= 22.18. No dependencies.

import { included, lockFor, piSource } from './build.ts';
import type { LockEntry, LockFile } from './lock.ts';
import type { MarketplaceConfig, PluginDef } from './types.ts';

export const README_FILE = 'README.md';
const START = /^<\?start\s+name="plugin_table"[^>]*\?>\s*$/;
const END = /^<\?end\s+name="plugin_table"[^>]*\?>\s*$/;

/** Replace the lines between the plugin_table markers with `table`, with a blank line each side. */
export function spliceReadme(text: string, table: string): string {
  const lines = text.split('\n');
  const starts = lines.flatMap((l, i) => (START.test(l) ? [i] : []));
  const ends = lines.flatMap((l, i) => (END.test(l) ? [i] : []));
  if (starts.length !== 1) throw new Error(`${README_FILE}: need exactly one plugin_table start marker, found ${starts.length}`);
  if (ends.length !== 1) throw new Error(`${README_FILE}: need exactly one plugin_table end marker, found ${ends.length}`);
  const [s, e] = [starts[0], ends[0]];
  if (e < s) throw new Error(`${README_FILE}: the plugin_table end marker comes before the start marker`);
  return [...lines.slice(0, s + 1), '', table, '', ...lines.slice(e)].join('\n');
}

/** Markdown-table-safe text: no pipes or line breaks. */
function cell(text: string): string {
  return text.replace(/\|/g, '\\|').replace(/\s*\n\s*/g, ' ');
}

/** Browser link to the plugin's source, at its locked tag when it lives in a subfolder. */
function sourceLink(p: PluginDef, e: LockEntry | undefined): string | null {
  const s = p.source;
  if (s.type === 'npm') return `https://www.npmjs.com/package/${s.package}`;
  if (s.type === 'local') return `./${s.path.replace(/^\.\//, '')}`;
  const base = s.type === 'github' ? `https://github.com/${s.repo}` : /^https?:\/\//.test(s.url) ? s.url.replace(/\.git$/, '') : null;
  if (!base) return null;
  const at = e?.tag ?? e?.commit;
  return s.path && at ? `${base}/tree/${at}/${s.path.replace(/^\.\//, '')}` : base;
}

function installLines(cfg: MarketplaceConfig, p: PluginDef, e: LockEntry | undefined): string[] {
  const id = `${p.name}@${cfg.name}`;
  const out: string[] = [];
  if (included(p, 'claude')) {
    out.push(`Claude Code: \`/plugin install ${id}\``);
    out.push(`Copilot CLI: \`copilot plugin install ${id}\``);
  }
  if (included(p, 'codex')) out.push('Codex: pick it in `/plugins`');
  if (p.pi) {
    const pi = piSource(p, e);
    if (pi) out.push(`Pi: \`pi install ${pi}\``);
  }
  if (p.opencode) out.push(`opencode: add \`${p.opencode.package}\` to \`plugins\` in \`opencode.json\``);
  return out;
}

/** The plugin table, one row per plugin listed in at least one catalog. */
export function pluginTable(cfg: MarketplaceConfig, lock: LockFile): string {
  const rows = cfg.plugins.flatMap((p) => {
    const { listable, entry } = lockFor(p, lock);
    if (!listable) return [];
    const install = installLines(cfg, p, entry);
    if (!install.length) return [];
    const link = sourceLink(p, entry);
    const version = entry?.tag ?? p.version;
    const name = (link ? `[${p.name}](${link})` : p.name) + (version ? `<br>\`${version}\`` : '');
    return [`| ${name} | ${cell(p.description ?? '')} | ${install.join('<br>')} |`];
  });
  return ['| Plugin | What it does | Install |', '| --- | --- | --- |', ...rows].join('\n');
}

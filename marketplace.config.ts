// Single source of truth for every catalog in this repo.
// Edit this file, then run `node scripts/build.ts` and commit the generated files.
// See AGENTS.md ("Adding a plugin") for what each field becomes in each harness.

import { defineMarketplace } from './scripts/types.ts';

export default defineMarketplace({
  name: 'rjstone',
  owner: { name: 'rjstone' },
  description: "Pointer-only plugin marketplace: every entry's source lives in another repo.",
  displayName: 'rjstone plugins',
  // Cursor support is deferred (see AGENTS.md "Cursor"). `true` brings back the Cursor catalog
  // and the vendor/ copies it needs; the next update run fills them in.
  cursor: false,
  // The shared CI (reusable workflows in .github/workflows/plugin-*.yml, ci/actions/validate)
  // that the workflow files call. A fork sets its own repo here; build.ts rewrites the references.
  ci: { repo: 'rjstone/plugin-marketplace', ref: 'main' },
  plugins: [
    {
      name: 'custom-compaction',
      description:
        "Replaces Claude Code's built-in compaction with a configurable summarizer (the session's model or any OpenAI/Anthropic-format endpoint).",
      source: { type: 'github', repo: 'rjstone/custom-compaction-plugin' },
      // A Claude Code mod (function-hook plugin): Codex can't run it.
      exclude: ['codex'],
    },
    {
      name: 'github-ninja',
      description:
        'GitHub know-how for coding agents: the gh CLI and API, issues, commits and rebases, CI failure diagnosis, GitHub Actions hardening and efficiency, repo security audits, Dependabot, secret scanning, CodeQL and more.',
      // Skills only (repo root is the plugin), so every harness that reads skills can use it.
      source: { type: 'github', repo: 'rjstone/github-ninja-plugin' },
    },
    {
      name: 'docshelf',
      description:
        'Offline, version-pinned documentation for coding agents: search and read DevDocs documentation and Dash/Zeal docsets with your own notes (CLI or MCP server), and build trimmed docvols from Sphinx, Doxygen and llms.txt sites.',
      // Skills plus docshelf's MCP server (python3); the repo root is the plugin.
      source: { type: 'github', repo: 'rjstone/docshelf-plugin' },
      pi: true,
    },
    {
      name: 'opencode-dev',
      description:
        'Skills for developing with opencode v2: writing plugins (@opencode/plugin, SDK, client), the CLI and TUI, the server HTTP API (OpenAPI lookup), and OpenCode Console administration and inference.',
      // Skills only; the repo root is the plugin.
      source: { type: 'github', repo: 'rjstone/opencode-dev-plugin' },
      pi: true,
    },
    {
      name: 'subharness',
      description:
        'Run Claude Code subagents on opencode models. A Node MCP server starts subagent sessions on any model opencode can reach, so a task can go to a cheaper or different model while Claude stays the orchestrator.',
      // v0.1 ships for Claude Code only (its other harness outputs are off until install-tested).
      source: { type: 'github', repo: 'rjstone/subharness-plugin' },
      exclude: ['codex'],
    },
    // Plugins are listed at their latest semver release tag (vX.Y.Z or X.Y.Z), resolved
    // automatically into plugins.lock.json by scripts/update.ts. Do not pin by hand.
    //
    // Example: a plugin at the root of its own GitHub repo.
    // {
    //   name: 'my-plugin',
    //   description: 'What it does.',
    //   source: { type: 'github', repo: 'rjstone/my-plugin' },
    //   codex: { category: 'Productivity' },
    //   opencode: { package: '@rjstone/opencode-my-plugin' }, // only if published for opencode
    //   pi: true,                                               // emit `git:github.com/...@<tag>`
    // },
    //
    // Example: a plugin in a subdirectory of another repo.
    // {
    //   name: 'other-plugin',
    //   source: { type: 'github', repo: 'example-owner/plugin-collection', path: 'plugins/other-plugin' },
    // },
    //
    // Example: hold a plugin back on an older release.
    // {
    //   name: 'held-plugin',
    //   source: { type: 'github', repo: 'rjstone/held-plugin', ref: 'v1.4.2' }, // hold back: must be a tag or sha, never a branch
    // },
  ],
});

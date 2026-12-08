# Welcome to the Multi-Agent Plugin Marketplace

For coding agent plugin "marketplace" metadata for all of my plugins. One-stop shop
for all supported coding harnesses. The actual plugins aren't stored here; this is
for the centralized metadata for software that uses the "marketplace" paradigm.

## Plugins

Add the marketplace once, in each harness you use:

| Harness | Add the marketplace |
| --- | --- |
| Claude Code | `/plugin marketplace add rjstone/plugin-marketplace` |
| GitHub Copilot CLI | `copilot plugin marketplace add rjstone/plugin-marketplace` |
| OpenAI Codex | `codex plugin marketplace add rjstone/plugin-marketplace` |
| Pi | no marketplace: install each plugin with the `pi install` line below |

Then the following plugins become available for installation:

<?start name="plugin_table" comment="Automatically generated: do not edit between these tags." ?>

| Plugin | What it does | Install |
| --- | --- | --- |
| [custom-compaction](https://github.com/rjstone/custom-compaction-plugin)<br>`v0.8.3` | Replaces Claude Code's built-in compaction with a configurable summarizer (the session's model or any OpenAI/Anthropic-format endpoint). | Claude Code: `/plugin install custom-compaction@rjstone`<br>Copilot CLI: `copilot plugin install custom-compaction@rjstone` |
| [github-ninja](https://github.com/rjstone/github-ninja-plugin)<br>`v0.5.2` | GitHub know-how for coding agents: the gh CLI and API, issues, commits and rebases, CI failure diagnosis, GitHub Actions hardening and efficiency, repo security audits, Dependabot, secret scanning, CodeQL and more. | Claude Code: `/plugin install github-ninja@rjstone`<br>Copilot CLI: `copilot plugin install github-ninja@rjstone`<br>Codex: pick it in `/plugins` |
| [docshelf](https://github.com/rjstone/docshelf-plugin)<br>`v0.2.2` | Offline, version-pinned documentation for coding agents: search and read DevDocs documentation and Dash/Zeal docsets with your own notes (CLI or MCP server), and build trimmed docvols from Sphinx, Doxygen and llms.txt sites. | Claude Code: `/plugin install docshelf@rjstone`<br>Copilot CLI: `copilot plugin install docshelf@rjstone`<br>Codex: pick it in `/plugins`<br>Pi: `pi install git:github.com/rjstone/docshelf-plugin@v0.2.2` |
| [opencode-dev](https://github.com/rjstone/opencode-dev-plugin)<br>`v0.2.2` | Skills for developing with opencode v2: writing plugins (@opencode/plugin, SDK, client), the CLI and TUI, the server HTTP API (OpenAPI lookup), and OpenCode Console administration and inference. | Claude Code: `/plugin install opencode-dev@rjstone`<br>Copilot CLI: `copilot plugin install opencode-dev@rjstone`<br>Codex: pick it in `/plugins`<br>Pi: `pi install git:github.com/rjstone/opencode-dev-plugin@v0.2.2` |
| [subharness](https://github.com/rjstone/subharness-plugin)<br>`v0.5.0` | Run subagents on any model opencode can reach, from Claude Code, Codex, Gemini CLI, Copilot, Cursor, Grok Build and other coding agents. A Node MCP server mirrors each harness's own subagent tools, so a task can go to a cheaper or different model while your agent stays the orchestrator. | Claude Code: `/plugin install subharness@rjstone`<br>Copilot CLI: `copilot plugin install subharness@rjstone`<br>Codex: pick it in `/plugins` |

<?end name="plugin_table" comment="End auto-generated section. Can edit below." ?>

## CI Structure

Each marketplace entry points to the plugin's own repo, pinned to its latest release tag. Options for an
installed plugin go in `settings.json` under `pluginConfigs["<plugin>@rjstone"]` (see each plugin's
README). This is normally updated by a workflow triggered by a dispatch from each plugin repo when the
plugin is updated.

Details on how the catalogs are built and updated: [AGENTS.md](AGENTS.md).

## Shared CI

This repo also hosts the shared GitHub Actions CI (reusable check, badges, release and
notify-marketplace workflows) that the plugin repos call. See [ci/README.md](ci/README.md).

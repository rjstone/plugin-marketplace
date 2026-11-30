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

| Plugin | Harness | What it does | Install |
| --- | --- | --- | --- |

<?end name="plugin_table" comment="End auto-generated section. Can edit below." ?>

## CI Structure

Each marketplace entry points to the plugin's own repo, pinned to its latest release tag. Options for an
installed plugin go in `settings.json` under `pluginConfigs["<plugin>@rjstone"]` (see each plugin's
README). This is normally updated by a workflow triggered by a dispatch from each plugin repo when the
plugin is updated.

Details on how the catalogs are built and updated: [AGENTS.md](AGENTS.md).

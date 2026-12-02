@AGENTS.md

# Claude Code notes

The shared instructions for every agent are in `AGENTS.md`, imported above. This section covers only what's specific to Claude Code.

## Before you start

- Use plan mode for anything that touches more than one system (for example combat and inventory, or procgen and save), or that changes `requirements.md`, `game-design-doc.md` or `bestiary.md`.
- The design docs are long. Read the relevant **section** of a doc rather than the whole file.

## Tools

- **godot-ai MCP:** use it to inspect and edit scenes and nodes, run the game, send input, take screenshots and run tests. The Godot editor must be open for it to work. If the tools are missing, the addon or editor isn't running: tell the user instead of hand-editing `.tscn` files as a workaround. Plain-text edits to `.gd` and `data/*.json` files are fine without it.
- **Subagents:** use an Explore subagent to search the asset drive (`I:\`; drive `F:` is outdated, don't use it) and the claude-ue5 catalogs. They're large, and only the matching paths should come back to the main context. Never read binary assets (images, models, audio) into context.
- **Blender MCP:** use it only for models that aren't in the asset libraries. Save the `.blend` source next to the export and add both to `assets/MANIFEST.md`.
- **Image server** (`http://192.168.1.35:9090`): fallback only, and only reachable on the LAN. Never send project details to any outside service.

## Keep the docs in sync

When a change resolves a `Q-xx` or changes a rule, update `requirements.md` (the Q row and the affected requirements) and `game-design-doc.md` in the same change. Tell the user which `Q-xx` items you touched.

## Verifying work

- Sim logic: run the GUT command from `AGENTS.md`. Write tests along with the logic.
- Gameplay and UI: run the game through godot-ai, take a screenshot, and compare it with the layout and measurements in GDD §14.1 at 1440 × 900.
- Balance changes: edit `tools/balance_model.py`, regenerate, re-run the simulation, and compare `reports/balance_sim.md` with the targets in `balance.md` §4 before reporting.
- Don't say a task is done until it has been checked. If you couldn't check it (for example, the godot-ai MCP tools aren't connected), say so.

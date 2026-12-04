# AGENTS.md

Instructions for AI coding agents working in this repository. Read this file before making changes. Claude Code loads it through `CLAUDE.md`.

## Project

**The Beautiful Dungeon Crawler** is a first-person, grid-based, real-time-with-pause party RPG for PC, Web and Android. A party of five escapes a 30-floor modern-day dungeon (sewers, lab, datacenter, office, prison, cyberspace).

**Status: pre-production.** The Godot 4.7 project exists, with the godot-ai and GUT addons enabled. Work is on the **Prototype** milestone. `src/sim/` holds the balance simulation, the exploration core (floor generation, movement, game clock, auto-map) and real-time grid combat, with GUT tests in `tests/`. `scenes/main.tscn` shows the first-person view.

## Documents and source of truth

| File | Role |
|---|---|
| `requirements.md` | Testable requirements (`MOV-01`, `CMB-06`, ...) and the **open-questions log (`Q-xx`)**. If a requirement and the GDD disagree, the requirement wins |
| `game-design-doc.md` | How the game plays, including every rules table, item list, floor list and the UI layout |
| `bestiary.md` | Monster roster, per-act assignments and bosses |
| `class-abilities.md` | Class abilities, special moves, tome spells and boss rewards, mapped from claude-ue5 |
| `balance.md` | Base numbers: time, hit and damage, hero and monster stats, fight targets. **Generated:** edit the constants in `tools/balance_model.py`, then run `python -I tools/balance_model.py --json`. It rewrites `data/balance.json` and prints the tables, which you paste over the "Tables" section of `balance.md`. Never edit the tables or the JSON by hand |
| `TBDC-modern-SPEC.txt` | The user's original spec. Edit it only when the user asks |
| `README.md` | Overview for people |

Rules for the docs:
- **Never resolve a `Q-xx` item yourself.** If a task depends on an open question, stop and ask, or put the value behind a clearly named data constant and say so. Values marked *(proposed)* are placeholders, not decisions.
- When a decision is made, update all of these in the same change: the `Q-xx` row (status and resolution), the affected GDD section, and the affected requirements.
- Requirement IDs are permanent. Don't renumber them. Mark dropped ones *Withdrawn*.
- Reference requirement IDs in commit messages and code comments where they help, for example `# CMB-06 hit rule`.

## Canonical names

- Classes: **Soldier, Doctor, Assassin, Occultist, Martial Artist.** Use no other class names anywhere. The only exception is the source-map table in `class-abilities.md`, which names claude-ue5's heroes.
- Resources: Stamina (Soldier, Assassin), Faith (Doctor), Mana (Occultist), Ki (Martial Artist).
- Attributes: STR, DEX, CON, INT, WIS, CHA (range 1–30).
- No enemy may be named just "Soldier", because that collides with the class name. Use names like "Soldier Zombie".

## Tech stack

| | |
|---|---|
| Engine | Godot **4.7.x**, standard (non-.NET) build. Latest stable is 4.7.2 |
| Language | **GDScript only** (Q-55), with static typing (`var hp: int`, typed function signatures) |
| Agent tooling | **godot-ai** MCP server ([hi-godot/godot-ai](https://github.com/hi-godot/godot-ai)), an editor addon in `addons/godot_ai/` |
| Tests | GUT 9.7.1, in `addons/gut/`, with tests in `tests/` |
| Targets | Windows Desktop, Web, Android export presets, all on the **Compatibility** renderer (Q-57). Don't use Forward+- or Mobile-only features |

### Layout

```
project.godot
addons/godot_ai/    godot-ai 4.4.2 MCP editor addon (third-party; don't edit)
addons/gut/         GUT 9.7.1 unit-test framework (third-party; don't edit)
data/balance.json   generated balance constants and per-floor tables (from tools/balance_model.py)
data/dungeon.json   hand-authored exploration and floor-generation constants (tick, light radius, floor sizes, rooms, doors, encounters)
data/monsters.json  monster types (name, act, tier, walking speed, its loot table, and its AI profile and abilities: approved for all six acts); stats come from the tier and balance.json. The balance simulation uses the typed monsters on their act's floors
data/party.json     the starting character (start), the five-member test party (members), suggested names, placeholder looks, and each class's starting gear and pack (loadout)
data/items.json     every item in GDD §11 plus the inventory rules (stacks, pack, weight limit, class gear limits). Generated: edit the GDD §11 tables, then run python -I tools/gen_items.py
data/actions.json   combat actions: CMB-05 order, each class's level-1 Cast and Special Move (read by CombatActions)
data/recipes.json   crafting recipes and materials (Q-44; not used by code yet)
data/quests.json    quests: steps, the objects the floor generator places for them, rewards (QST-01)
src/sim/            pure-GDScript simulation (RefCounted, no Nodes). Balance: BalanceData, CombatSim, CampaignSim. Exploration: DungeonData, FloorMap, FloorGenerator, PartyMover, AutoMap, GameClock, WorldSim. Combat: GridCombat, FloorMonster, CombatActions (the eight actions, CMB-05). Items: ItemDB (data/items.json and the gear limits), Inventory (packs, equipment, shared slots, gold), Gear (worn gear sets a hero's combat stats). Loot: LootBudget (a floor's loot counts, shared with CampaignSim), LootGenerator (rolls and places a floor's loot piles; WorldSim picks them up). Campaign: Campaign (what outlives a floor: the party, items, log and every visited floor's changes; WorldSim is one floor of it), SaveGame (save files in user://saves, three slots and an autosave), GearPick (the found gear the simulation assumes, as real items: floor-1 upgrades and recruits' gear). Shared formulas: Rules (hit, damage, spell damage, crit, flee, modifiers, row targeting), used by both CombatSim and GridCombat; Progression (attribute scores, XP, levelling, special-move and ultimate ranks, ultimate cooldowns); Survival (hunger, fatigue, their penalties, rest); Status (status effects and the damage order's steps, live game); Encounters (what a fight is made of, for the simulation and the floors); Traps (trap checks and damage); Quests (the quest log, data/quests.json)
tools/              balance_model.py (generates data/balance.json); gen_items.py (generates data/items.json from GDD §11); run_balance_sim.gd, merge_balance_sim.gd, boss_grid.gd and debug_sim.gd (headless runners); balance_report.gd (shared by the runners); remote_setup.ps1 and distributed_sim.ps1 (simulation hosts); print_floor.gd (prints a generated floor as text); make_portraits.gd (crops the stand-in portrait busts from the class turnarounds)
reports/            balance_sim.md, balance_sim.json and boss_grid.md (simulation output; regenerate, don't hand-edit). reports/parts/ and reports/grid_parts/ hold part files (git-ignored)
tests/              GUT tests
src/view/           rendering that reads sim state: DungeonView (first-person view, placeholder geometry, loot boxes) and dungeon.gdshader (light radius fade, Q-04)
src/ui/             MainScreen (owns the WorldSim, lays out the 1440 x 900 screen), RecruitScreen (a survivor joins), DialogScreen (quest dialogues and choices), QuestPanel (the quest list), AudioDirector (sound cues and music) and the HUD: HudTheme (GDD §14.2 palette), MapCanvas (minimap and full map), PartyCard, MovePad, ViewClick (mouse and touch movement on the view), ActionBar (the combat action strip), ItemSlot (one drag-and-drop item slot), InventoryPanel (the right column's pack), InventoryScreen (I), CharacterSheet (C), Controls (input bindings), GameMenu (Esc menu and Options) and DisplaySettings (window mode and size, saved in user://settings.cfg)
scenes/main.tscn    the main scene (root Control with MainScreen); build UI in code or through godot-ai, don't hand-edit .tscn
assets/             audio (sound effects and music) and portraits (stand-in busts), each listed with its source and licence in assets/MANIFEST.md
```

## Commands

Godot 4.7.2 is installed in `%LOCALAPPDATA%\Programs\Godot\4.7.2\`. The user environment variable `GODOT` points at its **console** build, and `GODOT_AI_DISABLE_TELEMETRY=true` is set. Godot isn't on PATH. A headless run that hits a script error doesn't exit by itself, so always run with a timeout. Confirm export preset names against `export_presets.cfg` once it exists.

```powershell
& $env:GODOT --path .                     # run the game
& $env:GODOT --path . -e                  # open the editor (needed for godot-ai)
& $env:GODOT --headless --path . --import # re-import after adding scripts with class_name
& $env:GODOT --headless --path . -s addons/gut/gut_cmdln.gd '-gdir=res://tests' -gexit   # run all tests
python -I tools/balance_model.py --json   # rewrite data/balance.json and print the balance.md tables
& $env:GODOT --headless --path . -s res://tools/run_balance_sim.gd '--' '--seeds=10'      # balance simulation (~2 min)
& $env:GODOT --headless --path . --export-release "Windows Desktop" build/windows/tbdc.exe
& $env:GODOT --headless --path . --export-release "Web" build/web/index.html
& $env:GODOT --headless --path . --export-release "Android" build/android/tbdc.apk
```

In PowerShell, quote `'--'` and any argument containing `:` or `=`, or PowerShell eats or splits them.

**Splitting the balance simulation** across cores or machines (Windows or Linux, same Godot version): give each process its own seed range and a part file, then merge. On one platform, the merged report is byte-identical to a single run of the same seeds. Seeds are numbered from 0; the merge refuses parts made from a different `data/balance.json`, `data/monsters.json` or `src/sim/` code, or with overlapping seeds. Relative paths are relative to the project folder. On Linux, with the `Godot_v4.7.2-stable_linux.x86_64` binary as `godot`:

```bash
for i in 0 1 2 3 4; do
  timeout 600 godot --headless --path . -s res://tools/run_balance_sim.gd -- --seed-start=$((i*2)) --seeds=2 --part=reports/parts/p$i.part &
done; wait
godot --headless --path . -s res://tools/merge_balance_sim.gd -- --dir=reports/parts
```

Part files from other machines can be copied into one `reports/parts/` folder (or listed as arguments) and merged together. Run `--import` once on a fresh checkout first.

**Tuning bosses:** `tools/boss_grid.gd` plays the campaigns and, at each boss, also fights trial copies of it over a grid of HP and damage multipliers (on top of `BOSS_HP_MULT` and `BOSS_DMG_MULT`). It reports first-attempt win rates for each play style in `reports/boss_grid.md`. It splits the same way: `--seed-start=`, `--seeds=`, `--part=reports/grid_parts/gN.json`, then `--merge=reports/grid_parts`. A 3 × 3 grid over 10 seeds takes about 2 minutes on 10 cores.

```powershell
& $env:GODOT --headless --path . -s res://tools/boss_grid.gd '--' '--seeds=10' '--hp=0.9,1,1.1' '--dmg=0.9,1,1.1' '--reps=4'
```

### Simulation hosts

Long runs can be split across this machine and Linux hosts listed in `tools/sim_hosts.json`. That file is git-ignored because it holds LAN addresses and logins; copy `tools/sim_hosts.example.json` to start one. Each host needs key-based ssh with no password prompt. Its folder sits on the host's local filesystem with the most free space. `jobs` sets how many processes run there; leave headroom on shared machines.

```powershell
powershell -File tools/remote_setup.ps1 -InstallGodot -GodotZip <Godot_v4.7.2-stable_linux.x86_64.zip>   # once: verify the zip's SHA-512 first
powershell -File tools/distributed_sim.ps1 -Tool balance -Seeds 40 -Sync     # -Sync copies the working tree and re-imports first
powershell -File tools/distributed_sim.ps1 -Tool grid -Seeds 40 -Hp 0.9,1,1.1 -Dmg 0.9,1,1.1 -Reps 4
```

- `remote_setup.ps1` installs Godot into `<dir>/godot/` and copies the working tree to `<dir>/project/`, keeping that host's `.godot/` cache. Run it, or pass `-Sync`, after any change to `src/sim/`, `tools/` or `data/`. The merge refuses parts made from different code or data.
- `distributed_sim.ps1` splits the seeds evenly over every process, runs them, copies the parts back and merges them here.
- **Platforms:** Linux and Windows results agree to about 15 significant digits. A merged report from mixed machines matches a single-machine run in every count and win, but not byte for byte.

### godot-ai MCP setup

Done: the addon (v4.4.2) is in `addons/godot_ai/`, enabled in `project.godot`, telemetry is off, and Claude Code is configured (2026-11-30). On a new machine: open the editor (`& $env:GODOT --path . -e`, or the non-console `Godot_v4.7.2-stable_win64.exe` in the same folder), click **Configure** next to Claude Code in the **Godot AI** dock, then restart Claude Code and approve the server. Configure can report "probe timed out" while `uvx` downloads the server the first time; check with the `session_manage` tool before retrying. The plugin builds a version-pinned launch command, so don't hand-write the MCP entry.

Open this project with `--path . -e` or **Import** in the Project Manager. Never use **Create New Project** on this folder: its template overwrites `.gitignore` (which hides `tools/sim_hosts.json`), `.gitattributes` (the LFS rules) and `project.godot`. The plugin adds an autoload (`_mcp_game_helper`) to `project.godot`. Keep it out of release exports. The editor must be open for the MCP tools to work. A game started through godot-ai runs embedded in the editor's Game tab, which owns the window size, so test window resizing and fullscreen in a standalone run (`& $env:GODOT --path .`). The Options menu knows when it's embedded (`DisplaySettings.embedded()`): it turns its display controls off and says how to get a real window.

## Architecture principles

1. **Content is data.** Classes, items, loot tables, monsters, floors, quests, status effects and balance constants live in `data/`, not in code. The item tables in GDD §11 and the roster in `bestiary.md` become data files.
2. **Simulation is separate from presentation.** `src/sim/` holds the grid, party, combat, cooldowns, hunger and fatigue as plain GDScript classes advanced by a fixed-step clock. Pause stops that clock. Nodes in `src/view/` and `src/ui/` read sim state and send commands. They never own game rules.
3. **Determinism.** All randomness goes through seeded `RandomNumberGenerator` instances owned by the sim. Never call the global `randi()`, `randf()` or `randomize()` from gameplay code. The same seed and inputs must give the same result (NFR-DET-01).
4. **Floors are seed plus changes.** A floor is regenerated from its seed, and saves store only what changed on it.
5. **No floor-specific code paths.** Floor goals and key mechanisms (GDD §10.2) are data-driven objective types such as collect, use-item-on, defeat or talk-to.
6. **One formula, one place.** Hit, damage, crit, flee, attribute modifiers and XP each have one implementation with GUT tests (NFR-TST-01).

## Rules quick reference

These come up constantly. Details are in the GDD.

- Grid: 1 tile = 5 ft. 90° turns, strafing allowed, 0.25 s per step. View/light distance 5 tiles; walls drawn up to 10 tiles deep, fading to dark (Q-04). Attacks and spells target only the faced direction, except area effects (Q-38). Pause is P / gamepad Y.
- Floors: 30 floors. **Boss floors (5, 10, 15, 20, 25, 30) are 100 × 100. All other floors are 60 × 60.**
- Party: 5 members (start with 1), front and back rows, keys **1–5**, level cap 30, XP to the next level = 100 × L² (Q-31).
- Hit: `d20 + attack bonus + status > AC`. Damage: `weapon die + STR mod` (melee) or `+ DEX mod` (ranged). Crit 5% plus modifiers.
- Encounters: at most 10 enemies, at most party level + 1. Attacks come from the four cardinal sides only, never diagonals.
- Inventory (Q-54): each character has a **25-item pack**, a **240 weight limit** (worn gear doesn't count) and **8 equipment slots**. The party also has **60 shared slots for equipment only**, weightless, usable only out of combat. Stacks of 30 for potions, food and ammo, 60 for crafting items. Same-type rings don't stack (Q-16).
- Controls: R toggles running (steps 0.125 s; over-encumbered parties can't run, step at 0.5 s and can't flee, Q-46). F1–F8 are the selected member's combat actions, I opens every inventory, C the character sheets. Gamepad (Xbox 360 layout): RT attack, LT defend, RB/LB + face buttons for the other actions, LB + RB ultimate, X inventory, R3 character sheets, L3 run (Q-29, GDD §15).
- UI: base resolution 1440 × 900, first-person view 1052 × 642, right column 340 px, party bar 210 px tall with two rows of 198 × 97 cards (front row on top, back row below, Q-22). Lay everything out in 1440 × 900 coordinates: the project's `canvas_items` stretch mode scales the screen to the window (GDD §18).

## Assets and external resources

| Resource | Location | Notes |
|---|---|---|
| Class art direction | `I:\game assets\3d unity samples\the beautiful dungeon crawler` | Front, side and back turnarounds (`.webp`) per class |
| Monster models | `I:\game assets\3d epicgames media packs\VaultCache\FabLibrary` | Fab packs in Unreal format, plus some Unity-only packs. They need conversion (Q-56); their licences allow use outside Unreal (claude-ue5's survey, Q-33). The catalog is in `bestiary.md` |
| Monster catalog source | [beknar/claude-ue5](https://github.com/beknar/claude-ue5) `docs/monsters.md`, `docs/humanoid_enemies.md`, `docs/heroes.md`, `docs/assets.md` | The user's sibling UE5 project. It has pictures, pack sellers and extraction scripts under `pipeline/` |
| Other 3D, 2D, sound and music | `I:\game assets for graphical assets`, plus the rest of drive `I:` | Large libraries. Search them by name and don't read binaries. Drive `F:` is outdated: don't use it (Q-33) |
| Licence survey | `E:\code\claude-ue5\asset_survey\ue_only.json` (claude-ue5, 2026-11-23) | Whether each asset pack is UE-only: none is; 13 are Unknown and don't ship until identified (Q-33) |
| Fallback image server | `http://192.168.1.35:9090` | LAN-only. Use it when the drives don't have what's needed |
| 3D modeling | Blender MCP server | For models that don't exist yet (for example the mimic, Q-52) |
| HUD mockup | Claude Design canvas "Dungeon Crawler Interface" (linked in the spec) | 5-card layout at 1440 × 900 |

Asset rules:
- Copy assets into the repo only when they're used, and record each one (source path, pack, license, author) in `assets/MANIFEST.md` (NFR-AST-01).
- Never commit an asset whose license is unknown or doesn't allow use outside its original engine.
- Binaries (`*.glb`, `*.png`, `*.webp`, `*.ogg`, `*.wav`) go through Git LFS, set up in `.gitattributes`. Add new binary types there before committing them. Text files are stored with LF line endings.

## Working conventions

- Work toward the current milestone (`requirements.md` §6). Don't build systems for later milestones unless asked.
- Keep each change small and tied to requirement IDs. Add or update GUT tests along with sim logic.
- Before you call a gameplay change done, run the tests and the game (through godot-ai or the run command), and check the behavior against the requirement.
- Content must stay original. Genre conventions are fine. Recreating a specific existing game's named content, art, levels or music isn't.
- The git remote is `https://github.com/beknar/the-beautiful-dungeon-crawler`. Don't push, force-push or rewrite history unless asked.

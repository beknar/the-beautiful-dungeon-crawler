# Game Design Document

**The Beautiful Dungeon Crawler: That Time We Escaped from Tyrant Island and Got Really Powerful**

| | |
|---|---|
| Status | Pre-production, draft 1 |
| Derived from | `TBDC-modern-SPEC.txt` (original spec) and the HUD mockup (Claude Design canvas "Dungeon Crawler Interface") |
| Companion docs | [`requirements.md`](requirements.md) holds the testable requirements and the open-questions log (`Q-xx`) |

This document describes **what the game is and how it plays**. Values marked *(proposed)* are not in the original spec. They were filled in so the design is complete, and they stay provisional until someone signs off on the matching `Q-xx` entry in `requirements.md`. Every balance number here is a starting value for tuning, not a final one.

---

## 1. Overview

| Field | Value |
|---|---|
| Genre | First-person, grid-based party dungeon crawler (RPG) |
| Pitch | A party of five wakes up with basic equipment in a dungeon and has to fight their way out. When they get out, they find a world that moved on without them. A modern-day take on the dark-fantasy dungeon crawler, with modern equipment, classes and capabilities. |
| Platforms | PC (Windows), Web, Android |
| Engine | Godot 4.7 (GDScript), driven by the godot-ai MCP server (§18) |
| Audience | Old-school PC gamers and casual mobile and web gamers, ages 13+ |
| Session length | About 1 hour per floor, boss floors included (Q-10, Q-58) |
| Total playtime | About 30 hours: 30 floors × 1 h (Q-10, decided 2026-12-01; boss floors were 90 minutes) |
| Rating target | ESRB T / PEGI 12 *(proposed, Q-28)* |
| Monetization | Free base game, small paid DLCs (DLC content TBD, Q-30) |

## 2. Design Pillars

1. **Exploration.** Finding interesting rooms, items, quests and stories.
2. **Manage the Party.** The player handles the party's advancement, items and treasure.
3. **Start Weak, Become Powerful.** The party starts with basic gear and one member, and the power curve should be felt on every floor.

When a design decision is in doubt, pick the option that serves these pillars best.

## 3. Setting and Story

- **Premise.** The first character wakes in the sewers beneath a modern city, which is part of "Tyrant Island" (the island is named only in the title so far). An **Old Man** at the start of the dungeon gives the main quests.
- **Structure.** The game has 30 floors in six acts of five. Each act ends with a boss, and **the aesthetic changes after every boss fight**.
- **The way out.** The final act takes place in **cyberspace**. The party hunts for an exit back to "meatspace" through a Mr Johnson and a Fixer, then fights the final boss on floor 30.
- **Ending.** The choice in *The Drowned Bell* sets the ending branch. Escaping leads into "a world that moved on without them". Whether that is an epilogue, post-game content or DLC is open (Q-20).
- **Tone.** Dark fantasy rendered through modern spaces such as sewers, labs, datacenters, offices and prisons, with some deadpan office humor (TPS reports, the FAX machine).

| Act | Floors | Theme | Shop on floor |
|---|---|---|---|
| I | 1–5 | City sewers | (none, start of game) |
| II | 6–10 | Hidden chemistry laboratory | 6 |
| III | 11–15 | Sinister datacenter | 11 |
| IV | 16–20 | Modern office floors (plus a cave with an elevator, Q-03) | 16 |
| V | 21–25 | Modern prison | 21 |
| VI | 26–30 | Cyberspace | 26 |

> **Q-03 (resolved):** Act VI is cyberspace, as in the floor list. Forest or park may still suit the post-escape "world that moved on".

## 4. Core Loop

1. **Explore.** Find weapons, armor, crafting materials, usable items, XP and the exit.
2. **Fight.** Encounters come often enough to punish careless resource management. Death can easily happen.
3. **Loot.** Enough loot drops to give the party a small power bump beyond what level-ups provide.
4. **Solve.** Puzzles unlock optional treasure, floor puzzles open the way on, or the party needs to find a key.
5. **Rest.** The party camps in safe rooms, which uses up food or supplies.
6. **Descend.** Most stairs only need to be found. Every 5th set of stairs is behind a boss.

## 5. Exploration and Movement

| Rule | Value |
|---|---|
| Movement | Grid-based, one tile per step |
| Turning | 90° left or right |
| Strafing | Yes |
| Step duration | 0.25 s animation |
| Running | **R** toggles running, which halves the step duration (0.125 s). An over-encumbered party can't run (§11.1, Q-46) |
| Tile size | 5 ft |
| View distance | 5 tiles (lit and visible). Walls and corridors are drawn up to 10 tiles deep, as in the mockup, and fade into darkness beyond the light radius (default 5). Monsters and auto-map reveal stop at the light radius (Q-04) |
| Light sources | Torches, spells, items. Light radius limits what can be seen |
| Map | Auto-map fills in as tiles are explored. Backtracking is free |
| Wandering monsters | A fixed number per floor, separate from monsters guarding rooms. The number is set per floor in data and tuned through testing (Q-36). Killed wanderers don't come back (Q-40) |

**Facing matters.** The party faces one of four cardinal directions. Interactions such as doors, wall objects, searching and attacks target the tile ahead.

## 6. Time Model

- **Real-time with pause.** The simulation runs in real time, and the player can pause at any moment to issue orders.
- **Cooldowns, not turns.** Every action has a cooldown. Each character acts as soon as their cooldown is ready.
- **Action economy.** The spec says "1 action + 1 move (for entire party)". *Proposed reading:* each character has their own action cooldown, and the party moves as **one unit** with its own move cooldown (the step duration). One move doesn't block anyone's action (Q-11).
- **"Turn" as a unit.** Status effects and damage over time are written "per turn". *Proposed:* 1 turn = **2.0 s of unpaused game time**, kept as a tunable constant (Q-11).
- While paused, nothing advances: cooldowns, durations, hunger and fatigue all stop.

## 7. Party and Characters

### 7.1 Party

| Rule | Value |
|---|---|
| Party size | 5, shown left to right in the party bar |
| Rows | Front row can melee. Back row needs reach weapons, spells or ranged weapons. **Rows are relative to the party's facing:** turning the party turns its rows with it (§8.1). The party bar shows the front row above the back row (§14.1, Q-22) |
| Character creation | Pre-generated |
| Recruitment | Start with **one** character. The other four are found **one per floor on floors 1–4**, so the party is full from floor 4 (Q-27). When one is found, the player picks their **looks and class**, then their recruitment cinematic plays. A class can be picked again, but each member needs **different looks and a different name** (Q-27). A recruit **arrives wearing the gear expected on that floor**, supplied by the game whatever the party has actually found: the best weapon and armor their class can use from the items assumed found by then, the same pick as the balance simulation's (§11.1, PTY-04). A floor-1 recruit wears their class's starting gear (Q-97). **Where:** a survivor stands in a room on each of floors 1–4, about halfway to the stairs (Q-103); walking into them opens the recruitment screen, and "Not now" leaves them waiting (Q-101). The game starts with Mara, a Soldier (Q-103) |
| Swapping | Not allowed once all 5 members are found. The party is fixed |
| Level cap | 30 |
| XP curve | 100 × level² (Q-31). *Proposed:* XP needed to go from level L to L+1 = 100 × L² |
| Death | A character at 0 HP falls **unconscious**. They can be revived at a **shrine** for gold, or with revive scrolls or spells. Reviving one member at a floor's shrine costs **20% of that floor's earnable gold**: all the gold that can be found there plus the sale value of all its loot. Until floors have a gold budget, a revive costs a flat **20 gold**. **Game over** when all five are unconscious at once (Q-19) |

### 7.2 Classes

| Class | Role | Resource | HP / level | Key stat | Signature ability |
|---|---|---|---|---|---|
| Soldier | Tank | Stamina | 10 | STR | Strike |
| Doctor | Healer | Faith | 9 | WIS | Cure |
| Assassin | DPS | Stamina | 8 | DEX | Backstab |
| Occultist | Caster | Mana | 7 | INT | Mana Strike |
| Martial Artist | DPS | Ki | 8 | WIS | Ki-Strike |

Each class's attacks, special moves, spells and boss rewards are in [`class-abilities.md`](class-abilities.md). Four kits are mapped from claude-ue5, and the Doctor is an original design (heals, revives, cleansing, and banishing undead). The ultimates are Soldier **Hold the Line**, Assassin **Execution**, Occultist **Cataclysm**, Martial Artist **Eye of the Storm** and Doctor **Miracle**. They unlock at level 8, cost no resource, and recharge on a cooldown cut by CHA (Q-65).

### 7.3 Attributes

All attributes range from 1 to 30. *Proposed* modifier: `mod = floor((score − 10) / 2)` (Q-25).

| Attribute | Affects |
|---|---|
| Strength | Melee damage (the Soldier's key stat; other classes' melee uses their own, Q-107), carry weight, ultimate move. *(The spec also gave STR the number of special moves. That now comes from each class's key stat: its modifier, from 1 to 6, Q-69)* |
| Dexterity | Hit chance, trap detection, trap dodge, area-effect dodge |
| Constitution | HP, poison resistance, HP regained during a rest, Stamina recovery |
| Intelligence | Mana recovery, Occultist spell power, how fast spells, special moves and ultimate moves are learned |
| Wisdom | Doctor spell power, perception, Faith recovery, Ki recovery, spell resistance |
| Charisma | Store prices, encounter reaction (fight, flight, bargain, parley), ultimate-move cooldown speed |

**Melee damage uses the key stat** (decided 2026-12-03, Q-107): a melee hit adds the class's key-stat modifier, so the Assassin's adds DEX and the Martial Artist's WIS, as the balance simulation has always assumed; a shot adds DEX. STR's other effects stay as listed. **Starting scores** are each class's `CLASSES` row in [`balance.md`](balance.md) §3, the key stat at 16 (STR, INT, WIS and CHA *proposed*, Q-106). A Dexterity ring adds its share to the DEX score. **Built 2026-12-03** (`Progression`): the key stat, DEX, CON, INT (ultimate training) and CHA (Flee, ultimate cooldowns); trap, perception and resistance effects come with those systems (Q-106).

### 7.4 Leveling

Each level adds HP (class HP per level + CON mod), +1 to the key stat every 2 levels plus one free stat point, and new ability ranks and unlocks. HP = (class HP + CON mod) × (level + 1). Mana, Faith and Ki pools are 100 + 15 per level ([`balance.md`](balance.md) §3, Q-42). **There are no skill trees.**

**Built 2026-12-03:** kills give XP (balance.md §3: a floor's fights give 80% of a level, its quests the rest), split among the conscious members, and a member levels up on reaching 100 × L². One stat point a level *(proposed reading, Q-106)*: odd levels raise the key stat, even levels give a free point placed with the "+" beside a score on the character sheet (C); the card shows "Lv 2+" until it's placed. Special moves grow with their rank (levels 1, 6, 12, 18, 24, 30), and the ultimate unlocks at level 8 once trained (class-abilities.md). A recruit joins at the party's lowest level *(proposed, Q-106)*.

## 8. Combat

Combat happens in the same first-person view, without switching to a separate battle screen.

### 8.1 Engagement and facing

- **Triggers:** a monster sees the party, a scripted boss encounter, a negotiation or parley going wrong, or the party bumping into or attacking a monster.
- Monsters usually face the party from the tile ahead, but they can also attack from the **sides and back**. The party may be attacked from **all four sides**, but **never from the diagonals**.
- **Who gets hit depends on where the attack comes from** (Q-78). The direction is relative to the party's facing:

  | Attack from | Can hit |
  |---|---|
  | Ahead | The **front row** |
  | Left or right side | **Anyone in either row** |
  | Behind | The **back row** |

  - If the targeted row is empty, or everyone in it is unconscious, the hit goes to the other row.
  - **Guarding** takes hits aimed at the back row, from any direction.
  - A **back-row** member hit from a **side or behind** takes **75%** of the damage (Q-92). The front row still covers them a little.
  - A monster's AI picks among the members it can hit. The default is random, but data can make a monster prefer, for example, the lowest HP or casters.
  - Turning the party to face a flanker puts it in front of the front row again. The Assassin's **Shadowstep** hits a side or rear monster without turning.
- The party turns or strafes to face a threat. Melee, ranged attacks and spells all target only the faced direction. Area effects (around the party, or party-wide) are the only exceptions (Q-38).
- An encounter has at most **10 enemies**, and none can be more than **1 level above** the party's level.
- *(Proposed, built in the Prototype)* When a monster spots the party, monsters within 6 tiles that can see it join in. A monster that has had neither a path to the party nor sight of it for 10 s gives up. A fight ends when no monster is still after the party. Walking speed is set per monster type in data; attack speed comes from the balance model (`ALERT_RADIUS`, `LOSE_TRACK_S` in `data/dungeon.json`).

### 8.2 Actions

Attack, Cast, Use Item, Defend, Swap Row, Flee, Special Move, Ultimate Move.

**Action buttons (Q-49).** Each action is a button the player presses, for the selected party member. Its cooldown is shown as a **bar that grows**; when the bar is full, the action can be used again. On the keyboard, **F1–F8** press the eight actions in the order above. *Proposed:* Cast and Special Move open that member's list of spells or special moves, each a button with its own bar. Where the buttons sit on the screen is settled when the combat HUD is built.

Ultimate cooldowns count down **only during combat** (Q-84), so a party can't walk around until every ultimate is ready.

**Built for the Vertical Slice (2026-12-01, `data/actions.json`).** Each class has its level-1 kit from `class-abilities.md`:

| Class | Cast | Special Move |
|---|---|---|
| Soldier | none | Shield Bash: stuns the monster ahead (needs a shield) |
| Assassin | none | Shadowstep: hits a monster at a side or behind without turning |
| Martial Artist | Straight Punch (the basic Ki-Strike, melee) | Iron Skin |
| Doctor | Cure | Triage |
| Occultist | Fire | Mana Strike |

More spells and moves come as characters learn them.

How the actions work:
- **Choosing an action.** An action used while its cooldown is running waits for it. One chosen while paused waits for the game to resume (TIM-02). Front-row members still swing at the faced monster on their own between actions.
- **Defend.** The member Defends for **2 s**, and their shield blocks its % (CMB-11).
- **Flee.** Uses CMB-09. Characters have no attributes yet, so every CHA modifier is 0 and the chance is 5%. On a success, every monster loses track of the party, and none notices it again for **5 s**.
- **Cure** heals the member with the lowest share of their HP, until heals can be aimed.
- Defend's 2 s, Flee's 5 s and Cure's targeting were approved by the project lead on 2026-12-02.
- **Use Item** drinks or eats from the member's own pack (decided 2026-12-02):
  - F3, RB + Y or the strip's button make a **smart pick**. If HP is the lower share of its maximum, a healing potion, then food, then a mana potion. Otherwise a mana potion first (Mana, Faith and Ki users only, Q-48). Only an item that restores something missing counts. Within a kind, the smallest that covers what's missing, else the strongest. The button's tooltip names the pick.
  - **Tapping** a potion or food in the pack uses that one.
  - A potion restores its share at once. Food heals its share over 10 s (§11.6). Using an item starts the action cooldown, and one chosen while paused waits like any action.
- **Action cooldown.** Every action's cooldown comes from the member's gear: the main hand's and the armor's cooldown points (§8.3, `balance.md` §1).
- **Ultimate Moves** unlock at level 8 (`class-abilities.md`).

### 8.2a Floor bosses

Every floor boss (floors 5, 10, 15, 20, 25, 30) uses the same three abilities (Q-88, CMB-17). Its look and theme come from `bestiary.md`.

- **Basic hits** on whoever it faces: 30% of its damage. **Area attack** on the whole party every 6 s: 10%. Every boss attack applies **Wounded**.
- **Crushing Blow:** every 30 s the boss winds up for 3 s, with a clear tell, then hits the whole party for the remaining 60%. Defend gives no extra protection against it (a Defending shield still blocks its usual %), so the party has to be healthy before it lands (Q-90).
- **Summoned helpers:** 20 s in, and every 45 s after, two weak (tier-1) helpers arrive from a side or the rear, at most 2 alive at once. A party that keeps facing the boss can't hit them, and they hit whichever row their side reaches. Turning to deal with them leaves the boss on the party's flank for a while.

Each boss's HP and damage are tuned so a typical party wins 40–60% of first attempts (20–40% from floor 15), and a careful party 75% or more (Q-96), in about 3 minutes (`balance.md` §3–4).

### 8.3 Formulas

| Rule | Formula |
|---|---|
| Hit | `d20 + attack bonus + status modifiers > target armor class`. Attack bonus = proficiency (+2, +1 every 3 levels) + the attack's stat mod. Hero AC = 10 + DEX mod + proficiency. Monster AC is set per floor so on-level attacks hit about 65% of the time. Armor stays % damage reduction ([`balance.md`](balance.md) §2, Q-43) |
| Damage, melee | `(weapon die + key-stat mod + rarity bonus) × level bonus` (the key stat, not STR: Q-107) |
| Damage, ranged | `(weapon die + DEX mod + rarity bonus) × level bonus` |
| Level bonus | +2% to all hero damage per level above 1 (×1.58 at level 30). It applies to weapons, spells, Ki attacks and abilities, but not heals ([`balance.md`](balance.md) §2, Q-75) |
| Weapon die | The listed damage N is a die (roll 1dN), plus a rarity bonus of +0 to +5. The Martial Artist's unarmed die is 1d(6 + ⌊0.6 × level⌋) ([`balance.md`](balance.md) §2, Q-12) |
| Armor | Reduces damage taken by the listed percentage |
| Shield | While the character is **Defending**, blocks the listed percentage of damage |
| Critical chance | 5% + status modifiers. *Proposed:* crits deal ×2 damage |
| Dual wielding | The **off-hand hit adds no stat modifier**. It still gets the weapon die, rarity bonus and level bonus (Q-80) |
| Flee chance | 5% + 5% × (the party's best CHA mod − the strongest enemy's CHA mod) + status effects, clamped to 0–100%. The strongest enemy is the highest tier, then the highest level. An over-encumbered party can't flee (Q-24, Q-46) |
| Cooldown modifiers | Weapons, armor and speed potions carry signed cooldown modifiers with no stated unit (Q-13). The base action cooldown is 2.0 s. 1 point = 2.5% of the base, and the summed points are clamped to ±50%. Hasted and Slowed apply after the clamp, with a 0.5 s minimum ([`balance.md`](balance.md) §1, Q-13) |

### 8.4 Status effects

| Effect | What it does | Duration | Cure |
|---|---|---|---|
| Poisoned | Lose X HP per turn | X turns | Antidote, rest |
| Blessed | +X to hit | X turns | n/a |
| Hidden | +X to hit, critical damage | 1 turn | n/a |
| Guarding | Takes hits aimed at the back row | 1 turn | n/a |
| Focused | Regains mana faster | 1 turn | n/a |
| Shielded | −X damage | X turns | n/a |
| Slowed | 2× cooldown | X turns | Wait |
| Hasted | 0.5× cooldown | X turns | n/a |
| Grappled | Cannot move | X turns | Win a grapple check |
| Prone | Takes 2× as long to move | 1 turn | Wait |
| Stun | No actions, can still move | X turns | Wait |
| Blinded | Each attack it makes has an X% chance (40–100%) to miss before the hit roll. A Blinded monster can't see Hidden members and won't start combat. A Blinded party member can only target the tile directly ahead | X s | Wait, Antidote (rank 5), Cleanse |
| Burning | Loses X HP every 0.5 s. Re-applying refreshes the duration and keeps the stronger X (no stacking). A burning creature lights its surroundings (light radius 1). Standing on lava keeps refreshing it | X s | Stepping onto water (puts it out at once), frost damage, Antidote (rank 3), Cleanse, wait |
| Bleeding | Loses X HP every 0.5 s per stack. Up to 3 stacks, each with its own timer. Damage doubles on any tile the bleeder moves or is moved onto | X s per stack | Any heal removes one stack. Antidote (rank 2) and Cleanse remove all. Rest |
| Cursed | Takes +X% damage (15–40%) and deals −15% damage. Doesn't stack: the strongest Curse applies. **Cursed and Blessed cancel:** applying one removes the other | X s | Cleanse, Antidote (rank 5), a consecrated shrine, wait |
| Knocked Back | Forced movement N tiles straight away from the source (cardinal directions only), at 1 tile per 0.1 s. **Stunned while moving.** Hitting a wall, closed door or creature stops it, and it takes 5% of max HP per tile it didn't travel, plus Stun 0.5 s | Until it stops | n/a |
| Pulled | Forced movement straight toward the source until it's on the adjacent tile, with the same speed and stun as Knocked Back. If a blocker is in the way, it stops on the tile before it | Until it stops | n/a |
| Warded | **Absorbs the next N hits completely**, one layer per hit, however big the hit. An area attack takes one layer. Damage over time (Poisoned, Burning, Bleeding) and the HP cost of the user's own spells go around the ward. Re-applying keeps the higher layer count instead of adding. The tag shows the layers left, for example "Warded 3" | X s, or until the layers run out | n/a (beneficial). Some monster abilities strip it (Q-45) |
| Barrier | **A pool that absorbs up to X damage** before HP is touched. Any damage left over carries through. Damage over time *is* absorbed. Re-applying keeps the larger pool. The tag shows the points left | X s, or until the pool is used up | n/a (beneficial) |
| Reflecting | Each incoming hit of the covered kind has an X% chance to be **turned back**: the holder takes nothing, and the attacker takes the hit as it was rolled. The source sets what's covered: *melee*, *ranged and spells*, or *all*. The Martial Artist's Ki strikes count as melee (Q-93). A reflected hit can't be reflected again, and for area attacks only the part aimed at the holder is reflected | X s | n/a (beneficial) |
| Invulnerable | **Takes no damage** and can't receive new negative statuses or forced movement. Statuses already on keep running but deal no damage. Healing still works. When it ends, the holder can't become Invulnerable again for 10 s | X s (abilities: 4 s or less) | n/a (beneficial) |
| Weakened *(proposed, Q-109)* | Deals X% less damage. Some monsters' hits cause it (Q-45) | X s | Cleanse, wait |
| Wounded | **Healing received −X%** (50% from boss attacks). It covers all healing: rites, potions, food and Regenerate. Each new hit from its source refreshes it. Doesn't stack: the strongest applies. Floor bosses apply it with their attacks, and data can give it to other monsters (Q-81) | 6 s, refreshed | **Can't be cleansed** (Cleanse and Antidote don't remove it). Wait |

The X values come from the source of the effect (spell, item or monster) and are stored in data. Where no source gives one, `STATUS_DEFAULTS` in `data/balance.json` holds a proposed value (Q-109). **Built 2026-12-03** (`Status`, `GridCombat`): all of these on members and monsters in the live game, with tags on the party cards, forced movement, the damage order below, and every monster ability in `data/monsters.json`. Damage over time is listed per turn (Poisoned: 1 turn = 2 s, Q-11) or per 0.5 s (Burning, Bleeding).

**Forced movement rules (Knocked Back, Pulled):**
- **Crossing tiles counts.** Lava, water, traps and teleport tiles all trigger when a creature is moved across them, so pushing a monster into lava or onto a teleport pad is a real tactic.
- **Ends Grappled.**
- **The party moves together.** When a monster pushes or pulls the party, the whole party moves as one unit, and collision damage hits every member.
- **Size.** Creatures 250 cm or taller, or longer than one tile, can't be moved. Bosses and minibosses move half the distance, rounded down.

**Damage resolution order.** Each incoming hit goes through these steps in order:
1. **Guarding** decides who is hit.
2. **Invulnerable:** the hit stops here.
3. **Reflecting:** roll for a reflect. On a reflect, the hit goes back to the attacker and stops here.
4. **Warded:** spend one layer and the hit stops here.
5. **Cursed** adds +X% damage.
6. Armor reduces by its %, and a Defending shield blocks its %.
7. **Shielded** subtracts its amount. Shielded's X is a flat amount or a percentage, depending on its source.
8. **Barrier** absorbs what's left, up to its pool.
9. The rest comes off HP.

**Which approved abilities use these effects** (`class-abilities.md`):

| Effect | Abilities |
|---|---|
| Warded | Ash Ward (3 layers), Bone Armor (5), Ablation Shield (1–6, and each absorbed hit is also dealt back at full damage), Crystal Slash (1 layer, renewed every 6 s) |
| Barrier | Bulwark of Faith (30% of the party's total max HP) |
| Reflecting | Pulse Slash (melee, 25%), Mirror of Retribution (ranged and spells, 100%) |
| Invulnerable | Sanctum (4 s). Bosses can also use it between phases |

**Immunities** are data tags on each monster (MON-02). *Proposed:*
- Constructs (robots, golems) and undead don't bleed.
- Fire creatures (for example Lava Devil, Magma Alien) don't burn.
- Eyeless creatures can't be Blinded.

## 9. Survival: Hunger, Fatigue, Rest

- **Hunger and fatigue are both on.** The floors supply just enough food to keep the party **slightly above starvation**: **95% of what the party burns**. Cooking makes up the rest (§11.9, Q-44). Full rules and numbers are in `balance.md` §5 (Q-26, approved 2026-11-30). In summary:
  - **Satiety** (0–100, start 60) drains **100 per hour** of unpaused time.
    - **Hungry** below 50: regeneration −25%.
    - **Starving** below 25: also −15% damage, and rests restore half the HP.
    - **Famished** at 0: lose 1% max HP every 10 s, and no resting.
  - **Fatigue** rises **3 per minute**, plus 1–15 per fight depending on the fight type.
    - **Tired** at 50: cooldowns +10%.
    - **Exhausted** at 75: +25% and −2 to hit.
    - **Collapsing** at 100: +50%, and no special moves or ultimates.
- **Food** heals over time (for example, Bread heals 1% per second for 10 s) and restores **10 satiety per point of weight**.
- **Rest** happens at **safe rooms** (about one per 2 fights' worth of map). Each member eats a **20-satiety meal**, or the rest is short. Resting recovers 60% + 5% per CON mod of max HP, **refills Mana, Faith and Ki completely**, resets fatigue, cures Poisoned, and revives unconscious members at the room's shrine. **Every safe room has a shrine**, so every floor, including floors 1–7 before the Doctor's revives, has at least one (Q-71). **Built 2026-12-03** *(details proposed, Q-108)*: satiety and fatigue are kept per member and show as tags on the cards (Hungry, Tired …) and on the character sheet. **T** or the **Rest** button rests inside a safe room, out of combat: 20 s in which the party stays put, interrupted if a monster finds it. Each member eats from their own pack first, the least filling food first. A shrine revives an unconscious member at 1 HP for 20 gold (PTY-08), when the party faces it and presses Space, or at the start of a rest while the party can pay. A floor has 9 safe rooms (rooms without monsters, spread along the walk from the start), each with a shrine pillar on its centre tile, shown as a green dot on the map.
- **Treasure budget per floor** (`balance.md` §5): 95 satiety of food per member per floor-hour, 1 healing potion per member (from floor 16, 1 per 2 members except on boss floors, Q-87), 1 mana potion per Mana, Faith or Ki user, and 6 equipment drops with rarity weighted by floor band, weighted toward the newest items (one first found within the last 5 floors is 3× as likely; floor 30 uses floor 29's items until the boss's fixed loot, Q-32). Potions are the best tier found 2 floors after it starts dropping, mana potions included (Q-100). A **revive scroll** on every odd floor (1, 3 … 29, Q-71). Ammunition for about 90% of the shots each ranged user fires (§11.2b). The food, potions, equipment and scroll **lie in piles in the rooms** (never the start room): each equipment piece and scroll alone, potions and food in piles of 1–3. **Walking onto a pile picks it up**: each item goes to the first pack with room that stays within the 240 weight limit (else the first pack with room), equipment no pack can take goes to the shared slots out of combat (or when the fight ends), and whatever doesn't fit stays (Q-99). A floor's loot is rolled for the party on the first visit and kept with the floor's changes (SAV-02). Piles show in the view and as dots on the map. **Monster drops** (MON-02, `data/monsters.json`): a dead monster leaves a pile on its tile with its share of the kill food, and by the bestiary's chances a family part, its act's essence, a **gold purse** (small = 2 + floor, medium 3×, large 10×, *proposed*) or one of the floor's equipment pieces held back for its monsters; gold goes straight to the party's purse (Q-101, Q-104). **Ammunition** for each ranged user lies in caches and drops from monsters (§11.2b).
- **Regeneration** (Q-77):
  - **In combat:** Mana, Faith and Ki regenerate at a flat **2 + 0.2 × key-stat modifier per second** (Q-82).
  - **Out of combat:** they only trickle back, at 0.2% of the pool per second (about 8 minutes from empty).
  - **HP** never regenerates on its own.
  - **Stamina** regenerates at all times.

  So resting and food are what actually restore a party between fights.
- **Simulated result** (careful play): a rest every 5–6 fights, mostly from fatigue. Satiety settles around 58–63, Hungry about 13% of the time and never Starving. Typical play is similar (Hungry 12%). Careless play rests about every 3 fights, mostly because its members fall, and snacks when Hungry, so it's rarely hungry (`reports/balance_sim.md`).

## 10. Dungeon and World

### 10.1 Floor rules

| Rule | Value |
|---|---|
| Number of floors | 30 |
| Grid size, regular floor | 60 × 60 tiles (every floor except 5, 10, 15, 20, 25, 30) |
| Grid size, boss floor | 100 × 100 tiles (floors 5, 10, 15, 20, 25, 30 only) |
| Layout | Procedurally generated *(proposed: from a seed stored in the save, so a floor regenerates the same way)* |
| Hub | Shops appear on the floor after each boss and buy and sell equipment and supplies (Q-20) |
| Backtracking | Free, including to earlier floors |
| Map reveal | Auto-map as explored |

Procedural generation has to place the hand-authored pieces each floor needs: quest objects, key mechanisms, safe rooms, shrines, shops and boss arenas.

### 10.2 Floor list

| # | Name | Theme | Goal | Key mechanism |
|---|---|---|---|---|
| 1 | Sewer Level 1 | City sewers | Find stairs down | Guarded by monsters |
| 2 | Sewer Level 2 | City sewers | Find stairs down | Guarded by monsters |
| 3 | Sewer Level 3 | City sewers | Find stairs down | Guarded by monsters |
| 4 | Sewer Level 4 | City sewers | Find stairs down | Guarded by monsters |
| 5 | Sewer Boss Level | City sewers | Fight the boss | Guarded by boss |
| 6 | Lab Level 1 | Chemistry lab | Find stairs down | Find pieces of a chemical formula |
| 7 | Lab Level 2 | Chemistry lab | Find stairs down | Find a key |
| 8 | Lab Level 3 | Chemistry lab | Find stairs down | Guarded by monsters |
| 9 | Lab Level 4 | Chemistry lab | Find stairs down | Guarded by monsters |
| 10 | Lab Boss Level | Chemistry lab | Fight the boss | Guarded by boss |
| 11 | Datacenter 1 | Datacenter | Find stairs down | Find the data floppies |
| 12 | Datacenter 2 | Datacenter | Find stairs down | Find the data floppies |
| 13 | Datacenter 3 | Datacenter | Find stairs down | Guarded by monsters |
| 14 | Datacenter 4 | Datacenter | Find stairs down | Find the encryption key and decrypt the floppies |
| 15 | Datacenter Boss Level | Datacenter | Fight the boss | Guarded by boss |
| 16 | Office 1 | Modern office | Find stairs down | Find the TPS reports |
| 17 | Office 2 | Modern office | Find stairs down | Find the TPS report cover |
| 18 | Office 3 | Modern office | Find stairs down | Find the FAX machine |
| 19 | Office 4 | Modern office | Find stairs down | Guarded by monsters, FAX the reports |
| 20 | Office Boss Level | Modern office | Fight the boss | Guarded by boss |
| 21 | Prison 1 | Modern prison | Find stairs down | Find the keycard |
| 22 | Prison 2 | Modern prison | Find stairs down | Find the prison menu |
| 23 | Prison 3 | Modern prison | Find stairs down | Find the hidden escape tunnel |
| 24 | Prison 4 | Modern prison | Find stairs down | Guarded by monsters, collapse the escape tunnel |
| 25 | Prison Boss Level | Modern prison | Fight the boss | Guarded by boss |
| 26 | Cyberspace 1 | Cyberspace | Find exit to meatspace | Find the Black ICE virus, defeat the encryption on the door |
| 27 | Cyberspace 2 | Cyberspace | Find exit to meatspace | Find the virtual cyberdeck, which directs you to Mr Johnson |
| 28 | Cyberspace 3 | Cyberspace | Find exit to meatspace | Find Mr Johnson, who tells you where the Fixer is |
| 29 | Cyberspace 4 | Cyberspace | Find exit to meatspace | Talk to the Fixer, who is a prisoner |
| 30 | Cyberspace Boss Level | Cyberspace | Fight the boss | Guarded by boss |

The monster roster, per-act assignments and boss picks are in [`bestiary.md`](bestiary.md): Rock (F5), Titan (F10), Nasty (F15), Devil (F20), Troll the Warden (F25) and the Fantasy Dragon (F30). Base stats are in `balance.md` §3. Abilities, AI and loot are designed for Act I only (`bestiary.md`, approved 2026-11-30, Q-45).

### 10.3 Tile types

| Tile | Blocks movement | Blocks sight | Interaction |
|---|---|---|---|
| Floor | No | No | (none) |
| Wall | Yes | Yes | Secret doors, proximity traps |
| Door | Until opened | Until opened | Open, lock, bar, bash, set off trap |
| Stairs | No | No | Change floor; not during a fight: Flee first, or win (Q-102) |
| Shrine (safe rooms) | Yes | No | Revive for gold; rest in its room (§9) |
| Elevator | No | No | Change floor |
| Trap | No | No | Detect with skill, disarm, set off |
| Water | No | No | Slows movement, hides items |
| Lava | No | No | −X HP per turn |
| Teleport | No | No | Moves the party elsewhere |
| Fog | No | Partially | Obscures sight and can hide monsters. The tile must be searched to find objects on it |
| Grass | No | No | Walking through can turn up crafting items (common parts, §11.9) and food |

**Built 2026-12-03** *(values proposed, Q-110)*: each floor holds the balance simulation's 18 fights, 11 regular and 4 elite in rooms and 3 wandering groups that walk from room to room, made from the act's monsters; a fight has at most 10 monsters, at most 1 level above the party (CMB-10). **Doors:** 15% locked and 5% barred (bash with the front row's STR, d20 against 15, or 20 from a barred door's far side; the noise alerts nearby monsters; a bar lifts from its own side), 8% trapped. **Secret doors:** 2 a floor, only on loops; Space on a wall searches it (WIS, d20 against 15), and passing may notice one (against 20). **Traps:** 4 a floor in corridors; passing next to one may spot it (DEX, d20 against 14); Space disarms a spotted one (against 13; failing by 5 sets it off); one sets off on each conscious member for 10% of max HP, half on a DEX save (against 12), never below 1 HP. **Light:** a lit torch gives radius 5 and burns 30 minutes; without one it's 3 (§11.5b).

## 11. Items, Inventory and Economy

### 11.1 Rules

| Rule | Value |
|---|---|
| Shared equipment slots | 60 slots for the whole party, separate from the characters' packs. They hold only equipment (weapons, armor, shields, rings, amulets, cloaks), and items there have no weight. Equipment moves between the shared slots and the characters only out of combat (Q-54) |
| Over-encumbered | A character over their 240 weight limit is over-encumbered. The party moves as one, so if any member is, the party can't run (§5), its steps and turns take twice as long (0.5 s), and it can't Flee (Q-46) |
| Stack size | 30 for potions, food and ammunition. 60 for crafting items of the same type |
| Ammunition | Ranged weapons use one round per shot from the wielder's pack. With no matching ammunition, the weapon can't attack (§11.2b, Q-47) |
| Equipment per character | 8 slots: Head, Body, Main Hand, Off Hand, Ring ×2, Amulet, Cloak. No Head, Amulet or Cloak items exist yet |
| Off Hand | A shield, or (the Assassin only) a second short blade for her twin-dagger attack (CMB-16). Main-hand cooldown points count; the off-hand blade's don't |
| Two-handed weapons | 2h Swords and Heavy (2h) weapons **empty the Off Hand into the pack and lock it** while held (decided 2026-12-02) |
| Starting gear | **Basic gear** (decided 2026-12-02): Soldier: Dagger, Orc Warrior's Armor, Viking Round Shield. Assassin: two Daggers, Orc Warrior's Armor. Martial Artist: Cotton Wraps, Orc Warrior's Armor. Doctor: Dagger, Orc Warrior's Armor, Viking Round Shield. Occultist: Dagger. Each carries a Small Healing Potion and 2 Bread; Mana, Faith and Ki users also a Small Mana Potion. Better gear is found (`data/party.json`). Floor 1's monsters are tuned for this gear, so its finds are a felt power jump; floor 1's 6 equipment pieces start with a weapon and an armor upgrade for each member whose class has one among the floor-1 items (the Occultist has none, the Martial Artist no armor), and floor 2 is tuned for a party wearing them (Q-95, ITM-05). Floor 1's recruit gets theirs when they join (Q-99); later recruits arrive wearing the gear expected on their floor (Q-97) |
| Class gear limits | Soldier: all armor, all weapons. Assassin: light and medium armor, all weapons. Occultist: no armor, daggers only. Martial Artist: light armor, unarmed (with hand-wraps or knuckles, §11.2a) or short blades. Doctor: all armor, daggers and short swords. **Shields:** Soldier and Doctor any shield, Assassin wood shields only, Occultist and Martial Artist none |
| Personal carry | Each character has a pack of up to 25 items, apart from their 8 equipment slots, and a **weight limit of 240** for the pack. Worn equipment doesn't count toward it (Q-54) |
| Inventory screen | **I** (or the on-screen Inventory button) opens every character's inventory at once: the five packs and the shared equipment slots |
| Rarity tiers | Common, Uncommon, Rare, Very Rare, Legendary. Each adds a damage bonus per hit: +0, +1, +2, +3, +5 (Q-06) |
| Currency | Gold, found in the dungeon and earned by selling items |
| Shops | On the floor after each boss (6, 11, 16, 21, 26). CHA changes prices |

"Level found" is the range of floors where the item can drop (inclusive). Floor 30 isn't in any range. *Proposed:* the floor-30 boss has fixed loot.

### 11.2 Weapons

*Speed* is the signed cooldown modifier (§8.3). A negative value means faster.

| Item | Type | Wt | Value | Speed | Damage | Floors |
|---|---|---|---|---|---|---|
| Dagger | Short Blade | 1 | 1 | −8 | 1 | 1–29 |
| Leaf-blade Knife | Short Blade | 2 | 2 | −7 | 2 | 6–29 |
| Obsidian Knife | Short Blade | 3 | 3 | −6 | 3 | 11–29 |
| Bone Blade | Short Blade | 4 | 4 | −5 | 4 | 16–29 |
| Survival Knife | Short Blade | 5 | 5 | −4 | 5 | 21–29 |
| Kukri | Short Blade | 6 | 6 | −3 | 6 | 26–29 |
| Sniper's Knife | Short Blade | 7 | 7 | −2 | 7 | 27–29 |
| Wrist Blade | Short Blade | 8 | 8 | −1 | 8 | 28–29 |
| Viking Short Sword | Short Sword | 9 | 9 | 0 | 9 | 1–29 |
| Sherwood Sword | Short Sword | 10 | 10 | 0 | 10 | 8–29 |
| Orc Cleaver | Short Sword | 11 | 11 | 0 | 11 | 16–29 |
| Toothed Bone Sword | Short Sword | 12 | 12 | 0 | 12 | 24–29 |
| Arming Sword | 1h Sword | 13 | 13 | 0 | 13 | 6–29 |
| Longsword | 1h Sword | 14 | 14 | 0 | 14 | 11–29 |
| Viking Sword | 1h Sword | 15 | 15 | 0 | 15 | 16–29 |
| Veteran's Sword | 1h Sword | 16 | 16 | 0 | 16 | 21–29 |
| Templar Sword | 1h Sword | 17 | 17 | 0 | 17 | 26–29 |
| Eastern Sabre | Eastern Sword | 18 | 18 | +1 | 18 | 16–29 |
| Katana | Eastern Sword | 19 | 19 | +1 | 19 | 21–29 |
| Wakizashi | Eastern Sword | 20 | 20 | +1 | 20 | 26–29 |
| Plate Knight's Sword | 2h Sword | 21 | 21 | +2 | 21 | 14–29 (moved from 11) |
| Paladin's Sword | 2h Sword | 22 | 22 | +3 | 22 | 16–29 |
| Dark Knight's Sword | 2h Sword | 23 | 23 | +3 (was +4) | 23 | 21–29 |
| Ursag's Horn Blade | 2h Sword | 24 | 24 | +3 (was +5) | 24 | 26–29 |
| Shortbow | Ranged | 9 | 9 | 0 | 9 | 1–29 |
| Longbow | Ranged | 10 | 10 | 0 | 10 | 11–29 |
| Viking Bow | Ranged | 11 | 11 | 0 | 11 | 16–29 |
| Crossbow | Ranged | 12 | 12 | 0 | 12 | 21–29 |
| Dwarf Crossbow | Ranged | 13 | 13 | 0 | 13 | 26–29 |

**Modern weapons** drop alongside the medieval ones (Q-47; list approved 2026-11-30). Each copies the die, weight, value, speed and floors of the medieval weapon in the last column, so adding them doesn't change the power curve; the choice between them is about looks and, for ranged weapons, which ammunition the party has. **Club** and **Heavy** are new types. They count as "all weapons" in the class gear limits, so only the Soldier and Assassin can use them. Firearms are Ranged weapons and use DEX for damage.

| Item | Type | Wt | Value | Speed | Damage | Floors | Ammunition | Mirrors |
|---|---|---|---|---|---|---|---|---|
| Baseball Bat | Club | 9 | 9 | 0 | 9 | 1–29 | | Viking Short Sword |
| Machete | Short Sword | 10 | 10 | 0 | 10 | 8–29 | | Sherwood Sword |
| Crowbar | Club | 13 | 13 | 0 | 13 | 6–29 | | Arming Sword |
| Riot Baton | Club | 14 | 14 | 0 | 14 | 11–29 | | Longsword |
| Fire Axe | Heavy (2h) | 22 | 22 | +3 | 22 | 16–29 | | Paladin's Sword |
| Sledgehammer | Heavy (2h) | 23 | 23 | +3 | 23 | 21–29 | | Dark Knight's Sword |
| Chainsaw | Heavy (2h) | 24 | 24 | +3 | 24 | 26–29 | | Ursag's Horn Blade |
| Nail Gun | Ranged | 9 | 9 | 0 | 9 | 1–29 | Nails | Shortbow |
| Pistol | Ranged | 10 | 10 | 0 | 10 | 11–29 | Pistol Rounds | Longbow |
| Revolver | Ranged | 11 | 11 | 0 | 11 | 16–29 | Pistol Rounds | Viking Bow |
| Pump Shotgun | Ranged | 12 | 12 | 0 | 12 | 21–29 | Shotgun Shells | Crossbow |
| Hunting Rifle | Ranged | 13 | 13 | 0 | 13 | 26–29 | Rifle Rounds | Dwarf Crossbow |

### 11.2b Ammunition (Q-47)

Every ranged weapon uses up ammunition: **one round per shot**, taken from the wielder's pack. Ammunition stacks to **30**. **With no matching ammunition, the weapon can't attack** (its Attack button is greyed out), so a ranged user should carry a melee backup or keep a stock.

| Ammunition | Used by |
|---|---|
| Arrows | Shortbow, Longbow, Viking Bow |
| Bolts | Crossbow, Dwarf Crossbow |
| Nails | Nail Gun |
| Pistol Rounds | Pistol, Revolver |
| Shotgun Shells | Pump Shotgun |
| Rifle Rounds | Hunting Rifle |

Approved 2026-11-30:
- Each round weighs 0.1, so a full stack of 30 weighs 3.
- **Budget per floor:** about 90% of the shots one ranged user fires on a floor, for each ranged user in the party, so ammunition runs a little short, as food does. It comes from monster drops, placed caches, and 10–20 rounds found with each ranged weapon. **Built 2026-12-02** (Q-105): a ranged user fires about 300 shots on a floor (one per action cooldown through the floor's fights), so the floor holds 270 rounds for them (90%; more on boss floors, for the boss fight), half in caches placed on arrival and half dropped by the monsters; ammunition goes to the pack of whoever shoots it, the one with the fewest rounds first. **Shooting:** a member holding a ranged weapon shoots from either row at the first monster in line ahead, within the light radius; walls and closed doors stop the shot; damage is the weapon's die + DEX. The simulation doesn't model ammunition yet.
- Sale values wait for the gold economy (Q-19).

### 11.2a Unarmed gear: hand-wraps and knuckles (Martial Artist only, Q-79)

Unarmed gear goes in the **Main Hand** slot. It's not a weapon: the Martial Artist keeps her unarmed die, 1d(6 + ⌊0.6 × level⌋). Each item adds its **flat bonus to every unarmed hit**, can roll a **rarity** like any other item (+0 to +5 per hit), and has **one enchantment slot**. Its cooldown points count like a weapon's.

- **Wraps** are faster, with smaller bonuses.
- **Knuckles** are slower, with bigger bonuses.
- Both come out about even on damage per second. The choice is speed (more hits, so more on-hit enchantment effects) against weight of each blow.

| Item | Type | Wt | Value | Speed | Bonus per hit | Floors |
|---|---|---|---|---|---|---|
| Cotton Wraps | Hand-wraps | 1 | 1 | −1 | +0 | 1–29 |
| Leather Wraps | Hand-wraps | 1 | 6 | −1 | +1 | 6–29 |
| Silk Wraps | Hand-wraps | 1 | 11 | −2 | +1 | 11–29 |
| Kevlar Wraps | Hand-wraps | 1 | 16 | −2 | +1 | 16–29 |
| Carbon-Fiber Wraps | Hand-wraps | 1 | 21 | −2 | +2 | 21–29 |
| Monofilament Wraps | Hand-wraps | 1 | 26 | −2 | +2 | 26–29 |
| Brass Knuckles | Knuckles | 2 | 2 | +1 | +1 | 1–29 |
| Iron Knuckles | Knuckles | 2 | 7 | +1 | +2 | 6–29 |
| Spiked Knuckles | Knuckles | 2 | 12 | +1 | +2 | 11–29 |
| Steel Cestus | Knuckles | 3 | 17 | +2 | +3 | 16–29 |
| Titanium Knuckles | Knuckles | 2 | 22 | +2 | +3 | 21–29 |
| Shock Knuckles | Knuckles | 3 | 27 | +2 | +4, and a crit also **Stuns** for 0.5 s | 26–29 |

**Ki Seals (enchantments).** A Ki Seal goes into a wrap's or knuckle's enchantment slot.
- **Effects:** each seal carries one effect from the matching tier of the Soldier's slash table (`class-abilities.md`), for example Ember, Frost, Venom or Gale at tier 1. The effect applies on every unarmed hit.
- **Where they drop:** elites and minibosses. The tier follows the act: tier 1 in Act I, up to tier 5 in Acts V–VI.
- **Swapping:** a new seal replaces the old one, which is destroyed.

With wraps or knuckles, the Martial Artist deals about **103–122% of the Soldier's damage per second** from floor 5 (`balance.md`).

### 11.3 Armor

| Item | Class | Wt | Value | Speed | Damage taken | Floors |
|---|---|---|---|---|---|---|
| Orc Warrior's Armor | Light | 10 | 10 | −11 | −10% | 1–29 |
| Orc Veteran's Armor | Light | 11 | 11 | −10 | −13% | 3–29 |
| Orc Skirmisher's Armor | Light | 12 | 12 | −9 | −16% | 4–29 |
| Orc Bruiser's Armor | Light | 13 | 13 | −8 | −19% | 6–29 |
| Orc Raider's Armor | Light | 14 | 14 | −7 | −22% | 11–29 |
| Gnu'rs Armor | Light | 15 | 15 | −6 | −24% | 16–29 |
| Dardan's Armor | Light | 16 | 16 | −5 | −27% | 21–29 |
| Costalmne's Armor | Light | 17 | 17 | −4 | −30% | 26–29 |
| Orme's Armor | Light | 10 | 12 | −11 | −33% | 4–29 |
| Tiefling's Armor | Light | 11 | 13 | −10 | −36% | 6–29 |
| Desert Hero's Armor | Light | 12 | 14 | −9 | −39% | 8–29 |
| Templar's Armor | Medium | 18 | 18 | −3 | −42% | 1–29 |
| Eastern Knight's Armor | Medium | 19 | 19 | −2 | −45% | 4–29 |
| Demonic Armor | Medium | 20 | 20 | −1 | −48% | 6–29 |
| Bedvar's Armor | Medium | 21 | 21 | 0 | −51% | 11–29 |
| Split Armor | Medium | 22 | 22 | 0 | −54% | 16–29 |
| Executioner's Armor | Medium | 23 | 23 | 0 | −57% | 21–29 |
| Crocodile Warrior's Armor | Medium | 24 | 24 | 0 | −60% | 26–29 |
| Bear Warrior's Armor | Heavy | 25 | 25 | +1 | −63% | 16–29 |
| Elephant Warrior's Armor | Heavy | 26 | 26 | +2 | −66% | 18–29 |
| Plate Armor | Heavy | 27 | 27 | +3 | −69% | 21–29 |
| Paladin's Armor | Heavy | 28 | 28 | +4 | −72% | 23–29 |
| Dark Knight's Armor | Heavy | 29 | 29 | +5 | −75% | 26–29 |
| Broddi's Dwarf Armor | Heavy | 30 | 30 | +6 | −78% | 27–29 |
| Epic Plate | Heavy | 31 | 31 | +7 | −81% | 28–29 |

> **Balance flags (Q-14).** Orme's, Tiefling's and Desert Hero's armor are lighter and drop earlier than Costalmne's, yet reduce more damage. Templar's Armor (−42%) drops from floor 1. Damage reduction stacks up to −81% before shields. These numbers need a balance pass.

### 11.4 Shields

All shields have speed modifier 0. The listed percentage applies only while the character is Defending.

| Item | Material | Wt | Value | Blocks | Floor |
|---|---|---|---|---|---|
| Viking Round Shield | Wood | 1 | 1 | 4% | 1 |
| Heraldic Shield | Wood | 2 | 2 | 6% | 3 |
| Dock Shield | Wood | 3 | 3 | 8% | 5 |
| Iron-Bound Viking Shield | Wood | 4 | 4 | 10% | 7 |
| Beast Shield | Metal | 5 | 5 | 12% | 9 |
| Eastern Shield | Metal | 6 | 6 | 14% | 11 |
| Heater Shield | Metal | 7 | 7 | 16% | 13 |
| Desert Shield | Metal | 8 | 8 | 18% | 15 |
| Kite Shield | Metal | 9 | 9 | 20% | 17 |
| Lady Knight's Shield | Metal | 10 | 10 | 22% | 19 |
| Plate Knight's Shield | Metal | 11 | 11 | 24% | 21 |
| Crusader Shield | Wood | 12 | 12 | 26% | 23 |
| War Tower Shield | Metal | 13 | 13 | 28% | 25 |
| Scutum | Wood | 14 | 14 | 30% | 27 |
| Broddi's Shield | Metal | 15 | 15 | 32% | 29 |

The spec gives each shield a single floor rather than a range. *Proposed:* treat it as the earliest floor, so the shield can drop from that floor through 29.

### 11.5 Potions

All potions weigh 1. Healing and mana potions restore a percentage of the maximum.

| Tier | Healing | Mana | Speed (cooldown) | Value | Floors |
|---|---|---|---|---|---|
| Small | 10% | 10% | −1 | 1 | 1–29 |
| Medium | 20% | 20% | −2 | 2 | 5–29 |
| Large | 30% | 30% | −3 | 4 | 9–29 |
| Uncommon | 40% | 40% | −4 | 8 | 13–29 |
| Wondrous | 50% | 50% | −5 | 16 | 17–29 |
| Rare | 60% | 60% | −6 | 32 | 20–29 |
| Very Rare | 70% | 70% | −7 | 48 | 24–29 |
| Legendary | 80% | 80% | −8 | 75 | 28–29 (Legendary Speed Potion is listed as 24–29) |

A **mana potion restores whichever of Mana, Faith or Ki the drinker uses** (Q-48). Stamina isn't covered, since it regenerates at all times. Speed potions need a duration (TBD). **Built 2026-12-03:** speed potions add their cooldown points to the drinker's gear points (inside the same clamp) for a placeholder 60 s (`SPEED_POTION_S`, Q-35 open), and are used only when tapped.

### 11.5a Scrolls (Q-99)

Scrolls stack to 30, like potions. Using one in combat costs the user's action (Use Item, CMB-05); out of combat it works at once.

| Item | Effect | Revive HP | Wt | Value | Floors |
|---|---|---|---|---|---|
| Revive Scroll | Brings an unconscious member back: the first one in party order | 25% | 0.1 | 50 (Q-100) | 1–29 (placed on odd floors only, Q-71) |

### 11.5b Light (MOV-07, Q-110)

*(Proposed)* The party carries its light. With a lit torch the light radius is 5 tiles; with none it's 3. A torch burns for 30 minutes of unpaused time, then the next torch in a pack is lit by itself. Torches stack to 30, like potions.

| Item | Burns (min) | Light radius | Wt | Value | Floors |
|---|---|---|---|---|---|
| Torch | 30 | 5 | 1 | 2 | 1–29 |

### 11.6 Food

Each food heals a percentage of max HP over 10 s.

| Found food | Wt | Value | Heal | Floors |
|---|---|---|---|---|
| Bread | 1 | 1 | 10% (1%/s) | 1–29 |
| Cheese | 2 | 2 | 10% (1%/s) | 3–29 |
| Fish | 3 | 3 | 20% (2%/s) | 6–29 |
| Fruit | 4 | 4 | 30% (3%/s) | 9–29 |
| Nuts and Seeds | 5 | 5 | 40% (4%/s) | 12–29 |
| Jerky | 6 | 6 | 50% (5%/s) | 15–29 |
| Hardtack | 7 | 7 | 60% (6%/s) | 18–29 |
| Travel Cake | 8 | 8 | 70% (7%/s) | 21–29 |
| Sweet Roll | 9 | 9 | 80% (8%/s) | 24–29 |
| Well Done Steak | 10 | 10 | 90% (9%/s) | 27–29 |

| Found in grass | Wt | Value | Heal | Floors |
|---|---|---|---|---|
| Wild Apples | 1 | 3 | 15% | 1–29 |
| Wild Plums | 2 | 4 | 15% | 3–29 |
| Wild Berries | 3 | 5 | 15% | 6–29 |
| Grapes | 4 | 6 | 15% | 9–29 |
| Field Mushrooms | 5 | 7 | 15% | 12–29 |
| Eggs | 6 | 8 | 15% | 15–29 |
| Bird's Eggs | 7 | 9 | 20% | 18–29 |
| Morels | 8 | 10 | 20% | 21–29 |
| Pumpkin | 9 | 11 | 25% | 24–29 |
| Wild Honey | 10 | 12 | 30% | 27–29 |

### 11.7 Quest items

Quest items weigh 0, have no value and can't be sold.

| Item | Floor | Purpose |
|---|---|---|
| Pump-House Key | 1 | Opens the pump house in *The Drowned Bell* |
| Chemical Formula (pieces) | 6 | Opens the next level |
| Key | 7 | Opens the next level |
| Data Floppies | 11 (and 12) | Opens the next level |
| Encryption Key | 14 | Decrypts the floppies, opens the next level |
| TPS Reports | 16 | Opens the next level |
| TPS Report Cover | 17 | Opens the next level |
| FAX Machine | 18 | Used on floor 19 |
| Keycard | 21 | Opens the next level |
| Prison Menu | 22 | Opens the next level |
| Black ICE Virus | 26 | Defeats the door encryption |
| Virtual Cyberdeck | 27 | Points the party to Mr Johnson |

### 11.7a Quest rewards (QST-08)

Items a quest gives. They never drop at random, and come at the rarity listed. *Hit bonus* adds to the wielder's attack bonus.

| Item | Type | Wt | Value | Speed | Damage | Rarity | Hit bonus | Quest |
|---|---|---|---|---|---|---|---|---|
| The Commander's Sword | Short Sword | 9 | 60 | 0 | 9 | Rare | 2 | *The Commander's Sword* (floor 1) |

### 11.8 Magic rings

Rings weigh 0. Each grants a percentage bonus.

| Tier | HP Potency | Magic Potency | Dexterity | Value | Floor |
|---|---|---|---|---|---|
| 1 | +10% HP | +10% Mana | +10% DEX | 1 | 1 |
| 2 | +20% | +20% | +20% | 2 | 4 |
| 3 | +30% | +30% | +30% | 3 | 7 |
| 4 | +40% | +40% | +40% | 4 | 10 |
| 5 | +50% | +50% | +50% | 5 | 13 |
| 6 | +60% | +60% | +60% | 6 | 16 |
| 7 | +70% | +70% | +70% | 7 | 19 |
| 8 | +80% | +80% | +80% | 8 | 22 |
| 9 | +90% | +90% | +90% | 9 | 25 |
| 10 | +100% | +100% | +100% | 10 | 28 |

Corrections from the spec: Dexterity Ring 9 "+90% De" was read as +90% DEX, and Dexterity Ring 10 "+10%0" as +100% DEX. **Rings of the same type don't stack** (Q-16): a character wearing two only gets the stronger one's bonus, so two rings are worth wearing only if they're different types.

### 11.9 Crafting (Q-44)

Drafted 2026-12-01 from the crafting in [beknar/claude-ue5](https://github.com/beknar/claude-ue5) (`docs/game-guide.md`). The project lead chose the shape: **craft at a safe room, no durability**. **Approved 2026-12-01.** The recipes are data (`data/recipes.json`).

**Where and when.** The party crafts at a **safe room** (§9), out of combat, wherever it could rest. Crafting uses materials from any member's pack. Each craft takes **30 s of game time**, which counts toward hunger and fatigue like walking. Crafting is the only thing at a safe room that takes time without resting.

**Who.** Each recipe group belongs to a class, as in claude-ue5 (there, only the Mage and Martial Artist brew potions):

| Group | Crafter | Makes |
|---|---|---|
| **Alchemy** | Doctor or Occultist | Healing and mana potions, antidotes, elixirs |
| **Cooking** | Anyone | Meals |
| **Gunsmithing** | Soldier or Assassin | Ammunition |
| **Socketing** | Soldier | Socket stones |
| **Scribing** | Occultist | Scrolls |

**Materials.** All stack to **60** (INV-02) and weigh 0.1 each.

| Kind | Materials | Where they come from |
|---|---|---|
| **Common parts** | Scrap Metal, Wire, Cloth, Chemicals, Duct Tape, Batteries | Grass (TIL-06), chests and caches, breaking down gear |
| **Family parts** | Ichor (zombies, mutants), Venom Sac (parasites, spiders), Chitin (insects, shells), Circuit Shard (machines, cyberspace), Fang (orcs, beasts), Horn (demons, horned brutes) | Monster drops (`bestiary.md`, "Extra loot") |
| **Essences** | Faint (Acts I–II), Bright (III–IV), Radiant (V–VI) | Tier-4 monsters (15%), minibosses and bosses |

**Recipes** (examples; the full list is `data/recipes.json`):

| Recipe | Group | Materials | Makes |
|---|---|---|---|
| Healing Potion | Alchemy | 2 Ichor, 1 Chemicals (Large and up: + 1 essence of the act) | One healing potion of the best tier found so far, one tier lower |
| Mana Potion | Alchemy | 2 Chemicals, 1 Batteries (Large and up: + 1 essence) | One mana potion, as above |
| Antidote | Alchemy | 1 Venom Sac, 1 Chemicals | Cures Poisoned, and blocks it for 30 s |
| Elixir of Iron Hide *(learned)* | Alchemy | 2 Chitin, 1 Bright essence | −25% damage taken for 60 s |
| Elixir of Might *(learned)* | Alchemy | 2 Horn, 1 Bright essence | +25% damage for 60 s |
| Elixir of Swiftness *(learned)* | Alchemy | 2 Fang, 1 Bright essence | Action cooldowns −20% for 60 s |
| Elixir of Regeneration *(learned)* | Alchemy | 3 Ichor, 1 Radiant essence | Heals 2% of max HP per second for 30 s |
| Field Meal | Cooking | 2 found foods | One meal: the satiety and healing of both, **+25%** |
| Hunter's Stew | Cooking | 2 found foods, 1 Fang | As Field Meal, and −15% damage taken for 120 s |
| Feast Pie *(learned)* | Cooking | 3 found foods, 1 Horn | As Field Meal, and +15% damage for 120 s |
| Ammunition | Gunsmithing | 1 Scrap Metal, 1 Chemicals (arrows and bolts: 1 Cloth, 1 Fang) | 10 rounds of one type the party uses (§11.2b) |
| Red / White / Green / Blue Stone *(learned)* | Socketing | 2 Horn / Chitin / Ichor / Circuit Shard, 1 essence | Red: +10% damage. White: −8% damage taken. Green: heals 0.5% of max HP per second in combat. Blue: +10% Mana, Faith or Ki regeneration |
| Scroll *(learned)* | Scribing | 1 Circuit Shard, 1 essence | One cast of a tome spell the party has learned, usable by anyone |

**Rules.**
- **No durability and no repair.** Gear never wears out.
- **No crafted item beats the best found** (claude-ue5's rule). Crafted potions are one tier below the best tier the party has found so far. Stones are modest, and ammunition is standard.
- **Sockets.** Every weapon and armour piece of Uncommon rarity or better has **one socket**. A stone is set or swapped at a safe room, and a replaced stone is lost.
- **Unlocks.** The basic recipes are known from the start. Advanced (*learned*) recipes come from **Recipe** items found in chests from Act II on. A recipe needing an essence can only be made once that essence can drop.
- **Breaking down.** At a safe room, unwanted equipment breaks down into common parts: 1 per rarity tier, plus 1 (a Rare item gives 3). Uncommon or better also has a 25% chance of an essence of its act.
- **Food gap.** Found food covers 95% of what the party burns (SRV-02). A Field Meal gives +25% on top of its ingredients, so cooking about a fifth of the food found closes the gap.

The balance simulation doesn't model crafting yet (`balance.md`).

## 12. Quests

| Quest | Type | Giver | Objectives | Reward |
|---|---|---|---|---|
| Find a Way Out | Main | Old Man (dungeon start) | Leave the dungeon | You get to live |
| The Drowned Bell | Main (choice), **floor 1** | Old Man | *Modern version (approved 2026-11-30):* the old flood bell in the sewer's pump station, from a 1950s storm-drain flood that drowned the workers inside. Find the **pump-house key**, then relight the **3 gas pilot flames** on the old pump boilers (each needs fire, a torch kept dry through water, or an Occultist spell). Then choose: **ring the flood bell**, which opens the floodgates, lifts the curse and flushes away the drowned workers' ghosts, or **free the ghosts** and let the curse spread. *(Spec: find the key, light 3 braziers, ring the bell or free the ghosts)* | Ending branch |
| Drain the Flooded Chapel | Main | Woman in distress | Turn valves on 3 floors. Each lowers the water and opens new tiles | New areas |
| The Echo Door | Main | A book you discover | Find N mural fragments, then ring bells in the order they show | Weapon-enhancing item |
| Two Keys, One Door | Main (choice) | Two factions | Use one faction's key. The other faction turns hostile on the next floor | Better prices at some stores, armor-enhancing item |
| Chart the Floor | Side | Cartographer | Map 100% of a floor's tiles | Gold, plus a map item that reveals secret walls |
| The Missing Patrol | Side, **floor 1** | A police radio found on the floor, still crackling | *Modern version (approved 2026-11-30):* a police patrol went down after reports of things in the sewers. Follow its clues (a dropped flashlight, a body-cam, scratch marks, a blood trail) to a hidden maintenance door and find the patrol. *(Spec: a note; helmet, scratch marks, blood trail; find the squad)* | Gold |
| The Shifting Corridor | Side | Sign on a wall | Work out how the corridor rearranges after each rest and reach the sealed vault | Vault loot |
| Escort the Survivor | Side | Troop commander | Bring a wounded NPC to safety. The NPC eats rations, slows movement and draws wandering monsters | Gold, rations |
| The Dying Torch | Side | (none) | Cross a pitch-black level before your N torches run out | New tiles |
| The Poisoned Well | Side | A sick person | Find the antidote ingredient before the poison wears down or kills an NPC group | Gold, rations |
| A Letter for Odran | Side | A grieving widow | Deliver the letter | Gold |
| The Commander's Sword | Class (Soldier), **floor 1** | Soldier class quest | *Modern version (approved 2026-11-30):* a National Guard unit was sent into the sewers and never came out. Its commander has mutated into **The Commander** (miniboss, `bestiary.md`) and still carries his dress sabre. Defeat him and take it | **The Commander's Sword**: a 1h Sword with damage 9, Rare (+2 damage) and +2 to hit, which can take a slash |
| Consecrate the Shrines | Class (Doctor) | Doctor class quest | Consecrate 3 defiled shrines. Only the Doctor can banish their undead guards | New Doctor spells or ability boosts |
| The Rival Thief | Class (Assassin) | Assassin class quest | Catch the rival before they reach the treasure room, or team up with them | New Assassin abilities or boosts |
| The Scattered Spellbook | Class (Occultist) | Occultist class quest | Collect 4–6 spellbook pages from wall bookshelves | One new spell per page |
| The Manual of Techniques | Class (Martial Artist) | Martial Artist class quest | Find the martial-arts manual by fighting through a series of tournaments | New techniques |
| Rats Below the Granary | Bounty | Shopkeeper | Clear 6 nests and defeat the Rat King | Gold, magic item |
| The Mimic Hunt | Bounty | Shopkeeper | Use the map to track a mimic chest that moves between rooms, then defeat it | Gold, magic item |
| The Champion's Challenge | Bounty | Shopkeeper | Win 3 fights under special rules (for example, no healing or back row only) | Unique item |

The spec lists *The Drowned Bell* twice. The two entries are merged above.

**The vertical slice is floor 1** (Q-18), with *The Drowned Bell*, *The Missing Patrol* and *The Commander's Sword* in the modern versions above. The other quests don't have a floor yet, and many still use fantasy framing (chapel, curse, shrines, granary) that needs modern versions too.

**Built 2026-12-03** (`data/quests.json`, `Quests`; details proposed, Q-111): the three floor-1 quests and Find a Way Out. The Old Man near the start gives *The Drowned Bell*: the pump-house key lies in the farthest room, the pump house is locked behind doors only that key opens, its 3 pilot flames light with a burning torch or an Occultist, and the flood bell offers the choice (an ending flag). A crackling police radio gives *The Missing Patrol*: 4 clues on the floor lead to a hidden maintenance door (a secret door) and the patrol's room; the reward is a large gold purse. *The Commander's Sword* starts with a Soldier in the party: The Commander waits in the farthest room and drops the sword (§11.7a). Quest NPCs and things stand on their tiles; face one and press Space. The quest list in the right column shows the tracked quest's steps, and a star on the map marks its next target.

## 13. Progression and Difficulty

- **Leveling** adds HP, stat points and new abilities (amounts in Q-42). There are no skill trees.
- **Difficulty curve.** The spec's "floor N = level 1N" is unfinished. *Proposed:* the expected party level on arrival at floor N is about N, so floor 30 is reached near the level cap of 30 (Q-17).
- **Power sources** outside leveling: loot (§4, step 3), rings, quest rewards, class quests and enhancement items.
- **Enemy scaling.** Enemies on a floor are at most 1 level above the party.

## 14. UI and HUD

### 14.1 Main screen layout (base 1440 × 900)

This layout comes from the HUD mockup (Claude Design canvas "Dungeon Crawler Interface", revised for 5 cards).

```
┌──────────────────────────────────────────────┬──────────────────┐
│ [compass · floor name]                       │ MAP      Facing N│
│                                              │  minimap 308×242 │
│        FIRST-PERSON VIEW 1052 × 642          ├──────────────────┤
│                                              │ QUESTS  3 active │
│ ┌message log 480w─┐            ┌move pad───┐ │  tracked: expand │
│ │ last events     │            │ ↰  ↑  ↱   │ │  others: 1 line  │
│ └─────────────────┘            │ ←  ↓  →   │ ├──────────────────┤
│                                └───────────┘ │ INVENTORY wt/max │
├──────────────────────────────────────────────┤  5×3 slots 56px  │
│ PARTY BAR, top row: FRONT (198 × 97 cards)   │  Gold            │
│ PARTY BAR, bottom row: BACK                  │                  │
└──────────────────────────────────────────────┴──────────────────┘
   16 px outer padding · 16 px gaps · right column 340 px wide
```

| Element | Position and size | Shows | Interactions |
|---|---|---|---|
| First-person view | Top left, 1052 × 642 | Corridor up to 10 tiles deep, monsters, items on the floor | Click wall objects. Drag items onto it (to drop) and from it (to pick up). Click or tap to move: the left or right third turns, the bottom quarter of the middle steps back, the rest of the middle steps forward (Q-29) |
| Compass and location | Pill at the top center of the view | Facing direction, floor name | None |
| Message log | Bottom left of the view, 480 px wide | Last 10 events | Scroll for history |
| Movement pad | Bottom right of the view, 3 × 2 grid of 52 px buttons | Turn left, forward, turn right / strafe left, back, strafe right | Click, tap or keys. A press moves at once, and holding a button keeps walking or turning, like a held key (Q-29) |
| Party bar | Bottom, 210 px tall: two rows of 198 × 97 cards, the front row on top and the back row below (Q-22) | Portrait (64 × 79), name, class, level, HP bar, resource bar, status tags | Click or tap to select. Right-click or long-press (0.5 s) opens that member's character sheet. Drag to reorder or to move a member to the other row. Drop an item on a card to put it in that member's pack (Q-29) |
| Minimap | Top of the right column | Explored tiles, doors, stairs, quest star, party arrow | Click to open the full map, click a spot to walk there |
| Quest list | Middle of the right column | Tracked quest expanded with checkboxes, others collapsed with progress counts | Click to track or see details |
| Inventory | Bottom of the right column | The selected member's pack: 5 × 3 slots over 2 pages, stack counts, their weight out of 240, gold (Q-21) | Drag (mouse or touch) to equip, use or drop: onto a party card to give or equip, onto the character sheet's slots, onto the view to drop, onto another slot to rearrange. Tap to use, long-press for details (Q-29) |

**Party bar: two rows (Q-22).** The bar is split into two rows, one above the other. **Front-row members go on the top row, back-row members on the bottom row**, each row in party order from the left. The default is 3 front and 2 back. Swap Row, or dragging a card to the other row, moves a member. Each row has five 198 px columns with 16 px gaps (the width of the view), so a card stays the same size however the members are split.

**Party card (compact).** Each card is **198 × 97 px** (two rows and a 16 px gap fill the 210 px bar). *Proposed layout, checked by screenshot when it's built:*
- The portrait on the left at **64 × 79** (the 96 × 118 bust scaled down; the full size is on the character sheet).
- To its right: the name and level (with the member's 1–5 key number and a small class icon), the HP bar and the resource bar with their numbers, and a line of status icons.

The selected card has a gold outline. A card that has just taken damage flashes a red border (UI-07).

**Inventory panel (Q-21).** The panel shows the **selected member's pack**: 15 slots per page over 2 pages (25 items), with page arrows showing "1 / 2". Page 2 has 10 slots and 5 locked ones. The header shows that member's weight against their 240 limit (in red when over), and the party's gold. A details line at the bottom shows the item last right-clicked or long-pressed. The 60 shared equipment slots and the other packs are on the full inventory screen (I).

**Item slots (INV-04, INV-05).** Built 2026-12-02 with placeholder icons: the item's initials on a colour for its kind (H1 and M1 for tier-1 healing and mana potions). A stack shows its count. Rarity is the border colour plus a corner shape, so it doesn't rely on colour alone: none (Common), dot (Uncommon), diamond (Rare), star (Very Rare), crown (Legendary).
- **Drag** a slot onto another slot to move, stack, swap or equip it, or onto a party card to put it in that member's pack. A refused move says why in the message log ("Wood shields only", "Not during a fight").
- **Tap** a potion or food in a pack to use it, as that member's Use Item. Tap anything else for its details.
- **Right-click or long-press** (0.5 s) shows its details.
- Dropping onto the view, and picking up from it, come with items on the floor.

**Inventory screen (I).** It covers the first-person view, with the four on-screen buttons still on top. On the left are all five packs, 25 slots each, with each member's weight. On the right are the 60 shared equipment slots, with a details line below them.

**On-screen buttons (Q-29, UI-15).** Four buttons are always on screen, in a row at the **top right of the view**, 40 px tall so they're easy to tap: **Inventory** (same as I), **Character** (same as C, the character sheets), **Pause** (same as P) and **Menu** (same as Esc). They work with a mouse and by touch.

**Ability activation (Q-29, UI-14).** The selected member's **action strip** sits at the **bottom centre of the first-person view**, between the message log and the movement pad. It has eight 40 px buttons, each with a cooldown bar that grows: Attack, Cast, Use Item, Defend, Swap Row, Flee, Special Move and Ultimate Move. A title names the member. Tapping or clicking a button does the same as F1–F8. Pick the member by tapping their card, then the action.
- A greyed button can't be used now; its tooltip says why.
- A lit button is waiting for its cooldown or for the game to resume.
- The strip was planned on the selected card, but a 198 × 97 card can't hold eight tappable buttons (changed 2026-12-01).

**Character sheet.** It opens from the Character button, from C, or by right-clicking or long-pressing a party card, which also selects that member. It covers the first-person view and follows the selected member. Gear is dragged between the sheet's 8 equipment slots and the pack panel in the right column, by mouse or touch.
- **Left:** the 96 × 118 bust placeholder, with the member's class, level and row.
- **Middle:** the equipment slots. The Off Hand shows as locked while a two-handed weapon is held.
- **Right:** what the gear gives them: HP and resource, damage die and rarity bonus, the off-hand blade, the action cooldown, armor %, the shield's block % and ring bonuses.
- Attributes and skills come with character attributes.

**Party selection** uses keys **1–5**, in party order (the number on each card).

**Portrait feedback.** Portraits are animated 2D busts that react to the action. When a character takes damage, the portrait grimaces and the card border flashes red.

### 14.2 Visual style (mockup baseline, Act I)

The palette and fonts change with each floor and area theme. The sewer and dungeon baseline from the mockup:

| Token | Value |
|---|---|
| Background | `#0b0908` |
| Panel | `#1a1613`, raised `#231e19` |
| Border | `#3a3027`, strong `#4a3f34` |
| Text | `#e8dfcf`, muted `#a89a85`, bright `#f4ecdf` |
| Accent | `#c9a45c` (gold) |
| HP bar | `#c4483a` on `#2a1715` |
| Resource bar | `#5d8fe0` on `#151d2b` |
| Fonts | Cinzel (headings, names, compass), Alegreya Sans (body) |
| Radii | Panels 10 px, slots 6 px, pills 999 px |

For colorblind safety, bars must also show numbers and differ in lightness, not just in hue.

### 14.3 Other screens

Title, character sheet, full map, shop, rest/camp, game over. Also needed *(proposed)*: pause/options (key rebinding, text size, colorblind settings), save/load, the recruitment screen (choose looks and class) and the cinematic player. **Recruitment screen (built 2026-12-02, Q-101):** a centred panel over the dimmed, paused game: "A SURVIVOR", five class buttons, a name field with an unused suggested name, the looks as coloured swatches (ones a member already has are greyed out), a line saying what's still missing ("Pick a class", "Dex is already in the party"), and **Join** / **Not now**. Esc or B is Not now.

**Esc menu (UI-13).** Esc or Start opens a centred panel over a dimmed screen with **Resume**, **Save game**, **Load game**, **New game**, **Options** and **Quit to desktop** (hidden on the Web). The game is paused while it's open and goes back to how it was when it closes, so a game paused with P stays paused. Esc, Start or B steps back: from a page to the menu, then out. **Save game** lists the three slots, each showing its floor, play time and date or "Empty"; choosing one saves there. **Load game** lists the autosave and the three slots (empty ones greyed out); loading, like **New game**, asks "Are you sure?" first, since progress since the last save is lost (SAV-01, Q-101). **Options** holds the display mode (windowed or fullscreen) and the window size, chosen from common resolutions that fit the screen: 1280 × 720, 1280 × 800, 1366 × 768, 1440 × 900, 1600 × 900, 1680 × 1050, 1920 × 1080, 1920 × 1200, 2560 × 1080, 2560 × 1440, 2560 × 1600, 3440 × 1440 and 3840 × 2160. Changes apply at once and are saved for the next session. Fullscreen uses the screen's own resolution. On the Web and Android the browser or device sets the size, so these options are greyed out. Key rebinding, text size and colorblind settings join Options later (CTL-06, NFR-ACC-01).

## 15. Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move forward / back | W / S | LS forward / back |
| Turn left / right | Q / E | LS left / right |
| Strafe left / right | A / D | D-pad left / right |
| Interact | Space | A |
| Select party member | 1–5 | D-pad up / down |
| Open full map | M | Back |
| Menu (UI-13; closes the full map first if it's open) | Esc | Start |
| Back out of a menu | Esc | B |
| **Pause** (Q-29) | P | Y |
| **Run** on / off (Q-46) | R | Left-stick click (L3) |
| **Inventory**: every character's (Q-54) | I | X |
| **Character sheets** | C | Right-stick click (R3) |
| **Combat actions** for the selected member (Q-29): | F1–F8, in §8.2 order | |
| Attack | F1 | RT |
| Cast | F2 | RB + X |
| Use Item | F3 | RB + Y |
| Defend | F4 | LT |
| Swap Row | F5 | RB + B |
| Flee | F6 | LB + B |
| Special Move | F7 | RB + A |
| Ultimate Move | F8 | LB + RB |

The gamepad layout follows the usual Xbox 360 conventions (decided 2026-11-30, Q-29): the triggers attack and block, holding RB (or LB) turns the face buttons into the other actions, and clicking the left stick toggles running. Without a shoulder button held, the face buttons keep their own jobs (A interact, B back, X inventory, Y pause).

All keys must be rebindable. **Touch and mouse** (Android, mobile web and any mouse, decided 2026-12-01, Q-29) use what's on screen:
- **Movement:** the movement pad (a press moves, holding walks), or a tap on the view (the sides turn, the middle steps forward, its bottom steps back).
- **Actions:** the action strip at the bottom centre of the view (§14.1).
- **Inventory:** drag and drop in the inventory panel and on the character sheet.
- **Character sheets:** right-click or long-press a card.
- **Pause and Menu:** the on-screen Inventory, Character, Pause and Menu buttons (§14.1).

Browsers keep some function keys for themselves (F5 reloads the page, F11 goes fullscreen), so F1–F8 must be checked in the Web build.

## 16. Art Direction

- **Style.** Stylized 3D, with fully modeled, textured and animated monsters and 3D environments for walls, ceilings and floors.
- **Wall sets.** 1–2 main wall sets per floor, split by area, each with 3–4 variants and 15+ decorations. This applies to both 60 × 60 and 100 × 100 boss floors.
- **Portraits.** Animated 2D busts at 96 × 118 that react to the action (grimacing and a red-flashing card when hit). They show at full size on the character sheet and at 64 × 79 on the party cards (Q-22).
- **Class art reference.** `I:\game assets\3d unity samples\the beautiful dungeon crawler` holds front, side and back turnarounds for all five classes: `soldier`, `doctor`, `assassin`, `occultist`, `martialartist` (`*-front.webp`, `*-side.webp`, `*-back.webp`).
- **Asset sources** are listed in `AGENTS.md`. Licenses must be confirmed before anything ships.

**Portraits, built 2026-12-03:** stand-in busts, the head and shoulders of each class's front turnaround (cleared to ship by the project lead, Q-113), tinted by the member's looks, with a breathing motion and a shake and red wash when hit. Real animated busts come later.

## 17. Audio

- **Music.** 2–3 tracks per floor, general combat music, and boss combat music for each boss.
- **Sound effects.** Footsteps, doors, drips, spells, hits.
- **Built 2026-12-03** *(stand-ins, Q-113)*: the AudioDirector plays the cues the game raises (footsteps, doors, hits and misses, spells, a growl when a fight starts, pickups, drips while exploring) and crossfades exploring, combat and boss music. Options has Volume, Music and Sound-effects sliders. Every file and its licence is in `assets/MANIFEST.md`.

## 18. Technical Design Notes

| Area | Value |
|---|---|
| Engine | **Godot 4.7** (latest stable 4.7.2, released 18 Aug 2026). The standard (non-.NET) build is used |
| Language | **GDScript**. Using C# would put Web export at risk, so C# is not used (Q-55) |
| Renderer | **Compatibility** (OpenGL 3.3, WebGL 2 on the Web) on PC, Web and Android, so every platform looks the same. Web can only use this renderer (Q-57) |
| AI tooling | **godot-ai** MCP server ([hi-godot/godot-ai](https://github.com/hi-godot/godot-ai)): MIT license, Godot 4.7+, an editor addon. It edits scenes, nodes, scripts and signals, runs the game with input and screenshots, and runs tests. Setup is in `AGENTS.md` |
| Tests | GUT (Godot Unit Test), run headless *(proposed)* |
| Save system | Save anywhere, including during combat while paused (Q-39). A floor keeps every change the party made to it, and dead monsters stay dead (Q-40). Three manual slots plus an autosave every time the party takes the stairs (Q-101). A save holds the campaign seed, the party, every visited floor's changes and the current floor's live state, so a loaded game plays on exactly as it would have; floors come back from their seeds (SAV-02) |
| Performance | 60 fps at 1080p, 30 fps at 4K |
| Resolution | Base 1440 × 900. Fullscreen and windowed modes, set in the Esc menu (UI-13). **Scaling rule *(proposed)*:** the whole screen is laid out at 1440 × 900 and scaled evenly to fit the window, keeping its 16:10 shape. Other shapes get bars in the background colour (pillarboxing at 16:9, letterboxing at 4:3). Text and panels are redrawn at the scaled size, and the first-person view renders at the window's real pixel count, so neither is blurred by the scaling |
| Accessibility | Rebindable keys, adjustable text size, colorblind-safe bars |

*Proposed architecture principles* (details in `AGENTS.md`):
- **Simulation separate from presentation.** Grid, party, combat and timers run in a fixed-step simulation that pause can freeze. Rendering and animation read from it.
- **Content as data.** Classes, items, floors, quests, status effects and loot tables live in data files, not in code.
- **Deterministic procedural generation.** Each floor is generated from a seed, so saves stay small and bugs can be reproduced.

## 19. Scope and Milestones

| Milestone | Contents |
|---|---|
| Prototype | 1 floor, movement, minimap, 1 fight |
| Vertical slice | 1 full floor, all 5 classes through a debug or test party (the spec said 4, Q-09), quests, inventory |
| Alpha | All floors playable |
| Beta | Content complete, balancing |
| Release | TBD |

## 20. Not Yet Designed

These systems are referenced but have no spec yet. Each is tracked in `requirements.md`:
post-escape content and DLC (Q-20, Q-30).

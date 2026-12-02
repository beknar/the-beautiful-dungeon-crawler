# Requirements

**The Beautiful Dungeon Crawler: That Time We Escaped from Tyrant Island and Got Really Powerful**

| | |
|---|---|
| Status | Draft 1, derived from `TBDC-modern-SPEC.txt` |
| Design detail | [`game-design-doc.md`](game-design-doc.md) (GDD). Section numbers below (§) point there |
| Owner of decisions | Project lead. Open items are in [§5 Open questions](#5-open-questions-and-conflicts) |

## 1. Conventions

- **IDs** are `<AREA>-<nn>`, for example `CMB-03`. Never reuse or renumber an ID. Mark a dropped requirement as *Withdrawn* instead of deleting it.
- **Priority:** **Must** is required for the milestone, **Should** is expected but can slip one milestone, and **Could** is nice to have.
- **Milestone** is the first build where the requirement has to work: **P** Prototype, **VS** Vertical Slice, **A** Alpha, **B** Beta, **R** Release.
- **Source:** **Spec** means stated in the original spec. **Prop.** means proposed while deriving these docs, which needs sign-off on the linked `Q-xx`.
- Every requirement should be testable. Where a number is still TBD, the requirement says so and links a `Q-xx`.
- Balance numbers live in data files and the GDD. Requirements describe behavior, and they cite a number only where the number defines the behavior.

## 2. Product Requirements

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| PRD-01 | The game ships on Windows PC, Web (browser) and Android. | Must | R | Spec |
| PRD-02 | The game is built in Godot 4.7 (standard build) using GDScript. | Must | P | Spec |
| PRD-03 | Content suits players aged 13+ and targets ESRB T / PEGI 12 (Q-28). | Must | R | Prop. |
| PRD-04 | The base game is free. Paid DLC is supported, but no DLC content is required for Release (Q-30). | Must | R | Spec |
| PRD-05 | A typical floor takes about 1 hour, and a boss floor about 90 minutes (Q-58). Full completion takes 24–30 hours (Q-10). | Should | B | Spec |
| PRD-06 | The main quest can be finished without buying any DLC. | Must | R | Prop. |
| PRD-07 | Every platform uses Godot's Compatibility renderer (Q-57). | Must | P | Prop. |

## 3. Functional Requirements

### 3.1 Movement and exploration (GDD §5)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| MOV-01 | The party moves on a square grid, one tile per step. | Must | P | Spec |
| MOV-02 | The party turns 90° left or right and faces one of four cardinal directions. | Must | P | Spec |
| MOV-03 | The party can strafe left and right without changing facing. | Must | P | Spec |
| MOV-04 | Each step and turn plays a 0.25 s animation, and input during it is buffered or ignored, never lost mid-tile. | Must | P | Spec |
| MOV-05 | The party can't move into tiles that block movement (walls, closed doors). The attempt gives feedback (a sound or a log message). | Must | P | Spec |
| MOV-06 | What the party can see is limited by view distance (default 5 tiles) and light radius. Walls and corridors render up to 10 tiles deep and fade into darkness beyond the light radius; monsters and auto-map reveal stop at it (Q-04). | Must | P | Spec |
| MOV-07 | Torches, spells and items act as light sources that set the light radius. Torches are used up over time. | Must | VS | Spec |
| MOV-08 | The auto-map records every tile the party has seen, along with doors, stairs, quest markers and the party's position and facing. | Must | P | Spec |
| MOV-09 | Backtracking is free, both within a floor and to earlier floors, and floor state persists: everything the party changed stays changed, and dead monsters, wandering ones included, don't come back (Q-40). | Must | A | Spec |
| MOV-10 | Clicking a known tile on the minimap or full map walks the party there by the shortest known path. The walk stops when a threat appears. | Should | VS | Spec |
| MOV-11 | R toggles running, which halves the step duration (0.125 s). If any member is over-encumbered (INV-07), the party can't run, its steps take twice as long (0.5 s) and it can't Flee (Q-46). | Must | VS | Spec |

### 3.2 Time model (GDD §6)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| TIM-01 | Gameplay runs in real time, and the player can pause at any time, in or out of combat. | Must | P | Spec |
| TIM-02 | While paused, the player can still give orders (choose actions and targets) and look at the inventory, map and character sheets. | Must | P | Spec |
| TIM-03 | Pausing freezes cooldowns, status durations, hunger, fatigue, light burn and monster AI. | Must | P | Spec |
| TIM-04 | Each character has an independent action cooldown. The party moves as one unit with its own move cooldown (Q-11). | Must | P | Spec |
| TIM-05 | One "turn" is a fixed span of unpaused game time (proposed 2.0 s), set in data (Q-11). | Must | P | Prop. |

### 3.3 Party and characters (GDD §7)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| PTY-01 | The party has at most 5 members, shown left to right in the party bar. | Must | P | Spec |
| PTY-02 | Each member is in the front row or the back row. Only the front row can melee. The back row uses reach weapons, ranged weapons or spells. Rows are relative to the party's facing (Q-22, Q-78). | Must | P | Spec |
| PTY-03 | A new game starts with exactly one pre-generated character (Q-27). | Must | VS | Spec |
| PTY-04 | The other 4 members are recruited one per floor on floors 1–4. When a character is found, the player chooses their looks and class, and then that character's cinematic plays. A class can be picked more than once, but each member must have different looks and a different name (Q-27). | Must | A | Spec |
| PTY-05 | Once 5 members are in the party, no more recruits or swaps are possible. | Must | A | Spec |
| PTY-06 | The player can reorder party members by dragging cards in the party bar. | Must | VS | Spec |
| PTY-07 | A character at 0 HP becomes Unconscious and can't act until revived. | Must | P | Spec |
| PTY-08 | Unconscious characters can be revived at a shrine for gold, or with revive scrolls or spells. Reviving one member at a floor's shrine costs 20% of that floor's earnable gold: all the gold that can be found there plus the sale value of all its loot. Until floors have a gold budget, it costs a flat 20 gold (Q-19). | Must | VS | Spec |
| PTY-09 | When every party member is unconscious at once, the game-over screen appears (Q-19). | Must | P | Spec |

### 3.4 Classes, attributes, progression (GDD §7, §13)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| CLS-01 | Five classes are available, each with the role, resource bar, HP per level, key stat and signature ability in GDD §7.2: Soldier, Doctor, Assassin, Occultist, Martial Artist. | Must | VS | Spec |
| CLS-02 | Code, data, UI and docs refer to classes only by the five class names in CLS-01. | Must | P | Spec |
| CLS-03 | Each class has a resource bar (Stamina, Faith, Mana or Ki) that recovers at a rate driven by the attribute listed in GDD §7.3. | Must | VS | Spec |
| CLS-04 | Each class has special moves and an ultimate move. The class's key stat sets how many special moves a character can have: its modifier, at least 1 and at most 6 (Q-69). INT sets how fast they're learned, and CHA sets the ultimate-move cooldown (Q-41). | Must | A | Spec |
| CLS-05 | Each class has one ultimate move (`class-abilities.md` §Ultimate moves). Ultimates cost no resource. They unlock at level 8 after training (faster with higher INT), rank up at levels 18 and 28, and their cooldown is cut by CHA (Q-65). | Must | A | Spec |
| CLS-06 | Firing an ultimate pauses the simulation for a 0.75 s beat while the user's portrait reacts, then the effect resolves. | Should | A | Prop. |
| ATR-01 | Each character has STR, DEX, CON, INT, WIS and CHA, each from 1 to 30, with the effects listed in GDD §7.3. | Must | VS | Spec |
| ATR-02 | Attribute modifiers come from a single shared formula (proposed `floor((score − 10) / 2)`, Q-25). | Must | P | Prop. |
| PRG-01 | Characters gain XP and level up to a cap of 30, using the curve 100 × level² (Q-31). | Must | VS | Spec |
| PRG-02 | A level-up raises HP, grants stat points and can unlock new abilities (Q-42). | Must | VS | Spec |
| PRG-03 | There are no skill trees. | Must | P | Spec |
| PRG-04 | The expected party level on arrival at floor N is about N (Q-17). | Should | B | Prop. |

### 3.5 Combat (GDD §8)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| CMB-01 | Combat happens in the first-person exploration view with no scene change. | Must | P | Spec |
| CMB-02 | Combat starts when a monster sees the party, a scripted boss encounter fires, a negotiation or parley fails, or the party bumps into or attacks a monster. | Must | P | Spec |
| CMB-03 | Monsters can engage the party from the front, sides or back, including all four at once. They can never attack from a diagonal tile. | Must | P | Spec |
| CMB-04 | The party must turn or strafe to face a monster before attacking it. This applies to melee, ranged attacks and spells; only area effects reach other directions (Q-38). | Must | P | Spec |
| CMB-05 | Characters can choose Attack, Cast, Use Item, Defend, Swap Row, Flee, Special Move and Ultimate Move. | Must | VS | Spec |
| CMB-06 | Hit rule: `d20 + attack bonus + status modifiers > target AC` (AC source in Q-43). | Must | P | Spec |
| CMB-07 | Melee damage is `weapon die + STR mod` and ranged damage is `weapon die + DEX mod` (die interpretation in Q-12), plus the rarity bonus. All hero damage (weapons, spells, Ki attacks, abilities, but not heals) is then multiplied by 1 + 2% per level above 1. | Must | P | Spec |
| CMB-08 | Critical chance is 5% plus status modifiers (crit multiplier in Q-37). | Must | P | Spec |
| CMB-09 | Flee chance is 5% + 5% × (the party's best CHA modifier − the strongest enemy's CHA modifier) + status effects, clamped to 0–100%. The strongest enemy is the highest tier, then the highest level (Q-24). | Must | VS | Spec |
| CMB-10 | An encounter has at most 10 enemies, none more than 1 level above the party. | Must | VS | Spec |
| CMB-11 | Armor reduces damage taken by its percentage. Shields reduce damage by their percentage only while the character is Defending. | Must | VS | Spec |
| CMB-12 | Weapon, armor and potion cooldown modifiers change action cooldowns as defined in Q-13. | Must | VS | Spec |
| CMB-13 | CHA affects how monsters react to an encounter: fight, flee, bargain or parley. | Should | A | Spec |
| CMB-14 | Combat music plays during combat, and boss music during boss fights. | Must | VS | Spec |
| CMB-15 | A monster's attack direction, relative to the party's facing, decides who it can hit. Ahead: the front row. Either side: anyone in either row. Behind: the back row. If the targeted row is empty or all down, the hit goes to the other row. Guarding takes hits aimed at the back row from any direction. A back-row member hit from a side or the rear takes 75% of the damage (Q-92). | Must | P | Spec |
| CMB-16 | When dual wielding, the off-hand hit adds no stat modifier. It still gets the die, rarity bonus and level bonus. | Must | VS | Prop. |
| CMB-17 | Floor bosses split their damage between basic hits, an area attack and a telegraphed **Crushing Blow** that carries most of the damage (Defend adds no cut of its own against it, Q-90; a Defending shield still blocks its % as in CMB-11). They summon helpers that arrive from a side or the rear (at most 2 alive). Numbers in `balance.md` §3 (Q-88). | Must | A | Prop. |
| CMB-18 | Ultimate cooldowns count down only during combat (Q-84). | Must | VS | Prop. |
| STS-01 | Every status effect in GDD §8.4 is implemented with its listed behavior, duration and cures: the 11 from the spec plus Blinded, Burning, Bleeding, Cursed, Knocked Back, Pulled, Warded, Barrier, Reflecting, Invulnerable and Wounded. Floor bosses apply Wounded with their attacks. The magnitude (X) comes from the effect's source. | Must | VS | Spec |
| STS-04 | Knocked Back and Pulled follow the forced-movement rules in GDD §8.4: cardinal directions only, stunned while moving, collision damage, tiles crossed are triggered, Grappled ends, the party moves as one, and the size and boss limits apply. | Must | VS | Prop. |
| STS-05 | Monsters can be immune to individual statuses through data tags. | Must | VS | Prop. |
| STS-06 | Every incoming hit goes through the damage resolution order in GDD §8.4 (Guarding → Invulnerable → Reflecting → Warded → Cursed → armor and shield → Shielded → Barrier → HP), implemented once and unit-tested. | Must | VS | Prop. |
| STS-02 | Active status effects appear as tags on the party card. | Must | VS | Spec |
| STS-03 | Guarding redirects attacks aimed at the back row to the guarding character. | Must | VS | Spec |

### 3.6 Survival (GDD §9)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| SRV-01 | Characters have hunger and fatigue that build up over unpaused game time: satiety drains 100 per hour, and fatigue rises 3 per minute plus a per-fight amount (`balance.md` §5, Q-26). | Must | VS | Spec |
| SRV-02 | Each floor provides enough food to keep the party slightly above starvation: 95 satiety per member per floor-hour, from monster drops (40%), placed food (40%) and grass (20%). Crafting can provide more (Q-44). | Must | B | Spec |
| SRV-07 | The hunger states (Fed, Hungry, Starving, Famished) and fatigue states (Rested, Tired, Exhausted, Collapsing) apply the penalties in `balance.md` §5. | Must | VS | Prop. |
| SRV-08 | Each rest costs every member a 20-satiety meal. A rest without enough food is short (half HP restored, fatigue only to 25). A Famished party can't rest. | Must | VS | Prop. |
| ITM-05 | The floor generator places loot against a per-floor budget: food as in SRV-02, 1 healing potion per member (from floor 16, 1 per 2 members, rounded up, except on boss floors, Q-87), 1 mana potion per Mana, Faith or Ki user, 6 equipment pieces with the rarity weights in `balance.md` §5, and a revive scroll on every odd floor (Q-71). Ammunition for about 90% of the shots each ranged user fires on the floor (Q-47). | Must | A | Prop. |
| SRV-03 | The party can rest only in safe rooms. Resting uses food or supplies, restores HP (scaled by CON), fully refills Mana, Faith and Ki, and clears fatigue. | Must | VS | Spec |
| SRV-06 | In combat, Mana, Faith and Ki regenerate at a flat 2 + 0.2 × key-stat mod per second. Out of combat they trickle back at 0.2% of the pool per second. HP never regenerates on its own. Stamina regenerates at all times. | Must | VS | Prop. |
| SRV-04 | Rest cures Poisoned. | Must | VS | Spec |
| SRV-05 | Food heals over time as listed in GDD §11.6. | Must | VS | Spec |

### 3.7 Dungeon and floors (GDD §10)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| DGN-01 | The game has 30 floors in 6 themed acts of 5. Each 5th floor is a boss floor. | Must | A | Spec |
| DGN-02 | Only the boss floors (5, 10, 15, 20, 25, 30) are 100 × 100 tiles. Every other floor is 60 × 60 tiles. | Must | A | Spec |
| DGN-03 | Floors are generated procedurally from a seed that is stored in the save, so the same seed always gives the same layout (Q-40). | Must | P | Spec |
| DGN-04 | The generator guarantees the floor can be finished: stairs or exit, key mechanism and quest objects are all reachable. | Must | P | Prop. |
| DGN-05 | Each floor has the theme, goal and key mechanism in GDD §10.2. | Must | A | Spec |
| DGN-06 | The stairs down from each boss floor (5, 10, 15, 20, 25) are locked until the boss is defeated. Floor 30's boss ends the escape. | Must | A | Spec |
| DGN-07 | The tile set, art, music and UI palette change after each boss, by act (Q-03). | Must | A | Spec |
| DGN-08 | Each floor has a fixed number of wandering monsters, separate from room guards. The number is set per floor in data and tuned through testing (Q-36). | Must | VS | Spec |
| DGN-09 | Each floor has at least one safe room *(proposed)*, and every safe room has a shrine, so each of floors 1–7 (before the Doctor's revives) has at least one guaranteed shrine (Q-19, Q-71). | Must | VS | Prop. |
| TIL-01 | All tile types in GDD §10.3 behave as listed: Floor, Wall, Door, Stairs, Elevator, Trap, Water, Lava, Teleport, Fog and Grass. | Must | A | Spec |
| TIL-02 | Walls can hide secret doors and proximity traps. | Must | VS | Spec |
| TIL-03 | Doors can be opened, locked, barred, bashed, and trapped (which sets the trap off). | Must | VS | Spec |
| TIL-04 | Traps can be found with a DEX-based check, disarmed, or set off. | Must | VS | Spec |
| TIL-05 | Fog partly blocks sight and can hide monsters. Objects on a fog tile appear only after searching it. | Must | A | Spec |
| TIL-06 | Walking through grass can turn up crafting items and grass food (GDD §11.6). | Must | A | Spec |

### 3.7a Monsters ([`bestiary.md`](bestiary.md))

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| MON-01 | Each act draws its monsters from that act's roster in `bestiary.md`. | Must | A | Spec |
| MON-02 | Each monster type has a data record with tier (role), stats that scale with floor level, abilities, AI behavior, sounds, loot table, status immunities, and a size class (for forced movement) (Q-45). | Must | VS | Prop. |
| MON-03 | Floors 5, 10, 15, 20, 25 and 30 each have the boss listed in `bestiary.md`. | Must | A | Prop. |
| MON-04 | A model taller than about 300 cm or longer than one tile appears only in 100 × 100 boss-floor arenas. | Must | A | Prop. |
| MON-05 | Child-looking enemy models are not used. | Must | P | Prop. |
| MON-06 | Every monster model clears the license gate (NFR-AST-01) before it is imported into Godot. | Must | P | Prop. |

### 3.8 Items, inventory, economy (GDD §11)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| INV-01 | The party shares 60 slots, separate from the characters' packs, that hold only equipment (weapons, armor, shields, rings, amulets, cloaks). Items there have no weight. Equipment moves between the shared slots and the characters only out of combat (Q-54). | Must | VS | Spec |
| INV-02 | Potions, food and ammunition stack to 30. Crafting items of the same type stack to 60. Other items don't stack. | Must | VS | Spec |
| INV-03 | Each character has 8 equipment slots: Head, Body, Main Hand, Off Hand, Ring ×2, Amulet, Cloak. | Must | VS | Spec |
| INV-08 | Equipping enforces the class gear limits. Soldier: all armor and weapons. Assassin: light and medium armor, all weapons. Occultist: no armor, daggers only. Martial Artist: light armor, unarmed (hand-wraps or knuckles) or short blades, and only she can equip unarmed gear. Doctor: all armor, daggers and short swords. Shields: Soldier and Doctor any, Assassin wood only, Occultist and Martial Artist none. | Must | VS | Spec |
| INV-07 | Each character can carry up to 25 items of their own, apart from their 8 equipment slots, with a weight limit of 240 per character. Worn equipment doesn't count toward it. A character over 240 is over-encumbered (MOV-11, Q-54). | Must | VS | Spec |
| INV-09 | Two rings of the same type don't stack: only the stronger one counts (Q-16). | Must | VS | Spec |
| INV-10 | Each ranged weapon uses one round of its ammunition type per shot, taken from the wielder's pack. Ammunition stacks to 30. With no matching ammunition, the weapon can't attack (Q-47). | Must | VS | Spec |
| INV-04 | Items are equipped, used and dropped by dragging between the inventory, party cards, the character sheet and the first-person view. | Must | VS | Spec |
| INV-05 | Items have rarity tiers (Q-06). Rarity is shown in the UI by an icon or shape as well as color. | Must | VS | Spec |
| INV-06 | Quest items weigh 0 and can't be sold or dropped while their quest is active. | Must | VS | Prop. |
| ITM-01 | All weapons, armor, shields, potions, food, quest items and rings in GDD §11 exist with their listed stats and drop only on their listed floors. | Must | B | Spec |
| ITM-02 | Loot drops give a small power boost on top of level-ups. | Must | B | Spec |
| ITM-03 | Item definitions are data-driven (see NFR-DAT-01). | Must | P | Prop. |
| ITM-06 | Modern weapons (clubs, heavy two-handers and firearms) drop alongside the medieval ones, as listed in GDD §11.2, and their ammunition types are in GDD §11.2b (Q-47). | Must | A | Spec |
| ITM-04 | The hand-wraps and knuckles in GDD §11.2a exist. Each adds its flat bonus, rarity bonus and one Ki Seal enchantment slot to the Martial Artist's unarmed hits. Ki Seals drop from elites and minibosses, at the act's slash tier. | Must | A | Spec |
| ECO-01 | Gold is the only currency. It is found in the dungeon and earned by selling items. | Must | VS | Spec |
| ECO-02 | A shop appears on the floor after each boss (6, 11, 16, 21, 26) and buys and sells equipment and supplies (Q-20). | Must | A | Spec |
| ECO-03 | CHA and faction standing affect shop prices. | Should | A | Spec |

### 3.9 Quests (GDD §12)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| QST-01 | The quest system supports main, main-choice, side, class and bounty quests, each with multi-step objectives, counters and rewards. | Must | VS | Spec |
| QST-02 | All 20 quests in GDD §12 can be completed (Q-18). | Must | B | Spec |
| QST-03 | Choice quests (The Drowned Bell, Two Keys One Door) record the choice and apply its effects: the ending branch, or which faction turns hostile. | Must | A | Spec |
| QST-04 | Class quests are offered only when the party has a member of that class. Consecrate the Shrines requires the Doctor. | Must | A | Spec |
| QST-05 | Chart the Floor tracks the share of tiles explored on each floor. | Should | A | Spec |
| QST-06 | Quests can change the map: draining water, opening tiles, rearranging the Shifting Corridor after each rest. | Must | A | Spec |
| QST-07 | Escort NPCs eat rations, slow the party and draw wandering monsters. | Should | A | Spec |
| QST-08 | Floor 1, the vertical slice, has *The Drowned Bell* (main, choice), *The Missing Patrol* (side) and *The Commander's Sword* (Soldier class quest), in the modern versions in GDD §12 (Q-18). | Must | VS | Spec |

### 3.10 UI and HUD (GDD §14)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| UI-01 | At the 1440 × 900 base resolution, the main screen follows the layout in GDD §14.1. | Must | P | Spec |
| UI-02 | The first-person view is 1052 × 642 at base resolution. | Must | P | Spec |
| UI-03 | A compass shows facing and the floor name. | Must | P | Spec |
| UI-04 | The message log shows the last 10 events and scrolls back through history. | Must | P | Spec |
| UI-05 | An on-screen movement pad has 6 buttons (turn left and right, forward, back, strafe left and right). | Must | P | Spec |
| UI-06 | The party bar shows 5 cards in two rows, one above the other: the front row on top and the back row below (Q-22). Each card shows an animated portrait, name, class, level, HP, resource bar and status tags. | Must | VS | Spec |
| UI-07 | When a character takes damage, their portrait grimaces and their card flashes red. | Must | VS | Spec |
| UI-08 | The minimap shows explored tiles, doors, stairs, the quest star and the party arrow. Clicking it opens the full map. | Must | P | Spec |
| UI-09 | The quest list shows the tracked quest expanded and the others collapsed. Clicking a quest tracks it or shows details. | Must | VS | Spec |
| UI-10 | The inventory panel shows the selected character's pack in a 5 × 3 grid over 2 pages (25 items), with stack counts, that character's weight against 240, and gold (Q-21). | Must | VS | Spec |
| UI-11 | Screens: title, character sheet, full map, shop, rest/camp, game over, plus pause/options, save/load and recruitment. | Must | A | Spec |
| UI-12 | Palette and fonts change with the floor theme. The Act I baseline is in GDD §14.2. | Should | A | Spec |
| UI-13 | Esc (gamepad Start) opens a menu with Resume, Options and Quit (no Quit on the Web); Esc closes the full map first if it's open. The game is paused while the menu is open. Options sets windowed or fullscreen mode and the window size from a list of common resolutions, applied at once and kept between sessions (NFR-RES-01). Requested by the user on 2026-11-30. | Must | P | Spec |
| UI-14 | Every combat action is a button the player can press (Q-49). Its cooldown shows as a bar that grows, and the action can be used again when the bar is full. Abilities with their own cooldowns (spells, special moves, ultimates) show their own bars. | Must | VS | Spec |
| UI-15 | I opens every character's inventory (all five packs and the shared equipment slots) and C opens the character sheets. Inventory and Character buttons are always on screen and work by touch on Android (Q-29, Q-54). | Must | VS | Spec |

### 3.11 Controls (GDD §15)

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| CTL-01 | Keyboard and gamepad bindings follow GDD §15. | Must | P | Spec |
| CTL-02 | Number keys 1–5 select party members, left to right. | Must | P | Spec |
| CTL-03 | Pause has its own binding: P on keyboard, Y on gamepad (Q-29). | Must | P | Prop. |
| CTL-04 | Every combat action can be reached from keyboard, gamepad and mouse or touch. On the keyboard, F1–F8 trigger the selected member's Attack, Cast, Use Item, Defend, Swap Row, Flee, Special Move and Ultimate Move. On a gamepad they use the triggers and shoulder-button combinations in GDD §15 (Q-29). | Must | VS | Prop. |
| CTL-05 | Android and mobile web have touch controls for movement, combat, inventory and menus (Q-29). | Must | A | Prop. |
| CTL-06 | All bindings can be rebound. | Must | B | Spec |

### 3.12 Save, audio, art

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| SAV-01 | The player can save anywhere, including during combat while the game is paused (Q-39). | Must | VS | Spec |
| SAV-02 | A save holds floor seeds, every change to each floor (Q-40), map exploration, party, inventory, quest state and choices. | Must | VS | Prop. |
| SAV-03 | Save files are versioned so older saves still load after an update. | Should | B | Prop. |
| AUD-01 | Each floor has 2–3 music tracks, general combat music, and boss music for each boss. | Must | A | Spec |
| AUD-02 | Sound effects cover footsteps, doors, drips, spells and hits. | Must | VS | Spec |
| ART-01 | Monsters are fully 3D, with models, textures and animations. Walls, ceilings and floors are 3D environments. | Must | A | Spec |
| ART-02 | Each floor uses 1–2 main wall sets split by area, with 3–4 variants and 15+ decorations. | Must | A | Spec |
| ART-03 | Portraits are animated 2D busts at 96 × 118, based on the class turnarounds in the art-direction folder. They show at full size on the character sheet and at 64 × 79 on the party cards (Q-22). | Must | VS | Spec |

## 4. Non-Functional Requirements

| ID | Requirement | Pri | MS | Source |
|---|---|---|---|---|
| NFR-PRF-01 | 60 fps at 1080p on the minimum-spec PC (spec TBD). | Must | B | Spec |
| NFR-PRF-02 | 30 fps at 4K on the recommended-spec PC. | Must | B | Spec |
| NFR-PRF-03 | Mid-range Android and Web hit performance targets set per platform (TBD at Alpha). | Must | B | Prop. |
| NFR-RES-01 | Base resolution 1440 × 900, with documented scaling rules for other aspect ratios (GDD §18). Fullscreen and windowed modes (UI-13). | Must | VS | Spec |
| NFR-ACC-01 | Keys can be rebound, text size can be adjusted, and resource bars are colorblind-safe (they differ in lightness and show numbers). | Must | B | Spec |
| NFR-ACC-02 | UI text meets 4.5:1 contrast at its default size. | Should | B | Prop. |
| NFR-DAT-01 | Classes, items, loot tables, floors, quests, status effects and balance constants live in data files that can be changed without code changes. | Must | P | Prop. |
| NFR-DET-01 | With a fixed seed and the same inputs, the simulation (procgen, combat rolls, AI) gives the same results, so bugs can be replayed and tested. | Must | P | Prop. |
| NFR-ARC-01 | The game simulation is separate from rendering and input, so it can be tested headless. | Must | P | Prop. |
| NFR-TST-01 | Automated tests cover combat formulas, the XP curve, inventory limits, status effects and generator completability. | Must | VS | Prop. |
| NFR-AST-01 | Every shipped asset is listed in an asset manifest with its source and license. Assets with unknown licenses don't ship (Q-33, Q-34). | Must | B | Prop. |
| NFR-BAL-01 | Balance constants live in `data/balance.json`, generated from `tools/balance_model.py` (`balance.md`). Gameplay code reads them and never hard-codes them. | Must | P | Prop. |
| NFR-BAL-02 | A headless simulation runs scripted party-vs-encounter fights for every floor under "careful", "typical" and "careless" play (Q-89), and reports fight length, damage taken, resource use, deaths and first-attempt boss wins against the targets in `balance.md` §4. `tools/boss_grid.gd` measures boss win rates over a grid of boss HP and damage settings. **Implemented 2026-11-29:** `src/sim/`, run by `tools/run_balance_sim.gd`, report in `reports/balance_sim.md`. A run can be split into seed ranges (on other machines or cores) and merged with `tools/merge_balance_sim.gd`. `tools/distributed_sim.ps1` splits a run across this machine and the Linux hosts in `tools/sim_hosts.json`. Linux and Windows agree to about 15 significant digits, so mixed-machine reports match single-machine runs in every count. | Must | VS | Prop. |
| NFR-LOC-01 | Player-facing text is externalized so it can be localized later. | Should | A | Prop. |

## 5. Open Questions and Conflicts

**Status:** **Open** means no decision yet. **Proposed** means a resolution is written into the docs and awaits sign-off. **Resolved** means decided. To resolve an item, record the decision here, update the GDD, and change any affected requirement.

| ID | Topic | Issue | Proposed resolution | Status |
|---|---|---|---|---|
| Q-01 | Engine | Which engine to build in. | Godot 4.7, GDScript, with the godot-ai MCP server | Resolved |
| Q-02 | Floor size | The spec gave conflicting floor sizes. | Only boss floors are 100 × 100. All others are 60 × 60 | Resolved |
| Q-03 | Act themes | The prose lists Act IV as office plus a cave with an elevator, Act V as prison, and Act VI as forest/park. The floor list makes Act VI cyberspace. | Follow the floor list (cyberspace). Keep the elevator for office floors. Consider forest/park for the post-escape world. **Decided 2026-11-29:** Act VI is cyberspace, and the spec text is corrected | Resolved |
| Q-04 | View distance | View distance is 5 tiles, but the first-person view shows a corridor 10 tiles deep. | **Decided 2026-11-30:** draw walls and corridors up to 10 tiles deep. Light, monsters and auto-map reveal stop at the light radius (default 5), and tiles beyond it fade into darkness (MOV-06) | Resolved |
| Q-05 | Class names | Some spec sections and the mockup used outdated class names. | Replaced everywhere (spec, docs, mockup) with the five current class names | Resolved |
| Q-06 | Rarity tiers | "Common, uncommon, rare, very rare, rare, legendary" lists "rare" twice. | Five tiers: Common, Uncommon, Rare, Very Rare, Legendary. Or replace the duplicate with "Epic". **Decided 2026-11-29:** five tiers, with the duplicate "rare" removed from the spec | Resolved |
| Q-07 | Equipment slots | 25 versus 8 slots per character. | 8 equipment slots. 25 is the number of items one character can carry (INV-07). See Q-54 | Resolved |
| Q-08 | Select keys | Keys 1–4 for 5 party members. | Keys 1–5 | Resolved |
| Q-09 | Vertical slice | The VS lists "4 classes", but 5 exist. The party starts with only 1 member. | The VS includes all 5 classes through a debug or test party. **Decided 2026-11-30:** as proposed | Resolved |
| Q-10 | Playtime | 24 h total versus 30 floors × 1 h each. With 90-minute boss floors (Q-58) the simulation measures about 33 h. | Target 24–30 h. Revisit after Alpha pacing tests | Open |
| Q-11 | Action economy | "1 action + 1 move (entire party)" against real-time cooldowns. Statuses last "turns" with no turn length given. | Each character has an action cooldown, and the party has one move cooldown. 1 turn = 2.0 s of game time, and the base action cooldown is also 2.0 s. Ability cooldowns run on their own timers, but using an ability still starts the action cooldown (`balance.md` §1) **Approved 2026-11-29** | Resolved |
| Q-12 | Weapon die | The damage formula uses a "weapon die", but items list a single damage number. | Damage N means roll 1dN, plus a rarity bonus of +0/+1/+2/+3/+5. The Martial Artist's unarmed die is 1d(6 + ⌊0.6 × level⌋) (`balance.md` §2) **Approved 2026-11-29** | Resolved |
| Q-13 | Cooldown units | The signed "Cooldown" column on weapons, armor and potions has no unit or base. | Base 2.0 s. 1 point = 2.5% of the base, summed points clamped to ±50% (1.0–3.0 s), Hasted/Slowed applied after, 0.5 s minimum (`balance.md` §1) **Approved 2026-11-29** | Resolved |
| Q-14 | Armor balance | Orme's, Tiefling's and Desert Hero's armor beat later light armor. Templar's (−42%) drops from floor 1. Reduction reaches −81%. | Balance pass before Beta. **Decided 2026-11-29:** the unarmored Occultist taking 1.4–2.3× more per hit (monster damage is tuned against armored heroes) is accepted as intended, and keeping her in the back row is the counterplay | Open |
| Q-15 | Spec typos | Dex Ring 9 "De", Dex Ring 10 "+10%0", shields from floor 11 on missing "%", "bocks". | Corrected in the GDD to +90% and +100% DEX, with percentage values for the shields | Resolved |
| Q-16 | Ring stacking | Two ring slots allow +200% HP or Mana. | **Decided 2026-11-30:** two rings of the same type don't stack, so only the stronger one counts (INV-09) | Resolved |
| Q-17 | Difficulty curve | "floor N = level 1N" is unfinished. | Expected party level ≈ floor number **Approved 2026-11-29** | Resolved |
| Q-18 | Quests | Most quests have no floor. The Drowned Bell appears twice. Many quests use fantasy framing (chapel, ghosts, shrines, granary). | The duplicates were merged in the GDD. Assign floors and decide on modern framing. **Slice decided 2026-11-30:** the vertical slice is **floor 1**, with one main quest (*The Drowned Bell*), one side quest (*The Missing Patrol*) and the Soldier's class quest (*The Commander's Sword*), each in a modern version. The modern versions in GDD §12 were approved the same day (QST-08). Floors and modern versions for the other quests are still open | Open (slice decided) |
| Q-19 | Death | The shrine revive cost "X gold" is undefined. No game-over condition is stated. | **Decided 2026-11-30:** game over when all 5 are unconscious (PTY-09). Reviving a member at a floor's shrine costs 20% of the floor's earnable gold: all the gold that can be found there plus the sale value of all its loot (PTY-08). That needs a gold budget and item sale prices per floor, which aren't designed yet, so until then a revive costs a flat 20 gold (a placeholder value in data). How often shrines appear is Q-71 | Resolved |
| Q-20 | Hub and ending | "Town or hub: Yes" versus "shops found the level after a boss fight". The pitch's "world that moved on" and "Tyrant Island" have no content. | Shops on floors 6, 11, 16, 21 and 26, with no town. Treat the post-escape world as epilogue or DLC (TBD) | Open |
| Q-21 | Inventory UI | The panel shows 15 slots, but there are 60. | 4 pages of 15 with page arrows. The mockup now shows "Weight 38 / 240" and "1 / 4". **Needs a new plan since Q-54 (2026-11-30):** the 60 shared slots now hold only equipment, each character has a 25-item pack with its own 240 limit, and I opens every inventory (UI-15). **Decided 2026-11-30:** the right-column panel shows the selected character's pack: 2 pages of 15 slots (25 items), that character's weight against 240, and the party's gold (UI-10) | Resolved |
| Q-22 | Party rows | The spec says the party bar has "two rows" but doesn't say how the 5 members split between them, or whether the bar is drawn as two rows. | The mockup now uses one line of 5 cards with a FRONT or BACK badge on each (default 3 front, 2 back). The player sets each member's row. **Decided 2026-11-30:** the party bar has **two rows, one above the other**: front-row members on the top row, back-row members on the bottom row. The cards become 198 × 97 so both rows fit in the 210 px bar, with the portrait shown at 64 × 79; the full 96 × 118 bust is on the character sheet. The first-person view stays 1052 × 642 (UI-06, ART-03) | Resolved |
| Q-23 | Shield floors | Each shield lists one floor instead of a range. | Earliest floor through 29 | Proposed |
| Q-24 | Flee formula | "5% + opposing charisma modifier" doesn't say whose CHA counts, or how modifiers convert to percent. | Party's best CHA mod minus the strongest enemy's CHA mod, each point worth 5%. **Decided 2026-11-30:** as proposed. The strongest enemy is the highest tier, then the highest level, and the chance is clamped to 0–100% (CMB-09) | Resolved |
| Q-25 | Attribute modifier | No modifier formula is given for scores of 1–30. | `floor((score − 10) / 2)` **Approved 2026-11-29** | Resolved |
| Q-26 | Hunger and fatigue | No rates, thresholds or penalties. Food is described only as healing. | Define satiety and fatigue meters, rates tied to 1 h per floor, and food restoring satiety by weight. **Designed 2026-11-29 and tuned in the simulation** (`balance.md` §5): satiety drains 100 per hour, Hungry/Starving/Famished below 50/25/0, fatigue rises 3 per minute plus per fight, Tired/Exhausted/Collapsing at 50/75/100, 20-satiety rest meals, food at 95% of burn, plus loot budgets. Careful play rests every 5–6 fights and is Hungry 13–19% of the time, never Starving. **Approved 2026-11-30** (SRV-01, SRV-02, SRV-07, SRV-08, ITM-05). The mana-potion rule (Q-48) and boss-floor pacing (Q-58) were approved the same day | Resolved |
| Q-27 | Recruitment | Which floors have recruits, which class the starting character is, and whether duplicate classes are allowed. | **Decided 2026-11-29:** one recruit on each of floors 1–4 (PTY-04). The player still picks each class. The simulation assumes one of each class (Soldier to start, then Doctor, Assassin, Occultist, Martial Artist). **Duplicates decided 2026-11-30:** the player can pick a class the party already has, but the new member must have different looks and a different name (PTY-04) | Resolved |
| Q-28 | Rating | "ESRB / PEGI rating" has no value. | ESRB T / PEGI 12 | Proposed |
| Q-29 | Controls | No bindings for pause, combat actions, inventory or character sheet. No touch scheme. | **Pause decided 2026-11-30:** P on keyboard, Y on gamepad (CTL-03). **Also decided 2026-11-30:** F1–F8 trigger the selected member's combat actions in CMB-05 order (CTL-04), and each action is also an on-screen button (UI-14). I opens every character's inventory, C the character sheets, and R toggles running (MOV-11). Inventory and Character buttons are always on screen for touch (UI-15). **Gamepad decided 2026-11-30** (usual Xbox 360 layout, GDD §15): RT Attack, LT Defend, RB + X Cast, RB + Y Use Item, RB + A Special Move, RB + B Swap Row, LB + B Flee, LB + RB Ultimate Move, X inventory, R3 character sheets, L3 run. Still open: touch buttons for pause and the menu | Open (touch pause and menu only) |
| Q-30 | DLC | DLC content isn't defined. | Define after Beta | Open |
| Q-31 | XP curve | Whether 100 × level² is a cumulative threshold or the XP per level. | XP from level L to L+1 = 100 × L². Monster XP is split among the party. About 18 fights give 80% of a level per floor (`balance.md` §3) **Approved 2026-11-29** | Resolved |
| Q-32 | Floor 30 loot | Every "Level found" range ends at 29. | The floor-30 boss has fixed, authored loot | Proposed |
| Q-33 | Asset licensing | "Everything in drives I and F" may include licenses that don't allow redistribution, especially on Web. | Build an asset manifest and check every license before Beta | Open |
| Q-34 | Item names | Many armor and weapon names match monster models in the Fab packs (14 Orcs: Orc Warrior/Veteran/Skirmisher/Bruiser/Raider, Gnur, Dardan, Costalmed, Ursag. Animals Warrior: Bear/Crocodile/Elephant Warrior. Fantasy Enemies: Executioner, Demon), so these are probably those models' gear. "Broddi" and "Bedvar" have no match. | Confirm the pack licenses cover reusing these names, or rename. See Q-50 | Open |
| Q-35 | Speed potions | The Legendary Speed Potion drops from floor 24, unlike other Legendary potions (28). Duration is undefined. | Floors 28–29. Duration TBD | Open |
| Q-36 | Wandering monsters | The fixed number per floor isn't given. | Set per floor in data, tuned in Alpha. **Decided 2026-11-30:** a number per floor in data, tuned through testing (DGN-08) | Resolved |
| Q-37 | Critical damage | No crit multiplier is given. | ×2 damage. A natural 20 is the 5% crit and always hits (`balance.md` §2) **Approved 2026-11-29** | Resolved |
| Q-38 | Targeting | Whether ranged attacks and spells can target directions other than the faced one. | **Decided 2026-11-30:** all attacks, ranged attacks and spells included, target the faced direction. Area effects (around the party, or party-wide) are the exceptions (CMB-04) | Resolved |
| Q-39 | Save anywhere | Whether saving is allowed during combat, and whether saves sync between platforms. | Allowed while paused, including in combat. Cross-platform sync is out of scope for Release. **Decided 2026-11-30:** saving is allowed during combat while paused (SAV-01). Sync stays out of scope as proposed | Resolved |
| Q-40 | Floor persistence | What changes on a revisited floor: dead monsters, opened doors, dropped items, respawns. | Store each floor's changes on top of its seed. Wandering monsters don't respawn (TBD). **Decided 2026-11-30:** everything stays changed on a floor the party comes back to. Dead monsters, wandering ones included, stay dead (MOV-09, SAV-02) | Resolved |
| Q-41 | Abilities | `class-abilities.md` now drafts all five kits and their ultimates: four kits mapped from claude-ue5, and the Doctor as an original design. | Approved by the project lead on 2026-11-29 | Resolved |
| Q-42 | Level-up amounts | Stat points and abilities gained per level aren't defined. | HP = (class HP + CON mod) × (level + 1). Key stat +1 every 2 levels, plus one free point. Pools 100 + 15 per level, Stamina 100 + 2 per level. Ability ranks and unlocks as in `class-abilities.md` (`balance.md` §3) **Approved 2026-11-29** | Resolved |
| Q-43 | Armor class | The hit formula uses AC, but armor gives only damage reduction. | Hero AC = 10 + DEX mod + proficiency. Monster AC per floor gives a 65% hit chance on level. Armor stays % reduction (`balance.md` §2) **Approved 2026-11-29** | Resolved |
| Q-44 | Crafting | Referenced in exploration, hunger and stacking rules, but not designed. | Write a crafting design before Alpha | **Open, blocking A** |
| Q-45 | Monster stats and AI | `bestiary.md` now has the roster, act assignments and boss picks, but no stats, abilities, AI or loot tables. | Base stats per floor and tier, and boss HP and damage, are now in `balance.md` §3 (approved 2026-11-29). Floor-boss abilities are decided (Q-88, CMB-17). Still needed: abilities for other monsters, AI behaviour and loot tables per monster. **Act I approved 2026-11-30** (`bestiary.md`, "Act I: abilities, AI and loot"). The Act I abilities and AI are in the balance simulation since 2026-11-30; their effect on floors 3–5 was tuned under Q-92 (resolved 2026-12-01). Acts II–VI are still needed | **Open, blocking A** (Act I resolved) |
| Q-46 | Running | "Over-encumbered: no running", but no run action exists. | Over-encumbered doubles step duration and disables Flee. **Decided 2026-11-30:** R toggles running, which halves the step duration (0.125 s). Over-encumbered doubles it (0.5 s), and disables running and Flee. The party is over-encumbered when any member is over their 240 weight limit (MOV-11) | Resolved |
| Q-47 | Modern equipment | The pitch promises modern equipment, but the item list is all medieval. No ammunition items. | Add modern weapons and gear plus ammunition, or rework the pitch. **Decided 2026-11-30:** modern weapons are added **alongside** the medieval ones (ITM-06). Ranged weapons use up ammunition items, which stack to 30. When a weapon's ammunition runs out, it stops working (INV-10). The weapon list (GDD §11.2) and ammunition rules (§11.2b) were approved the same day | Resolved |
| Q-48 | Potion resources | What mana potions restore for Faith, Ki and Stamina users. | A mana potion restores whichever of Mana, Faith or Ki the drinker uses. Stamina isn't covered, since it regenerates at all times. The simulation uses this rule. **Approved 2026-11-30** (ITM-05) | Resolved |
| Q-49 | Combat HUD | Combat is real-time with pause, but neither the spec nor the mockup has an action bar, cooldown indicators, a pause indicator or targeting feedback. | Design the combat HUD (for example action buttons on the selected card with cooldown sweeps, and a PAUSED banner) before VS. **Decided 2026-11-30:** every action is a button the player presses. Its cooldown is a bar that grows, and the action can be used again when the bar is full (UI-14). Where the buttons sit is settled when the HUD is built. The PAUSED banner already exists | Resolved |
| Q-50 | Armor spelling and drop floors | "Gnu'rs Armor" and "Costalmne's Armor" don't match the source models' names (Gnur, Costalmed). The orc and beast-warrior armor drops from floors 1–29, but those monsters appear only in the prison act (21–25). | Fix the spellings. Decide whether armor should drop where its source monster lives | Open |
| Q-51 | Cyberspace look | No monster model looks digital. Act VI relies on demons and futuristic soldiers. | Build a "glitch" material variant, like the source's infernal, venom and frost recolours | Open |
| Q-52 | Mimic | *The Mimic Hunt* needs a mimic chest, but the libraries don't have one. | Model it with Blender MCP, or find a pack that has one | Open |
| Q-53 | Animations | Many monster models (the fish-men and the UE4-mannequin rigs) have no attack clips of their own. | Retarget shared clips in Godot (one humanoid skeleton profile) | Open |
| Q-54 | Carry capacity | Each character carries 25 items, the party shares 60 slots, and the weight limit is 240. Is the 60-slot pool separate from the five 25-item packs (185 slots in all), or does one include the other? Is the 240 weight limit per party or per character? | One option: personal packs only, with the shared 60 slots as a camp or shop stash. **Decided 2026-11-30:** the 60 shared slots are separate from the five 25-item packs. They hold only equipment, have no weight, and equipment moves between them and the characters only out of combat (INV-01). The 240 weight limit is per character (INV-07). I opens every inventory (UI-15). Worn equipment doesn't count toward the 240 | Resolved |
| Q-55 | Scripting language | C# Web export in Godot 4.7 is unverified (it wasn't supported in earlier 4.x releases). | GDScript only | Resolved |
| Q-56 | Asset conversion | The monster packs are Unreal (Fab) and Unity assets. Godot needs glTF/FBX with skeletons and clips. | Build an export pipeline (UE/Unity → Blender → glTF), reusing claude-ue5's scripts | Open |
| Q-57 | Renderer per platform | Godot's Web export runs on the Compatibility renderer, Android usually on Mobile, and PC can use Forward+. The look and performance will differ between them. | **Decided 2026-11-30:** the Compatibility renderer (OpenGL 3.3 / WebGL 2) on every platform, so PC, Web and Android look the same. Set in `project.godot` (PRD-07). Test a sample floor on each platform early | Resolved |
| Q-58 | Boss-floor pacing | A 100 × 100 boss floor has about 2.8× the area of a 60 × 60 floor, but the target is still "1 hour per floor". | Make boss floors sparser (a large arena plus a few wings), or budget them at about 2 h each. **Proposed with the survival design:** boss floors take about 90 minutes, with 1.5× the fights and food. The simulation measured 83–92 minutes (114 on floor 5, from boss retries). **Approved 2026-11-30:** boss floors take about 90 minutes, with 1.5× the fights and food (PRD-05, SRV-02). This puts the campaign at about 32–33 h, which feeds into Q-10 | Resolved |
| Q-59 | Gore vs. rating | Several roster models are gory (trailing guts, a body in a gut sack, tumours), which may push the rating past ESRB T / PEGI 12. Cartoon-zombie packs also clash with the dark-fantasy tone. | Review the roster against the rating target, and limit cartoon packs to the office act (satire) or drop them | Open |
| Q-60 | Source number conversion | claude-ue5 numbers are in metres, seconds and raw damage, with growth by dungeon tier, Mana pools of about 100 and late tomes costing 150–300. | Source damage × K, where K = this floor's average weapon hit ÷ 25, including the level bonus (0.32 → 1.68). Source Mana, Faith and Ki costs are kept, because the pool curve tracks the source's. Percentages, counts, cooldowns and durations are kept (`balance.md` §2) **Approved 2026-11-29** | Resolved |
| Q-61 | Missing status effects | The mapped abilities need Blinded, Burning, Bleeding, Cursed (takes more damage, hits weaker), forced movement (push or pull), hit-absorbing layers, Reflect and Immune. None of these is in GDD §8.4. | Blinded, Burning, Bleeding, Cursed, Knocked Back and Pulled are designed in GDD §8.4. Absorb layers, Reflect and Immune move to Q-72. Approved 2026-11-29 | Resolved |
| Q-62 | Solo movement moves | The source's dashes, rolls, teleports and wall runs move one hero, but this party moves as one unit. | Lunge (party step plus strike), Evade (the next attack misses), Misty Step (party teleport). Wall Run and Flash Steps are dropped. Approved with the kits, 2026-11-29 | Resolved |
| Q-63 | Summons | Raise Dead and Summon Abyssal Knight create allies, but the party is fixed at 5 on a grid with 4 attackable sides. | Summons hold a side tile as an extra blocker and don't count toward the party. Or cut both spells | Open |
| Q-64 | Assassin special moves | The source hero has no secondary abilities, so the Assassin has no special moves. | Designed in `class-abilities.md`: Envenom, Smoke Bomb, Mark for Death, Hamstring, Shadowstep, Tripwire. *The Rival Thief*'s choice sets the reward: catch = better Stealth, team up = better Tripwire. Approved 2026-11-29 | Resolved |
| Q-65 | Ultimate moves | The spec gives every class an ultimate, but the source has none. | Designed in `class-abilities.md` §Ultimate moves: Hold the Line, Execution, Cataclysm, Eye of the Storm, Miracle. They unlock at level 8 plus INT-scaled training, rank up at 18 and 28, cost no resource, and have a 200–300 s cooldown cut by CHA (130–195 s since Q-90). Approved 2026-11-29 | Resolved |
| Q-66 | Class gear limits | The source limits armor and weapons per hero, and the spec has no limits. | Soldier: all. Assassin: light armor, short blades and ranged. Martial Artist: light armor, unarmed and short blades. Occultist: none or light armor, short blades and 1h swords. Doctor: light or medium armor, short blades and ranged. **Revised by the project lead, 2026-11-29:** Soldier: all armor and weapons. Assassin: up to medium armor, all weapons. Occultist: no armor, daggers only. Doctor: all armor, daggers and short swords. Martial Artist unchanged | Resolved |
| Q-67 | Support spells vs. Doctor | Dispel Hex, Rune of Warding, Spectral Bulwark, Null Sanctum and Undying Pact are party support that overlaps the healer role. | Moved to the Doctor (Cleanse, Sanctuary, Bulwark of Faith, Second Wind, Sanctum). On floors 7, 16, 21, 24 and 27, the found book is a Doctor text instead of an Occultist tome. Approved with the kits, 2026-11-29 | Resolved |
| Q-68 | Late tomes | One tome per floor means the floor-29 and floor-30 tomes (Starfall, Singularity) come with almost nothing left to use them on, and Apocalypse (floor 28) is too late to be an ultimate. | Partly fixed: the Apocalypse tome now raises the Occultist's ultimate (Cataclysm) to rank III. Starfall (29) and Singularity (30) still arrive too late: front-load them, or make them upgrades as well | Open |
| Q-69 | STR and special moves | The spec says STR sets how many special moves a character can have, for every class. A WIS Doctor or INT Occultist with low STR would get few special moves. | Use each class's key stat for this instead of STR. For ultimates, the key stat sets power and STR adds a small bonus (+2% per modifier point) for every class. **Special moves decided 2026-11-30:** a character can have as many special moves as their key stat's modifier, at least 1 and at most 6 (CLS-04). The ultimate scaling is still proposed | Open (special moves resolved) |
| Q-70 | Lantern of Faith vs. *The Dying Torch* | The Doctor's light spell makes *The Dying Torch* (cross a pitch-black level before the torches run out) trivial. | Disable spell light on that level (a "darkness that eats magic light"), or count Lantern casts as torches | Open |
| Q-71 | Revive timing | The Doctor's revive (Defibrillate) comes from the F10 boss. Before that, the only revives are shrines and scrolls, and how often shrines appear is still undefined (Q-19). | Partly fixed: the Doctor's ultimate (Miracle) revives from level 8. Still needed: guarantee a revive shrine on floors 1–7. **Decided 2026-11-30:** every safe room has a shrine, and each of floors 1–7 has at least one guaranteed shrine (DGN-09). A revive scroll drops on every odd floor: 1, 3 … 29 (ITM-05) | Resolved |
| Q-72 | Absorb, Reflect, Immune | Approved abilities use hit-absorbing layers (Ash Ward, Bone Armor, Ablation Shield, Crystal Slash), reflection (Mirror of Retribution, Pulse Slash) and full immunity (Sanctum), but none of these is a defined status yet. | Designed in GDD §8.4: **Warded** (absorbs N hits), **Barrier** (absorbs a damage pool, used by Bulwark of Faith), **Reflecting** (an X% chance to turn back hits of a covered kind) and **Invulnerable** (no damage, no new negative statuses, 10 s lockout afterwards). A fixed damage resolution order is also defined **Approved 2026-11-29** | Resolved |
| Q-73 | Shields per class | The new gear limits cover armor and weapons, but not shields (an Off Hand item). | Soldier and Doctor: any shield. Assassin: wood shields only. Occultist and Martial Artist: none. Approved 2026-11-29 | Resolved |
| Q-74 | Doctor out-heals regular fights | With the approved Cure (up to 45% + WIS, 10 Faith, 3 s cooldown), the Doctor can undo 100% of a regular fight's damage (30% of party HP) from the moment she joins (`balance.md`). Regular fights would then cost only time, Faith and hunger, never HP. | Options: (a) accept that, and put the danger in elites, bosses, traps and ambushes; (b) raise regular-fight damage to about 50% of party HP before healing; (c) make Cure cost a share of the pool (for example 6%) instead of a flat 10, which changes the approved kit; (d) a longer Cure cooldown. **Analysis (`balance.md`):** a 9–12 s Cure brings Cure alone below 100%, but with Regenerate, Triage and Mass Cure she still heals 110–300% of a regular fight's damage, so a cooldown change alone doesn't fix it. Recommended: Cure 3 s → 6 s plus regular-fight damage 30% → about 45%, checked in the simulation. **Decided 2026-11-29:** Cure 6 s, regular-fight damage 45%. Cure alone now covers 65–100%. The rest of the problem (free resource regeneration, boss healing) moves to Q-77 and Q-81 | Resolved |
| Q-75 | Flat damage curve | The spec's weapon dice cap at d24 by floor 26, so the average hit grows only about 3.3× from floor 1 to 30, while hero HP grows about 15×. Monster HP therefore barely grows, and the power curve has to come from party size, abilities, ultimates and speed. | **Decided 2026-11-29:** +2% to all hero damage per level above 1 (×1.58 at level 30). Average hit now grows 4.8× and tier-3 HP from 100 to 471. Plate Knight's Sword moved from floor 11 to 14, which removes the +41% damage jump on floor 13 | Resolved |
| Q-76 | Slow two-handed swords | Once cooldowns count, Dark Knight's Sword (d23, +4) and Ursag's Horn Blade (d24, +5) never beat a d21 or d20 blade on damage per second. The extra die step is worth less than the 10–12.5% slower cooldown. | **Decided 2026-11-29:** both cut to +3. Dark Knight's Sword is now the best pick from floor 23, and Ursag's Horn Blade from floor 28 | Resolved |
| Q-77 | Free resource regeneration | Faith, Mana and Ki regenerate 2–2.5% of the pool per second in and out of combat, so they refill from empty in 40–50 s. A Doctor spends 134–224 Faith per regular fight and regains it in 21–36 s of walking. Healing is nearly free, and rests and food (the spec's resource loop) aren't needed between fights. | Regenerate only in combat, with a trickle out of combat (for example 0.2% per second) and a full refill only from resting. This changes the approved kits' regeneration passives. **Decided 2026-11-29:** adopted as proposed (SRV-06). The in-combat rate itself is now Q-82 | Resolved |
| Q-78 | Rows vs. attack direction | Monsters can attack from the sides and back, but the spec doesn't say which row a rear or side attack hits. The Occultist (no armor) dies to two late tier-4 hits, so this decides how dangerous flanking is. | **Decided 2026-11-29:** rows are relative to the party's facing. Front attacks hit the front row, side attacks can hit **both rows**, and rear attacks hit the back row (CMB-15). Since 2026-12-01 the back row takes 75% of the damage from side and rear hits (Q-92) | Resolved |
| Q-79 | Martial Artist gear | Unarmed attacks get no rarity bonus and there's no unarmed loot, so the Martial Artist deals 81–100% of the Soldier's damage per second despite being a damage class. | **Decided 2026-11-29:** 6 hand-wraps and 6 knuckles (GDD §11.2a), each with rarity and a Ki Seal enchantment slot. She now deals 103–122% of the Soldier's damage per second from floor 5 (ITM-04) | Resolved |
| Q-80 | Twin daggers | The full stat modifier applies to both of the Assassin's hits, so twin short blades deal 125–154% of the Soldier's damage per second before any abilities. | **Decided 2026-11-29:** the off-hand hit gets no stat modifier, giving 78–112% of the Soldier (CMB-16) | Resolved |
| Q-81 | Boss healing | The Doctor's full kit can heal 159–344% of a boss fight's damage (2× party HP), assuming no overhealing and every action spent healing. Bosses can't currently threaten a party with a Doctor. | **Decided 2026-11-29:** boss attacks apply **Wounded** (healing received −50%, 6 s, can't be cleansed). Estimated coverage is now about 80–225%. The simulation decides whether boss damage also needs to rise | Resolved |
| Q-82 | In-combat regeneration | With free regeneration between fights gone (Q-77), the kits' in-combat rates are the problem: a Doctor healing flat out regains nearly everything she spends (2% of pool per second). She runs dry after about 110 fights on floor 9 and 8 on floor 15, and never from floor 20 on, because her costs are fixed while her pool grows 5×. | A flat in-combat rate of **2 + 0.2 × key-stat mod per second** instead of a percentage gives 2.4–5 fights of all-out use before empty, steady across the game. Apply the same to Mana and Ki, checked in the simulation. This changes the approved kits. **Decided 2026-11-29:** flat 2 + 0.2 × key-stat mod per second for Mana, Faith and Ki (SRV-06) | Resolved |
| Q-83 | Early floors too hard | Simulation, careful play: about 7 wipes on floor 1 (the Soldier alone, then with a mostly-healing Doctor) and 6.7 on floor 5, counting failed replays. A member falls in 28–77% of elite fights on floors 4–8. **The floor-5 boss was never beaten** in either play style, because the boss formula assumes a full party's on-level damage. | **Decided 2026-11-30:** a per-floor monster HP multiplier calibrated by the simulation (×0.45–0.85 on floors 1–5, Q-85) and per-boss tuning (Q-88). Result: regular fights on floors 1–4 take 30–31 s at 37–43% of party HP, careful play beats the floor-5 boss about 80% of the time at the first attempt, and careful wipes fell to about 11 per campaign. Elite fights on floors 4–5 still down a member in 47–71% of fights | Resolved |
| Q-84 | Ultimates trivialise elites | From floor 9, elite fights last 4–17 s (target 45–60 s), shorter than regular fights. Ultimate cooldowns tick while exploring, so all five are ready for every elite. | **Decided 2026-11-30:** ultimate cooldowns tick only during combat (CMB-18). Elite fights now last 28–58 s (28–39 s from floor 9 since Q-90 shortened ultimate cooldowns, Q-91) | Resolved |
| Q-85 | Late damage outgrows monster HP | Regular fights shrink from 26 s (floor 10) to 12 s (floor 30), and damage taken from 35% to 13% (targets: 30 s, 40–50%). Multi-target late spells and Ki bursts beat the model's flat 1.5× ability uplift. Boss fights on floors 10–15 run 5–6 minutes. | **Decided 2026-11-30:** a per-floor monster HP multiplier (`MONSTER_HP_SCALE`, ×0.45 to ×1.84), calibrated until careful regular fights take about 30 s. Result: 28–33 s on every floor, and careful boss fights take 170–210 s. Late damage taken is still under target (Q-91) | Resolved |
| Q-86 | Careless play too punishing | Targets (Q-89): a member falls in 20–30% of regular fights, and careless play wins 10–25% of bosses at the first attempt. After the 2026-11-30 changes a member falls in 44–73% of regular fights, careless play wipes about 180 times per campaign (counting failed replays), and it wins 0–2% of bosses at the first attempt, even though careful and typical play now meet their boss targets (Q-90). | Careless play never heals and never drinks potions, so it can't survive a boss built for parties that do. Either make the careless model heal a little (for example potions below 10% HP), or lower its boss target to 0–10%. For regular fights: re-check after Q-91. **Decided 2026-12-01:** all three: the careless model heals in emergencies (the Doctor's thresholds at 20% of careful's, Cure below about 12% HP; potions below 10% HP), rests below 30% HP (was 25%) and, so it doesn't starve now that it rests less, snacks when Hungry (`SIM_POLICIES` careless); its boss target is 0–10% (`BOSS_WIN_TARGETS`); the falls target stays 20–30%. **Result (80 seeds):** a member falls in 23% of careless regular fights (16–28% on most floors, 35% and 45% on floors 4–5), careless play wipes about 50 times per campaign (was 165), it is never Starving, and it wins 0–1% of bosses at the first attempt except floor 30's (13%). Careful and typical play don't change. **Resolved 2026-12-01** (the project lead's choice): closed with these values. Floors 4–5 (35–45%) and the floor 30 boss (13%, 19% in the boss grid) are accepted as close enough. The re-check after Q-91 moves to Q-91 | Resolved |
| Q-87 | Potion surplus late | Potion use falls from about 8 per floor (floors 3–8) to under 1 after floor 21, while 5 healing and 3 mana potions drop per floor. | **Decided 2026-11-30:** from floor 16, regular floors drop 1 healing potion per 2 members, rounded up. Boss floors keep the full supply (ITM-05). Result: careful play drinks 2–4 per regular floor from floor 16, against 6 dropped | Resolved |
| Q-88 | Boss abilities and tuning | Bosses were pure damage races, so no setting could separate careful from careless play. | **Decided 2026-11-30:** bosses split their damage 30% basic hits, 10% area attack and 60% telegraphed Crushing Blow, which Defend doesn't reduce (changed from 40/30/30 with a 75% Defend cut, Q-90). They summon 2 tier-1 helpers from a side or the rear (at most 2 alive) (CMB-17). Each boss has its own HP and damage tuning (`BOSS_HP_MULT` ×0.29–0.44, `BOSS_DMG_MULT` ×1.13–4.51), set with `tools/boss_grid.gd` so careful play wins 75–80% at the first attempt in about 3 minutes. Measured over 80 seeds: 71–85%, in 170–210 s. A floor's estimate moves by about ±10–15 points between runs | Resolved |
| Q-89 | Simulated play styles | Two styles (careful and careless) couldn't express "most players win about half their boss fights". | **Decided 2026-11-30:** three styles (careful, typical, careless, `balance.md` §4) with first-attempt boss targets of 75–80%, 40–60% (20–40% from floor 15, Q-90) and 10–25% (careless lowered to 0–10% on 2026-12-01, Q-86) | Resolved |
| Q-90 | Typical and careless play lose most bosses | **Tried 2026-11-30 (project lead's choices):** (1) the typical model turns to face summoned helpers, which changed nothing on its own; (2) burst-heavy bosses (30/10/60, Crushing Blow not reduced by Defend); (3) typical play heals earlier (Doctor thresholds at 80% of careful's instead of 60%, potions below 20% HP instead of 15%); (4) late healing capped (Cure at most 30% of max HP, Triage at most 25%, `HEAL_CAPS`), which didn't narrow the gap on its own; (5) the typical target from floor 15 lowered to 20–40%; (6) typical play gets more careful from floor 15 (saves ultimates, keeps reserves); (7) careful habits are worth less: Sanctuary lasts 5 s (was 10 s), and ultimate cooldowns are 65% of what they were (`ULT_COOLDOWNS`). Boss damage was re-tuned after each step. **Result over 80 seeds:** careful play wins 71–85% at the first attempt, and typical play wins 52% / 40% on floors 5 / 10 and 23–43% on floors 15–30: every floor within 5 points of its target, about the noise between runs (typical's 43% on floor 15 is 3 points over). Careless play wins 0–2%; that part moves to Q-86 (`balance.md`, finding 6). | **Decided 2026-11-30:** all seven changes above | Resolved |
| Q-91 | Late fights hit softly | From floor 13, careful regular fights deal 31–37% of party HP (target 40–50%). From floor 9, elite fights take 28–39 s (target 45–60 s), shorter since Q-90 cut the ultimate cooldowns. The Occultist spends 60–75% of her Mana per regular fight (target 40–60%). | Raise regular-fight damage on later floors (a per-floor damage multiplier like `MONSTER_HP_SCALE`), and give elites more HP from floor 9. After the change, re-check careless falls in regular fights (target 20–30%; Q-86) | Open |
| Q-92 | Act I abilities make floors 3–5 too hard | With the approved Act I abilities and AI in the simulation (2026-11-30, 80 seeds), careful regular fights on floors 3, 4 and 5 deal 53%, 65% and 77% of party HP (target 40–50%), a member falls in 26%, 60% and 77% of them (target under 5%), and elite fights down a member 67–99% of the time. Careful wipes per campaign rose from about 11 to 40, mostly on floors 4–5. Typical play is the same. Floors 6–30 didn't change. **Cause** (floors 1–5, careful play, 24 seeds, one ability group off at a time): with every Act I monster using the generic 70/20/10 attack directions and random targets, members fall in 13% / 31% of regular fights on floors 4 / 5 (60% / 76% with everything on). Hunters picking random targets alone gives 26% / 50%. Turning off bleeding or the timed attacks changes little. Hunters and ambushers attack from the sides and rear, which reach the back row, and hunters go for the member with the least HP, usually the unarmoured Occultist, who joins on floor 3 | Options: (a) the careful and typical party models turn to face monsters hitting the back row from a side or the rear, as players would (like turning to face a boss's helpers); (b) hunters go for the lowest-HP member only part of the time; (c) fewer Act I monsters with hunter or ambusher AI, or ambushers attack from a side or the rear only at the start of a fight; (d) recalibrate the floor 1–5 monster HP (`MONSTER_HP_SCALE`, as in Q-83) with the abilities on. **(a) tried 2026-11-30** (the project lead's choice; `face_flankers` in `SIM_POLICIES`): it doesn't help. On floors 1–5 careful play is the same (members fall in 25%, 62% and 77% of regular fights on floors 3–5), and on floors 6–30 it's worse: careful falls in regular fights rose from 2–9% to 10–19%, and typical play's boss wins on floors 15–30 went from 20–49% to 16–39%. Turning to a flanker puts the monsters that were ahead on a side, where they can hit both rows, and the party holds that facing until the flanker's side is clear. **Then decided 2026-11-30:** (a) taken back out; (b) hunters go for the weakest member only half the time (`HUNTER_FOCUS_CHANCE` 0.5, the 50% is a placeholder); (d) floors 1–5 recalibrated to about 30 s careful regular fights with the abilities on (`MONSTER_HP_SCALE` ×0.47, 0.41, 0.52, 0.62, 0.62, was ×0.51, 0.45, 0.64, 0.77, 0.85; the floor-5 boss's `BOSS_HP_MULT` 0.44 → 0.60 keeps its HP). **Result (80 seeds):** careful regular fights on floors 1–5 take 28–31 s and deal 42–52% of party HP, on target, and careful wipes fell from 40 to 22 per campaign (11 before the Act I abilities). Still off target: a member falls in 14%, 41% and 59% of careful regular fights on floors 3–5 (were 2%, 10% and 20% before the abilities; target under 5%), and the floor-5 boss is now too easy (careful 94% at the first attempt, target 75–80%; typical 78%, target 40–60%). Floors 6–30 are unchanged. **Then decided 2026-12-01:** (c) ambushers flank only for their first attack, then come round to the party's front (`AMBUSHER_THEN_FRONT`), and hunters come from the front 60% of the time, a side 30%, the rear 10% (`SIM_AI_DIRECTIONS`; the split is a placeholder); floors 3–5 recalibrated to 30 s again (`MONSTER_HP_SCALE` ×0.59, 0.69, 0.69); the floor-5 boss retuned with `tools/boss_grid.gd` (`BOSS_HP_MULT` 0.58, 1820 HP, was 1691). **Result (80 seeds, with the PR #11 review fixes):** the floor-5 boss is on target (careful 79% at the first attempt, typical 49%), careful regular fights on floors 1–5 take 30–31 s and deal 43–51% of party HP, and careful wipes fell from 22 to 17 per campaign. Still off target: a member falls in 9%, 27% and 47% of careful regular fights on floors 3–5 (target under 5%), and elite fights there down a member 42–85% of the time. **Then decided 2026-12-01:** the falls target stays. Three more levers, all values *proposed*: hunters go for the weakest member 25% of the time (`HUNTER_FOCUS_CHANCE`, was 50%); on floors 3–5, hunter and ambusher types are drawn half as often (`FLANKER_TYPE_WEIGHT`, simulation only); a back-row member hit from a side or the rear takes 75% of the damage (`BACK_ROW_FLANK_TAKEN`, CMB-15, every floor). All six bosses were then retuned with `tools/boss_grid.gd` (`BOSS_HP_MULT`, `BOSS_DMG_MULT`; `balance.md` finding 9). **Result (80 seeds):** a member falls in 2%, 13% and 21% of careful regular fights on floors 3–5, and elite fights there down a member 33–75% of the time. Careful first-attempt boss wins are 71–85% and typical 25–49%; floor 10's typical rate (30%) is under its 40–60% target. Careful wipes fell from 17 to 13 per campaign. Floor 3 is on target; floors 4–5 are still off. **Cause on floors 4–5** (40-seed probe): no monster type stood out; members who fell had entered the fight at 36–38% HP on average, because the simulated careful party never healed between fights. **Then decided 2026-12-01:** careful play's Doctor Cures anyone below 70% HP between fights while keeping a quarter of her Faith (`SIM_POLICIES` "heal_out", *proposed*); floor 4–5 monster damage ×0.9 (`MONSTER_DMG_SCALE`); the floor-5 boss's HP and the floor-15 boss's damage retuned with `tools/boss_grid.gd`. **Result (80 seeds):** a member falls in 1%, 2% and 4% of careful regular fights on floors 3–5, **on target**. Floor 4–5 regular fights deal 36% and 38% of party HP, a little under the 40–50% target. Careful first-attempt boss wins are 73–81%, typical 23–43% (floor 10's 25% is under its 40–60% target). Careful wipes fell from 13 to 9 per campaign. Typical play, which doesn't heal between fights, still loses a member in 5%, 9% and 16% of regular fights on floors 3–5. **Closed 2026-12-01** by the project lead with these values: hunters go for the weakest member 25% of the time and attack from the front 60%, a side 30%, the rear 10%; ambushers flank only for their first attack; the simulation draws hunter and ambusher types at half weight on floors 3–5; a back-row member hit from a side or the rear takes 75% of the damage (CMB-15); the careful Doctor Cures anyone below 70% HP between fights, keeping 25% of her Faith; floor 4–5 monster damage ×0.9, with the floor 1–5 HP and boss multipliers as tuned. Known leftovers: floor 4–5 regular fights deal 36–38% of party HP (target 40–50%), typical play loses a member in 9% and 16% of regular fights on floors 4–5, and careful play loses one in 8% on floor 1 | Resolved |

## 6. Milestone Exit Criteria

| Milestone | Exit criteria |
|---|---|
| Prototype | One generated floor, grid movement, minimap, one fight against one monster type with pause working. MOV-01..06, MOV-08, TIM-01..05, CMB-01..04, CMB-06..08, UI-01..05, UI-08 and CTL-01..03 pass. The godot-ai MCP server can run the prototype. Q-57 resolved. |
| Vertical slice | One complete floor with quests, inventory, rest, save and all classes in the test party. Every requirement marked VS passes. Q-41 resolved. |
| Alpha | All 30 floors playable start to finish. Every requirement marked A passes. Q-44 and Q-45 resolved. |
| Beta | Content complete and balanced. Every requirement marked B passes. All `Q-xx` items resolved. |
| Release | Every requirement marked R passes, plus platform certification for each store. |

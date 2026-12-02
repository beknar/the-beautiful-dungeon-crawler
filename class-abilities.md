# Class Abilities

Abilities for all five classes. Four are mapped from [beknar/claude-ue5](https://github.com/beknar/claude-ue5) `docs/classes.md` (which was read from that game's data on 2026-11-10). claude-ue5 has no healer, so **the Doctor is an original design** ([below](#doctor-original-design)). It takes over the five party-support spells that the Occultist mapping had (Q-67).

| | |
|---|---|
| Status | **Approved 2026-11-29**: all five kits and the ultimates (Q-41, Q-65), including the movement rework (Q-62), class gear limits (Q-66) and the support spells moved to the Doctor (Q-67). Gear and shield limits were set by the project lead, and the Assassin's special moves and the new status effects were approved, all on 2026-11-29 (Q-61, Q-64, Q-66, Q-73). Warded, Barrier, Reflecting and Invulnerable (Q-72) and the number conversion and base numbers in `balance.md` (Q-60) are approved too. The number of special moves comes from the key stat (Q-69, decided 2026-11-30). Still open: summons (Q-63), late tomes (Q-68), and whether STR adds to ultimates (the rest of Q-69). See [`requirements.md`](requirements.md) |
| Rules context | [`game-design-doc.md`](game-design-doc.md) §7 (classes), §8 (combat and status effects) |

## Source → class map

| This game | Role · resource · key stat · signature | claude-ue5 source | Why |
|---|---|---|---|
| **Soldier** | Tank · Stamina · STR · Strike | Warrior | Fights with whatever weapon is found, blocks with shields, uses crowd-control moves |
| **Assassin** | DPS · Stamina · DEX · Backstab | Rogue (claude-ue5's stealth hero) | Stealth that boosts the next blow, daggers and crossbow, a dodge |
| **Occultist** | Caster · Mana · INT · Mana Strike | Mage + Warlock | The Mage's 30 tome spells and mana tricks, plus the Warlock's curse and shield moves |
| **Martial Artist** | DPS · Ki · WIS · Ki-Strike | Martial Artist | One-to-one: fists, chi attacks and parry |
| **Doctor** | Healer · Faith · WIS · Cure | Original, plus 5 support spells taken from the Mage's tome table | No healer exists in the source |
| *(not used)* | | Summoner | The party is fixed at 5, so there is no summoner class. Its summons aren't mapped (Q-63) |

## Converting the source to this game

claude-ue5 is a free-moving action RPG measured in metres, seconds and raw damage. This game is a grid crawler with d20 rolls. The rules below *(proposed, Q-60)* convert source numbers to this game.

| Source | Here |
|---|---|
| Distance in metres | 1 tile = 5 ft = 1.52 m. Melee reach of 1.5–1.8 m means the **tile directly ahead** (front row only). A range past 5 tiles is capped by view distance and light |
| Area radius | Under 1.5 m: the target tile only. 1.5–3.4 m: the target and its 4 neighbors. 3.5–4.9 m: a 3 × 3 area. 5 m or more: a 5 × 5 area |
| "Within 2 m of her" | Monsters on any of the party's 4 adjacent sides |
| Cooldowns (s) | Kept as they are. Combat is already real-time cooldowns |
| Mana and energy costs | Paid from the class resource: Mana (Occultist), Ki (Martial Artist), Stamina (Soldier, Assassin) |
| Base damage | **Source damage × K**, where K = this floor's average weapon hit ÷ 25 (0.32 on floor 1 up to 1.68 on floor 30, including the +2% per level damage bonus). The table is in [`balance.md`](balance.md) §2 (Q-60) |
| Growth by "tier opened" | Replaced by this game's levels and attributes. Spells and Ki attacks scale with INT or WIS, weapon moves with STR or DEX |
| Secondary-ability ranks 1–6 (Angel Tokens) | Special-move ranks 1–6. *Proposed:* a rank is earned at levels 1, 6, 12, 18, 24 and 30. Ranks aren't a skill tree, so PRG-03 still holds. **How many** of the class's 6 special moves a character can have is set by the key stat: its modifier, at least 1 and at most 6 (a 16 gives 3, a 22 or more gives all 6; Q-69, CLS-04) |
| Boss rewards ("one per tier boss") | Rewards from this game's 6 bosses (floors 5, 10, 15, 20, 25, 30). A character recruited later gets the rewards of bosses the party has already beaten |
| Status effects | Every effect uses a GDD §8.4 status. Stun, slow, poison, prone, grapple and haste are the spec's. Blinded, Burning, Bleeding, Cursed, Knocked Back and Pulled were added (Q-61). Warded, Barrier, Reflecting and Invulnerable cover absorb, reflect and immune (Q-72) |
| Movement moves (teleport, dash, wall run, roll) | The party moves as one unit, so one character can't dash off alone. Each move is rewritten below or flagged (Q-62) |

Don't copy the source's dodge-roll timing. claude-ue5 notes that its roll "dodges nothing until the very end" on most maps.

---

## Soldier (from the Warrior)

**Passives:** +30% melee damage. **Gear:** all armor, all weapons, any shield.

### Basic attacks

| Ability | What it does here | Source numbers |
|---|---|---|
| **Strike** (signature) | Attacks the monster ahead with the main-hand weapon. The source swings three times in a row; here those are three animation variants of one Strike | Dagger 11 (14.3 with +30%), reach 1.5 m |
| Found weapons | Can use every weapon type in GDD §11.2, including two-handed swords and bows or crossbows (the +30% applies to melee only) | The weapon's own damage |
| **Defend with shield** | The Defend action. The shield blocks its listed % **+30%**, and the Soldier can't Strike while defending | Shield block: +30%. The source also slows walking and wears the shield 5× faster |

### Special moves (source "secondary abilities", ranks 1–6)

| Move | What it does here | Source rank 1 → 6 | Cooldown | Stamina *(proposed)* |
|---|---|---|---|---|
| **Shield Bash** | Stuns every monster on the tile ahead and the tile beyond. Needs a shield | Stun 5 → 10 s, 3.5 m, 60° cone | 14 s | 25 |
| **Grapple** | The monster ahead is **Grappled**: it can't move but still attacks | Hold 5 → 10 s | 12 s | 20 |
| **Trip** | The monster ahead is knocked **Prone**: no moving, no attacking | Prone 5 → 10 s | 12 s | 20 |
| **Blinding Strike** | Strikes the monster ahead, then **Blinds** it at 100%: all its attacks miss | Blind 5 → 10 s | 12 s | 25 |
| **Sweeping Push** | Pushes the monsters on **all 4 sides** back 1 tile (2 tiles at rank 4+). Walls stop them. They're stunned while moving | Push 20 → 25 m, 4 m around | 16 s | 35 |
| **Pulling Attack** | Pulls one visible monster in the faced line onto the tile ahead, stunned while it moves | 40 → 45 m | 12 s | 25 |

### Weapon slashes (boss rewards, Soldier only)

A slash goes on a weapon. Its bonus damage and effect apply on every hit. Each boss offers the 4 slashes of its tier, and the Soldier takes one. *The Echo Door*'s "weapon-enhancing item" can be any slash from a tier the party has reached.

| Boss | Slashes offered (bonus per hit, effect) |
|---|---|
| F5 | **Ember** (6 fire, burn +50% over 3 s) · **Frost** (5, Slowed 25% for 2 s) · **Venom** (4, Poisoned 12 over 4 s) · **Gale** (5, the party's move cooldown −10% for 4 s) |
| F10 | **Blood** (9, 30% of the damage heals the Soldier) · **Wave** (9, knocks the target back 2 tiles) · **Verdant** (8, regenerate 1.5 HP/s for 5 s) · **Petal** (8, 15% of attacks on the Soldier miss for 3 s) |
| F15 | **Crystal** (14, absorbs the next hit taken, once every 6 s) · **Storm** (15, chains to 2 more monsters at half damage) · **Ink** (13, Blinded 40% for 3 s) · **Tide** (14, hits the target and both side tiles, Slowed 20%) |
| F20 | **Inferno** (24, also hits the target's 4 neighbors, burn +40%) · **Shadow** (22, ignores armor, target takes +25% for 5 s) · **Neon** (20, Soldier attack cooldown −20% for 5 s) · **Pulse** (20, reflects 25% of hits taken for 4 s) |
| F25 | **Magma** (36, burning 3 × 3 area, 10/s for 4 s) · **Void** (34, pulls nearby monsters next to the target, Slowed 25%) · **Overload** (38, Stun 1 s, once per monster every 8 s) · **Prismatic** (32, a random burn, slow, poison or drain each hit) |
| F30 | None (it's the final boss) |

**Ultimate:** **Hold the Line** ([Ultimate moves](#ultimate-moves)).

**Class quest:** *The Commander's Sword* (floor 1, The Commander miniboss, `bestiary.md`) gives the Commander's dress sabre, a magic sword that can also take a slash.

---

## Assassin (from claude-ue5's stealth hero)

**Passives:** +30% ranged damage. **Gear:** light and medium armor (no heavy), all weapons, and wood shields only. Her signature twin-dagger attack needs a short blade in each hand, so carrying a shield means attacking with one weapon.

| Ability | What it does here | Source numbers |
|---|---|---|
| **Daggers** | Attacks with two short blades. Each attack gets a second off-hand hit, which adds no stat modifier (Q-80) | 13, reach 1.5 m |
| **Crossbow** | Ranged attack along the faced line. Bolts stick in walls (can be picked up again, *proposed*). Usable from the back row | 26 (33.8 with +30%), 26 m |
| **Stealth** | The Assassin becomes **Hidden** for 8 s: monsters and traps don't notice her. Costs 40 of 100 Stamina. Stamina doesn't recover while Hidden. Her first attack out of Stealth ends it | 8 s, 40 of 100 energy, regains 1.5/s |
| **Backstab** (signature) | The first attack out of Stealth does **+75%** damage and uses Hidden's crit bonus | +75% |
| **Evade** (from Uncanny Dodge) | The next attack aimed at the Assassin within 0.5 s misses (Q-62) | Roll 4.2 m, 0.25 s apart |

### Boss rewards (stronger copies of her attacks)

| Boss | Ability | Copy of | Power vs. the original | Extra |
|---|---|---|---|---|
| F5 | **Barbed Bolt** | Crossbow | ×1.45 | none |
| F10 | **Incendiary Bolt** | Crossbow | ×1.7 | Half damage to the target's 4 neighbors |
| F15 | **Shadow Fangs** | Daggers | ×2.0 | none |
| F20 | **Storm Bolt** | Crossbow | ×2.3 | Half damage in a 3 × 3 area |
| F25 | **Death's Kiss** | Daggers | ×2.8 | none |

**Ultimate:** **Execution** ([Ultimate moves](#ultimate-moves)).

### Special moves (ranks 1–6, original, Q-64)

The source hero had no secondary abilities, so these are original designs. Each costs **Stamina** from the same 100-point bar as Stealth.

| Move | What it does | Rank 1 → 6 | CD (s) | Stamina |
|---|---|---|---|---|
| **Envenom** | Coats her blades. Her next attacks each apply **Poisoned** | 3 → 8 attacks, poison 3 → 8 HP per turn for 3 turns | 15 | 15 |
| **Smoke Bomb** | Fills the party's tile with smoke. Every adjacent monster is **Blinded** at 50%, and the party's Flee chance is +25% while the smoke lasts. She can enter Stealth inside the smoke even while monsters are adjacent | 3 → 8 s | 20 | 25 |
| **Mark for Death** | Marks one monster in the faced line (fog and Hidden don't protect it). It's **Cursed** and stays visible on the map until the mark ends | Curse +15% → +40%, 8 s | 18 | 20 |
| **Hamstring** | Strikes the monster ahead. It's **Slowed** by 30% and starts **Bleeding**. From rank 4 it takes 2 Bleeding stacks | Slow 3 → 8 s | 12 | 20 |
| **Shadowstep** | Strikes a monster on **any adjacent side** (left, right or behind) without the party turning. If she's Hidden, it counts as her Backstab (+75%). Otherwise it gets +25% → +50% | Bonus +25% → +50% | 10 | 20 |
| **Tripwire** | Sets a trap on the tile ahead or behind the party. The next monster to enter it is knocked **Prone** and starts **Bleeding**. A trap lasts until triggered or for 60 s | Prone 2 → 5 s, at most 1 → 3 traps set | 15 | 15 |

**Why these six.** The kit covers a damage-over-time opener (Envenom, Hamstring), a way out of trouble (Smoke Bomb), focused damage on one target (Mark for Death), an answer to flankers that works because the party can't turn mid-fight (Shadowstep), and control of corridors against wandering monsters (Tripwire).

**Class quest:** in *The Rival Thief*, the choice sets the reward:
- **Catch the rival:** Stealth lasts 12 s instead of 8 and costs 30 Stamina instead of 40.
- **Team up:** Tripwire starts at rank 3 and can have one more trap set.

---

## Occultist (from the Mage and Warlock)

**Passives:** in combat, regains **2 + 0.2 × INT mod Mana per second**. Out of combat it only trickles back (0.2% of the pool per second), and resting refills it (Q-77, Q-82). **Gear:** no armor and no shield (cloak, rings and amulet are still allowed). Weapons: daggers only (the Short Blade type). Mana Blade works with a dagger.

| Ability | What it does here | Source numbers |
|---|---|---|
| **Fire** | A seeking fire bolt, with half damage to the target's 4 neighbors. Usable from the back row | 25 damage, 8 Mana, 14 m |
| **Dark Fire** | A bolt of black flame that burns for 60% more over 4 s. 30% of the burn heals the Occultist | 38 damage, 14 Mana |
| **Tome spells** | One tome per floor (table below). INT sets how fast a found tome is learned | Source tome spell numbers |
| **Scrolls** | Cast any spell once, at no Mana cost | none |

### Special moves (ranks 1–6)

| Move | Source | What it does here | Rank 1 → 6 | Cooldown |
|---|---|---|---|---|
| **Mana Strike** (signature) | Mage: Mana Swarm | Spends Mana on seeking lights at the monster ahead. Each light does 0.34× Fire's damage | 1 light per 20 → 10 Mana | 15 → 6 s |
| Mana Recharge Shield | Mage | Hits on the Occultist restore Mana instead of costing HP | 5 → 30 s | 15 → 6 s |
| Ablation Shield | Mage | Layers that each soak one hit and reflect its full damage back | 1 → 6 layers | 15 → 6 s |
| Mana Shield | Warlock | Mana takes damage instead of HP, point for point | 5 → 30 s | 15 → 6 s |
| Curse Shield | Warlock | Adjacent monsters are **Cursed**: they take +25% damage and deal −15% | 5 → 30 s | 15 → 6 s |
| Blinding Shield | Warlock | Adjacent monsters are **Blinded** at 100% | 5 → 30 s | 15 → 6 s |
| Bleeding Shield | Warlock | Adjacent monsters gain a **Bleeding** stack (6/s, scaled by INT) | 5 → 30 s | 15 → 6 s |
| Mana Blade | Warlock | Toggle, front row only. Each melee hit costs 6 Mana and does ×2.0 → ×4.0 of 6 extra damage | ×2.0 → ×4.0 | none |
| Misty Transfer | Warlock | Teleports the monster ahead to a free tile out of sight (3–8 tiles away by rank). It's stunned for 0.6 s | 40 → 90 m | 15 → 6 s |
| Misty Step | Mage | Teleports **the whole party** 2–6 tiles to the visible tile farthest from enemies. It's a party escape (Q-62) | 10 → 35 m | 15 → 6 s |
| Spell Boost ×2 | Mage | Passive. Two chosen spells do ×1.2 → ×1.7 damage | ×1.2 → ×1.7 | none |

### Tome spells by floor

The source has one tome spell per dungeon tier (1–30), and this game has 30 floors. *Proposed:* the tome for floor N is the source's tier-N spell. *The Scattered Spellbook*'s 4–6 pages teach tomes from floors the party has already passed, so a missed tome can be recovered. On floors 7, 16, 21, 24 and 27 the book found is a **medical text for the Doctor** instead, so the Occultist has no tome there (Q-67).

| Floor | Spell | Type | Mana | CD (s) | Dmg | What it does |
|---|---|---|---|---|---|---|
| 1 | Frost Shard | Offense | 14 | 0 | 31 | Ice bolt, Slowed 40% for 2 s |
| 2 | Ash Ward | Protection | 15 | 10 | – | Absorbs 3 hits for 8 s |
| 3 | Shadow Lash | Offense | 18 | 2 | 46 | Hits the tile ahead and both side tiles, knockback |
| 4 | Bone Spear | Offense | 20 | 0 | 50 | Pierces every monster in the faced line |
| 5 | Iron Skin | Protection | 22 | 15 | – | Takes 40% less damage for 12 s |
| 6 | Life Drain | Offense | 24 | 3 | 19 | Channeled for 3 s, heals 60% of damage dealt |
| 7 | ~~Dispel Hex~~ | | | | | → Doctor's **Cleanse** |
| 8 | Blood Nova | Offense | 28 | 8 | 64 | Costs 15% of HP, hits a 5 × 5 area |
| 9 | Chain Lightning | Offense | 30 | 0 | 68 | Jumps between up to 4 monsters |
| 10 | Bone Armor | Protection | 35 | 20 | – | 5 orbiting bones, each absorbs a hit, lasts 15 s |
| 11 | Plague Cloud | Offense | 38 | 6 | 13.5/s | Poison cloud in a 3 × 3 area for 6 s |
| 12 | Shadow Veil | Protection | 40 | 25 | – | Hidden, with 75% evasion for 4 s |
| 13 | Curse of Frailty | Curse | 42 | 10 | – | 5 × 5 area: +35% damage taken, weaker hits, 8 s |
| 14 | Fireball | Offense | 45 | 4 | 91 | Explodes in a 3 × 3 area |
| 15 | Raise Dead | Summon | 55 | 20 | – | Raises 3 fallen enemies as minions for 30 s (Q-63) |
| 16 | ~~Rune of Warding~~ | | | | | → Doctor's **Sanctuary** |
| 17 | Soul Rend | Offense | 65 | 6 | 121 | Ignores armor |
| 18 | Mirror of Retribution | Protection | 70 | 35 | – | Reflects bolts and spells for 5 s |
| 19 | Corpse Explosion | Offense | 75 | 3 | 134 | Detonates up to 4 corpses, each in a 3 × 3 area |
| 20 | Blizzard | Offense | 80 | 12 | 17.6/s | 5 × 5 area for 8 s, Slowed 50% |
| 21 | ~~Spectral Bulwark~~ | | | | | → Doctor's **Bulwark of Faith** |
| 22 | Hellfire Pillar | Offense | 110 | 15 | 179 | Leaves a burning 3 × 3 area for 6 s |
| 23 | Void Rift | Offense | 120 | 20 | 47.5/s | Pulls monsters in a 5 × 5 area together, 4 s |
| 24 | ~~Undying Pact~~ | | | | | → Doctor's **Second Wind** |
| 25 | Summon Abyssal Knight | Summon | 160 | 90 | – | A permanent champion (Q-63) |
| 26 | Meteor Storm | Offense | 200 | 45 | 98 | 12 meteors over a 5 × 5 area for 5 s |
| 27 | ~~Null Sanctum~~ | | | | | → Doctor's **Sanctum** |
| 28 | Apocalypse | Ultimate | none | Cataclysm's | 380 | Not a new spell: the tome raises the Occultist's ultimate, **Cataclysm**, straight to rank III (Apocalypse) |
| 29 | Starfall | Offense | 240 | 45 | 147 | A stronger Meteor Storm |
| 30 | Singularity | Offense | 144 | 20 | 76/s | A stronger Void Rift |

The source's Mana pool is 100. Late tomes cost 150–300 Mana, so Mana growth has to reach that range by floor 20 or later (Q-60). The tomes on floors 29 and 30 arrive with almost no game left to use them (Q-68).

**Ultimate:** **Cataclysm** ([Ultimate moves](#ultimate-moves)). Its full strength (rank III) is Apocalypse.

---

## Martial Artist (from the Martial Artist)

**Passives:** +30% damage with short blades. In combat, regains **2 + 0.2 × WIS mod Ki per second**. Out of combat it only trickles back (0.2% of the pool per second), and resting refills it (Q-77, Q-82). **Gear:** light armor, no shield. Weapons: unarmed, with **hand-wraps or knuckles** in the Main Hand (GDD §11.2a), or short blades.

| Ability | What it does here | Source numbers |
|---|---|---|
| **Fists and feet** | Unarmed melee attack on the monster ahead: 1d(6 + ⌊0.6 × level⌋), plus the worn hand-wraps' or knuckles' flat bonus, rarity bonus and Ki Seal enchantment. Dexterity rings add damage | 44 damage, reach 1.6 m |
| **Ki-Strike** (signature) | The family of Ki attacks below. Each hits the monster ahead and does half damage in its burst area. It fails if nothing is adjacent. **Ki strikes are melee** (Q-93): front row only, Reflecting can turn them back, and "melee taken" cuts such as Hard Shell apply. Their damage still comes from Ki, not STR. Eye of the Storm stays a spell | Damage = 23 × (Ki ÷ 7)^0.75 |
| **Lunge** (from Dash) | The party steps 1 tile forward and the Martial Artist strikes in the same move. It uses the party's move (Q-62) | 5 m dash, 0.8 s apart |
| **Evade** (from Dodge) | Same as the Assassin's Evade | 4.2 m roll |
| Found knives and daggers | Short blades with +30% damage | The weapon's own |

### Ki attacks (unlocked by bosses)

| Unlocked | Ki attack | Ki | Power | Burst |
|---|---|---|---|---|
| Start | **Straight Punch** (the basic Ki-Strike) | 7 | 23 | Target |
| Start | **Side Kick** | 17 | 45 | Target |
| F5 boss | Smashing Strike · Roundhouse Kick | 27 · 37 | 63 · 80 | Target + 4 neighbors |
| F10 boss | Chain Punch · Rear Kick | 47 · 57 | 96 · 111 | Target + 4 neighbors |
| F15 boss | Piercing Palm · Axe Kick | 67 · 68 | 125 · 127 | Target + 4 neighbors |
| F20 boss | Meteor Fist · Spinning Kick | 78 · 88 | 140 · 154 | 3 × 3 |

### Mastered techniques (*The Manual of Techniques*)

The source awards these five stronger copies for later bosses. *Proposed:* this game awards one per tournament won in *The Manual of Techniques*.

| Technique | Copy of | Ki | Power |
|---|---|---|---|
| Crashing Wave | Chain Punch | 47 | 192 (×2.0) |
| Thunder Step | Axe Kick | 68 | 279 (×2.2) |
| Dragon Palm | Piercing Palm | 67 | 313 (×2.5) |
| Comet Fist | Meteor Fist | 78 | 364 (×2.6) |
| Heaven's Gale | Spinning Kick | 88 | 447 (×2.9) |

### Special moves (ranks 1–6)

| Move | What it does here | Rank 1 → 6 | Cooldown |
|---|---|---|---|
| **Parry** | Deflects every attack from the faced direction, and each attacker is stunned for 1.5 s | 5 → 30 s | 15 → 6 s |
| **Iron Skin** | Takes 10% → 60% less damage for 8 s (at most 90% when stacked). Not the same as the floor-5 tome spell of the same name | 10% → 60% | 20 s |
| **Water Walk** | The party ignores water's slow for the next 2 → 12 water tiles | 10 → 60 m | 10 s |
| ~~Wall Run~~, ~~Flash Steps~~ | **Dropped.** They're solo movement moves that the party grid can't use (Q-62) | none | none |

**Ultimate:** **Eye of the Storm** ([Ultimate moves](#ultimate-moves)).

---

## Doctor (original design)

A field medic who runs on Faith: part trauma surgeon, part chaplain. The Doctor keeps the party standing, brings members back from unconscious, cleans off poison and curses, and is the only class that can **banish** undead. Default row: **back**.

All five party members stand on the same tile, so the Doctor's heals have no range limit. A heal targets the party member whose card is selected, or the Doctor if none is (needs the combat HUD, Q-49). Heals are a **% of the target's max HP + WIS modifier**, the same scale as potions and food, so they need no dice.

**Passives**
- **Triage Instinct:** heals on a member below 25% HP are 25% stronger.
- In combat, Faith regenerates at **2 + 0.2 × WIS mod per second**. Out of combat it only trickles back (0.2% of the pool per second), and resting refills it (Q-77, Q-82). The base pool is 100 and grows like the Occultist's Mana (Q-60).
- **Gear:** all armor and any shield. Weapons: daggers (Short Blade) and short swords only.

### Basic attacks

| Ability | What it does |
|---|---|
| **Scalpel** | A dagger or short-sword attack on the monster ahead (front row only) |

The Doctor has no ranged weapon. From the back row her attacks are **Sedative Dart**, **Banish** and **Purifying Light**.

### Rites (Faith-cost abilities, scaled by WIS)

| Rite | How it's learned | Faith | CD (s) | Effect |
|---|---|---|---|---|
| **Cure** (signature) | Start | 10 | 6 (was 3) | Heals one member for 15% of max HP + WIS mod, +1% per Doctor level (at most 30%, reached at level 15; was 45%, Q-90) |
| **Banish** | Start | 20 | 6 | Holy damage (power 40) to an undead or demon in the faced line. **Shrine guards can only be hurt by Banish** (*Consecrate the Shrines*). It does nothing to other monsters |
| Regenerate | F5 boss | 18 | 8 | One member regains 2% of max HP per second for 10 s. Doesn't stack with itself |
| **Defibrillate** | F10 boss | 60 (30 out of combat) | 60 | **Revives** an unconscious member at 25% HP. In combat it takes 2 s to cast, and a hit on the Doctor interrupts it. It can't target the Doctor |
| Mass Cure | F15 boss | 45 | 15 | Heals every member for 12% of max HP + WIS mod |
| Transfusion | F20 boss | 0 | 20 | The Doctor gives up to 20% of her own max HP, and the target heals 1.5× that amount |
| Purifying Light | F25 boss | 50 | 12 | Holy damage (power 90, ×2 against undead and demons) in a 3 × 3 area ahead. The party heals 8% |
| Cleanse | Floor 7 text (was Dispel Hex) | 25 | 12 | Removes every negative status from the whole party, except Grappled |
| Sanctuary | Floor 16 text (was Rune of Warding) | 60 | 30 | The party is **Shielded** for −50% damage over 5 s (was 10 s, Q-90) |
| Bulwark of Faith | Floor 21 text (was Spectral Bulwark) | 100 | 60 | A shared **Barrier** absorbs damage equal to 30% of the party's total max HP, for 10 s |
| Second Wind | Floor 24 text (was Undying Pact) | 150 | 180 | For 60 s, the first member who would fall unconscious instead stays up at 40% HP |
| Sanctum | Floor 27 text (was Null Sanctum) | 220 | 120 | The whole party is **Invulnerable** for 4 s |
| Lantern of Faith | Shrine 1 (*Consecrate the Shrines*) | 15 | 0 | A light source: light radius +2 tiles for 120 s (Q-70) |

### Special moves (ranks 1–6)

| Move | What it does | Rank 1 → 6 | CD (s) | Faith |
|---|---|---|---|---|
| **Triage** | Heals every member below 50% HP | 10% → 25% of max HP (rank 4 and up stay at 25%; was 35% at rank 6, Q-90) | 20 | 30 |
| **Antidote** | Clears statuses from one member and makes them immune to those statuses for 2 → 7 s. Each rank adds a status: r1 Poisoned, r2 Bleeding, r3 Burning, r4 Slowed, r5 Blinded and Cursed, r6 Stun and Prone | Cleared statuses grow with rank | 10 | 12 |
| **Adrenaline** | One member is **Hasted** | 3 → 8 s | 25 | 25 |
| **Stabilize** | One member can't drop below 1 HP | 2 → 7 s | 30 | 30 |
| **Sedative Dart** | A ranged attack (power 15) on the monster ahead, which is **Slowed** by 30%. From rank 4, the first 1 s is a **Stun** | 3 → 8 s | 8 | 10 |
| **Field Dressing** | Passive: the party regains more HP when resting | +10% → +60% | none | none |

### Class quest: *Consecrate the Shrines*

There are 3 defiled shrines, and each one's undead guards can only be hurt by Banish. The rewards:

| Shrine | Reward |
|---|---|
| 1 | Lantern of Faith |
| 2 | Cure heals 10% more |
| 3 | Banish also works on demons, and its power rises to 60 |

A consecrated shrine also becomes a working revive shrine (PTY-08).

**Ultimate:** **Miracle** ([Ultimate moves](#ultimate-moves)).

## Ultimate moves

Each class has one ultimate: a fight-turning move on a long cooldown. The source game has nothing like this, so these are original designs *(proposed, Q-65)*.

### Rules for all ultimates

| Rule | Value |
|---|---|
| Cost | **No resource cost.** An ultimate is limited only by its cooldown, so it can still be used with an empty Mana, Ki, Faith or Stamina bar |
| Unlock | It becomes available at **character level 8** (around floor 8, early in Act II). The character then has to **train** it: earn 1,500 XP after reaching level 8, reduced by 5% per INT modifier point, to at most half. A character recruited at level 8 or higher starts training at once. A floor-28 tome can raise the Occultist's to rank III early (see below) |
| Ranks | **I** once trained, **II** at level 18, **III** at level 28 |
| Cooldown | Counts down **only during combat** (unpaused), so exploring doesn't recharge it and each ultimate comes up about once every 1–2 elite fights (Q-84, CMB-18, Q-90). Base times are below, reduced by **4% per CHA modifier point** of the user, to at most half |
| Scaling | Spec: STR affects ultimates. *Proposed:* the class's **key stat** sets the ultimate's power, and STR adds +2% power per STR modifier point for every class (Q-69) |
| Bosses and minibosses | Stuns and holds last half as long. Execution's instant kill doesn't work on them (it deals bonus damage instead) |
| Presentation | **0.75 s ultimate beat:** the simulation pauses while the user's portrait plays its ultimate reaction, the camera pushes in, and the class's sting plays. Then the effect resolves. Pausing the simulation keeps the beat from affecting the fight |
| Controls | **F8**, its on-screen button, or **LB + RB** on a gamepad fires the selected member's ultimate (Q-29). *Proposed:* **Shift + 1–5** fires that party member's ultimate. The card's ultimate pip glows when it's ready |

### The five ultimates

| Class | Ultimate | Base CD | Rank I | Rank II | Rank III |
|---|---|---|---|---|---|
| **Soldier** | **Hold the Line** | 156 s | Pushes the monsters on **all 4 sides** back 2 tiles and stuns them for 3 s. Then the Soldier is **Guarding** for the party for 6 s and takes 50% less damage | Push 3 tiles, stun 4 s | The whole party is also **Shielded** (−25% damage) for 8 s |
| **Assassin** | **Execution** | 130 s | Becomes **Hidden** at once, then hits the monster ahead (or in the faced line with a crossbow) for **×4 damage**, always a crit. A non-boss at or below 25% HP dies outright. A kill keeps the Assassin Hidden | ×5 damage | Kill threshold 35%. A kill also resets the Stealth cooldown |
| **Occultist** | **Cataclysm** | 195 s | Hits **every visible monster** for power 150 | Power 250, and the targets **Burn** for 4 s | **Apocalypse:** power 380, plus Burning ground under each target for 4 s |
| **Martial Artist** | **Eye of the Storm** | 143 s | Over 2.5 s, strikes every monster on all 4 sides 5 times at Ki-Strike power (with no Ki cost), and **Parries** every hit during it. Afterwards, refills 50% of max Ki | 7 strikes each | Refills 100% of Ki and makes her **Hasted** for 6 s |
| **Doctor** | **Miracle** | 195 s | **Revives every unconscious member** at 30% HP, heals everyone else to at least 50%, then casts **Cleanse** on the party | Revive at 50%, heal everyone to at least 75% | Also grants **Second Wind** for 30 s |

### Why these five

- **Hold the Line** is built for this game's worst moment: being attacked from all four sides (GDD §8.1). It clears space and covers the back row.
- **Execution** extends the Assassin's Stealth and Backstab: it's a guaranteed finish, and it can chain into further kills.
- **Cataclysm** gives the Occultist an ultimate from level 8 instead of floor 28. It also turns the late Apocalypse tome into an upgrade rather than a spell that arrives too late (partly fixes Q-68).
- **Eye of the Storm** is a burst of Ki attacks in every direction that works even with an empty Ki bar. It refills Ki afterwards, so the Martial Artist goes straight back into her Ki attacks.
- **Miracle** is a party-wide revive. It only works while at least one member is still up, because the game ends when all five fall (PTY-09). Having it from level 8 gives a revive before the floor-10 Defibrillate (partly fixes Q-71).

**Using all five together.** Nothing stops the party from firing all five ultimates in one boss fight. That's deliberate: a boss is where they should all come out. Boss HP should be tuned for it during balancing.

## Source divergences to be aware of

- **HP order differs.** In the source, the Martial Artist has as much HP as the tank. This game's spec gives the Martial Artist 8 HP per level and the Soldier 10. The spec wins.
- **Armor and weapon limits** were set by the project lead (Q-66), not taken from the source:

  | Class | Armor | Weapons | Shields |
  |---|---|---|---|
  | Soldier | All | All | Any |
  | Assassin | Light, medium | All | Wood only |
  | Occultist | None | Daggers | None |
  | Martial Artist | Light | Unarmed (hand-wraps, knuckles), short blades | None |
  | Doctor | All | Daggers, short swords | Any |
- **Support spells moved.** The source Mage's five party-support tome spells (Dispel Hex, Rune of Warding, Spectral Bulwark, Null Sanctum, Undying Pact) became the Doctor's Cleanse, Sanctuary, Bulwark of Faith, Sanctum and Second Wind. The Occultist keeps only personal wards (Ash Ward, Iron Skin, Bone Armor, Shadow Veil, Mirror of Retribution) (Q-67).
- **Visual effects.** Every source ability names its Niagara effects and animation clips. Those are Unreal assets, and Godot needs its own versions (Q-56).

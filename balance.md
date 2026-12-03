# Balance: Base Numbers

The base numbers for this game's time model, hit and damage rolls, heroes and monsters, and fight targets. They are the anchors that let the claude-ue5 abilities be converted (Q-60).

| | |
|---|---|
| Status | **Approved by the project lead, 2026-11-29**, as the baseline for the simulation. Covers Q-11, Q-12, Q-13, Q-17, Q-25, Q-31, Q-37, Q-42, Q-43, Q-45 (numbers only) and Q-60. **§5 (survival and loot), tuned with the simulation, approved 2026-11-30 (Q-26), including mana potions restoring Mana, Faith or Ki (Q-48) and 90-minute boss floors (Q-58; 60 minutes since 2026-12-01, Q-10).** **Also decided, 2026-11-29:** recruits on floors 1–4 (Q-27); +2% hero damage per level (Q-75); Plate Knight's Sword moved to floor 14; the Occultist's exposure accepted as intended; Cure cooldown 3 s → 6 s; regular-fight damage 30% → 45% of party HP (Q-74); Dark Knight's Sword and Ursag's Horn Blade cooldown cut to +3 (Q-76); no free regeneration between fights (Q-77); rows relative to facing (Q-78); hand-wraps and knuckles (Q-79); off-hand hits without the stat modifier (Q-80); Wounded on boss attacks (Q-81); flat in-combat regeneration (Q-82). **Decided 2026-11-30:** three simulated play styles with their own targets (Q-89); ultimate cooldowns tick only in combat (Q-84); a per-floor monster HP multiplier calibrated by the simulation (Q-83, Q-85); per-boss HP and damage tuning plus boss abilities (Q-88); fewer healing potions from floor 16 (Q-87); for the typical-play gap: burst-heavy bosses, typical play that heals earlier and gets more careful late, capped late healing, a shorter Sanctuary and shorter ultimate cooldowns, and a lower late typical target (Q-90) |
| Source of truth | The constants at the top of [`tools/balance_model.py`](tools/balance_model.py). The tables below are its output. To change a number, edit the constant, run `python -I tools/balance_model.py --json`, and paste the tables back in. The same run writes [`data/balance.json`](data/balance.json) for the game to load |
| Simulation | `src/sim/` (GDScript, the same code the game will use), run by `tools/run_balance_sim.gd`. Latest results: [`reports/balance_sim.md`](reports/balance_sim.md), summarised in §5 and "What the numbers show". Bosses are tuned with `tools/boss_grid.gd` ([`reports/boss_grid.md`](reports/boss_grid.md)) |

Every number here is a **starting point for the simulation**, not a final value.

---

## 1. Time and cooldowns (Q-11, Q-13)

| Constant | Value | Notes |
|---|---|---|
| Turn | **2.0 s** of unpaused game time | The unit for "per turn" and "X turns" in the spec's status effects |
| Base action cooldown | **2.0 s** | Every action (Attack, Cast, Use Item, Defend, Swap Row, a special move, an ultimate) starts the character's own action cooldown. A character acts about once per turn |
| Ability cooldowns | Separate timers | An ability's listed cooldown runs on its own timer, but using it still starts the action cooldown. Source spells with a 0 s cooldown (Fire, Frost Shard, Bone Spear, Chain Lightning) are therefore limited by the action cooldown alone |
| Cooldown-modifier point | **2.5% of the base** (0.05 s) | Points from weapon, armor and speed potions are added up |
| Clamp on the sum | **−50% to +50%** | So an action takes 1.0–3.0 s before Hasted or Slowed |
| Hasted / Slowed | ×0.5 / ×2, applied after the clamp | Absolute minimum 0.5 s |
| Party step and turn | **0.25 s** | Moving never blocks a character's action |
| Monsters | Base attack every 2.0 s | A monster's data can set a different value (for example 1.6 s swarmers) |

**Examples:**

| Loadout | Points | Action cooldown |
|---|---|---|
| Dagger (−8) + Orc Warrior's Armor (−11) | −19 → −47.5% | 1.05 s |
| Viking Short Sword (0) + Templar's Armor (−3) | −3 → −7.5% | 1.85 s |
| Ursag's Horn Blade (+3) + Epic Plate (+7) | +10 → +25% | 2.5 s |
| Same, plus Legendary Speed Potion (−8) | +2 → +5% | 2.1 s |

## 2. Hit, damage and armor class (Q-12, Q-37, Q-43, Q-60, Q-75)

| Rule | Value |
|---|---|
| Weapon damage | The listed damage N is a die: roll **1dN** (Dagger 1d1, Ursag's Horn Blade 1d24) |
| Melee / ranged damage | (1dN + STR mod for melee, or + DEX mod for ranged, + **rarity bonus**) × **level bonus** |
| **Level bonus** | **+2% to all hero damage per level above 1**: ×1.00 at level 1, ×1.18 at 10, ×1.38 at 20, ×1.58 at 30. It applies to weapons, spells, Ki attacks and abilities. It doesn't apply to heals, which already scale with max HP |
| Rarity bonus per hit | Common +0, Uncommon +1, Rare +2, Very Rare +3, Legendary +5. Expected by floor: +0 (1–5), +1 (6–12), +2 (13–20), +3 (21–27), +4 (28–30) |
| Martial Artist unarmed | **1d(6 + ⌊0.6 × level⌋)**: d6 at level 1, d12 at 10, d18 at 20, d24 at 30. **Hand-wraps or knuckles** (GDD §11.2a) add their flat bonus, rarity bonus and enchantment to every unarmed hit. With them she deals about 103–122% of the Soldier's damage per second from floor 5 (Q-79) |
| Dual wielding | The **off-hand hit adds no stat modifier**. It still gets the die, rarity bonus and level bonus (Q-80) |
| Who gets hit (Q-78) | **Rows are relative to the party's facing.** Front attacks hit the front row. Side attacks can hit **anyone in either row**. Rear attacks hit the **back row**. If the targeted row is empty or everyone in it is down, the hit goes to the other row. Guarding takes hits aimed at the back row from any direction. The model assumes 70% front, 20% side and 10% rear attacks, so about 82% of hits land on the front row |
| Attack bonus | Proficiency + the attack's stat mod (STR melee, DEX ranged, key stat for attack spells) |
| Proficiency | **+2 at level 1, then +1 every 3 levels** (+11 at level 28) |
| Attributes | Pregenerated. Key stat starts at **16**, other stats 10–14, and the key stat gains **+1 every 2 levels** (30 at level 29). The other level-up stat point is the player's to place (Q-42) |
| Modifier | ⌊(score − 10) / 2⌋, so −5 to +10 |
| Hit | d20 + attack bonus + status > AC. A natural 1 always misses. A **natural 20 always hits and is the 5% crit** |
| Crit | ×2 damage |
| Spells | Single-target attack spells roll to hit like weapons. Area spells don't roll: the primary target takes full damage and the rest of the area takes the listed share |
| **Monster AC** (tier 3) | Set so an on-level key-stat attack hits **65%** of the time: AC = attack bonus + 7. Tier adjustment: T1 −2, T2 −1, T4 +1, T5 +2 |
| **Hero AC** | **10 + DEX mod + proficiency**. Armor stays % damage reduction (GDD §11.3), separate from AC |
| Monster attack bonus (tier 3) | Set so a tier-3 monster hits an average hero **60%** of the time: hero AC − 8. Tier adjustment: T1 −2, T2 −1, T4 +1, T5 +2 |
| Expected weapon | The model picks the found melee weapon with the best **damage per second** (die, rarity, level bonus and its cooldown points together), assuming it was found 2 floors after it starts dropping |
| Expected armor and action cooldown | Each class wears the found armor with the most protection it may use, found 2 floors after it starts dropping. Every hero's action cooldown comes from the weapon's plus the armor's cooldown points (Q-94): the weapon pick counts the armor's points, because the ±50% clamp applies to the sum. The Occultist holds the Dagger (−8), the fastest Short Blade, on every floor. Floor 1 uses the starting gear (§3); from floor 2 the party has floor 1's gear (Q-95) |

### Converting claude-ue5 abilities (Q-60)

**Our damage = source damage × K**, where K = (this floor's average weapon hit, including the level bonus) ÷ 25. The source's 25 (Fire Bolt) stands in for one on-level weapon hit. K is the last column of the hero table: 0.32 on floor 1, 0.61 on 10, 1.13 on 20, 1.68 on 30.

- Multipliers ("×1.45 of the crossbow") apply to the weapon's hit in this game.
- Percentages, counts, cooldowns and durations stay as they are (`class-abilities.md`).
- **Mana, Faith and Ki costs stay as the source lists them.** The pool curve below roughly tracks the source Mage's pool (100 → 154 at tier 10 → 560 at tier 25).

| Example | Source | Learned at | Here |
|---|---|---|---|
| Fire | 25 | Start | 8 on floor 1, 42 on floor 30 |
| Side Kick | 45 | Start | 14 on floor 1, 75 on floor 30 |
| Ember Slash bonus | 6 a hit | F5 boss | +2 a hit on floor 5 |
| Soul Rend | 121 | Floor 17 | 128 (about 40% of a tier-3's HP) |
| Apocalypse (Cataclysm III) | 380 | Level 28 | about 600 to every visible monster, more than a tier-3's HP |

## 3. Heroes and monsters (Q-31, Q-42, Q-45)

### Heroes

| Rule | Value |
|---|---|
| HP | **(class HP per level + CON mod) × (level + 1)** |
| Starting CON / DEX | Soldier 14 / 12. Assassin 12 / key stat. Martial Artist 14 / 14. Doctor 12 / 10. Occultist 10 / 12 |
| Starting STR / INT / WIS / CHA *(proposed, Q-106)* | Soldier key / 10 / 11 / 11. Assassin 12 / 12 / 10 / 11. Martial Artist 13 / 10 / key / 10. Doctor 10 / 13 / key / 11. Occultist 10 / key / 12 / 11 (`CLASSES`). The key stat starts at 16 and rises on odd levels; even levels give a free point the player places, which the simulation doesn't model |
| XP per kill | A tier-3 monster gives the floor's `xp_t3` (100 × L² × 80% ÷ 18 fights), a tier its HP weight times that, split among the conscious members (`Progression.kill_xp`). Ultimate cooldowns are cut 4% per CHA mod (no class starts with one) |
| Mana, Faith, Ki pool | **100 + 15 per level after the first** (100 → 535) |
| Stamina pool | **100 + 2 per level after the first** (100 → 158). Costs are fixed, so more Stamina means more uses |
| Regeneration (Q-77, Q-82) | **In combat:** a flat **2 + 0.2 × key-stat mod per second** for Mana, Faith and Ki alike (2.6/s at level 1, 3.4/s at 20, 4.0/s at 30). **Out of combat:** Mana, Faith and Ki trickle back at **0.2% of the pool per second** (about 8 minutes from empty). **Resting** in a safe room refills them fully. HP never regenerates on its own: only resting, food, potions and healing restore it. Stamina regenerates 1.5/s + 0.1/s per CON mod point at all times. "In combat" lasts from the trigger until no hostile monster has been engaged or aware of the party for 5 s |
| XP | **To go from level L to L+1: 100 × L²** (Q-31). Pacing: about 18 fights per floor give 80% of a level, quests give the other 20%, so party level ≈ floor |
| Starting gear | **Basic gear** (decided 2026-12-02, GDD §11.1): Dagger and Orc Warrior's Armor; Cotton Wraps for the Martial Artist; a Viking Round Shield for the Soldier and the Doctor; the Occultist a Dagger only. The simulation's heroes carry it on floor 1 (`STARTING_GEAR`, `STARTING_GEAR_FLOORS`), and floor 1's monsters are sized for it. From floor 2 they wear floor 1's found gear (Q-95, findings 11 and 12) |
| Recruits | **One recruit on each of floors 1–4** (Q-27), joining at the party's level, so the party is full from floor 4. The "Party" column is the size after that floor's recruit. The simulation recruits one of each class in the order Soldier (start), Doctor, Assassin, Occultist, Martial Artist. A recruit arrives wearing the gear expected on that floor (starting gear on floor 1, Q-97) |

### Monsters

Monster stats are set per **floor** for a tier-3 monster and scaled by tier. A monster's level is the floor number, at most party level + 1.

| Tier | HP | Damage | Attack / AC adjustment | Use |
|---|---|---|---|---|
| 1 | ×0.35 | ×0.5 | −2 / −2 | Swarms |
| 2 | ×0.65 | ×0.8 (and a status effect) | −1 / −1 | Weak but unpleasant |
| 3 | ×1.0 | ×1.0 | 0 / 0 | Standard |
| 4 | ×2.2 | ×1.5 | +1 / +1 | Elite, room guard |
| 5 (miniboss) | ×6.0 | ×2.0 | +2 / +2 | Quest and act minibosses |
| **Floor boss** | Its own formula (below) | Its own formula | +2 / +2 | Floors 5, 10, 15, 20, 25, 30 |

- **Tier-3 HP** = one party member's expected damage per second × 30 s × 0.9 × the floor's **HP multiplier**, so one member takes about 30 s to kill one tier-3. Each member's damage per second uses their action cooldown from weapon plus armor points (Q-94). On floor 1 the expected damage per second and the armor cut come from the starting gear (`STARTING_GEAR`) of the members in the simulation's party (findings 11 and 12). Member damage assumes about 50% extra from abilities on top of basic attacks, and counts the Doctor at 40%. The model's ability uplift is too high early and too low late, so the **HP multiplier** (`MONSTER_HP_SCALE`, Q-83, Q-85) is calibrated by the simulation until careful regular fights take about 30 s on every floor: ×0.38–0.69 on floors 1–5, ×0.79–0.96 on floors 6–10, rising to ×1.52 on floor 30 (all floors recalibrated once the simulation counted armor in the action cooldown, Q-94, finding 12). It applies to every monster, bosses included.
- **Tier-3 damage per hit** = **45%** of an average member's HP ÷ 4.5 hits × the floor's **damage multiplier** (`MONSTER_DMG_SCALE`: ×0.9 on floor 1 for the starting gear, finding 11; ×0.85 and ×0.93 on floors 2–3, finding 12; ×0.9–0.95 on floors 4–5, Q-92; from floor 6, ×0.9–1.15 per floor so careful regular fights deal about 40–45% of party HP, Q-91, Q-45; ×0.95 on floors 26–30, where more damage raised careful falls well over 5%, finding 12; ×1 elsewhere). The "raw" column below is before the party's armor, which is what monster data stores.
- **Elite fights:** every monster in an elite fight gets the floor's **elite HP multiplier** on top (`ELITE_HP_SCALE`: ×1.25–1.5 on floors 9–30, ×1 elsewhere, Q-91, recalibrated for Q-45 and Q-94), so careful elite fights last about 50–60 s.
- **Floor boss HP** = tier-3 HP × party size × 6 × 1.25 × the boss's **HP tuning** (`BOSS_HP_MULT`: ×0.37–0.56; retuned with `tools/boss_grid.gd` after the back-row flank cut, Q-92, for the Act II–VI monsters, Q-45, for armor in the action cooldown, Q-94, and for typical play, Q-96). The base is a 3-minute fight against the whole party, with room for ultimates. The tuning brings a careful party's fight to about 3 minutes.
- **Floor boss damage** = 2 × the party's total HP over 3 minutes × the boss's **damage tuning** (`BOSS_DMG_MULT`: ×1.13 on floor 5 rising to ×4.57 on floor 30; floors 10–30 retuned for Q-91 and Q-45, floors 10, 25 and 30 for Q-96). The tuning sets a typical party's first-attempt win rate to its target, with a careful party's at 75% or more (`tools/boss_grid.gd`, Q-96). It rises steeply because late healing (Mass Cure, Sanctuary, Purifying Light, Miracle, potions) outgrows the base formula, even with Cure and Triage capped (`HEAL_CAPS`, Q-90). **Boss attacks apply Wounded** (healing received −50%, GDD §8.4) (Q-81). The budget is split (Q-88):
  - **30% basic hits** on whoever the boss faces.
  - **10% area attack** on the whole party every 6 s.
  - **60% Crushing Blow**: every 30 s the boss winds up for 3 s, with a clear tell, then hits the whole party. Defend gives no cut of its own against it (`defend_cut` 0; the simulation doesn't model shields). It's burst damage that early healing can't undo, so it tests every play style alike (Q-90). It was 40/30/30 with Defend cutting the blow by 75%, but that widened the gap between careful and typical play.
  - **Summoned helpers**, on top of the budget: 2 tier-1 monsters 20 s into the fight and every 45 s after, at most 2 alive, arriving from a side or the rear as seen from the boss. A party that keeps facing the boss can't hit them, and they hit whichever row their side reaches.
- **Monster XP** is a fixed amount per monster, **split among the living party members**: 4.44 × floor² for a tier-3, scaled by the tier's HP multiplier.

## 4. Fight targets (what the simulation checks)

| Target | Value |
|---|---|
| Regular fight | **20–40 s** unpaused (aim: 30 s). Encounter size: one tier-3 equivalent per party member, at most 10 enemies. Example for a full party: 2 × T3 + 3 × T2 + 3 × T1 |
| Elite or room-guard fight | 45–60 s. Budget ×1.5, including a T4, with `ELITE_HP_SCALE` from floor 9 (Q-91). No falls target; careful play's 14–32% from floor 13 is accepted (Q-91) |
| Wandering-monster fight | 15–25 s. Budget ×0.6 |
| Boss fight | **2–4 minutes** (aim: 3). **First-attempt win rate** (Q-89): careful **75% or more** (no upper limit since Q-96; was 75–80%), typical **40–60%** (from floor 15: **20–40%**, Q-90), careless **0–10%** (was 10–25%, Q-86). Accepted (Q-98): typical play's 46% on the floor 15 boss, and careful fights of up to 246 s against the floor 15 and 30 bosses. A lost boss can be retried after a reload |
| Damage taken, regular fight | **40–50% of party HP before healing** (aim: 45%, raised from 30%). After potions and Doctor healing, the party should end with less HP than it started. Careful play's 36–39% on floors 26–30 is accepted, because 40% doubled its falls there (Q-98) |
| Damage taken, boss fight | About 2× party HP before healing. Boss attacks apply Wounded. Healing, potions, Second Wind and Miracle have to close the gap (Defend doesn't cut the Crushing Blow) |
| Caster resource use | 40–60% of the pool per regular fight; the Occultist's 60–83% from floor 11 is accepted (Q-91). With no free regeneration between fights, the party should need a rest about every 4–6 fights, which ties into hunger (Q-26) |
| Deaths (simulation play styles) | **Careful play:** no member falls in 95% of regular fights; up to 6% is accepted on floors 20–30 (Q-91), and 8% on floor 1 and 5% on floor 6 (Q-98). **Careless play** (no Defend; healing and potions only in emergencies): at least one member falls in 20–30% of regular fights; up to 48% is accepted on floors 18–30, where late fights hit harder (Q-91). This is the spec's "death can easily happen" |
| Play styles (Q-89) | The simulation plays every campaign three ways (`SIM_POLICIES`). **Careful:** heals early, has the Doctor Cure anyone below 70% HP between fights while she keeps a quarter of her Faith (Q-92), drinks potions below 30% HP (from floor 15 it saves mana potions for bosses: in other fights it drinks one only below 5% of the pool, Q-91), keeps Mana, Faith and Ki in reserve, saves ultimates for elites, bosses and emergencies, Defends against Crushing Blow when Defend reduces it (not with the current bosses), turns to face summoned helpers, and rests below 40% HP or when Tired. **Typical:** heals somewhat late (the Doctor's thresholds at 80% of careful's), drinks below 20% HP, keeps no reserves, fires ultimates whenever they're ready, never Defends, turns to face summoned helpers like most players would (Q-90), and rests below 30% HP or when Tired. From floor 15 it gets more careful: it saves ultimates and keeps resources in reserve, like careful play (Q-90). **Careless:** heals only in emergencies (the Doctor's thresholds at 20% of careful's, so Cure below about 12% HP) and drinks potions only below 10% HP, never Defends, keeps no reserves, uses ultimates only in elite and boss fights, snacks when Hungry, and rests only when Exhausted, below 30% HP or someone is down (Q-86; it used to never heal or drink potions) |
| Floor pacing | About 18 fights per floor, about 1 hour per floor, boss floors included: 18 fights plus the boss (Q-10, Q-58, §5) |

## 5. Survival and loot (Q-26, approved 2026-11-30)

All rates run on **unpaused game time**, so pausing never makes anyone hungrier or more tired. The values were tuned in the balance simulation against the targets in §4 (results below).

### Hunger

| Rule | Value |
|---|---|
| Satiety | 0–100 per party member. The party wakes up at **60** |
| Drain | **100 per hour** (about 1.7 per minute), so a full stomach lasts one floor |
| Food value | **10 satiety per point of weight**: Bread (wt 1) = 10, Well Done Steak (wt 10) = 100, Wild Honey (wt 10) = 100. Eating also gives the food's heal (GDD §11.6), so food used for healing in a fight is food not eaten later |
| **Fed** (50–100) | No effect |
| **Hungry** (25–49) | In-combat Mana, Faith, Ki and Stamina regeneration −25% |
| **Starving** (1–24) | As Hungry, plus **−15% damage dealt**, and resting restores half the HP |
| **Famished** (0) | As Starving, plus **lose 1% of max HP every 10 s** (never below 1 HP), and the party **can't rest** until it eats |

### Fatigue

| Rule | Value |
|---|---|
| Gain | **3 per minute**, plus **2** per regular fight, **1** per wandering-monster fight, **5** per elite fight, **15** per boss fight |
| **Rested** (0–49) | No effect |
| **Tired** (50–74) | Action cooldowns +10% |
| **Exhausted** (75–99) | Action cooldowns +25%, −2 to hit |
| **Collapsing** (100) | Action cooldowns +50%, −2 to hit, no special moves or ultimates |
| Reset | Resting sets fatigue to 0 (to 25 if the meal was short) |

With about 2.75 minutes of exploring between fights, a party reaches Tired after about 5 fights. Fatigue is the main reason to rest.

### Resting

| Rule | Value |
|---|---|
| Where | Only in safe rooms. The generator places about **one per 2 fights' worth of map** (9 on a regular floor) |
| Cost | Each member eats a **meal of 20 satiety** from the party's food. Without enough food, the rest is **short**: the party eats what's left, HP restore is halved, and fatigue only drops to 25 |
| Effect | HP restored by **60% + 5% per CON mod** of max HP, halved when Starving or short of food. Mana, Faith, Ki and Stamina refill fully, fatigue resets, and unconscious members are revived at the safe room's shrine (Q-19 sets the cost). Takes 20 s of game time |
| Famished | No rest at all until the party eats |
| In the game (built 2026-12-03, `Survival`) | The same formulas as the simulation, kept per member. A shrine revive costs `SHRINE_REVIVE_GOLD` (20) until floors have a gold budget; the simulation revives for free. A short rest brings fatigue down to 25, never up to it (the simulation now does the same) *(details proposed, Q-108)* |

### Treasure: food, potions, equipment

The floor generator places loot against a **budget per floor**, not by pure chance, so supply stays steady across seeds. The counts are in one place, `src/sim/loot_budget.gd`, used by both the live game's placed loot (`LootGenerator`, built 2026-12-02, Q-99) and the simulation. The live game places the placed shares and drops the kills' shares (MON-02, built 2026-12-02): kill food at the simulation's rate (`LootBudget.kill_food_rate`), and the floor's monsters' share of the 6 equipment pieces; ammunition for the party's ranged users in caches and kill drops (INV-10).

| Loot | Budget |
|---|---|
| **Food** | **95 satiety per party member per floor-hour**, 5% less than a member burns. Boss floors take an hour like the rest, so they get the same food (they had 1.5× while they were 90 minutes, Q-10). Sources: **40% monster drops** (in proportion to monster tier, so a tier-4 drops about 2.2× as much as a tier-3), **40% placed** in rooms and chests, **20% grass** (moved to placed on floors without grass). Cooking is meant to cover the gap (GDD §11.9, Q-44; the simulation doesn't model crafting yet) |
| **Healing potions** | **1 per party member per floor**, of the best tier found 2 floors after it starts dropping. **From floor 16, regular floors drop 1 per 2 members** (rounded up: 3 for a full party). Boss floors keep the full supply (Q-87) |
| **Mana potions** | **1 per Mana, Faith or Ki user per floor**, of the same tier as the healing potions (Q-100). A mana potion restores whichever of the three the drinker uses (Q-48) |
| **Equipment** | **6 pieces per floor**, weighted toward the newest items available. Rarity weights (Common / Uncommon / Rare / Very Rare / Legendary): floors 1–5: 85/15/0/0/0. 6–12: 40/45/15/0/0. 13–20: 15/40/35/10/0. 21–27: 0/25/40/30/5. 28–30: 0/0/35/45/20. That matches the expected rarity bonus in §2 for a party keeping its best finds. "Newest" (Q-100): an item first found within the last `LOOT_NEW_ITEM_FLOORS` (5) floors is `LOOT_NEW_ITEM_WEIGHT` (3) times as likely. Floor 30 uses floor 29's items (`LOOT_LAST_ITEM_FLOOR`, Q-100) until the boss's fixed loot (Q-32). Floor 1's pieces start with the party's upgrades (Q-95, Q-99) |
| **Gold** | Purses dropped by monsters at the bestiary's chances: small = `GOLD_PURSE_BASE` (2) + `GOLD_PURSE_PER_FLOOR` (1) × floor, medium and large × `GOLD_PURSE_MULT` (3, 10): 3 / 9 / 30 on floor 1, 22 / 66 / 220 on floor 20 *(proposed, Q-101)*. Not in the simulation yet; a floor's gold budget and sale prices (Q-19) come with shops |
| **Revive scrolls** | **1 on every odd floor** (1, 3 … 29, Q-71). Brings an unconscious member back with 25% HP (Q-99). Not in the simulation yet |
| **Piles** | Each equipment piece and scroll lies alone; potions and food lie in piles of 1 to `LOOT_PILE_MAX` (3) (Q-100). Piles go one per room in turn, never in the start room, and the party picks one up by walking onto it (Q-99) |
| **Ammunition** | About 90% of the shots each ranged user fires on the floor (Q-47, GDD §11.2b): `AMMO_SHOTS_PER_FLOOR` = `AMMO_SHARE` (0.9) × the floor's fight seconds at their target lengths (`AMMO_FIGHT_S`) ÷ `BASE_ACTION_CD_S` = 270 rounds per ranged user (a boss floor adds its boss fight, `BOSS_FIGHT_S`); `AMMO_CACHE_SHARE` (half) in caches placed on arrival, the rest dropped by kills (`LootBudget.kill_ammo_rate`), plus `AMMO_WITH_WEAPON` (10–20) rounds with each ranged weapon (Q-105). Not in the simulation yet |

### Floor pacing

A regular floor has **18 fights**: 11 regular, 4 elite and 3 wandering monsters. **Boss floors** (100 × 100) have the same 18 fights, then the boss, and take about **60 minutes** (Q-10, Q-58; they had 27 fights and 90 minutes until 2026-12-01).

### What the simulation shows

Source: `reports/balance_sim.md`, 80 seeds per play style, 30 floors each. The play styles are described in §4. All three play styles snack below 50 satiety (careful only while two rests' meals stay in hand; careless since Q-86).

| Survival target | Careful | Typical | Careless |
|---|---|---|---|
| Rest every 4–6 fights | **5.2 fights per rest**, mostly from fatigue; about 4–4.5 on floors 4–8 | 5.3 | 2.6, mostly because members fall |
| Food tight but survivable | Satiety ends most floors around **58–63** from floor 11. Hungry 13% of the time, **never Starving** | Hungry 11%, never Starving | Rests and snacks often, so it's almost never hungry (1%), never Starving |
| Floor time about 60 minutes, 30 h in all (Q-10) | 60–63 min on regular floors, 64–66 min on boss floors; **30.7 h** for the campaign | 60–63 / 66–70 min; 31.1 h | 61–65 / 65–67 min; 31.6 h |
| Caster use 40–60% of pool per regular fight | Occultist 63–82% from floor 11 (accepted, Q-91), Doctor 42–76% from floor 9 | Occultist 62–79%, Doctor 37–75% | Occultist 64–84%, Doctor 21–44% |
| Potions (healing and mana) | 8–9 per floor on floors 3–8, 3–5 per regular floor from floor 16 (6 healing potions drop) | 3–4 per regular floor from floor 16 | 3–5 per floor |

The survival rules work as intended. A careful party eats nearly everything it finds and spends some time Hungry. A careless party rests (and eats) far more often because members keep falling. The longer, calibrated fights push the Occultist's Mana use over the 40–60% target (up to 83% per regular fight, more since Q-91's longer elite fights; accepted, Q-91). The combat findings are in "What the numbers show".

---

## Tables (generated by `tools/balance_model.py`)

The tables assume an on-level party on each floor (level = floor), with gear found 2 floors after it starts dropping, and the floor's expected rarity.

### Heroes: offense and resources

| Floor | Lvl | Party | Prof | Key mod | Weapon (cooldown without armor) | Rarity | Level bonus | Avg hit | Atk bonus | Pool | Stamina | Hero AC | K |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1 | 2 | +2 | +3 | d9 (2.0 s) | +0 | +0% | 8.0 | +5 | 100 | 100 | 13.4 | 0.32 |
| 2 | 2 | 3 | +2 | +3 | d9 (2.0 s) | +0 | +2% | 8.2 | +5 | 115 | 102 | 13.4 | 0.326 |
| 3 | 3 | 4 | +2 | +3 | d9 (2.0 s) | +0 | +4% | 8.3 | +5 | 130 | 104 | 13.4 | 0.333 |
| 4 | 4 | 5 | +3 | +3 | d9 (2.0 s) | +0 | +6% | 8.5 | +6 | 145 | 106 | 14.4 | 0.339 |
| 5 | 5 | 5 | +3 | +4 | d9 (2.0 s) | +0 | +8% | 9.7 | +7 | 160 | 108 | 14.6 | 0.389 |
| 6 | 6 | 5 | +3 | +4 | d9 (2.0 s) | +1 | +10% | 11.0 | +7 | 175 | 110 | 14.6 | 0.44 |
| 7 | 7 | 5 | +4 | +4 | d9 (2.0 s) | +1 | +12% | 11.2 | +8 | 190 | 112 | 15.6 | 0.448 |
| 8 | 8 | 5 | +4 | +4 | d13 (2.0 s) | +1 | +14% | 13.7 | +8 | 205 | 114 | 15.6 | 0.547 |
| 9 | 9 | 5 | +4 | +5 | d13 (2.0 s) | +1 | +16% | 15.1 | +9 | 220 | 116 | 15.8 | 0.603 |
| 10 | 10 | 5 | +5 | +5 | d13 (2.0 s) | +1 | +18% | 15.3 | +10 | 235 | 118 | 16.8 | 0.614 |
| 11 | 11 | 5 | +5 | +5 | d13 (2.0 s) | +1 | +20% | 15.6 | +10 | 250 | 120 | 16.8 | 0.624 |
| 12 | 12 | 5 | +5 | +5 | d13 (2.0 s) | +1 | +22% | 15.9 | +10 | 265 | 122 | 16.8 | 0.634 |
| 13 | 13 | 5 | +6 | +6 | d14 (2.0 s) | +2 | +24% | 19.2 | +12 | 280 | 124 | 18.0 | 0.769 |
| 14 | 14 | 5 | +6 | +6 | d14 (2.0 s) | +2 | +26% | 19.5 | +12 | 295 | 126 | 18.0 | 0.781 |
| 15 | 15 | 5 | +6 | +6 | d14 (2.0 s) | +2 | +28% | 19.8 | +12 | 310 | 128 | 18.0 | 0.794 |
| 16 | 16 | 5 | +7 | +6 | d21 (2.1 s) | +2 | +30% | 24.7 | +13 | 325 | 130 | 19.0 | 0.988 |
| 17 | 17 | 5 | +7 | +7 | d21 (2.1 s) | +2 | +32% | 26.4 | +14 | 340 | 132 | 19.2 | 1.056 |
| 18 | 18 | 5 | +7 | +7 | d22 (2.15 s) | +2 | +34% | 27.5 | +14 | 355 | 134 | 19.2 | 1.099 |
| 19 | 19 | 5 | +8 | +7 | d22 (2.15 s) | +2 | +36% | 27.9 | +15 | 370 | 136 | 20.2 | 1.115 |
| 20 | 20 | 5 | +8 | +7 | d22 (2.15 s) | +2 | +38% | 28.3 | +15 | 385 | 138 | 20.2 | 1.132 |
| 21 | 21 | 5 | +8 | +8 | d21 (2.1 s) | +3 | +40% | 30.8 | +16 | 400 | 140 | 20.4 | 1.232 |
| 22 | 22 | 5 | +9 | +8 | d22 (2.15 s) | +3 | +42% | 31.9 | +17 | 415 | 142 | 21.4 | 1.278 |
| 23 | 23 | 5 | +9 | +8 | d23 (2.15 s) | +3 | +44% | 33.1 | +17 | 430 | 144 | 21.4 | 1.325 |
| 24 | 24 | 5 | +9 | +8 | d23 (2.15 s) | +3 | +46% | 33.6 | +17 | 445 | 146 | 21.4 | 1.343 |
| 25 | 25 | 5 | +10 | +9 | d23 (2.15 s) | +3 | +48% | 35.5 | +19 | 460 | 148 | 22.6 | 1.421 |
| 26 | 26 | 5 | +10 | +9 | d23 (2.15 s) | +3 | +50% | 36.0 | +19 | 475 | 150 | 22.6 | 1.44 |
| 27 | 27 | 5 | +10 | +9 | d23 (2.15 s) | +3 | +52% | 36.5 | +19 | 490 | 152 | 22.6 | 1.459 |
| 28 | 28 | 5 | +11 | +9 | d24 (2.15 s) | +4 | +54% | 39.3 | +20 | 505 | 154 | 23.6 | 1.571 |
| 29 | 29 | 5 | +11 | +10 | d24 (2.15 s) | +4 | +56% | 41.3 | +21 | 520 | 156 | 23.8 | 1.654 |
| 30 | 30 | 5 | +11 | +10 | d24 (2.15 s) | +4 | +58% | 41.9 | +21 | 535 | 158 | 23.8 | 1.675 |

### Heroes: HP by class

| Floor | Soldier | Assassin | Martial Artist | Doctor | Occultist |
|---|---|---|---|---|---|
| 1 | 24 | 18 | 20 | 20 | 14 |
| 2 | 36 | 27 | 30 | 30 | 21 |
| 3 | 48 | 36 | 40 | 40 | 28 |
| 4 | 60 | 45 | 50 | 50 | 35 |
| 5 | 72 | 54 | 60 | 60 | 42 |
| 6 | 84 | 63 | 70 | 70 | 49 |
| 7 | 96 | 72 | 80 | 80 | 56 |
| 8 | 108 | 81 | 90 | 90 | 63 |
| 9 | 120 | 90 | 100 | 100 | 70 |
| 10 | 132 | 99 | 110 | 110 | 77 |
| 11 | 144 | 108 | 120 | 120 | 84 |
| 12 | 156 | 117 | 130 | 130 | 91 |
| 13 | 168 | 126 | 140 | 140 | 98 |
| 14 | 180 | 135 | 150 | 150 | 105 |
| 15 | 192 | 144 | 160 | 160 | 112 |
| 16 | 204 | 153 | 170 | 170 | 119 |
| 17 | 216 | 162 | 180 | 180 | 126 |
| 18 | 228 | 171 | 190 | 190 | 133 |
| 19 | 240 | 180 | 200 | 200 | 140 |
| 20 | 252 | 189 | 210 | 210 | 147 |
| 21 | 264 | 198 | 220 | 220 | 154 |
| 22 | 276 | 207 | 230 | 230 | 161 |
| 23 | 288 | 216 | 240 | 240 | 168 |
| 24 | 300 | 225 | 250 | 250 | 175 |
| 25 | 312 | 234 | 260 | 260 | 182 |
| 26 | 324 | 243 | 270 | 270 | 189 |
| 27 | 336 | 252 | 280 | 280 | 196 |
| 28 | 348 | 261 | 290 | 290 | 203 |
| 29 | 360 | 270 | 300 | 300 | 210 |
| 30 | 372 | 279 | 310 | 310 | 217 |

HP grows in a straight line. Every floor is in `data/balance.json`.

### Monsters (tier 3)

| Floor | T3 AC | T3 atk | T3 HP | Armor cut | T3 dmg (net) | T3 dmg (raw) | T3 XP (split) | Doctor covers |
|---|---|---|---|---|---|---|---|---|
| 1 | 12 | +5 | 49 | 10% | 1.7 | 1.9 | 4 | 100% |
| 2 | 12 | +5 | 45 | 42% | 2.4 | 4.2 | 18 | 100% |
| 3 | 12 | +5 | 66 | 38% | 3.6 | 5.8 | 40 | 72% |
| 4 | 13 | +6 | 80 | 28% | 4.6 | 6.5 | 71 | 56% |
| 5 | 14 | +7 | 97 | 30% | 5.2 | 7.4 | 111 | 60% |
| 6 | 14 | +7 | 124 | 38% | 7.1 | 11.3 | 160 | 60% |
| 7 | 15 | +8 | 141 | 38% | 7.7 | 12.3 | 218 | 60% |
| 8 | 15 | +8 | 170 | 40% | 8.6 | 14.5 | 284 | 61% |
| 9 | 16 | +8 | 200 | 40% | 9.6 | 16.1 | 360 | 65% |
| 10 | 17 | +9 | 204 | 41% | 10.6 | 18.0 | 444 | 66% |
| 11 | 17 | +9 | 210 | 41% | 10.4 | 17.6 | 538 | 67% |
| 12 | 17 | +9 | 218 | 41% | 11.2 | 19.1 | 640 | 69% |
| 13 | 19 | +10 | 262 | 43% | 12.8 | 22.5 | 751 | 72% |
| 14 | 19 | +10 | 269 | 43% | 13.7 | 24.1 | 871 | 74% |
| 15 | 19 | +10 | 273 | 43% | 15.4 | 27.0 | 1000 | 75% |
| 16 | 20 | +11 | 336 | 43% | 18.0 | 31.6 | 1138 | 75% |
| 17 | 21 | +11 | 362 | 43% | 18.1 | 31.9 | 1284 | 76% |
| 18 | 21 | +11 | 383 | 48% | 21.0 | 40.6 | 1440 | 75% |
| 19 | 22 | +12 | 395 | 48% | 21.1 | 40.9 | 1604 | 75% |
| 20 | 22 | +12 | 401 | 49% | 22.2 | 43.8 | 1778 | 74% |
| 21 | 23 | +12 | 449 | 49% | 22.2 | 43.8 | 1960 | 75% |
| 22 | 24 | +13 | 465 | 49% | 24.3 | 48.0 | 2151 | 75% |
| 23 | 24 | +13 | 485 | 51% | 24.2 | 49.7 | 2351 | 74% |
| 24 | 24 | +13 | 504 | 51% | 26.4 | 54.2 | 2560 | 74% |
| 25 | 26 | +15 | 519 | 52% | 25.5 | 53.5 | 2778 | 75% |
| 26 | 26 | +15 | 615 | 52% | 24.6 | 51.7 | 3004 | 74% |
| 27 | 26 | +15 | 632 | 52% | 25.5 | 53.6 | 3240 | 74% |
| 28 | 27 | +16 | 688 | 54% | 26.4 | 57.9 | 3484 | 74% |
| 29 | 28 | +16 | 737 | 55% | 27.4 | 61.3 | 3738 | 74% |
| 30 | 28 | +16 | 760 | 56% | 28.3 | 65.0 | 4000 | 74% |

**Doctor covers** is the share of a regular fight's damage (before healing) that the Doctor can undo with **Cure alone**, limited by her Faith and Cure's 6 s cooldown. Her full kit is in finding 2 below.

### Floor bosses

| Boss floor | Party | Boss HP | Boss damage per second (raw) |
|---|---|---|---|
| 5 | 5 | 1813 | 5.2 |
| 10 | 5 | 3521 | 12.4 |
| 15 | 5 | 5737 | 26.9 |
| 20 | 5 | 6462 | 63.7 |
| 25 | 5 | 7792 | 96.1 |
| 30 | 5 | 10541 | 173.7 |

---

## What the numbers show

**Settled by the 2026-11-29 decisions:**
- **The damage curve grows** (Q-75). The average hit goes 8 → 41.9 (5.2×). Tier-3 HP goes 49 → 760 with the HP multiplier (Q-85, Q-92, Q-94).
- **The floor-13 jump is gone.** The biggest remaining jumps in damage per second are about +20% on floors 8, 13 and 16.
- **The slow two-handed swords are worth using** (Q-76). With +3 cooldown, Dark Knight's Sword is the best pick from floor 23 and Ursag's Horn Blade from floor 28.
- **The Occultist's exposure is accepted.**
- **No free regeneration between fights** (Q-77). Mana, Faith and Ki regenerate at the kit rates only in combat, trickle back at 0.2% of the pool per second outside it, and refill fully only when resting.
- **Wounded on boss attacks** (Q-81). Before Wounded, the Doctor's full kit could heal 159–344% of a boss fight's damage. With healing received −50% on the members bosses hit, that's about 80–225%, depending on how many are Wounded at once. Those figures assume every action goes to healing with no overhealing. The simulation decides whether boss damage also needs to rise.
- **Twin daggers fixed** (Q-80). With no stat modifier on the off-hand hit, the Assassin's twin short blades deal 78–112% of the Soldier's damage per second, before Stealth, Backstab and Execution.
- **The Martial Artist has gear** (Q-79). With hand-wraps or knuckles, she deals 103–122% of the Soldier's damage per second from floor 5 (83–91% on floors 1–4).
- **Rows are relative to facing** (Q-78). Front attacks hit the front row, side attacks anyone, rear attacks the back row. With the assumed attack mix (70% front, 20% side, 10% rear), about 18% of hits reach the back row, so the Occultist takes about 9%. Flanking is the real threat to her. A late tier-4 elite's crit does 94% of her HP, so Guarding, Shadowstep and turning to face flankers are what keep her alive. Since 2026-12-01 a back-row member hit from a side or the rear takes 75% of the damage (`BACK_ROW_FLANK_TAKEN`, CMB-15, Q-92).
- **Flat in-combat regeneration** (Q-82). Mana, Faith and Ki regenerate at a flat 2 + 0.2 × key-stat mod per second in combat. All-out healing now drains a Doctor in about 2.4–5 regular fights across the whole game, instead of never.

  **Why the percentage rate failed.** With free regeneration between fights gone, the kits' in-combat rates were the problem. At 2% of the pool per second, a Doctor healing flat out regains nearly everything she spends. She'd need about 110 fights to run dry on floor 9 and 8 on floor 15, and from floor 20 on she never runs out. That's because her rite costs are fixed while her pool grows 5× over the game. The 0.2% trickle and resting can't add pressure if she never drains.

   | Doctor, in-combat regeneration | F9 | F15 | F20 | F25 | F30 |
   |---|---|---|---|---|---|
   | 2% of pool per second (approved kit) | 110 fights | 8 fights | never | never | never |
   | 1% of pool per second | 3.2 | 2.4 | 3.5 | 5.3 | 8.4 |
   | **Flat 2 + 0.2 × WIS mod per second** | **5.0** | **2.4** | **3.2** | **4.2** | **5.1** |

   Each cell is the number of regular fights of all-out healing before her Faith runs out (target: 4–6). A **flat rate** keeps the drain steady across the whole game, while a percentage rate drifts as the pool grows. The same applies to the Occultist's Mana (2.5%) and the Martial Artist's Ki (2%), though their late costs grow, so they drift less. The flat rate replaced the kits' percentage passives.

**Combat findings from the simulation** (`reports/balance_sim.md`, `reports/boss_grid.md`), after the 2026-11-30 changes:

**Fixed:**
1. **Early floors (Q-83).** Regular fights on floors 1–4 take 30–31 s and deal 37–43% of party HP (were 42–63 s and 57–80%). Careful play beats the floor-5 boss about 80% of the time at the first attempt (was never). Careful wipes fell from 17 to about 11 per campaign. Elite fights on floors 4–5 still down a member in 47–71% of fights.
2. **Ultimates (Q-84).** Cooldowns tick only in combat, so elite fights last 28–58 s (were 4–17 s from floor 9). The shorter ultimate cooldowns of Q-90 brought late elite fights back down to 28–39 s. Q-91's elite HP multiplier put careful elite fights on floors 9–30 at 50–60 s again (finding 8), and 42–57 s after the Q-45 recalibration (finding 10).
3. **Fight length (Q-85).** With the HP multiplier, careful regular fights take 28–33 s on every floor (were 12–63 s). Careful boss fights take about 200–250 s.
4. **Potions (Q-87).** A careful party drinks 2–4 potions per regular floor from floor 16, against 6 dropped (was under 1 against 8).
5. **Bosses for careful play (Q-88).** First-attempt wins of 71–80% across the six boss floors, in 189–260 s (`reports/boss_grid.md`: 40 seeds, 160 trial fights per floor; retuned 2026-12-01 for the back-row flank cut and between-fight healing, Q-92, and again for the harder late fights, Q-91). A floor's estimate moves by about ±10–15 points between runs, because each change to an earlier boss changes how the party reaches the later ones.

6. **Typical play meets its boss targets (Q-90).** First-attempt wins over 40 seeds (160 trial fights per boss), after the 2026-12-01 retunes (Q-92, Q-91, Q-45). Every careful and typical figure is within 5 points of its target (about the noise between runs) except floor 10's typical rate (28%). Careless play's 21% on floor 30 is a little over the range accepted under Q-86 (13–19%). The project lead accepted both (2026-12-01, Q-45):

   | Boss floor | 5 | 10 | 15 | 20 | 25 | 30 |
   |---|---|---|---|---|---|---|
   | Careful (target 75–80%) | 71% | 76% | 78% | 80% | 77% | 79% |
   | Typical (target 40–60%; 20–40% from floor 15) | 51% | 28% | 28% | 21% | 26% | 27% |
   | Careless (target 0–10%, Q-86) | 0% | 0% | 0% | 0% | 0% | 21% |

   Over whole campaigns (80 seeds, one first attempt each), careful play beats 77% of bosses at the first attempt (71/78/78/78/84/74% on floors 5–30) and typical play 30% (49/31/36/16/16/30%). It was 0% before Q-90. Careless play beats 3% (0/0/0/0/1/16%); see finding 7.

   **How it got there, 2026-11-30** (each step chosen by the project lead):
   - **Typical play turns to face summoned helpers.** On its own it changed nothing (0–4%).
   - **Burst damage** (the project lead's choice). Three versions were compared over 20 seeds:
     - **A:** 60% Crushing Blow with Defend still cutting it by 75%. This *widened* the gap: careful play Defended and won 100% at any damage.
     - **C:** 30/10/60 with no Defend cut. This narrowed the gap on floors 5–10.
     - **D:** 20/0/80. No better than C, and mid-game boss fights ran past 4 minutes.

     C is now the boss split.
   - **Typical play heals earlier** (the project lead's choice). The Doctor's thresholds went from 60% to 80% of careful's, and potions from below 15% HP to below 20%. That lifted floor 5 from 44% to 55% and floor 15 from 5% to 18%. Floors 20–30 stayed at 1–7%, which is about where the one-habit test put them at the old split.
   - **Late healing capped** (the project lead's choice). Cure stops growing at 30% of max HP (was 45%), and Triage at 25% (was 35%) (`HEAL_CAPS`). Careful play got weaker late: at the old boss damage it won only 43–69% on floors 20–30. Boss damage was lowered to match (`BOSS_DMG_MULT` ×4.58 on floor 30, was ×5.27). But at equal careful wins, typical play wins no more than before (0–7% from floor 15). The cap lowers both styles' healing by the same amount, so the gap stays.

   - **Lower late target, more careful late, cheaper habits.** Three changes:
     - Typical play's boss target from floor 15 dropped to 20–40%.
     - From floor 15, typical play saves its ultimates and keeps resources in reserve (`SIM_POLICIES` "late").
     - Careful habits are worth less: Sanctuary lasts 5 s (was 10 s), and ultimate cooldowns are 65% of what they were (`ULT_COOLDOWNS`: Soldier 156 s, Assassin 130 s, Martial Artist 143 s, Occultist and Doctor 195 s).

     With boss damage re-tuned, typical play went from 0–7% to 23–43% on floors 15–30. One cost: ultimates come up more often, so late elite fights are shorter again (28–39 s, Q-91).

   For the record, the earlier test that gave typical play one careful habit at a time (gentler tuning, old 40/30/30 split, careful play winning 98–100%):

   | Typical play plus… | F5 | F10 | F15 | F20 | F25 | F30 |
   |---|---|---|---|---|---|---|
   | nothing (typical) | 0% | 2% | 5% | 2% | 28% | 68% |
   | turning to face summoned helpers | 48% | 52% | 28% | 0% | 8% | 15% |
   | careful healing thresholds | 2% | 20% | 62% | 22% | 85% | 98% |
   | Defending against Crushing Blow | 2% | 12% | 12% | 5% | 55% | 70% |
   | saving ultimates | 0% | 10% | 10% | 10% | 32% | 92% |
   | careful potions, reserves, Sanctuary or rests | 0–2% | 0–20% | 2–10% | 0–2% | 15–50% | 45–90% |

**Resolved 2026-12-01 (Q-86 and Q-91):**

7. **Careless play (Q-86), resolved.** It used to never heal or drink potions and rest only below 25% HP, so it walked into fights badly hurt: a member fell in 45–70% of regular fights (target 20–30%), it wiped about 165 times per campaign (counting failed replays), and it won 0–4% of bosses (target then 10–25%).

   **Decided 2026-12-01** (the project lead's choice): the careless model heals in emergencies (Doctor thresholds at 20% of careful's, so Cure below about 12% HP; potions below 10% HP) and rests below 30% HP, and its boss target is now 0–10%.
   - The first try (healing at 40% of careful's thresholds, no snacking) brought falls to 20%. But careless play then rested so rarely that, eating only at rests, it was Starving 53% of the time.
   - So it also snacks when Hungry, as typical play does. With the healing at 40%, that dropped falls to 12%, so the healing was halved to 20%.

   **Result (80 seeds):**
   - A member falls in 23% of careless regular fights: 16–28% on most floors, but 35% and 45% on floors 4–5.
   - Careless play wipes about 50 times per campaign, and is Hungry 2% of the time, never Starving.
   - First-attempt boss wins are 0–1%, except floor 30 at 13% (19% in `reports/boss_grid.md`), a little over 0–10%.
   - Careful and typical play don't change.

   **Resolved 2026-12-01:** the floor 4–5 falls and the floor 30 boss are accepted as close enough. Late fights may get harder once Q-91 is settled, so the careless falls get re-checked then. **Re-checked with Q-91 (2026-12-01):** careless falls on floors 13–30 rose to 34–48%; the project lead accepted up to 48% on floors 18–30.

8. **Late fights (Q-91), resolved 2026-12-01.** Before: from floor 13, careful regular fights dealt 28–35% of party HP (target 40–50%), and from floor 9 elite fights took 26–37 s (target 45–60 s), shorter since the ultimate cooldowns were cut (Q-90).

   **Decided** (the project lead's choices, values tuned with the simulation on the farm hosts):
   - Monster damage ×1.25–1.45 on floors 13–25 (`MONSTER_DMG_SCALE`), set per floor for about 43% careful damage. Floors 23–25 were then trimmed by about 0.1 because careful falls reached 6–9%.
   - Every monster in an elite fight gets more HP from floor 9 (`ELITE_HP_SCALE`). The first try (×1.4–1.9, aimed at 50 s) overshot: fight length grows faster than HP, because the harder-hitting monsters down members and the party deals less damage. Careful elite fights took 57–79 s and downed a member in 9–45% of them. Floors 13–25 were cut to ×1.35–1.55, giving 50–58 s.
   - Careful play saves mana potions for bosses from floor 15 (`SIM_POLICIES` careful "late", `potion_res_non_boss` 0.05: in other fights it drinks one only below 5% of the pool).
   - Bosses on floors 10–25 retuned with `tools/boss_grid.gd` (`BOSS_DMG_MULT` 1.41 → 1.35, 2.02 → 1.85, 3.07 → 2.88, 3.52 → 3.27).

   **Why careful play saves potions.** With the harder late fights, typical play beat careful play on the floor 20 boss (85% against 73%), and the grid couldn't fit both targets on floors 15 and 20. A probe (40 seeds, each boss refought with the arriving party's potions or settings changed) found the cause in the arriving party, not its fight settings: typical play, which keeps resources in reserve from floor 15 and drinks mana potions only below 10%, reached floor 20 with 10.6 mana potions, careful play with 4.2. The bosses mostly test mana potions:

   | Floor 20 boss, first-attempt wins | Own potions | 0 potions | 4 potions | 11 potions |
   |---|---|---|---|---|
   | Careful party (4.2 on arrival) | 65–74% | 10% | 83% | 99% |
   | Typical party (10.6 on arrival) | 85–90% | 13% | 83% | 88% |

   Saving potions only in regular fights still left careful play at 5.2, because the longer elite fights used them up, so it saves them in elite fights too. Saving them from floor 1 made careful play so strong on floors 5–10 that typical play fell to 8% on the floor 10 boss, so it starts on floor 15, where typical play's own late caution starts.

   **Result (80 seeds), floors 13–25:**
   - Careful regular fights deal 38–43% of party HP, and a member falls in 2–6% of them (6% on floors 20–21 and 23–25, a little over 5%). Careful elite fights take 50–58 s and down a member 14–32% of the time (was 0–3%; accepted).
   - Typical play: 36–41% damage, falls 5–12%. Careless falls 34–48% (accepted up to 48% on floors 18–25).
   - Wipes per campaign: careful 9.3, typical 21.3, careless 71 (were 8.8, 20.3 and 50). Nobody goes Starving.
   - Boss wins: finding 6.

   **Floors 26–30** (decided 2026-12-01). After the floor 9–25 changes, careful regular fights there still dealt 29–32% and elite fights took 30–35 s, and careless play did oddly well: its Doctor spent more Faith per fight, its falls dropped to 21–27% and it rested half as often. An 80-seed probe on the farm hosts played every campaign four ways and found two causes. First, the floor 9–25 levers didn't reach floors 26–30. Second, **Purifying Light**, the Doctor's reward for the fifth boss (an area hit that also heals the whole party 8% every 12 s), is cast by every style as an attack, so careless play's emergency-only healing no longer holds it back:

   | Floors 26–30 | As before | Without Purifying Light | With test levers (damage ×1.4, elite HP ×1.5) |
   |---|---|---|---|
   | Careless: a member falls, regular fights | 21–27% | 31–35% | 45–51% |
   | Careless: party HP entering a regular fight | 82–85% | 71–74% | 76–80% |
   | Careful: regular-fight damage | 29–32% | 34–37% | 39–42% |
   | Careful: elite fight length | 30–35 s | 34–39 s | 62–70 s |
   | Floor 30 boss, first attempt (careful / typical / careless) | 81 / 29 / 11% | 16 / 6 / 0% | 58 / 14 / 10% |

   The project lead kept Purifying Light as designed. The levers were extended: monster damage ×1.35 on floors 26–28 and ×1.3 on floors 29–30 (×1.4 put careful falls at 8–10% there), elite HP ×1.3–1.4, and the floor-30 boss's damage cut to `BOSS_DMG_MULT` 4.77 (was 5.19).

   **Result (80 seeds), floors 26–30:** careful regular fights deal 38–42% and down a member in 4–6% of them, careful elite fights take 53–55 s and down a member 23–26% of the time; typical play takes 35–40% and loses a member in 7–9%; careless falls are 41–45%. The floor-30 boss: careful 76%, typical 26%, careless 16%.

   **Accepted** (the project lead, 2026-12-01): careful regular-fight falls of up to 6% on floors 20–30, and the Occultist's Mana use (careful play 63–83% per regular fight, target 40–60%).

**Resolved 2026-12-01:**

9. **Act I abilities made floors 3–5 too hard (Q-92, resolved 2026-12-01 with the values below).** *Now, after options (b), (c) and (d), three more levers, healing between fights, a floor 4–5 damage cut and boss retunes:* a member falls in 1%, 2% and 4% of careful regular fights on floors 3–5, **on target** (under 5%). Those fights take 26–30 s and deal 36–40% of party HP, so floors 4–5 are a little under the 40–50% damage target (36% and 38%). Elite fights there down a member 18–49% of the time, and careful wipes are about 9 per campaign. Typical play, which doesn't heal between fights, still loses a member in 5%, 9% and 16% of regular fights on floors 3–5 (the falls target is set for careful play). The back-row flank cut and the healing also apply on floors 6–30. There, careful falls in regular fights are 0–1% (were 2–8%), late regular fights hit softer (Q-91), and all six bosses were retuned. Floor 1, where the Soldier starts alone, is still at 8%. The steps that got here:

   *First run.* With the approved Act I abilities and AI in the simulation (2026-11-30), careful regular fights on floors 3–5 dealt 53–77% of party HP and down a member in 26–77% of them, elite fights down a member 67–99% of the time, and careful wipes rose from about 11 to 40 per campaign. Floors 6–30 are unchanged. A test with one ability group off at a time shows the cause is where the monsters attack from: hunters and ambushers come from the sides and rear, reaching the back row, and hunters go for the weakest member, usually the Occultist. Bleeding and the timed attacks add little. Careful play now beats the floor-5 boss about 90% of the time at the first attempt (was 73%).

   **Option (a) tried** (2026-11-30): careful and typical parties turn to a monster that hits the back row from a side or the rear, and hold that facing until its side is clear (`face_flankers`). It made no difference on floors 1–5 and made floors 6–30 worse: a member now falls in 10–19% of careful regular fights there (was 2–9%), elite falls rose by up to 20 points, and typical play's boss wins on floors 15–30 went from 20–49% to 16–39%. Turning only moves the problem: the monsters that were ahead end up on a side, where they can hit both rows. It was taken back out.

   **Options (b) and (d)** (2026-11-30): hunters go for the weakest member only half the time (`HUNTER_FOCUS_CHANCE` 0.5), and the floor 1–5 HP multipliers were recalibrated with the abilities on until careful regular fights take about 30 s again (×0.47, 0.41, 0.52, 0.62, 0.62; floor 5's boss keeps its HP through `BOSS_HP_MULT` 0.60). That brought fight length and damage back on target, but not falls: the damage is about right in total, but too much of it lands on the back row. A 24-seed check with hunters never focusing put falls on floors 4–5 at about 20% and 34%.

   **Option (c) and the floor-5 boss** (2026-12-01): ambushers flank only for their first attack, then come round to the party's front (`AMBUSHER_THEN_FRONT`), and hunters come from the front 60% of the time, a side 30% and the rear 10% (was a side 60%, the rear 40%; `SIM_AI_DIRECTIONS`). A 40-seed check on floors 1–5 showed that the hunters' directions are what matter: the ambusher change alone moved nothing, hunters on the brutes' 70/20/10 mix did about as well as 60/30/10, and making swarms stop spreading made no difference. Monsters ahead of the party get hit sooner, so fights on floors 3–5 got shorter (about 26 s), and floors 3–5 were recalibrated to 30 s again (×0.59, 0.69, 0.69). The floor-5 boss was then tuned with `tools/boss_grid.gd`. Its damage is very sensitive (×1.15 damage dropped careful wins from 89% to 24%), so only its HP went up: `BOSS_HP_MULT` 0.58, 1820 HP (was 1691). Falls in careful regular fights on floors 3–5 went from 14/41/59% to 10/27/45%, elite falls from 53/87/93% to 43/75/85%, and careful wipes from 22 to 16 per campaign. Fixes from the code review then moved these by a point or two (the figures above): a knockback into a monster behind the party is now a collision, Slowed doubles cooldowns only while it lasts, statuses end when a member falls, and Reflecting also covers Execution.

   **Three more levers and a boss retune** (2026-12-01, the project lead's choice; the falls target stays):
   - Hunters go for the weakest member 25% of the time (`HUNTER_FOCUS_CHANCE`, was 50%).
   - On floors 3–5, hunter and ambusher types are drawn half as often as the other types of their tier (`FLANKER_TYPE_WEIGHT` 0.5, `FLANKER_WEIGHT_FLOORS`; simulation only). Tier 2's only Act I type is a hunter, so tier 2 is unchanged.
   - A back-row member hit from a side or the rear takes 75% of the damage (`BACK_ROW_FLANK_TAKEN`). This is a combat rule (CMB-15), shared by the game and the simulation through `Rules.flank_taken`, and it applies on every floor.

   A 40-seed test with all three cut careful falls on floors 3–5 from 9/27/47% to 3/13/23%, but made every boss too easy: careful first-attempt wins rose to 85–100%. All six were retuned with `tools/boss_grid.gd`:
   - **More HP** on floors 5, 10 and 15 (`BOSS_HP_MULT` 0.58 → 0.61, 0.44 → 0.46, 0.41 → 0.48).
   - **Floor 20:** a little more of both (HP 0.40 → 0.42, `BOSS_DMG_MULT` 2.94 → 3.07).
   - **More damage** on floors 25 and 30, where more HP would push fights past 4 minutes (`BOSS_DMG_MULT` 3.20 → 3.52 and 4.51 → 5.19; floor 30's HP 0.29 → 0.28).

   **Result (80 seeds):**
   - Careful regular fights on floors 3–5: members fall in 2%, 13% and 21% (typical play 5%, 15% and 24%), and elite falls are 33%, 55% and 75%.
   - First-attempt boss wins: careful 71/73/81/75/85/83% and typical 38/30/49/25/26/40% on floors 5–30.
   - Careful wipes fell from 17 to 13 per campaign, and typical from 25 to 21.

   **Healing between fights and a floor 4–5 damage cut** (2026-12-01, the project lead's choice). A 40-seed probe of careful regular fights on floors 3–5 found:
   - no monster type stands out: falls ran 10–16% on floor 4 and 19–27% on floor 5 with any type present;
   - members who fell had entered the fight hurt, at 36–38% HP on average, and three in four started below 60%;
   - the simulated careful party never healed between fights: the Doctor healed only in combat, and the party rested (every second fight) only when someone was below 40%.

   Monster tuning alone couldn't meet the target without breaking the damage target: 20% less damage still left floor 5 at 10% falls, with damage at 33–36%. Two changes:
   - **The careful Doctor Cures between fights:** anyone below 70% HP, while she keeps a quarter of her Faith (`SIM_POLICIES` "heal_out"). It uses the same Cure as in combat (`CombatSim.cure_amount`). Typical and careless play don't.
   - **Floor 4–5 monster damage ×0.9** (`MONSTER_DMG_SCALE`).

   The floor-5 boss's HP (`BOSS_HP_MULT` 0.61 → 0.59) and the floor-15 boss's damage (`BOSS_DMG_MULT` 1.96 → 2.02) were then retuned with `tools/boss_grid.gd`. **Result (80 seeds):**
   - Careful falls on floors 3–5: 1%, 2% and 4%.
   - Careful first-attempt boss wins: 73/75/78/80/78/81%; typical: 43/25/29/29/23/25%.
   - Careful wipes: 13 → 9 per campaign.

   | Floors 1–5, careful, 24 seeds: members fall in regular fights | F1 | F2 | F3 | F4 | F5 |
   |---|---|---|---|---|---|
   | All Act I abilities and AI | 12% | 3% | 28% | 60% | 76% |
   | Generic directions and targets (abilities still on) | 7% | 0% | 7% | 13% | 31% |
   | Hunters pick random targets | 11% | 0% | 12% | 26% | 50% |
   | No bleeding | 10% | 1% | 27% | 59% | 72% |
   | No timed attacks | 8% | 3% | 30% | 63% | 77% |
   | No abilities at all (as before) | 8% | 0% | 2% | 9% | 17% |

**Decided 2026-12-01 (Q-45, Q-10, Q-93):**

10. **Acts II–VI monsters in the simulation (Q-45, approved 2026-12-01).** The drafted Act II–VI roster (`bestiary.md`) is in the simulation with its abilities and AI. The new abilities are Poisoned and Weakened on hit, shooters that reach either row, medics and stun immunity. Two other changes landed in the same runs:
    - boss floors are now 18 fights plus the boss, in about an hour (Q-10);
    - Ki strikes count as melee (Q-93).

    **First run** (40 seeds, with the Q-91 values): floors 1–10 stayed near target, but from floor 11 careful regular fights dealt 49–63% of party HP and downed a member in 8–38% of them. Elite fights took 54–79 s, and careful wipes rose from 9 to 17 per campaign. The abilities add damage on top of the Q-91 increases, which were tuned for generic monsters. Shooters hitting the back row and medics lengthening fights add the most.

    **Recalibrated** over three 40-seed passes on the farm hosts:
    - **Damage:** `MONSTER_DMG_SCALE` per floor toward about 43% careful damage (×0.9–1.15 from floor 6). Floors 26–30 were trimmed to ×0.9–0.95, because Act VI's pouncers, weakeners and ambushers lose members at lower damage.
    - **HP:** `MONSTER_HP_SCALE` toward 30-second fights (×0.84 on floor 6; ×1.23–1.62 on floors 21–30, was ×1.39–1.84).
    - **Elite HP:** `ELITE_HP_SCALE` toward about 52 s elite fights (×1.25–1.45).
    - **Bosses**, with `tools/boss_grid.gd`: more HP on floors 15, 20, 25 and 30 (`BOSS_HP_MULT` 0.53, 0.46, 0.40, 0.32), and damage ×1.30 on floor 10, ×3.37 on floor 25 and ×4.91 on floor 30. Lower monster HP had made every boss weaker.

    **Result (80 seeds):**
    - **Careful regular fights** take 28–33 s and deal 36–46% of party HP. A member falls in 0–7% of them; 8% on floor 1, as before. Floors 26–30 sit a little under 40% damage, at 36–38%.
    - **Careful elite fights** take 42–57 s.
    - **Wipes per campaign:** careful 10.1, typical 23.4, careless 71.
    - **Careless falls** are 34–51%. Floors 15 and 18–24 are 1–3 points over the 48% accepted under Q-91.
    - **Food:** nobody goes Starving; careful play is Hungry 13% of the time.
    - **Playtime:** the campaign takes 30.7 h (careful) to 31.6 h (careless). Boss floors take 64–70 minutes (Q-10).
    - **Bosses:** finding 6.

    **Review fixes (PR #12, 2026-12-01).** An ambusher's opening hit now keeps its side or rear direction, so the back row takes 75% of it (CMB-15); before, it counted as from the front. Each burst hit of a Ki strike can now be reflected (Q-93). An 80-seed re-run moved the averages by a point or less: careful falls 3%, careless 40%, careful elite fights 50 s. Careful play's first-attempt wins on the floor 15 boss fell to 67–69% in both the grid and the campaign run, so its damage was cut slightly (`BOSS_DMG_MULT` 1.85 → 1.79). **Final (80 seeds):** first-attempt boss wins on floors 5–30 are careful 73/78/76/85/73/85% and typical 35/40/38/26/16/24%, about the run-to-run noise. In the grid at ×1, careful play wins 74–84%. (`reports/` now holds finding 12's run.)

    **Off target, accepted by the project lead (2026-12-01):**
    - floor 10's typical boss rate (28–31%, target 40–60%);
    - careless play on the floor 30 boss (16–21%). It saves its ultimates for bosses and never drinks mana potions, so it reaches the last boss fully stocked;
    - careful falls of 6–7% on floors 22, 24, 26 and 29–30.

11. **Starting with basic gear (2026-12-02), tuned.** The project lead chose basic starting gear (GDD §11.1): a Dagger and Orc Warrior's Armor (10%), Cotton Wraps for the Martial Artist, a Viking Round Shield for the Soldier and the Doctor, and a Dagger only for the Occultist. Gear is assumed found `LAG_FLOORS` (2) floors after it starts dropping, so the simulation's heroes carry `STARTING_GEAR` on floors 1–2 instead of the best floor-1 weapon (1d9) and armor (42%). With monsters still sized for that found gear, careful regular fights on floors 1–2 took 40–43 s and dealt 90% of party HP.

    **Tuning (asked for by the project lead, 2026-12-02).** On floors 1–2 the model now sizes the monsters for the starting gear of the members in the simulation's party (Soldier and Doctor on floor 1, plus the Assassin on floor 2). Tier-3 HP uses their average starting-gear damage per second, and the armor cut and `armor_by_class` use their starting armor (10% instead of 28%). The weapon columns, and with them spell damage (`k_factor`), still show the expected found gear, because spells don't depend on the weapon. The simulation then set floor 1's HP multiplier to ×0.52 (was 0.47) for 30 s fights, and its monster damage to ×0.9 (`MONSTER_DMG_SCALE`). Tier-3 HP is 32 / 28 on floors 1 / 2 (was 47 / 42), and the raw hit is 1.9 / 3.2 (was 2.7 / 4.1). Floors 3–30 didn't change.

    **Result (160 seeds, farm hosts):**

    | Floors 1 / 2 | Regular s | Regular dmg | Regular falls | Elite falls | Wipes |
    |---|---|---|---|---|---|
    | Careful, found gear (before) | 30 / 31 | 44% / 41% | 8% / 0% | 51% / 5% | 5.3 / 0.2 |
    | Careful, basic gear, untuned | 40 / 43 | 90% / 90% | 29% / 7% | 74% / 64% | 11.6 / 4.1 |
    | **Careful, basic gear, tuned** | 30 / 29 | 46% / 46% | 8% / 0% | 49% / 9% | 5.9 / 0.2 |
    | Typical, tuned | 30 / 30 | 47% / 48% | 9% / 2% | 52% / 24% | 6.2 / 0.7 |
    | Careless, tuned | 30 / 30 | 49% / 51% | 17% / 22% | 76% / 71% | 8.6 / 5.2 |

    Careful play is back on target (40–50%, 30 s fights), with falls and wipes about where they were before basic gear. Wipes per campaign are careful 10.8, typical 23.3 and careless 72.3 (before basic gear: 9.7, 23.0, 69.7). Careful first-attempt boss wins are 74/75/84/75/72/75% on floors 5–30 (76% overall) and typical 46/31/48/21/23/28%. Those bosses didn't change, and the two halves of the run differ by up to 8 points on one boss (floor 30: 71% and 79%), so 80-seed boss rates move by about that much from run to run. The simulation still never finds gear on floors 1–2 (floor 1's loot comes with the next piece of work), and it leaves armor's cooldown points out of the action cooldown and never gives the Occultist her dagger's speed (Q-94). Both points are settled in finding 12: Q-94 is fixed, and from floor 2 the simulation assumes floor 1's finds (Q-95).

12. **Armor and the Occultist's weapon in the action cooldown (Q-94), floor-1 finds (Q-95), 2026-12-02.** The project lead accepted Q-94's proposal: every simulated hero's action cooldown now comes from the weapon's plus the armor's cooldown points, as §1 and the live game already had it, and the Occultist holds the Dagger (−8) on every floor. Armor points are mostly negative (light −11 to −4, medium −3 to 0, heavy +1 to +7), so simulated heroes got faster. Examples: the starting Soldier went from 1.6 s to 1.05 s, the Occultist from 2.0 s to 1.6 s, and a floor-20 Soldier in Elephant Warrior's Armor (+2) acts every 2.25 s. A GUT test checks that the simulation's floor-1 heroes match the live game's starting gear exactly. For Q-95 the project lead chose to split floors 1 and 2: only floor 1 uses the starting gear (`STARTING_GEAR_FLOORS` = 1), and from floor 2 the party wears floor 1's finds (the best floor-1 weapon and armor its classes can use).

    **Re-tune (farm hosts only).** The model now divides each member's damage by their own cooldown, so tier-3 HP rose with the faster heroes, which overshot: the first 80-seed run had careful regular fights of 31–36 s and bosses at 41–80%. Two calibration rounds set every floor's `MONSTER_HP_SCALE` (now ×0.38 on floor 2 up to ×1.52 on floor 30), `ELITE_HP_SCALE` on floors 25 and 28, and `MONSTER_DMG_SCALE` on floors 2–4 and 25–30. The code review then had the model average the armor cut over the members actually in the party on every floor (it had used all five classes from floor 2), which raised floors 2–3's raw monster hits, so their damage is cut to ×0.85 and ×0.93. Raising floors 26–30 to 40% damage doubled careful falls there (2–4% → 7–10%), so they stay at ×0.95: 37–39% damage with 4–5% falls. A 3 × 4 boss grid (40 seeds) and the 160-seed runs set `BOSS_HP_MULT` on floors 5, 15, 20 and 30 to 0.56, 0.56, 0.48 and 0.34 (were 0.59, 0.53, 0.46, 0.32).

    **Result (160 seeds):**
    - **Careful:** regular fights 30–31 s on every floor, dealing 41–49% of party HP on floors 1–25 and 37–39% on 26–30. Falls are 5% or less except floor 1 (8%, as before) and floors 24, 28 and 29 (6%). Elite fights take 46–60 s.
    - **Floors 1 / 2:** 31 / 31 s, 49% / 43% damage, falls 8% / 0%.
    - **First-attempt boss wins** on floors 5–30: careful 73/84/78/76/82/72%, 78% overall (was 74/75/84/75/72/75%); typical 31/39/41/19/22/21%; careless 0/0/0/0/0/14%. One boss moves about 5 points from run to run (finding 11).
    - **Wipes per campaign:** careful 11.7, typical 26.1, careless 76.7 (were 10.8, 23.3, 72.3).

    **Off target, for the project lead (Q-96):** typical play on the floor 5 boss (31%, target 40–60%) and the floor 20 boss (19%, target 20–40%); careless play on the floor 30 boss (14%, target 0–10%); damage on floors 26–30 (37–39%, target 40–50%), kept lower for falls; careful falls on floor 1 (8%) and floors 24, 28 and 29 (6%). The bosses are settled in finding 13; the rest moved to Q-98.

13. **Easier bosses for typical play (Q-96), recruits' gear (Q-97), 2026-12-02.** The project lead had the bosses made easier for typical play, with careful play allowed over 80% (its target is now 75% or more, `BOSS_WIN_TARGETS`). A 4 × 5 boss grid (40 seeds, HP ×0.9–1.2 by damage ×0.8–1, `reports/boss_grid.md`) set:

    | Boss | 5 | 10 | 15 | 20 | 25 | 30 |
    |---|---|---|---|---|---|---|
    | `BOSS_HP_MULT` | 0.56 → 0.50 | 0.46 | 0.56 | 0.48 → 0.43 | 0.40 | 0.34 → 0.37 |
    | `BOSS_DMG_MULT` | 1.13 | 1.30 → 1.24 | 1.79 | 2.88 | 3.37 → 3.30 | 4.91 → 4.57 |

    Boss 15 is unchanged: typical play already beat it 41% of the time. Boss 30 trades damage for HP, because on that boss more HP with less damage lifts typical play while cutting careless play (in the grid, HP ×1.1 with damage ×0.9 gave careless 13% against 24% at HP ×1).

    **Result (160 seeds), first-attempt boss wins on floors 5–30:**

    | Play style (target) | 5 | 10 | 15 | 20 | 25 | 30 | Overall |
    |---|---|---|---|---|---|---|---|
    | Careful (75% or more) | 88% | 93% | 81% | 87% | 79% | 89% | 86% (was 78%) |
    | Typical (40–60%; 20–40% from 15) | 52% | 54% | 46% | 24% | 28% | 38% | 40% (was 29%) |
    | Careless (0–10%) | 0% | 0% | 0% | 1% | 0% | 9% | 2% |

    Every eased boss's win rates are in their bands, and careless play is now in its band on floor 30 (was 14%). Boss 15's typical rate came out at 46%, over its 20–40%, with no change to it (41% in finding 12's run), so that's run-to-run noise on the easy side. Regular and elite fights are as in finding 12 within noise. Wipes per campaign: careful 10.7, typical 24.2, careless 76.9 (were 11.7, 26.1, 76.7).

    For Q-97 the project lead decided that a recruit arrives wearing the gear expected on their floor, which is what the simulation already did, so nothing in it changed. Floor 1's loot now has to cover only the floor-1 party (ITM-05).

    **Still off target, accepted by the project lead (Q-98, 2026-12-02):** typical play on boss 15 (46%, target 20–40%); damage on floors 26–30 (36–39%, target 40–50%), kept lower for falls; careful falls on floor 1 (8%), floor 29 (6%) and floors 6 and 24 (5.0–5.1%; floors 22, 25, 28 and 30 are at 4.6–4.9%); the careful fights against bosses 15 and 30 take 246 s (target 2–4 minutes; boss 30's extra HP took it from 205 s, while bosses 5 and 20 came down from 261 s and 258 s). `reports/` holds the final 160-seed run. `reports/boss_grid.md` is the calibration grid, run on the multipliers before this change and marked (✓) with careful's old 75–80% band.

**What the simulation simplifies.** Only the main abilities are modelled:
- Soldier: Shield Bash.
- Assassin: Backstab, Mark for Death, Hamstring.
- Occultist: offensive tomes, plus Fire.
- Martial Artist: Ki attacks.
- Doctor: Cure, Regenerate, Triage, Mass Cure, Defibrillate, Sanctuary, Purifying Light, Sedative Dart.
- Ultimates: all five.

The statuses modelled are stun, curse, damage over time and Wounded, plus, from the Act I monsters, Bleeding, Poisoned, Slowed, Shielded (Curl Up), Reflecting and Knocked Back. Also:
- Party level is set to the floor number.
- Each monster is a random type of its tier from its floor's act (`data/monsters.json`), with its abilities and AI: approved for all six acts (Q-45). Shooters reach either row, medics heal the most-hurt ally below 70% HP (`MEDIC_HEAL_BELOW`), and Poisoned and Weakened come from monster hits.
- Generic monsters and Act I brutes attack from front, side or rear in the assumed 70/20/10 mix. Guards come from the front. Hunters come from the front, a side or the rear 60/30/10. Ambushers make their first attack from a side (60%) or the rear (40%), then come round to the front (`AMBUSHER_THEN_FRONT`). Swarms spread over the open sides, and a pouncer lands on a side (`SIM_AI_DIRECTIONS`). Hunters go for the weakest member they can reach a quarter of the time (`HUNTER_FOCUS_CHANCE`), anyone otherwise.
- A monster's Bleeding stack takes 5% of its raw hit every 0.5 s (`MONSTER_BLEED_TICK_SHARE`). A knocked-back party hits a wall half the time (`KNOCKBACK_WALL_CHANCE`). Statuses end with the fight.
- Ki attacks count as melee (Q-93, decided 2026-12-01): Hard Shell cuts them and Reflecting can turn them back, the whole strike including its burst. Eye of the Storm still counts as a spell.
- On floors 3–5, hunter and ambusher types are drawn at half weight (`FLANKER_TYPE_WEIGHT`, Q-92). This stands in for encounter tables, which don't exist yet.
- Not modelled: Grappled (the simulated party never steps, it only turns), walking speed, Rat packs and dogs hunting with Rats (types are drawn one monster at a time), bleeding doubling when moved, and quest minibosses such as The Commander.
- The party turns to face the largest group when nothing is in front. A careful party also turns to face a boss's summoned helpers.
- Three play styles stand in for real players (§4). Real players mix them.
- After a wipe the party reloads at full strength and replays the fight against new monsters, up to 2 times (`WIPE_RETRIES`). Only the winning attempt drops food. The per-fight figures describe first attempts. A boss still lost after the replays counts as beaten so the campaign can go on.
- Time spent in fights isn't charged to hunger or fatigue. Walking time is set so a floor takes about 60 minutes in all, boss floors included.

**Still open:** these numbers depend on systems not designed yet.
- Crafting (Q-44). It's meant to cover the 5% food gap.
- Shrine revive cost: decided as 20% of the floor's earnable gold, meaning all the gold found there plus the sale value of all its loot (Q-19). It needs a gold budget and item sale prices per floor, which aren't modelled yet, so a revive costs a flat 20 gold until then.
- Monster abilities, AI and loot (Q-45). Floor bosses have the abilities in §3 (Q-88). The Act I monsters' abilities and AI are simulated (finding 9, Q-92), and so are the Acts II–VI ones (finding 10). Not simulated: Grappled, walking speed, minibosses, encounter rules (caged monsters, passive giants), loot and crafting (Q-44).
- Ammunition and revive scrolls (Q-47, Q-71). The simulated party has no ranged users, so ammunition doesn't affect it yet.

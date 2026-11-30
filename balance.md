# Balance: Base Numbers

The base numbers for this game's time model, hit and damage rolls, heroes and monsters, and fight targets. They are the anchors that let the claude-ue5 abilities be converted (Q-60).

| | |
|---|---|
| Status | **Approved by the project lead, 2026-11-29**, as the baseline for the simulation. Covers Q-11, Q-12, Q-13, Q-17, Q-25, Q-31, Q-37, Q-42, Q-43, Q-45 (numbers only) and Q-60. **§5 (survival and loot), tuned with the simulation, approved 2026-11-30 (Q-26), including mana potions restoring Mana, Faith or Ki (Q-48) and 90-minute boss floors (Q-58).** **Also decided, 2026-11-29:** recruits on floors 1–4 (Q-27); +2% hero damage per level (Q-75); Plate Knight's Sword moved to floor 14; the Occultist's exposure accepted as intended; Cure cooldown 3 s → 6 s; regular-fight damage 30% → 45% of party HP (Q-74); Dark Knight's Sword and Ursag's Horn Blade cooldown cut to +3 (Q-76); no free regeneration between fights (Q-77); rows relative to facing (Q-78); hand-wraps and knuckles (Q-79); off-hand hits without the stat modifier (Q-80); Wounded on boss attacks (Q-81); flat in-combat regeneration (Q-82) |
| Source of truth | The constants at the top of [`tools/balance_model.py`](tools/balance_model.py). The tables below are its output. To change a number, edit the constant, run `python -I tools/balance_model.py --json`, and paste the tables back in. The same run writes [`data/balance.json`](data/balance.json) for the game to load |
| Simulation | `src/sim/` (GDScript, the same code the game will use), run by `tools/run_balance_sim.gd`. Latest results: [`reports/balance_sim.md`](reports/balance_sim.md), summarised in §5 and "What the numbers show" |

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
| Mana, Faith, Ki pool | **100 + 15 per level after the first** (100 → 535) |
| Stamina pool | **100 + 2 per level after the first** (100 → 158). Costs are fixed, so more Stamina means more uses |
| Regeneration (Q-77, Q-82) | **In combat:** a flat **2 + 0.2 × key-stat mod per second** for Mana, Faith and Ki alike (2.6/s at level 1, 3.4/s at 20, 4.0/s at 30). **Out of combat:** Mana, Faith and Ki trickle back at **0.2% of the pool per second** (about 8 minutes from empty). **Resting** in a safe room refills them fully. HP never regenerates on its own: only resting, food, potions and healing restore it. Stamina regenerates 1.5/s + 0.1/s per CON mod point at all times. "In combat" lasts from the trigger until no hostile monster has been engaged or aware of the party for 5 s |
| XP | **To go from level L to L+1: 100 × L²** (Q-31). Pacing: about 18 fights per floor give 80% of a level, quests give the other 20%, so party level ≈ floor |
| Recruits | **One recruit on each of floors 1–4** (Q-27), joining at the party's level, so the party is full from floor 4. The "Party" column is the size after that floor's recruit. The simulation recruits one of each class in the order Soldier (start), Doctor, Assassin, Occultist, Martial Artist |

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

- **Tier-3 HP** = one party member's expected damage per second × 30 s × 0.9, so one member takes about 30 s to kill one tier-3. Member damage assumes about 50% extra from abilities on top of basic attacks, and counts the Doctor at 40%.
- **Tier-3 damage per hit** = **45%** of an average member's HP ÷ 4.5 hits. The "raw" column below is before the party's armor, which is what monster data stores.
- **Floor boss HP** = tier-3 HP × party size × 6 × 1.25. That's a 3-minute fight against the whole party, with room for ultimates.
- **Floor boss damage** = 2 × the party's total HP over 3 minutes, split about evenly between basic hits and boss abilities. **Boss attacks apply Wounded** (healing received −50%, GDD §8.4) (Q-81).
- **Monster XP** is a fixed amount per monster, **split among the living party members**: 4.44 × floor² for a tier-3, scaled by the tier's HP multiplier.

## 4. Fight targets (what the simulation checks)

| Target | Value |
|---|---|
| Regular fight | **20–40 s** unpaused (aim: 30 s). Encounter size: one tier-3 equivalent per party member, at most 10 enemies. Example for a full party: 2 × T3 + 3 × T2 + 3 × T1 |
| Elite or room-guard fight | 45–60 s. Budget ×1.5, including a T4 |
| Wandering-monster fight | 15–25 s. Budget ×0.6 |
| Boss fight | **2–4 minutes** (aim: 3) |
| Damage taken, regular fight | **40–50% of party HP before healing** (aim: 45%, raised from 30%). After potions and Doctor healing, the party should end with less HP than it started |
| Damage taken, boss fight | About 2× party HP before healing. Boss attacks apply Wounded. Healing, potions, Defend, Second Wind and Miracle have to close the gap |
| Caster resource use | 40–60% of the pool per regular fight. With no free regeneration between fights, the party should need a rest about every 4–6 fights, which ties into hunger (Q-26) |
| Deaths (simulation policies) | **Careful play:** no member falls in 95% of regular fights. **Careless play** (no Defend, no potions, no healing): at least one member falls in 20–30% of regular fights. This is the spec's "death can easily happen" |
| Floor pacing | About 18 fights per floor, about 1 hour per floor. Boss floors: 1.5× the fights and about 90 minutes (Q-58, §5) |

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

### Treasure: food, potions, equipment

The floor generator places loot against a **budget per floor**, not by pure chance, so supply stays steady across seeds.

| Loot | Budget |
|---|---|
| **Food** | **95 satiety per party member per floor-hour**, 5% less than a member burns. Boss floors are 90 minutes, so they get 1.5× the food. Sources: **40% monster drops** (in proportion to monster tier, so a tier-4 drops about 2.2× as much as a tier-3), **40% placed** in rooms and chests, **20% grass** (moved to placed on floors without grass). Crafting is meant to cover the gap (Q-44) |
| **Healing potions** | **1 per party member per floor**, of the best tier found 2 floors after it starts dropping |
| **Mana potions** | **1 per Mana, Faith or Ki user per floor**. A mana potion restores whichever of the three the drinker uses (Q-48) |
| **Equipment** | **6 pieces per floor**, weighted toward the newest items available. Rarity weights (Common / Uncommon / Rare / Very Rare / Legendary): floors 1–5: 85/15/0/0/0. 6–12: 40/45/15/0/0. 13–20: 15/40/35/10/0. 21–27: 0/25/40/30/5. 28–30: 0/0/35/45/20. That matches the expected rarity bonus in §2 for a party keeping its best finds |

### Floor pacing

A regular floor has **18 fights**: 11 regular, 4 elite and 3 wandering monsters. **Boss floors** (100 × 100) have 1.5× the fights (27), then the boss, and take about **90 minutes** (Q-58).

### What the simulation shows

Source: `reports/balance_sim.md`, 10 seeds per play style, 30 floors each. **Careful play** heals, drinks potions below 30% HP, snacks below 50 satiety when two rests' meals are covered, and rests at a safe room when anyone is down, someone is below 40% HP, the casters average below 25%, or the party is Tired. **Careless play** never heals or drinks potions, and rests only when Exhausted, someone is down, or someone is below 25% HP.

| Survival target | Careful | Careless |
|---|---|---|
| Rest every 4–6 fights | **5.3 fights per rest** (5.5–6.0 from floor 9), mostly from fatigue | 3.7, mostly because members fall |
| Food tight but survivable | Satiety ends each floor around **55–62** from floor 11 (lowest about 46). Hungry 13–19% of the time from floor 10, **never Starving** | Hungry 14% and **Starving 3%** of the time, mostly on floors 1–4 and 27–30 |
| Floor time about 60 / 90 minutes | 53–57 min on regular floors from floor 9 (61–71 on floors 1–8), 83–92 min on boss floors (114 on floor 5, from boss retries) | 54–85 / 85–106 min |
| Caster use 40–60% of pool per regular fight | Occultist 45–64% on regular floors from floor 11 (up to 83% on boss floors, 81–124% on floors 1–8). Doctor 12–58% from floor 9 | Similar |

The survival rules work as intended. A careful party eats nearly everything it finds and spends some time Hungry. A careless party rests more often because members keep falling, and every rest is a meal, so it rarely starves. The combat findings are in "What the numbers show" (Q-83 to Q-87).

---

## Tables (generated by `tools/balance_model.py`)

The tables assume an on-level party on each floor (level = floor), with gear found 2 floors after it starts dropping, and the floor's expected rarity.

### Heroes: offense and resources

| Floor | Lvl | Party | Prof | Key mod | Weapon (cooldown) | Rarity | Level bonus | Avg hit | Atk bonus | Pool | Stamina | Hero AC | K |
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
| 22 | 22 | 5 | +9 | +8 | d21 (2.1 s) | +3 | +42% | 31.2 | +17 | 415 | 142 | 21.4 | 1.25 |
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
| 5 | 72 | 54 | 60 | 60 | 42 |
| 10 | 132 | 99 | 110 | 110 | 77 |
| 15 | 192 | 144 | 160 | 160 | 112 |
| 20 | 252 | 189 | 210 | 210 | 147 |
| 25 | 312 | 234 | 260 | 260 | 182 |
| 30 | 372 | 279 | 310 | 310 | 217 |

HP grows in a straight line. Every floor is in `data/balance.json`.

### Monsters (tier 3)

| Floor | T3 AC | T3 atk | T3 HP | Armor cut | T3 dmg (net) | T3 dmg (raw) | T3 XP (split) | Doctor covers |
|---|---|---|---|---|---|---|---|---|
| 1 | 12 | +5 | 100 | 28% | 1.9 | 2.7 | 4 | 100% |
| 2 | 12 | +5 | 102 | 28% | 2.9 | 4.1 | 18 | 100% |
| 3 | 12 | +5 | 104 | 28% | 3.8 | 5.4 | 40 | 72% |
| 4 | 13 | +6 | 106 | 28% | 4.8 | 6.8 | 71 | 56% |
| 5 | 14 | +7 | 121 | 30% | 5.8 | 8.3 | 111 | 60% |
| 6 | 14 | +7 | 137 | 38% | 6.7 | 10.8 | 160 | 60% |
| 7 | 15 | +8 | 140 | 38% | 7.7 | 12.3 | 218 | 60% |
| 8 | 15 | +8 | 171 | 40% | 8.6 | 14.5 | 284 | 61% |
| 9 | 16 | +8 | 188 | 40% | 9.6 | 16.1 | 360 | 65% |
| 10 | 17 | +9 | 191 | 41% | 10.6 | 18.0 | 444 | 66% |
| 11 | 17 | +9 | 195 | 41% | 11.5 | 19.6 | 538 | 67% |
| 12 | 17 | +9 | 198 | 41% | 12.5 | 21.2 | 640 | 69% |
| 13 | 19 | +10 | 240 | 43% | 13.4 | 23.6 | 751 | 72% |
| 14 | 19 | +10 | 244 | 43% | 14.4 | 25.3 | 871 | 74% |
| 15 | 19 | +10 | 247 | 43% | 15.4 | 27.0 | 1000 | 75% |
| 16 | 20 | +11 | 293 | 43% | 16.3 | 28.7 | 1138 | 77% |
| 17 | 21 | +11 | 314 | 43% | 17.3 | 30.4 | 1284 | 80% |
| 18 | 21 | +11 | 319 | 48% | 18.2 | 35.3 | 1440 | 82% |
| 19 | 22 | +12 | 324 | 48% | 19.2 | 37.1 | 1604 | 84% |
| 20 | 22 | +12 | 328 | 49% | 20.2 | 39.8 | 1778 | 85% |
| 21 | 23 | +12 | 366 | 49% | 21.1 | 41.7 | 1960 | 88% |
| 22 | 24 | +13 | 371 | 49% | 22.1 | 43.6 | 2151 | 90% |
| 23 | 24 | +13 | 384 | 51% | 23.0 | 47.3 | 2351 | 92% |
| 24 | 24 | +13 | 390 | 51% | 24.0 | 49.3 | 2560 | 94% |
| 25 | 26 | +15 | 412 | 52% | 25.0 | 52.4 | 2778 | 97% |
| 26 | 26 | +15 | 418 | 52% | 25.9 | 54.5 | 3004 | 99% |
| 27 | 26 | +15 | 423 | 52% | 26.9 | 56.5 | 3240 | 100% |
| 28 | 27 | +16 | 456 | 54% | 27.8 | 60.9 | 3484 | 100% |
| 29 | 28 | +16 | 480 | 55% | 28.8 | 64.6 | 3738 | 100% |
| 30 | 28 | +16 | 486 | 56% | 29.8 | 68.4 | 4000 | 100% |

**Doctor covers** is the share of a regular fight's damage (before healing) that the Doctor can undo with **Cure alone**, limited by her Faith and Cure's 6 s cooldown. Her full kit is in finding 2 below.

### Floor bosses

| Boss floor | Party | Boss HP | Boss damage per second (raw) |
|---|---|---|---|
| 5 | 5 | 4547 | 4.6 |
| 10 | 5 | 7176 | 10.0 |
| 15 | 5 | 9281 | 15.0 |
| 20 | 5 | 12310 | 22.1 |
| 25 | 5 | 15456 | 29.1 |
| 30 | 5 | 18219 | 38.0 |

---

## What the numbers show

**Settled by the 2026-11-29 decisions:**
- **The damage curve grows** (Q-75). The average hit goes 8 → 41.9 (5.2×) and tier-3 HP 100 → 486.
- **The floor-13 jump is gone.** The biggest remaining jumps in damage per second are about +20% on floors 8, 13 and 16.
- **The slow two-handed swords are worth using** (Q-76). With +3 cooldown, Dark Knight's Sword is the best pick from floor 23 and Ursag's Horn Blade from floor 28.
- **The Occultist's exposure is accepted.**
- **No free regeneration between fights** (Q-77). Mana, Faith and Ki regenerate at the kit rates only in combat, trickle back at 0.2% of the pool per second outside it, and refill fully only when resting.
- **Wounded on boss attacks** (Q-81). Before Wounded, the Doctor's full kit could heal 159–344% of a boss fight's damage. With healing received −50% on the members bosses hit, that's about 80–225%, depending on how many are Wounded at once. Those figures assume every action goes to healing with no overhealing. The simulation decides whether boss damage also needs to rise.
- **Twin daggers fixed** (Q-80). With no stat modifier on the off-hand hit, the Assassin's twin short blades deal 78–112% of the Soldier's damage per second, before Stealth, Backstab and Execution.
- **The Martial Artist has gear** (Q-79). With hand-wraps or knuckles, she deals 103–122% of the Soldier's damage per second from floor 5 (83–91% on floors 1–4).
- **Rows are relative to facing** (Q-78). Front attacks hit the front row, side attacks anyone, rear attacks the back row. With the assumed attack mix (70% front, 20% side, 10% rear), about 18% of hits reach the back row, so the Occultist takes about 9%. Flanking is the real threat to her. A late tier-4 elite's crit does 94% of her HP, so Guarding, Shadowstep and turning to face flankers are what keep her alive.
- **Flat in-combat regeneration** (Q-82). Mana, Faith and Ki regenerate at a flat 2 + 0.2 × key-stat mod per second in combat. All-out healing now drains a Doctor in about 2.4–5 regular fights across the whole game, instead of never.

  **Why the percentage rate failed.** With free regeneration between fights gone, the kits' in-combat rates were the problem. At 2% of the pool per second, a Doctor healing flat out regains nearly everything she spends. She'd need about 110 fights to run dry on floor 9 and 8 on floor 15, and from floor 20 on she never runs out. That's because her rite costs are fixed while her pool grows 5× over the game. The 0.2% trickle and resting can't add pressure if she never drains.

   | Doctor, in-combat regeneration | F9 | F15 | F20 | F25 | F30 |
   |---|---|---|---|---|---|
   | 2% of pool per second (approved kit) | 110 fights | 8 fights | never | never | never |
   | 1% of pool per second | 3.2 | 2.4 | 3.5 | 5.3 | 8.4 |
   | **Flat 2 + 0.2 × WIS mod per second** | **5.0** | **2.4** | **3.2** | **4.2** | **5.1** |

   Each cell is the number of regular fights of all-out healing before her Faith runs out (target: 4–6). A **flat rate** keeps the drain steady across the whole game, while a percentage rate drifts as the pool grows. The same applies to the Occultist's Mana (2.5%) and the Martial Artist's Ki (2%), though their late costs grow, so they drift less. The flat rate replaced the kits' percentage passives.

**Combat findings from the simulation** (`reports/balance_sim.md`):

1. **Floors 1–5 are too hard (Q-83).** With careful play:
   - The party wipes about 7 times on floor 1 (the Soldier starts alone, then fights alongside a Doctor who mostly heals) and 6.7 times on floor 5, counting replays that fail again.
   - Regular fights on floors 1–2 take 53–63 s and deal 71–80% of party HP.
   - A member falls in 28–77% of elite fights on floors 4–8.
   - **The floor-5 boss was never beaten** in either play style.

   The boss formula assumes a full party's on-level damage, but a fresh five-member party at level 5 deals much less. Recommendation: on floors 1–5, cut monster HP to about 70% and the floor-5 boss to about 60%, then re-run.
2. **Ultimates make elite fights trivial from floor 9 (Q-84).** Elite fights drop to 4–17 s against a 45–60 s target, shorter than regular fights. Cooldowns (200–300 s) tick while exploring, so all five ultimates are ready for every elite. Recommendation: ultimate cooldowns tick only during combat, so each ultimate comes up about once every 2–3 elite fights.
3. **Late-game party damage outgrows monster HP (Q-85).** Regular fights shrink from 26 s (floor 10) to 12 s (floor 30), and damage taken from 35% to 13% of party HP (targets: 30 s, 40–50%). The model's flat 1.5× ability uplift underestimates the late multi-target spells (Meteor Storm, Singularity, Purifying Light) and Ki bursts. Boss fights on floors 10–15 run 5–6 minutes, over the 4-minute target. Recommendation: a per-floor monster HP multiplier taken from the simulation (30 s ÷ the measured regular-fight length: about ×1.15 on floor 10, ×1.2 on 15, ×1.5 on 20, ×1.75 on 25, ×2.5 on 30), then re-run.
4. **Careless play is too punishing (Q-86).** A member falls in 47% of regular fights (target 20–30%), with about 183 wipes per campaign (counting failed replays), mostly on floors 1–12. A careless party loses every boss from floor 5 to 25, even after two replays. Fixing Q-83 and Q-85 should bring this into range.
5. **Potions pile up late (Q-87).** Potion use falls from about 8 per floor (floors 3–8) to under 1 per floor after floor 21, while drops stay at 5 healing and 3 mana potions per floor. Recommendation: from floor 16, drop 1 healing potion per 2 members and keep the full supply on boss floors.

**What the simulation simplifies.** Only the main abilities are modelled:
- Soldier: Shield Bash.
- Assassin: Backstab, Mark for Death, Hamstring.
- Occultist: offensive tomes, plus Fire.
- Martial Artist: Ki attacks.
- Doctor: Cure, Regenerate, Triage, Mass Cure, Defibrillate, Sanctuary, Purifying Light, Sedative Dart.
- Ultimates: all five.

The only statuses modelled are stun, curse, damage over time and Wounded. Also:
- Party level is set to the floor number.
- Monsters attack from front, side or rear in the assumed 70/20/10 mix.
- The party turns to face the largest group.
- After a wipe the party reloads at full strength and replays the fight against new monsters, up to 2 times (`WIPE_RETRIES`). Only the winning attempt drops food. The per-fight figures describe first attempts. A boss still lost after the replays counts as beaten so the campaign can go on.
- Time spent in fights isn't charged to hunger or fatigue. Walking time is set so a floor takes about 60 or 90 minutes in all.

**Still open:** these numbers depend on systems not designed yet.
- Crafting (Q-44). It's meant to cover the 5% food gap.
- Shrine revive cost (Q-19).
- Monster abilities, AI and loot (Q-45).

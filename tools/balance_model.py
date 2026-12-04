"""Balance model for The Beautiful Dungeon Crawler.

Derives the per-floor base numbers in balance.md from a small set of constants.
Run:  python -I tools/balance_model.py            -> prints the markdown tables
      python -I tools/balance_model.py --json     -> also writes data/balance.json

Every constant here is proposed (requirements.md Q-11, Q-12, Q-13, Q-42, Q-43, Q-45, Q-60).
Change a constant, rerun, and paste the tables back into balance.md.
"""
import json
import pathlib
import sys

# ---- Item 1: time and cooldowns ---------------------------------------------
TURN_S = 2.0                 # 1 "turn" of status durations (Q-11)
BASE_ACTION_CD_S = 2.0       # every action (attack, cast, item, defend...) starts this per-character cooldown
CD_POINT = 0.025             # 1 cooldown-modifier point = 2.5% of base (Q-13)
CD_SUM_CLAMP = (-0.50, 0.50) # summed weapon + armor + potion points are clamped to +/-50%
MIN_ACTION_CD_S = 0.5        # absolute floor after Hasted/Slowed
STEP_CD_S = 0.25             # party step and turn (spec: 0.25 s animation)
ENCUMBERED_STEP_CD_S = 0.5   # any member over the weight limit: steps take twice as long (MOV-11, Q-46)

# ---- Item 2: to-hit, damage, AC ---------------------------------------------
HIT_TARGET = 0.65            # on-level key-stat attack vs a tier-3 monster
CRIT_CHANCE = 0.05           # natural 20 (spec: 5% + status)
CRIT_MULT = 2.0              # Q-37
LAG_FLOORS = 2               # gear is assumed found 2 floors after it starts dropping

DAMAGE_PER_LEVEL = 0.02      # +2% to all hero damage per level above 1 (+58% at level 30) (Q-75)

MELEE = [  # (die, first floor, cooldown points)  GDD 11.2
    (1, 1, -8), (2, 6, -7), (3, 11, -6), (4, 16, -5), (5, 21, -4), (6, 26, -3), (7, 27, -2), (8, 28, -1),
    (9, 1, 0), (10, 8, 0), (11, 16, 0), (12, 24, 0), (13, 6, 0), (14, 11, 0), (15, 16, 0), (16, 21, 0), (17, 26, 0),
    (18, 16, 1), (19, 21, 1), (20, 26, 1),
    (21, 14, 2),   # Plate Knight's Sword: moved from floor 11 to 14 (2026-11-29)
    (22, 16, 3),
    (23, 21, 3),   # Dark Knight's Sword: cooldown +4 -> +3 (2026-11-29, Q-76)
    (24, 26, 3)]   # Ursag's Horn Blade: cooldown +5 -> +3 (2026-11-29, Q-76)
# Armor: (damage taken cut %, first floor, cooldown points)  GDD 11.3. The cooldown points add to the
# weapon's in every action's cooldown (balance.md §1; in the simulation since Q-94, 2026-12-02).
LIGHT = [(10, 1, -11), (13, 3, -10), (16, 4, -9), (19, 6, -8), (22, 11, -7), (24, 16, -6), (27, 21, -5),
         (30, 26, -4), (33, 4, -11), (36, 6, -10), (39, 8, -9)]
MEDIUM = [(42, 1, -3), (45, 4, -2), (48, 6, -1), (51, 11, 0), (54, 16, 0), (57, 21, 0), (60, 26, 0)]
HEAVY = [(63, 16, 1), (66, 18, 2), (69, 21, 3), (72, 23, 4), (75, 26, 5), (78, 27, 6), (81, 28, 7)]

def rarity_bonus(f):         # expected rarity bonus added to each weapon hit
    return 0 if f <= 5 else 1 if f <= 12 else 2 if f <= 20 else 3 if f <= 27 else 4

# ---- Item 3: heroes ---------------------------------------------------------
# hp/level (spec) and the starting attribute scores (ATR-01, balance.md §3); None is the key stat, which
# starts at KEY_START. CON and DEX are the approved values; STR, INT, WIS and CHA are proposed (Q-106):
# 10-13, fitting the class, with CHA 10-11 so no class starts with a CHA modifier. "resource": Stamina, or a
# pool (Mana, Faith or Ki, CLS-03).
CLASSES = {
    "Soldier":        {"hp": 10, "str": None, "dex": 12, "con": 14, "int": 10, "wis": 11, "cha": 11, "key": "STR", "resource": "stamina", "armor": ["light", "medium", "heavy"], "row": "front"},
    "Assassin":       {"hp": 8,  "str": 12, "dex": None, "con": 12, "int": 12, "wis": 10, "cha": 11, "key": "DEX", "resource": "stamina", "armor": ["light", "medium"], "row": "front"},
    "Martial Artist": {"hp": 8,  "str": 13, "dex": 14, "con": 14, "int": 10, "wis": None, "cha": 10, "key": "WIS", "resource": "pool", "armor": ["light"], "row": "front"},
    "Doctor":         {"hp": 9,  "str": 10, "dex": 10, "con": 12, "int": 13, "wis": None, "cha": 11, "key": "WIS", "resource": "pool", "armor": ["light", "medium", "heavy"], "row": "back"},
    "Occultist":      {"hp": 7,  "str": 10, "dex": 12, "con": 10, "int": None, "wis": 12, "cha": 11, "key": "INT", "resource": "pool", "armor": [], "row": "back"},
}
ATTRIBUTES = ["str", "dex", "con", "int", "wis", "cha"]
ATTR_MAX = 30                # scores run 1-30 (ATR-01)
KEY_START = 16               # +1 every 2 levels -> 30 at level 29
# Levelling (PRG-01/02, Q-31, Q-42). XP from level L to L+1 = XP_LEVEL_BASE x L^2. Each level-up gives one
# stat point: on odd levels it goes to the key stat (key_stat() below), on even levels it's a free point the
# player places (proposed reading of Q-42, Q-106). The simulation doesn't spend free points.
XP_LEVEL_BASE = 100
LEVEL_CAP = 30
SPECIAL_RANK_LEVELS = [6, 12, 18, 24, 30]   # special-move ranks 2-6 (rank 1 at level 1, class-abilities.md)
# Ultimates (class-abilities.md, CLS-05): rank I once trained after ULTIMATE_LEVEL, II and III at these levels.
ULT_RANK_LEVELS = [18, 28]
ULT_TRAINING_XP = 1500       # XP to earn after reaching ULTIMATE_LEVEL, -5% per INT modifier point, at most halved
ULT_TRAINING_INT_CUT = 0.05
ULT_CD_CHA_CUT = 0.04        # ultimate cooldown -4% per CHA modifier point, at most halved
ULT_CUT_FLOOR = 0.5
# Flee (CMB-09): the strongest enemy's CHA modifier, by tier (proposed, Q-106; monsters have no CHA scores).
MONSTER_CHA_MOD = {1: -1, 2: 0, 3: 0, 4: 1, 5: 2}
POOL_BASE, POOL_PER_LEVEL = 100, 15      # Mana / Faith / Ki
STAMINA_BASE, STAMINA_PER_LEVEL = 100, 2
ABILITY_UPLIFT = 1.5         # abilities add ~50% over basic attacks across a fight
DOCTOR_DAMAGE_SHARE = 0.4    # the Doctor spends most actions healing
# Rows are relative to the party's facing (Q-78): attacks from the front hit the front row,
# attacks from a side hit any member, attacks from behind hit the back row.
ATTACK_DIRECTION_MIX = {"front": 0.70, "side": 0.20, "rear": 0.10}   # proposed; the simulation measures it
FRONT_ROW_SIZE, BACK_ROW_SIZE = 3, 2
FRONT_HIT_SHARE = ATTACK_DIRECTION_MIX["front"] + ATTACK_DIRECTION_MIX["side"] * FRONT_ROW_SIZE / (FRONT_ROW_SIZE + BACK_ROW_SIZE)
IN_COMBAT_REGEN_BASE = 2.0   # Mana/Faith/Ki per second in combat: base + per key-stat mod point, a flat rate (Q-82)
IN_COMBAT_REGEN_PER_MOD = 0.2
OUT_OF_COMBAT_REGEN = 0.002  # Mana/Faith/Ki per second out of combat, as a share of the pool; resting refills fully (Q-77)
ULTIMATE_LEVEL = 8            # ultimates become available at this character level (class-abilities.md)
SIM_ULT_TRAINING_LEVELS = 1   # simulation only: the 1,500 XP of training after unlocking, as about one level
STAMINA_REGEN_BASE = 1.5      # Stamina per second, at all times: base + per CON mod point
STAMINA_REGEN_PER_CON = 0.1
WOUNDED_HEALING_CUT = 0.50   # boss attacks apply Wounded: healing received -50% (Q-81)
OFFHAND_ADDS_STAT_MOD = False  # dual wielding: the off-hand hit adds no stat modifier (Q-80)

# Monster abilities (Q-45; the monster types and their abilities are in data/monsters.json)
MONSTER_BLEED_TICK_SHARE = 0.05  # a monster's Bleeding stack takes this share of its raw hit every 0.5 s
BLEED_MAX_STACKS = 3             # GDD 8.4
COLLISION_HP_PER_TILE = 0.05     # forced movement into a blocker: 5% of max HP per tile not travelled (GDD 8.4)
COLLISION_STUN_S = 0.5
KNOCKBACK_WALL_CHANCE = 0.5      # simulation only: how often a wall is right behind a knocked-back party
MEDIC_HEAL_BELOW = 0.7           # a medic monster heals an ally below this share of its max HP (Q-45, Acts II-VI)
HUNTER_FOCUS_CHANCE = 0.25       # a hunter goes for the weakest member it can reach this often, else anyone (Q-92; was 0.5)
# Simulation only (Q-92, 2026-12-01): on these floors, monster types with hunter or ambusher AI
# are drawn this much as often as the other types of their tier (a tier with only such types is unchanged).
FLANKER_TYPE_WEIGHT = 0.5
FLANKER_WEIGHT_FLOORS = [3, 4, 5]
# CMB-15 (Q-92, 2026-12-01): a back-row member hit from a side or the rear takes this share of the damage.
BACK_ROW_FLANK_TAKEN = 0.75
# Simulation only: where monsters attack from, by AI profile. "mix" = ATTACK_DIRECTION_MIX;
# swarm monsters take whichever side has the fewest monsters so far.
SIM_AI_DIRECTIONS = {
    "brute": "mix",
    "guard": {"front": 1.0, "side": 0.0, "rear": 0.0},
    "ambusher": {"front": 0.0, "side": 0.6, "rear": 0.4},
    "hunter": {"front": 0.6, "side": 0.3, "rear": 0.1},   # was side 0.6, rear 0.4 (Q-92 option c)
    "swarm": "spread",
}
AMBUSHER_THEN_FRONT = True       # an ambusher flanks for its first attack, then comes round to the front (Q-92 option c)
ACT_FLOORS = 5                   # floors per act: act I is floors 1-5 (bestiary.md)

UNARMED_GEAR = [  # (name, first floor, cooldown points, flat bonus per hit); Martial Artist only (Q-79)
    ("Cotton Wraps", 1, -1, 0), ("Leather Wraps", 6, -1, 1), ("Silk Wraps", 11, -2, 1),
    ("Kevlar Wraps", 16, -2, 1), ("Carbon-Fiber Wraps", 21, -2, 2), ("Monofilament Wraps", 26, -2, 2),
    ("Brass Knuckles", 1, 1, 1), ("Iron Knuckles", 6, 1, 2), ("Spiked Knuckles", 11, 1, 2),
    ("Steel Cestus", 16, 2, 3), ("Titanium Knuckles", 21, 2, 3), ("Shock Knuckles", 26, 2, 4)]
# Starting gear ("basic gear", decided 2026-12-02; data/party.json holds the items). Gear is assumed
# found LAG_FLOORS after it starts dropping. The party carries this on the first STARTING_GEAR_FLOORS
# floors, and floor_row sizes those floors' monsters for it. From floor 2 the party is assumed to have
# found floor 1's gear (Q-95, decided 2026-12-02: floor 1's finds are a felt power jump, and floor 2 is
# tuned for a party that picked them up). Per class: weapon die, weapon cooldown points, armor share,
# armor cooldown points, twin (two weapons), flat bonus per hit (unarmed gear).
STARTING_GEAR_FLOORS = 1
STARTING_GEAR = {
    "Soldier":        {"die": 1, "cd_pts": -8, "armor": 0.10, "armor_pts": -11, "twin": False, "flat": 0},   # Dagger, Orc Warrior's Armor, Viking Round Shield
    "Assassin":       {"die": 1, "cd_pts": -8, "armor": 0.10, "armor_pts": -11, "twin": True,  "flat": 0},   # two Daggers, Orc Warrior's Armor
    "Martial Artist": {"die": 0, "cd_pts": -1, "armor": 0.10, "armor_pts": -11, "twin": False, "flat": 0},   # Cotton Wraps (die 0: her unarmed die), Orc Warrior's Armor
    "Doctor":         {"die": 1, "cd_pts": -8, "armor": 0.10, "armor_pts": -11, "twin": False, "flat": 0},   # Dagger, Orc Warrior's Armor, Viking Round Shield
    "Occultist":      {"die": 1, "cd_pts": -8, "armor": 0.0,  "armor_pts": 0,   "twin": False, "flat": 0},   # Dagger
}
# The Occultist casts, so she holds the fastest Short Blade she may use (INV-08): the Dagger, on every floor (Q-94).
OCCULTIST_WEAPON_CD_PTS = -8

RECRUIT_FLOORS = [1, 2, 3, 4]  # one recruit found on each of floors 1-4 (decided 2026-11-29, Q-27)
# The player picks each recruit's class. The simulation assumes one of each, starting with the Soldier.
SIM_CLASS_ORDER = ["Soldier", "Doctor", "Assassin", "Occultist", "Martial Artist"]
DOCTOR_JOINS_FLOOR = ([1] + RECRUIT_FLOORS)[SIM_CLASS_ORDER.index("Doctor")]

def party_size(f):           # party size after that floor's recruit has joined
    return min(5, 1 + sum(1 for r in RECRUIT_FLOORS if r <= f))

# ---- Survival: hunger and fatigue (Q-26, approved). All rates are per minute of unpaused game time. ----
SATIETY_MAX = 100
SATIETY_START = 60              # the party wakes up hungry
SATIETY_DRAIN_PER_MIN = 100 / 60  # a full stomach empties in one floor-hour
SATIETY_PER_FOOD_WEIGHT = 10    # Bread (wt 1) = 10 satiety ... Well Done Steak (wt 10) = 100
HUNGRY_BELOW, STARVING_BELOW = 50, 25
HUNGRY_REGEN_CUT = 0.25         # Hungry: in-combat Mana/Faith/Ki and Stamina regeneration -25%
STARVING_DAMAGE_CUT = 0.15      # Starving: also -15% damage dealt, and resting restores half as much HP
FAMISHED_HP_LOSS_PER_10S = 0.01 # Famished (0): lose 1% max HP every 10 s, and can't rest
REST_MEAL_SATIETY = 20          # every rest, each member eats a meal of 20 satiety from the party's food
REST_HP_BASE, REST_HP_PER_CON_MOD = 0.60, 0.05  # rest restores 60% + 5% per CON mod of max HP
REST_DURATION_S = 20
FATIGUE_PER_MIN = 3.0
FATIGUE_PER_FIGHT = {"regular": 2.0, "wanderer": 1.0, "elite": 5.0, "miniboss": 5.0, "boss": 15.0}   # miniboss: as an elite (proposed, Q-111)
# A floor's quest miniboss, fought once there (QST-08): floor -> monster type (data/monsters.json). The Commander
# is a tier 5 (TIERS) with its own abilities. Proposed, Q-111.
SIM_MINIBOSSES = {"1": "the_commander"}
# Miniboss tuning by floor, on top of its tier's (as BOSS_HP_MULT and BOSS_DMG_MULT are for floor bosses).
MINIBOSS_HP_MULT = {"1": 0.6}
MINIBOSS_DMG_MULT = {"1": 0.9}
TIRED_AT, EXHAUSTED_AT, COLLAPSE_AT = 50, 75, 100
FATIGUE_COOLDOWN_PENALTY = {"tired": 0.10, "exhausted": 0.25, "collapsing": 0.50}
EXHAUSTED_HIT_PENALTY = -2      # Exhausted and Collapsing: -2 to hit; Collapsing: no special moves or ultimates

# ---- Floor pacing and loot (Q-26, Q-58) ----
# Every floor takes about an hour, 30 h in all (Q-10, 2026-12-01). Boss floors were 90 minutes with
# 1.5x the fights and food (Q-58); now 60 minutes, 18 fights plus the boss and 1x food.
FLOOR_MINUTES = {"regular": 60, "boss": 60}
FIGHT_MIX = {"regular": 11, "elite": 4, "wanderer": 3}   # 18 fights per floor
BOSS_FLOOR_FIGHT_SCALE = 1.0                      # boss floors: the same fights, plus the boss
SAFE_ROOM_EVERY_FIGHTS = 2                        # about one safe room per 2 fights' worth of map
# Traps (TIL-02, TIL-04; proposed, Q-110). A floor hides TRAPS_PER_FLOOR; the party spots one with d20 + its
# best DEX mod against TRAP_SPOT_DC, disarms it against TRAP_DISARM_DC, and one it walks onto takes
# TRAP_DAMAGE_SHARE of each member's max HP (half on a DEX save against TRAP_DODGE_DC, never below 1 HP).
# The simulation has no map, so TRAP_ON_PATH of a floor's traps lie on the party's way.
TRAPS_PER_FLOOR = 4
TRAP_SPOT_DC, TRAP_DISARM_DC, TRAP_DODGE_DC = 14, 13, 12
TRAP_DAMAGE_SHARE = 0.10
TRAP_ON_PATH = 0.5
FOOD_BUDGET_PER_MEMBER = 95     # satiety placed per member per floor-hour: 5% less than a member burns (crafting makes up the rest, Q-44)
SNACK_BELOW = 50                # snacking players eat a snack below this satiety (see SIM_POLICIES "snack")
SNACK_SATIETY = 10              # a snack between fights, per member
# The simulation's three play styles (balance.md §4). Every style rests when someone is down.
#   heal_scale: the Doctor's healing thresholds (1 = careful; 0 = never heals)
#   potion_hp / potion_res: drink a healing / mana potion below this share of HP / pool (0 = never)
#   potion_res_non_boss: the mana-potion share in every fight but bosses, if different (saving
#                        potions for bosses; Q-91, 2026-12-01)
#   reserves: keep a share of Mana, Faith and Ki in hand instead of spending it all
#   ults: "save" = elite and boss fights, or when someone is in danger; "ready" = whenever ready;
#         "big" = elite and boss fights only
#   defend: Defend against a boss's telegraphed Crushing Blow
#   face_adds: turn to face a boss's summoned helpers
#   sanctuary: the Doctor casts Sanctuary ahead of elite and boss damage
#   rest: rest at a safe room below these HP / caster-pool shares, or at this fatigue state
#   snack: "reserve" = snack below SNACK_BELOW if two rests' meals stay in hand; "any" = snack
#          below SNACK_BELOW while there's food; "none" = eat only when resting
#   rest_before_boss: rest at the arena's safe room if the rest rules say so
#   defib_out: the Doctor revives fallen members with Defibrillate after a fight
#   heal_out: after a fight the Doctor Cures anyone below `below` of max HP, keeping `keep` of her Faith
#             (None = no healing between fights) (Q-92, 2026-12-01)
SIM_POLICIES = {
    "careful": {"heal_scale": 1.0, "potion_hp": 0.30, "potion_res": 0.15, "reserves": True, "ults": "save",
                "defend": True, "face_adds": True, "sanctuary": True,
                "rest": {"hp_below": 0.40, "resource_below": 0.25, "fatigue": "tired"},
                "snack": "reserve", "rest_before_boss": True, "defib_out": True,
                "heal_out": {"below": 0.70, "keep": 0.25},
                # From floor 15 it saves mana potions for bosses (Q-91, 2026-12-01).
                "late": {"from_floor": 15, "potion_res_non_boss": 0.05}},
    "typical": {"heal_scale": 0.8, "potion_hp": 0.20, "potion_res": 0.10, "reserves": False, "ults": "ready",   # heals earlier (Q-90; was 0.6 / 0.15 / 0.08)
                "defend": False, "face_adds": True, "sanctuary": False,   # turns when hit from behind (Q-90)
                "rest": {"hp_below": 0.30, "resource_below": 0.10, "fatigue": "tired"},
                "snack": "any", "rest_before_boss": True, "defib_out": True, "heal_out": None,
                # More careful late (Q-90): from this floor these settings replace the ones above.
                "late": {"from_floor": 15, "ults": "save", "reserves": True}},
    # Careless heals only in emergencies, rests a little sooner and snacks when Hungry (Q-86, 2026-12-01;
    # was heal_scale 0, potion_hp 0, rest hp_below 0.25, snack "none"). Decided.
    "careless": {"heal_scale": 0.2, "potion_hp": 0.10, "potion_res": 0.0, "reserves": False, "ults": "big",
                 "defend": False, "face_adds": False, "sanctuary": False,
                 "rest": {"hp_below": 0.30, "resource_below": -1.0, "fatigue": "exhausted"},
                 "snack": "any", "rest_before_boss": False, "defib_out": False, "heal_out": None},
}
SHORT_REST_FATIGUE = 25         # a short rest (not enough food) only brings fatigue down to this
# Status-effect values the GDD leaves to "the source" when no data gives one (GDD §8.4; proposed, Q-109):
# Cursed's cut to damage dealt (the GDD's 15%), Blessed's and Hidden's bonus to hit, how long Execution's
# Hidden lasts, Focused's regeneration multiplier, Burning's damage every 0.5 s as a share of the hit that
# set it (like Bleeding's), Second Wind's HP, and how much slower a Prone party walks.
STATUS_DEFAULTS = {"curse_dealt": 0.15, "blessed_hit": 2, "hidden_hit": 5, "hidden_s": 2.0, "focused_regen": 1.5,
                   "burn_share": 0.05, "second_wind_hp": 0.4, "prone_step_mult": 2.0}
SPEED_POTION_S = 60.0   # CMB-12: how long a speed potion's cooldown points last. A placeholder: Q-35 is open
HOLD_THE_LINE_SHIELDED = 0.25   # Hold the Line III: the party is Shielded, -25% damage, for 8 s (class-abilities.md)
SHRINE_REVIVE_GOLD = 20         # a shrine revive until floors have a gold budget (PTY-08, Q-19); the simulation revives for free at a rest
DEFIB_OUT_OF_COMBAT_COST = 30   # Faith for Defibrillate out of combat (half the in-combat cost)
SIM_EST_FIGHT_S = 35            # the simulation's walking time per floor = floor minutes minus this per fight
SIM_FIGHT_BUDGET_T3 = {"regular": 1.0, "elite": 1.5, "wanderer": 0.6}   # tier-3 equivalents per alive member
WIPE_RETRIES = 2                # after a wipe the party reloads and replays the fight up to this many times
FOOD_SOURCES = {"kills": 0.4, "placed": 0.4, "grass": 0.2}
FOODS = [(1, 1), (2, 3), (3, 6), (4, 9), (5, 12), (6, 15), (7, 18), (8, 21), (9, 24), (10, 27)]  # (weight, first floor)
HEAL_POTIONS_PER_MEMBER = 1     # per floor, of the best potion tier found 2 floors after it starts dropping
LATE_HEAL_POTIONS_FROM = 16     # from this floor, regular floors drop 1 healing potion per 2 members, rounded up (Q-87)
LATE_HEAL_POTIONS_PER_MEMBER = 0.5
RESOURCE_POTIONS_PER_CASTER = 1 # per floor for each Mana, Faith or Ki user (mana potions restore any of them, Q-48)
POTION_TIERS = [(1, 0.10), (5, 0.20), (9, 0.30), (13, 0.40), (17, 0.50), (20, 0.60), (24, 0.70), (28, 0.80)]
EQUIPMENT_DROPS_PER_FLOOR = 6
RARITY_WEIGHTS = {  # floor band -> weights for Common, Uncommon, Rare, Very Rare, Legendary
    "1-5": [85, 15, 0, 0, 0], "6-12": [40, 45, 15, 0, 0], "13-20": [15, 40, 35, 10, 0],
    "21-27": [0, 25, 40, 30, 5], "28-30": [0, 0, 35, 45, 20]}
# Placed loot (LootGenerator, ITM-05; values approved 2026-12-02, Q-100). "Weighted toward the newest items": an
# item first found within the last LOOT_NEW_ITEM_FLOORS floors is LOOT_NEW_ITEM_WEIGHT times as likely.
LOOT_NEW_ITEM_FLOORS = 5
LOOT_NEW_ITEM_WEIGHT = 3
LOOT_PILE_MAX = 3               # potions and food lie in piles of 1 to this many items
LOOT_LAST_ITEM_FLOOR = 29       # no item range reaches floor 30, so it uses this floor's items (until Q-32's boss loot)
# Gold purses dropped by monsters (Q-101, proposed values): small = BASE + PER_FLOOR × floor, medium
# and large are that × MULT (floor 1: 3 / 9 / 30; floor 20: 22 / 66 / 220).
GOLD_PURSE_BASE = 2
GOLD_PURSE_PER_FLOOR = 1
GOLD_PURSE_MULT = {"small": 1, "medium": 3, "large": 10}

# ---- Item 4: fight targets --------------------------------------------------
REGULAR_FIGHT_S = 30         # unpaused seconds, full-strength encounter
# Ammunition (INV-10, GDD §11.2b; Q-105). A ranged user shoots once per base action
# cooldown through the floor's fights at their target lengths (regular 30 s, elite 45-60 s, wanderer
# 15-25 s), and the floor holds AMMO_SHARE of those shots: AMMO_CACHE_SHARE of them in placed caches,
# the rest dropped by its monsters, plus AMMO_WITH_WEAPON rounds with each ranged weapon found.
AMMO_FIGHT_S = {"regular": REGULAR_FIGHT_S, "elite": 52.5, "wanderer": 20}
AMMO_SHARE = 0.9
AMMO_SHOTS_PER_FLOOR = round(AMMO_SHARE * sum(n * AMMO_FIGHT_S[k] for k, n in FIGHT_MIX.items()) / BASE_ACTION_CD_S)
AMMO_CACHE_SHARE = 0.5
AMMO_WITH_WEAPON = [10, 20]
OVERKILL_EFF = 0.9
REGULAR_ATTRITION = 0.45     # gross share of party HP lost per regular fight, before healing (raised from 0.30, Q-74)
CURE_CD_S = 6.0              # Doctor's Cure cooldown (raised from 3 s, Q-74)
# Late healing cap (Q-90): heals that grow with level or rank stop growing here, as a share of max HP.
# Cure: 15% + 1% per level, so capped from level 15 (was 45% at level 30). Triage: 10% -> 35% by rank,
# so capped from rank 4 (level 18).
HEAL_CAPS = {"cure": 0.30, "triage": 0.25}
# What careful habits are worth (Q-90): ultimate cooldowns in seconds of combat (class-abilities.md,
# 65% of the original 240 / 200 / 300 / 220 / 300), and how long Sanctuary's -50% damage lasts (was 10 s).
ULT_COOLDOWNS = {"Soldier": 156.0, "Assassin": 130.0, "Occultist": 195.0, "Martial Artist": 143.0, "Doctor": 195.0}
SANCTUARY_S = 5.0
# First-attempt boss win targets per play style (balance.md §4, Q-89, Q-90). Typical play's target
# is lower from late_from_floor on.
# Careful play has no upper limit since Q-96 (2026-12-02; was 0.75-0.80).
BOSS_WIN_TARGETS = {"careful": [0.75, 1.0], "typical": [0.40, 0.60], "typical_late": [0.20, 0.40],
                    "careless": [0.0, 0.10],   # was 0.10-0.25 (Q-86, 2026-12-01)
                    # The lower target starts where typical play turns careful, so the two can't drift.
                    "late_from_floor": SIM_POLICIES["typical"]["late"]["from_floor"]}
HITS_PER_T3 = 4.5            # a T3 lives ~15 s on average: 7.5 attacks x 60% hit
MONSTER_HIT_TARGET = 0.60    # T3 monster vs average hero AC
BOSS_FIGHT_S = 180
BOSS_HP_ALLOWANCE = 1.25     # room for ultimates and burst
BOSS_GROSS_ATTRITION = 2.0   # boss deals 2x party HP over the fight; healing must cover the gap

# Per-floor monster HP multiplier (Q-83, Q-85), calibrated with the simulation so a careful party's
# regular fights take about REGULAR_FIGHT_S on every floor. Applies to all monsters and to bosses.
# Floors 1-5 recalibrated with the Act I abilities and Q-92 options (b)-(d) on (were 0.51, 0.45, 0.64, 0.77, 0.85).
# Floor 1 0.47 -> 0.52 once floors 1-2 were sized for the starting gear (balance.md finding 11, 2026-12-02).
# Floors 6-30 recalibrated with the proposed Act II-VI abilities on (Q-45, 2026-12-01; floors 21-30 were
# 1.39-1.84). All floors recalibrated once the simulation counted armor in the action cooldown (Q-94,
# 2026-12-02, balance.md finding 12).
# Monster damage tuning by floor (any floor not listed: 1.0). Floors 4-5 cut to bring careful falls
# under 5% (Q-92, 2026-12-01). Floors 13-30 raised so careful regular fights deal about 40-45% of party
# HP (Q-91, 2026-12-01; were 1.0, about 28-35%), then retuned from floor 6 with the Act II-VI abilities
# on (Q-45, 2026-12-01; were x1.25-1.45 on floors 13-30). Floor 1 cut by 10% once its monsters were
# sized for the starting gear (balance.md finding 11, 2026-12-02). Recalibrated once the simulation counted
# armor in the action cooldown (Q-94, 2026-12-02, finding 12): floors 26-30 stay a little under 40% so careful
# falls stay near 5%; floors 2-3 cut once their armor cut counted only the members in the party. Applies to every monster on the floor, not to the boss's own damage.
MONSTER_DMG_SCALE = {1: 0.9, 2: 0.85, 3: 0.93, 4: 0.95, 5: 0.9, 6: 1.05, 11: 0.9, 12: 0.9, 13: 0.95, 14: 0.95, 16: 1.1,
                     17: 1.05, 18: 1.15, 19: 1.1, 20: 1.1, 21: 1.05, 22: 1.1, 23: 1.05, 24: 1.1,
                     25: 1.02, 26: 0.95, 27: 0.95, 28: 0.95, 29: 0.95, 30: 0.95}
# Elite fights: HP multiplier for every monster in an elite fight (any floor not listed: 1.0), so
# careful elite fights last about 45-60 s (Q-91, 2026-12-01; were 26-36 s from floor 9). Recalibrated
# with the Act II-VI abilities on (Q-45, 2026-12-01), and for Q-94 (2026-12-02; floors 25 and 28 were 1.35).
ELITE_HP_SCALE = {9: 1.4, 10: 1.3, 11: 1.25, 12: 1.35, 13: 1.35, 14: 1.35, 15: 1.25, 16: 1.25, 17: 1.3,
                  18: 1.35, 19: 1.35, 20: 1.35, 21: 1.35, 22: 1.45, 23: 1.4, 24: 1.4, 25: 1.49,
                  26: 1.3, 27: 1.4, 28: 1.5, 29: 1.4, 30: 1.4}
MONSTER_HP_SCALE = [0.52, 0.38, 0.55, 0.65, 0.69, 0.79, 0.88, 0.89, 0.95, 0.96, 0.97, 0.99, 1.0, 1.01, 1.01, 1.04, 1.05, 1.1, 1.12, 1.13, 1.14, 1.16, 1.18, 1.21, 1.19, 1.39, 1.41, 1.44, 1.48, 1.52]   # index 0 = floor 1

# Per-boss tuning (balance.md §4 boss targets), calibrated with tools/boss_grid.gd.
# All six retuned with tools/boss_grid.gd after the back row started taking less from flank hits
# (Q-92, 2026-12-01; were HP 0.58, 0.44, 0.41, 0.4, 0.35, 0.29 and damage 1.13, 1.41, 1.96, 2.94, 3.2, 4.51).
# Floors 10-25 damage retuned for the harder late fights and careful play's potion saving (Q-91,
# 2026-12-01; were 1.41, 2.02, 3.07, 3.52). Floors 10-30 retuned again for the Act II-VI monsters
# (Q-45, 2026-12-01; HP was 0.48, 0.42, 0.35, 0.28 on floors 15-30, damage 1.35, 3.27, 4.77 on floors 10, 25, 30).
# HP on floors 5, 15, 20 and 30 retuned once the simulation counted armor in the action cooldown (Q-94,
# 2026-12-02; were 0.59, 0.53, 0.46, 0.32).
# Bosses 5, 10, 20, 25 and 30 eased for typical play (Q-96, 2026-12-02: careful play may go over 80%):
# HP on floors 5, 20 and 30 were 0.56, 0.48, 0.34, damage on floors 10, 25 and 30 were 1.30, 3.37, 4.91.
# Floor 30 trades damage for HP, which lifts typical play but keeps careless play down.
BOSS_HP_MULT = {5: 0.50, 10: 0.46, 15: 0.56, 20: 0.43, 25: 0.40, 30: 0.37}
BOSS_DMG_MULT = {5: 1.13, 10: 1.24, 15: 1.79, 20: 2.88, 25: 3.30, 30: 4.80}   # floor 15: 1.85 -> 1.79 after the PR #12 review fixes
# Floor 30: 4.57 -> 4.80 (x1.05, boss grid 2026-12-03) once the simulation modelled the rank III ultimates' status parts (Q-109).
# How a boss's damage budget is split (Q-88). The shares add up to 1. Mostly burst (Crushing Blow)
# rather than steady damage, so late healing matters less (Q-90; was 0.4 / 0.3 / 0.3).
BOSS_DAMAGE_SPLIT = {"basic": 0.3, "area": 0.1, "slam": 0.6}
BOSS_AREA_EVERY_S = 6        # area attack on the whole party
# Crushing Blow: telegraphed for windup_s, then hits the whole party. Defending members take
# defend_cut less. 0: Defend doesn't help, so the burst hurts every play style alike (Q-90; was 0.75).
BOSS_SLAM = {"every_s": 30, "windup_s": 3.0, "defend_cut": 0.0}
# Summoned helpers: arrive from a side or the rear, so a party that keeps facing the boss takes
# their hits on whichever row they reach. Their damage comes on top of the boss's budget.
BOSS_ADDS = {"every_s": 45, "first_s": 20, "count": 2, "tier": 1, "max_alive": 2}   # no new helpers while max_alive are up
FIGHTS_PER_FLOOR = 18
XP_FROM_FIGHTS = 0.8         # the rest comes from quests

TIERS = {  # hp, damage, attack bonus, AC adjustments by tier (bestiary.md)
    1: {"hp": 0.35, "dmg": 0.5, "atk": -2, "ac": -2},
    2: {"hp": 0.65, "dmg": 0.8, "atk": -1, "ac": -1},
    3: {"hp": 1.0,  "dmg": 1.0, "atk": 0,  "ac": 0},
    4: {"hp": 2.2,  "dmg": 1.5, "atk": 1,  "ac": 1},
    5: {"hp": 6.0,  "dmg": 2.0, "atk": 2,  "ac": 2},   # miniboss; floor bosses use the boss formula
}

# ---------------------------------------------------------------------------
def mod(score): return (score - 10) // 2
def prof(level): return 2 + (level - 1) // 3
def key_stat(level): return min(30, KEY_START + (level - 1) // 2)
def action_cd(points):
    """An action's cooldown from the summed weapon + armor cooldown points (Rules.gear_cooldown)."""
    return BASE_ACTION_CD_S * (1 + max(CD_SUM_CLAMP[0], min(CD_SUM_CLAMP[1], CD_POINT * points)))

def best_armor(c, f):
    """(cut, cooldown points) of the found armor with the most protection the class can wear."""
    cutoff = max(1, f - LAG_FLOORS)
    pick = (0, 0)
    for kind, table in (("light", LIGHT), ("medium", MEDIUM), ("heavy", HEAVY)):
        if kind in c["armor"]:
            for pct, start, pts in table:
                if start <= cutoff and pct > pick[0]:
                    pick = (pct, pts)
    return pick[0] / 100, pick[1]

def best_weapon(f, km, armor_pts):
    """The found melee weapon with the best damage per second (die, rarity, level bonus, and the action
    cooldown from its points plus the wearer's armor points). Returns (die, hit, cooldown points)."""
    cutoff = max(1, f - LAG_FLOORS)
    level_mult = 1 + DAMAGE_PER_LEVEL * (f - 1)
    pick = None
    for die, start, cd_pts in MELEE:
        if start > cutoff:
            continue
        hit = ((die + 1) / 2 + km + rarity_bonus(f)) * level_mult
        if pick is None or hit / action_cd(cd_pts + armor_pts) > pick[1] / action_cd(pick[2] + armor_pts):
            pick = (die, hit, cd_pts)
    return pick

def on_starting_gear(f):     # nothing found yet: the party still carries its starting gear
    return f <= STARTING_GEAR_FLOORS

def sim_party(f):            # the classes in the simulation's party on floor f (SIM_CLASS_ORDER)
    return SIM_CLASS_ORDER[:party_size(f)]

def starting_gear_dps(f, km):
    """The party's average basic-attack damage per second with its starting gear (STARTING_GEAR)."""
    level_mult = 1 + DAMAGE_PER_LEVEL * (f - 1)
    rates = []
    for g in (STARTING_GEAR[name] for name in sim_party(f)):
        die = g["die"] or 6 + int(0.6 * f)   # 0: the Martial Artist's unarmed die (Rules.unarmed_die)
        hit = (die + 1) / 2 + km + g["flat"]
        if g["twin"]:
            hit += (die + 1) / 2 + (km if OFFHAND_ADDS_STAT_MOD else 0)
        rates.append(hit * level_mult / action_cd(g["cd_pts"] + g["armor_pts"]))
    return sum(rates) / len(rates)

def floor_row(f):
    L = f
    km = mod(key_stat(L))
    found_armor = {name: best_armor(c, f) for name, c in CLASSES.items()}
    # The expected weapon is the Soldier's pick (the simulation's Soldier holds it).
    die, avg_hit, weapon_pts = best_weapon(f, km, found_armor["Soldier"][1])
    weapon_cd = action_cd(weapon_pts)   # the weapon alone, for the table
    bonus = prof(L) + km
    t3_ac = round(bonus + 20 * (1 - HIT_TARGET))           # gives HIT_TARGET by construction
    per_action = (HIT_TARGET + CRIT_CHANCE * (CRIT_MULT - 1)) * avg_hit
    class_factor = (4 + DOCTOR_DAMAGE_SHARE) / 5
    # Each member acts at the cooldown of the expected weapon plus their own armor's points (the Occultist
    # with her Dagger), averaged over the classes (Q-94). An approximation: the simulation's Doctor, Assassin
    # and Martial Artist pick their own weapons, and MONSTER_HP_SCALE absorbs the difference.
    member_cd = sum(action_cd((OCCULTIST_WEAPON_CD_PTS if n == "Occultist" else weapon_pts) + found_armor[n][1])
                    for n in CLASSES) / len(CLASSES)
    member_dps = per_action * ABILITY_UPLIFT * class_factor / member_cd
    # The weapon columns stay the expected found gear (spells scale with avg_hit through k_factor),
    # but on the starting-gear floors the monsters are sized for the gear the party actually carries.
    if on_starting_gear(f):
        member_dps *= starting_gear_dps(f, km) / (avg_hit / member_cd)
    t3_hp = member_dps * REGULAR_FIGHT_S * OVERKILL_EFF * MONSTER_HP_SCALE[f - 1]

    hp = {}
    dexmods = []
    for name, c in CLASSES.items():
        hp[name] = (c["hp"] + mod(c["con"])) * (L + 1)
        dexmods.append(km if c["dex"] is None else mod(c["dex"]))
    avg_member_hp = sum(hp.values()) / len(hp)
    hero_ac = 10 + sum(dexmods) / len(dexmods) + prof(L)
    t3_atk = round(hero_ac - 20 * (1 - MONSTER_HIT_TARGET))

    if on_starting_gear(f):
        armor_by_class = {name: STARTING_GEAR[name]["armor"] for name in CLASSES}
        armor_pts = {name: STARTING_GEAR[name]["armor_pts"] for name in CLASSES}
    else:
        armor_by_class = {name: found_armor[name][0] for name in CLASSES}
        armor_pts = {name: found_armor[name][1] for name in CLASSES}
    members = sim_party(f)   # the armor cut is averaged over the members actually in the party
    front = [armor_by_class[n] for n in members if CLASSES[n]["row"] == "front"]
    back = [armor_by_class[n] for n in members if CLASSES[n]["row"] == "back"]
    reduction = FRONT_HIT_SHARE * sum(front) / len(front) + (1 - FRONT_HIT_SHARE) * sum(back) / len(back)

    t3_net = REGULAR_ATTRITION * avg_member_hp / HITS_PER_T3
    t3_net *= MONSTER_DMG_SCALE.get(f, 1.0)
    t3_raw = t3_net / (1 - reduction)
    p = party_size(f)
    # A fight holds `party` T3-equivalents, and each monster's XP is split across the party,
    # so XP per T3 doesn't depend on party size.
    xp_t3 = 100 * L * L * XP_FROM_FIGHTS / FIGHTS_PER_FLOOR
    # Healing check: share of a regular fight's gross damage the Doctor can undo with Cure alone.
    cure_pct = min(HEAL_CAPS["cure"], 0.15 + 0.01 * L)
    cure_hp = cure_pct * avg_member_hp + km
    pool = POOL_BASE + POOL_PER_LEVEL * (L - 1)
    regen_per_s = IN_COMBAT_REGEN_BASE + IN_COMBAT_REGEN_PER_MOD * km
    faith_for_fight = pool + regen_per_s * REGULAR_FIGHT_S
    casts = min(REGULAR_FIGHT_S / CURE_CD_S, faith_for_fight / 10)  # Cure: 10 Faith
    incoming = REGULAR_ATTRITION * avg_member_hp * p
    doctor_cover = min(1.0, casts * cure_hp / incoming) if f >= DOCTOR_JOINS_FLOOR else 0.0
    party_hp = avg_member_hp * p
    return {
        "floor": f, "level": L, "party": p, "prof": prof(L), "key_mod": km, "weapon_die": die,
        "rarity": rarity_bonus(f), "level_bonus": round(DAMAGE_PER_LEVEL * (L - 1), 2), "weapon_cd": round(weapon_cd, 2),
        "weapon_cd_pts": weapon_pts, "armor_cd_pts_by_class": armor_pts,
        "avg_hit": round(avg_hit, 1), "attack_bonus": bonus,
        "pool": POOL_BASE + POOL_PER_LEVEL * (L - 1), "stamina": STAMINA_BASE + STAMINA_PER_LEVEL * (L - 1),
        "regen_in_combat": round(IN_COMBAT_REGEN_BASE + IN_COMBAT_REGEN_PER_MOD * km, 2),
        "hp": hp, "hero_ac": round(hero_ac, 1), "armor_by_class": armor_by_class,
        "potion_heal": max(pct for start, pct in POTION_TIERS if start <= max(1, f - LAG_FLOORS)),
        "t3_ac": t3_ac, "t3_atk": t3_atk, "t3_hp": round(t3_hp), "t3_dmg_net": round(t3_net, 1),
        "armor_reduction": round(reduction, 2), "t3_dmg_raw": round(t3_raw, 1), "xp_t3": round(xp_t3, 1),
        "k_factor": round(avg_hit / 25, 3), "doctor_cover": round(doctor_cover, 2),
        "hp_scale": MONSTER_HP_SCALE[f - 1], "elite_hp_scale": ELITE_HP_SCALE.get(f, 1.0),
        "boss_hp": round(t3_hp * p * (BOSS_FIGHT_S / REGULAR_FIGHT_S) * BOSS_HP_ALLOWANCE * BOSS_HP_MULT[f]) if f % 5 == 0 else None,
        "boss_dps_raw": round(BOSS_GROSS_ATTRITION * party_hp / BOSS_FIGHT_S / (1 - reduction) * BOSS_DMG_MULT[f], 1) if f % 5 == 0 else None,
    }

def main():
    rows = [floor_row(f) for f in range(1, 31)]
    out = []
    out.append("| Floor | Lvl | Party | Prof | Key mod | Weapon (cooldown without armor) | Rarity | Level bonus | Avg hit | Atk bonus | Pool | Stamina | Hero AC | K |")
    out.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        out.append(f"| {r['floor']} | {r['level']} | {r['party']} | +{r['prof']} | +{r['key_mod']} | d{r['weapon_die']} ({r['weapon_cd']} s) | +{r['rarity']} | +{int(round(r['level_bonus']*100))}% | {r['avg_hit']} | +{r['attack_bonus']} | {r['pool']} | {r['stamina']} | {r['hero_ac']} | {r['k_factor']} |")
    out.append("")
    out.append("| Floor | Soldier | Assassin | Martial Artist | Doctor | Occultist |")
    out.append("|---|---|---|---|---|---|")
    for r in rows:
        h = r["hp"]
        out.append(f"| {r['floor']} | {h['Soldier']} | {h['Assassin']} | {h['Martial Artist']} | {h['Doctor']} | {h['Occultist']} |")
    out.append("")
    out.append("| Floor | T3 AC | T3 atk | T3 HP | Armor cut | T3 dmg (net) | T3 dmg (raw) | T3 XP (split) | Doctor covers |")
    out.append("|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        cover = f"{int(r['doctor_cover']*100)}%" if r['floor'] >= DOCTOR_JOINS_FLOOR else "n/a"
        out.append(f"| {r['floor']} | {r['t3_ac']} | +{r['t3_atk']} | {r['t3_hp']} | {int(r['armor_reduction']*100)}% | {r['t3_dmg_net']} | {r['t3_dmg_raw']} | {round(r['xp_t3'])} | {cover} |")
    out.append("")
    out.append("| Boss floor | Party | Boss HP | Boss damage per second (raw) |")
    out.append("|---|---|---|---|")
    for r in rows:
        if r["boss_hp"]:
            out.append(f"| {r['floor']} | {r['party']} | {r['boss_hp']} | {r['boss_dps_raw']} |")
    print("\n".join(out))
    if "--json" in sys.argv:
        path = pathlib.Path(__file__).resolve().parent.parent / "data" / "balance.json"
        path.parent.mkdir(exist_ok=True)
        constants = {k: v for k, v in globals().items() if k.isupper()}
        path.write_text(json.dumps({"constants": constants, "floors": rows}, indent=1), encoding="utf-8")

if __name__ == "__main__":
    main()

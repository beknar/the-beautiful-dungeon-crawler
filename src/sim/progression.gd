class_name Progression
extends RefCounted
## Attributes, XP and levelling (ATR-01, PRG-01, PRG-02, CLS-05; GDD §7.3–7.4, class-abilities.md), shared by
## the live game and the balance simulation. Numbers come from data/balance.json (tools/balance_model.py).
##
## - Scores: STR, DEX, CON, INT, WIS, CHA, 1–30. A class starts with CLASSES' scores and its key stat at
##   KEY_START (balance.md §3). The modifier formula is Rules.mod (ATR-02).
## - Level L to L+1 takes XP_LEVEL_BASE × L² XP (Q-31). Each level-up gives one stat point: on odd levels
##   it goes to the key stat (so the key stat is 30 at level 29), on even levels it's a free point the
##   player places (proposed reading of Q-42, Q-106). HP, pools and proficiency come from the level.
## - Kills give XP: the floor's XP for a tier-3 monster (`xp_t3`, sized so ~18 fights give 80% of a level)
##   times the tier's HP weight, split among the conscious members (balance.md §3).
## - Special moves rank up at SPECIAL_RANK_LEVELS. Ultimates unlock at ULTIMATE_LEVEL, then train for
##   ULT_TRAINING_XP (less with INT), with ranks II and III at ULT_RANK_LEVELS; their cooldown is cut by
##   CHA (class-abilities.md, "Rules for all ultimates").

const ATTRS: Array[String] = ["str", "dex", "con", "int", "wis", "cha"]
const NAMES := {"str": "STR", "dex": "DEX", "con": "CON", "int": "INT", "wis": "WIS", "cha": "CHA"}


## The class's key attribute ("str", "dex", "int" or "wis").
static func key_attr(balance: BalanceData, cls: String) -> String:
	return String(balance.c("CLASSES")[cls]["key"]).to_lower()


## The key stat's score at a level with no free points spent on it: KEY_START, +1 every 2 levels.
static func key_score(balance: BalanceData, level: int) -> int:
	@warning_ignore("integer_division")
	return mini(int(balance.c("ATTR_MAX")), int(balance.c("KEY_START")) + (level - 1) / 2)


## A class's scores at a level, with no free points placed (what the balance simulation assumes).
static func attrs_at(balance: BalanceData, cls: String, level: int) -> Dictionary:
	var cdef: Dictionary = balance.c("CLASSES")[cls]
	var out := {}
	for a in ATTRS:
		out[a] = key_score(balance, level) if cdef[a] == null else int(cdef[a])
	return out


static func attr_mod(h: CombatSim.Hero, a: String) -> int:
	return Rules.mod(int(h.attrs.get(a, 10)))


## Sets h's level-derived stats from its level and scores (before gear): the modifiers, attack bonus
## (proficiency + key mod), AC (10 + DEX mod + proficiency), max HP ((class HP + CON mod) × (level + 1)),
## and the Mana/Faith/Ki pool or Stamina. The same numbers as the balance table's row for that level
## when no free points are placed.
## `dex_bonus`: a Dexterity ring's share added to the DEX score (GDD §11.4, INV-09), at most ATTR_MAX.
static func derive(balance: BalanceData, h: CombatSim.Hero, dex_bonus := 0.0) -> void:
	var row := balance.row(h.level)
	var cdef: Dictionary = balance.c("CLASSES")[h.cls]
	var dex := mini(int(balance.c("ATTR_MAX")), floori(int(h.attrs.get("dex", 10)) * (1.0 + dex_bonus)))
	var key := key_attr(balance, h.cls)
	h.key_mod = Rules.mod(dex) if key == "dex" else attr_mod(h, key)
	h.con_mod = attr_mod(h, "con")
	h.dex_mod = Rules.mod(dex)
	var prof := int(row["prof"])
	h.atk = prof + h.key_mod
	h.ac = 10.0 + h.dex_mod + prof
	h.max_hp = float((int(cdef["hp"]) + h.con_mod) * (h.level + 1))
	if h.cls in ["Doctor", "Occultist", "Martial Artist"]:
		h.pool_max = float(row["pool"])
	if h.cls in ["Soldier", "Assassin"]:
		h.stamina_max = float(row["stamina"])


## XP needed to go from `level` to the next (Q-31); 0 at the level cap.
static func xp_to_next(balance: BalanceData, level: int) -> float:
	if level >= int(balance.c("LEVEL_CAP")):
		return 0.0
	return float(balance.c("XP_LEVEL_BASE")) * level * level


## The XP a monster of `tier` gives on floor f, before it's split among the party (balance.md §3).
static func kill_xp(balance: BalanceData, f: int, tier: int) -> float:
	return float(balance.row(f)["xp_t3"]) * float(balance.tier(tier)["hp"])


## Adds XP to h and levels it up as often as it covers (stats aren't re-derived here: the caller does
## that, keeping gear and HP shares). Returns how many levels it gained.
static func gain_xp(balance: BalanceData, h: CombatSim.Hero, amount: float) -> int:
	var was := h.level
	var gained := 0
	h.xp += amount
	while xp_to_next(balance, h.level) > 0.0 and h.xp >= xp_to_next(balance, h.level):
		h.xp -= xp_to_next(balance, h.level)
		level_up(balance, h)
		gained += 1
	if xp_to_next(balance, h.level) == 0.0:
		h.xp = 0.0
	var unlock := int(balance.c("ULTIMATE_LEVEL"))
	if was >= unlock:
		h.ult_train += amount   # training the ultimate (class-abilities.md)
	elif h.level >= unlock:
		h.ult_train += h.xp     # what was earned since reaching the unlock level
	return gained


## One level up: the level's stat point goes to the key stat on odd levels, or is a free point.
static func level_up(balance: BalanceData, h: CombatSim.Hero) -> void:
	h.level += 1
	var key := key_attr(balance, h.cls)
	if h.level % 2 == 1 and int(h.attrs[key]) < int(balance.c("ATTR_MAX")):
		h.attrs[key] = int(h.attrs[key]) + 1
	else:
		h.free_points += 1


## Why h can't place a free point in `a` now, or "".
static func spend_block(balance: BalanceData, h: CombatSim.Hero, a: String) -> String:
	if h.free_points <= 0:
		return "No points to place"
	if int(h.attrs.get(a, 0)) >= int(balance.c("ATTR_MAX")):
		return "%s is at its maximum" % NAMES[a]
	return ""


## Places one of h's free points in `a`. The caller re-derives h's stats. Returns false if it can't.
static func spend_point(balance: BalanceData, h: CombatSim.Hero, a: String) -> bool:
	if spend_block(balance, h, a) != "":
		return false
	h.attrs[a] = int(h.attrs[a]) + 1
	h.free_points -= 1
	return true


## Special-move rank at a level: 1, +1 at each of SPECIAL_RANK_LEVELS (class-abilities.md, proposed).
static func special_rank(balance: BalanceData, level: int) -> int:
	var r := 1
	for t in balance.c("SPECIAL_RANK_LEVELS"):
		if level >= int(t):
			r += 1
	return r


## An ability value at a rank: a number, or [rank 1, rank 6] read in a straight line between them.
static func at_rank(v: Variant, rank: int, ranks := 6) -> float:
	if v is Array:
		var a: Array = v
		if a.size() == 2:
			return lerpf(float(a[0]), float(a[1]), float(clampi(rank, 1, ranks) - 1) / float(ranks - 1))
		return float(a[clampi(rank, 1, a.size()) - 1])   # one value per rank
	return float(v)


## XP h has to earn after reaching ULTIMATE_LEVEL before the ultimate is usable: ULT_TRAINING_XP, −5% per
## INT modifier point, at most halved.
static func ult_training_need(balance: BalanceData, h: CombatSim.Hero) -> float:
	var cut := float(balance.c("ULT_TRAINING_INT_CUT")) * maxi(0, attr_mod(h, "int"))
	return float(balance.c("ULT_TRAINING_XP")) * maxf(float(balance.c("ULT_CUT_FLOOR")), 1.0 - cut)


## The ultimate's rank: 0 before it's unlocked and trained, then I, II at 18 and III at 28.
static func ult_rank(balance: BalanceData, h: CombatSim.Hero) -> int:
	if h.level < int(balance.c("ULTIMATE_LEVEL")) or h.ult_train < ult_training_need(balance, h):
		return 0
	var r := 1
	for t in balance.c("ULT_RANK_LEVELS"):
		if h.level >= int(t):
			r += 1
	return r


## The class's ultimate cooldown in seconds of combat (ULT_COOLDOWNS, Q-90), −4% per CHA modifier
## point, at most halved.
static func ult_cooldown(balance: BalanceData, cls: String, cha_mod: int) -> float:
	var cut := float(balance.c("ULT_CD_CHA_CUT")) * maxi(0, cha_mod)
	return float(balance.c("ULT_COOLDOWNS")[cls]) * maxf(float(balance.c("ULT_CUT_FLOOR")), 1.0 - cut)


## A monster's CHA modifier for Flee (CMB-09): by tier (MONSTER_CHA_MOD, proposed).
static func monster_cha_mod(balance: BalanceData, tier: int) -> int:
	return int((balance.c("MONSTER_CHA_MOD") as Dictionary).get(str(tier), 0))


## Fills in what a hero saved before attributes lacks: the class's scores at its level.
static func restore(balance: BalanceData, h: CombatSim.Hero) -> void:
	if h.attrs.is_empty():
		h.attrs = attrs_at(balance, h.cls, h.level)

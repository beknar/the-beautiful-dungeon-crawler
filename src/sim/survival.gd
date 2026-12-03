class_name Survival
extends RefCounted
## Hunger, fatigue and rest (SRV-01, SRV-03, SRV-04, SRV-07, SRV-08; GDD §9, balance.md §5), shared by
## the live game and the balance simulation. Numbers come from data/balance.json.
##
## - Satiety (0–100) drains SATIETY_DRAIN_PER_MIN, fatigue rises FATIGUE_PER_MIN, over unpaused time; a
##   fight adds FATIGUE_PER_FIGHT for its kind.
## - Hungry (< 50): in-combat regeneration −25%. Starving (< 25): also −15% damage, and rests heal half.
##   Famished (0): −1% max HP every 10 s (never below 1 HP), and no resting without food.
## - Tired (50): cooldowns +10%. Exhausted (75): +25% and −2 to hit. Collapsing (100): +50%, −2 to hit,
##   and no special moves or ultimates.
## - A rest: each member eats a REST_MEAL_SATIETY meal, then heals REST_HP_BASE + REST_HP_PER_CON_MOD per CON
##   mod of max HP (half on a short rest or while Starving), refills Mana, Faith, Ki and Stamina, and
##   clears fatigue (to SHORT_REST_FATIGUE on a short rest) and Poisoned.


static func drained(balance: BalanceData, satiety: float, seconds: float) -> float:
	var drain := float(balance.c("SATIETY_DRAIN_PER_MIN")) / 60.0 * seconds
	return maxf(0.0, satiety - drain)


static func fatigued(balance: BalanceData, fatigue: float, seconds: float) -> float:
	return fatigue + float(balance.c("FATIGUE_PER_MIN")) / 60.0 * seconds


## HP a Famished member loses over `seconds` (1% of max HP every 10 s).
static func famished_loss(balance: BalanceData, max_hp: float, seconds: float) -> float:
	return float(balance.c("FAMISHED_HP_LOSS_PER_10S")) * max_hp * seconds / 10.0


## "Fed", "Hungry", "Starving" or "Famished" (SRV-07).
static func hunger_state(balance: BalanceData, satiety: float) -> String:
	if satiety <= 0.0:
		return "Famished"
	if satiety < float(balance.c("STARVING_BELOW")):
		return "Starving"
	if satiety < float(balance.c("HUNGRY_BELOW")):
		return "Hungry"
	return "Fed"


## "Rested", "Tired", "Exhausted" or "Collapsing" (SRV-07).
static func fatigue_state(balance: BalanceData, fatigue: float) -> String:
	if fatigue >= float(balance.c("COLLAPSE_AT")):
		return "Collapsing"
	if fatigue >= float(balance.c("EXHAUSTED_AT")):
		return "Exhausted"
	if fatigue >= float(balance.c("TIRED_AT")):
		return "Tired"
	return "Rested"


## The combat penalties of a satiety and fatigue (SRV-07): {regen_mult, dmg_mult, cd_mult, hit_pen}.
static func modifiers(balance: BalanceData, satiety: float, fatigue: float) -> Dictionary:
	var out := {"regen_mult": 1.0, "dmg_mult": 1.0, "cd_mult": 1.0, "hit_pen": 0}
	if satiety < float(balance.c("HUNGRY_BELOW")):
		out["regen_mult"] = 1.0 - float(balance.c("HUNGRY_REGEN_CUT"))
	if satiety < float(balance.c("STARVING_BELOW")):
		out["dmg_mult"] = 1.0 - float(balance.c("STARVING_DAMAGE_CUT"))
	var pen: Dictionary = balance.c("FATIGUE_COOLDOWN_PENALTY")
	if fatigue >= float(balance.c("COLLAPSE_AT")):
		out["cd_mult"] = 1.0 + float(pen["collapsing"])
		out["hit_pen"] = int(balance.c("EXHAUSTED_HIT_PENALTY"))
	elif fatigue >= float(balance.c("EXHAUSTED_AT")):
		out["cd_mult"] = 1.0 + float(pen["exhausted"])
		out["hit_pen"] = int(balance.c("EXHAUSTED_HIT_PENALTY"))
	elif fatigue >= float(balance.c("TIRED_AT")):
		out["cd_mult"] = 1.0 + float(pen["tired"])
	return out


## Collapsing: no special moves or ultimates.
static func collapsing(balance: BalanceData, fatigue: float) -> bool:
	return fatigue >= float(balance.c("COLLAPSE_AT"))


## HP a rest restores to a member with CON modifier con_mod (`weak`: a short rest, or Starving).
static func rest_heal(balance: BalanceData, max_hp: float, con_mod: int, weak: bool) -> float:
	var pct: float = float(balance.c("REST_HP_BASE")) + float(balance.c("REST_HP_PER_CON_MOD")) * con_mod
	return pct * max_hp * (0.5 if weak else 1.0)


## Fatigue after a rest: none after a full meal, SHORT_REST_FATIGUE after a short rest.
static func rest_fatigue(balance: BalanceData, full_meal: bool, fatigue: float) -> float:
	return 0.0 if full_meal else minf(fatigue, float(balance.c("SHORT_REST_FATIGUE")))


## Fills in what a hero saved before hunger lacks: the starting satiety, no fatigue.
static func restore(balance: BalanceData, h: CombatSim.Hero) -> void:
	if h.satiety < 0.0:
		h.satiety = float(balance.c("SATIETY_START"))

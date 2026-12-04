class_name LootBudget
extends RefCounted
## How much loot one floor holds (ITM-05, balance.md §5). One place for the counts, used by both the
## floor's placed loot (LootGenerator) and the balance simulation (CampaignSim).


## Healing potions for a floor: 1 per member, or from LATE_HEAL_POTIONS_FROM 1 per 2 members rounded
## up on regular floors; boss floors keep the full supply (Q-87).
static func heal_potions(data: BalanceData, f: int, members: int, boss: bool) -> int:
	if f >= int(data.c("LATE_HEAL_POTIONS_FROM")) and not boss:
		return ceili(float(data.c("LATE_HEAL_POTIONS_PER_MEMBER")) * members)
	return int(data.c("HEAL_POTIONS_PER_MEMBER")) * members


## Mana potions: 1 per Mana, Faith or Ki user (Q-48).
static func mana_potions(data: BalanceData, casters: int) -> int:
	return int(data.c("RESOURCE_POTIONS_PER_CASTER")) * casters


## The floor's whole food budget in satiety: FOOD_BUDGET_PER_MEMBER per member per floor-hour (SRV-02).
static func food_satiety(data: BalanceData, minutes: float, members: int) -> float:
	return float(data.c("FOOD_BUDGET_PER_MEMBER")) * members * minutes / 60.0


## The share of the food budget placed on the floor: the placed share plus grass, which is placed too
## while floors have no grass tiles (balance.md §5).
static func placed_food_share(data: BalanceData) -> float:
	var sources: Dictionary = data.c("FOOD_SOURCES")
	return float(sources["placed"]) + float(sources["grass"])


## The kinds of fight a floor expects (FIGHT_MIX; boss floors scaled by BOSS_FLOOR_FIGHT_SCALE), in
## FIGHT_MIX order. The simulation shuffles its own copy.
static func fight_kinds(data: BalanceData, boss: bool) -> Array:
	var kinds: Array = []
	var mix: Dictionary = data.c("FIGHT_MIX")
	var scale := float(data.c("BOSS_FLOOR_FIGHT_SCALE")) if boss else 1.0
	for kind in mix.keys():
		for i in range(int(round(float(mix[kind]) * scale))):
			kinds.append(kind)
	return kinds


## Satiety of food a kill drops per tier-3 equivalent killed (TIERS hp): the kills' share of the food
## budget (FOOD_SOURCES, 40%) spread over the tier-3 equivalents the floor's fights hold
## (SIM_FIGHT_BUDGET_T3 per member) (balance.md §5).
static func kill_food_rate(data: BalanceData, budget: float, members: int, kinds: Array) -> float:
	return budget * float(data.c("FOOD_SOURCES")["kills"]) / expected_t3(data, members, kinds)


## The tier-3 equivalents the floor's fights hold (SIM_FIGHT_BUDGET_T3 per member), over which the
## kills' share of a budget is spread. A quest miniboss isn't one of them: its kill pays its tier's share
## on top (QST-08).
static func expected_t3(data: BalanceData, members: int, kinds: Array) -> float:
	var total := 0.0
	for kind in kinds:
		total += float((data.c("SIM_FIGHT_BUDGET_T3") as Dictionary).get(kind, 0.0)) * members
	return total


## The rounds a floor holds for one ranged user (INV-10): AMMO_SHOTS_PER_FLOOR, scaled by the floor's
## fight seconds against a regular floor's; a boss floor adds its boss fight (BOSS_FIGHT_S).
static func ammo_shots(data: BalanceData, boss: bool) -> float:
	var seconds := _fight_seconds(data, fight_kinds(data, boss)) + (float(data.c("BOSS_FIGHT_S")) if boss else 0.0)
	return float(data.c("AMMO_SHOTS_PER_FLOOR")) * seconds / _fight_seconds(data, fight_kinds(data, false))


static func _fight_seconds(data: BalanceData, kinds: Array) -> float:
	var total := 0.0
	for kind in kinds:
		total += float(data.c("AMMO_FIGHT_S")[kind])
	return total


## Rounds of one ranged user's ammunition a kill drops per tier-3 equivalent: the shots the caches
## don't hold (1 − AMMO_CACHE_SHARE of ammo_shots) spread over the floor's kills (INV-10).
static func kill_ammo_rate(data: BalanceData, members: int, boss: bool) -> float:
	var dropped := ammo_shots(data, boss) * (1.0 - float(data.c("AMMO_CACHE_SHARE")))
	return dropped / expected_t3(data, members, fight_kinds(data, boss))


## Gold in a purse (Q-101, proposed values): small = GOLD_PURSE_BASE + GOLD_PURSE_PER_FLOOR × floor,
## medium and large that × GOLD_PURSE_MULT.
static func gold_purse(data: BalanceData, size: String, f: int) -> int:
	var small := float(data.c("GOLD_PURSE_BASE")) + float(data.c("GOLD_PURSE_PER_FLOOR")) * f
	return roundi(small * float(data.c("GOLD_PURSE_MULT").get(size, 1.0)))


## Revive scrolls: one on every odd floor (Q-71).
static func revive_scrolls(f: int) -> int:
	return f % 2


## Equipment pieces per floor.
static func equipment_pieces(data: BalanceData) -> int:
	return int(data.c("EQUIPMENT_DROPS_PER_FLOOR"))


## The floor's length in minutes, which sets the food budget.
static func floor_minutes(data: BalanceData, boss: bool) -> float:
	return float(data.c("FLOOR_MINUTES")["boss" if boss else "regular"])

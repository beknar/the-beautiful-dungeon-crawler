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


## Revive scrolls: one on every odd floor (Q-71).
static func revive_scrolls(f: int) -> int:
	return f % 2


## Equipment pieces per floor.
static func equipment_pieces(data: BalanceData) -> int:
	return int(data.c("EQUIPMENT_DROPS_PER_FLOOR"))


## The floor's length in minutes, which sets the food budget.
static func floor_minutes(data: BalanceData, boss: bool) -> float:
	return float(data.c("FLOOR_MINUTES")["boss" if boss else "regular"])

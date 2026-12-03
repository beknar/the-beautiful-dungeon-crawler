class_name Encounters
extends RefCounted
## What a fight is made of (balance.md §4–5), shared by the balance simulation and the live floors
## (DGN-08, CMB-10): a fight of `kind` for a party of n holds SIM_FIGHT_BUDGET_T3[kind] × n tier-3
## equivalents (by tier HP weight), drawn 30% tier 1, 35% tier 2, 35% tier 3, an elite fight starting with
## a tier 4, at most MAX_ENEMIES. Monster types come from the floor's act (CombatSim.make_for_floor).

const MAX_ENEMIES := 10   # CMB-10


## The monsters of one fight of `kind` ("regular", "elite", "wanderer") on floor f for a party of n.
## Elite fights' HP is scaled by the floor's elite_hp_scale (Q-91).
static func compose(data: BalanceData, f: int, kind: String, n: int, rng: RandomNumberGenerator) -> Array:
	var row := data.row(f)
	var list: Array = []
	var budget: float = float(data.c("SIM_FIGHT_BUDGET_T3")[kind]) * n
	var total := 0.0
	if kind == "elite":
		list.append(CombatSim.make_for_floor(data, row, f, 4, rng))
		total += float(data.tier(4)["hp"])
	while total < budget - 0.15 and list.size() < MAX_ENEMIES:
		var roll := rng.randf()
		var t := 1 if roll < 0.30 else (2 if roll < 0.65 else 3)
		if total + float(data.tier(t)["hp"]) > budget + 0.3:
			t = 1
		list.append(CombatSim.make_for_floor(data, row, f, t, rng))   # an act's monster types, if it has any (Q-45)
		total += float(data.tier(t)["hp"])
	if kind == "elite":   # Q-91: tougher elite fights (ELITE_HP_SCALE)
		var hp_scale := float(row.get("elite_hp_scale", 1.0))
		for m in list:
			m.max_hp *= hp_scale
			m.hp = m.max_hp
	return list

class_name Traps
extends RefCounted
## Traps (TIL-02, TIL-04; GDD §10.3, proposed values Q-110), shared by the live floors and the balance
## simulation. A floor holds TRAPS_PER_FLOOR hidden traps. Coming next to one, the party may spot it: a
## d20 + the best DEX modifier against TRAP_SPOT_DC. A spotted trap can be disarmed (d20 + DEX against
## TRAP_DISARM_DC; failing by 5 or more sets it off). Walking onto an armed trap sets it off: every
## conscious member takes TRAP_DAMAGE_SHARE of max HP, half on a DEX save against TRAP_DODGE_DC, never
## below 1 HP. A trap goes off once.


## The chance that d20 + mod meets dc (a natural 20 always does, a 1 never does).
static func chance(dc: int, mod: int) -> float:
	return clampf(float(21 - (dc - mod)) / 20.0, 0.05, 0.95)


## A d20 roll + mod against dc: true if it meets it.
static func check(rng: RandomNumberGenerator, dc: int, mod: int) -> bool:
	var roll := rng.randi_range(1, 20)
	return roll == 20 or (roll != 1 and roll + mod >= dc)


## The HP a trap takes from a member with max_hp (`dodged`: made the save).
static func damage(balance: BalanceData, max_hp: float, dodged: bool) -> float:
	return float(balance.c("TRAP_DAMAGE_SHARE")) * max_hp * (0.5 if dodged else 1.0)


## A trap goes off on the party: each conscious member rolls a DEX save and loses HP, never below 1.
## Returns the total HP lost.
static func spring(balance: BalanceData, rng: RandomNumberGenerator, members: Array) -> float:
	var lost := 0.0
	for h: CombatSim.Hero in members:
		if h.down:
			continue
		var dodged := check(rng, int(balance.c("TRAP_DODGE_DC")), h.dex_mod)
		var dmg := minf(damage(balance, h.max_hp, dodged), maxf(0.0, h.hp - 1.0))
		h.hp -= dmg
		lost += dmg
	return lost


## The party's best DEX modifier among the conscious (traps are found and disarmed by the best).
static func best_dex(members: Array) -> int:
	var best := -5
	for h: CombatSim.Hero in members:
		if not h.down:
			best = maxi(best, h.dex_mod)
	return best

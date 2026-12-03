class_name Rules
extends RefCounted
## The game's core formulas, each in one place (NFR-TST-01). The balance simulation (CombatSim) and the
## real game (WorldSim's combat) both use these, so they can't drift apart.

enum Roll { MISS, HIT, CRIT }


## Attribute modifier (ATR-02, Q-25).
static func mod(score: int) -> int:
	return floori((score - 10) / 2.0)


## A spell's or Ki attack's base damage before the hit roll and crit: its power × the floor's K factor
## (balance.md §2: the average hit at that floor ÷ 25, so a power keeps pace with gear and levels).
static func spell_damage(power: float, k_factor: float) -> float:
	return power * k_factor


## Flee chance (CMB-09, Q-24): 5% + 5% × (the party's best CHA mod − the strongest enemy's CHA mod),
## plus status effects, clamped to 0–100%.
static func flee_chance(party_best_cha_mod: int, enemy_cha_mod: int, status_bonus: float = 0.0) -> float:
	return clampf(0.05 + 0.05 * (party_best_cha_mod - enemy_cha_mod) + status_bonus, 0.0, 1.0)


## Hit rule (CMB-06, CMB-08): d20 + attack bonus + status modifiers > target AC. A natural 1 always
## misses. The top `crit_chance` of the die (a natural 20 at 5%) always hits and is a critical hit.
## Uses exactly one draw from rng.
static func roll_hit(rng: RandomNumberGenerator, attack_bonus: int, ac: int, crit_chance: float) -> int:
	var d20 := rng.randi_range(1, 20)
	if d20 == 1:
		return Roll.MISS
	if d20 > 20 - maxi(1, roundi(crit_chance * 20.0)):
		return Roll.CRIT
	return Roll.HIT if d20 + attack_bonus > ac else Roll.MISS


## An action's cooldown: the base times the cooldown multiplier (Hasted, Slowed, Fatigue), never
## below the minimum (CMB-12, balance.md §1).
static func action_cooldown(base: float, mult: float, min_cd: float) -> float:
	return maxf(min_cd, base * mult)


## A character's action cooldown from their gear (balance.md §1, Q-13): the base × (1 + the summed
## cooldown points × `point`), with the percentage clamped to `clamp` ([min, max], ±50%). Hasted,
## Slowed and fatigue multiply the result later (action_cooldown).
static func gear_cooldown(base: float, points: float, point: float, clamp: Array) -> float:
	return base * (1.0 + clampf(point * points, float(clamp[0]), float(clamp[1])))


## The Martial Artist's unarmed die, 1d(6 + ⌊0.6 × level⌋) (Q-12, GDD §11.2a).
static func unarmed_die(level: int) -> int:
	return 6 + int(0.6 * level)


## All hero damage is multiplied by 1 + DAMAGE_PER_LEVEL per level above 1 (CMB-07, Q-75).
static func level_mult(level: int, per_level: float) -> float:
	return 1.0 + per_level * (level - 1)


## A hero's weapon attack (CMB-06..08, CMB-16). Rolls to hit, then weapon damage × `mult`, times
## crit_mult on a crit. A twin-wielder (`h.twin`) then rolls the off-hand, which adds the stat mod only
## if `offhand_mod`, with its own die and rarity if set (h.off_die, h.off_rarity). Returns the total
## damage, 0 on a miss.
static func hero_weapon_attack(rng: RandomNumberGenerator, h: CombatSim.Hero, attack_bonus: int, ac: int, rarity: float,
		lvl_mult: float, mult: float, crit_chance: float, crit_mult: float, offhand_mod: bool, shot := false) -> float:
	var r := roll_hit(rng, attack_bonus, ac, crit_chance)
	if r == Roll.MISS:
		return 0.0
	var stat := float(h.dex_mod) if shot else float(h.key_mod)   # CMB-07: a shot adds DEX, a melee hit the key stat
	var dmg: float = weapon_damage(rng, h.die, stat, rarity, h.flat, lvl_mult) * mult \
			* (crit_mult if r == Roll.CRIT else 1.0)
	if h.twin:
		var r2 := roll_hit(rng, attack_bonus, ac, crit_chance)
		if r2 != Roll.MISS:
			var off_mod := float(h.key_mod) if offhand_mod else 0.0
			var off_die := h.off_die if h.off_die > 0 else h.die
			var off_rar := h.off_rarity if h.off_rarity >= 0.0 else rarity
			dmg += weapon_damage(rng, off_die, off_mod, off_rar, h.flat, lvl_mult) * mult \
					* (crit_mult if r2 == Roll.CRIT else 1.0)
	return dmg


## A monster hit on a hero: its raw damage ±25%, less the hero's armor % (CMB-11), times `crit_mult`
## on a critical hit (1 otherwise). Uses exactly one draw from rng.
static func monster_damage(rng: RandomNumberGenerator, raw: float, armor: float, crit_mult: float) -> float:
	var dmg := raw * rng.randf_range(0.75, 1.25) * (1.0 - armor)
	if crit_mult != 1.0:
		dmg *= crit_mult
	return dmg


## Who an attack from relative direction `rel` (0 ahead, 1 right, 2 behind, 3 left) can hit (CMB-15):
## ahead the front row, behind the back row, either side anyone. If that row is empty or all down,
## the other row. Each member needs `row` ("front"/"back") and `alive()`.
static func target_pool(members: Array, rel: int) -> Array:
	var front := members.filter(func(x): return x.alive() and x.row == "front")
	var back := members.filter(func(x): return x.alive() and x.row == "back")
	if rel == 0:
		return front if not front.is_empty() else back
	if rel == 2:
		return back if not back.is_empty() else front
	return front + back


## The share of a monster's hit that a member of `row` takes from relative direction `rel` (CMB-15,
## Q-92): a back-row member hit from a side or the rear takes `taken` (BACK_ROW_FLANK_TAKEN), anyone
## else all of it. `rel` -1 means a hit with no direction, such as a boss's area attack.
static func flank_taken(row: String, rel: int, taken: float) -> float:
	return taken if row == "back" and rel > 0 else 1.0


## Weapon damage (CMB-07, Q-12): (1dN + stat mod + rarity bonus + flat gear bonus) × level bonus.
## Uses exactly one draw from rng.
static func weapon_damage(rng: RandomNumberGenerator, die: int, stat_mod: float, rarity: float, flat: float,
		lvl_mult: float) -> float:
	var roll := float(rng.randi_range(1, maxi(1, die)))
	return (roll + stat_mod + rarity + flat) * lvl_mult

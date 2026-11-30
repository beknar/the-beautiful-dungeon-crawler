class_name CombatSim
extends RefCounted
## Fixed-step combat simulation used by the balance simulation (NFR-BAL-02).
## Rules come from GDD §8, class-abilities.md and balance.md; numbers come from data/balance.json.
## Every random draw goes through the RandomNumberGenerator in the Context (NFR-DET-01).
## Simplifications are listed in reports/balance_sim.md.

const TICK := 0.1
const MAX_FIGHT_S := 900.0

## Occultist tomes used by the simulation: [floor learned, mana, cooldown, damage (source), targets].
## Damage-over-time spells are counted as their total damage. Area spells: primary full, others half.
const TOMES := [
	[1, 14, 0.0, 31.0, 1], [3, 18, 2.0, 46.0, 3], [4, 20, 0.0, 50.0, 2], [9, 30, 0.0, 68.0, 4],
	[11, 38, 6.0, 81.0, 3], [14, 45, 4.0, 91.0, 3], [17, 65, 6.0, 121.0, 1], [20, 80, 12.0, 141.0, 5],
	[22, 110, 15.0, 179.0, 3], [23, 120, 20.0, 190.0, 5], [26, 200, 45.0, 98.0, 5],
	[29, 240, 45.0, 147.0, 5], [30, 144, 20.0, 304.0, 5]]
## Martial Artist Ki attacks in unlock order: [Ki, power (source)]. Start with 2, +2 per floor boss beaten.
const KI_ATTACKS := [[7, 23.0], [17, 45.0], [27, 63.0], [37, 80.0], [47, 96.0], [57, 111.0],
	[67, 125.0], [68, 127.0], [78, 140.0], [88, 154.0]]


class Hero:
	var cls: String
	var row: String
	var level: int
	var max_hp: float
	var hp: float
	var ac: float
	var atk: int
	var key_mod: int
	var con_mod: int
	var armor: float
	var pool_max := 0.0
	var res := 0.0
	var stamina_max := 0.0
	var stamina := 0.0
	var die := 0
	var flat := 0.0
	var weapon_cd := 2.0
	var twin := false
	var cd := 0.0
	var abil: Dictionary = {}
	var ult_cd := 0.0
	var wounded := 0.0
	var regen_left := 0.0
	var regen_rate := 0.0
	var hidden_ready := true
	var down := false
	var spent := 0.0
	var defending := 0.0   # seconds left of Defend (against a boss's Crushing Blow)

	func alive() -> bool:
		return not down

	func uses_pool() -> bool:
		return pool_max > 0.0


class Monster:
	var tier: int
	var max_hp: float
	var hp: float
	var ac: int
	var atk: int
	var dmg: float
	var attack_cd := 2.0
	var cd := 0.0
	var dir := 0
	var stun := 0.0
	var cursed := 0.0
	var curse_amt := 0.0
	var dot_dps := 0.0
	var dot_left := 0.0
	var boss := false
	var dps := 0.0
	var aoe_cd := 6.0
	var party_n := 5   # bosses: party members alive when the fight started (dps is already scaled to them)
	var slam_cd := 0.0      # bosses: time to the next Crushing Blow telegraph
	var slam_windup := 0.0  # bosses: time left before a telegraphed Crushing Blow lands
	var summon_cd := 0.0    # bosses: time to the next summon
	var summoned := false   # summoned by a boss: no kill food

	func alive() -> bool:
		return hp > 0.0


class Context:
	var data: BalanceData
	var row: Dictionary
	var floor_num: int
	var level: int
	var bosses_beaten: int
	var pol: Dictionary     # the play style, one entry of SIM_POLICIES
	var rng: RandomNumberGenerator
	var kind := "regular"
	var cd_mult := 1.0
	var hit_pen := 0
	var dmg_mult := 1.0
	var regen_mult := 1.0
	var heal_potions := 0
	var res_potions := 0


var ctx: Context
var heroes: Array = []
var monsters: Array = []
var facing := 0
var turning := 0.0
var guard_left := 0.0
var sanct_left := 0.0
var barrier := 0.0
var second_wind_left := 0.0
var gross := 0.0
var healed := 0.0
var fallen: Dictionary = {}
var potions_used := 0
var killed_t3 := 0.0


## A monster of tier t on the floor described by `row` (balance.md §3).
static func make_monster(data: BalanceData, row: Dictionary, t: int) -> Monster:
	var td := data.tier(t)
	var m := Monster.new()
	m.tier = t
	m.max_hp = float(row["t3_hp"]) * float(td["hp"])
	m.hp = m.max_hp
	m.dmg = float(row["t3_dmg_raw"]) * float(td["dmg"])
	m.atk = int(row["t3_atk"]) + int(td["atk"])
	m.ac = int(row["t3_ac"]) + int(td["ac"])
	return m


func run(p_heroes: Array, p_monsters: Array, p_ctx: Context) -> Dictionary:
	heroes = p_heroes
	monsters = p_monsters
	ctx = p_ctx
	for h in heroes:
		h.spent = 0.0
		h.hidden_ready = true
		h.cd = ctx.rng.randf_range(0.0, 0.6)
	for m in monsters:
		m.cd = ctx.rng.randf_range(0.2, m.attack_cd)
		if m.boss:
			m.aoe_cd = float(ctx.data.c("BOSS_AREA_EVERY_S"))
			m.slam_cd = float(ctx.data.c("BOSS_SLAM")["every_s"])
			m.summon_cd = float(ctx.data.c("BOSS_ADDS")["first_s"])
	var t := 0.0
	var won := false
	while t < MAX_FIGHT_S:
		if _alive_monsters().is_empty():
			won = true
			break
		if _alive_heroes().is_empty():
			break
		_tick_timers()
		if turning > 0.0:
			turning -= TICK
		elif _faced().is_empty():
			_turn_to_biggest_group()
		elif bool(ctx.pol.get("face_adds", false)) and _faced().all(func(m): return not m.summoned) \
				and _unfaced_adds_dir() >= 0:
			facing = _unfaced_adds_dir()   # deal with a boss's summoned helpers first, one side at a time
			turning = float(ctx.data.c("STEP_CD_S"))
		else:
			for h in heroes:
				if h.alive() and h.cd <= 0.0:
					_act(h)
		_monsters_act()
		t += TICK
	var spent_pct := {}
	for h in heroes:
		if h.uses_pool():
			spent_pct[h.cls] = h.spent / h.pool_max
	return {
		"won": won, "wipe": _alive_heroes().is_empty(), "duration": t, "gross": gross,
		"healed": healed, "fallen": fallen.size(), "spent": spent_pct,
		"potions": potions_used, "killed_t3": killed_t3,
	}


# ---- helpers ----------------------------------------------------------------

func _alive_heroes() -> Array:
	return heroes.filter(func(h): return h.alive())


func _alive_monsters() -> Array:
	return monsters.filter(func(m): return m.alive())


func _rel(m: Monster) -> int:
	return (m.dir - facing + 4) % 4   # 0 ahead, 1 right, 2 behind, 3 left


func _faced() -> Array:
	return monsters.filter(func(m): return m.alive() and _rel(m) == 0)


## The direction holding the most summoned helpers the party isn't facing, or -1.
func _unfaced_adds_dir() -> int:
	var counts := [0, 0, 0, 0]
	for m in _alive_monsters():
		if m.summoned and _rel(m) != 0:
			counts[m.dir] += 1
	var best := -1
	for d in range(4):
		if counts[d] > 0 and (best < 0 or counts[d] > counts[best]):
			best = d
	return best


func _turn_to_biggest_group() -> void:
	var counts := [0, 0, 0, 0]
	for m in _alive_monsters():
		counts[m.dir] += 1
	var best := 0
	for d in range(4):
		if counts[d] > counts[best]:
			best = d
	facing = best
	turning = float(ctx.data.c("STEP_CD_S"))


func _lvl_mult() -> float:
	return 1.0 + float(ctx.data.c("DAMAGE_PER_LEVEL")) * (ctx.level - 1)


func _k() -> float:
	return float(ctx.row["k_factor"])


func _rank() -> int:
	var r := 1
	for t in [6, 12, 18, 24, 30]:
		if ctx.level >= t:
			r += 1
	return r


func _action_cd(h: Hero, base: float) -> float:
	return maxf(float(ctx.data.c("MIN_ACTION_CD_S")), base * ctx.cd_mult)


func _ult_cooldown(cls: String) -> float:   # seconds of combat (ULT_COOLDOWNS, Q-90)
	return float(ctx.data.c("ULT_COOLDOWNS")[cls])


func _ult_ready(h: Hero) -> bool:
	if ctx.level < 9 or h.ult_cd > 0.0 or ctx.cd_mult >= 1.5:
		return false
	match str(ctx.pol.get("ults", "save")):
		"ready":
			return true
		"big":
			return ctx.kind == "elite" or ctx.kind == "boss"
	if ctx.kind == "elite" or ctx.kind == "boss":
		return true
	return _alive_heroes().any(func(x): return x.hp < 0.3 * x.max_hp)


func _heal(target: Hero, amount: float) -> void:
	if target.down:
		return
	var mult := 1.0
	if target.wounded > 0.0:
		mult *= 1.0 - float(ctx.data.c("WOUNDED_HEALING_CUT"))
	var before := target.hp
	target.hp = minf(target.max_hp, target.hp + amount * mult)
	healed += target.hp - before


func _revive(target: Hero, pct: float) -> void:
	if not target.down:
		return
	target.down = false
	target.hp = pct * target.max_hp


func _roll_hit(atk: int, ac: int) -> int:   # 0 miss, 1 hit, 2 crit
	var d20 := ctx.rng.randi_range(1, 20)
	if d20 == 1:
		return 0
	if d20 == 20:
		return 2
	return 1 if d20 + atk + ctx.hit_pen > ac else 0


func _damage_monster(m: Monster, amount: float) -> void:
	if not m.alive():
		return
	var mult := ctx.dmg_mult
	if m.cursed > 0.0:
		mult *= 1.0 + m.curse_amt
	m.hp -= amount * mult
	if m.hp <= 0.0:
		_count_kill(m)


func _kill_monster(m: Monster) -> void:
	if not m.alive():
		return
	m.hp = 0.0
	_count_kill(m)


func _count_kill(m: Monster) -> void:   # kill food comes from regular monsters only
	if not m.boss and not m.summoned:
		killed_t3 += float(ctx.data.tier(m.tier)["hp"])


func _weapon_hit(h: Hero, mult: float, use_mod: bool = true) -> float:
	var roll := float(ctx.rng.randi_range(1, maxi(1, h.die)))
	var mod := float(h.key_mod) if use_mod else 0.0
	return (roll + mod + float(ctx.row["rarity"]) + h.flat) * _lvl_mult() * mult


func _attack(h: Hero, target: Monster, mult: float = 1.0) -> void:
	var r := _roll_hit(h.atk, target.ac)
	if r == 0:
		return
	var dmg := _weapon_hit(h, mult) * (2.0 if r == 2 else 1.0)
	if h.twin:
		var r2 := _roll_hit(h.atk, target.ac)
		if r2 > 0:
			dmg += _weapon_hit(h, mult, bool(ctx.data.c("OFFHAND_ADDS_STAT_MOD"))) * (2.0 if r2 == 2 else 1.0)
	_damage_monster(target, dmg)


## Returns the primary target if the spell hit it, else null.
func _spell(h: Hero, source_dmg: float, targets: int, roll: bool) -> Monster:
	var faced := _faced()
	if faced.is_empty():
		return null
	faced.sort_custom(func(a, b): return a.hp < b.hp)
	var primary: Monster = faced[0]
	var base := source_dmg * _k()
	if roll:
		var r := _roll_hit(h.atk, primary.ac)
		if r == 0:
			return null
		if r == 2:
			base *= 2.0
	_damage_monster(primary, base)
	var n := 1
	for m in faced:
		if n >= targets:
			break
		if m != primary:
			_damage_monster(m, base * 0.5)
			n += 1
	return primary


func _lowest_faced() -> Monster:
	var faced := _faced()
	if faced.is_empty():
		return null
	faced.sort_custom(func(a, b): return a.hp < b.hp)
	return faced[0]


func _reserve(h: Hero, share: float) -> float:   # resource a careful player keeps in hand
	return share * h.pool_max if bool(ctx.pol.get("reserves", true)) else 0.0


func _drink_if_needed(h: Hero) -> bool:
	var hp_at := float(ctx.pol.get("potion_hp", 0.3))
	var res_at := float(ctx.pol.get("potion_res", 0.15))
	if h.hp < hp_at * h.max_hp and ctx.heal_potions > 0:
		ctx.heal_potions -= 1
		potions_used += 1
		_heal(h, float(ctx.row["potion_heal"]) * h.max_hp)
		h.cd = _action_cd(h, 2.0)
		return true
	if h.uses_pool() and h.res < res_at * h.pool_max and ctx.res_potions > 0:
		ctx.res_potions -= 1
		potions_used += 1
		h.res = minf(h.pool_max, h.res + float(ctx.row["potion_heal"]) * h.pool_max)
		h.cd = _action_cd(h, 2.0)
		return true
	return false


func _spend(h: Hero, amount: float) -> void:
	h.res -= amount
	h.spent += amount


# ---- per-tick ---------------------------------------------------------------

func _tick_timers() -> void:
	var regen_base := float(ctx.data.c("IN_COMBAT_REGEN_BASE"))
	var regen_mod := float(ctx.data.c("IN_COMBAT_REGEN_PER_MOD"))
	for h in heroes:
		if h.down:
			continue
		h.cd -= TICK
		h.ult_cd -= TICK   # ultimate cooldowns tick only in combat (Q-84)
		h.wounded -= TICK
		h.defending -= TICK
		for k in h.abil.keys():
			h.abil[k] -= TICK
		if h.uses_pool():
			h.res = minf(h.pool_max, h.res + (regen_base + regen_mod * h.key_mod) * ctx.regen_mult * TICK)
		if h.stamina_max > 0.0:
			h.stamina = minf(h.stamina_max, h.stamina + (1.5 + 0.1 * h.con_mod) * ctx.regen_mult * TICK)
		if h.regen_left > 0.0:
			h.regen_left -= TICK
			_heal(h, h.regen_rate * TICK)
	guard_left -= TICK
	sanct_left -= TICK
	second_wind_left -= TICK
	for m in monsters:
		if not m.alive():
			continue
		m.stun -= TICK
		m.cursed -= TICK
		if m.dot_left > 0.0:
			m.dot_left -= TICK
			_damage_monster(m, m.dot_dps * TICK)


# ---- hero decisions ---------------------------------------------------------

func _act(h: Hero) -> void:
	if _drink_if_needed(h):
		return
	match h.cls:
		"Soldier":
			_act_soldier(h)
		"Assassin":
			_act_assassin(h)
		"Martial Artist":
			_act_martial_artist(h)
		"Occultist":
			_act_occultist(h)
		"Doctor":
			_act_doctor(h)


func _act_soldier(h: Hero) -> void:
	var target := _lowest_faced()
	if target == null:
		return
	if _ult_ready(h):   # Hold the Line
		var stun := 4.0 if ctx.level >= 18 else 3.0
		for m in _alive_monsters():
			m.stun = maxf(m.stun, stun * (0.5 if m.boss else 1.0))
		guard_left = 6.0
		h.ult_cd = _ult_cooldown("Soldier")
		h.cd = _action_cd(h, h.weapon_cd)
		return
	if h.abil.get("bash", 0.0) <= 0.0 and h.stamina >= 25.0:   # Shield Bash
		for m in _faced():
			m.stun = maxf(m.stun, (4.0 + _rank()) * (0.5 if m.boss else 1.0))
		h.stamina -= 25.0
		h.abil["bash"] = 14.0
		h.cd = _action_cd(h, h.weapon_cd)
		return
	_attack(h, target)
	h.cd = _action_cd(h, h.weapon_cd)


func _act_assassin(h: Hero) -> void:
	var target := _lowest_faced()
	if target == null:
		return
	if _ult_ready(h):   # Execution
		var threshold := 0.35 if ctx.level >= 28 else 0.25
		if not target.boss and target.hp <= threshold * target.max_hp:
			_kill_monster(target)   # Execution kills outright; Starving's damage cut doesn't apply
		else:
			_damage_monster(target, _weapon_hit(h, 5.0 if ctx.level >= 18 else 4.0) * 2.0)
		h.ult_cd = _ult_cooldown("Assassin")
		h.cd = _action_cd(h, h.weapon_cd)
		return
	if h.hidden_ready:   # Backstab out of Stealth: +75%
		h.hidden_ready = false
		_attack(h, target, 1.75)
		h.cd = _action_cd(h, h.weapon_cd)
		return
	if h.abil.get("mark", 0.0) <= 0.0 and h.stamina >= 20.0 and target.hp > 3.0 * float(ctx.row["avg_hit"]):
		target.cursed = 8.0
		target.curse_amt = 0.15 + 0.05 * (_rank() - 1)
		h.stamina -= 20.0
		h.abil["mark"] = 18.0
		h.cd = _action_cd(h, h.weapon_cd)
		return
	if h.abil.get("hamstring", 0.0) <= 0.0 and h.stamina >= 20.0:
		_attack(h, target)
		target.dot_dps = 0.15 * float(ctx.row["avg_hit"])
		target.dot_left = 4.0
		h.stamina -= 20.0
		h.abil["hamstring"] = 12.0
		h.cd = _action_cd(h, h.weapon_cd)
		return
	_attack(h, target)
	h.cd = _action_cd(h, h.weapon_cd)


func _act_martial_artist(h: Hero) -> void:
	var target := _lowest_faced()
	if target == null:
		return
	if _ult_ready(h):   # Eye of the Storm: every adjacent monster, 5 (7) Ki-Strike hits at no Ki cost
		var hits := 7 if ctx.level >= 18 else 5
		for m in _alive_monsters():
			_damage_monster(m, hits * 23.0 * _k())
		h.res = minf(h.pool_max, h.res + (1.0 if ctx.level >= 28 else 0.5) * h.pool_max)
		h.ult_cd = _ult_cooldown("Martial Artist")
		h.cd = _action_cd(h, 2.5)
		return
	var unlocked := mini(KI_ATTACKS.size(), 2 + 2 * mini(4, ctx.bosses_beaten))
	var reserve := _reserve(h, 0.2)
	for i in range(unlocked - 1, -1, -1):
		var cost := float(KI_ATTACKS[i][0])
		if h.res - cost >= reserve:
			_spend(h, cost)
			var burst := 1 if i < 2 else (3 if i < 8 else 5)
			_spell(h, float(KI_ATTACKS[i][1]), burst, true)
			h.cd = _action_cd(h, 2.0)
			return
	_attack(h, target)
	h.cd = _action_cd(h, h.weapon_cd)


func _act_occultist(h: Hero) -> void:
	if _faced().is_empty():
		return
	if _ult_ready(h):   # Cataclysm
		var power := 380.0 if ctx.level >= 28 else (250.0 if ctx.level >= 18 else 150.0)
		for m in _alive_monsters():
			_damage_monster(m, power * _k())
		h.ult_cd = _ult_cooldown("Occultist")
		h.cd = _action_cd(h, 2.0)
		return
	var reserve := _reserve(h, 0.25)
	var faced_n := _faced().size()
	var best := -1
	var best_value := 0.0
	for i in range(TOMES.size()):
		var tome: Array = TOMES[i]
		if int(tome[0]) > ctx.floor_num or h.abil.get("tome%d" % i, 0.0) > 0.0:
			continue
		if h.res - float(tome[1]) < reserve:
			continue
		var targets := mini(int(tome[4]), faced_n)
		var value := float(tome[3]) * (1.0 + 0.5 * (targets - 1))
		if value > best_value:
			best_value = value
			best = i
	if best >= 0:
		var tome: Array = TOMES[best]
		_spend(h, float(tome[1]))
		_spell(h, float(tome[3]), int(tome[4]), int(tome[4]) == 1)
		h.abil["tome%d" % best] = float(tome[2])
		h.cd = _action_cd(h, 2.0)
		return
	if h.res >= 8.0:   # Fire: 25 source damage, 8 Mana, half to one neighbour
		_spend(h, 8.0)
		_spell(h, 25.0, 2, true)
		h.cd = _action_cd(h, 2.0)
		return
	h.cd = _action_cd(h, 1.0)   # out of Mana: waits


func _act_doctor(h: Hero) -> void:
	var party := _alive_heroes()
	var downed := heroes.filter(func(x): return x.down)
	var wis := h.key_mod
	if _ult_ready(h) and (not downed.is_empty() or party.filter(func(x): return x.hp < 0.3 * x.max_hp).size() >= 2):
		var revive := 0.5 if ctx.level >= 18 else 0.3
		var floor_pct := 0.75 if ctx.level >= 18 else 0.5
		for x in heroes:
			_revive(x, revive)
		for x in heroes:
			if x.alive() and x.hp < floor_pct * x.max_hp:
				_heal(x, floor_pct * x.max_hp - x.hp)
		if ctx.level >= 28:
			second_wind_left = 30.0
		h.ult_cd = _ult_cooldown("Doctor")
		h.cd = _action_cd(h, 2.0)
		return
	var s := float(ctx.pol.get("heal_scale", 1.0))   # 1 = careful thresholds; lower heals later; 0 never
	if s > 0.0:
		if not downed.is_empty() and ctx.bosses_beaten >= 2 and h.abil.get("defib", 0.0) <= 0.0 and h.res >= 60.0:
			_spend(h, 60.0)
			_revive(downed[0], 0.25)
			h.abil["defib"] = 60.0
			h.cd = _action_cd(h, 2.0)
			return
		if bool(ctx.pol.get("sanctuary", true)) and (ctx.kind == "boss" or ctx.kind == "elite") and ctx.floor_num >= 16 and h.abil.get("sanct", 0.0) <= 0.0 and h.res >= 60.0:
			_spend(h, 60.0)
			sanct_left = float(ctx.data.c("SANCTUARY_S"))
			h.abil["sanct"] = 30.0
			h.cd = _action_cd(h, 2.0)
			return
		var below50 := party.filter(func(x): return x.hp < 0.5 * s * x.max_hp)
		if below50.size() >= 2 and h.abil.get("triage", 0.0) <= 0.0 and h.res >= 30.0:
			_spend(h, 30.0)
			for x in below50:
				_heal(x, minf(float(ctx.data.c("HEAL_CAPS")["triage"]), 0.05 + 0.05 * _rank()) * x.max_hp)
			h.abil["triage"] = 20.0
			h.cd = _action_cd(h, 2.0)
			return
		var below70 := party.filter(func(x): return x.hp < 0.7 * s * x.max_hp)
		if below70.size() >= 3 and ctx.bosses_beaten >= 3 and h.abil.get("mass", 0.0) <= 0.0 and h.res >= 45.0:
			_spend(h, 45.0)
			for x in party:
				_heal(x, 0.12 * x.max_hp + wis)
			h.abil["mass"] = 15.0
			h.cd = _action_cd(h, 2.0)
			return
		party.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
		var low: Hero = party[0]
		if low.hp < 0.6 * s * low.max_hp and h.abil.get("cure", 0.0) <= 0.0 and h.res >= 10.0:
			_spend(h, 10.0)
			var pct := minf(float(ctx.data.c("HEAL_CAPS")["cure"]), 0.15 + 0.01 * ctx.level)
			var amount := pct * low.max_hp + wis
			if low.hp < 0.25 * low.max_hp:
				amount *= 1.25   # Triage Instinct
			_heal(low, amount)
			h.abil["cure"] = 6.0
			h.cd = _action_cd(h, 2.0)
			return
		if low.hp < 0.8 * s * low.max_hp and ctx.bosses_beaten >= 1 and low.regen_left <= 0.0 and h.abil.get("regen", 0.0) <= 0.0 and h.res >= 18.0:
			_spend(h, 18.0)
			low.regen_left = 10.0
			low.regen_rate = 0.02 * low.max_hp
			h.abil["regen"] = 8.0
			h.cd = _action_cd(h, 2.0)
			return
	# Offense: Purifying Light, then Sedative Dart
	if ctx.bosses_beaten >= 5 and h.abil.get("purify", 0.0) <= 0.0 and h.res >= 50.0 + _reserve(h, 0.3):
		_spend(h, 50.0)
		_spell(h, 90.0, 3, false)
		for x in party:
			_heal(x, 0.08 * x.max_hp)
		h.abil["purify"] = 12.0
		h.cd = _action_cd(h, 2.0)
		return
	if h.abil.get("dart", 0.0) <= 0.0 and h.res >= 10.0 + _reserve(h, 0.4):
		_spend(h, 10.0)
		var target := _spell(h, 15.0, 1, true)
		if target != null and target.alive() and _rank() >= 4:   # the stun needs a hit on a living target
			target.stun = maxf(target.stun, 1.0)
		h.abil["dart"] = 8.0
		h.cd = _action_cd(h, 2.0)
		return
	h.cd = _action_cd(h, 1.0)


# ---- monster decisions ------------------------------------------------------

func _pick_target(rel: int) -> Hero:
	var front := heroes.filter(func(x): return x.alive() and x.row == "front")
	var back := heroes.filter(func(x): return x.alive() and x.row == "back")
	var pool: Array
	if rel == 0:
		pool = front if not front.is_empty() else back
	elif rel == 2:
		pool = back if not back.is_empty() else front
	else:
		pool = front + back
	if pool.is_empty():
		return null
	var target: Hero = pool[ctx.rng.randi() % pool.size()]
	if guard_left > 0.0 and target.row == "back":
		for x in front:
			if x.cls == "Soldier":
				return x
	return target


func _hit_hero(target: Hero, raw: float, crit: bool, wound: bool) -> void:
	var dmg := raw * ctx.rng.randf_range(0.75, 1.25) * (1.0 - target.armor)
	if crit:
		dmg *= 2.0
	if guard_left > 0.0 and target.cls == "Soldier":
		dmg *= 0.5
	if sanct_left > 0.0:
		dmg *= 0.5
	gross += dmg
	target.hp -= dmg
	if wound:
		target.wounded = 6.0
	if target.hp <= 0.0:
		if second_wind_left > 0.0:
			second_wind_left = 0.0
			target.hp = 0.4 * target.max_hp
			return
		target.hp = 0.0
		target.down = true
		fallen[target] = true


## A boss's abilities (balance.md §3, BOSS_DAMAGE_SPLIT): an area attack, a telegraphed Crushing
## Blow (Defend cuts it by BOSS_SLAM.defend_cut, 0 for now), and summoned helpers from a side or the rear. New helpers go in `summons`.
func _boss_abilities(m: Monster, summons: Array) -> void:
	var split: Dictionary = ctx.data.c("BOSS_DAMAGE_SPLIT")
	var n := float(maxi(1, m.party_n))
	var area_every := float(ctx.data.c("BOSS_AREA_EVERY_S"))
	m.aoe_cd -= TICK
	if m.aoe_cd <= 0.0:
		m.aoe_cd = area_every
		for x in _alive_heroes():
			_hit_hero(x, float(split["area"]) * m.dps * area_every / n, false, true)
	var slam: Dictionary = ctx.data.c("BOSS_SLAM")
	if m.slam_windup > 0.0:
		_slam_windup_tick(m)
	else:
		m.slam_cd -= TICK
		if m.slam_cd <= 0.0:   # the telegraph: a careful party spends the wind-up Defending
			m.slam_cd = float(slam["every_s"])
			m.slam_windup = float(slam["windup_s"])
			if bool(ctx.pol.get("defend", false)) and float(slam["defend_cut"]) > 0.0:   # only if Defend helps
				for x in _alive_heroes():
					x.defending = m.slam_windup + 0.5
					x.cd = maxf(x.cd, m.slam_windup)
	var adds: Dictionary = ctx.data.c("BOSS_ADDS")
	m.summon_cd -= TICK
	if m.summon_cd <= 0.0:
		m.summon_cd = float(adds["every_s"])
		var up := _alive_monsters().filter(func(x): return x.summoned).size()
		var dir := (m.dir + ctx.rng.randi_range(1, 3)) % 4   # a side or the rear, as seen from the boss
		for i in range(mini(int(adds["count"]), int(adds["max_alive"]) - up)):
			var a := make_monster(ctx.data, ctx.row, int(adds["tier"]))
			a.summoned = true
			a.dir = dir
			a.cd = ctx.rng.randf_range(0.2, a.attack_cd)
			summons.append(a)


## A Crushing Blow that has started winding up lands on schedule, even if the boss is stunned.
func _slam_windup_tick(m: Monster) -> void:
	m.slam_windup -= TICK
	if m.slam_windup > 0.0:
		return
	var slam: Dictionary = ctx.data.c("BOSS_SLAM")
	var amount := float(ctx.data.c("BOSS_DAMAGE_SPLIT")["slam"]) * m.dps * float(slam["every_s"]) / float(maxi(1, m.party_n))
	for x in _alive_heroes():
		var cut := float(slam["defend_cut"]) if x.defending > 0.0 else 0.0
		_hit_hero(x, amount * (1.0 - cut), false, true)


func _monsters_act() -> void:
	var summons: Array = []
	for m in monsters:
		if not m.alive():
			continue
		if m.stun > 0.0:
			if m.boss and m.slam_windup > 0.0:
				_slam_windup_tick(m)
			continue
		m.cd -= TICK
		if m.boss:
			_boss_abilities(m, summons)
		if m.cd > 0.0:
			continue
		m.cd = m.attack_cd
		var target := _pick_target(_rel(m))
		if target == null:
			continue
		var d20 := ctx.rng.randi_range(1, 20)
		if d20 == 1 or (d20 < 20 and d20 + m.atk <= int(round(target.ac))):
			continue
		_hit_hero(target, m.dmg, d20 == 20, m.boss)
	monsters.append_array(summons)

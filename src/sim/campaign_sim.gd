class_name CampaignSim
extends RefCounted
## Plays floors 1-30 with one party: walking, fights, hunger, fatigue, rests, food, potions, recruits.
## Survival rules: GDD §9 and balance.md §5. Party level is assumed equal to the floor (balance.md §3).

## The spec lets the player choose each recruit's class. The simulation assumes one of each,
## recruited on floors RECRUIT_FLOORS in the order SIM_CLASS_ORDER (both in data/balance.json).

var data: BalanceData
var rng := RandomNumberGenerator.new()
var policy := "careful"   # play style, a key of SIM_POLICIES
var pol: Dictionary = {}
var party: Array = []
var satiety := 0.0
var fatigue := 0.0
var food := 0.0
var heal_potions := 0
var res_potions := 0
var bosses_beaten := 0


func _init(p_data: BalanceData, seed_value: int, p_policy: String) -> void:
	data = p_data
	rng.seed = seed_value
	policy = p_policy
	pol = c("SIM_POLICIES")[policy]


func c(key: String) -> Variant:
	return data.c(key)


func run() -> Array:
	satiety = float(c("SATIETY_START"))
	party = [make_hero(str(c("SIM_CLASS_ORDER")[0]), 1)]
	var out: Array = []
	for f in range(1, 31):
		out.append(_play_floor(f))
	return out


# ---- heroes -----------------------------------------------------------------

func make_hero(cls: String, level: int) -> CombatSim.Hero:
	var row := data.row(level)
	var classes: Dictionary = c("CLASSES")
	var cdef: Dictionary = classes[cls]
	var h := CombatSim.Hero.new()
	h.cls = cls
	h.level = level
	h.row = str(cdef["row"])
	h.key_mod = int(row["key_mod"])
	h.con_mod = BalanceData.mod(int(cdef["con"]))
	var dex_mod := h.key_mod if cdef["dex"] == null else BalanceData.mod(int(cdef["dex"]))
	h.max_hp = float(row["hp"][cls])
	h.hp = h.max_hp
	h.ac = 10.0 + dex_mod + int(row["prof"])
	h.atk = int(row["attack_bonus"])
	h.armor = float(row["armor_by_class"][cls])
	h.rarity = float(row["rarity"])
	if cls in ["Doctor", "Occultist", "Martial Artist"]:
		h.pool_max = float(row["pool"])
		h.res = h.pool_max
	if cls in ["Soldier", "Assassin"]:
		h.stamina_max = float(row["stamina"])
		h.stamina = h.stamina_max
	_setup_weapon(h, level)
	if level <= int(c("STARTING_GEAR_FLOORS")):   # nothing found yet: the starting gear (data/party.json, Q-95)
		_starting_gear(h)
	return h


## The class's starting gear (STARTING_GEAR, balance.md §3): on the floors before any found gear is
## expected (STARTING_GEAR_FLOORS), it replaces the expected weapon and armor.
func _starting_gear(h: CombatSim.Hero) -> void:
	var g: Dictionary = c("STARTING_GEAR")[h.cls]
	if int(g["die"]) > 0:   # 0: the Martial Artist keeps her unarmed die
		h.die = int(g["die"])
	h.flat = float(g["flat"])
	h.twin = bool(g["twin"])
	h.weapon_cd = _cooldown(float(g["cd_pts"]) + float(g["armor_pts"]))
	h.armor = float(g["armor"])


## An action's cooldown from the summed weapon and armor cooldown points (balance.md §1, Q-94).
func _cooldown(points: float) -> float:
	return Rules.gear_cooldown(float(c("BASE_ACTION_CD_S")), points, float(c("CD_POINT")), c("CD_SUM_CLAMP"))


## [die, cooldown] of the found melee weapon (die at most max_die) with the best damage per second,
## worn with armor of armor_pts cooldown points.
func _best_melee(f: int, max_die: int, armor_pts: float) -> Array:
	var cut := maxi(1, f - int(c("LAG_FLOORS")))
	var km := int(data.row(f)["key_mod"])
	var best := [1, _cooldown(armor_pts)]
	var best_dps := -1.0
	for w in c("MELEE"):
		var die := int(w[0])
		if die > max_die or int(w[1]) > cut:
			continue
		var cd := _cooldown(float(w[2]) + armor_pts)
		var dps := ((die + 1) / 2.0 + km) / cd
		if dps > best_dps:
			best_dps = dps
			best = [die, cd]
	return best


## The expected found weapon, and the action cooldown from its points plus the armor's (Q-94).
func _setup_weapon(h: CombatSim.Hero, f: int) -> void:
	var row := data.row(f)
	var armor_pts := float(row["armor_cd_pts_by_class"][h.cls])
	var weapon_cd := _cooldown(float(row["weapon_cd_pts"]) + armor_pts)   # the expected weapon, worn with this armor
	match h.cls:
		"Soldier":
			h.die = int(row["weapon_die"])
			h.weapon_cd = weapon_cd
		"Assassin":
			var sb := _best_melee(f, 8, armor_pts)
			var km := float(h.key_mod)
			var rar := float(row["rarity"])
			var twin_dps := (((int(sb[0]) + 1) / 2.0 + km + rar) + ((int(sb[0]) + 1) / 2.0 + rar)) / float(sb[1])
			var one := _best_melee(f, 1 << 30, armor_pts)   # her best single weapon, picked for her own armor
			var single_dps := ((int(one[0]) + 1) / 2.0 + km + rar) / float(one[1])
			if twin_dps > single_dps:
				h.die = int(sb[0])
				h.weapon_cd = float(sb[1])
				h.twin = true
			else:
				h.die = int(one[0])
				h.weapon_cd = float(one[1])
		"Martial Artist":
			h.die = Rules.unarmed_die(f)
			var cut := maxi(1, f - int(c("LAG_FLOORS")))
			var best_dps := -1.0
			for g in c("UNARMED_GEAR"):
				if int(g[1]) > cut:
					continue
				var cd := _cooldown(float(g[2]) + armor_pts)
				var dps := ((h.die + 1) / 2.0 + h.key_mod + float(g[3])) / cd
				if dps > best_dps:
					best_dps = dps
					h.flat = float(g[3])
					h.weapon_cd = cd
		"Doctor":
			var w := _best_melee(f, 12, armor_pts)
			h.die = int(w[0])
			h.weapon_cd = float(w[1])
		"Occultist":   # she casts, so she holds the fastest Short Blade (the Dagger, Q-94)
			h.die = 1
			h.weapon_cd = _cooldown(float(c("OCCULTIST_WEAPON_CD_PTS")) + armor_pts)


func _level_up(f: int) -> void:
	var updated: Array = []
	for old in party:
		var h := make_hero(old.cls, f)
		h.hp = h.max_hp * (old.hp / old.max_hp)
		h.down = old.down
		if h.uses_pool():
			h.res = h.pool_max * (old.res / old.pool_max)
		h.ult_cd = old.ult_cd
		updated.append(h)
	party = updated


# ---- survival ---------------------------------------------------------------

func _alive() -> Array:
	return party.filter(func(h): return h.alive())


func _walk(seconds: float, st: Dictionary) -> void:
	var drain := float(c("SATIETY_DRAIN_PER_MIN")) / 60.0 * seconds
	satiety = maxf(0.0, satiety - drain)
	fatigue += float(c("FATIGUE_PER_MIN")) / 60.0 * seconds
	for h in party:
		if h.down:
			continue
		h.stamina = h.stamina_max   # (ultimate cooldowns don't tick while walking, Q-84)
		if h.uses_pool():
			h.res = minf(h.pool_max, h.res + float(c("OUT_OF_COMBAT_REGEN")) * h.pool_max * seconds)
		if satiety <= 0.0:
			h.hp = maxf(1.0, h.hp - float(c("FAMISHED_HP_LOSS_PER_10S")) * h.max_hp * seconds / 10.0)
	st["time_s"] += seconds
	if satiety < float(c("HUNGRY_BELOW")):
		st["hungry_s"] += seconds
	if satiety < float(c("STARVING_BELOW")):
		st["starving_s"] += seconds
	st["satiety_min"] = minf(st["satiety_min"], satiety)


func _rest_reason() -> String:   # "" when no rest is needed
	if party.any(func(h): return h.down):
		return "down"
	var when: Dictionary = pol["rest"]
	var hp_below := float(when["hp_below"])
	var res_below := float(when["resource_below"])
	var tired := float(c("TIRED_AT")) if str(when["fatigue"]) == "tired" else float(c("EXHAUSTED_AT"))
	if fatigue >= tired:
		return "fatigue"
	if party.any(func(h): return h.alive() and h.hp < hp_below * h.max_hp):
		return "hp"
	var casters := party.filter(func(h): return h.alive() and h.uses_pool())
	if not casters.is_empty():
		var avg := 0.0
		for h in casters:
			avg += h.res / h.pool_max
		if avg / casters.size() < res_below:
			return "resource"
	return ""


func _needs_rest() -> bool:
	return _rest_reason() != ""


func _rest(st: Dictionary) -> void:
	var reason := _rest_reason()
	if reason != "":
		var reasons: Dictionary = st["rest_reasons"]
		reasons[reason] = int(reasons.get(reason, 0)) + 1
	if satiety <= 0.0 and food <= 0.0:
		st["rest_blocked"] += 1   # Famished with no food: can't rest
		return
	var meal := float(c("REST_MEAL_SATIETY")) * party.size()
	var full_meal := food >= meal
	if full_meal:
		food -= meal
		st["food_eaten"] += meal
		satiety = minf(float(c("SATIETY_MAX")), satiety + float(c("REST_MEAL_SATIETY")))
	else:
		st["food_eaten"] += food
		satiety = minf(float(c("SATIETY_MAX")), satiety + food / party.size())
		food = 0.0
		st["short_rests"] += 1
	var weak := not full_meal or satiety < float(c("STARVING_BELOW"))
	for h in party:
		if h.down:
			h.down = false
			h.hp = 1.0
			st["shrine_revives"] += 1
		var pct: float = float(c("REST_HP_BASE")) + float(c("REST_HP_PER_CON_MOD")) * h.con_mod
		h.hp = minf(h.max_hp, h.hp + pct * h.max_hp * (0.5 if weak else 1.0))
		h.res = h.pool_max
		h.stamina = h.stamina_max
	st["fatigue_at_rest"] += fatigue
	fatigue = 0.0 if full_meal else float(c("SHORT_REST_FATIGUE"))
	st["rests"] += 1
	st["time_s"] += float(c("REST_DURATION_S"))


func _snack(st: Dictionary) -> void:
	var style := str(pol["snack"])
	if style == "none" or satiety >= float(c("SNACK_BELOW")):
		return
	var reserve := 2.0 * float(c("REST_MEAL_SATIETY")) * party.size() if style == "reserve" else 0.0
	var snack := float(c("SNACK_SATIETY"))
	var cost := snack * party.size()
	if food - cost >= reserve:
		food -= cost
		st["food_eaten"] += cost
		satiety = minf(float(c("SATIETY_MAX")), satiety + snack)


func _modifiers(ctx: CombatSim.Context) -> void:
	if satiety < float(c("HUNGRY_BELOW")):
		ctx.regen_mult = 1.0 - float(c("HUNGRY_REGEN_CUT"))
	if satiety < float(c("STARVING_BELOW")):
		ctx.dmg_mult = 1.0 - float(c("STARVING_DAMAGE_CUT"))
	var pen: Dictionary = c("FATIGUE_COOLDOWN_PENALTY")
	if fatigue >= float(c("COLLAPSE_AT")):
		ctx.cd_mult = 1.0 + float(pen["collapsing"])
		ctx.hit_pen = int(c("EXHAUSTED_HIT_PENALTY"))
	elif fatigue >= float(c("EXHAUSTED_AT")):
		ctx.cd_mult = 1.0 + float(pen["exhausted"])
		ctx.hit_pen = int(c("EXHAUSTED_HIT_PENALTY"))
	elif fatigue >= float(c("TIRED_AT")):
		ctx.cd_mult = 1.0 + float(pen["tired"])


# ---- fights -----------------------------------------------------------------

func _make_monsters(f: int, kind: String, alive_n: int) -> Array:
	var row := data.row(f)
	var list: Array = []
	if kind == "boss":
		var b := CombatSim.Monster.new()
		b.tier = 5
		b.boss = true
		b.max_hp = float(row["boss_hp"])
		b.hp = b.max_hp
		b.dps = float(row["boss_dps_raw"]) * alive_n / 5.0
		b.party_n = alive_n
		var basic_share := float(c("BOSS_DAMAGE_SPLIT")["basic"])
		b.dmg = basic_share * b.dps * b.attack_cd / 0.62   # the basic-hit share of the budget (about 62% land)
		b.atk = int(row["t3_atk"]) + 2
		b.ac = int(row["t3_ac"]) + 2
		list.append(b)
		return list
	var budget: float = float(c("SIM_FIGHT_BUDGET_T3")[kind]) * alive_n
	var total := 0.0
	if kind == "elite":
		list.append(CombatSim.make_for_floor(data, row, f, 4, rng))
		total += float(data.tier(4)["hp"])
	while total < budget - 0.15 and list.size() < 10:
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
	var counts := [0, 0, 0, 0]
	for m in list:
		m.dir = _attack_dir(m, counts)
		counts[m.dir] += 1
	return list


## Where a monster attacks from (relative to the party facing north): generic monsters and brutes use
## ATTACK_DIRECTION_MIX; other AI profiles use SIM_AI_DIRECTIONS; swarm monsters take the side with
## the fewest monsters so far (`counts`); a pouncer always lands on a side.
func _attack_dir(m: CombatSim.Monster, counts: Array) -> int:
	if bool(m.ab.get("pounce", false)):
		return 1 if rng.randf() < 0.5 else 3
	var how: Variant = "mix"
	if m.ai != "":
		how = c("SIM_AI_DIRECTIONS")[m.ai]
	if how is String and String(how) == "spread":
		var fewest: int = counts.min()
		var dirs: Array[int] = []
		for d in range(4):
			if counts[d] == fewest:
				dirs.append(d)
		return dirs[rng.randi() % dirs.size()]
	var mix: Dictionary = c("ATTACK_DIRECTION_MIX") if how is String else how
	var r := rng.randf()
	if r < float(mix["front"]):
		return 0
	if r < float(mix["front"]) + float(mix["side"]):
		return 1 if rng.randf() < 0.5 else 3
	return 2


## Plays one fight. After a wipe the party reloads at full strength and replays the fight against
## new monsters, up to WIPE_RETRIES times. The per-fight stats (count, length, damage, falls, wins)
## describe the first attempt; every attempt adds its time and counts its wipe. Returns the last
## attempt's result: if that is still a wipe, its kills don't count (the reload undid them).
func _fight(f: int, kind: String, st: Dictionary) -> Dictionary:
	var res := _fight_once(f, kind, st, true)
	var retries := int(c("WIPE_RETRIES"))
	while not res.is_empty() and bool(res["wipe"]) and retries > 0:
		retries -= 1
		res = _fight_once(f, kind, st, false)
	return res


## The play style's fight settings on floor f: a style's "late" entry replaces settings from its
## from_floor on (typical play gets more careful late, Q-90). Only fights read it (make_context);
## rest, snack, rest_before_boss and defib_out read `pol` directly, so "late" can't change those.
func policy_for_floor(f: int) -> Dictionary:
	if not pol.has("late") or f < int(pol["late"]["from_floor"]):
		return pol
	var merged := pol.duplicate()
	for key in pol["late"].keys():
		if key != "from_floor":
			merged[key] = pol["late"][key]
	return merged


## The fight context for floor f in the party's current state (hunger, fatigue, potions in hand).
func make_context(f: int, kind: String) -> CombatSim.Context:
	var ctx := CombatSim.Context.new()
	ctx.data = data
	ctx.row = data.row(f)
	ctx.floor_num = f
	ctx.level = f
	ctx.bosses_beaten = bosses_beaten
	ctx.pol = policy_for_floor(f)
	ctx.rng = rng
	ctx.kind = kind
	ctx.heal_potions = heal_potions
	ctx.res_potions = res_potions
	_modifiers(ctx)
	return ctx


func _fight_once(f: int, kind: String, st: Dictionary, first: bool) -> Dictionary:
	var alive := _alive()
	if alive.is_empty():
		return {}
	var max_total := 0.0
	for h in alive:
		max_total += h.max_hp
	var ctx := make_context(f, kind)
	var sim := CombatSim.new()
	var res := sim.run(party, _make_monsters(f, kind, alive.size()), ctx)
	heal_potions = ctx.heal_potions
	res_potions = ctx.res_potions
	st["potions_used"] += int(res["potions"])
	st["time_s"] += float(res["duration"])
	if first:
		var k: Dictionary = st["fights"][kind]
		k["n"] += 1
		k["dur"] += float(res["duration"])
		k["gross_pct"] += float(res["gross"]) / max_total
		k["net_pct"] += (float(res["gross"]) - float(res["healed"])) / max_total
		if int(res["fallen"]) > 0:
			k["fallen_fights"] += 1
		if bool(res["won"]):
			k["won"] += 1
		for cls in res["spent"].keys():
			var sp: Dictionary = st["spent"]
			sp[cls] = sp.get(cls, 0.0) + float(res["spent"][cls])
			var sn: Dictionary = st["spent_n"]
			sn[cls] = sn.get(cls, 0) + 1
	if bool(res["wipe"]):
		st["wipes"] += 1
		for h in party:   # reload: the party is back before the fight, at full strength
			h.down = false
			h.hp = h.max_hp
			h.res = h.pool_max
	return res


func _new_stats(f: int) -> Dictionary:
	var fights := {}
	for kind in ["regular", "elite", "wanderer", "boss"]:
		fights[kind] = {"n": 0, "dur": 0.0, "gross_pct": 0.0, "net_pct": 0.0, "fallen_fights": 0, "won": 0}
	return {"floor": f, "fights": fights, "wipes": 0, "rests": 0, "short_rests": 0, "rest_blocked": 0,
		"shrine_revives": 0, "potions_used": 0, "food_found": 0.0, "food_eaten": 0.0,
		"satiety_min": 100.0, "satiety_end": 0.0, "food_end": 0.0, "fatigue_at_rest": 0.0,
		"time_s": 0.0, "hungry_s": 0.0, "starving_s": 0.0, "spent": {}, "spent_n": {}, "rest_reasons": {}}


func _play_floor(f: int) -> Dictionary:
	var st := _new_stats(f)
	var boss_floor := f % 5 == 0
	_level_up(f)
	var kinds: Array = []
	var mix: Dictionary = c("FIGHT_MIX")
	var scale := float(c("BOSS_FLOOR_FIGHT_SCALE")) if boss_floor else 1.0
	for kind in mix.keys():
		for i in range(int(round(float(mix[kind]) * scale))):
			kinds.append(kind)
	for i in range(kinds.size() - 1, 0, -1):   # deterministic shuffle
		var j := rng.randi_range(0, i)
		var tmp = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = tmp
	var n := kinds.size()
	var minutes := float(c("FLOOR_MINUTES")["boss" if boss_floor else "regular"])
	var walk_s := maxf(30.0, (minutes * 60.0 - n * float(c("SIM_EST_FIGHT_S")) - (180.0 if boss_floor else 0.0)) / n)
	var recruit_floors: Array[int] = []
	for r in c("RECRUIT_FLOORS"):
		recruit_floors.append(int(r))
	var recruits := recruit_floors.has(f) and party.size() < 5
	var members := mini(5, party.size() + (1 if recruits else 0))
	var budget := float(c("FOOD_BUDGET_PER_MEMBER")) * members * minutes / 60.0
	var sources: Dictionary = c("FOOD_SOURCES")
	var expected_t3 := 0.0
	for kind in kinds:
		expected_t3 += float(c("SIM_FIGHT_BUDGET_T3")[kind]) * members
	var kill_rate := budget * float(sources["kills"]) / expected_t3
	var walk_food := budget * (float(sources["placed"]) + float(sources["grass"])) / n
	if f >= int(c("LATE_HEAL_POTIONS_FROM")) and not boss_floor:   # fewer healing potions late (Q-87)
		heal_potions += ceili(float(c("LATE_HEAL_POTIONS_PER_MEMBER")) * members)
	else:
		heal_potions += int(c("HEAL_POTIONS_PER_MEMBER")) * members
	res_potions += int(c("RESOURCE_POTIONS_PER_CASTER")) * party.filter(func(h): return h.uses_pool()).size()
	var recruit_at := n / 2 if recruits else -1
	for i in range(n):
		if i == recruit_at:
			var h := make_hero(str(c("SIM_CLASS_ORDER")[party.size()]), f)
			party.append(h)
			if h.uses_pool():
				res_potions += int(c("RESOURCE_POTIONS_PER_CASTER"))
		_walk(walk_s, st)
		food += walk_food
		st["food_found"] += walk_food
		var kind: String = kinds[i]
		var res := _fight(f, kind, st)
		if not res.is_empty() and not bool(res["wipe"]):
			var found := float(res["killed_t3"]) * kill_rate
			food += found
			st["food_found"] += found
		fatigue += float(c("FATIGUE_PER_FIGHT")[kind])
		_after_fight_revive()
		_heal_between_fights(f)
		if (i + 1) % int(c("SAFE_ROOM_EVERY_FIGHTS")) == 0 and _needs_rest():
			_rest(st)
		_snack(st)
	if boss_floor:
		_walk(walk_s, st)
		if bool(pol["rest_before_boss"]) and _needs_rest():
			_rest(st)   # the boss arena has a safe room before it
		var res := _fight(f, "boss", st)
		if not res.is_empty() and bool(res["won"]):
			bosses_beaten += 1
		elif not res.is_empty():
			bosses_beaten += 1   # still lost after every retry; counted as beaten so the campaign continues
		fatigue += float(c("FATIGUE_PER_FIGHT")["boss"])
		_after_fight_revive()
		_heal_between_fights(f)
	st["satiety_end"] = satiety
	st["food_end"] = food
	return st


## Healing between fights (SIM_POLICIES heal_out, Q-92): the Doctor, if she's up, Cures the member with
## the lowest HP share while anyone is below `below` of max HP and her Faith stays at `keep` of her pool or more.
func _heal_between_fights(f: int) -> void:
	var how: Variant = pol.get("heal_out")
	if not how is Dictionary:
		return
	var below := float(how["below"])
	var keep := float(how["keep"])
	for doc in party:
		if doc.cls != "Doctor" or not doc.alive():
			continue
		while doc.res - CombatSim.CURE_FAITH >= keep * doc.pool_max:
			var low: Array = party.filter(func(x): return x.alive() and x.hp < below * x.max_hp)
			if low.is_empty():
				return
			low.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
			var target: CombatSim.Hero = low[0]
			doc.res -= CombatSim.CURE_FAITH
			target.hp = minf(target.max_hp, target.hp + CombatSim.cure_amount(data, f, target, doc.key_mod))


func _after_fight_revive() -> void:
	if not bool(pol["defib_out"]) or bosses_beaten < 2:
		return
	for doc in party:
		if doc.cls == "Doctor" and doc.alive():
			for h in party:
				var cost := float(c("DEFIB_OUT_OF_COMBAT_COST"))
				if h.down and doc.res >= cost:
					doc.res -= cost
					h.down = false
					h.hp = 0.25 * h.max_hp

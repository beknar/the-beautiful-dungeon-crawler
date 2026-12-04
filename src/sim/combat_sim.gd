class_name CombatSim
extends RefCounted
## Fixed-step combat simulation used by the balance simulation (NFR-BAL-02).
## Rules come from GDD §8, class-abilities.md and balance.md; numbers come from data/balance.json.
## Every random draw goes through the RandomNumberGenerator in the Context (NFR-DET-01).
## Simplifications are listed in reports/balance_sim.md.

const TICK := 0.1
const MAX_FIGHT_S := 900.0
const CURE_FAITH := 10.0   # Doctor's Cure costs 10 Faith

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
	var name := ""     # live game: the member's name (PTY-04); "" shows the class
	var looks := ""    # live game: one of data/party.json's looks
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
	var rarity := 0.0      # the weapon's rarity bonus per hit (Q-06); the simulation uses its floor's expected bonus
	var off_die := 0       # a twin-wielder's off-hand die and rarity, if they differ from the main hand's
	var off_rarity := -1.0 #   (0 / -1: the same as the main hand, as in the simulation)
	var ranged := false    # live game: holds a ranged weapon; it shoots with DEX (INV-10)
	var ammo := ""         # live game: the ammunition the held ranged weapon uses
	var dex_mod := 0       # DEX modifier: ranged damage (CMB-07)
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
	var bleeds: Array = []   # Bleeding stacks (GDD §8.4): [seconds left, HP per second] each
	var poison_left := 0.0
	var poison_dps := 0.0
	var slowed := 0.0        # Slowed: cooldowns ×2 (GDD §8.4)
	var weak_left := 0.0     # Weakened (Q-45, Acts II–VI): deals weak_amt less damage while it lasts
	var weak_amt := 0.0
	var shield := 0.0        # the share a carried shield blocks while Defending (CMB-11); 0 = no shield
	var attrs: Dictionary = {}   # "str", "dex", "con", "int", "wis", "cha" -> score 1-30 (ATR-01, Progression)
	var xp := 0.0                # live game: XP toward the next level (PRG-01)
	var free_points := 0         # live game: stat points still to place (PRG-02, Q-42)
	var ult_train := 0.0         # live game: XP earned toward training the ultimate (class-abilities.md)
	var satiety := -1.0          # live game: 0-100 (SRV-01, Survival); -1 until set (the simulation keeps the party's)
	var fatigue := 0.0           # live game: rises over time and with fights (SRV-01)
	var fx: Dictionary = {}      # live game: status effects (Status, STS-01)
	var cd_points := 0.0         # live game: the gear's cooldown points (Gear), for speed potions
	var speed_left := 0.0        # live game: a speed potion's time left (CMB-12)
	var speed_pts := 0.0         # its cooldown points (negative: faster)
	var parry_left := 0.0        # simulation: Eye of the Storm's parry (every hit while it lasts)
	var haste_left := 0.0        # simulation: Hasted (Eye of the Storm III): cooldowns run twice as fast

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
	# A monster type from data/monsters.json (Q-45). Generic monsters have none of these.
	var type_id := ""
	var ai := ""
	var ab: Dictionary = {}   # its abilities
	var move_cd := 0.6        # seconds per step
	var fled := false
	var ambushed := false     # its ambush crit is spent
	var struck := false       # it has attacked once this fight
	var curl_used := false
	var curl_left := 0.0
	var timed_cd := 0.0       # time to its timed ability
	var timed_windup := 0.0
	var heal_cd := 0.0        # a medic's time to its next heal
	var squad_called := false # a miniboss's Call the Squad is spent (The Commander, bestiary.md)

	func alive() -> bool:
		return hp > 0.0 and not fled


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
var shield_left := 0.0      # Hold the Line III: the party is Shielded
var gross := 0.0
var healed := 0.0
var fallen: Dictionary = {}
var potions_used := 0
var killed_t3 := 0.0
var grappled_left := 0.0   # Grappled party (Q-45 abilities): recorded only, since the simulated party never steps
var knockbacks := 0
var out_mult := 1.0        # the acting hero's damage multiplier (Weakened), set only during _act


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


## A monster of type `id` from data/monsters.json: its tier's stats plus its AI and abilities (Q-45).
static func make_typed(data: BalanceData, row: Dictionary, id: String) -> Monster:
	var rec: Dictionary = data.monster_types[id]
	var m := make_monster(data, row, int(rec["tier"]))
	m.type_id = id
	m.ai = String(rec.get("ai", ""))
	m.ab = (rec.get("abilities", {}) as Dictionary).duplicate(true)   # its own copy, not the shared data
	m.move_cd = float(rec.get("move_cd_s", 0.6))
	if bool(rec.get("miniboss", false)):   # a quest miniboss's own tuning (MINIBOSS_HP_MULT, MINIBOSS_DMG_MULT)
		var f := str(int(row["floor"]))
		m.max_hp *= float((data.c("MINIBOSS_HP_MULT") as Dictionary).get(f, 1.0))
		m.hp = m.max_hp
		m.dmg *= float((data.c("MINIBOSS_DMG_MULT") as Dictionary).get(f, 1.0))
	if m.ab.has("timed"):
		m.timed_cd = float(m.ab["timed"]["every_s"])
	if m.ab.has("medic"):
		m.heal_cd = float(m.ab["medic"]["every_s"])
	return m


## HP a level-`level` Doctor's Cure gives `target`: a share of max HP (0.15 + 0.01 per level, capped at
## HEAL_CAPS.cure, Q-90) plus her WIS mod, ×1.25 below 25% HP (Triage Instinct). Used in and out of combat.
static func cure_amount(data: BalanceData, level: int, target: Hero, wis: float) -> float:
	var pct := minf(float(data.c("HEAL_CAPS")["cure"]), 0.15 + 0.01 * level)
	var amount := pct * target.max_hp + wis
	if target.hp < 0.25 * target.max_hp:
		amount *= 1.25   # Triage Instinct
	return amount


## The share of max HP the Doctor's Triage heals at a given special-move rank: 5% + 5% per rank,
## capped at HEAL_CAPS.triage (Q-90). Used by the simulation and the game's action.
static func triage_share(data: BalanceData, rank: int) -> float:
	return minf(float(data.c("HEAL_CAPS")["triage"]), 0.05 + 0.05 * rank)


## Stamina regained per second (all the time, in or out of combat), before modifiers like Hunger.
static func stamina_regen(data: BalanceData, h: Hero) -> float:
	return float(data.c("STAMINA_REGEN_BASE")) + float(data.c("STAMINA_REGEN_PER_CON")) * h.con_mod


## A random monster type of tier t for floor f's act, or a generic monster if the act has none.
## Draws from rng only when there's a type to pick. On FLANKER_WEIGHT_FLOORS, hunter and ambusher
## types are drawn FLANKER_TYPE_WEIGHT as often as the others of their tier (Q-92).
static func make_for_floor(data: BalanceData, row: Dictionary, f: int, t: int, rng: RandomNumberGenerator) -> Monster:
	var ids := data.act_types(data.act_of(f), t)
	if ids.is_empty():
		return make_monster(data, row, t)
	var weighted := (data.c("FLANKER_WEIGHT_FLOORS") as Array).any(func(x): return int(x) == f)   # JSON numbers are floats
	var weights: Array[float] = []
	var total := 0.0
	var mixed := false
	for id in ids:
		var w := 1.0
		if weighted and String(data.monster_types[id].get("ai", "")) in ["hunter", "ambusher"]:
			w = float(data.c("FLANKER_TYPE_WEIGHT"))
		if not weights.is_empty() and w != weights[0]:
			mixed = true
		weights.append(w)
		total += w
	if not mixed:   # all weights equal: the plain draw, so other floors' random streams don't change
		return make_typed(data, row, ids[rng.randi() % ids.size()])
	var r := rng.randf() * total
	for i in ids.size():
		r -= weights[i]
		if r < 0.0:
			return make_typed(data, row, ids[i])
	return make_typed(data, row, ids[ids.size() - 1])


func run(p_heroes: Array, p_monsters: Array, p_ctx: Context) -> Dictionary:
	heroes = p_heroes
	monsters = p_monsters
	ctx = p_ctx
	for h in heroes:
		h.spent = 0.0
		h.hidden_ready = true
		h.bleeds = []   # statuses from monster abilities don't outlast a fight (a simplification)
		h.poison_left = 0.0
		h.poison_dps = 0.0
		h.slowed = 0.0
		h.weak_left = 0.0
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
	return Rules.level_mult(ctx.level, float(ctx.data.c("DAMAGE_PER_LEVEL")))


func _k() -> float:
	return float(ctx.row["k_factor"])


func _rank() -> int:
	return Progression.special_rank(ctx.data, ctx.level)


func _action_cd(h: Hero, base: float) -> float:   # Slowed is in _tick_timers: cooldowns run at half speed
	return Rules.action_cooldown(base, ctx.cd_mult, float(ctx.data.c("MIN_ACTION_CD_S")))


func _ult_cooldown(h: Hero) -> float:   # seconds of combat (ULT_COOLDOWNS, Q-90), cut by CHA
	return Progression.ult_cooldown(ctx.data, h.cls, Progression.attr_mod(h, "cha"))


func _ult_ready(h: Hero) -> bool:
	var unlock := int(ctx.data.c("ULTIMATE_LEVEL")) + int(ctx.data.c("SIM_ULT_TRAINING_LEVELS"))   # unlock + training
	if ctx.level < unlock or h.ult_cd > 0.0 or ctx.cd_mult >= 1.5:
		return false
	match str(ctx.pol.get("ults", "save")):
		"ready":
			return true
		"big":
			return ctx.kind == "elite" or ctx.kind == "boss"
	if ctx.kind == "elite" or ctx.kind == "boss" or ctx.kind == "miniboss":
		return true
	return _alive_heroes().any(func(x): return x.hp < 0.3 * x.max_hp)


## A heal. A single heal (not a heal-over-time tick) also removes one Bleeding stack, the one
## closest to running out (GDD §8.4).
func _heal(target: Hero, amount: float, single: bool = true) -> void:
	if target.down:
		return
	var mult := 1.0
	if target.wounded > 0.0:
		mult *= 1.0 - float(ctx.data.c("WOUNDED_HEALING_CUT"))
	var before := target.hp
	target.hp = minf(target.max_hp, target.hp + amount * mult)
	healed += target.hp - before
	if single:
		_strip_bleed(target)


## Any heal removes one Bleeding stack, the one closest to running out (GDD §8.4). A heal over time
## removes one when it's applied, not on every tick.
func _strip_bleed(target: Hero) -> void:
	if target.bleeds.is_empty():
		return
	var shortest := 0
	for i in range(1, target.bleeds.size()):
		if float(target.bleeds[i][0]) < float(target.bleeds[shortest][0]):
			shortest = i
	target.bleeds.remove_at(shortest)


func _revive(target: Hero, pct: float) -> void:
	revive_hero(target, pct)


## Brings an unconscious member back with pct of max HP (Defibrillate, shrines, the revive scroll).
## Returns false if they weren't down.
static func revive_hero(target: Hero, pct: float) -> bool:
	if not target.down:
		return false
	target.down = false
	target.hp = pct * target.max_hp
	return true


func _roll_hit(atk: int, ac: int) -> int:   # Rules.Roll: 0 miss, 1 hit, 2 crit
	return Rules.roll_hit(ctx.rng, atk + ctx.hit_pen, ac, _crit_chance())


func _crit_chance() -> float:
	return float(ctx.data.c("CRIT_CHANCE"))


func _crit_mult() -> float:
	return float(ctx.data.c("CRIT_MULT"))


## Damage to a monster. `melee` marks weapon blows, which Hard Shell (melee_taken) cuts.
func _damage_monster(m: Monster, amount: float, melee: bool = false) -> void:
	if not m.alive():
		return
	var mult := ctx.dmg_mult * out_mult
	if m.cursed > 0.0:
		mult *= 1.0 + m.curse_amt
	if not m.ab.is_empty():
		mult *= float(m.ab.get("damage_taken", 1.0))
		if melee:
			mult *= float(m.ab.get("melee_taken", 1.0))
		if m.curl_left > 0.0:
			mult *= float(m.ab["curl_up"]["taken"])
	m.hp -= amount * mult
	if m.hp <= 0.0:
		_count_kill(m)
		_on_death(m)
	elif not m.ab.is_empty():
		_after_wound(m)


## Stuns a monster for `secs` (half on a boss, if `halve_boss`), unless its type is immune (`immune`
## holds "stunned", Q-45).
func _stun(m: Monster, secs: float, halve_boss := true) -> void:
	if "stunned" in (m.ab.get("immune", []) as Array):
		return
	m.stun = maxf(m.stun, secs * (0.5 if m.boss and halve_boss else 1.0))


func _kill_monster(m: Monster) -> void:
	if not m.alive():
		return
	m.hp = 0.0
	_count_kill(m)
	_on_death(m)


## A wounded monster may curl up (once) or run away (Q-45 abilities).
func _after_wound(m: Monster) -> void:
	if m.ab.has("curl_up") and not m.curl_used:
		var curl: Dictionary = m.ab["curl_up"]
		if m.hp < float(curl["below_hp"]) * m.max_hp:
			m.curl_used = true
			m.curl_left = float(curl["duration_s"])
			m.cd = maxf(m.cd, m.curl_left)   # no attacks while curled up
	if m.ab.has("call_squad") and not m.squad_called and m.hp < float(m.ab["call_squad"]["below_hp"]) * m.max_hp:
		m.squad_called = true   # its squad crawls in from the rear
		for k in int(m.ab["call_squad"]["count"]):
			var add := make_typed(ctx.data, ctx.row, String(m.ab["call_squad"]["monster"]))
			add.dir = (facing + 2) % 4
			add.cd = ctx.rng.randf_range(0.2, add.attack_cd)
			add.summoned = true
			monsters.append(add)
	if m.ab.has("flee_below") and m.hp < float(m.ab["flee_below"]) * m.max_hp:
		m.fled = true   # gone: no kill, so no kill food


## A dying monster's on_death ability: Poisoned on the row facing it.
func _on_death(m: Monster) -> void:
	if not m.ab.has("on_death"):
		return
	var d: Dictionary = m.ab["on_death"]
	var turn := float(ctx.data.c("TURN_S"))
	for x in Rules.target_pool(heroes, _rel(m)):
		x.poison_dps = maxf(x.poison_dps, float(d["pct_max_hp_per_turn"]) * x.max_hp / turn)
		x.poison_left = maxf(x.poison_left, float(d["turns"]) * turn)


func _count_kill(m: Monster) -> void:   # kill food comes from regular monsters only
	if not m.boss and not m.summoned:
		killed_t3 += float(ctx.data.tier(m.tier)["hp"])


func _weapon_hit(h: Hero, mult: float, use_mod: bool = true) -> float:
	var mod := float(h.key_mod) if use_mod else 0.0
	return Rules.weapon_damage(ctx.rng, h.die, mod, float(ctx.row["rarity"]), h.flat, _lvl_mult()) * mult


## A weapon attack. Returns true if it landed on the monster (not a miss, not reflected).
func _attack(h: Hero, target: Monster, mult: float = 1.0) -> bool:
	var dmg := Rules.hero_weapon_attack(ctx.rng, h, h.atk + ctx.hit_pen, target.ac, float(ctx.row["rarity"]),
			_lvl_mult(), mult, _crit_chance(), _crit_mult(), bool(ctx.data.c("OFFHAND_ADDS_STAT_MOD")))
	if dmg == 0.0:
		return false
	return _melee_blow(h, target, dmg)


## A melee blow that has hit: Reflecting may turn it back on the attacker (GDD §8.4), otherwise
## it lands as melee damage. Returns true if it landed on the monster.
func _melee_blow(h: Hero, target: Monster, dmg: float) -> bool:
	var reflect := float(target.ab.get("reflect_melee", 0.0))
	if reflect > 0.0 and ctx.rng.randf() < reflect:
		_apply_damage(h, dmg)   # the attacker takes the hit as it was rolled
		return false
	_damage_monster(target, dmg, true)
	return true


## Returns the primary target if the spell hit it, else null. `melee`: a melee strike (Ki attacks,
## Q-93): Reflecting can turn the whole strike back, and "melee taken" cuts apply to every target.
func _spell(h: Hero, source_dmg: float, targets: int, roll: bool, melee := false) -> Monster:
	var faced := _faced()
	if faced.is_empty():
		return null
	faced.sort_custom(func(a, b): return a.hp < b.hp)
	var primary: Monster = faced[0]
	var base := Rules.spell_damage(source_dmg, _k())
	if roll:
		var r := _roll_hit(h.atk, primary.ac)
		if r == Rules.Roll.MISS:
			return null
		if r == Rules.Roll.CRIT:
			base *= _crit_mult()
	if melee:
		if not _melee_blow(h, primary, base):
			return null
	else:
		_damage_monster(primary, base)
	var n := 1
	for m in faced:
		if n >= targets:
			break
		if m != primary:
			if melee:
				_melee_blow(h, m, base * 0.5)   # each melee hit can be reflected (Q-93)
			else:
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
	if ctx.kind != "boss":   # some styles save mana potions for bosses (Q-91)
		res_at = float(ctx.pol.get("potion_res_non_boss", res_at))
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
		h.cd -= TICK * (0.5 if h.slowed > 0.0 else 1.0) * (2.0 if h.haste_left > 0.0 else 1.0)   # Slowed ×2, Hasted ×0.5 cooldowns (GDD §8.4)
		h.parry_left -= TICK
		h.haste_left -= TICK
		h.ult_cd -= TICK   # ultimate cooldowns tick only in combat (Q-84)
		h.wounded -= TICK
		h.defending -= TICK
		for k in h.abil.keys():
			h.abil[k] -= TICK
		if h.uses_pool():
			h.res = minf(h.pool_max, h.res + (regen_base + regen_mod * h.key_mod) * ctx.regen_mult * TICK)
		if h.stamina_max > 0.0:
			h.stamina = minf(h.stamina_max, h.stamina + stamina_regen(ctx.data, h) * ctx.regen_mult * TICK)
		if h.regen_left > 0.0:
			h.regen_left -= TICK
			_heal(h, h.regen_rate * TICK, false)
		h.slowed -= TICK
		h.weak_left -= TICK
		_tick_dots(h)
	guard_left -= TICK
	grappled_left -= TICK
	sanct_left -= TICK
	second_wind_left -= TICK
	shield_left -= TICK
	for m in monsters:
		if not m.alive():
			continue
		m.stun -= TICK
		m.cursed -= TICK
		m.curl_left -= TICK
		if m.dot_left > 0.0:
			m.dot_left -= TICK
			_damage_monster(m, m.dot_dps * TICK)


## Poisoned and Bleeding on a hero (GDD §8.4). Damage over time skips armor.
func _tick_dots(h: Hero) -> void:
	var dmg := 0.0
	if h.poison_left > 0.0:
		h.poison_left -= TICK
		dmg += h.poison_dps * TICK
		if h.poison_left <= 0.0:
			h.poison_dps = 0.0
	for i in range(h.bleeds.size() - 1, -1, -1):
		var stack: Array = h.bleeds[i]
		stack[0] = float(stack[0]) - TICK
		dmg += float(stack[1]) * TICK
		if float(stack[0]) <= 0.0:
			h.bleeds.remove_at(i)
	if dmg > 0.0:
		_apply_damage(h, dmg)


# ---- hero decisions ---------------------------------------------------------

func _act(h: Hero) -> void:
	if _drink_if_needed(h):
		return
	out_mult = 1.0 - h.weak_amt if h.weak_left > 0.0 else 1.0   # Weakened (Q-45)
	_act_class(h)
	out_mult = 1.0


func _act_class(h: Hero) -> void:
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
			_stun(m, stun)
		guard_left = 6.0
		if ctx.level >= 28:   # rank III: the party is Shielded too
			shield_left = 8.0
		h.ult_cd = _ult_cooldown(h)
		h.cd = _action_cd(h, h.weapon_cd)
		return
	if h.abil.get("bash", 0.0) <= 0.0 and h.stamina >= 25.0:   # Shield Bash
		for m in _faced():
			_stun(m, 4.0 + _rank())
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
			_melee_blow(h, target, _weapon_hit(h, 5.0 if ctx.level >= 18 else 4.0) * 2.0)
		h.ult_cd = _ult_cooldown(h)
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
		if _attack(h, target):   # the bleed needs the blow to land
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
		h.parry_left = 2.5   # she parries every hit while it lasts
		if ctx.level >= 28:
			h.haste_left = 6.0
		h.ult_cd = _ult_cooldown(h)
		h.cd = _action_cd(h, 2.5)
		return
	var unlocked := mini(KI_ATTACKS.size(), 2 + 2 * mini(4, ctx.bosses_beaten))
	var reserve := _reserve(h, 0.2)
	for i in range(unlocked - 1, -1, -1):
		var cost := float(KI_ATTACKS[i][0])
		if h.res - cost >= reserve:
			_spend(h, cost)
			var burst := 1 if i < 2 else (3 if i < 8 else 5)
			_spell(h, float(KI_ATTACKS[i][1]), burst, true, true)   # Ki strikes are melee (Q-93)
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
			if ctx.level >= 18 and m.alive():   # rank II: the targets Burn for 4 s (STATUS_DEFAULTS burn_share every 0.5 s)
				m.dot_dps = maxf(m.dot_dps if m.dot_left > 0.0 else 0.0, float(ctx.data.c("STATUS_DEFAULTS")["burn_share"]) / 0.5 * power * _k())
				m.dot_left = maxf(m.dot_left, 4.0)
		h.ult_cd = _ult_cooldown(h)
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
		h.ult_cd = _ult_cooldown(h)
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
				_heal(x, triage_share(ctx.data, _rank()) * x.max_hp)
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
		if low.hp < 0.6 * s * low.max_hp and h.abil.get("cure", 0.0) <= 0.0 and h.res >= CURE_FAITH:
			_spend(h, CURE_FAITH)
			_heal(low, cure_amount(ctx.data, ctx.level, low, wis))
			h.abil["cure"] = 6.0
			h.cd = _action_cd(h, 2.0)
			return
		if low.hp < 0.8 * s * low.max_hp and ctx.bosses_beaten >= 1 and low.regen_left <= 0.0 and h.abil.get("regen", 0.0) <= 0.0 and h.res >= 18.0:
			_spend(h, 18.0)
			low.regen_left = 10.0
			low.regen_rate = 0.02 * low.max_hp
			_strip_bleed(low)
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
			_stun(target, 1.0, false)
		h.abil["dart"] = 8.0
		h.cd = _action_cd(h, 2.0)
		return
	h.cd = _action_cd(h, 1.0)


# ---- monster decisions ------------------------------------------------------

## Who a monster attacking from relative direction `rel` hits: a random member it can reach, or for a
## hunter (Q-45), HUNTER_FOCUS_CHANCE of the time, the one with the least HP (Q-92 option b).
func _pick_target(rel: int, m: Monster = null) -> Hero:
	var front := heroes.filter(func(x): return x.alive() and x.row == "front")
	var pool := Rules.target_pool(heroes, rel)
	if pool.is_empty():
		return null
	var target: Hero
	if m != null and m.ai == "hunter" and ctx.rng.randf() < float(ctx.data.c("HUNTER_FOCUS_CHANCE")):
		target = pool[0]
		for x in pool:
			if x.hp < target.hp:
				target = x
	else:
		target = pool[ctx.rng.randi() % pool.size()]
	if guard_left > 0.0 and target.row == "back":
		for x in front:
			if x.cls == "Soldier":
				return x
	return target


## `from_rel`: the direction the hit comes from, relative to the party's facing (-1 = no direction).
## A back-row member hit from a side or the rear takes BACK_ROW_FLANK_TAKEN of it (CMB-15, Q-92).
func _hit_hero(target: Hero, raw: float, crit: bool, wound: bool, from_rel: int = -1) -> void:
	if target.parry_left > 0.0:   # Eye of the Storm: she parries every hit
		return
	var dmg := Rules.monster_damage(ctx.rng, raw, target.armor, _crit_mult() if crit else 1.0)
	dmg *= Rules.flank_taken(target.row, from_rel, float(ctx.data.c("BACK_ROW_FLANK_TAKEN")))
	if guard_left > 0.0 and target.cls == "Soldier":
		dmg *= 0.5
	if sanct_left > 0.0:
		dmg *= 0.5
	if shield_left > 0.0:   # Hold the Line III
		dmg *= 1.0 - float(ctx.data.c("HOLD_THE_LINE_SHIELDED"))
	if wound:
		target.wounded = 6.0
	_apply_damage(target, dmg)


## Takes damage off a hero's HP (counted as damage taken): they fall at 0, unless Second Wind is up.
func _apply_damage(target: Hero, dmg: float) -> void:
	if target.down:
		return
	gross += dmg
	target.hp -= dmg
	if target.hp <= 0.0:
		if second_wind_left > 0.0:
			second_wind_left = 0.0
			target.hp = 0.4 * target.max_hp
			return
		target.hp = 0.0
		target.down = true
		fallen[target] = true
		target.bleeds = []   # a fallen member's statuses end, so a revive doesn't restart them
		target.poison_left = 0.0
		target.poison_dps = 0.0
		target.slowed = 0.0
		target.weak_left = 0.0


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
			var a := make_for_floor(ctx.data, ctx.row, ctx.floor_num, int(adds["tier"]), ctx.rng)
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
		if m.ab.has("timed") and _timed_ability(m):
			continue   # winding up, or it just used it instead of a basic attack
		if m.ab.has("medic") and _medic_heal(m):
			continue   # it healed an ally instead of attacking
		if m.curl_left > 0.0 or m.cd > 0.0:
			continue
		m.cd = m.attack_cd
		var ranged: bool = m.ab.has("ranged")
		var rel := _rel(m)   # where the attack comes from, before an ambusher comes round to the front
		var target := _pick_target(-1 if ranged else rel, m)   # a shooter reaches either row (Q-45)
		if target == null:
			continue
		var r: int
		if bool(m.ab.get("ambush_crit", false)) and not m.ambushed:
			m.ambushed = true
			r = Rules.Roll.CRIT   # Ambush Bite: the first attack from hiding is a critical hit
		else:
			r = Rules.roll_hit(ctx.rng, m.atk, int(round(target.ac)), _crit_chance())
		_after_first_strike(m)
		if r == Rules.Roll.MISS:
			continue
		var raw: float = m.dmg * (float(m.ab["ranged"]["mult"]) if ranged else 1.0)
		_hit_hero(target, raw, r == Rules.Roll.CRIT, m.boss, rel)
		_apply_on_hit(m, target, m.ab.get("on_hit", []))
	monsters.append_array(summons)


## A medic (`medic` in data/monsters.json, Q-45) heals the most-hurt living monster below
## MEDIC_HEAL_BELOW of its max HP for heal_pct of that HP, every every_s seconds. Returns true if it
## healed, which takes its action.
func _medic_heal(m: Monster) -> bool:
	m.heal_cd -= TICK
	if m.heal_cd > 0.0 or m.cd > 0.0:
		return false
	var med: Dictionary = m.ab["medic"]
	var patient: Monster = null
	for o in _alive_monsters():
		if o.hp < float(ctx.data.c("MEDIC_HEAL_BELOW")) * o.max_hp and (patient == null or o.hp / o.max_hp < patient.hp / patient.max_hp):
			patient = o
	if patient == null:
		return false
	patient.hp = minf(patient.max_hp, patient.hp + float(med["heal_pct"]) * patient.max_hp)
	m.heal_cd = float(med["every_s"])
	m.cd = m.attack_cd
	return true


## An ambusher flanks only for its opening attack (Q-92 option c): once it has struck, it comes round
## to the party's front, if AMBUSHER_THEN_FRONT is on.
func _after_first_strike(m: Monster) -> void:
	if m.struck:
		return
	m.struck = true
	if m.ai == "ambusher" and bool(ctx.data.c("AMBUSHER_THEN_FRONT")):
		m.dir = facing


## Statuses a monster's hit can cause (`on_hit` in data/monsters.json). Rolls only for chances under 1.
func _apply_on_hit(m: Monster, target: Hero, effects: Array) -> void:
	for e: Dictionary in effects:
		if target.down:
			return
		var chance := float(e.get("chance", 1.0))
		if chance < 1.0 and ctx.rng.randf() >= chance:
			continue
		match String(e["status"]):
			"bleeding":
				_add_bleed(target, m, int(e.get("stacks", 1)), float(e["duration_s"]))
			"slowed":
				target.slowed = maxf(target.slowed, float(e["duration_s"]))
			"grappled":
				grappled_left = maxf(grappled_left, float(e["duration_s"]))   # the simulated party never steps
			"poisoned":   # Q-45: `share` of the monster's raw hit per second, for duration_s
				target.poison_dps = maxf(target.poison_dps, float(e["share"]) * m.dmg)
				target.poison_left = maxf(target.poison_left, float(e["duration_s"]))
			"weakened":   # Q-45: the member deals `amount` less damage for duration_s
				target.weak_amt = maxf(target.weak_amt if target.weak_left > 0.0 else 0.0, float(e["amount"]))
				target.weak_left = maxf(target.weak_left, float(e["duration_s"]))


## Bleeding stacks from monster m: each takes MONSTER_BLEED_TICK_SHARE of its raw hit every 0.5 s, with
## its own timer, up to BLEED_MAX_STACKS (a new stack then replaces the one closest to running out).
func _add_bleed(h: Hero, m: Monster, stacks: int, duration: float) -> void:
	var per_s := float(ctx.data.c("MONSTER_BLEED_TICK_SHARE")) * m.dmg / 0.5
	for i in stacks:
		if h.bleeds.size() < int(ctx.data.c("BLEED_MAX_STACKS")):
			h.bleeds.append([duration, per_s])
			continue
		var shortest := 0
		for j in range(1, h.bleeds.size()):
			if float(h.bleeds[j][0]) < float(h.bleeds[shortest][0]):
				shortest = j
		h.bleeds[shortest] = [duration, per_s]


## A monster's timed ability (Impale, Quill Shake, Headbutt). Returns true while it winds up and on
## the tick it lands, so the monster makes no basic attack then.
func _timed_ability(m: Monster) -> bool:
	var t: Dictionary = m.ab["timed"]
	if m.timed_windup > 0.0:
		m.timed_windup -= TICK
		if m.timed_windup <= 0.0:
			_land_timed(m, t)
		return true
	m.timed_cd -= TICK
	if m.timed_cd > 0.0:
		return false
	m.timed_cd = float(t["every_s"])
	if float(t.get("windup_s", 0.0)) > 0.0:
		m.timed_windup = float(t["windup_s"])
		return true
	_land_timed(m, t)
	return true


func _land_timed(m: Monster, t: Dictionary) -> void:
	m.cd = maxf(m.cd, m.attack_cd)   # it counts as the monster's action
	var raw := m.dmg * float(t["mult"])
	var effects: Array = t.get("on_hit", [])
	if String(t["target"]) == "party":   # an area hit: no roll
		for x in _alive_heroes():
			_hit_hero(x, raw, false, false, _rel(m))
			_apply_on_hit(m, x, effects)
		return
	var target: Hero
	if String(t["target"]) == "front":   # a front-row member it can reach, if any
		var pool := Rules.target_pool(heroes, _rel(m))
		var front := pool.filter(func(x): return x.row == "front")
		if not front.is_empty():
			pool = front
		if pool.is_empty():
			return
		target = pool[ctx.rng.randi() % pool.size()]
	else:
		target = _pick_target(_rel(m), m)
		if target == null:
			return
	var r := Rules.roll_hit(ctx.rng, m.atk, int(round(target.ac)), _crit_chance())
	if r == Rules.Roll.MISS:
		return
	_hit_hero(target, raw, r == Rules.Roll.CRIT, false, _rel(m))
	_apply_on_hit(m, target, effects)
	if int(t.get("knockback", 0)) > 0:
		_knock_back_party(int(t["knockback"]), m)


## The party is Knocked Back away from `source` (GDD §8.4). A monster on the far side blocks it; the
## simulation has no map, so otherwise a wall is right behind it KNOCKBACK_WALL_CHANCE of the time.
## Blocked: every member takes collision damage and loses COLLISION_STUN_S. Not blocked: the party
## slides back and every monster needs a step per tile to close in, for its basic and timed attacks.
func _knock_back_party(tiles: int, source: Monster) -> void:
	knockbacks += 1
	var behind := (_rel(source) + 2) % 4
	var blocked := _alive_monsters().any(func(o): return _rel(o) == behind)
	if blocked or ctx.rng.randf() < float(ctx.data.c("KNOCKBACK_WALL_CHANCE")):
		for x in _alive_heroes():
			_apply_damage(x, float(ctx.data.c("COLLISION_HP_PER_TILE")) * tiles * x.max_hp)
			x.cd = maxf(x.cd, float(ctx.data.c("COLLISION_STUN_S")))
		return
	for o: Monster in _alive_monsters():
		var closing := o.move_cd * tiles
		o.cd = maxf(o.cd, closing)
		o.timed_cd = maxf(o.timed_cd, closing)
		if o.timed_windup > 0.0:
			o.timed_windup = maxf(o.timed_windup, closing)

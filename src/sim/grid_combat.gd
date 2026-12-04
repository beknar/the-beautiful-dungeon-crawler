class_name GridCombat
extends RefCounted
## Real-time combat on the floor grid, in the exploration view (CMB-01). It runs on the world's ticks,
## so pausing stops it (TIM-03). Hit, damage and crit come from Rules (CMB-06..08).
##
## - A monster that sees the party (within the light radius, in line of sight) starts combat and
##   alerts its group; so does bumping into it (CMB-02).
## - Alerted monsters walk toward the party and attack only from the four sides, never a diagonal
##   (CMB-03). The side they attack from, relative to the party's facing, decides who they can hit
##   (CMB-15).
## - Each member acts on their own cooldown (TIM-04). With the "attack" order, a front-row member hits
##   the monster on the tile ahead, so the party has to face a monster to attack it (CMB-04).
##   Back-row attacks are abilities and spells, which come with the Vertical Slice.
## - A member at 0 HP falls unconscious (PTY-07); when all have fallen, the game is over (PTY-09).
## - Monsters within ALERT_RADIUS that can see an alerted monster join it. An alerted monster that has
##   neither a path to the party nor sight of it for LOSE_TRACK_S gives up; combat ends when no alerted
##   monster is left. (Proposed rules, GDD §8.1.)
## - The eight actions (CMB-05) are CombatActions: a member's chosen action runs as soon as its
##   cooldown allows, and can be chosen while paused (queue(), TIM-02). Front-row members with the
##   "attack" order still swing at the faced monster on their own between actions.
## - Gear sets each member's weapon die, rarity, armor, shield and cooldown (Gear, from the Inventory).
##   Food eaten heals over 10 s (regen_left, SRV-05).
## - A member holding a ranged weapon shoots from either row at the first monster in line ahead, within
##   the light radius, using one round from their pack a shot, with DEX (INV-10, CMB-07).
## - A Guarding member (Hold the Line, STS-03) takes the hits aimed at the back row, at guard_taken.

const ORDER_ATTACK := "attack"
const ORDER_HOLD := "hold"

var balance: BalanceData
var floor_num: int
var map: FloorMap
var party: PartyMover
var members: Array[CombatSim.Hero] = []   # left to right in the party bar
var orders: Array[String] = []    # one per member
var monsters: Array[FloorMonster] = []
var rng := RandomNumberGenerator.new()
var light_radius := 5
var alert_radius := 6
var lose_track_s := 10.0
var active := false
var game_over := false
var messages: Array[String] = []  # drained by WorldSim into its log
var sounds: Array[String] = []    # sound cues (AUD-02), drained by WorldSim into its own
var actions: CombatActions        # the combat actions (CMB-05); made on first use
var queued: Dictionary = {}       # member index -> an action waiting for its cooldown (TIM-02)
var flee_grace := 0.0             # seconds after a successful Flee in which no monster notices the party
var inventory: Inventory          # the party's items (Use Item, Flee's weight check); null in bare tests
var blockers: Dictionary = {}     # tile -> name of someone who isn't a monster and blocks it (a survivor, PTY-04)
var deaths: Array[FloorMonster] = []   # monsters that died since WorldSim last looked, for their drops
var out_of_ammo: Dictionary = {}       # member index -> told they're out of ammunition (INV-10)
var fight_kind := ""                   # the toughest kind of fight the current fight is (FATIGUE_PER_FIGHT)
var party_moved := false               # forced movement moved the party; WorldSim checks the tile it's on
var last_took := 0.0                   # the HP the last hero_spell took off its target, after its defences
var patrol_goals: Array[Vector2i] = [] # where wanderers walk to (DGN-08): the floor's rooms but its safe rooms
var spawn_monster: Callable            # (id, tile) -> FloorMonster: WorldSim.add_monster, for a called squad

const FIGHT_RANK := {"wanderer": 1, "regular": 2, "elite": 3, "miniboss": 4, "boss": 5}


## The combat actions, made on first use (they read data/actions.json).
func get_actions() -> CombatActions:
	if actions == null:
		actions = CombatActions.new(self)
	return actions


## Member i wants `action`: it's used now if it can be, otherwise it waits until its cooldown is over.
## With `defer` (chosen while paused, TIM-02) it always waits for the next tick. An action blocked
## for any other reason is refused. Returns true if it was used or queued.
func queue(i: int, action: String, defer := false) -> bool:
	var reason := get_actions().blocked_reason(i, action)
	if reason == "" and not defer:
		queued.erase(i)
		return get_actions().perform(i, action)
	if reason == "" or reason == "Cooling down":
		queued[i] = action
		return true
	return false


func monster_at(p: Vector2i) -> FloorMonster:
	for m in monsters:
		if m.alive() and m.pos == p:
			return m
	return null


## Tells the party mover which tiles hold a living monster or someone else (a survivor waiting to be
## recruited, `blockers`), so the party bumps instead of walking in.
func update_occupancy() -> void:
	party.occupied.clear()
	for p: Vector2i in blockers:
		party.occupied[p] = blockers[p]
	for m in monsters:
		if m.alive():
			party.occupied[m.pos] = m.name


func alive_members() -> Array:
	return members.filter(func(h): return h.alive())


func tick(dt: float) -> void:
	if game_over:
		return
	flee_grace = maxf(0.0, flee_grace - dt)
	for m in monsters:   # a Blinded monster won't start a fight (GDD §8.4)
		if m.alive() and not m.alerted and flee_grace <= 0.0 and not Status.has(m.fx, "blinded") and sees_party(m):
			alert(m)
	for m in monsters:
		if not m.alive():
			continue
		_tick_monster_status(m, dt)
		if not m.alive():
			continue
		if m.stun_left > 0.0:   # Stunned: no moving, no attacking; it wears off whether alerted or not
			m.stun_left = maxf(0.0, m.stun_left - dt)
			continue
		if Status.has(m.fx, "prone"):   # Prone: no moving, no attacking
			continue
		if m.alerted:
			_monster_act(m, dt * Status.cd_speed(m.fx))   # Slowed: everything it does takes twice as long
		elif m.wander and not Status.has(m.fx, "grappled"):
			_patrol(m, dt * Status.cd_speed(m.fx))
	for h in members:   # cooldowns run in real time, in or out of a fight (TIM-04)
		_tick_member(h, dt)
	for i in queued.keys():   # chosen actions waiting for their cooldowns
		var action: String = queued[i]
		var reason := get_actions().blocked_reason(i, action)
		if reason == "":
			queued.erase(i)
			get_actions().perform(i, action)
		elif reason != "Cooling down" and reason != "Stunned":   # a stun only delays it
			queued.erase(i)   # no longer possible (nothing ahead, out of Mana, ...)
			get_actions().item_choice.erase(i)
	if active:
		_party_act()
	update_occupancy()
	_check_end()


## A member's timers: the action cooldown and ability cooldowns run in real time; the ultimate's only
## in combat (CMB-18); Defend and Iron Skin wear off. Mana, Faith and Ki come back at the in-combat
## rate in a fight and trickle back outside one (Q-77, Q-82); Stamina comes back all the time.
func _tick_member(h: CombatSim.Hero, dt: float) -> void:
	h.cd = maxf(0.0, h.cd - dt * Status.cd_speed(h.fx))   # Slowed half as fast, Hasted twice (GDD §8.4)
	if not h.down:
		var dot := Status.tick(h.fx, dt)
		if dot > 0.0:
			damage_member(h, Status.absorb(h.fx, dot))
	for k in h.abil.keys():
		if not String(k).ends_with("_taken"):
			h.abil[k] = maxf(0.0, float(h.abil[k]) - dt)
	h.defending = maxf(0.0, h.defending - dt)
	h.speed_left = maxf(0.0, h.speed_left - dt)
	if active:
		h.ult_cd = maxf(0.0, h.ult_cd - dt)
	if h.down:
		h.regen_left = 0.0
		return
	if h.regen_left > 0.0:   # food heals over its time (SRV-05)
		var step := minf(dt, h.regen_left)
		h.regen_left -= step
		heal(h, h.regen_rate * step, false)
	var hungry := float(mods(h)["regen_mult"]) if active else 1.0   # Hungry: in-combat regeneration -25% (SRV-07)
	if h.uses_pool():
		var rate := float(balance.c("IN_COMBAT_REGEN_BASE")) + float(balance.c("IN_COMBAT_REGEN_PER_MOD")) * h.key_mod \
			if active else float(balance.c("OUT_OF_COMBAT_REGEN")) * h.pool_max
		if Status.has(h.fx, "focused"):   # Focused: regains Mana, Faith and Ki faster (proposed rate, Q-109)
			rate *= float(_sd("focused_regen"))
		h.res = minf(h.pool_max, h.res + rate * hungry * dt)
	if h.stamina_max > 0.0:
		h.stamina = minf(h.stamina_max, h.stamina + CombatSim.stamina_regen(balance, h) * hungry * dt)


## A STATUS_DEFAULTS value (balance.json, proposed, Q-109).
func _sd(key: String) -> Variant:
	return balance.c("STATUS_DEFAULTS")[key]


## A monster's statuses for dt: damage over time, and Curl Up wearing off.
func _tick_monster_status(m: FloorMonster, dt: float) -> void:
	m.stats.curl_left = maxf(0.0, m.stats.curl_left - dt)
	var dot := Status.tick(m.fx, dt)
	if dot > 0.0:
		m.stats.hp -= Status.absorb(m.fx, dot)
		check_death(m)


## A heal on member h (any source): Wounded cuts it, and a single heal (not food over time) removes a
## Bleeding stack (GDD §8.4). Returns the HP gained.
func heal(h: CombatSim.Hero, amount: float, single := true) -> float:
	if h.down:
		return 0.0
	var before := h.hp
	h.hp = minf(h.max_hp, h.hp + Status.heal(h.fx, amount, single))
	return h.hp - before


## Takes dmg off member h's HP: at 0 they fall unconscious (PTY-07) and their statuses end, unless
## Second Wind holds them up once at 40% (class-abilities.md, Miracle III).
func damage_member(h: CombatSim.Hero, dmg: float) -> void:
	if h.down or dmg <= 0.0:
		return
	h.hp -= dmg
	if h.hp > 0.0:
		return
	if Status.has(h.fx, "second_wind"):   # one save for the whole party, as in the simulation
		for x in members:
			x.fx.erase("second_wind")
		h.hp = float(_sd("second_wind_hp")) * h.max_hp
		messages.append("%s gets a second wind!" % who(h))
		return
	h.hp = 0.0
	h.down = true
	h.fx.clear()
	h.regen_left = 0.0
	messages.append("%s falls unconscious." % who(h))


## A member's name for the log: their name, or "The Soldier" (PTY-04).
static func who(h: CombatSim.Hero) -> String:
	return h.name if h.name != "" else "The " + h.cls


## Member h's hunger and fatigue penalties (Survival.modifiers): regen_mult, dmg_mult, cd_mult, hit_pen.
func mods(h: CombatSim.Hero) -> Dictionary:
	if h.satiety < 0.0:
		return {"regen_mult": 1.0, "dmg_mult": 1.0, "cd_mult": 1.0, "hit_pen": 0}
	return Survival.modifiers(balance, h.satiety, h.fatigue)


## Member h's action cooldown from their gear, with fatigue's penalty (balance.md §1, SRV-07).
func action_cd(h: CombatSim.Hero) -> float:
	var base := h.weapon_cd
	if h.speed_left > 0.0:   # CMB-12: a speed potion's points join the gear's, inside the same clamp (Q-13)
		base = Rules.gear_cooldown(float(balance.c("BASE_ACTION_CD_S")), h.cd_points + h.speed_pts, float(balance.c("CD_POINT")),
			balance.c("CD_SUM_CLAMP"))
	return Rules.action_cooldown(base, float(mods(h)["cd_mult"]), float(balance.c("MIN_ACTION_CD_S")))


## Starts combat with m, if it isn't already in it, and alerts the monsters near it (CMB-02).
func alert(m: FloorMonster) -> void:
	if m == null or not m.alive() or m.alerted:
		return
	if not active:
		active = true
		sounds.append("growl")
		messages.append("A %s attacks!" % m.name)
		for h in members:   # a moment to react, never shorter than a cooldown already running
			h.cd = maxf(h.cd, rng.randf_range(0.0, 0.6))
	_wake(m)
	for o in monsters:
		if o.alive() and not o.alerted and Vector2(o.pos - m.pos).length() <= alert_radius + 0.5 \
				and AutoMap.line_of_sight(map, o.pos, m.pos):
			_wake(o)


func _wake(m: FloorMonster) -> void:
	m.alerted = true
	if FIGHT_RANK.get(m.fight, 0) > FIGHT_RANK.get(fight_kind, 0):
		fight_kind = m.fight
	m.lost_s = 0.0
	m.attack_left = rng.randf_range(0.2, m.stats.attack_cd)
	m.move_left = rng.randf_range(0.0, m.move_cd_s)


## Whether m can see the party: within the light radius and in line of sight.
func sees_party(m: FloorMonster) -> bool:
	return Vector2(m.pos - party.pos).length() <= light_radius + 0.5 and AutoMap.line_of_sight(map, m.pos, party.pos)


## The direction from the party to m (0 north .. 3 west) if m is on a side tile, else -1.
func adjacent_dir(m: FloorMonster) -> int:
	for d in 4:
		if party.pos + FloorMap.DIRS[d] == m.pos:
			return d
	return -1


## An alerted monster's turn of dt (already slowed if it's Slowed): its timed ability or a medic's heal
## if one is due (they take its action), else it attacks from beside the party, or shoots down a
## straight line if it has a ranged attack, or walks closer. Curled up, it doesn't attack; Grappled, it
## doesn't move (Q-45 abilities, data/monsters.json).
func _monster_act(m: FloorMonster, dt: float) -> void:
	var ab := m.stats.ab
	if m.stats.curl_left > 0.0:   # curled up: no attacks or abilities (Q-45)
		return
	if ab.has("timed") and _timed_ability(m, dt):
		return
	if ab.has("medic") and _medic_heal(m, dt):
		return
	var d := adjacent_dir(m)
	var shot := -1 if d >= 0 or not ab.has("ranged") else _line_dir(m)
	if d >= 0 or shot >= 0:
		m.from_pos = m.pos
		m.attack_left -= dt
		if m.attack_left <= 0.0 and m.stats.curl_left <= 0.0:
			m.attack_left = m.stats.attack_cd
			_monster_attack(m, d if d >= 0 else shot, d < 0)
		m.lost_s = 0.0
		return
	if Status.has(m.fx, "grappled"):
		return
	m.move_left -= dt
	if m.move_left <= 0.0:
		m.move_left = m.move_cd_s
		var next := _step_toward_party(m)
		if next == m.pos and not sees_party(m):
			m.lost_s += m.move_cd_s   # no way through and no sight of the party
		else:
			m.lost_s = 0.0
		m.from_pos = m.pos
		m.pos = next
		if m.lost_s >= lose_track_s:
			m.alerted = false
			m.lost_s = 0.0
			messages.append("The %s loses track of you." % m.name)


## A wanderer that hasn't found the party walks from room to room (DGN-08, proposed patrol rule Q-110): a
## step every move_cd_s along a shortest path to its goal, a random room centre that isn't a safe room;
## at the goal, or with no way there, it picks another. It never walks into the party.
func _patrol(m: FloorMonster, dt: float) -> void:
	m.move_left -= dt
	if m.move_left > 0.0 or patrol_goals.is_empty():
		return
	m.move_left = m.move_cd_s
	if m.goal.x < 0 or m.goal == m.pos:
		m.goal = patrol_goals[rng.randi() % patrol_goals.size()]
	var next := _step_toward({m.goal: true}, m, true)
	if next == m.pos:
		m.goal = Vector2i(-1, -1)
		return
	if map.get_tile(next) == FloorMap.Tile.DOOR_CLOSED:   # it opens the door and goes through next time
		map.set_tile(next, FloorMap.Tile.DOOR_OPEN)
		return
	m.from_pos = m.pos
	m.pos = next


## The first step of a shortest walk from m to any of `goals` (tile -> true), around walls, closed doors,
## other monsters, the party and those who aren't monsters. m.pos if there's no way.
func _step_toward(goals: Dictionary, m: FloorMonster, through_doors := false) -> Vector2i:
	var came := {m.pos: m.pos}
	var queue: Array[Vector2i] = [m.pos]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		if goals.has(p) and p != m.pos:
			var step := p
			while came[step] != m.pos:
				step = came[step]
			return step
		for d in FloorMap.DIRS:
			var q := p + d
			var door := through_doors and map.get_tile(q) == FloorMap.Tile.DOOR_CLOSED \
				and String(map.door_state.get(q, {}).get("lock", "")) == "" \
				and not bool(map.door_state.get(q, {}).get("trap", false))   # an unlocked, untrapped door it can open
			if came.has(q) or q == party.pos or (map.blocks_move(q) and not door) or monster_at(q) != null or blockers.has(q):
				continue
			came[q] = p
			queue.append(q)
	return m.pos


## The first step of a shortest walk from m to any free tile beside the party (not diagonal), going
## around walls, closed doors and other monsters. m.pos if there's no way.
func _step_toward_party(m: FloorMonster) -> Vector2i:
	var goals := {}
	for d in FloorMap.DIRS:
		var g := party.pos + d
		if not map.blocks_move(g) and not blockers.has(g) and (monster_at(g) == null or g == m.pos):
			goals[g] = true
	if goals.is_empty():
		return m.pos
	var came := {m.pos: m.pos}
	var queue: Array[Vector2i] = [m.pos]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		if goals.has(p):
			var step := p
			while came[step] != m.pos:
				step = came[step]
			return step
		for d in FloorMap.DIRS:
			var q := p + d
			if came.has(q) or q == party.pos or map.blocks_move(q) or monster_at(q) != null or blockers.has(q):
				continue
			came[q] = p
			queue.append(q)
	return m.pos


## The direction from the party to m (0 north .. 3 west) if m is in a straight line from it, in the
## light radius, with a clear view: a ranged monster can shoot from there (Q-45). -1 if not.
func _line_dir(m: FloorMonster) -> int:
	var v := m.pos - party.pos
	if (v.x != 0 and v.y != 0) or v == Vector2i.ZERO or maxi(absi(v.x), absi(v.y)) > light_radius:
		return -1
	var d := FloorMap.DIRS.find(Vector2i(signi(v.x), signi(v.y)))
	for k in range(1, maxi(absi(v.x), absi(v.y))):
		var p: Vector2i = party.pos + FloorMap.DIRS[d] * k
		if map.blocks_sight(p) or monster_at(p) != null or blockers.has(p):
			return -1
	return d


## Who a monster's attack from relative direction `rel` hits (-1: a shot, which reaches either row):
## a random member it can reach, or for a hunter, HUNTER_FOCUS_CHANCE of the time, the one with the least
## HP (Q-45, Q-92). A Guarding front-row member takes a hit aimed at the back row (STS-03).
func _pick_target(m: FloorMonster, rel: int) -> CombatSim.Hero:
	var pool := Rules.target_pool(members, rel)
	if pool.is_empty():
		return null
	var target: CombatSim.Hero
	if m.stats.ai == "hunter" and rng.randf() < float(balance.c("HUNTER_FOCUS_CHANCE")):
		target = pool[0]
		for x in pool:
			if x.hp < target.hp:
				target = x
	else:
		target = pool[rng.randi() % pool.size()]
	if target.row == "back":
		for g in members:
			if g.alive() and g.row == "front" and Status.has(g.fx, "guarding"):
				return g
	return target


## A monster's basic attack on the party from world direction world_dir (`shot`: from a distance, with a
## ranged attack). A Blinded monster may miss before the roll; an ambusher's first strike is a crit
## (Q-45); a hit goes through the damage order (hit_member) and then its on_hit statuses.
func _monster_attack(m: FloorMonster, world_dir: int, shot := false) -> void:
	var rel := (world_dir - party.facing + 4) % 4   # 0 ahead, 1 right, 2 behind, 3 left
	var target := _pick_target(m, -1 if shot else rel)
	if target == null:
		return
	if Status.has(m.fx, "blinded") and rng.randf() < Status.amt(m.fx, "blinded"):
		sounds.append("swing")
		messages.append("The %s swings blindly and misses." % m.name)
		return
	var r: int
	if bool(m.stats.ab.get("ambush_crit", false)) and not m.stats.ambushed:
		m.stats.ambushed = true
		r = Rules.Roll.CRIT
	else:
		r = Rules.roll_hit(rng, m.stats.atk, roundi(target.ac), float(balance.c("CRIT_CHANCE")))
	if r == Rules.Roll.MISS:
		sounds.append("swing")
		messages.append("The %s misses the %s." % [m.name, target.cls])
		return
	var crit := float(balance.c("CRIT_MULT")) if r == Rules.Roll.CRIT else 1.0
	var raw := m.stats.dmg * (float(m.stats.ab["ranged"]["mult"]) if shot else 1.0) \
		* Status.dealt_mult(m.fx, float(_sd("curse_dealt")))
	var dmg := hit_member(target, raw, crit, rel, m, "ranged" if shot else "melee")
	if dmg < 0.0:
		return   # stopped before it landed
	messages.append("The %s %s the %s for %d." % [m.name, "crits" if r == Rules.Roll.CRIT else "hits", target.cls, ceili(dmg)])
	_apply_on_hit(m, target, m.stats.ab.get("on_hit", []))


## A hit of `raw` damage (crit_mult on a crit) on member h from relative direction rel (-1: none), by
## monster `from` (null: no attacker), of `kind` "melee" or "ranged": the damage order of GDD §8.4
## (STS-06). Invulnerable, Reflecting and Warded can stop it (returns -1; a reflected hit goes back to the
## attacker); then Cursed, armor and a Defending shield, the back row's flank cut (CMB-15), Shielded,
## Iron Skin and Hold the Line's guard, then Barrier. Returns the HP it took.
func hit_member(h: CombatSim.Hero, raw: float, crit_mult: float, rel: int, from: FloorMonster, kind: String) -> float:
	var stop := Status.stop_hit(h.fx, kind, rng)
	if stop == "reflected" and from != null:
		messages.append("%s turns the %s's blow back on it." % [who(h), from.name])
		damage_monster(from, raw * crit_mult, kind == "melee")
		return -1.0
	if stop != "":
		messages.append({"invulnerable": "%s is unharmed.", "parried": "%s parries the blow."}.get(stop, "%s's ward takes the hit.") % who(h))
		return -1.0
	var dmg := Rules.monster_damage(rng, raw, h.armor, crit_mult) \
		* Rules.flank_taken(h.row, rel, float(balance.c("BACK_ROW_FLANK_TAKEN"))) * Status.taken_mult(h.fx)
	if h.defending > 0.0:   # a Defending member's shield blocks its share (CMB-11)
		dmg *= 1.0 - h.shield
	if float(h.abil.get("iron_skin_left", 0.0)) > 0.0:
		dmg *= float(h.abil.get("iron_skin_taken", 1.0))
	if Status.has(h.fx, "guarding"):   # Hold the Line: the guard takes less
		dmg *= 1.0 - Status.amt(h.fx, "guarding")
	if from != null and from.stats.boss:   # a boss's hits wound (Q-81)
		Status.apply(h.fx, "wounded", 6.0, float(balance.c("WOUNDED_HEALING_CUT")))
	dmg = Status.absorb(h.fx, dmg)
	damage_member(h, dmg)
	if sounds.is_empty() or sounds[sounds.size() - 1] != "hit":   # an area attack makes one sound, not one per member
		sounds.append("hit")
	return dmg


## The statuses a monster's hit puts on member h (`on_hit` in data/monsters.json, Q-45), each at its
## chance: Bleeding (a share of its raw hit every 0.5 s a stack), Poisoned (a share a second), Slowed,
## Grappled, Weakened.
func _apply_on_hit(m: FloorMonster, h: CombatSim.Hero, effects: Array) -> void:
	for e: Dictionary in effects:
		if h.down:
			return
		var chance := float(e.get("chance", 1.0))
		if chance < 1.0 and rng.randf() >= chance:
			continue
		var secs := float(e.get("duration_s", 0.0))
		var took := false
		match String(e["status"]):
			"bleeding":
				took = Status.add_bleed(h.fx, int(e.get("stacks", 1)), secs,
					float(balance.c("MONSTER_BLEED_TICK_SHARE")) * m.stats.dmg / 0.5, int(balance.c("BLEED_MAX_STACKS")))
			"poisoned":
				took = Status.apply(h.fx, "poisoned", secs, float(e["share"]) * m.stats.dmg)
			"weakened":
				took = Status.apply(h.fx, "weakened", secs, float(e["amount"]))
			var other:
				took = Status.apply(h.fx, String(other), secs, float(e.get("amount", 0.0)))
		if took:
			messages.append("%s is %s." % [who(h), String(Status.NAMES.get(String(e["status"]), e["status"])).to_lower()])


## A monster's timed ability (Impale, Quill Shake, Headbutt; Q-45): every every_s, after windup_s, it
## hits the party (all, no roll), a front-row member, or anyone it can reach, at `mult` × its damage, with
## its on_hit statuses and a knockback. Returns true while it winds up and when it lands (its action).
func _timed_ability(m: FloorMonster, dt: float) -> bool:
	var t: Dictionary = m.stats.ab["timed"]
	if m.stats.timed_windup > 0.0:
		m.stats.timed_windup -= dt
		if m.stats.timed_windup <= 0.0:
			_land_timed(m, t)
		return true
	m.stats.timed_cd -= dt
	if m.stats.timed_cd > 0.0 or (adjacent_dir(m) < 0 and String(t["target"]) != "party"):
		return false
	m.stats.timed_cd = float(t["every_s"])
	if float(t.get("windup_s", 0.0)) > 0.0:
		m.stats.timed_windup = float(t["windup_s"])
		messages.append("The %s gets ready to use %s!" % [m.name, String(t["name"])])
		return true
	_land_timed(m, t)
	return true


func _land_timed(m: FloorMonster, t: Dictionary) -> void:
	m.attack_left = maxf(m.attack_left, m.stats.attack_cd)   # it counts as the monster's action
	var d := adjacent_dir(m)
	var rel := (d - party.facing + 4) % 4 if d >= 0 else -1
	var raw := m.stats.dmg * float(t["mult"]) * Status.dealt_mult(m.fx, float(_sd("curse_dealt")))
	var effects: Array = t.get("on_hit", [])
	messages.append("The %s uses %s!" % [m.name, String(t["name"])])
	if String(t["target"]) == "party":   # an area hit: no roll
		for x in alive_members():
			if hit_member(x, raw, 1.0, rel, m, "melee") >= 0.0:
				_apply_on_hit(m, x, effects)
	else:
		if d < 0:
			return   # it lost its reach while winding up
		var pool := Rules.target_pool(members, rel)
		if String(t["target"]) == "front":
			var front := pool.filter(func(x): return x.row == "front")
			if not front.is_empty():
				pool = front
		if pool.is_empty():
			return
		var target: CombatSim.Hero = pool[rng.randi() % pool.size()]
		var r := Rules.roll_hit(rng, m.stats.atk, roundi(target.ac), float(balance.c("CRIT_CHANCE")))
		if r == Rules.Roll.MISS:
			sounds.append("swing")
			messages.append("The %s misses the %s." % [m.name, target.cls])
			return
		if hit_member(target, raw, float(balance.c("CRIT_MULT")) if r == Rules.Roll.CRIT else 1.0, rel, m, "melee") >= 0.0:
			_apply_on_hit(m, target, effects)
	if int(t.get("knockback", 0)) > 0 and d >= 0:
		knock_back_party(int(t["knockback"]), (d + 2) % 4)


## A medic heals the most-hurt living monster below MEDIC_HEAL_BELOW of its max HP for heal_pct of it,
## every every_s (Q-45). Returns true if it healed, which takes its action.
func _medic_heal(m: FloorMonster, dt: float) -> bool:
	var med: Dictionary = m.stats.ab["medic"]
	m.stats.heal_cd -= dt
	if m.stats.heal_cd > 0.0:
		return false
	var patient: FloorMonster = null
	for o in monsters:
		if o.alive() and o.alerted and o.stats.hp < float(balance.c("MEDIC_HEAL_BELOW")) * o.stats.max_hp \
				and (patient == null or o.stats.hp / o.stats.max_hp < patient.stats.hp / patient.stats.max_hp):
			patient = o
	if patient == null:
		return false
	patient.stats.hp = minf(patient.stats.max_hp, patient.stats.hp + float(med["heal_pct"]) * patient.stats.max_hp)
	m.stats.heal_cd = float(med["every_s"])
	m.attack_left = m.stats.attack_cd
	messages.append("The %s patches up the %s." % [m.name, patient.name])
	return true


## The party is Knocked Back `tiles` tiles in world direction `dir` (GDD §8.4): it slides as one, stunned
## while it moves (0.1 s a tile), until a wall, closed door, creature or shrine stops it; then every member
## takes COLLISION_HP_PER_TILE of max HP for each tile it didn't travel and is stunned COLLISION_STUN_S.
## Grappled ends. Invulnerable members can't be moved, so neither can the party.
func knock_back_party(tiles: int, dir: int) -> void:
	if alive_members().any(func(x): return Status.has(x.fx, "invulnerable")):
		return
	var start := party.pos
	var moved := 0
	while moved < tiles:
		var next := party.pos + FloorMap.DIRS[dir]
		if map.blocks_move(next) or monster_at(next) != null or blockers.has(next):
			break
		party.pos = next
		moved += 1
	party.from_pos = start
	party_moved = party_moved or moved > 0
	var left := tiles - moved
	for x in alive_members():
		x.fx.erase("grappled")
		Status.apply(x.fx, "stunned", 0.1 * moved + (float(balance.c("COLLISION_STUN_S")) if left > 0 else 0.0))
		if left > 0:
			damage_member(x, Status.absorb(x.fx, float(balance.c("COLLISION_HP_PER_TILE")) * left * x.max_hp))
	messages.append("The party is knocked back%s!" % (" into a wall" if left > 0 else ""))


## Monster m is pushed `tiles` tiles in world direction `dir` (Hold the Line, GDD §8.4), stunned while it
## moves; a blocker stops it, for collision damage and a short stun. Bosses move half as far; a monster
## immune to "knocked_back" isn't moved.
func push_monster(m: FloorMonster, tiles: int, dir: int) -> void:
	if "knocked_back" in (m.stats.ab.get("immune", []) as Array) or Status.has(m.fx, "invulnerable"):
		return
	if m.stats.boss:
		tiles /= 2
	var moved := 0
	m.from_pos = m.pos
	while moved < tiles:
		var next := m.pos + FloorMap.DIRS[dir]
		if map.blocks_move(next) or monster_at(next) != null or blockers.has(next) or next == party.pos:
			break
		m.pos = next
		moved += 1
	m.fx.erase("grappled")
	var left := tiles - moved
	m.stun_left = maxf(m.stun_left, 0.1 * moved + (float(balance.c("COLLISION_STUN_S")) if left > 0 else 0.0))
	if left > 0:
		m.stats.hp -= Status.absorb(m.fx, float(balance.c("COLLISION_HP_PER_TILE")) * left * m.stats.max_hp)
		check_death(m)


## Members with the "attack" order attack when their cooldown is over, unless they have an action
## waiting (queue()): front-row members swing at the faced monster; members holding a ranged weapon,
## from either row, shoot the first monster in line ahead, one round a shot (INV-10).
func _party_act() -> void:
	for i in members.size():
		var h := members[i]
		if not h.alive() or queued.has(i) or h.cd > 0.0 or orders[i] != ORDER_ATTACK or Status.has(h.fx, "stunned"):
			continue
		var target: FloorMonster
		if h.ranged:
			target = ranged_target()
			if target == null or not take_ammo(i):
				continue
		elif h.row == "front":
			target = monster_at(party.ahead())
		if target == null:
			continue
		h.cd = action_cd(h)
		get_actions().cd_total[i] = h.cd
		hero_strike(h, target, 1.0, h.ranged)


## The monster a ranged attack hits (Q-38, PTY-02): the first living one in the faced direction, in
## line within the light radius; walls and closed doors stop the shot. null if there's none.
func ranged_target() -> FloorMonster:
	var d: Vector2i = FloorMap.DIRS[party.facing]
	for k in range(1, light_radius + 1):
		var p := party.pos + d * k
		if map.blocks_sight(p) or blockers.has(p):   # a wall, a closed door, or someone in the way
			return null
		var m := monster_at(p)
		if m != null:
			return m
	return null


## Rounds of member i's ammunition in their pack (INV-10).
func ammo_count(i: int) -> int:
	var h := members[i]
	if inventory == null or h.ammo == "":
		return 0
	var n := 0
	for s: Inventory.Stack in inventory.packs[i]:
		if s != null and s.id == h.ammo:
			n += s.count
	return n


## Takes one round of member i's ammunition from their pack for a shot. False if they have none: the
## log says so once, until they have some again (INV-10).
func take_ammo(i: int) -> bool:
	var h := members[i]
	if inventory == null or h.ammo == "":
		return false
	var pack: Array = inventory.packs[i]
	for slot in range(pack.size() - 1, -1, -1):   # the last stack first, so a full stack stays whole
		var s: Inventory.Stack = pack[slot]
		if s != null and s.id == h.ammo:
			inventory.take_one(Inventory.pack_at(i, slot))
			out_of_ammo.erase(i)
			return true
	if not out_of_ammo.has(i):
		out_of_ammo[i] = true
		messages.append("The %s is out of %s." % [h.cls, inventory.db.display_name(h.ammo)])
	return false


## A member's weapon attack on monster m (CMB-06..08), with a damage multiplier (Shadowstep's +25%).
## `shot`: a ranged weapon's shot, which adds DEX (CMB-07).
func hero_strike(h: CombatSim.Hero, m: FloorMonster, mult: float, shot := false) -> void:
	alert(m)
	if Status.has(h.fx, "blinded") and rng.randf() < Status.amt(h.fx, "blinded"):
		messages.append("%s swings blindly and misses." % who(h))
		return
	var lvl := Rules.level_mult(h.level, float(balance.c("DAMAGE_PER_LEVEL")))
	var hidden := Status.has(h.fx, "hidden")   # Hidden: +X to hit and a critical hit (GDD §8.4)
	var crit_chance := 1.0 if hidden else float(balance.c("CRIT_CHANCE"))
	var dmg := Rules.hero_weapon_attack(rng, h, hit_bonus(h), m.stats.ac, h.rarity, lvl, mult * dealt_mult(h),
			crit_chance, float(balance.c("CRIT_MULT")), bool(balance.c("OFFHAND_ADDS_STAT_MOD")), shot)
	h.fx.erase("hidden")
	if dmg <= 0.0:
		sounds.append("swing")
		messages.append("The %s misses the %s." % [h.cls, m.name])
		return
	sounds.append("hit")
	if not shot and rng.randf() < float(m.stats.ab.get("reflect_melee", 0.0)):   # Reflecting: the blow comes back
		messages.append("The %s turns the blow back on the %s!" % [m.name, h.cls])
		damage_member(h, Status.absorb(h.fx, dmg))
		return
	var took := damage_monster(m, dmg, not shot)
	messages.append("The %s hits the %s for %d." % [h.cls, m.name, ceili(took)])


## Member h's attack bonus now: their own, with fatigue's penalty, Blessed's and Hidden's bonus.
func hit_bonus(h: CombatSim.Hero) -> int:
	var bonus := h.atk + int(mods(h)["hit_pen"])
	if Status.has(h.fx, "blessed"):
		bonus += roundi(Status.amt(h.fx, "blessed", float(_sd("blessed_hit"))))
	if Status.has(h.fx, "hidden"):
		bonus += roundi(Status.amt(h.fx, "hidden", float(_sd("hidden_hit"))))
	return bonus


## The multiplier on damage member h deals: Starving (SRV-07), Cursed and Weakened (GDD §8.4).
func dealt_mult(h: CombatSim.Hero) -> float:
	return float(mods(h)["dmg_mult"]) * Status.dealt_mult(h.fx, float(_sd("curse_dealt")))


## Damage `dmg` on monster m from the party (`melee`: a melee blow): its statuses (Cursed, Shielded), its
## data's damage_taken and melee_taken (Q-45), Curl Up's cut, then Invulnerable and Barrier. A wounded
## monster may curl up or run away. Returns the HP it lost.
func damage_monster(m: FloorMonster, dmg: float, melee := false) -> float:
	var ab := m.stats.ab
	var mult := Status.taken_mult(m.fx) * float(ab.get("damage_taken", 1.0))
	if melee:
		mult *= float(ab.get("melee_taken", 1.0))
	if m.stats.curl_left > 0.0:
		mult *= float(ab["curl_up"]["taken"])
	var took := Status.absorb(m.fx, dmg * mult)
	m.stats.hp -= took
	_after_wound(m)
	check_death(m)
	return took


## A wounded monster curls up once below its threshold (no attacks, damage cut, for its time), or runs
## away below flee_below: it's gone, with no kill (Q-45).
func _after_wound(m: FloorMonster) -> void:
	if not m.stats.hp > 0.0:
		return
	var ab := m.stats.ab
	if ab.has("curl_up") and not m.stats.curl_used and m.stats.hp < float(ab["curl_up"]["below_hp"]) * m.stats.max_hp:
		m.stats.curl_used = true
		m.stats.curl_left = float(ab["curl_up"]["duration_s"])
		messages.append("The %s curls up." % m.name)
	if ab.has("call_squad") and not m.stats.squad_called and m.stats.hp < float(ab["call_squad"]["below_hp"]) * m.stats.max_hp:
		m.stats.squad_called = true   # The Commander: once, its squad crawls in behind the party (bestiary.md)
		messages.append("The %s calls its squad!" % m.name)
		var behind := (party.facing + 2) % 4
		for k in int(ab["call_squad"]["count"]):
			var spot := _free_near(party.pos + FloorMap.DIRS[behind] * 2)
			if spot.x >= 0 and spawn_monster.is_valid():
				var add: FloorMonster = spawn_monster.call(String(ab["call_squad"]["monster"]), spot)
				add.fight = m.fight
				alert(add)
	if ab.has("flee_below") and m.stats.hp < float(ab["flee_below"]) * m.stats.max_hp:
		m.stats.fled = true
		m.alerted = false
		messages.append("The %s flees!" % m.name)


## A spell or Ki attack from member h on monster m: a hit roll, then Rules.spell_damage (×2 on a
## crit). Returns the damage dealt, 0 on a miss.
func hero_spell(h: CombatSim.Hero, m: FloorMonster, power: float, melee := false) -> float:
	sounds.append("spell")
	var r := Rules.roll_hit(rng, hit_bonus(h), m.stats.ac, float(balance.c("CRIT_CHANCE")))
	if r == Rules.Roll.MISS:
		return 0.0
	var dmg := Rules.spell_damage(power, float(balance.row(floor_num)["k_factor"])) \
		* Rules.level_mult(h.level, float(balance.c("DAMAGE_PER_LEVEL"))) * dealt_mult(h)
	if r == Rules.Roll.CRIT:
		dmg *= float(balance.c("CRIT_MULT"))
	last_took = damage_monster(m, dmg, melee)
	return dmg


## The free floor tile nearest p (not the party's, a monster's or someone else's), or (-1, -1).
func _free_near(p: Vector2i) -> Vector2i:
	var seen := {p: true}
	var queue: Array[Vector2i] = [p]
	var head := 0
	while head < queue.size() and head < 200:
		var q := queue[head]
		head += 1
		if not map.blocks_move(q) and q != party.pos and monster_at(q) == null and not blockers.has(q):
			return q
		for d in FloorMap.DIRS:
			var r: Vector2i = q + d
			if not seen.has(r) and map.in_bounds(r) and not FloorMap.tile_solid(map.get_tile(r)):
				seen[r] = true
				queue.append(r)
	return Vector2i(-1, -1)


## Stuns m for `secs` (GDD §8.4), half as long on a boss (class-abilities.md); a longer stun already
## running is kept.
func stun(m: FloorMonster, secs: float) -> void:
	if "stunned" in (m.stats.ab.get("immune", []) as Array) or Status.has(m.fx, "invulnerable"):
		return
	m.stun_left = maxf(m.stun_left, secs * (0.5 if m.stats.boss else 1.0))


func check_death(m: FloorMonster) -> void:
	if m.stats.fled:   # it ran away: gone, but no kill, so no drops or XP (Q-45)
		m.dead_counted = true
		return
	if not m.alive() and not m.dead_counted:
		m.dead_counted = true   # counted once
		deaths.append(m)        # WorldSim rolls its drops (MON-02)
		messages.append("The %s dies." % m.name)
		_on_death(m)


## A dying monster's on_death ability (Q-45): Poisoned on the members of the row facing it, a share of
## max HP a turn for some turns.
func _on_death(m: FloorMonster) -> void:
	if not m.stats.ab.has("on_death"):
		return
	var d: Dictionary = m.stats.ab["on_death"]
	var turn := float(balance.c("TURN_S"))
	var dir := adjacent_dir(m)
	for x in Rules.target_pool(members, (dir - party.facing + 4) % 4 if dir >= 0 else -1):
		if Status.apply(x.fx, "poisoned", float(d["turns"]) * turn, float(d["pct_max_hp_per_turn"]) * x.max_hp / turn):
			messages.append("%s is poisoned." % who(x))


func _check_end() -> void:
	if not members.is_empty() and alive_members().is_empty():
		game_over = true
		active = false
		messages.append("The whole party has fallen. Game over.")
		return
	if active and not monsters.any(func(m): return m.alive() and m.alerted):
		end_fight()
		messages.append("The fight is over.")


## A fight ends (won, or the party got away): each member's fatigue rises by the fight's kind
## (FATIGUE_PER_FIGHT, SRV-01), the toughest kind of monster that was in it.
func end_fight() -> void:
	active = false
	var add := float(balance.c("FATIGUE_PER_FIGHT").get(fight_kind, 0.0))
	for h in members:
		if h.satiety >= 0.0:
			h.fatigue += add
	fight_kind = ""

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
var actions: CombatActions        # the combat actions (CMB-05); made on first use
var queued: Dictionary = {}       # member index -> an action waiting for its cooldown (TIM-02)
var flee_grace := 0.0             # seconds after a successful Flee in which no monster notices the party
var inventory: Inventory          # the party's items (Use Item, Flee's weight check); null in bare tests
var blockers: Dictionary = {}     # tile -> name of someone who isn't a monster and blocks it (a survivor, PTY-04)
var deaths: Array[FloorMonster] = []   # monsters that died since WorldSim last looked, for their drops
var out_of_ammo: Dictionary = {}       # member index -> told they're out of ammunition (INV-10)
var fight_kind := ""                   # the toughest kind of fight the current fight is (FATIGUE_PER_FIGHT)

const FIGHT_RANK := {"wanderer": 1, "regular": 2, "elite": 3, "boss": 4}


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
	for m in monsters:
		if m.alive() and not m.alerted and flee_grace <= 0.0 and sees_party(m):
			alert(m)
	for m in monsters:
		if not m.alive():
			continue
		if m.stun_left > 0.0:   # Stunned: no moving, no attacking; it wears off whether alerted or not
			m.stun_left = maxf(0.0, m.stun_left - dt)
			continue
		if m.alerted:
			_monster_act(m, dt)
	for h in members:   # cooldowns run in real time, in or out of a fight (TIM-04)
		_tick_member(h, dt)
	for i in queued.keys():   # chosen actions waiting for their cooldowns
		var action: String = queued[i]
		var reason := get_actions().blocked_reason(i, action)
		if reason == "":
			queued.erase(i)
			get_actions().perform(i, action)
		elif reason != "Cooling down":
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
	h.cd = maxf(0.0, h.cd - dt)
	for k in h.abil.keys():
		if not String(k).ends_with("_taken"):
			h.abil[k] = maxf(0.0, float(h.abil[k]) - dt)
	h.defending = maxf(0.0, h.defending - dt)
	if active:
		h.ult_cd = maxf(0.0, h.ult_cd - dt)
	if h.down:
		h.regen_left = 0.0
		return
	if h.regen_left > 0.0:   # food heals over its time (SRV-05)
		var step := minf(dt, h.regen_left)
		h.regen_left -= step
		h.hp = minf(h.max_hp, h.hp + h.regen_rate * step)
	var hungry := float(mods(h)["regen_mult"]) if active else 1.0   # Hungry: in-combat regeneration -25% (SRV-07)
	if h.uses_pool():
		var rate := float(balance.c("IN_COMBAT_REGEN_BASE")) + float(balance.c("IN_COMBAT_REGEN_PER_MOD")) * h.key_mod \
			if active else float(balance.c("OUT_OF_COMBAT_REGEN")) * h.pool_max
		h.res = minf(h.pool_max, h.res + rate * hungry * dt)
	if h.stamina_max > 0.0:
		h.stamina = minf(h.stamina_max, h.stamina + CombatSim.stamina_regen(balance, h) * hungry * dt)


## Member h's hunger and fatigue penalties (Survival.modifiers): regen_mult, dmg_mult, cd_mult, hit_pen.
func mods(h: CombatSim.Hero) -> Dictionary:
	if h.satiety < 0.0:
		return {"regen_mult": 1.0, "dmg_mult": 1.0, "cd_mult": 1.0, "hit_pen": 0}
	return Survival.modifiers(balance, h.satiety, h.fatigue)


## Member h's action cooldown from their gear, with fatigue's penalty (balance.md §1, SRV-07).
func action_cd(h: CombatSim.Hero) -> float:
	return Rules.action_cooldown(h.weapon_cd, float(mods(h)["cd_mult"]), float(balance.c("MIN_ACTION_CD_S")))


## Starts combat with m, if it isn't already in it, and alerts the monsters near it (CMB-02).
func alert(m: FloorMonster) -> void:
	if m == null or not m.alive() or m.alerted:
		return
	if not active:
		active = true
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


func _monster_act(m: FloorMonster, dt: float) -> void:
	var d := adjacent_dir(m)
	if d >= 0:
		m.from_pos = m.pos
		m.attack_left -= dt
		if m.attack_left <= 0.0:
			m.attack_left = m.stats.attack_cd
			_monster_attack(m, d)
		m.lost_s = 0.0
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


func _monster_attack(m: FloorMonster, world_dir: int) -> void:
	var rel := (world_dir - party.facing + 4) % 4   # 0 ahead, 1 right, 2 behind, 3 left
	var pool := Rules.target_pool(members, rel)
	if pool.is_empty():
		return
	var target: CombatSim.Hero = pool[rng.randi() % pool.size()]
	if target.row == "back":   # Guarding (STS-03): a guarding front-row member takes it instead
		for g in members:
			if g.alive() and g.row == "front" and float(g.abil.get("guard_left", 0.0)) > 0.0:
				target = g
				break
	var r := Rules.roll_hit(rng, m.stats.atk, roundi(target.ac), float(balance.c("CRIT_CHANCE")))
	if r == Rules.Roll.MISS:
		messages.append("The %s misses the %s." % [m.name, target.cls])
		return
	var crit := float(balance.c("CRIT_MULT")) if r == Rules.Roll.CRIT else 1.0
	var dmg := Rules.monster_damage(rng, m.stats.dmg, target.armor, crit) \
		* Rules.flank_taken(target.row, rel, float(balance.c("BACK_ROW_FLANK_TAKEN")))   # CMB-15, Q-92
	if target.defending > 0.0:   # a Defending member's shield blocks its share (CMB-11)
		dmg *= 1.0 - target.shield
	if float(target.abil.get("iron_skin_left", 0.0)) > 0.0:
		dmg *= float(target.abil.get("iron_skin_taken", 1.0))
	if float(target.abil.get("guard_left", 0.0)) > 0.0:   # Hold the Line: the guard takes less
		dmg *= float(target.abil.get("guard_taken", 1.0))
	target.hp -= dmg
	messages.append("The %s %s the %s for %d." % [m.name, "crits" if r == Rules.Roll.CRIT else "hits", target.cls, ceili(dmg)])
	if target.hp <= 0.0:
		target.hp = 0.0
		target.down = true
		messages.append("The %s falls unconscious." % target.cls)


## Members with the "attack" order attack when their cooldown is over, unless they have an action
## waiting (queue()): front-row members swing at the faced monster; members holding a ranged weapon,
## from either row, shoot the first monster in line ahead, one round a shot (INV-10).
func _party_act() -> void:
	for i in members.size():
		var h := members[i]
		if not h.alive() or queued.has(i) or h.cd > 0.0 or orders[i] != ORDER_ATTACK:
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
	var lvl := Rules.level_mult(h.level, float(balance.c("DAMAGE_PER_LEVEL")))
	var dmg := Rules.hero_weapon_attack(rng, h, h.atk + int(mods(h)["hit_pen"]), m.stats.ac, h.rarity, lvl, mult * float(mods(h)["dmg_mult"]),
			float(balance.c("CRIT_CHANCE")), float(balance.c("CRIT_MULT")), bool(balance.c("OFFHAND_ADDS_STAT_MOD")), shot)
	if dmg <= 0.0:
		messages.append("The %s misses the %s." % [h.cls, m.name])
		return
	m.stats.hp -= dmg
	messages.append("The %s hits the %s for %d." % [h.cls, m.name, ceili(dmg)])
	check_death(m)


## A spell or Ki attack from member h on monster m: a hit roll, then Rules.spell_damage (×2 on a
## crit). Returns the damage dealt, 0 on a miss.
func hero_spell(h: CombatSim.Hero, m: FloorMonster, power: float) -> float:
	var r := Rules.roll_hit(rng, h.atk + int(mods(h)["hit_pen"]), m.stats.ac, float(balance.c("CRIT_CHANCE")))
	if r == Rules.Roll.MISS:
		return 0.0
	var dmg := Rules.spell_damage(power, float(balance.row(floor_num)["k_factor"])) \
		* Rules.level_mult(h.level, float(balance.c("DAMAGE_PER_LEVEL"))) * float(mods(h)["dmg_mult"])
	if r == Rules.Roll.CRIT:
		dmg *= float(balance.c("CRIT_MULT"))
	m.stats.hp -= dmg
	return dmg


## Stuns m for `secs` (GDD §8.4), half as long on a boss (class-abilities.md); a longer stun already
## running is kept.
func stun(m: FloorMonster, secs: float) -> void:
	m.stun_left = maxf(m.stun_left, secs * (0.5 if m.stats.boss else 1.0))


func check_death(m: FloorMonster) -> void:
	if not m.alive() and not m.dead_counted:
		m.dead_counted = true   # counted once
		deaths.append(m)        # WorldSim rolls its drops (MON-02)
		messages.append("The %s dies." % m.name)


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

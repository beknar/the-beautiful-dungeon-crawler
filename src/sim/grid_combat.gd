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
## - Not yet: Guarding (CMB-15's guard clause), back-row attacks and Swap Row (PTY-02) come with the
##   Vertical Slice actions (CMB-05).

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
var level := 1
var active := false
var game_over := false
var messages: Array[String] = []  # drained by WorldSim into its log


func monster_at(p: Vector2i) -> FloorMonster:
	for m in monsters:
		if m.alive() and m.pos == p:
			return m
	return null


## Tells the party mover which tiles hold a living monster, so the party bumps instead of walking in.
func update_occupancy() -> void:
	party.occupied.clear()
	for m in monsters:
		if m.alive():
			party.occupied[m.pos] = m.name


func alive_members() -> Array:
	return members.filter(func(h): return h.alive())


func tick(dt: float) -> void:
	if game_over:
		return
	for m in monsters:
		if m.alive() and not m.alerted and _sees_party(m):
			alert(m)
	for m in monsters:
		if m.alive() and m.alerted:
			_monster_act(m, dt)
	for h in members:   # cooldowns run in real time, in or out of a fight (TIM-04)
		h.cd = maxf(0.0, h.cd - dt)
	if active:
		_party_act()
	update_occupancy()
	_check_end()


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
	m.lost_s = 0.0
	m.attack_left = rng.randf_range(0.2, m.stats.attack_cd)
	m.move_left = rng.randf_range(0.0, m.move_cd_s)


func _sees_party(m: FloorMonster) -> bool:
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
		if next == m.pos and not _sees_party(m):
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
		if not map.blocks_move(g) and (monster_at(g) == null or g == m.pos):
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
			if came.has(q) or q == party.pos or map.blocks_move(q) or monster_at(q) != null:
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
	var r := Rules.roll_hit(rng, m.stats.atk, roundi(target.ac), float(balance.c("CRIT_CHANCE")))
	if r == Rules.Roll.MISS:
		messages.append("The %s misses the %s." % [m.name, target.cls])
		return
	var crit := float(balance.c("CRIT_MULT")) if r == Rules.Roll.CRIT else 1.0
	var dmg := Rules.monster_damage(rng, m.stats.dmg, target.armor, crit) \
		* Rules.flank_taken(target.row, rel, float(balance.c("BACK_ROW_FLANK_TAKEN")))   # CMB-15, Q-92
	target.hp -= dmg
	messages.append("The %s %s the %s for %d." % [m.name, "crits" if r == Rules.Roll.CRIT else "hits", target.cls, ceili(dmg)])
	if target.hp <= 0.0:
		target.hp = 0.0
		target.down = true
		messages.append("The %s falls unconscious." % target.cls)


func _party_act() -> void:
	var row := balance.row(floor_num)
	var lvl := Rules.level_mult(level, float(balance.c("DAMAGE_PER_LEVEL")))
	for i in members.size():
		var h := members[i]
		if not h.alive():
			continue
		if h.cd > 0.0 or orders[i] != ORDER_ATTACK or h.row != "front":
			continue
		var target := monster_at(party.ahead())
		if target == null:
			continue
		h.cd = Rules.action_cooldown(h.weapon_cd, 1.0, float(balance.c("MIN_ACTION_CD_S")))
		alert(target)
		var dmg := Rules.hero_weapon_attack(rng, h, h.atk, target.stats.ac, float(row["rarity"]), lvl, 1.0,
				float(balance.c("CRIT_CHANCE")), float(balance.c("CRIT_MULT")), bool(balance.c("OFFHAND_ADDS_STAT_MOD")))
		if dmg <= 0.0:
			messages.append("The %s misses the %s." % [h.cls, target.name])
			continue
		target.stats.hp -= dmg
		messages.append("The %s hits the %s for %d." % [h.cls, target.name, ceili(dmg)])
		if not target.alive():
			messages.append("The %s dies." % target.name)


func _check_end() -> void:
	if not members.is_empty() and alive_members().is_empty():
		game_over = true
		active = false
		messages.append("The whole party has fallen. Game over.")
		return
	if active and not monsters.any(func(m): return m.alive() and m.alerted):
		active = false
		messages.append("The fight is over.")

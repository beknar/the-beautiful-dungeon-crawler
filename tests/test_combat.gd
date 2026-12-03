extends GutTest
## Shared formulas (Rules) and real-time combat on the grid (Prototype: CMB-01..04, CMB-06..08,
## CMB-15, PTY-01, PTY-02, PTY-07, PTY-09, ATR-02).

const M := PartyMover.Move

var dungeon: DungeonData
var balance: BalanceData

const ARENA := [
	"#########",
	"#.......#",
	"#.......#",
	"#.......#",
	"#...@...#",
	"#.......#",
	"#.......#",
	"#.......#",
	"#########",
]   # party at (4, 4) facing north


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _world(rows: Array = ARENA) -> WorldSim:
	return WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance, 99)


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


func _members_by_row(w: WorldSim, row: String) -> Array:
	return w.combat.members.filter(func(h): return h.row == row)


func _hp_lost(members: Array) -> float:
	var lost := 0.0
	for h in members:
		lost += h.max_hp - h.hp
	return lost


## A monster that can't die or move, hitting every attack, so its side's effect is easy to see.
func _sturdy(w: WorldSim, p: Vector2i) -> FloorMonster:
	var m := w.add_monster("gut_crawler", p)
	m.stats.max_hp = 1e9
	m.stats.hp = 1e9
	m.stats.atk = 100
	m.move_cd_s = 1e9
	return m


# --- Rules ------------------------------------------------------------------------------------

func test_attribute_modifier() -> void:   # ATR-02
	assert_eq(Rules.mod(10), 0)
	assert_eq(Rules.mod(11), 0)
	assert_eq(Rules.mod(9), -1)
	assert_eq(Rules.mod(1), -5)
	assert_eq(Rules.mod(30), 10)
	assert_eq(BalanceData.mod(14), Rules.mod(14), "one formula")


func test_natural_1_misses_and_natural_20_crits() -> void:   # CMB-06, CMB-08
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var miss := 0
	var crit := 0
	for i in 20000:
		match Rules.roll_hit(rng, 100, 0, 0.05):
			Rules.Roll.MISS:
				miss += 1
			Rules.Roll.CRIT:
				crit += 1
	assert_between(miss / 20000.0, 0.04, 0.06, "a natural 1 misses even a sure hit")
	assert_between(crit / 20000.0, 0.04, 0.06, "crit chance 5%")
	var hits := 0
	for i in 20000:
		if Rules.roll_hit(rng, -100, 50, 0.05) != Rules.Roll.MISS:
			hits += 1
	assert_between(hits / 20000.0, 0.04, 0.06, "only a natural 20 hits an impossible target")


func test_hit_rule_is_strictly_greater() -> void:   # CMB-06: d20 + bonus > AC
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var hits := 0
	for i in 20000:
		if Rules.roll_hit(rng, 0, 10, 0.05) != Rules.Roll.MISS:
			hits += 1
	assert_between(hits / 20000.0, 0.48, 0.52, "rolls 11-20 beat AC 10")


func test_level_bonus() -> void:   # CMB-07
	assert_almost_eq(Rules.level_mult(1, 0.02), 1.0, 1e-9)
	assert_almost_eq(Rules.level_mult(30, 0.02), 1.58, 1e-9)


func test_weapon_damage_range() -> void:   # CMB-07
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var lo := 1e9
	var hi := -1e9
	for i in 2000:
		var d := Rules.weapon_damage(rng, 6, 3.0, 1.0, 0.0, 1.0)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	assert_eq(lo, 5.0, "1 + 3 + 1")
	assert_eq(hi, 10.0, "6 + 3 + 1")


func test_target_pool_by_side() -> void:   # CMB-15
	var w := _world()
	var members := w.combat.members
	var front := _members_by_row(w, "front")
	var back := _members_by_row(w, "back")
	assert_eq(Rules.target_pool(members, 0), front, "ahead: front row")
	assert_eq(Rules.target_pool(members, 2), back, "behind: back row")
	assert_eq(Rules.target_pool(members, 1).size(), members.size(), "side: anyone")
	for h in back:
		h.down = true
	assert_eq(Rules.target_pool(members, 2), front, "an empty row passes the hit on")


func test_flank_taken() -> void:   # CMB-15, Q-92: the back row takes less from a side or the rear
	assert_eq(Rules.flank_taken("back", 0, 0.75), 1.0, "ahead")
	assert_eq(Rules.flank_taken("back", 1, 0.75), 0.75, "right")
	assert_eq(Rules.flank_taken("back", 2, 0.75), 0.75, "behind")
	assert_eq(Rules.flank_taken("back", 3, 0.75), 0.75, "left")
	assert_eq(Rules.flank_taken("back", -1, 0.75), 1.0, "no direction")
	assert_eq(Rules.flank_taken("front", 1, 0.75), 1.0, "the front row takes it all")


# --- Party ------------------------------------------------------------------------------------

func test_test_party() -> void:   # PTY-01, PTY-02, CLS-02
	var w := _world()
	var classes := w.combat.members.map(func(h): return h.cls)
	assert_eq(classes, ["Soldier", "Martial Artist", "Assassin", "Doctor", "Occultist"])
	assert_lte(w.combat.members.size(), 5)
	assert_eq(_members_by_row(w, "front").size(), 3)
	assert_eq(_members_by_row(w, "back").size(), 2)


# --- Engagement -------------------------------------------------------------------------------

func test_seeing_the_party_starts_combat() -> void:   # CMB-02
	var w := _world()
	w.add_monster("gut_crawler", Vector2i(4, 1))
	assert_false(w.combat.active)
	_run(w, 0.1)
	assert_true(w.combat.active)
	assert_has(w.messages, "A Gut Crawler attacks!")


func test_ignoring_a_flanker_is_costly() -> void:   # CMB-03: a flanker keeps hitting
	var w := _world()
	_sturdy(w, Vector2i(5, 4))   # east side
	_run(w, 20.0)
	assert_gt(_hp_lost(w.combat.members), 0.0, "it keeps hitting while the party faces away")


func test_bumping_starts_combat() -> void:   # CMB-02
	var w := _world()
	w.combat.light_radius = 0   # it can't see the party
	w.add_monster("gut_crawler", Vector2i(4, 3))
	_run(w, 0.1)
	assert_false(w.combat.active)
	assert_false(w.move(M.FORWARD), "a monster blocks the tile")
	assert_eq(w.party.pos, Vector2i(4, 4))
	assert_true(w.combat.active)


func test_monsters_close_in_and_attack_only_from_the_sides() -> void:   # CMB-03
	var w := _world()
	var m := w.add_monster("gut_crawler", Vector2i(6, 2))
	var hp_before := _hp_lost(w.combat.members)
	var hit_while_diagonal := false
	for i in 200:
		w.update(0.05)
		var off := m.pos - w.party.pos
		if _hp_lost(w.combat.members) > hp_before and absi(off.x) + absi(off.y) != 1:
			hit_while_diagonal = true
	assert_eq(absi((m.pos - w.party.pos).x) + absi((m.pos - w.party.pos).y), 1, "ends on a side tile")
	assert_false(hit_while_diagonal, "never hits from a diagonal or from afar")


func test_monsters_go_around_each_other() -> void:   # CMB-03: up to four sides at once
	var w := _world()
	for p in [Vector2i(1, 1), Vector2i(7, 1), Vector2i(1, 7), Vector2i(7, 7)]:
		w.add_monster("gut_crawler", p).stats.hp = 1e9
	_run(w, 10.0)
	var sides := {}
	for m in w.combat.monsters:
		assert_eq(absi((m.pos - w.party.pos).x) + absi((m.pos - w.party.pos).y), 1)
		sides[m.pos] = true
	assert_eq(sides.size(), 4, "one monster on each side")


func test_party_must_face_to_attack() -> void:   # CMB-04
	var w := _world()
	var m := _sturdy(w, Vector2i(5, 4))   # east side; the party faces north
	_run(w, 10.0)
	assert_eq(m.stats.hp, 1e9, "no attacks on a monster to the side")
	w.move(M.TURN_RIGHT)
	_run(w, 10.0)
	assert_lt(m.stats.hp, 1e9, "facing it, the front row attacks")


func test_attack_from_ahead_hits_the_front_row() -> void:   # CMB-15
	var w := _world()
	_sturdy(w, Vector2i(4, 3))
	_run(w, 30.0)
	assert_gt(_hp_lost(_members_by_row(w, "front")), 0.0)
	assert_eq(_hp_lost(_members_by_row(w, "back")), 0.0)


func test_attack_from_behind_hits_the_back_row() -> void:   # CMB-15
	var w := _world()
	_sturdy(w, Vector2i(4, 5))
	_run(w, 30.0)
	assert_gt(_hp_lost(_members_by_row(w, "back")), 0.0)
	assert_eq(_hp_lost(_members_by_row(w, "front")), 0.0)


## Back-row HP lost to a small-hitting monster behind the party, with BACK_ROW_FLANK_TAKEN at `taken`.
func _back_row_loss(taken: float) -> float:
	var saved: float = balance.constants["BACK_ROW_FLANK_TAKEN"]
	balance.constants["BACK_ROW_FLANK_TAKEN"] = taken
	var w := _world()
	_sturdy(w, Vector2i(4, 5)).stats.dmg = 0.5   # small hits so nobody falls
	_run(w, 20.0)
	balance.constants["BACK_ROW_FLANK_TAKEN"] = saved
	return _hp_lost(_members_by_row(w, "back"))


func test_back_row_takes_less_from_behind() -> void:   # CMB-15, Q-92
	var full := _back_row_loss(1.0)
	assert_gt(full, 0.0)
	var cut := float(balance.c("BACK_ROW_FLANK_TAKEN"))
	assert_almost_eq(_back_row_loss(cut), full * cut, 0.001, "the same hits, cut")


func test_attack_from_the_side_can_hit_either_row() -> void:   # CMB-15
	var w := _world()
	_sturdy(w, Vector2i(3, 4)).stats.dmg = 0.5   # west side, small hits so nobody falls
	_run(w, 120.0)
	assert_gt(_hp_lost(_members_by_row(w, "back")), 0.0)
	assert_gt(_hp_lost(_members_by_row(w, "front")), 0.0)


func test_pause_stops_combat() -> void:   # TIM-01, TIM-03
	var w := _world()
	var m := w.add_monster("gut_crawler", Vector2i(4, 3))
	_run(w, 3.0)
	w.set_paused(true)
	var hp := m.stats.hp
	var lost := _hp_lost(w.combat.members)
	var n := w.messages.size()
	_run(w, 20.0)
	assert_eq(m.stats.hp, hp)
	assert_eq(_hp_lost(w.combat.members), lost)
	assert_eq(w.messages.size(), n, "nothing happens while paused")


func test_orders_can_be_given_while_paused() -> void:   # TIM-02
	var w := _world()
	var m := _sturdy(w, Vector2i(4, 3))
	w.set_paused(true)
	for i in w.combat.members.size():
		w.set_order(i, GridCombat.ORDER_HOLD)
	w.set_paused(false)
	_run(w, 10.0)
	assert_eq(m.stats.hp, 1e9, "holding members don't attack")


## Plays like a player who turns to face whatever is attacking from a side (CMB-04).
func _run_facing(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		if w.party.busy <= 0.0 and w.combat.monster_at(w.party.ahead()) == null:
			for m in w.combat.monsters:
				var d := w.combat.adjacent_dir(m)
				if m.alive() and d >= 0:
					w.move(M.TURN_RIGHT if d == (w.party.facing + 1) % 4 else M.TURN_LEFT)
					break
		w.update(0.05)


func test_party_wins_a_fight() -> void:   # one fight against one monster type
	var w := _world()
	w.add_monster("gut_crawler", Vector2i(4, 1))
	w.add_monster("gut_crawler", Vector2i(3, 1))
	_run_facing(w, 120.0)
	assert_true(w.combat.monsters.all(func(m): return not m.alive()), "both crawlers die")
	assert_false(w.combat.active)
	assert_has(w.messages, "The fight is over.")
	assert_has(w.messages, "The Gut Crawler dies.")


func test_members_fall_and_the_game_ends() -> void:   # PTY-07, PTY-09
	var w := _world()
	for p in [Vector2i(4, 3), Vector2i(4, 5), Vector2i(3, 4), Vector2i(5, 4)]:
		var m := _sturdy(w, p)
		m.stats.dmg = 1000.0
	_run(w, 30.0)
	assert_true(w.combat.members.all(func(h): return h.down and h.hp == 0.0))
	assert_has(w.messages, "The Soldier falls unconscious.")
	assert_true(w.combat.game_over)
	assert_has(w.messages, "The whole party has fallen. Game over.")
	assert_false(w.move(M.TURN_LEFT), "no moving after game over")


func test_unconscious_members_do_not_act() -> void:   # PTY-07
	var w := _world()
	var m := _sturdy(w, Vector2i(4, 3))
	m.stats.dmg = 0.0
	for h in w.combat.members:
		h.down = true
		h.hp = 0.0
	w.combat.members[0].down = false   # keep one so the game isn't over
	w.combat.members[0].hp = 10.0
	w.set_order(0, GridCombat.ORDER_HOLD)
	_run(w, 10.0)
	assert_eq(m.stats.hp, 1e9)


func test_no_closing_a_door_on_a_monster() -> void:
	var w := _world(["#######", "#.....#", "###/###", "#..@..#", "#######"])   # open door ahead
	w.combat.light_radius = 0
	w.add_monster("gut_crawler", Vector2i(3, 2))
	assert_false(w.interact())
	assert_eq(w.map.get_tile(Vector2i(3, 2)), FloorMap.Tile.DOOR_OPEN)
	assert_eq(w.recent_messages(1), ["A Gut Crawler is in the way."])


func test_a_shut_out_monster_loses_track_and_the_fight_ends() -> void:
	var w := _world(["#########", "#.......#", "####/####", "#...@...#", "#########"])
	w.combat.light_radius = 0   # no sight either way
	var m := w.add_monster("gut_crawler", Vector2i(1, 1))
	assert_true(w.interact(), "close the door ahead")
	w.combat.alert(m)
	assert_true(w.combat.active)
	_run(w, 5.0)
	assert_true(w.combat.active, "still hunting after 5 s")
	_run(w, 7.0)
	assert_false(w.combat.active, "gives up after LOSE_TRACK_S")
	assert_has(w.messages, "The Gut Crawler loses track of you.")
	assert_has(w.messages, "The fight is over.")


func test_cooldowns_run_between_fights() -> void:   # TIM-04
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[0]
	h.cd = 1.5
	_run(w, 0.5)
	assert_almost_eq(h.cd, 1.0, 0.06, "counts down out of combat")
	w.combat.alert(w.add_monster("gut_crawler", Vector2i(4, 1)))
	assert_gte(h.cd, 0.94, "a new fight doesn't cut a running cooldown short")


# --- Generated floor --------------------------------------------------------------------------

func test_generated_floor_has_its_fights() -> void:   # DGN-08, CMB-10: the simulation's fight mix
	for s in 10:
		var w := WorldSim.create(1, s, dungeon, balance)
		var groups := {}
		var seen := {}
		for m in w.combat.monsters:
			assert_eq(String(dungeon.monsters[m.id]["act"]), "I", "Act I's roster on floor 1")
			assert_eq(w.map.get_tile(m.pos), FloorMap.Tile.FLOOR)
			assert_false(seen.has(m.pos), "distinct tiles")
			seen[m.pos] = true
			assert_gt(Vector2(m.pos - w.party.pos).length(), 5.5, "out of sight at the start")
			var g: Dictionary = groups.get(int(w.map.spawns[m.spawn]["group"]), {"kind": m.fight, "n": 0})
			g["n"] += 1
			groups[int(w.map.spawns[m.spawn]["group"])] = g
		var kinds := {}
		for g: Dictionary in groups.values():
			kinds[g["kind"]] = int(kinds.get(g["kind"], 0)) + 1
			assert_lte(int(g["n"]), Encounters.MAX_ENEMIES, "at most 10 a fight (CMB-10)")
		for k: String in balance.c("FIGHT_MIX"):
			assert_eq(int(kinds.get(k, 0)), int(balance.c("FIGHT_MIX")[k]), "seed %d: %s fights" % [s, k])
		assert_true(w.combat.monsters.any(func(m): return m.wander), "wanderers")


func test_combat_is_deterministic() -> void:   # NFR-DET-01
	var a := WorldSim.create(1, 3, dungeon, balance)
	var b := WorldSim.create(1, 3, dungeon, balance)
	for w in [a, b]:
		w.combat.monsters[0].pos = w.party.pos + FloorMap.DIRS[w.party.facing]   # start a fight at once
		_run(w, 60.0)
	assert_eq(a.messages, b.messages)
	assert_gt(a.messages.size(), 5)


func test_visible_monsters_respect_light_and_walls() -> void:   # MOV-06
	var w := _world(["###########", "#@....#...#", "###########"])
	w.combat.light_radius = 0   # keep them asleep
	var near := w.add_monster("gut_crawler", Vector2i(4, 1))
	w.add_monster("gut_crawler", Vector2i(8, 1))   # behind a wall
	var seen := w.visible_monsters()
	assert_eq(seen.size(), 1)
	assert_true(seen[0] == near)

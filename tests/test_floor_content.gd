extends GutTest
## Floor content (DGN-08, CMB-10, TIL-02/03/04, MOV-07; Q-110): fights from the simulation's mix,
## wanderers, locked, barred and trapped doors, secret doors, traps and torches.

const M := PartyMover.Move
const SOLDIER := 0

var dungeon: DungeonData
var balance: BalanceData


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		w.update(0.05)


func _world(rows: Array) -> WorldSim:
	var w := WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance)
	for k in w.combat.members.size():
		w.set_order(k, GridCombat.ORDER_HOLD)
	return w


func test_fights_are_the_simulations() -> void:   # DGN-08: the same composition as CampaignSim's
	var a := RandomNumberGenerator.new()
	a.seed = 7
	var b := RandomNumberGenerator.new()
	b.seed = 7
	var sim := CampaignSim.new(balance, 0, "careful")
	sim.rng = a
	var from_sim: Array = sim._make_monsters(3, "elite", 3)
	var live := Encounters.compose(balance, 3, "elite", 3, b)
	assert_eq(from_sim.map(func(m): return m.type_id), live.map(func(m): return m.type_id))
	assert_eq(int(live[0].tier), 4, "an elite fight starts with a tier 4")


func test_no_fight_is_cut_short() -> void:   # review fix: every fight gets all its monsters
	for s in 12:
		var map := FloorGenerator.generate(1, 900 + s, dungeon, balance)
		var groups := {}
		for sp: Dictionary in map.spawns:
			var g: Dictionary = groups.get(int(sp["group"]), {"kind": sp["fight"], "hp": 0.0, "n": 0})
			g["hp"] += float(balance.tier(int(dungeon.monsters[sp["monster"]]["tier"]))["hp"])
			g["n"] += 1
			groups[int(sp["group"])] = g
		var smallest := int(balance.row(1)["party"]) - 1   # floor 1: before its recruit
		for g: Dictionary in groups.values():
			if g["kind"] == "miniboss":
				continue   # a quest miniboss stands alone
			var budget := float(balance.c("SIM_FIGHT_BUDGET_T3")[g["kind"]]) * smallest
			assert_true(float(g["hp"]) >= budget - 0.15 or int(g["n"]) >= Encounters.MAX_ENEMIES,
				"seed %d: a %s fight holds %.2f of %.2f" % [s, g["kind"], g["hp"], budget])


func test_review_fixes() -> void:
	var w := _world(["#####", "#.@.#", "#####", "#...#", "#####"])
	w.map.set_tile(Vector2i(2, 2), FloorMap.Tile.SECRET)
	w._checked_traps[[Vector2i(2, 1), Vector2i(2, 2)]] = true   # no passive notice: the search is tested
	w._checked_pos = Vector2i(2, 1)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	assert_false(w.move(M.FORWARD), "a hidden secret door is a wall")
	assert_true(w.interact())
	assert_false(w.interact(), "a search takes a moment")
	var v := _world(["#######", "#..@..#", "###+###", "#.....#", "#######"])
	v.map.door_state[Vector2i(3, 2)] = {"lock": "locked", "trap": false, "found": false}
	var m := v.add_monster("rat", Vector2i(1, 3))
	v.move(M.TURN_RIGHT)
	_run(v, 0.5)
	v.move(M.TURN_RIGHT)
	_run(v, 0.5)
	v.interact()
	assert_true(v.combat.active, "the noise starts a fight with whoever hears it")
	assert_true(m.alerted)


func test_monster_level_cap() -> void:   # CMB-10: at most one level above the party
	var c := Campaign.new_game(5, dungeon, balance)
	var w := c.enter(4)
	assert_eq(w.monster_level(), 2, "a level-1 party meets level-2 monsters on floor 4")
	var m := w.add_monster("rat", Vector2i(1, 1))
	assert_almost_eq(m.stats.max_hp, float(balance.row(2)["t3_hp"]) * float(balance.tier(1)["hp"]), 0.01)
	for h in c.members:
		h.level = 9
	assert_eq(w.monster_level(), 4, "never above the floor's")


func test_wanderers_walk() -> void:   # DGN-08
	var w := WorldSim.create(1, 11, dungeon, balance)
	var wanderers := w.combat.monsters.filter(func(m): return m.wander)
	assert_gt(wanderers.size(), 0)
	var start: Array = wanderers.map(func(m): return m.pos)
	w.set_paused(false)
	for i in 400:   # 20 s, too short to reach the party from where they start
		w.combat._patrol(wanderers[0], 0.05)
	assert_ne(wanderers[0].pos, start[0], "it moved")
	var d := SaveGame.to_dict(w)
	var w2 := SaveGame.load_world(d, dungeon, balance)
	var back: Array = w2.combat.monsters.filter(func(m): return m.wander)
	assert_eq(back[0].pos, wanderers[0].pos, "where it walked to is kept")


func test_generated_hazards() -> void:   # TIL-02, TIL-03, TIL-04
	for s in 6:
		var map := FloorGenerator.generate(1, 500 + s, dungeon, balance)
		assert_eq(map.traps.size(), int(balance.c("TRAPS_PER_FLOOR")), "seed %d traps" % s)
		var secrets := map.count_tiles(FloorMap.Tile.SECRET)
		assert_lte(secrets, int(dungeon.c("SECRET_DOORS")) + 1, "the loops' secret doors and a quest's hidden room")
		for i in map.rooms.size():   # a secret door hides no room but a quest's
			assert_true(map.reachable_from(map.start).has(map.rooms[i].get_center()) or i in map.quest_rooms \
				or map.get_tile(map.rooms[i].get_center()) == FloorMap.Tile.SHRINE, "seed %d room %d reachable" % [s, i])
		assert_true(map.reachable_from(map.start).has(map.stairs_down))
		var again := FloorGenerator.generate(1, 500 + s, dungeon, balance)
		assert_eq(again.traps.keys(), map.traps.keys(), "the same from the same seed")
		assert_eq(again.door_state.keys(), map.door_state.keys())


func test_a_trap() -> void:   # TIL-04
	var w := _world(["#######", "#@....#", "#######"])
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	w.map.traps[Vector2i(3, 1)] = {"found": false, "armed": true}
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	var hp := h.hp
	for i in 2:
		w.move(M.FORWARD)
		_run(w, 0.5)
	assert_eq(w.party.pos, Vector2i(3, 1))
	assert_false(bool(w.map.traps[Vector2i(3, 1)]["armed"]), "spent")
	assert_lt(h.hp, hp, "it hurt")
	assert_gte(h.hp, 1.0)
	w.map.traps[Vector2i(4, 1)] = {"found": true, "armed": true}
	var tries := 0
	while bool(w.map.traps[Vector2i(4, 1)]["armed"]) and tries < 50:
		w.interact()   # disarm attempts at the trap ahead, each taking a moment
		_run(w, 1.1)
		tries += 1
	assert_false(bool(w.map.traps[Vector2i(4, 1)]["armed"]), "disarmed (or set off)")


func test_spotting_traps() -> void:   # TIL-04: d20 + DEX against the DC, once per tile the party stands on
	var spotted := 0
	for s in 40:
		var w := _world(["#######", "#@....#", "#######"])
		w.trap_rng.seed = s
		w.map.traps[Vector2i(3, 1)] = {"found": false, "armed": true}
		w.move(M.TURN_RIGHT)
		_run(w, 0.5)
		w.move(M.FORWARD)
		_run(w, 0.5)
		if bool(w.map.traps[Vector2i(3, 1)]["found"]):
			spotted += 1
	var p := Traps.chance(int(balance.c("TRAP_SPOT_DC")), 1)   # the test party's best DEX mod is +3 (Assassin)
	assert_between(spotted, 3, 39, "spotted some of the time (about %d%%+)" % roundi(p * 100))


func test_locked_and_barred_doors() -> void:   # TIL-03
	var w := _world(["#####", "#.@.#", "##+##", "#...#", "#####"])
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)   # facing south, the door ahead
	var door := Vector2i(2, 2)
	w.map.door_state[door] = {"lock": "locked", "trap": false, "found": false}
	var tries := 0
	while w.map.get_tile(door) == FloorMap.Tile.DOOR_CLOSED and tries < 60:
		w.interact()
		_run(w, 1.1)
		tries += 1
	assert_eq(w.map.get_tile(door), FloorMap.Tile.DOOR_OPEN, "bashed open in the end")
	assert_true(w.messages.any(func(t): return t.contains("locked")))
	w.map.set_tile(door, FloorMap.Tile.DOOR_CLOSED)
	w.map.door_state[door] = {"lock": "barred", "bar_side": Vector2i(0, -1), "trap": false, "found": false}
	_run(w, 1.1)
	w.interact()
	assert_eq(w.map.get_tile(door), FloorMap.Tile.DOOR_OPEN, "lifted from the bar's side")


func test_a_trapped_door() -> void:   # TIL-03
	var w := _world(["#####", "#.@.#", "##+##", "#...#", "#####"])
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.map.door_state[Vector2i(2, 2)] = {"lock": "", "trap": true, "found": false}
	var hp := w.combat.members[SOLDIER].hp
	w.interact()
	assert_eq(w.map.get_tile(Vector2i(2, 2)), FloorMap.Tile.DOOR_OPEN)
	assert_lt(w.combat.members[SOLDIER].hp, hp, "it went off as it opened")


func test_secret_doors() -> void:   # TIL-02
	var w := _world(["#####", "#.@.#", "#####", "#...#", "#####"])
	w.map.set_tile(Vector2i(2, 2), FloorMap.Tile.SECRET)
	assert_true(w.map.blocks_move(Vector2i(2, 2)))
	assert_true(w.map.blocks_sight(Vector2i(2, 2)))
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	var tries := 0
	while w.map.get_tile(Vector2i(2, 2)) == FloorMap.Tile.SECRET and tries < 80:
		w.interact()
		_run(w, 1.1)
		tries += 1
	assert_eq(w.map.get_tile(Vector2i(2, 2)), FloorMap.Tile.DOOR_CLOSED, "found by searching")


func test_torches() -> void:   # MOV-07
	var w := _world(["#####", "#.@.#", "#####"])
	assert_eq(w.light_radius, 5, "the party sets out with a torch lit")
	var burn := float(w.items.item("torch")["burn_s"])
	assert_almost_eq(w.campaign.torch_left, burn, 0.01)
	for j in w.inventory.packs.size():   # no spares
		for slot in w.inventory.packs[j].size():
			var s: Inventory.Stack = w.inventory.packs[j][slot]
			if s != null and s.id == "torch":
				w.inventory.packs[j][slot] = null
	w.campaign.torch_left = 0.1
	_run(w, 0.2)
	assert_eq(w.light_radius, int(dungeon.c("LIGHT_RADIUS_NO_TORCH")), "dark")
	w.inventory.add(SOLDIER, "torch", 1)
	_run(w, 0.1)
	assert_eq(w.light_radius, 5, "a found torch is lit")
	assert_almost_eq(w.campaign.torch_left, burn, 0.2)


func test_floors_place_torches() -> void:   # MOV-07: a floor's hour of light
	var w := WorldSim.create(2, 77, dungeon, balance)
	var n := 0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if e["id"] == "torch":
				n += int(e["count"])
	assert_eq(n, ceili(60.0 * 60.0 / float(w.items.item("torch")["burn_s"])))


func test_hazards_are_saved() -> void:   # SAV-02
	var w := WorldSim.create(1, 21, dungeon, balance)
	var p: Vector2i = w.map.traps.keys()[0]
	w.map.traps[p]["found"] = true
	w.campaign.torch_left = 123.0
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_true(bool(w2.map.traps[p]["found"]))
	assert_almost_eq(w2.campaign.torch_left, 123.0, 0.01)

extends GutTest
## Click to walk (MOV-10), reordering the party (PTY-06) and speed potions (CMB-12, Q-35 open).

const SOLDIER := 0   # data/party.json's test party
const MARTIAL := 1
const DOCTOR := 3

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


func test_speed_potions() -> void:   # CMB-12
	var db := ItemDB.load_from()
	assert_eq(int(db.item("small_speed_potion")["points"]), -1)
	assert_eq(int(db.item("legendary_speed_potion")["points"]), -8)
	var w := _world(["#####", "#.@.#", "#####"])
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	var cd := w.combat.action_cd(h)
	w.inventory.add(SOLDIER, "large_speed_potion", 1)
	var slot := -1
	for k in w.inventory.packs[SOLDIER].size():
		var s: Inventory.Stack = w.inventory.packs[SOLDIER][k]
		if s != null and s.id == "large_speed_potion":
			slot = k
	assert_true(w.use_item_at(SOLDIER, slot))
	assert_lt(w.combat.action_cd(h), cd, "3 cooldown points faster")
	assert_almost_eq(w.combat.action_cd(h), Rules.gear_cooldown(float(balance.c("BASE_ACTION_CD_S")), h.cd_points - 3,
		float(balance.c("CD_POINT")), balance.c("CD_SUM_CLAMP")), 0.001, "inside the gear's clamp")
	_run(w, float(balance.c("SPEED_POTION_S")) + 0.5)
	assert_almost_eq(w.combat.action_cd(h), cd, 0.001, "wears off")
	for k in w.inventory.packs[SOLDIER].size():   # only a speed potion left to use
		w.inventory.packs[SOLDIER][k] = null
	w.inventory.add(SOLDIER, "small_speed_potion", 1)
	h.hp = 1.0
	assert_eq(w.combat.get_actions().item_slot(SOLDIER), -1, "never the smart pick")
	assert_string_contains(w.items.describe("small_speed_potion"), "cooldown points")


func test_a_weaker_speed_potion_keeps_the_stronger() -> void:   # review fix
	var w := _world(["#####", "#.@.#", "#####"])
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	for id in ["legendary_speed_potion", "small_speed_potion"]:
		w.inventory.add(SOLDIER, id, 1)
		var slot := -1
		for k in w.inventory.packs[SOLDIER].size():
			var s: Inventory.Stack = w.inventory.packs[SOLDIER][k]
			if s != null and s.id == id:
				slot = k
		w.combat.members[SOLDIER].cd = 0.0
		assert_true(w.use_item_at(SOLDIER, slot))
	assert_eq(h.speed_pts, -8.0)


func test_a_walk_goes_around_found_traps() -> void:   # review fix
	var w := _world(["#######", "#@....#", "#.###.#", "#.....#", "#######"])
	for i in w.automap.seen.size():
		w.automap.seen[i] = 1
	w.map.traps[Vector2i(3, 1)] = {"found": true, "armed": true}
	assert_eq(w.walk_to(Vector2i(5, 1)), "")
	assert_false(w.auto_path.has(Vector2i(3, 1)), "the long way round")


func test_click_to_walk() -> void:   # MOV-10
	var w := _world(["#########", "#@......#", "#.#####.#", "#.......#", "#########"])
	for y in 5:
		for x in 9:
			w.automap.seen[y * 9 + x] = 1   # all seen
	assert_eq(w.walk_to(Vector2i(7, 3)), "")
	assert_eq(w.auto_path[w.auto_path.size() - 1], Vector2i(7, 3))
	_run(w, 8.0)
	assert_eq(w.party.pos, Vector2i(7, 3), "walked there, turning on the way")
	assert_true(w.auto_path.is_empty())
	assert_eq(w.walk_to(Vector2i(0, 0)), "You can't walk there", "not into a wall")


func test_a_walk_stops_for_a_threat() -> void:   # MOV-10
	var w := _world(["###############", "#@............#", "###############"])
	for x in 15:
		w.automap.seen[15 + x] = 1
	var m := w.add_monster("rat", Vector2i(13, 1))
	m.move_cd_s = 1e6
	m.move_left = 1e6
	w.set_light_radius(3)   # out of sight at first
	w.walk_to(Vector2i(12, 1))
	_run(w, 6.0)
	assert_lt(w.party.pos.x, 12, "it stopped short")
	assert_true(w.auto_path.is_empty())


func test_a_key_takes_over() -> void:
	var w := _world(["#######", "#@....#", "#######"])
	for x in 7:
		w.automap.seen[7 + x] = 1
	w.walk_to(Vector2i(5, 1))
	w.move(PartyMover.Move.BACK)
	assert_true(w.auto_path.is_empty(), "the player's own move cancels the walk")


func test_reordering_the_party() -> void:   # PTY-06
	var w := _world(["#####", "#.@.#", "#####"])
	var sol: CombatSim.Hero = w.combat.members[SOLDIER]
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	var sol_pack: Array = w.inventory.packs[SOLDIER]
	var sol_worn: Dictionary = w.inventory.worn[SOLDIER]
	assert_eq(w.reorder(SOLDIER, DOCTOR), "")
	assert_eq(w.combat.members[DOCTOR], sol, "the Soldier takes the Doctor's place")
	assert_eq(w.combat.members[DOCTOR - 1], doc)
	assert_eq(w.inventory.packs[DOCTOR], sol_pack, "with her pack")
	assert_eq(w.inventory.worn[DOCTOR], sol_worn, "and her gear")
	assert_eq(w.inventory.classes[DOCTOR], "Soldier")
	assert_eq(sol.row, doc.row, "dropped on the back row: she joins it")
	var m := w.add_monster("rat", Vector2i(1, 1))
	w.combat.alert(m)
	assert_eq(w.reorder(0, 1), "Not during a fight")

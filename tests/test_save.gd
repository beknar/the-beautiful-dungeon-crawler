extends GutTest
## Floor travel and save games (MOV-09, SAV-01..03, Q-40, Q-101).

const DIR := "user://test_saves"
const M := PartyMover.Move

var dungeon: DungeonData
var balance: BalanceData


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func after_each() -> void:
	for slot in range(0, SaveGame.SLOTS + 1):
		var p := SaveGame.slot_path(DIR, slot)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


## The saved state without the time it was saved at.
func _state(w: WorldSim) -> Dictionary:
	var d := SaveGame.to_dict(w)
	d.erase("saved_at")
	return d


## Where two states differ (at most 8 paths), so a failure says what changed.
func _diff(a: Variant, b: Variant, path := "", out: Array = []) -> Array:
	if out.size() >= 8:
		return out
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				out.append("%s/%s missing" % [path, k])
			else:
				_diff(a[k], b[k], "%s/%s" % [path, k], out)
		for k in b:
			if not a.has(k):
				out.append("%s/%s extra" % [path, k])
	elif a is Array and b is Array:
		if a.size() != b.size():
			out.append("%s size %d vs %d" % [path, a.size(), b.size()])
		else:
			for i in a.size():
				_diff(a[i], b[i], "%s[%d]" % [path, i], out)
	elif typeof(a) != typeof(b) or a != b:
		out.append("%s: %s (%s) vs %s (%s)" % [path, str(a).left(60), type_string(typeof(a)), str(b).left(60), type_string(typeof(b))])
	return out


## A floor-1 world with some history: a step taken, a member hurt, a monster dead, a pile emptied,
## gold earned, a door opened.
func _played_world() -> WorldSim:
	var w := WorldSim.create(1, 31, dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.combat.members[0].hp -= 5.0
	w.combat.monsters[0].stats.hp = 0.0
	w.combat.check_death(w.combat.monsters[0])
	w.inventory.gold = 17
	var pile: Dictionary = w.loot[0]
	pile["items"] = []
	for i in w.map.tiles.size():
		if w.map.tiles[i] == FloorMap.Tile.DOOR_CLOSED:
			w.map.set_tile(Vector2i(i % w.map.width, i / w.map.width), FloorMap.Tile.DOOR_OPEN)
			break
	return w


func test_save_and_load_give_the_same_game() -> void:   # SAV-01, SAV-02, NFR-DET-01
	var w := _played_world()
	w.combat.alert(w.combat.monsters[1])   # saved mid-fight
	_run(w, 0.3)
	assert_true(w.combat.active)
	assert_eq(SaveGame.write(SaveGame.slot_path(DIR, 1), SaveGame.to_dict(w)), OK)
	assert_eq(SaveGame.write(SaveGame.slot_path(DIR, 1), SaveGame.to_dict(w)), OK, "saving over a slot")
	var d := SaveGame.read(SaveGame.slot_path(DIR, 1))
	assert_eq(SaveGame.check(d), "")
	var w2 := SaveGame.load_world(d, dungeon, balance)
	assert_not_null(w2)
	assert_eq(_diff(_state(w2), _state(w)), [], "everything saved comes back")
	assert_eq(typeof(w2.combat.members[0].level), TYPE_INT, "whole numbers stay whole")
	assert_eq(w2.inventory.gold, 17)
	assert_false(w2.combat.monsters[0].alive(), "the dead monster stays dead")
	assert_true((w2.loot[0]["items"] as Array).is_empty(), "the emptied pile stays empty")
	assert_true(w2.combat.active and w2.combat.monsters[1].alerted, "the fight goes on after loading")
	for x in [w, w2]:   # the same moves from here give the same game
		x.move(M.FORWARD)
		_run(x, 10.0)
	assert_eq(_diff(_state(w2), _state(w)), [], "and they play on the same")


func test_a_damaged_save_is_refused_not_crashed_on() -> void:   # review fix
	var d := SaveGame.to_dict(WorldSim.create(1, 2, dungeon, balance))
	d.erase("world")
	assert_string_contains(SaveGame.check(d), "damaged")
	assert_null(SaveGame.load_world(d, dungeon, balance))
	assert_eq(SaveGame.write(SaveGame.slot_path(DIR, 2), d), OK)
	assert_eq(SaveGame.describe(DIR, 2), "Unreadable save")
	var f := FileAccess.open(SaveGame.slot_path(DIR, 3), FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"floo")   # cut short
	f.close()
	assert_eq(SaveGame.describe(DIR, 3), "Unreadable save", "not shown as empty")
	assert_eq(SaveGame.describe(DIR, 1), "Empty")


func test_a_save_from_another_version_is_refused() -> void:   # SAV-03
	var d := SaveGame.to_dict(WorldSim.create(1, 2, dungeon, balance))
	d["version"] = 99
	assert_string_contains(SaveGame.check(d), "another version")
	assert_null(SaveGame.load_world(d, dungeon, balance))
	assert_eq(SaveGame.check({}), "No saved game there")


func test_floors_keep_their_changes() -> void:   # MOV-09, Q-40
	var w := _played_world()
	var c := w.campaign
	var down := c.travel(w, 1)
	assert_eq(down.floor_num, 2)
	assert_eq(down.party.pos, down.map.start, "arrives at the start of the floor below")
	assert_eq(down.inventory, w.inventory, "the party carries its things")
	assert_eq(down.combat.members[0], w.combat.members[0])
	assert_eq(down.clock.ticks, w.clock.ticks, "game time carries on")
	var up := c.travel(down, -1)
	assert_eq(up.floor_num, 1)
	assert_eq(up.party.pos, up.map.stairs_down, "arrives on the stairs down of the floor above")
	assert_false(up.combat.monsters[0].alive(), "dead monsters stay dead")
	assert_true((up.loot[0]["items"] as Array).is_empty(), "emptied piles stay empty")
	assert_eq(str(up.loot), str(w.loot), "the loot isn't rolled again")
	assert_eq(up.map.tiles, w.map.tiles, "the opened door stays open")
	assert_true(up.automap.seen_count() >= w.automap.seen_count(), "the explored map is kept")
	for i in w.automap.seen.size():
		if w.automap.seen[i] == 1 and up.automap.seen[i] != 1:
			fail_test("tile %d was explored before and isn't now" % i)
			break
	var again := c.travel(up, 1)
	assert_eq(str(again.loot), str(down.loot), "floor 2 keeps its loot too")


func test_stepping_onto_stairs_asks_to_travel() -> void:   # MOV-09
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#@>.#", "#####"]), dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.FORWARD)
	assert_eq(w.travel, 1, "the stairs down")
	var top := WorldSim.on_map(FloorMap.from_rows(["#####", "#@<.#", "#####"]), dungeon, balance)
	top.move(M.TURN_RIGHT)
	_run(top, 0.5)
	top.move(M.FORWARD)
	assert_eq(top.travel, 0, "floor 1 has no floor above")


func test_a_step_buffered_on_the_stairs_cancels_the_trip() -> void:   # review fix
	var w := WorldSim.on_map(FloorMap.from_rows(["######", "#@>..#", "######"]), dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.FORWARD)   # onto the stairs
	w.move(M.FORWARD)   # buffered: on past them
	_run(w, 1.0)
	assert_eq(w.party.pos, Vector2i(3, 1))
	assert_eq(w.travel, 0, "no trip once the party has walked off the stairs")


func test_no_stairs_in_a_fight() -> void:   # proposed, Q-102
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#@>.#", "#####"]), dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.combat.active = true
	w.move(M.FORWARD)
	assert_eq(w.travel, 0)
	assert_string_contains(w.messages[-1], "can't be taken in a fight")


func test_a_monster_on_the_arrival_tile_steps_aside() -> void:   # review fix
	var w := WorldSim.create(1, 31, dungeon, balance)
	var c := w.campaign
	var down := c.travel(w, 1)
	var m: FloorMonster = down.combat.monsters[0]
	m.pos = down.map.start   # it chased the party onto the stairs up
	var up := c.travel(down, -1)
	var again := c.travel(up, 1)
	assert_eq(again.party.pos, again.map.start)
	assert_null(again.combat.monster_at(again.party.pos), "the party doesn't share its tile")
	assert_true(again.combat.monsters[0].alive())


func test_screen_travels_and_autosaves() -> void:   # Q-101
	var screen := MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
	screen.saves_dir = DIR
	add_child_autofree(screen)
	var before := screen.world
	before.travel = 1
	screen._process(0.0)
	assert_eq(screen.world.floor_num, 2, "on the next floor")
	assert_ne(screen.world, before)
	assert_true(FileAccess.file_exists(SaveGame.slot_path(DIR, 0)), "autosaved")
	assert_eq(SaveGame.describe(DIR, 0).left(7), "Floor 2")
	assert_eq(screen.cards.size(), screen.world.combat.members.size(), "the party bar was rebuilt")


func test_screen_saves_and_loads_a_slot() -> void:   # SAV-01, Q-101
	var screen := MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
	screen.saves_dir = DIR
	add_child_autofree(screen)
	screen.world.inventory.gold = 42
	screen.open_menu()
	screen.save_to(2)
	assert_true(FileAccess.file_exists(SaveGame.slot_path(DIR, 2)))
	assert_false(SaveGame.read(SaveGame.slot_path(DIR, 2))["world"]["clock"]["paused"], "saved as it was before the menu")
	screen.menu.refresh_slots()
	assert_true(screen.menu.load_slots[1].disabled, "slot 1 is empty")
	assert_false(screen.menu.load_slots[2].disabled)
	screen.world.inventory.gold = 0
	screen.load_from(2)
	assert_eq(screen.world.inventory.gold, 42, "the saved game is back")
	screen.load_from(3)
	assert_string_contains(screen.world.messages[-1], "No saved game there")

extends GutTest
## Quests (QST-01, QST-03, QST-04, QST-08, UI-09, INV-06; data/quests.json, Q-111).

const M := PartyMover.Move
const SOLDIER := 0   # data/party.json's test party
const OCCULTIST := 4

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


## Puts quest object `id` of `quest` on tile p (an NPC or thing on an OBJECT tile, a mark on the floor).
func _object(w: WorldSim, p: Vector2i, id: String, quest: String, kind: String, n := 0) -> Dictionary:
	var o := {"id": id, "quest": quest, "kind": kind, "name": id.replace("_", " "), "key": "%s#%d" % [id, n], "talk": "words"}
	if kind != "mark":
		w.map.set_tile(p, FloorMap.Tile.OBJECT)
	w.map.objects[p] = o
	return o


func test_the_log() -> void:   # QST-01, QST-03
	var q := Quests.new(dungeon.quests)
	q.start("drowned_bell")
	assert_true(q.is_active("drowned_bell"))
	assert_eq(q.tracked, "drowned_bell")
	assert_true(q.event("collect", "pump_house_key"))
	assert_eq(q.step("drowned_bell")["object"], "pilot_flame")
	q.event("use", "pilot_flame", "a")
	q.event("use", "pilot_flame", "a")
	assert_eq(int(q.state["drowned_bell"]["count"]), 1, "the same flame counts once")
	q.event("use", "pilot_flame", "b")
	q.event("use", "pilot_flame", "c")
	assert_eq(q.step("drowned_bell")["type"], "choice")
	q.choose("drowned_bell", "ring")
	assert_true(q.is_done("drowned_bell"))
	assert_eq(q.flags, ["bell_rung"] as Array[String], "the ending's branch is recorded")
	assert_eq(q.rewards.size(), 1)
	var q2 := Quests.new(dungeon.quests)
	q2.from_dict(q.to_dict())
	assert_true(q2.is_done("drowned_bell"))
	assert_eq(q2.flags, q.flags)


func test_class_quests_need_the_class() -> void:   # QST-04
	var q := Quests.new(dungeon.quests)
	q.arrive(1, ["Doctor"])
	assert_false(q.state.has("commanders_sword"))
	assert_true(q.is_active("find_a_way_out"), "the main quest from the start")
	q.arrive(1, ["Soldier"])
	assert_true(q.is_active("commanders_sword"))


func test_floor_one_has_its_quests() -> void:   # QST-08
	for s in 6:
		var map := FloorGenerator.generate(1, 700 + s, dungeon, balance)
		var ids := {}
		for p: Vector2i in map.objects:
			ids[map.objects[p]["id"]] = int(ids.get(map.objects[p]["id"], 0)) + 1
		assert_eq(int(ids.get("old_man", 0)), 1, "seed %d: the Old Man" % s)
		assert_eq(int(ids.get("police_radio", 0)), 1, "the radio")
		assert_eq(int(ids.get("pilot_flame", 0)), 3, "three pilot flames")
		assert_eq(int(ids.get("flood_bell", 0)), 1)
		assert_eq(int(ids.get("patrol", 0)), 1)
		assert_eq(int(ids.get("clue", 0)), 4, "seed %d: four clues" % s)
		assert_true(map.quest_items.any(func(o): return o["id"] == "pump_house_key"))
		assert_true(map.spawns.any(func(sp): return sp["monster"] == "the_commander"))
		var keyed := map.door_state.values().filter(func(d): return String(d.get("key", "")) == "pump_house_key")
		assert_gt(keyed.size(), 0, "the pump house is locked")
		assert_true(map.reachable_from(map.start).has(map.stairs_down), "the stairs stay reachable")


func test_drowned_bell_in_play() -> void:   # QST-01, QST-03, QST-08
	var w := _world(["#######", "#.....#", "#..@..#", "#.....#", "#######"])
	_object(w, Vector2i(3, 1), "old_man", "drowned_bell", "npc")
	w.interact()   # facing north at the Old Man
	assert_true(w.campaign.quests.is_active("drowned_bell"), "he gives the quest")
	assert_false(w.dialog.is_empty(), "and talks")
	w.answer_dialog("")
	w.add_loot(Vector2i(3, 3), [{"id": "pump_house_key", "count": 1}])
	w.move(M.BACK)
	_run(w, 0.5)
	assert_eq(w.campaign.quests.step("drowned_bell")["object"], "pilot_flame", "the key is collected")
	w.move(M.FORWARD)
	_run(w, 0.5)
	w.map.set_tile(Vector2i(3, 1), FloorMap.Tile.FLOOR)
	w.map.objects.erase(Vector2i(3, 1))
	for k in 3:
		_object(w, Vector2i(3, 1), "pilot_flame", "drowned_bell", "interactable", k)
		w.campaign.torch_left = 0.0 if k == 0 else 100.0
		if k == 0:   # no fire, no Occultist in front of it: refused
			w.campaign.members[OCCULTIST].down = true
			w.interact()
			assert_eq(int(w.campaign.quests.state["drowned_bell"]["count"]), 0, "it needs fire")
			_run(w, 1.1)
			w.campaign.torch_left = 100.0
		w.interact()
		_run(w, 1.1)
	_object(w, Vector2i(3, 1), "flood_bell", "drowned_bell", "interactable")
	w.interact()
	assert_eq((w.dialog["options"] as Dictionary).keys(), ["ring", "free"], "the choice")
	var xp := w.combat.members[SOLDIER].xp
	w.answer_dialog("free")
	assert_true(w.campaign.quests.is_done("drowned_bell"))
	assert_true("ghosts_freed" in w.campaign.quests.flags)
	assert_gt(w.combat.members[SOLDIER].xp + w.combat.members[SOLDIER].level * 1000, xp, "quest XP")


func test_keyed_door() -> void:   # QST-08: the pump house opens with its key, and can't be bashed
	var w := _world(["#####", "#.@.#", "##+##", "#...#", "#####"])
	w.map.door_state[Vector2i(2, 2)] = {"lock": "locked", "key": "pump_house_key", "trap": false, "found": false}
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	for k in 10:
		w.interact()
		_run(w, 1.1)
	assert_eq(w.map.get_tile(Vector2i(2, 2)), FloorMap.Tile.DOOR_CLOSED, "no key, no way in")
	w.inventory.add(SOLDIER, "pump_house_key", 1)
	w.interact()
	assert_eq(w.map.get_tile(Vector2i(2, 2)), FloorMap.Tile.DOOR_OPEN)


func test_missing_patrol_clues() -> void:   # QST-01 "inspect", "reach"
	var w := _world(["########", "#@.....#", "########"])
	_object(w, Vector2i(1, 1), "police_radio", "missing_patrol", "mark")   # (as a mark here: walk-on)
	w.campaign.quests.start("missing_patrol")
	w.campaign.quests.event("talk", "police_radio")
	for k in 4:
		_object(w, Vector2i(2 + k, 1), "clue", "missing_patrol", "mark", k)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	for k in 4:
		w.move(M.FORWARD)
		_run(w, 0.5)
	assert_eq(w.campaign.quests.step("missing_patrol")["object"], "patrol", "four clues read")
	_object(w, Vector2i(6, 1), "patrol", "missing_patrol", "interactable")
	var gold := w.inventory.gold
	w.interact()
	assert_true(w.campaign.quests.is_done("missing_patrol"))
	assert_gt(w.inventory.gold, gold, "the reward")


func test_the_commander() -> void:   # QST-04, QST-08
	var w := _world(["#######", "#.....#", "#..@..#", "#.....#", "#######"])
	w.campaign.quests.arrive(1, ["Soldier"])
	var m := w.add_monster("the_commander", Vector2i(3, 1))
	m.spawn = w.map.spawns.size()
	w.map.spawns.append({"monster": "the_commander", "pos": m.pos, "fight": "miniboss", "drops": "the_commanders_sword"})
	w.combat.alert(m)
	m.stats.hp = 0.4 * m.stats.max_hp   # past half: it calls its squad when hurt
	w.combat.damage_monster(m, 1.0)
	assert_eq(w.combat.monsters.filter(func(x): return x.id == "half_creature_02").size(), 2, "Call the Squad")
	m.stats.hp = 0.0
	w.combat.check_death(m)
	w._drain_events()
	assert_eq(w.campaign.quests.step("commanders_sword")["item"], "the_commanders_sword")
	assert_false(w.loot_at(Vector2i(3, 1)).is_empty(), "the sabre drops")
	var pile: Dictionary = w.loot_at(Vector2i(3, 1))
	assert_true((pile["items"] as Array).any(func(e): return e["id"] == "the_commanders_sword" and int(e["rarity"]) == 2), "Rare")


func test_the_sword_hits_better() -> void:   # GDD §11.7a
	var w := _world(["#####", "#.@.#", "#####"])
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	var atk := h.atk
	w.inventory.worn[SOLDIER]["main_hand"] = Inventory.Stack.new("the_commanders_sword", 1, 2)
	w.refresh_gear()
	assert_eq(h.atk, atk + 2)
	assert_eq(h.die, 9)


func test_review_fixes() -> void:
	var w := _world(["#######", "#.....#", "#..@..#", "#.....#", "#######"])
	_object(w, Vector2i(3, 1), "old_man", "drowned_bell", "npc")
	assert_false(w.move(M.FORWARD), "an NPC stands in the way")
	w.inventory.add(SOLDIER, "pump_house_key", 1)   # found before the quest
	w.interact()
	assert_eq(w.campaign.quests.step("drowned_bell")["object"], "pilot_flame", "the key already carried counts")
	_object(w, Vector2i(3, 3), "clue", "missing_patrol", "mark")
	w.move(M.BACK)
	_run(w, 0.5)
	assert_false(bool(w.map.objects[Vector2i(3, 3)].get("done", false)), "read, but kept for the quest")
	var q := Quests.new(dungeon.quests)
	assert_eq(q.xp_quests_on(1, ["Doctor"]), 2, "no Soldier: the class quest's share isn't counted")
	assert_eq(q.xp_quests_on(1, ["Soldier"]), 3)


func test_quests_are_saved() -> void:   # SAV-02
	var w := WorldSim.create(1, 31, dungeon, balance)
	w.campaign.quests.start("missing_patrol")
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_true(w2.campaign.quests.is_active("missing_patrol"))
	assert_eq(w2.map.objects.size(), w.map.objects.size())

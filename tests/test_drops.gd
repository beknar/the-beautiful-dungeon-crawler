extends GutTest
## Monster drops and gold (MON-02, ECO-01, bestiary.md loot, Q-101).

const M := PartyMover.Move

var dungeon: DungeonData
var balance: BalanceData
var db: ItemDB


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()
	db = ItemDB.load_from()


const ARENA := [
	"#######",
	"#.....#",
	"#.....#",
	"#..@..#",
	"#.....#",
	"#.....#",
	"#######",
]


func _kill(w: WorldSim, m: FloorMonster) -> void:
	m.stats.hp = 0.0
	w.combat.check_death(m)
	w._drain_events()


func _loot_of(id: String) -> Array:
	return dungeon.monsters[id].get("loot", [])


func _chance(id: String, what: String) -> float:
	for e: Dictionary in _loot_of(id):
		if e["what"] == what:
			return float(e["chance"])
	return 0.0


# ---- data ---------------------------------------------------------------------

func test_every_monster_has_a_loot_table() -> void:   # MON-02
	for id: String in dungeon.monsters:
		assert_true(dungeon.monsters[id].has("loot") or id == "gut_crawler", "%s has a loot table" % id)
		for e: Dictionary in _loot_of(id):
			assert_true(String(e["what"]) in ["item", "essence", "gold", "equipment", "ammo"], "%s: %s" % [id, e])
			assert_true(float(e["chance"]) > 0.0 and float(e["chance"]) <= 1.0)
			if e["what"] == "item":
				assert_eq(db.kind(String(e["id"])), "material", "%s drops a family part" % id)


func test_acts_2_to_6_follow_the_tier_pattern() -> void:   # bestiary.md: 10/25/35/50% parts, tier-4 extras
	var parts := {1: 0.10, 2: 0.25, 3: 0.35, 4: 0.50}
	for id: String in dungeon.monsters:
		var rec: Dictionary = dungeon.monsters[id]
		if rec["act"] == "I" or not rec.has("loot") or int(rec["tier"]) > 4:
			continue
		var t := int(rec["tier"])
		var part := _chance(id, "item")
		if part > 0.0:
			assert_almost_eq(part, parts[t], 0.001, "%s (tier %d) part" % [id, t])
		if t == 4:
			assert_almost_eq(_chance(id, "equipment"), 0.5, 0.001, "%s equipment" % id)
			assert_almost_eq(_chance(id, "essence"), 0.15, 0.001, "%s essence" % id)


func test_gold_purses_scale_with_the_floor() -> void:   # Q-101 (proposed values)
	assert_eq([LootBudget.gold_purse(balance, "small", 1), LootBudget.gold_purse(balance, "medium", 1),
		LootBudget.gold_purse(balance, "large", 1)], [3, 9, 30])
	assert_eq([LootBudget.gold_purse(balance, "small", 20), LootBudget.gold_purse(balance, "medium", 20),
		LootBudget.gold_purse(balance, "large", 20)], [22, 66, 220])


# ---- drops --------------------------------------------------------------------

func test_kill_food_adds_up() -> void:   # balance.md §5: 40% of the food from kills
	var w := WorldSim.create(3, 8, dungeon, balance)
	assert_gt(w.kill_rate, 0.0)
	var before := _food(w)
	var earned := 0.0
	var ms := w.combat.monsters.duplicate()
	for k in ms.size():
		earned += float(balance.tier(ms[k].stats.tier)["hp"]) * w.kill_rate
		_kill(w, ms[k])
		if k < ms.size() - 1:
			assert_almost_eq(_food(w) - before + w.food_owed, earned, 0.001, "dropped or still owed")
	var smallest := INF
	for id in LootGenerator.found_foods(db, balance, 3):
		smallest = minf(smallest, float(db.item(id)["satiety"]))
	var dropped := _food(w) - before
	assert_eq(w.food_owed, 0.0, "the floor's last kill pays what's owed")
	assert_true(dropped >= earned - 0.001 and dropped < earned + smallest, "%.1f dropped for %.1f earned" % [dropped, earned])


## Satiety of all food in the floor's piles.
func _food(w: WorldSim) -> float:
	var total := 0.0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if db.kind(String(e["id"])) == "food":
				total += float(db.item(String(e["id"]))["satiety"]) * int(e["count"])
	return total


func test_a_save_right_after_a_kill_keeps_its_drops() -> void:   # review fix
	var w := WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance)
	var m := w.add_monster("monster_underwater_05", Vector2i(1, 1))
	w.equipment_reserve = [{"id": "dagger", "count": 1, "rarity": 0}]
	m.stats.hp = 0.0
	w.combat.check_death(m)   # dead, drops not rolled yet
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_false(w2.loot_at(Vector2i(1, 1)).is_empty(), "the drop was rolled before saving")


func test_a_floor_kept_before_drops_starts_them() -> void:   # review fix: older saves
	var w := WorldSim.create(2, 4, dungeon, balance)
	var state := w.floor_state()
	state.erase("kill_rate")
	state.erase("drop_rng")
	w.campaign.floors[2] = state
	var again := w.campaign.enter(2)
	assert_almost_eq(again.kill_rate, w.kill_rate, 0.0001)


func test_drops_are_deterministic() -> void:   # NFR-DET-01
	var a := WorldSim.create(2, 21, dungeon, balance)
	var b := WorldSim.create(2, 21, dungeon, balance)
	for w in [a, b]:
		for m in w.combat.monsters:
			_kill(w, m)
	assert_eq(str(a.loot), str(b.loot))


func test_drops_land_on_the_monsters_tile_and_merge() -> void:
	var w := WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance)
	var m := w.add_monster("hazmat_zombie", Vector2i(3, 1))
	w.add_loot(Vector2i(3, 1), [{"id": "bread"}])
	w.drop_rng.seed = 1
	for i in 40:   # roll until something drops
		m.stats.hp = 1.0
		m.dead_counted = false
		_kill(w, m)
	var pile := w.loot_at(Vector2i(3, 1))
	assert_eq(w.loot.size(), 1, "into the pile already there")
	assert_gt((pile["items"] as Array).size(), 1, "the drops joined the bread")
	var ids: Array = (pile["items"] as Array).map(func(e): return e["id"])
	assert_true("ichor" in ids or WorldSim.GOLD in ids)


func test_the_equipment_reserve_is_always_dropped() -> void:   # Q-101: the floor's 6
	var w := WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance)
	var a := w.add_monster("monster_underwater_05", Vector2i(1, 1))   # tier 4, 50% equipment
	var b := w.add_monster("monster_underwater_05", Vector2i(5, 1))
	w.equipment_reserve = [{"id": "dagger", "count": 1, "rarity": 0}, {"id": "templars_armor", "count": 1, "rarity": 0}]
	_kill(w, a)
	_kill(w, b)
	assert_true(w.equipment_reserve.is_empty(), "the last one drops what's left")
	var dropped := 0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if db.is_equipment(String(e["id"])):
				dropped += 1
	assert_eq(dropped, 2)


func test_monster_drops_take_from_the_floors_six() -> void:   # Q-101
	var w := WorldSim.create(4, 5, dungeon, balance)
	var placed := 0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if db.is_equipment(String(e["id"])):
				placed += 1
	assert_eq(placed + w.equipment_reserve.size(), 6)


func test_gold_is_picked_up_into_the_purse() -> void:   # ECO-01, UI-10
	var w := WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance)
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": WorldSim.GOLD, "count": 9}])
	w.move(M.FORWARD)
	assert_eq(w.inventory.gold, 9)
	assert_string_contains(w.messages[-1], "Found: 9 gold")
	assert_true(w.loot_at(ahead).is_empty())


func test_drop_state_survives_leaving_the_floor() -> void:   # Q-40
	var w := WorldSim.create(1, 13, dungeon, balance)
	w.food_owed = 3.5
	w.equipment_reserve = [{"id": "dagger", "count": 1, "rarity": 1}]
	var c := w.campaign
	var down := c.travel(w, 1)
	var up := c.travel(down, -1)
	assert_almost_eq(up.food_owed, 3.5, 0.001)
	assert_eq(str(up.equipment_reserve), str(w.equipment_reserve))
	assert_almost_eq(up.kill_rate, w.kill_rate, 0.0001)


func test_materials_are_items() -> void:   # MON-02, GDD §11.9
	for id in ["ichor", "venom_sac", "chitin", "circuit_shard", "fang", "horn", "faint_essence", "bright_essence", "radiant_essence"]:
		assert_eq(db.kind(id), "material", id)
		assert_eq(db.stack_max(id), 60, "materials stack to 60 (INV-02)")
	assert_string_contains(db.describe("fang"), "for crafting")

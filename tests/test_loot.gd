extends GutTest
## Placed floor loot (ITM-05, balance.md §5, Q-95, Q-99): the budget, the generator, walking over a
## pile to pick it up, and the revive scroll.

var dungeon: DungeonData
var balance: BalanceData
var db: ItemDB

const ARENA := [
	"#######",
	"#.....#",
	"#.....#",
	"#..@..#",
	"#.....#",
	"#.....#",
	"#######",
]

const SOLDIER := 0
const MARTIAL_ARTIST := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()
	db = ItemDB.load_from()


func _world() -> WorldSim:
	return WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance, 7)


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


## Every item in a world's piles, as {id: count}.
func _totals(w: WorldSim) -> Dictionary:
	var out := {}
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			out[e["id"]] = int(out.get(e["id"], 0)) + int(e["count"])
	return out


func _count_kind(totals: Dictionary, kind: String, restores := "") -> int:
	var n := 0
	for id: String in totals:
		if db.kind(id) == kind and (restores == "" or String(db.item(id)["restores"]) == restores):
			n += int(totals[id])
	return n


func _equipment(w: WorldSim) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if db.is_equipment(String(e["id"])):
				out.append(e)
	return out


# ---- budget -------------------------------------------------------------------

func test_budget_counts() -> void:   # ITM-05, Q-87, Q-71
	assert_eq(LootBudget.heal_potions(balance, 3, 5, false), 5, "1 per member")
	assert_eq(LootBudget.heal_potions(balance, 16, 5, false), 3, "from floor 16, 1 per 2 members rounded up")
	assert_eq(LootBudget.heal_potions(balance, 20, 5, true), 5, "boss floors keep the full supply")
	assert_eq(LootBudget.mana_potions(balance, 3), 3, "1 per Mana, Faith or Ki user")
	assert_eq(LootBudget.revive_scrolls(1), 1)
	assert_eq(LootBudget.revive_scrolls(2), 0)
	assert_eq(LootBudget.revive_scrolls(29), 1)
	assert_eq(LootBudget.equipment_pieces(balance), 6)
	assert_almost_eq(LootBudget.food_satiety(balance, 60.0, 2), 190.0, 0.001, "95 per member per floor-hour")
	assert_almost_eq(LootBudget.placed_food_share(balance), 0.6, 0.001, "placed 40% plus grass 20%")


# ---- the generated loot -------------------------------------------------------

func test_floor_loot_matches_the_budget() -> void:   # ITM-05
	for f in [1, 2, 7, 16, 20]:
		var w := WorldSim.create(f, 42, dungeon, balance)
		var t := _totals(w)
		var members := w.combat.members.size()
		var boss := dungeon.is_boss_floor(f)
		assert_eq(_count_kind(t, "potion", "hp"), LootBudget.heal_potions(balance, f, members, boss), "floor %d healing potions" % f)
		assert_eq(_count_kind(t, "potion", "pool"), 3, "floor %d: three Mana, Faith or Ki users" % f)
		assert_eq(int(t.get("revive_scroll", 0)), f % 2, "floor %d revive scroll on odd floors" % f)
		assert_eq(_equipment(w).size() + w.equipment_reserve.size(), 6, "floor %d equipment, placed or held back for its monsters (MON-02)" % f)
		var sat := 0.0
		for id: String in t:
			if db.kind(id) == "food":
				sat += float(db.item(id)["satiety"]) * int(t[id])
				assert_eq(String(db.item(id)["source"]), "found", "no grass food is placed")
		var want := LootBudget.food_satiety(balance, LootBudget.floor_minutes(balance, boss), members) * LootBudget.placed_food_share(balance)
		assert_true(sat >= want, "floor %d placed food %.0f covers %.0f" % [f, sat, want])


func test_items_can_drop_on_their_floor() -> void:   # ITM-01, ITM-05
	for f in [1, 6, 13, 21, 28, 30]:
		for s in 3:
			var w := WorldSim.create(f, 100 + s, dungeon, balance)
			for e in _equipment(w):
				var fl: Array = db.item(String(e["id"]))["floors"]
				var pf := mini(f, 29)
				assert_true(int(fl[0]) <= pf and pf <= int(fl[1]), "floor %d: %s drops on floors %s" % [f, e["id"], fl])
				if f <= 5:
					assert_true(int(e["rarity"]) <= 1, "floors 1-5 roll Common or Uncommon only")


func test_potions_are_the_tier_found_two_floors_earlier() -> void:   # balance.md §5
	var g := LootGenerator.new()
	g.db = db
	assert_eq(g.best_potion("hp", 1), "small_healing_potion")
	assert_eq(g.best_potion("hp", 5), "medium_healing_potion")
	assert_eq(g.best_potion("pool", 9), "large_mana_potion")
	var w := WorldSim.create(7, 3, dungeon, balance)
	var t := _totals(w)
	assert_true(t.has("medium_healing_potion") and not t.has("large_healing_potion"), "floor 7: floor 5's tier")


func test_piles_sit_on_free_reachable_tiles() -> void:   # ITM-05
	for f in [1, 5, 12]:
		var w := WorldSim.create(f, 9, dungeon, balance)
		var reach := w.map.reachable_from(w.map.start)
		var seen := {}
		var spawns := {}
		for s in w.map.spawns:
			spawns[s["pos"]] = true
		for pile in w.loot:
			var p: Vector2i = pile["pos"]
			assert_eq(w.map.get_tile(p), FloorMap.Tile.FLOOR, "on plain floor")
			assert_true(reach.has(p), "reachable")
			assert_ne(p, w.map.start)
			assert_false(spawns.has(p), "not on a monster")
			assert_false(seen.has(p), "one pile per tile")
			assert_false(w.map.rooms[0].has_point(p), "not in the start room")
			seen[p] = true


func test_same_seed_same_loot() -> void:   # NFR-DET-01
	var a := WorldSim.create(8, 77, dungeon, balance)
	var b := WorldSim.create(8, 77, dungeon, balance)
	assert_eq(str(a.loot), str(b.loot))
	var c := WorldSim.create(8, 78, dungeon, balance)
	assert_ne(str(a.loot), str(c.loot), "another seed, other loot")


func test_floor_1_upgrades_for_the_party() -> void:   # Q-95, Q-99
	var w := WorldSim.create(1, 5, dungeon, balance)
	var ids: Array = _equipment(w).map(func(e): return String(e["id"]))
	var g := LootGenerator.new()
	g.db = db
	g.data = balance
	var soldier := g.upgrades_for("Soldier", w.inventory, SOLDIER, 2)
	assert_eq(soldier.size(), 2, "the Soldier gets a weapon and an armor upgrade")
	assert_eq(soldier[0], "templars_armor")
	assert_eq(int(db.item(soldier[1])["die"]), 9)
	assert_eq(g.upgrades_for("Occultist", w.inventory, OCCULTIST, 2), [] as Array[String], "nothing on floor 1 beats her Dagger")
	assert_false("templars_armor" in g.upgrades_for("Martial Artist", w.inventory, MARTIAL_ARTIST, 2), "light armor only")
	for id in soldier:
		assert_true(id in ids, "%s is placed on floor 1" % id)
	assert_true(g.upgrades_for("Doctor", w.inventory, DOCTOR, 2).has("templars_armor"))


## Q-95: the floor-1 upgrades are the gear the simulation's floor-2 heroes wear.
func test_floor_1_upgrades_match_the_simulation() -> void:
	var w := _world()
	var g := LootGenerator.new()
	g.db = db
	g.data = balance
	var sim := CampaignSim.new(balance, 1, "careful")
	for i in [SOLDIER, DOCTOR]:
		var h: CombatSim.Hero = w.combat.members[i]
		for id in g.upgrades_for(h.cls, w.inventory, i, 2):
			var slot := "body" if db.kind(id) == "armor" else "main_hand"
			w.inventory.worn[i].erase(slot)
			assert_eq(w.inventory.equip_new(i, id, slot), "")
		h.level = 2
		w.refresh_gear()
		var s := sim.make_hero(h.cls, 2)
		assert_eq(h.die, s.die, "%s die" % h.cls)
		assert_almost_eq(h.armor, s.armor, 0.001, "%s armor" % h.cls)
		assert_almost_eq(h.weapon_cd, s.weapon_cd, 0.001, "%s action cooldown" % h.cls)


# ---- picking up ---------------------------------------------------------------

func test_walking_over_a_pile_picks_it_up() -> void:   # Q-99
	var w := _world()
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "bread", "count": 2}, {"id": "viking_short_sword", "rarity": 1}])
	var bread_before: int = w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count
	assert_true(w.move(PartyMover.Move.FORWARD))
	assert_true(w.loot_at(ahead).is_empty(), "the pile is empty")
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count, bread_before + 2, "bread stacks first")
	var sword := w.inventory.at(Inventory.pack_at(SOLDIER, 2))
	assert_eq([sword.id, sword.rarity], ["viking_short_sword", 1])
	assert_string_contains(w.messages[-1], "Found: Bread ×2, Uncommon Viking Short Sword.")


func test_full_packs_leave_items_behind() -> void:
	var w := _world()
	for i in w.inventory.packs.size():
		for slot in w.inventory.packs[i].size():
			if w.inventory.packs[i][slot] == null:
				w.inventory.packs[i][slot] = Inventory.Stack.new("hp_ring_1")
	for slot in w.inventory.shared.size():
		w.inventory.shared[slot] = Inventory.Stack.new("hp_ring_1")
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "revive_scroll"}, {"id": "dagger"}])
	w.move(PartyMover.Move.FORWARD)
	var left: Array = w.loot_at(ahead)["items"]
	assert_eq(left.size(), 2, "both stay")
	assert_string_contains(w.messages[-1], "Left behind (packs full)")


func test_equipment_spills_to_shared_slots_out_of_combat() -> void:   # INV-01
	var w := _world()
	for i in w.inventory.packs.size():
		for slot in w.inventory.packs[i].size():
			if w.inventory.packs[i][slot] == null:
				w.inventory.packs[i][slot] = Inventory.Stack.new("hp_ring_1")
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "dagger"}, {"id": "large_healing_potion"}])
	w.move(PartyMover.Move.FORWARD)
	assert_eq(w.inventory.at(Inventory.shared_at(0)).id, "dagger", "equipment goes to the shared slots")
	var left: Dictionary = w.loot_at(ahead)
	assert_false(left.is_empty(), "the potion is left")
	if not left.is_empty():
		assert_eq(left["items"][0]["id"], "large_healing_potion", "potions can't go in the shared slots")


func test_no_shared_slots_in_combat() -> void:   # INV-01
	var w := _world()
	for i in w.inventory.packs.size():
		for slot in w.inventory.packs[i].size():
			if w.inventory.packs[i][slot] == null:
				w.inventory.packs[i][slot] = Inventory.Stack.new("hp_ring_1")
	w.combat.active = true
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "dagger"}])
	w.move(PartyMover.Move.FORWARD)
	assert_null(w.inventory.at(Inventory.shared_at(0)))
	assert_false(w.loot_at(ahead).is_empty(), "the dagger stays on the floor")


func test_pickup_keeps_packs_within_the_weight_limit() -> void:   # MOV-11, review fix
	var w := _world()
	w.inventory.add(SOLDIER, "hp_ring_1")
	var heavy := ""
	for id: String in db.items:   # the heaviest armor
		if db.kind(id) == "armor" and (heavy == "" or db.weight(id) > db.weight(heavy)):
			heavy = id
	while w.inventory.weight(SOLDIER) + db.weight(heavy) <= w.inventory.weight_limit():
		assert_eq(w.inventory.add(SOLDIER, "bread", 30), 0)   # fill the Soldier's pack up to near the limit
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": heavy}])
	w.move(PartyMover.Move.FORWARD)
	assert_eq(_slot_of(w, SOLDIER, heavy), -1, "not in the Soldier's pack: it would go over the limit")
	assert_ne(_slot_of(w, MARTIAL_ARTIST, heavy), -1, "the next member takes it")
	assert_false(w.inventory.encumbered())


func test_pile_left_in_a_fight_is_picked_up_after_it() -> void:   # INV-01, review fix
	var w := _world()
	for i in w.inventory.packs.size():
		for slot in w.inventory.packs[i].size():
			if w.inventory.packs[i][slot] == null:
				w.inventory.packs[i][slot] = Inventory.Stack.new("hp_ring_1")
	w.combat.active = true
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "dagger"}])
	w.move(PartyMover.Move.FORWARD)
	assert_false(w.loot_at(ahead).is_empty(), "left behind in the fight")
	w.combat.active = true   # still fighting until no monster is alerted: there are none, so it ends now
	_run(w, 0.1)
	assert_false(w.combat.active)
	assert_true(w.loot_at(ahead).is_empty(), "picked up when the fight ends")
	assert_eq(w.inventory.at(Inventory.shared_at(0)).id, "dagger")


func test_every_member_with_an_upgrade_gets_one_on_floor_1() -> void:   # Q-95, Q-99, review fix
	var w := WorldSim.create(1, 5, dungeon, balance)
	var placed: Array = _equipment(w).map(func(e): return String(e["id"]))
	var g := LootGenerator.new()
	g.db = db
	g.data = balance
	for i in w.combat.members.size():
		var ups := g.upgrades_for(w.combat.members[i].cls, w.inventory, i, 2)
		if not ups.is_empty():
			assert_true(ups[0] in placed, "%s's first upgrade %s is placed" % [w.combat.members[i].cls, ups[0]])


func test_a_scroll_alone_is_nothing_to_use() -> void:   # review fix
	var w := _world()
	for slot in w.inventory.packs[SOLDIER].size():
		w.inventory.packs[SOLDIER][slot] = null
	w.inventory.add(SOLDIER, "revive_scroll")
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "use_item"), "Nothing to use")


func test_a_pile_is_picked_up_once_per_visit() -> void:
	var w := _world()
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "bread"}])
	w.move(PartyMover.Move.FORWARD)
	var n := w.messages.size()
	_run(w, 1.0)   # the step ends: _after_move runs again on the same tile
	assert_eq(w.messages.size(), n, "no second pickup message")


# ---- the revive scroll --------------------------------------------------------

func test_revive_scroll_brings_back_the_first_fallen() -> void:   # PTY-08, Q-99
	var w := _world()
	assert_eq(w.inventory.add(SOLDIER, "revive_scroll"), 0)
	var slot := _slot_of(w, SOLDIER, "revive_scroll")
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	var occ: CombatSim.Hero = w.combat.members[OCCULTIST]
	for h in [doc, occ]:
		h.hp = 0.0
		h.down = true
	assert_true(w.use_item_at(SOLDIER, slot))
	_run(w, 0.2)
	assert_false(doc.down, "the first fallen in party order")
	assert_almost_eq(doc.hp, 0.25 * doc.max_hp, 0.001, "25% HP")
	assert_true(occ.down, "one scroll, one member")
	assert_null(w.inventory.at(Inventory.pack_at(SOLDIER, slot)), "the scroll is used up")


func test_revive_scroll_needs_someone_down() -> void:
	var w := _world()
	w.inventory.add(SOLDIER, "revive_scroll")
	var slot := _slot_of(w, SOLDIER, "revive_scroll")
	var acts := w.combat.get_actions()
	assert_false(w.use_item_at(SOLDIER, slot))
	assert_string_contains(w.messages[-1], "No one is down")
	var soldier: CombatSim.Hero = w.combat.members[SOLDIER]
	soldier.hp = 1.0
	w.combat.members[DOCTOR].hp = 0.0
	w.combat.members[DOCTOR].down = true
	assert_ne(acts.item_slot(SOLDIER), slot, "the smart pick never reads a scroll")


func _slot_of(w: WorldSim, member: int, id: String) -> int:
	for s in w.inventory.packs[member].size():
		var st: Inventory.Stack = w.inventory.packs[member][s]
		if st != null and st.id == id:
			return s
	return -1


func test_revive_scroll_describes_itself() -> void:
	assert_string_contains(db.describe("revive_scroll"), "brings an unconscious member back with 25% HP")
	assert_eq(db.stack_max("revive_scroll"), 30)

extends GutTest
## Hunger, fatigue, rest, safe rooms and shrines (SRV-01, SRV-03, SRV-04, SRV-07, SRV-08, DGN-09, PTY-08;
## Survival, Q-108).

const SOLDIER := 0   # data/party.json's test party
const MARTIAL := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4

var dungeon: DungeonData
var balance: BalanceData

const SAFE := [
	"#########",
	"#.......#",
	"#.......#",
	"#...S...#",
	"#...@...#",
	"#.......#",
	"#########",
]


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		w.update(0.05)


## A room that's a safe room, with its shrine north of the party (facing it).
func _safe_world() -> WorldSim:
	var map := FloorMap.from_rows(SAFE)
	map.rooms.append(Rect2i(1, 1, 7, 5))
	map.safe_rooms.append(0)
	var w := WorldSim.on_map(map, dungeon, balance)
	for k in w.combat.members.size():
		w.set_order(k, GridCombat.ORDER_HOLD)
	return w


func _clear_food(w: WorldSim) -> void:
	for j in w.inventory.packs.size():
		for slot in w.inventory.packs[j].size():
			var s: Inventory.Stack = w.inventory.packs[j][slot]
			if s != null and w.items.kind(s.id) == "food":
				w.inventory.packs[j][slot] = null


func test_states() -> void:   # SRV-07
	assert_eq(Survival.hunger_state(balance, 60.0), "Fed")
	assert_eq(Survival.hunger_state(balance, 49.0), "Hungry")
	assert_eq(Survival.hunger_state(balance, 24.0), "Starving")
	assert_eq(Survival.hunger_state(balance, 0.0), "Famished")
	assert_eq(Survival.fatigue_state(balance, 49.0), "Rested")
	assert_eq(Survival.fatigue_state(balance, 50.0), "Tired")
	assert_eq(Survival.fatigue_state(balance, 75.0), "Exhausted")
	assert_eq(Survival.fatigue_state(balance, 100.0), "Collapsing")
	var m := Survival.modifiers(balance, 20.0, 80.0)
	assert_almost_eq(float(m["regen_mult"]), 0.75, 0.001)
	assert_almost_eq(float(m["dmg_mult"]), 0.85, 0.001)
	assert_almost_eq(float(m["cd_mult"]), 1.25, 0.001)
	assert_eq(int(m["hit_pen"]), -2)


func test_hunger_and_fatigue_build_up() -> void:   # SRV-01
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	assert_almost_eq(h.satiety, 60.0, 0.001, "the party wakes up hungry")
	_run(w, 60.0)
	assert_almost_eq(h.satiety, 60.0 - 100.0 / 60.0, 0.01, "100 an hour")
	assert_almost_eq(h.fatigue, 3.0, 0.01, "3 a minute")
	w.set_paused(true)
	_run(w, 60.0)
	assert_almost_eq(h.fatigue, 3.0, 0.01, "frozen while paused (TIM-03)")


func test_famished_loses_hp_but_not_below_one() -> void:   # SRV-07
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.satiety = 0.0
	var hp := h.hp
	_run(w, 10.0)
	assert_almost_eq(hp - h.hp, 0.01 * h.max_hp, 0.01, "1% every 10 s")
	h.hp = 1.0
	_run(w, 20.0)
	assert_eq(h.hp, 1.0)


func test_penalties_in_combat() -> void:   # SRV-07
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.fatigue = 80.0
	assert_almost_eq(w.combat.action_cd(h), h.weapon_cd * 1.25, 0.001, "Exhausted: +25%")
	h.fatigue = 100.0
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "special"), "Collapsing")
	h.fatigue = 0.0
	h.satiety = 10.0
	assert_almost_eq(float(w.combat.mods(h)["dmg_mult"]), 0.85, 0.001, "Starving deals less")


func test_a_fight_adds_fatigue() -> void:   # SRV-01
	var w := _safe_world()
	var m := w.add_monster("gut_crawler", Vector2i(4, 1))
	w.combat.alert(m)
	_kill(w, m)
	_run(w, 0.1)
	assert_false(w.combat.active)
	for h in w.combat.members:
		assert_almost_eq(h.fatigue, 2.0, 0.05, "a regular fight: +2")


func _kill(w: WorldSim, m: FloorMonster) -> void:
	m.stats.hp = 0.0
	w.combat.check_death(m)
	w._drain_events()


func test_a_rest() -> void:   # SRV-03, SRV-04, SRV-08
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	_clear_food(w)
	w.inventory.add(SOLDIER, "bread", 10)
	h.hp = 1.0
	h.fatigue = 60.0
	h.satiety = 30.0
	Status.apply(h.fx, "poisoned", 600.0, 0.001)
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	doc.res = 0.0
	assert_eq(w.rest(), "")
	assert_false(w.move(PartyMover.Move.BACK), "the party stays put")
	_run(w, float(balance.c("REST_DURATION_S")) + 0.1)
	assert_eq(w.resting, 0.0)
	assert_almost_eq(h.fatigue, 0.0, 0.1, "a full meal: fatigue clears")
	assert_gt(h.satiety, 40.0, "ate a meal")
	var heal := Survival.rest_heal(balance, h.max_hp, h.con_mod, false)
	assert_almost_eq(h.hp, minf(h.max_hp, 1.0 + heal), 0.05)   # (less the poison while resting)
	assert_eq(doc.res, doc.pool_max, "Faith refills")
	assert_false(Status.has(h.fx, "poisoned"), "Poisoned is cured (SRV-04)")


func test_a_short_rest() -> void:   # SRV-08
	var w := _safe_world()
	_clear_food(w)
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.hp = 1.0
	h.fatigue = 60.0
	h.satiety = 30.0
	w.rest()
	_run(w, float(balance.c("REST_DURATION_S")) + 0.1)
	assert_almost_eq(h.fatigue, 25.0, 0.1, "only down to 25")
	assert_almost_eq(h.hp, 1.0 + Survival.rest_heal(balance, h.max_hp, h.con_mod, true), 0.01, "half the heal")


func test_where_and_when_a_party_can_rest() -> void:   # SRV-03, SRV-07
	var w := _safe_world()
	w.combat.members[SOLDIER].satiety = 0.0
	_clear_food(w)
	assert_string_contains(w.rest_block(), "Too hungry")
	w.inventory.add(SOLDIER, "bread", 1)
	assert_eq(w.rest_block(), "")
	var m := w.add_monster("gut_crawler", Vector2i(1, 1))
	m.stats.hp = 1e6
	w.combat.alert(m)
	assert_eq(w.rest_block(), "Not during a fight")
	var plain := WorldSim.on_map(FloorMap.from_rows(["#####", "#.@.#", "#####"]), dungeon, balance)
	assert_string_contains(plain.rest_block(), "safe room")


func test_a_fight_interrupts_a_rest() -> void:   # SRV-03
	var w := _safe_world()
	var m := w.add_monster("gut_crawler", Vector2i(1, 1))
	m.stats.hp = 1e6
	m.move_cd_s = 1e6
	w.rest()
	_run(w, 1.0)
	assert_eq(w.resting, 0.0, "it saw the party")
	assert_true(w.messages.any(func(t): return t.contains("interrupted")))


func test_the_shrine_revives_for_gold() -> void:   # PTY-08, DGN-09
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[MARTIAL]
	h.hp = 0.0
	h.down = true
	w.inventory.gold = 5
	w.interact()
	assert_true(h.down, "not enough gold")
	w.inventory.gold = 25
	w.interact()
	assert_false(h.down)
	assert_eq(h.hp, 1.0)
	assert_eq(w.inventory.gold, 25 - int(balance.c("SHRINE_REVIVE_GOLD")))


func test_a_rest_revives_at_the_shrine() -> void:   # GDD §9, PTY-08
	var w := _safe_world()
	var a: CombatSim.Hero = w.combat.members[MARTIAL]
	var b: CombatSim.Hero = w.combat.members[ASSASSIN]
	for h in [a, b]:
		h.hp = 0.0
		h.down = true
	w.inventory.gold = 30   # enough for one
	w.rest()
	_run(w, float(balance.c("REST_DURATION_S")) + 0.1)
	assert_false(a.down, "revived, then healed by the rest")
	assert_gt(a.hp, 1.0)
	assert_true(b.down, "no gold left for the second")
	assert_eq(w.inventory.gold, 10)


func test_shrine_rules() -> void:   # review fixes: a pillar, not in a fight, no rest after a wipe
	var w := _safe_world()
	assert_false(w.move(PartyMover.Move.FORWARD), "the shrine blocks the way")
	assert_eq(w.party.pos, Vector2i(4, 4))
	var h: CombatSim.Hero = w.combat.members[MARTIAL]
	h.hp = 0.0
	h.down = true
	w.inventory.gold = 50
	var m := w.add_monster("gut_crawler", Vector2i(1, 1))
	m.stats.hp = 1e6
	w.combat.alert(m)
	assert_eq(w.use_shrine(), "Not during a fight")
	assert_true(h.down)
	w.combat.game_over = true
	w.combat.active = false
	assert_eq(w.rest_block(), "The party has fallen")


func test_eating_food_fills_you_up() -> void:   # SRV-01
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	_clear_food(w)
	w.inventory.add(SOLDIER, "bread", 1)
	h.satiety = 30.0
	var slot := -1
	for k in w.inventory.packs[SOLDIER].size():
		var s: Inventory.Stack = w.inventory.packs[SOLDIER][k]
		if s != null and s.id == "bread":
			slot = k
	assert_true(w.use_item_at(SOLDIER, slot), "usable with full HP when hungry")
	assert_almost_eq(h.satiety, 30.0 + float(w.items.item("bread")["satiety"]), 0.01)


func test_generated_floors_have_safe_rooms() -> void:   # DGN-09
	for f in [1, 2, 3]:
		var map := FloorGenerator.generate(f, 1000 + f, dungeon)
		assert_eq(map.safe_rooms.size(), int(dungeon.c("SAFE_ROOMS")["regular"]), "floor %d" % f)
		for i in map.safe_rooms:
			var shrine := map.rooms[i].get_center()
			assert_eq(map.count_tiles(FloorMap.Tile.SHRINE), map.safe_rooms.size())
			assert_false(map.spawns.any(func(s): return map.rooms[i].has_point(s["pos"])), "no monsters in a safe room")
		var again := FloorGenerator.generate(f, 1000 + f, dungeon)
		assert_eq(again.safe_rooms, map.safe_rooms, "the same from the same seed")
		assert_true(map.reachable_from(map.start).has(map.stairs_down), "the shrines block no way")


func test_safe_room_count_matches_the_simulation() -> void:   # DGN-09: one per SAFE_ROOM_EVERY_FIGHTS fights
	var fights := 0
	for k: String in balance.c("FIGHT_MIX"):
		fights += int(balance.c("FIGHT_MIX")[k])
	assert_eq(int(dungeon.c("SAFE_ROOMS")["regular"]), fights / int(balance.c("SAFE_ROOM_EVERY_FIGHTS")))


func test_survival_is_saved() -> void:   # SAV-02
	var w := _safe_world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.satiety = 33.0
	h.fatigue = 44.0
	w.rest()
	_run(w, 2.0)
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_almost_eq(w2.combat.members[SOLDIER].satiety, h.satiety, 0.001)
	assert_almost_eq(w2.combat.members[SOLDIER].fatigue, h.fatigue, 0.001)
	assert_almost_eq(w2.resting, w.resting, 0.001)
	var d := SaveGame.to_dict(w)
	for hd: Dictionary in d["heroes"]:
		hd.erase("satiety")
	var w3 := SaveGame.load_world(d, dungeon, balance)
	assert_eq(w3.combat.members[SOLDIER].satiety, float(balance.c("SATIETY_START")), "an older save starts hungry")

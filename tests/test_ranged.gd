extends GutTest
## Ranged attacks and ammunition (INV-10, CMB-07, Q-38, Q-47, GDD §11.2b, Q-101).

const M := PartyMover.Move
const SOLDIER := 0
const ASSASSIN := 2

var dungeon: DungeonData
var balance: BalanceData
var db: ItemDB

const HALL := [
	"##########",
	"#@.......#",
	"##########",
]


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()
	db = ItemDB.load_from()


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


## A hall with the party facing east, member `i` holding a Shortbow and `arrows` rounds, everyone else
## holding back.
func _archer(i: int, arrows: int, rows := HALL) -> WorldSim:
	var w := WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.inventory.worn[i]["main_hand"] = Inventory.Stack.new("shortbow")
	w.inventory.worn[i].erase("off_hand")
	if arrows > 0:
		w.inventory.add(i, "arrows", arrows)
	w.refresh_gear()
	for k in w.combat.members.size():
		w.set_order(k, GridCombat.ORDER_ATTACK if k == i else GridCombat.ORDER_HOLD)
	return w


func _arrows(w: WorldSim, i: int) -> int:
	return w.combat.ammo_count(i)


func test_a_ranged_member_shoots_down_the_line() -> void:   # INV-10, Q-38
	var w := _archer(ASSASSIN, 5)
	var m := w.add_monster("gut_crawler", Vector2i(5, 1))   # 4 tiles ahead
	m.stats.hp = 1e6
	m.move_cd_s = 1e6
	w.combat.alert(m)
	assert_eq(w.combat.ranged_target(), m)
	var hp := m.stats.hp
	_run(w, 1.0)
	assert_lt(_arrows(w, ASSASSIN), 5, "a round a shot")
	assert_true(m.stats.hp < hp or w.messages.any(func(t): return t.contains("misses")), "it shot")
	assert_true(w.combat.members[ASSASSIN].ranged)


func test_no_rounds_no_shot() -> void:   # INV-10
	var w := _archer(ASSASSIN, 0)
	var m := w.add_monster("gut_crawler", Vector2i(5, 1))
	m.stats.hp = 1e6
	m.move_cd_s = 1e6
	w.combat.alert(m)
	var hp := m.stats.hp
	_run(w, 3.0)
	assert_eq(m.stats.hp, hp, "nothing to shoot with")
	var told := w.messages.filter(func(t): return t.contains("out of Arrows"))
	assert_eq(told.size(), 1, "said once")


func test_the_back_row_shoots() -> void:   # PTY-02: the back row uses ranged weapons
	var w := _archer(ASSASSIN, 3)
	w.combat.members[ASSASSIN].row = "back"
	var m := w.add_monster("gut_crawler", Vector2i(4, 1))
	m.stats.hp = 1e6
	m.move_cd_s = 1e6
	w.combat.alert(m)
	_run(w, 1.0)
	assert_lt(_arrows(w, ASSASSIN), 3)


func test_walls_stop_a_shot() -> void:   # Q-38
	var w := _archer(ASSASSIN, 3, ["##########", "#@..#....#", "##########"])
	w.add_monster("gut_crawler", Vector2i(6, 1))
	assert_null(w.combat.ranged_target())
	var acts := w.combat.get_actions()
	assert_eq(acts.blocked_reason(ASSASSIN, "attack"), "Nothing in range")


func test_attack_action_reasons() -> void:   # INV-10
	var w := _archer(ASSASSIN, 0)
	w.add_monster("gut_crawler", Vector2i(5, 1))
	var acts := w.combat.get_actions()
	assert_eq(acts.blocked_reason(ASSASSIN, "attack"), "Out of Arrows")
	w.inventory.add(ASSASSIN, "arrows", 1)
	assert_eq(acts.blocked_reason(ASSASSIN, "attack"), "")
	assert_true(acts.perform(ASSASSIN, "attack"))
	assert_eq(_arrows(w, ASSASSIN), 0, "the Attack action uses a round too")


func test_ranged_damage_uses_dex() -> void:   # CMB-07
	var h := CombatSim.Hero.new()
	h.die = 1
	h.key_mod = 0
	h.dex_mod = 4
	h.ranged = true
	var rng := RandomNumberGenerator.new()
	var hits: Array = []
	for s in 40:
		rng.seed = s
		hits.append(Rules.hero_weapon_attack(rng, h, 100, 0, 0.0, 1.0, 1.0, 0.0, 1.0, false, true))
	rng.seed = 1
	var melee := Rules.hero_weapon_attack(rng, h, 100, 0, 0.0, 1.0, 1.0, 0.0, 1.0, false)
	assert_true(melee == 0.0 or is_equal_approx(melee, 1.0), "a melee hit with a bow in hand uses the key stat")
	assert_true(hits.all(func(d): return d == 0.0 or is_equal_approx(d, 5.0)), "1d1 + DEX 4 (or a miss)")
	assert_true(hits.has(5.0))


func test_ammunition_budget() -> void:   # GDD §11.2b: caches and drops for each ranged user
	var c := Campaign.new_game(9, dungeon, balance)
	c.inventory.worn[SOLDIER]["main_hand"] = Inventory.Stack.new("shortbow")
	c.inventory.worn[SOLDIER].erase("off_hand")
	var w := c.enter(3)
	var spots: Array = w.combat.monsters.map(func(m): return m.pos)
	w.combat.monsters.clear()   # monsters with no bestiary ammunition of their own, so only the budget drops
	for p: Vector2i in spots.slice(0, 8):
		w.add_monster("gut_crawler", p)
	var placed := 0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if e["id"] == "arrows":
				placed += int(e["count"])
	var cache := roundi(float(balance.c("AMMO_SHOTS_PER_FLOOR")) * float(balance.c("AMMO_CACHE_SHARE")))
	assert_true(placed >= cache, "the caches hold %d (+ any with a bow): %d" % [cache, placed])
	assert_true(w.ammo_rates.has("arrows"), "the kills drop arrows too")
	var before := placed
	var earned := 0.0
	for m in w.combat.monsters:
		earned += float(balance.tier(m.stats.tier)["hp"]) * float(w.ammo_rates["arrows"])
		m.stats.hp = 0.0
		w.combat.check_death(m)
		w._drain_events()
	var after := 0
	for pile in w.loot:
		for e: Dictionary in pile["items"]:
			if e["id"] == "arrows":
				after += int(e["count"])
	assert_eq(after - before, ceili(earned - 1e-9), "every round owed is dropped by the last kill")


func test_a_ranged_weapon_lies_with_rounds() -> void:   # GDD §11.2b
	var g := LootGenerator.new()
	g.db = db
	g.data = balance
	var rng := RandomNumberGenerator.new()
	for s in 20:
		rng.seed = s
		var r := g.weapon_rounds("nail_gun", rng)
		assert_eq(r["id"], "nails")
		assert_true(int(r["count"]) >= 10 and int(r["count"]) <= 20)
	assert_true(g.weapon_rounds("dagger", rng).is_empty())
	for s in 30:   # in generated loot, every ranged weapon's pile holds its rounds
		var w := WorldSim.create(1 + s % 5, 300 + s, dungeon, balance)
		for pile in w.loot:
			for e: Dictionary in pile["items"]:
				var ammo := String(db.item(String(e["id"])).get("ammo", ""))
				if ammo != "":
					assert_true((pile["items"] as Array).any(func(x): return x["id"] == ammo), "%s with %s" % [e["id"], ammo])


func test_two_archers_share_the_rounds() -> void:   # review fix
	var w := _archer(ASSASSIN, 0)
	w.inventory.worn[SOLDIER]["main_hand"] = Inventory.Stack.new("shortbow")
	w.inventory.worn[SOLDIER].erase("off_hand")
	w.refresh_gear()
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "arrows", "count": 21}])
	w.move(M.FORWARD)
	assert_eq(_arrows(w, SOLDIER) + _arrows(w, ASSASSIN), 21)
	assert_true(absi(_arrows(w, SOLDIER) - _arrows(w, ASSASSIN)) <= 1, "split evenly")


func test_boss_floors_get_more_rounds() -> void:   # review fix: their extra fights
	assert_gt(LootBudget.ammo_shots(balance, true), LootBudget.ammo_shots(balance, false))
	assert_almost_eq(LootBudget.ammo_shots(balance, false), float(balance.c("AMMO_SHOTS_PER_FLOOR")), 0.001)


func test_an_older_save_keeps_dex() -> void:   # review fix
	var w := WorldSim.create(1, 3, dungeon, balance)
	var d := SaveGame.to_dict(w)
	for hd: Dictionary in d["heroes"]:
		hd.erase("dex_mod")
	var w2 := SaveGame.load_world(d, dungeon, balance)
	for i in w.combat.members.size():
		assert_eq(w2.combat.members[i].dex_mod, w.combat.members[i].dex_mod, w.combat.members[i].cls)


func test_a_survivor_stops_a_shot() -> void:   # review fix
	var w := _archer(ASSASSIN, 3)
	w.add_monster("gut_crawler", Vector2i(5, 1))
	w.combat.blockers[Vector2i(3, 1)] = WorldSim.SURVIVOR
	assert_null(w.combat.ranged_target())


func test_ammunition_goes_to_its_shooter() -> void:   # INV-10
	var w := _archer(ASSASSIN, 0)
	var ahead := w.party.ahead()
	w.add_loot(ahead, [{"id": "arrows", "count": 12}])
	w.move(M.FORWARD)
	assert_eq(_arrows(w, ASSASSIN), 12, "into the archer's pack, not the first one")
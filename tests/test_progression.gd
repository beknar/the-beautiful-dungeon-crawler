extends GutTest
## Attributes, XP, levelling, special-move ranks and ultimates (ATR-01, PRG-01/02, CLS-01/05, CMB-09,
## CMB-18, STS-03; Progression, Q-106).

const M := PartyMover.Move
const SOLDIER := 0   # data/party.json's test party
const MARTIAL := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4
const CLASSES := ["Soldier", "Martial Artist", "Assassin", "Doctor", "Occultist"]

var dungeon: DungeonData
var balance: BalanceData

const ROOM := [
	"#######",
	"#.....#",
	"#.....#",
	"#..@..#",
	"#.....#",
	"#.....#",
	"#######",
]


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _world() -> WorldSim:
	var w := WorldSim.on_map(FloorMap.from_rows(ROOM), dungeon, balance)
	for k in w.combat.members.size():
		w.set_order(k, GridCombat.ORDER_HOLD)
	return w


func _kill(w: WorldSim, m: FloorMonster) -> void:
	m.stats.hp = 0.0
	w.combat.check_death(m)
	w._drain_events()


## Puts member i at `level` with its scores for that level, and its ultimate trained.
func _at_level(w: WorldSim, i: int, level: int) -> CombatSim.Hero:
	var h: CombatSim.Hero = w.combat.members[i]
	h.level = level
	h.attrs = Progression.attrs_at(balance, h.cls, level)
	h.ult_train = 1e6
	w.rederive(i)
	h.hp = h.max_hp
	h.res = h.pool_max
	return h


func test_scores_give_the_simulations_hero() -> void:   # ATR-01: one source of hero stats
	var sim := CampaignSim.new(balance, 1, "careful")
	for cls in CLASSES:
		for level in range(1, 31):
			var s := sim.make_hero(cls, level)
			var h := CombatSim.Hero.new()
			h.cls = cls
			h.level = level
			h.attrs = Progression.attrs_at(balance, cls, level)
			Progression.derive(balance, h)
			var at := "%s level %d" % [cls, level]
			assert_eq(h.key_mod, s.key_mod, at + " key mod")
			assert_eq(h.con_mod, s.con_mod, at + " CON mod")
			assert_eq(h.dex_mod, s.dex_mod, at + " DEX mod")
			assert_eq(h.atk, s.atk, at + " attack bonus")
			assert_almost_eq(h.ac, s.ac, 0.001, at + " AC")
			assert_almost_eq(h.max_hp, s.max_hp, 0.001, at + " HP")
			assert_almost_eq(h.pool_max, s.pool_max, 0.001, at + " pool")
			assert_almost_eq(h.stamina_max, s.stamina_max, 0.001, at + " Stamina")


func test_starting_scores() -> void:   # ATR-01, balance.md §3
	for cls in CLASSES:
		var a := Progression.attrs_at(balance, cls, 1)
		assert_eq(int(a[Progression.key_attr(balance, cls)]), 16, cls + " key stat starts at 16")
		for k: String in a:
			assert_between(int(a[k]), 10, 16, "%s %s" % [cls, k])
	assert_eq(Progression.key_score(balance, 29), 30, "30 at level 29")
	assert_eq(Progression.key_score(balance, 30), 30)


func test_levelling() -> void:   # PRG-01, PRG-02, Q-31, Q-42
	var h := CombatSim.Hero.new()
	h.cls = "Soldier"
	h.level = 1
	h.attrs = Progression.attrs_at(balance, "Soldier", 1)
	assert_eq(Progression.xp_to_next(balance, 1), 100.0)
	assert_eq(Progression.xp_to_next(balance, 4), 1600.0, "100 x L²")
	assert_eq(Progression.gain_xp(balance, h, 99.0), 0)
	assert_eq(Progression.gain_xp(balance, h, 1.0), 1, "level 2 at 100 XP")
	assert_eq([h.level, h.free_points, int(h.attrs["str"])], [2, 1, 16], "an even level: a free point")
	assert_eq(Progression.gain_xp(balance, h, 400.0), 1)
	assert_eq([h.level, h.free_points, int(h.attrs["str"])], [3, 1, 17], "an odd level: the key stat")
	assert_almost_eq(h.xp, 0.0, 0.001)
	h.level = 30
	h.xp = 0.0
	assert_eq(Progression.gain_xp(balance, h, 1e6), 0, "the level cap")
	assert_eq(h.level, 30)


func test_kills_give_xp_split_among_the_conscious() -> void:   # PRG-01, balance.md §3
	var w := _world()
	w.combat.members[MARTIAL].down = true
	w.combat.members[MARTIAL].hp = 0.0
	var m := w.add_monster("gut_crawler", Vector2i(3, 1))
	var xp := Progression.kill_xp(balance, 1, m.stats.tier)
	assert_almost_eq(xp, float(balance.row(1)["xp_t3"]) * float(balance.tier(m.stats.tier)["hp"]), 0.001)
	_kill(w, m)
	for i in [SOLDIER, ASSASSIN, DOCTOR, OCCULTIST]:
		assert_almost_eq(w.combat.members[i].xp, xp / 4.0, 0.001, CLASSES[i])
	assert_eq(w.combat.members[MARTIAL].xp, 0.0, "nothing for the unconscious")


func test_a_kill_can_level_the_party_up() -> void:   # PRG-02
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.xp = 99.5
	h.hp = h.max_hp * 0.5
	var old_max := h.max_hp
	_kill(w, w.add_monster("gut_crawler", Vector2i(3, 1)))
	assert_eq(h.level, 2)
	assert_gt(h.max_hp, old_max, "more HP")
	assert_almost_eq(h.hp / h.max_hp, 0.5, 0.001, "the same share of it")
	assert_true(w.messages.any(func(t): return t.contains("reaches level 2")))
	assert_eq(h.free_points, 1)


func test_placing_a_free_point() -> void:   # PRG-02, Q-106
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	assert_eq(w.place_point(SOLDIER, "con"), "No points to place")
	h.free_points = 2
	var hp := h.max_hp
	assert_eq(w.place_point(SOLDIER, "con"), "")
	assert_eq(int(h.attrs["con"]), 15)
	assert_eq(h.max_hp, hp, "CON 15 has the same modifier as 14")
	assert_eq(w.place_point(SOLDIER, "con"), "")
	assert_gt(h.max_hp, hp, "CON 16 raises HP")
	assert_eq(h.free_points, 0)
	h.free_points = 1
	h.attrs["dex"] = 30
	assert_string_contains(w.place_point(SOLDIER, "dex"), "maximum")


func test_special_moves_grow_with_rank() -> void:   # CLS-01, class-abilities.md
	assert_eq(Progression.special_rank(balance, 5), 1)
	assert_eq(Progression.special_rank(balance, 6), 2)
	assert_eq(Progression.special_rank(balance, 30), 6)
	assert_eq(Progression.at_rank([5.0, 10.0], 1), 5.0)
	assert_eq(Progression.at_rank([5.0, 10.0], 6), 10.0)
	assert_eq(Progression.at_rank([5.0, 10.0], 2), 6.0, "Shield Bash: 5 + rank - 1, as the simulation")
	var w := _world()
	_at_level(w, SOLDIER, 12)
	var m := w.add_monster("gut_crawler", Vector2i(3, 2))
	m.stats.hp = 1e6
	w.combat.alert(m)
	w.combat.members[SOLDIER].cd = 0.0
	assert_true(w.combat.get_actions().perform(SOLDIER, "special"), "Shield Bash")
	assert_almost_eq(m.stun_left, 7.0, 0.001, "rank 3: 7 s")


func test_an_ultimate_needs_level_and_training() -> void:   # CLS-05
	var w := _world()
	var acts := w.combat.get_actions()
	assert_eq(acts.blocked_reason(SOLDIER, "ultimate"), "Unlocks at level 8")
	var h := _at_level(w, SOLDIER, 8)
	h.ult_train = 0.0
	assert_string_contains(acts.blocked_reason(SOLDIER, "ultimate"), "Training (0 / 1500 XP)")
	h.attrs["int"] = 14   # INT +2: 10% less training
	assert_almost_eq(Progression.ult_training_need(balance, h), 1350.0, 0.001)
	h.ult_train = 1350.0
	assert_eq(Progression.ult_rank(balance, h), 1)
	assert_eq(acts.blocked_reason(SOLDIER, "ultimate"), "Not in a fight")
	h.level = 18
	assert_eq(Progression.ult_rank(balance, h), 2)
	h.level = 28
	assert_eq(Progression.ult_rank(balance, h), 3)


func test_training_counts_xp_after_the_unlock() -> void:
	var h := CombatSim.Hero.new()
	h.cls = "Doctor"
	h.level = 7
	h.attrs = Progression.attrs_at(balance, "Doctor", 7)
	h.xp = 4800.0
	Progression.gain_xp(balance, h, 100.0)   # 4,900 reaches level 8 with nothing over
	assert_eq(h.level, 8)
	assert_almost_eq(h.ult_train, 0.0, 0.001)
	Progression.gain_xp(balance, h, 300.0)
	assert_almost_eq(h.ult_train, 300.0, 0.001)


func test_training_counts_xp_paying_for_later_levels() -> void:   # review fix
	var h := CombatSim.Hero.new()
	h.cls = "Doctor"
	h.level = 7
	h.attrs = Progression.attrs_at(balance, "Doctor", 7)
	h.xp = 4800.0
	Progression.gain_xp(balance, h, 7000.0)   # 100 to level 8, 6,400 to level 9, 500 over
	assert_eq(h.level, 9)
	assert_almost_eq(h.ult_train, 6900.0, 0.001)


func test_execution_rules() -> void:   # review fix: the front row for a blade, a round for a shot
	var w := _world()
	var h := _at_level(w, ASSASSIN, 8)
	var m := w.add_monster("gut_crawler", Vector2i(3, 2))
	m.stats.hp = 1e6
	w.combat.alert(m)
	h.cd = 0.0
	h.row = "back"
	assert_eq(w.combat.get_actions().blocked_reason(ASSASSIN, "ultimate"), "Needs the front row")
	w.inventory.worn[ASSASSIN]["main_hand"] = Inventory.Stack.new("shortbow")
	w.inventory.worn[ASSASSIN].erase("off_hand")
	w.refresh_gear()
	assert_eq(w.combat.get_actions().blocked_reason(ASSASSIN, "ultimate"), "Out of Arrows")
	w.inventory.add(ASSASSIN, "arrows", 2)
	assert_eq(w.combat.get_actions().blocked_reason(ASSASSIN, "ultimate"), "")
	assert_true(w.combat.get_actions().perform(ASSASSIN, "ultimate"))
	assert_eq(w.combat.ammo_count(ASSASSIN), 1, "the shot used a round")


func test_recruits_get_their_levels_points() -> void:   # review fix
	var c := Campaign.new_story(3, dungeon, balance)
	c.members[0].level = 6
	var i := c.add_member("Doctor", "Dex", "copper", 2)
	assert_eq(c.members[i].free_points, 3, "levels 2, 4 and 6")


func test_ultimate_cooldown_cut_by_cha() -> void:   # class-abilities.md: -4% per CHA mod, at most halved
	assert_almost_eq(Progression.ult_cooldown(balance, "Soldier", 0), 156.0, 0.001)
	assert_almost_eq(Progression.ult_cooldown(balance, "Soldier", 2), 156.0 * 0.92, 0.001)
	assert_almost_eq(Progression.ult_cooldown(balance, "Soldier", 20), 78.0, 0.001, "at most halved")


func test_hold_the_line() -> void:   # class-abilities.md, STS-03
	var w := _world()
	var h := _at_level(w, SOLDIER, 8)
	h.attrs["cha"] = 14
	var ahead := w.add_monster("gut_crawler", Vector2i(3, 2))
	var behind := w.add_monster("gut_crawler", Vector2i(3, 4))
	for m in [ahead, behind]:
		m.stats.hp = 1e6
	w.combat.alert(ahead)
	h.cd = 0.0
	assert_true(w.combat.get_actions().perform(SOLDIER, "ultimate"))
	assert_almost_eq(ahead.stun_left, 3.0, 0.001)
	assert_almost_eq(behind.stun_left, 3.0, 0.001)
	assert_almost_eq(h.ult_cd, 156.0 * 0.92, 0.001, "CHA 14 cuts it 8%")
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "ultimate"), "Recharging")
	# Guarding: a hit from behind on the back row goes to the Soldier, at half damage
	ahead.stun_left = 0.0
	behind.stun_left = 0.0
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	var occ: CombatSim.Hero = w.combat.members[OCCULTIST]
	var hp := [doc.hp, occ.hp]
	behind.stats.atk = 100
	for k in 20:
		w.combat._monster_attack(behind, 2)
	assert_eq([doc.hp, occ.hp], hp, "the back row is guarded")
	assert_lt(h.hp, h.max_hp)


func test_execution_kills_a_weak_monster() -> void:
	var w := _world()
	var h := _at_level(w, ASSASSIN, 8)
	var m := w.add_monster("gut_crawler", Vector2i(3, 2))
	w.combat.alert(m)
	m.stats.hp = 0.2 * m.stats.max_hp
	h.cd = 0.0
	assert_true(w.combat.get_actions().perform(ASSASSIN, "ultimate"))
	assert_false(m.alive(), "at or below 25%: dies outright")
	var big := w.add_monster("gut_crawler", Vector2i(3, 2))
	big.stats.hp = 1e6
	w.combat.alert(big)
	h.ult_cd = 0.0
	h.cd = 0.0
	w.combat.get_actions().perform(ASSASSIN, "ultimate")
	assert_lt(big.stats.hp, 1e6, "otherwise a big hit")


func test_cataclysm_and_eye_of_the_storm() -> void:
	var w := _world()
	var occ := _at_level(w, OCCULTIST, 8)
	var near := w.add_monster("gut_crawler", Vector2i(3, 2))
	var far := w.add_monster("gut_crawler", Vector2i(1, 1))
	for m in [near, far]:
		m.stats.hp = 1e6
	w.combat.alert(near)
	occ.cd = 0.0
	assert_true(w.combat.get_actions().perform(OCCULTIST, "ultimate"))
	assert_lt(far.stats.hp, 1e6, "every visible monster")
	var expected := Rules.spell_damage(150.0, float(balance.row(1)["k_factor"])) * Rules.level_mult(8, float(balance.c("DAMAGE_PER_LEVEL")))
	assert_almost_eq(1e6 - near.stats.hp, expected, 0.01, "power 150, no roll")
	var ma := _at_level(w, MARTIAL, 8)
	ma.res = 0.0
	ma.cd = 0.0
	var before := far.stats.hp
	near.stats.hp = 1e6
	assert_true(w.combat.get_actions().perform(MARTIAL, "ultimate"))
	assert_eq(far.stats.hp, before, "only the 4 sides")
	assert_lt(near.stats.hp, 1e6)
	assert_almost_eq(ma.res, 0.5 * ma.pool_max, 0.001, "refills half her Ki")


func test_miracle() -> void:
	var w := _world()
	var doc := _at_level(w, DOCTOR, 8)
	var sol: CombatSim.Hero = w.combat.members[SOLDIER]
	sol.hp = 0.0
	sol.down = true
	var ass: CombatSim.Hero = w.combat.members[ASSASSIN]
	ass.hp = 0.1 * ass.max_hp
	var m := w.add_monster("gut_crawler", Vector2i(3, 2))
	m.stats.hp = 1e6
	w.combat.alert(m)
	doc.cd = 0.0
	assert_true(w.combat.get_actions().perform(DOCTOR, "ultimate"))
	assert_false(sol.down)
	assert_almost_eq(sol.hp, 0.3 * sol.max_hp, 0.01, "revived at 30%")
	assert_almost_eq(ass.hp, 0.5 * ass.max_hp, 0.01, "healed to 50%")


func test_a_dexterity_ring_raises_dex() -> void:   # INV-09, GDD §11.4
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[ASSASSIN]
	var ac := h.ac
	var atk := h.atk
	var ring := "dex_ring_5"
	var b := float(w.items.item(ring)["bonus"])
	assert_eq(w.inventory.equip_new(ASSASSIN, ring, "ring_1"), "")
	w.refresh_gear()
	var dex := mini(30, floori(16 * (1.0 + b)))
	assert_eq(h.dex_mod, Rules.mod(dex))
	assert_eq(h.ac, ac + Rules.mod(dex) - Rules.mod(16), "AC follows DEX")
	assert_eq(h.atk, atk + Rules.mod(dex) - Rules.mod(16), "DEX is her key stat")
	assert_eq(int(h.attrs["dex"]), 16, "the score itself doesn't change")


func test_flee_uses_cha() -> void:   # CMB-09
	var w := _world()
	var m := w.add_monster("gut_crawler", Vector2i(3, 2))
	w.combat.alert(m)
	var acts := w.combat.get_actions()
	assert_almost_eq(acts.flee_chance(), 0.05, 0.0001, "no CHA modifiers")
	w.combat.members[DOCTOR].attrs["cha"] = 15   # +2
	assert_almost_eq(acts.flee_chance(), 0.15, 0.0001, "the party's best CHA mod")
	m.stats.tier = 4   # MONSTER_CHA_MOD: +1
	assert_almost_eq(acts.flee_chance(), 0.10, 0.0001, "the strongest enemy's")


func test_recruits_join_at_the_lowest_level() -> void:   # PTY-04, Q-106
	var c := Campaign.new_story(3, dungeon, balance)
	c.members[0].level = 4
	var i := c.add_member("Doctor", "Dex", "copper", 2)
	assert_eq(c.members[i].level, 4)


func test_progress_is_saved() -> void:   # SAV-02
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.xp = 42.5
	h.free_points = 1
	w.place_point(SOLDIER, "cha")
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	var h2: CombatSim.Hero = w2.combat.members[SOLDIER]
	assert_eq(h2.attrs, h.attrs)
	assert_almost_eq(h2.xp, 42.5, 0.001)
	assert_eq(h2.free_points, 0)
	var d := SaveGame.to_dict(w)
	for hd: Dictionary in d["heroes"]:
		hd.erase("attrs")
	var w3 := SaveGame.load_world(d, dungeon, balance)
	assert_eq(w3.combat.members[ASSASSIN].attrs, Progression.attrs_at(balance, "Assassin", 1), "an older save gets the class's scores")

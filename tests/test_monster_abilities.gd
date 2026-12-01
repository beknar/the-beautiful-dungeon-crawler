extends GutTest
## The Act I monster abilities in the balance simulation (Q-45, bestiary.md, data/monsters.json).

var data: BalanceData


func before_all() -> void:
	data = BalanceData.load_from()


func _sim_with(heroes: Array, monsters: Array = []) -> CombatSim:
	var sim := CombatSim.new()
	var ctx := CombatSim.Context.new()
	ctx.data = data
	ctx.row = data.row(1)
	ctx.floor_num = 1
	ctx.level = 1
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 7
	sim.ctx = ctx
	sim.heroes = heroes
	sim.monsters = monsters
	return sim


func _hero(row: String = "front", hp: float = 100.0) -> CombatSim.Hero:
	var h := CombatSim.Hero.new()
	h.cls = "Soldier"
	h.row = row
	h.max_hp = 100.0
	h.hp = hp
	h.ac = 10.0
	h.die = 6
	return h


## A monster of type id on floor 1, facing the party from `dir`, with its own copy of its abilities
## so a test can change them.
func _typed(id: String, dir: int = 0) -> CombatSim.Monster:
	var m := CombatSim.make_typed(data, data.row(1), id)
	m.ab = m.ab.duplicate(true)
	m.dir = dir
	m.max_hp = 100.0
	m.hp = 100.0
	return m


func test_act_one_roster_by_tier() -> void:   # bestiary.md Act I
	assert_eq(data.act_types("I", 1).size(), 6)
	assert_eq(data.act_types("I", 2), ["monster_underwater_04"] as Array[String])
	assert_eq(data.act_types("I", 3).size(), 4)
	assert_eq(data.act_types("I", 4).size(), 3)
	assert_false(data.act_types("I", 3).has("gut_crawler"), "the Prototype's placeholder isn't in the roster")
	assert_true(data.act_types("II", 1).is_empty())
	var profiles: Dictionary = data.c("SIM_AI_DIRECTIONS")
	for id: String in data.monster_types:
		var rec: Dictionary = data.monster_types[id]
		if rec.has("ai"):
			assert_true(profiles.has(rec["ai"]), "%s has a known AI profile" % id)


func test_act_of_floor() -> void:
	assert_eq(data.act_of(1), "I")
	assert_eq(data.act_of(5), "I")
	assert_eq(data.act_of(6), "II")
	assert_eq(data.act_of(30), "VI")


func test_floors_one_to_five_use_act_one_types() -> void:
	var sim := CampaignSim.new(data, 3, "careful")
	for f in range(1, 6):
		for m in sim._make_monsters(f, "elite", 5):
			assert_ne(m.type_id, "", "floor %d monsters have a type" % f)
			assert_eq(int(data.monster_types[m.type_id]["tier"]), m.tier)
	for m in sim._make_monsters(6, "elite", 5):
		assert_eq(m.type_id, "", "no Act II types yet: generic monsters")


func test_ai_sets_the_attack_direction() -> void:
	var sim := CampaignSim.new(data, 3, "careful")
	var counts := [0, 0, 0, 0]
	assert_eq(sim._attack_dir(_typed("monster_underwater_01"), counts), 0, "a guard holds the front")
	for i in 20:
		assert_ne(sim._attack_dir(_typed("creepy"), counts), 0, "an ambusher comes from a side or the rear")
		var dog := sim._attack_dir(_typed("ripper_dog"), counts)
		assert_true(dog == 1 or dog == 3, "a pounce lands on a side")
	assert_eq(sim._attack_dir(_typed("rat"), [1, 1, 0, 1]), 2, "a swarm fills the open side")


func test_bleeding_stacks_tick_and_cap() -> void:   # GDD §8.4
	var h := _hero()
	var m := _typed("rat")
	var sim := _sim_with([h], [m])
	sim._add_bleed(h, m, 4, 4.0)
	assert_eq(h.bleeds.size(), 3, "at most 3 stacks")
	for i in 10:
		sim._tick_dots(h)
	var per_s := float(data.c("MONSTER_BLEED_TICK_SHARE")) * m.dmg / 0.5
	assert_almost_eq(100.0 - h.hp, 3.0 * per_s, 0.01)
	for i in 30:
		sim._tick_dots(h)
	assert_true(h.bleeds.is_empty(), "stacks run out")


func test_a_heal_removes_one_bleed_stack_but_a_regen_tick_does_not() -> void:
	var h := _hero("front", 50.0)
	var m := _typed("rat")
	var sim := _sim_with([h], [m])
	sim._add_bleed(h, m, 2, 4.0)
	sim._heal(h, 1.0, false)
	assert_eq(h.bleeds.size(), 2)
	sim._heal(h, 10.0)
	assert_eq(h.bleeds.size(), 1)


func test_slowed_doubles_cooldowns() -> void:
	var h := _hero()
	var sim := _sim_with([h])
	assert_almost_eq(sim._action_cd(h, 2.0), 2.0, 0.001)
	h.slowed = 1.0
	assert_almost_eq(sim._action_cd(h, 2.0), 4.0, 0.001)


func test_on_hit_statuses() -> void:
	var h := _hero()
	var slider := _typed("parasite_slider")
	slider.ab["on_hit"][0]["chance"] = 1.0
	var sim := _sim_with([h], [slider])
	sim._apply_on_hit(slider, h, slider.ab["on_hit"])
	assert_gt(h.slowed, 0.0)
	var crab := _typed("monster_underwater_05")
	crab.ab["on_hit"][0]["chance"] = 0.0
	sim._apply_on_hit(crab, h, crab.ab["on_hit"])
	assert_lte(sim.grappled_left, 0.0, "a 0% chance never lands")


func test_vest_and_hard_shell() -> void:
	var sim := _sim_with([_hero()])
	var vest := _typed("half_creature_02")
	sim._damage_monster(vest, 10.0)
	assert_almost_eq(vest.hp, 91.0, 0.001, "Vest: -10%")
	var crab := _typed("monster_underwater_05")
	sim._damage_monster(crab, 10.0, true)
	assert_almost_eq(crab.hp, 92.5, 0.001, "Hard Shell: -25% melee")
	sim._damage_monster(crab, 10.0)
	assert_almost_eq(crab.hp, 82.5, 0.001, "spells hit normally")


func test_reflect_turns_melee_back() -> void:
	var h := _hero()
	var m := _typed("monster_underwater_01")
	m.ab["reflect_melee"] = 1.0
	m.ac = -100
	var sim := _sim_with([h], [m])
	for i in 5:
		sim._attack(h, m)
	assert_eq(m.hp, 100.0, "every hit is turned back")
	assert_lt(h.hp, 100.0, "the attacker takes it")


func test_curl_up_once() -> void:
	var sim := _sim_with([_hero()])
	var m := _typed("pangolin")
	sim._damage_monster(m, 60.0)
	assert_gt(m.curl_left, 0.0, "curls up below 50% HP")
	sim._damage_monster(m, 10.0)
	assert_almost_eq(m.hp, 35.0, 0.001, "takes half damage while curled")
	m.curl_left = 0.0
	sim._damage_monster(m, 10.0)
	assert_lte(m.curl_left, 0.0, "only once per fight")


func test_rat_flees_without_counting_a_kill() -> void:
	var sim := _sim_with([_hero()])
	var rat := _typed("rat")
	sim._damage_monster(rat, 80.0)
	assert_false(rat.alive(), "gone below 25% HP")
	assert_eq(sim.killed_t3, 0.0, "no kill, so no kill food")


func test_ambush_bite_crits_first() -> void:
	var h := _hero()
	h.ac = 1000.0   # a normal attack can't hit
	var creepy := _typed("creepy")
	creepy.cd = 0.0
	var sim := _sim_with([h], [creepy])
	sim._monsters_act()
	assert_lt(h.hp, 100.0, "the ambush lands anyway")
	assert_true(creepy.ambushed)


func test_hunter_hits_the_weakest_member_it_can_reach() -> void:
	var strong := _hero("front", 90.0)
	var weak := _hero("back", 30.0)
	var slider := _typed("parasite_slider", 1)
	var sim := _sim_with([strong, weak], [slider])
	assert_eq(sim._pick_target(1, slider), weak)
	assert_eq(sim._pick_target(0, slider), strong, "from ahead it can only reach the front row")


func test_death_burst_poisons_the_row_facing_it() -> void:
	var front := _hero("front")
	var back := _hero("back")
	var gut := _typed("half_creature_01", 0)
	var sim := _sim_with([front, back], [gut])
	sim._kill_monster(gut)
	assert_gt(front.poison_left, 0.0)
	assert_eq(back.poison_left, 0.0, "an attacker ahead faces the front row")
	for i in 40:
		sim._tick_dots(front)
	assert_almost_eq(100.0 - front.hp, 2.0, 0.05, "1% of max HP per turn for 2 turns")


func test_impale_winds_up_then_hits_twice_as_hard_with_two_bleeds() -> void:
	var h := _hero()
	h.ac = -100.0
	var m := _typed("monster_underwater_01")
	m.cd = 100.0   # no basic attacks
	m.timed_cd = 0.05
	var sim := _sim_with([h], [m])
	sim._monsters_act()
	assert_gt(m.timed_windup, 0.0, "winds up first")
	assert_eq(h.hp, 100.0)
	for i in 15:
		sim._monsters_act()
	assert_eq(h.bleeds.size(), 2)
	assert_gte(100.0 - h.hp, 2.0 * m.dmg * 0.75 - 0.001, "2x a basic hit")


func test_quill_shake_hits_the_whole_party() -> void:
	var a := _hero("front")
	var b := _hero("back")
	var dog := _typed("ripper_dog", 1)
	dog.cd = 100.0
	dog.timed_cd = 0.05
	var sim := _sim_with([a, b], [dog])
	sim._monsters_act()
	assert_lt(a.hp, 100.0)
	assert_lt(b.hp, 100.0)


func _policy(name: String) -> Dictionary:
	return data.c("SIM_POLICIES")[name]


func test_careful_party_turns_to_a_flanker_hitting_the_back_row() -> void:   # Q-92 option (a)
	var front := _hero("front")
	var back := _hero("back")
	var side := _typed("parasite_slider", 1)
	var ahead := _typed("rat", 0)
	var sim := _sim_with([front, back], [ahead, side])
	sim.ctx.pol = _policy("careful")
	sim._note_flanker(side, front)
	assert_eq(sim.flank_dir, -1, "a hit on the front row doesn't make the party turn")
	sim._note_flanker(ahead, back)
	assert_eq(sim.flank_dir, -1, "nor does a monster already ahead")
	sim._note_flanker(side, back)
	assert_eq(sim.flank_dir, 1)


func test_careless_party_ignores_flankers() -> void:
	var back := _hero("back")
	var side := _typed("parasite_slider", 3)
	var sim := _sim_with([_hero("front"), back], [side])
	sim.ctx.pol = _policy("careless")
	sim._note_flanker(side, back)
	assert_eq(sim.flank_dir, -1)


func test_the_party_holds_the_flanker_side_until_it_is_clear() -> void:
	var front := _hero("front")
	front.die = 1
	var back := _hero("back")
	var ahead := _typed("rat", 0)
	ahead.hp = 1e6
	ahead.max_hp = 1e6
	ahead.ab = {}
	var side := _typed("parasite_slider", 1)
	side.hp = 1e6
	side.max_hp = 1e6
	var sim := _sim_with([front, back], [ahead, side])
	sim.ctx.pol = _policy("careful")
	sim.ctx.kind = "regular"
	sim.flank_dir = 1
	front.cd = 100.0
	back.cd = 100.0
	ahead.cd = 100.0
	side.cd = 100.0
	sim.run(sim.heroes, sim.monsters, sim.ctx)   # nobody acts; the fight times out
	assert_eq(sim.facing, 1, "turned to the flanker and stayed")


func test_knockback_into_a_wall_or_open_floor() -> void:
	var h := _hero()
	var m := _typed("monster_underwater_03")
	var sim := _sim_with([h], [m])
	var chance: float = data.constants["KNOCKBACK_WALL_CHANCE"]
	data.constants["KNOCKBACK_WALL_CHANCE"] = 1.0
	sim._knock_back_party(1)
	assert_almost_eq(h.hp, 95.0, 0.001, "5% of max HP per tile not travelled")
	assert_gte(h.cd, 0.5)
	data.constants["KNOCKBACK_WALL_CHANCE"] = 0.0
	m.cd = 0.0
	sim._knock_back_party(1)
	assert_almost_eq(m.cd, m.move_cd, 0.001, "monsters need a step to close in again")
	data.constants["KNOCKBACK_WALL_CHANCE"] = chance

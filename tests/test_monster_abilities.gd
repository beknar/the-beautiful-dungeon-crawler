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
	for act in ["II", "III", "IV", "V", "VI"]:   # Acts II-VI (Q-45, proposed): every tier 1-4 has types
		for t in range(1, 5):
			assert_false(data.act_types(act, t).is_empty(), "act %s tier %d has types" % [act, t])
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


func test_every_floor_uses_its_acts_types() -> void:
	var sim := CampaignSim.new(data, 3, "careful")
	for f in [1, 3, 5, 6, 12, 18, 24, 30]:
		for m in sim._make_monsters(f, "elite", 5):
			assert_ne(m.type_id, "", "floor %d monsters have a type" % f)
			assert_eq(int(data.monster_types[m.type_id]["tier"]), m.tier)
			assert_eq(String(data.monster_types[m.type_id]["act"]), data.act_of(f))


func test_poison_and_weaken_on_hit() -> void:   # Q-45, Acts II-VI
	var h := _hero()
	var m := _typed("rat")
	var sim := _sim_with([h], [m])
	sim._apply_on_hit(m, h, [{"status": "poisoned", "chance": 1.0, "share": 0.1, "duration_s": 4.0},
		{"status": "weakened", "chance": 1.0, "amount": 0.2, "duration_s": 5.0}])
	assert_almost_eq(h.poison_dps, 0.1 * m.dmg, 0.001)
	assert_eq(h.poison_left, 4.0)
	assert_eq(h.weak_left, 5.0)
	var target := _typed("rat")
	var sim2 := _sim_with([h], [target])
	sim2.out_mult = 1.0 - h.weak_amt
	sim2._damage_monster(target, 10.0)
	assert_almost_eq(target.hp, 92.0, 0.001, "a Weakened member deals 20% less")


func test_weakened_applies_only_while_the_member_acts() -> void:
	var h := _hero()
	h.weak_left = 5.0
	h.weak_amt = 0.5
	var m := _typed("rat")
	m.ac = -100
	var sim := _sim_with([h], [m])
	sim._act(h)
	assert_eq(sim.out_mult, 1.0, "reset after the action")


func test_shooters_reach_the_back_row_from_the_front() -> void:   # Q-45 "ranged"
	var front := _hero("front")
	var back := _hero("back")
	var shooter := _typed("rat")
	shooter.ab = {"ranged": {"mult": 0.5}}
	shooter.atk = 100
	var sim := _sim_with([front, back], [shooter])
	var hit_back := false
	for i in 40:
		shooter.cd = 0.0
		sim._monsters_act()
		if back.hp < 100.0:
			hit_back = true
			break
	assert_true(hit_back, "a shooter ahead can hit the back row")


func test_medic_heals_the_most_hurt_ally() -> void:   # Q-45 "medic"
	var medic := _typed("medic_zombie")
	var a := _typed("rat")
	var b := _typed("rat")
	a.hp = 50.0
	b.hp = 20.0
	var sim := _sim_with([_hero()], [medic, a, b])
	medic.heal_cd = 0.0
	medic.cd = 0.0
	assert_true(sim._medic_heal(medic))
	assert_almost_eq(b.hp, 50.0, 0.001, "30% of max HP to the most hurt")
	assert_eq(a.hp, 50.0)
	assert_false(sim._medic_heal(medic), "then it waits")


func test_immune_to_stun() -> void:   # Q-45 "immune"
	var sim := _sim_with([_hero()])
	var tank := _typed("tank")
	sim._stun(tank, 3.0)
	assert_lte(tank.stun, 0.0)
	var rat := _typed("rat")
	sim._stun(rat, 3.0)
	assert_eq(rat.stun, 3.0)


func test_elite_fights_get_more_hp_from_floor_nine() -> void:   # Q-91 ELITE_HP_SCALE
	var sim := CampaignSim.new(data, 3, "careful")
	assert_eq(float(data.row(8)["elite_hp_scale"]), 1.0)
	var row := data.row(13)
	var scale := float(row["elite_hp_scale"])
	assert_gt(scale, 1.0)
	for m in sim._make_monsters(13, "elite", 5):
		assert_almost_eq(m.max_hp, float(row["t3_hp"]) * float(data.tier(m.tier)["hp"]) * scale, 0.01)
		assert_eq(m.hp, m.max_hp)
	for m in sim._make_monsters(13, "regular", 5):
		assert_almost_eq(m.max_hp, float(row["t3_hp"]) * float(data.tier(m.tier)["hp"]), 0.01, "regular fights don't")


func test_ai_sets_the_attack_direction() -> void:
	var sim := CampaignSim.new(data, 3, "careful")
	var counts := [0, 0, 0, 0]
	assert_eq(sim._attack_dir(_typed("monster_underwater_01"), counts), 0, "a guard holds the front")
	for i in 20:
		assert_ne(sim._attack_dir(_typed("creepy"), counts), 0, "an ambusher comes from a side or the rear")
		var dog := sim._attack_dir(_typed("ripper_dog"), counts)
		assert_true(dog == 1 or dog == 3, "a pounce lands on a side")
	assert_eq(sim._attack_dir(_typed("rat"), [1, 1, 0, 1]), 2, "a swarm fills the open side")


func test_hunters_mostly_come_from_the_front() -> void:   # Q-92 option (c)
	var sim := CampaignSim.new(data, 5, "careful")
	var counts := [0, 0, 0, 0]
	var front := 0
	for i in 400:
		if sim._attack_dir(_typed("parasite_slider"), counts) == 0:
			front += 1
	var share := float(data.c("SIM_AI_DIRECTIONS")["hunter"]["front"])
	assert_between(front, int(400 * share) - 40, int(400 * share) + 40)


func test_ambusher_comes_round_to_the_front_after_its_first_attack() -> void:   # Q-92 option (c)
	var creepy := _typed("creepy", 2)
	creepy.cd = 0.0
	var sim := _sim_with([_hero("front"), _hero("back")], [creepy])
	sim.facing = 1
	assert_true(data.c("AMBUSHER_THEN_FRONT"))
	sim._monsters_act()
	assert_true(creepy.struck)
	assert_eq(sim._rel(creepy), 0, "it now attacks from ahead, where only the front row is in reach")
	sim.facing = 2
	creepy.cd = 0.0
	sim._monsters_act()
	assert_eq(creepy.dir, 1, "it moves only once")


func test_other_monsters_stay_where_they_are() -> void:
	var slider := _typed("parasite_slider", 2)
	slider.cd = 0.0
	var sim := _sim_with([_hero("front"), _hero("back")], [slider])
	sim._monsters_act()
	assert_true(slider.struck)
	assert_eq(slider.dir, 2, "a hunter keeps its side")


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


func test_regenerate_removes_one_bleed_stack_when_applied() -> void:   # GDD §8.4: any heal
	var h := _hero("front", 50.0)
	var m := _typed("rat")
	var sim := _sim_with([h], [m])
	sim._add_bleed(h, m, 2, 4.0)
	sim._strip_bleed(h)
	assert_eq(h.bleeds.size(), 1)


func test_slowed_doubles_cooldowns_only_while_it_lasts() -> void:   # GDD §8.4
	var h := _hero()
	var sim := _sim_with([h])
	assert_almost_eq(sim._action_cd(h, 2.0), 2.0, 0.001, "the cooldown itself isn't changed")
	h.cd = 2.0
	h.slowed = 0.95   # just under 1 s, so float rounding can't add an 11th slowed tick
	for i in 10:   # 1 s slowed: the cooldown runs at half speed
		sim._tick_timers()
	assert_almost_eq(h.cd, 1.5, 0.001)
	for i in 10:   # 1 s more, no longer slowed
		sim._tick_timers()
	assert_almost_eq(h.cd, 0.5, 0.001)


func test_a_fallen_member_loses_their_statuses() -> void:
	var h := _hero("front", 5.0)
	var m := _typed("rat")
	var sim := _sim_with([h], [m])
	sim._add_bleed(h, m, 2, 4.0)
	h.poison_left = 4.0
	h.poison_dps = 1.0
	h.slowed = 2.0
	sim._apply_damage(h, 10.0)
	assert_true(h.down)
	assert_true(h.bleeds.is_empty())
	assert_eq(h.poison_left, 0.0)
	assert_eq(h.slowed, 0.0)


func test_reflected_blows_do_no_harm_to_the_monster() -> void:
	var h := _hero()
	var spiny := _typed("monster_underwater_01")
	spiny.ab["reflect_melee"] = 1.0
	var sim := _sim_with([h], [spiny])
	assert_false(sim._melee_blow(h, spiny, 10.0))
	assert_eq(spiny.hp, 100.0)
	assert_almost_eq(h.hp, 90.0, 0.001, "the attacker takes it")
	spiny.ab["reflect_melee"] = 0.0
	assert_true(sim._melee_blow(h, spiny, 10.0))
	assert_lt(spiny.hp, 100.0)


func test_monster_types_get_their_own_abilities() -> void:
	var a := CombatSim.make_typed(data, data.row(1), "monster_underwater_01")
	var b := CombatSim.make_typed(data, data.row(1), "monster_underwater_01")
	a.ab["reflect_melee"] = 0.0
	assert_gt(float(b.ab["reflect_melee"]), 0.0)
	assert_gt(float(data.monster_types["monster_underwater_01"]["abilities"]["reflect_melee"]), 0.0)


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


func test_ki_strikes_are_melee() -> void:   # Q-93
	var h := _hero()
	var crab := _typed("monster_underwater_05")   # Hard Shell: -25% melee
	crab.ab.erase("reflect_melee")
	var sim := _sim_with([h], [crab])
	var k := sim._k()
	sim._spell(h, 10.0, 1, false, true)
	assert_almost_eq(crab.hp, 100.0 - 7.5 * k, 0.001, "a Ki strike is cut by Hard Shell")
	var before := crab.hp
	sim._spell(h, 10.0, 1, false)
	assert_almost_eq(crab.hp, before - 10.0 * k, 0.001, "a spell is not")
	var spiny := _typed("monster_underwater_01")
	spiny.ab["reflect_melee"] = 1.0
	var sim2 := _sim_with([h], [spiny])
	assert_null(sim2._spell(h, 10.0, 1, false, true), "Reflecting turns a Ki strike back")
	assert_eq(spiny.hp, 100.0)
	assert_lt(h.hp, 100.0, "the Martial Artist takes it")


func test_ki_burst_hits_can_each_be_reflected() -> void:   # Q-93 (review fix)
	var h := _hero()
	var crab := _typed("rat")
	crab.hp = 5.0   # the weakest, so it's the primary
	var spiny := _typed("monster_underwater_01")
	spiny.ab["reflect_melee"] = 1.0
	var sim := _sim_with([h], [crab, spiny])
	sim._spell(h, 10.0, 2, false, true)
	assert_eq(spiny.hp, 100.0, "the burst hit on it is turned back")
	assert_lt(h.hp, 100.0)


func test_an_ambushers_opening_hit_keeps_its_direction() -> void:   # CMB-15 (review fix)
	# The same hit from behind, from an ambusher (which then comes round to the front) and from a plain
	# monster, with the same random numbers: both take the back row's 75% cut, so the damage matches.
	var taken: Array[float] = []
	for id in ["creepy", "pangolin"]:   # both tier 3; creepy is an ambusher
		var back := _hero("back")
		var m := _typed(id, 2)
		m.ab = {}   # no ambush crit, curl or on-hit rolls: only the hit itself
		m.ai = "ambusher" if id == "creepy" else "brute"
		m.atk = 100
		m.cd = 0.0
		var sim := _sim_with([_hero("front"), back], [m])
		sim._monsters_act()
		taken.append(100.0 - back.hp)
		if id == "creepy":
			assert_eq(m.dir, sim.facing, "the ambusher comes round to the front after its opening hit")
	assert_gt(taken[0], 0.0)
	assert_almost_eq(taken[0], taken[1], 0.001, "the opening hit keeps its rear direction (75% to the back row)")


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
	var focus: float = data.constants["HUNTER_FOCUS_CHANCE"]
	data.constants["HUNTER_FOCUS_CHANCE"] = 1.0
	assert_eq(sim._pick_target(1, slider), weak)
	assert_eq(sim._pick_target(0, slider), strong, "from ahead it can only reach the front row")
	data.constants["HUNTER_FOCUS_CHANCE"] = 0.5
	var weak_hits := 0
	for i in 400:
		if sim._pick_target(1, slider) == weak:
			weak_hits += 1
	# Half the time the weakest, the other half either member: about 75% on the weaker one.
	assert_between(weak_hits, 260, 340, "focuses only part of the time (Q-92 option b)")
	data.constants["HUNTER_FOCUS_CHANCE"] = focus


## Damage a member of `row` takes from one 40-point hit coming from `rel`, with the same random roll.
func _hit_from(row: String, rel: int) -> float:
	var h := _hero(row)
	var sim := _sim_with([h])
	sim._hit_hero(h, 40.0, false, false, rel)
	return 100.0 - h.hp


func test_back_row_takes_less_from_a_side_or_the_rear() -> void:   # Q-92 test
	var cut := float(data.c("BACK_ROW_FLANK_TAKEN"))
	var full := _hit_from("back", 0)
	assert_gt(full, 0.0)
	assert_almost_eq(_hit_from("back", 1), full * cut, 0.001, "from a side")
	assert_almost_eq(_hit_from("back", 2), full * cut, 0.001, "from the rear")
	assert_almost_eq(_hit_from("back", 3), full * cut, 0.001, "from the other side")
	assert_almost_eq(_hit_from("back", -1), full, 0.001, "a hit with no direction (a boss's area attack)")
	assert_almost_eq(_hit_from("front", 1), full, 0.001, "the front row takes it all")


func test_fewer_hunters_and_ambushers_on_floors_three_to_five() -> void:   # Q-92 test
	var w := float(data.c("FLANKER_TYPE_WEIGHT"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var flankers := 0
	for i in 2000:
		var m := CombatSim.make_for_floor(data, data.row(4), 4, 3, rng)
		if m.ai in ["hunter", "ambusher"]:
			flankers += 1
	# Tier 3 has two flanker types and two others.
	var expected := 2000.0 * 2.0 * w / (2.0 * w + 2.0)
	assert_between(flankers, int(expected) - 80, int(expected) + 80)
	for i in 50:
		assert_eq(CombatSim.make_for_floor(data, data.row(4), 4, 2, rng).type_id, "monster_underwater_04",
			"a tier with only a hunter keeps it")


func test_floors_one_and_two_draw_types_as_before() -> void:   # Q-92 test: only floors 3-5 are weighted
	var a := RandomNumberGenerator.new()
	a.seed = 5
	var b := RandomNumberGenerator.new()
	b.seed = 5
	var ids := data.act_types("I", 1)
	for i in 50:
		assert_eq(CombatSim.make_for_floor(data, data.row(2), 2, 1, a).type_id, ids[b.randi() % ids.size()])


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


func test_knockback_into_a_wall_or_open_floor() -> void:
	var h := _hero()
	var m := _typed("monster_underwater_03")
	var spiny := _typed("monster_underwater_01", 1)
	var sim := _sim_with([h], [m, spiny])
	var chance: float = data.constants["KNOCKBACK_WALL_CHANCE"]
	data.constants["KNOCKBACK_WALL_CHANCE"] = 1.0
	sim._knock_back_party(1, m)
	assert_almost_eq(h.hp, 95.0, 0.001, "5% of max HP per tile not travelled")
	assert_gte(h.cd, 0.5)
	data.constants["KNOCKBACK_WALL_CHANCE"] = 0.0
	m.cd = 0.0
	spiny.timed_cd = 0.0
	spiny.timed_windup = 0.2
	sim._knock_back_party(1, m)
	assert_almost_eq(m.cd, m.move_cd, 0.001, "monsters need a step to close in again")
	assert_almost_eq(spiny.timed_cd, spiny.move_cd, 0.001, "timed attacks wait too")
	assert_almost_eq(spiny.timed_windup, spiny.move_cd, 0.001)
	data.constants["KNOCKBACK_WALL_CHANCE"] = chance


func test_knockback_into_a_monster_behind_is_a_collision() -> void:   # GDD §8.4
	var h := _hero()
	var m := _typed("monster_underwater_03", 0)
	var rat := _typed("rat", 2)
	var sim := _sim_with([h], [m, rat])
	var chance: float = data.constants["KNOCKBACK_WALL_CHANCE"]
	data.constants["KNOCKBACK_WALL_CHANCE"] = 0.0
	rat.cd = 0.0
	sim._knock_back_party(1, m)
	assert_almost_eq(h.hp, 95.0, 0.001, "the Rat behind stops the party")
	assert_eq(rat.cd, 0.0, "and gets no free delay")
	data.constants["KNOCKBACK_WALL_CHANCE"] = chance

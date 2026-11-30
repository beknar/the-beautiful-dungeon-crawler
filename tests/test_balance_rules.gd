extends GutTest
## Unit tests for the balance data and the simulation's core rules (NFR-TST-01).


var data: BalanceData


func before_all() -> void:
	data = BalanceData.load_from()


func _sim_with(heroes: Array) -> CombatSim:
	var sim := CombatSim.new()
	var ctx := CombatSim.Context.new()
	ctx.data = data
	ctx.row = data.row(10)
	ctx.floor_num = 10
	ctx.level = 10
	ctx.rng = RandomNumberGenerator.new()
	ctx.rng.seed = 7
	sim.ctx = ctx
	sim.heroes = heroes
	return sim


func _hero(cls: String, row: String) -> CombatSim.Hero:
	var h := CombatSim.Hero.new()
	h.cls = cls
	h.row = row
	h.max_hp = 100.0
	h.hp = 100.0
	return h


func test_balance_data_has_thirty_floors() -> void:
	assert_not_null(data)
	assert_eq(data.floors.size(), 30)


func test_attribute_modifier() -> void:   # floor((score - 10) / 2), Q-25
	assert_eq(BalanceData.mod(16), 3)
	assert_eq(BalanceData.mod(9), -1)
	assert_eq(BalanceData.mod(30), 10)
	assert_eq(BalanceData.mod(1), -5)


func test_recruit_floors_are_one_to_four() -> void:   # Q-27
	var floors: Array[int] = []
	for f in data.c("RECRUIT_FLOORS"):
		floors.append(int(f))
	assert_eq(floors, [1, 2, 3, 4])


func test_monster_ac_gives_65_percent_on_level() -> void:   # balance.md §2
	for f in [1, 10, 20, 30]:
		var row := data.row(f)
		var need := int(row["t3_ac"]) - int(row["attack_bonus"]) + 1   # d20 roll needed
		assert_eq(need, 8, "floor %d: a roll of 8+ (65%%) should hit a tier-3" % f)


func test_front_attack_hits_front_row() -> void:   # CMB-15
	var soldier := _hero("Soldier", "front")
	var occultist := _hero("Occultist", "back")
	var sim := _sim_with([soldier, occultist])
	for i in range(20):
		assert_eq(sim._pick_target(0), soldier)


func test_rear_attack_hits_back_row() -> void:   # CMB-15
	var soldier := _hero("Soldier", "front")
	var occultist := _hero("Occultist", "back")
	var sim := _sim_with([soldier, occultist])
	for i in range(20):
		assert_eq(sim._pick_target(2), occultist)


func test_side_attack_can_hit_either_row() -> void:   # CMB-15
	var soldier := _hero("Soldier", "front")
	var occultist := _hero("Occultist", "back")
	var sim := _sim_with([soldier, occultist])
	var seen := {}
	for i in range(60):
		seen[sim._pick_target(1)] = true
	assert_true(seen.has(soldier) and seen.has(occultist))


func test_empty_row_passes_hit_to_other_row() -> void:   # CMB-15
	var soldier := _hero("Soldier", "front")
	var occultist := _hero("Occultist", "back")
	soldier.down = true
	var sim := _sim_with([soldier, occultist])
	assert_eq(sim._pick_target(0), occultist)


func test_offhand_hit_has_no_stat_modifier() -> void:   # CMB-16, Q-80
	var assassin := _hero("Assassin", "front")
	assassin.die = 1   # the roll is always 1
	assassin.key_mod = 5
	var sim := _sim_with([assassin])
	var lvl := 1.0 + float(data.c("DAMAGE_PER_LEVEL")) * 9
	var rarity := float(data.row(10)["rarity"])
	assert_almost_eq(sim._weapon_hit(assassin, 1.0, true), (1.0 + 5.0 + rarity) * lvl, 0.001)
	assert_almost_eq(sim._weapon_hit(assassin, 1.0, false), (1.0 + rarity) * lvl, 0.001)


func test_wounded_halves_healing() -> void:   # Q-81
	var soldier := _hero("Soldier", "front")
	soldier.hp = 20.0
	soldier.wounded = 3.0
	var sim := _sim_with([soldier])
	sim._heal(soldier, 40.0)
	assert_almost_eq(soldier.hp, 40.0, 0.001)


func test_campaign_is_deterministic() -> void:   # NFR-DET-01
	var a := CampaignSim.new(data, 42, true)
	var b := CampaignSim.new(data, 42, true)
	a.satiety = float(data.c("SATIETY_START"))
	b.satiety = a.satiety
	a.party = [a.make_hero("Soldier", 1)]
	b.party = [b.make_hero("Soldier", 1)]
	var sa: Dictionary = a._play_floor(1)
	var sb: Dictionary = b._play_floor(1)
	assert_eq(sa["time_s"], sb["time_s"])
	assert_eq(sa["food_found"], sb["food_found"])

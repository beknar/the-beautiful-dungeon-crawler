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


func _monster(hp: float, max_hp: float) -> CombatSim.Monster:
	var m := CombatSim.Monster.new()
	m.tier = 3
	m.max_hp = max_hp
	m.hp = hp
	m.dir = 0
	return m


func test_execution_kills_even_when_starving() -> void:   # Assassin ultimate; Starving -15% damage
	var assassin := _hero("Assassin", "front")
	assassin.ult_cd = 0.0
	var sim := _sim_with([assassin])
	sim.ctx.kind = "elite"
	sim.ctx.dmg_mult = 0.85
	var target := _monster(100.0, 500.0)   # 20%, under the 25% threshold
	sim.monsters = [target]
	sim._act_assassin(assassin)
	assert_false(target.alive())


func test_boss_area_attack_is_its_budget_share_for_any_party_size() -> void:   # CMB-17, Q-88
	var a := _hero("Soldier", "front")
	var b := _hero("Doctor", "back")
	a.armor = 0.0
	b.armor = 0.0
	a.max_hp = 1000.0
	a.hp = 1000.0
	b.max_hp = 1000.0
	b.hp = 1000.0
	var sim := _sim_with([a, b])
	var boss := _monster(5000.0, 5000.0)
	boss.boss = true
	boss.dps = 50.0
	boss.party_n = 2
	boss.aoe_cd = 0.05
	boss.cd = 100.0   # no basic attack this tick
	boss.slam_cd = 100.0
	boss.summon_cd = 100.0
	sim.monsters = [boss]
	sim._monsters_act()
	# The area share of 50 dps over one area cycle, split over 2 heroes, +-25% random spread.
	var expected := float(data.c("BOSS_DAMAGE_SPLIT")["area"]) * 50.0 * float(data.c("BOSS_AREA_EVERY_S"))
	assert_between(sim.gross, expected * 0.75, expected * 1.25)


func _slam_damage(policy: String, stun_during_windup: float = 0.0) -> float:
	return float(_slam_run(policy, stun_during_windup)["gross"])


## One Crushing Blow against a lone Soldier: damage taken, and whether the Soldier ever Defended.
func _slam_run(policy: String, stun_during_windup: float = 0.0) -> Dictionary:
	var a := _hero("Soldier", "front")
	a.armor = 0.0
	a.max_hp = 10000.0
	a.hp = 10000.0
	var sim := _sim_with([a])
	sim.ctx.pol = data.c("SIM_POLICIES")[policy]
	var boss := _monster(5000.0, 5000.0)
	boss.boss = true
	boss.dps = 50.0
	boss.party_n = 1
	boss.aoe_cd = 1000.0
	boss.cd = 1000.0
	boss.summon_cd = 1000.0
	boss.slam_cd = 0.05
	sim.monsters = [boss]
	var defended := false
	for i in range(int(float(data.c("BOSS_SLAM")["windup_s"]) / CombatSim.TICK) + 3):
		sim._tick_timers()
		sim._monsters_act()
		defended = defended or a.defending > 0.0
		if i == 1:
			boss.stun = stun_during_windup   # e.g. a Shield Bash lands during the wind-up
	return {"gross": sim.gross, "defended": defended}


## Runs `check` with BOSS_SLAM's defend_cut set to `cut`, then restores the data.
func _with_defend_cut(cut: float, check: Callable) -> void:
	var saved: Dictionary = data.c("BOSS_SLAM")
	var slam := saved.duplicate()
	slam["defend_cut"] = cut
	data.constants["BOSS_SLAM"] = slam
	check.call()
	data.constants["BOSS_SLAM"] = saved


func test_defending_cuts_crushing_blow() -> void:   # CMB-17, Q-88 (the rule, whatever the tuned cut)
	_with_defend_cut(0.75, func():
		var careful := _slam_damage("careful")     # Defends during the wind-up
		var careless := _slam_damage("careless")   # doesn't
		assert_gt(careless, 0.0)
		# Same random spread band: careful takes 25% of what careless takes, give or take 25%.
		assert_between(careful / careless, 0.25 * 0.6, 0.25 * 1.67))


func test_crushing_blow_lands_on_time_and_defend_holds_when_boss_is_stunned() -> void:   # CMB-17
	_with_defend_cut(0.75, func():
		var careful := _slam_damage("careful", 2.0)
		var careless := _slam_damage("careless", 2.0)
		assert_gt(careless, 0.0, "the blow still lands")
		assert_between(careful / careless, 0.25 * 0.6, 0.25 * 1.67))


func test_no_defending_when_it_does_not_help() -> void:   # Q-90: with defend_cut 0 nobody wastes actions
	_with_defend_cut(0.75, func():
		assert_true(bool(_slam_run("careful")["defended"]), "careful Defends when it helps"))
	_with_defend_cut(0.0, func():
		assert_false(bool(_slam_run("careful")["defended"]), "careful doesn't Defend when it can't help"))


func test_cure_is_capped_late() -> void:   # Q-90 late healing cap
	var doctor := _hero("Doctor", "back")
	doctor.pool_max = 100.0
	doctor.res = 100.0
	var soldier := _hero("Soldier", "front")
	soldier.hp = 50.0   # below Cure's 60% threshold, above Triage Instinct's 25%
	var sim := _sim_with([doctor, soldier])
	sim.ctx.level = 30
	sim.ctx.row = data.row(30)
	sim._act_doctor(doctor)
	# Uncapped, Cure would heal 15% + 1% x 30 = 45%; the cap holds it to HEAL_CAPS.cure.
	assert_almost_eq(soldier.hp, 50.0 + float(data.c("HEAL_CAPS")["cure"]) * 100.0, 0.001)


func test_cure_amount() -> void:   # one Cure formula, in and out of combat
	var h := _hero("Soldier", "front")
	h.hp = 50.0
	assert_almost_eq(CombatSim.cure_amount(data, 5, h, 3), 0.20 * 100.0 + 3.0, 0.001, "15% + 1% x 5, plus WIS")
	h.hp = 20.0
	assert_almost_eq(CombatSim.cure_amount(data, 5, h, 3), (0.20 * 100.0 + 3.0) * 1.25, 0.001, "Triage Instinct")
	var cap := float(data.c("HEAL_CAPS")["cure"])
	h.hp = 50.0
	assert_almost_eq(CombatSim.cure_amount(data, 30, h, 0), cap * 100.0, 0.001, "capped late")


## A campaign of `policy` with a Doctor (full Faith 100) and a Soldier at `soldier_hp` of 100.
func _between_fights(policy: String, soldier_hp: float, doctor_up: bool = true) -> CampaignSim:
	var camp := CampaignSim.new(data, 1, policy)
	var doctor := _hero("Doctor", "back")
	doctor.pool_max = 100.0
	doctor.res = 100.0
	doctor.key_mod = 3
	doctor.down = not doctor_up
	var soldier := _hero("Soldier", "front")
	soldier.hp = soldier_hp
	camp.party = [doctor, soldier]
	camp._heal_between_fights(5)
	return camp


func test_careful_play_heals_between_fights() -> void:   # SIM_POLICIES heal_out, Q-92
	var how: Dictionary = data.c("SIM_POLICIES")["careful"]["heal_out"]
	var camp := _between_fights("careful", 10.0)
	var doctor: CombatSim.Hero = camp.party[0]
	var soldier: CombatSim.Hero = camp.party[1]
	assert_gte(soldier.hp, float(how["below"]) * 100.0, "Cured up to the threshold")
	var casts := roundi((100.0 - doctor.res) / CombatSim.CURE_FAITH)
	assert_gt(casts, 0)
	assert_almost_eq(doctor.res, 100.0 - casts * CombatSim.CURE_FAITH, 0.001, "10 Faith per Cure")
	# From 1% HP she would need more Faith than she may spend: she stops at her reserve.
	camp = _between_fights("careful", 1.0)
	doctor = camp.party[0]
	soldier = camp.party[1]
	if soldier.hp < float(how["below"]) * 100.0:
		assert_lt(doctor.res - CombatSim.CURE_FAITH, float(how["keep"]) * 100.0, "stops at the reserve")
	assert_gte(doctor.res, float(how["keep"]) * 100.0, "never dips into the reserve")


func test_only_careful_play_heals_between_fights() -> void:   # Q-92
	for policy in ["typical", "careless"]:
		var camp := _between_fights(policy, 10.0)
		assert_eq(camp.party[1].hp, 10.0, policy)
		assert_eq(camp.party[0].res, 100.0, policy)
	var camp := _between_fights("careful", 10.0, false)
	assert_eq(camp.party[1].hp, 10.0, "a downed Doctor can't cast")


func test_careless_doctor_heals_only_near_falling() -> void:   # Q-86: heal_scale scales her thresholds
	var s := float(data.c("SIM_POLICIES")["careless"]["heal_scale"])
	assert_gt(s, 0.0)
	for case in [[0.6 * s - 0.05, true], [0.6 * s + 0.1, false]]:
		var doctor := _hero("Doctor", "back")
		doctor.pool_max = 100.0
		doctor.res = 100.0
		var soldier := _hero("Soldier", "front")
		soldier.hp = float(case[0]) * 100.0
		var sim := _sim_with([doctor, soldier])
		sim.ctx.pol = data.c("SIM_POLICIES")["careless"]
		sim._act_doctor(doctor)
		assert_eq(soldier.hp > float(case[0]) * 100.0, case[1], "Cure at %d%% HP" % roundi(float(case[0]) * 100.0))


func test_typical_play_gets_more_careful_late() -> void:   # Q-90
	var typical := CampaignSim.new(data, 1, "typical")
	var from := int(data.c("SIM_POLICIES")["typical"]["late"]["from_floor"])
	assert_eq(typical.policy_for_floor(from - 1)["ults"], "ready")
	assert_eq(typical.policy_for_floor(from)["ults"], "save")
	assert_true(bool(typical.policy_for_floor(from)["reserves"]))
	assert_false(bool(typical.policy_for_floor(from - 1)["reserves"]))
	var careful := CampaignSim.new(data, 1, "careful")
	assert_eq(careful.policy_for_floor(30)["ults"], "save")


func test_play_styles_drink_potions_at_their_thresholds() -> void:   # SIM_POLICIES
	for case in [["careful", 0.25, true], ["typical", 0.25, false], ["typical", 0.10, true],
			["careless", 0.05, true], ["careless", 0.15, false]]:   # careless: emergencies only (Q-86)
		var h := _hero("Soldier", "front")
		h.hp = float(case[1]) * h.max_hp
		var sim := _sim_with([h])
		sim.ctx.pol = data.c("SIM_POLICIES")[case[0]]
		sim.ctx.heal_potions = 1
		assert_eq(sim._drink_if_needed(h), case[2], "%s at %d%% HP" % [case[0], int(float(case[1]) * 100)])


func test_careful_play_saves_mana_potions_for_bosses_late() -> void:   # Q-91 potion_res_non_boss
	var careful := CampaignSim.new(data, 1, "careful")
	for case in [[15, "regular", 0.10, false], [15, "regular", 0.03, true], [15, "wanderer", 0.10, false],
			[15, "elite", 0.10, false], [15, "elite", 0.03, true], [15, "boss", 0.10, true], [15, "boss", 0.20, false],
			[14, "regular", 0.10, true], [14, "elite", 0.10, true]]:   # before floor 15 it drinks as before
		var h := _hero("Occultist", "back")
		h.pool_max = 100.0
		h.res = float(case[2]) * h.pool_max
		var sim := _sim_with([h])
		sim.ctx.pol = careful.policy_for_floor(int(case[0]))
		sim.ctx.kind = case[1]
		sim.ctx.res_potions = 1
		assert_eq(sim._drink_if_needed(h), case[3], "floor %d %s fight at %d%% Mana" % [case[0], case[1], int(float(case[2]) * 100)])


func test_campaign_is_deterministic() -> void:   # NFR-DET-01
	var a := CampaignSim.new(data, 42, "careful")
	var b := CampaignSim.new(data, 42, "careful")
	a.satiety = float(data.c("SATIETY_START"))
	b.satiety = a.satiety
	a.party = [a.make_hero("Soldier", 1)]
	b.party = [b.make_hero("Soldier", 1)]
	var sa: Dictionary = a._play_floor(1)
	var sb: Dictionary = b._play_floor(1)
	assert_eq(sa["time_s"], sb["time_s"])
	assert_eq(sa["food_found"], sb["food_found"])

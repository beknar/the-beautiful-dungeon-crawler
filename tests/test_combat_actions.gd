extends GutTest
## The combat actions in the live game (CMB-05, CTL-04, UI-14; GDD §8.2, data/actions.json).

var dungeon: DungeonData
var balance: BalanceData

const ARENA := [
	"#########",
	"#.......#",
	"#.......#",
	"#.......#",
	"#...@...#",
	"#.......#",
	"#.......#",
	"#.......#",
	"#########",
]   # party at (4, 4) facing north: the tile ahead is (4, 3)

const SOLDIER := 0
const MARTIAL_ARTIST := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _world() -> WorldSim:
	return WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance, 99)


## A monster that can't die, move or attack, so an action's effect is easy to see.
func _dummy(w: WorldSim, p: Vector2i) -> FloorMonster:
	var m := w.add_monster("gut_crawler", p)
	m.stats.max_hp = 1e9
	m.stats.hp = 1e9
	m.stats.ac = -100   # every attack hits
	m.stats.atk = -100  # it never hits back
	m.move_cd_s = 1e9
	return m


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


func test_eight_actions_in_order() -> void:   # CMB-05
	var acts := _world().combat.get_actions()
	assert_eq(acts.order(), ["attack", "cast", "use_item", "defend", "swap_row", "flee", "special", "ultimate"])


func test_blocked_reasons() -> void:
	var w := _world()
	var acts := w.combat.get_actions()
	assert_eq(acts.blocked_reason(SOLDIER, "attack"), "Nothing ahead")
	assert_eq(acts.blocked_reason(OCCULTIST, "attack"), "Needs the front row")
	assert_eq(acts.blocked_reason(SOLDIER, "cast"), "No spells")
	assert_eq(acts.blocked_reason(SOLDIER, "use_item"), "HP is full")   # potion and bread, nothing to restore
	assert_eq(acts.blocked_reason(SOLDIER, "ultimate"), "Unlocks at level 8")
	assert_eq(acts.blocked_reason(SOLDIER, "flee"), "Not in a fight")
	assert_eq(acts.blocked_reason(SOLDIER, "defend"), "")
	assert_eq(acts.blocked_reason(ASSASSIN, "special"), "Nothing at the sides")


func test_attack_hits_the_monster_ahead() -> void:
	var w := _world()
	var m := _dummy(w, Vector2i(4, 3))
	assert_true(w.act(SOLDIER, "attack"))
	assert_lt(m.stats.hp, 1e9)
	assert_true(w.combat.active, "attacking starts the fight (CMB-02)")
	assert_gt(w.combat.members[SOLDIER].cd, 0.0, "the action cooldown starts (TIM-04)")


func test_fire_costs_mana_and_splashes() -> void:
	var w := _world()
	var ahead := _dummy(w, Vector2i(4, 3))
	var beside := _dummy(w, Vector2i(5, 3))
	var occ: CombatSim.Hero = w.combat.members[OCCULTIST]
	var mana := occ.res
	assert_true(w.act(OCCULTIST, "cast"), "Fire works from the back row")
	assert_almost_eq(occ.res, mana - 8.0, 0.001)
	assert_lt(ahead.stats.hp, 1e9)
	assert_almost_eq(1e9 - beside.stats.hp, (1e9 - ahead.stats.hp) * 0.5, 0.01, "half damage beside the target")


func test_heals_need_someone_hurt() -> void:
	var w := _world()
	assert_eq(w.combat.get_actions().blocked_reason(DOCTOR, "cast"), "No one is hurt")
	assert_eq(w.combat.get_actions().blocked_reason(DOCTOR, "special"), "No one below 50%")


func test_cure_heals_the_most_hurt_member() -> void:
	var w := _world()
	var hurt: CombatSim.Hero = w.combat.members[ASSASSIN]
	hurt.hp = 2.0
	w.combat.members[SOLDIER].hp = w.combat.members[SOLDIER].max_hp * 0.5
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	var faith := doc.res
	assert_true(w.act(DOCTOR, "cast"))
	assert_gt(hurt.hp, 2.0)
	assert_almost_eq(doc.res, faith - 10.0, 0.001)
	assert_eq(w.combat.get_actions().blocked_reason(DOCTOR, "cast"), "Recharging", "Cure's own 6 s cooldown")
	assert_false(w.act(DOCTOR, "cast"), "an ability recharging isn't queued")


func test_shield_bash_stuns() -> void:
	var w := _world()
	var m := _dummy(w, Vector2i(4, 3))
	m.stats.atk = 100
	var soldier: CombatSim.Hero = w.combat.members[SOLDIER]
	assert_gt(soldier.shield, 0.0, "the test party's Soldier carries a shield")
	assert_true(w.act(SOLDIER, "special"))
	assert_gt(m.stun_left, 0.0)
	var hp := 0.0
	for h in w.combat.members:
		hp += h.hp
	_run(w, 2.0)
	var after := 0.0
	for h in w.combat.members:
		after += h.hp
	assert_eq(after, hp, "a stunned monster doesn't attack")


func test_shadowstep_hits_a_side_monster_without_turning() -> void:
	var w := _world()
	var side := _dummy(w, Vector2i(5, 4))   # to the right
	var facing := w.party.facing
	assert_true(w.act(ASSASSIN, "special"))
	assert_lt(side.stats.hp, 1e9)
	assert_eq(w.party.facing, facing)


func test_defend_blocks_with_the_shield() -> void:   # CMB-11
	var w := _world()
	var soldier: CombatSim.Hero = w.combat.members[SOLDIER]
	assert_true(w.act(SOLDIER, "defend"))
	assert_gt(soldier.defending, 0.0)
	assert_almost_eq(soldier.shield, 0.34, 0.001, "a 4% shield, +30% for the Soldier")


func test_swap_row_moves_the_member() -> void:
	var w := _world()
	var occ: CombatSim.Hero = w.combat.members[OCCULTIST]
	assert_eq(occ.row, "back")
	assert_true(w.act(OCCULTIST, "swap_row"))
	assert_eq(occ.row, "front")


func test_flee_is_five_percent_without_attributes() -> void:   # CMB-09
	assert_almost_eq(Rules.flee_chance(0, 0), 0.05, 0.0001)
	assert_almost_eq(Rules.flee_chance(3, 1), 0.15, 0.0001)
	assert_eq(Rules.flee_chance(-30, 0), 0.0, "clamped")
	var w := _world()
	_dummy(w, Vector2i(4, 3))
	w.act(SOLDIER, "attack")
	var got_away := false
	for i in 200:   # 5% a try: one success is near certain in 200 tries
		w.combat.members[ASSASSIN].cd = 0.0
		w.act(ASSASSIN, "flee")
		if not w.combat.active:
			got_away = true
			break
	assert_true(got_away)
	assert_gt(w.combat.flee_grace, 0.0, "monsters don't notice the party for a while")


## No automatic swings, so only the chosen action touches the monster.
func _hold_all(w: WorldSim) -> void:
	for i in w.combat.members.size():
		w.set_order(i, GridCombat.ORDER_HOLD)


func test_actions_chosen_while_paused_wait() -> void:   # TIM-02
	var w := _world()
	_hold_all(w)
	var m := _dummy(w, Vector2i(4, 3))
	w.set_paused(true)
	assert_true(w.act(SOLDIER, "attack"))
	assert_eq(m.stats.hp, 1e9, "nothing happens during the pause")
	assert_eq(w.combat.queued.get(SOLDIER, ""), "attack")
	w.set_paused(false)
	_run(w, 1.0)   # the fight's short reaction delay, then the attack
	assert_lt(m.stats.hp, 1e9, "it happens once the game resumes")


func test_an_action_waits_for_its_cooldown() -> void:
	var w := _world()
	_hold_all(w)
	var m := _dummy(w, Vector2i(4, 3))
	w.combat.members[OCCULTIST].cd = 1.0
	assert_true(w.act(OCCULTIST, "cast"), "queued")
	var hp := m.stats.hp
	_run(w, 0.5)
	assert_eq(m.stats.hp, hp, "still cooling down")
	_run(w, 1.0)
	assert_lt(m.stats.hp, hp, "then Fire goes off")


func test_ultimate_cooldowns_count_only_in_combat() -> void:   # CMB-18
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.ult_cd = 10.0
	_run(w, 1.0)
	assert_eq(h.ult_cd, 10.0, "not while exploring")
	_dummy(w, Vector2i(4, 3))
	w.act(SOLDIER, "attack")
	_run(w, 1.0)
	assert_lt(h.ult_cd, 10.0)


func test_shield_bash_reaches_the_tile_beyond() -> void:   # class-abilities.md (review fix)
	var w := _world()
	var near := _dummy(w, Vector2i(4, 3))
	var far := _dummy(w, Vector2i(4, 2))
	assert_true(w.act(SOLDIER, "special"))
	assert_gt(near.stun_left, 0.0)
	assert_gt(far.stun_left, 0.0, "the monster on the tile beyond is stunned too")


func test_stuns_wear_off_when_not_alerted() -> void:   # review fix
	var w := _world()
	var m := _dummy(w, Vector2i(4, 3))
	w.act(SOLDIER, "special")
	m.alerted = false
	w.combat.flee_grace = 100.0   # keep it from noticing the party again
	_run(w, 6.0)
	assert_eq(m.stun_left, 0.0)


func test_a_successful_flee_clears_queued_actions() -> void:   # review fix
	var w := _world()
	_dummy(w, Vector2i(4, 3))
	w.act(SOLDIER, "attack")
	w.combat.queued[SOLDIER] = "attack"
	var got_away := false
	for i in 300:
		w.combat.members[ASSASSIN].cd = 0.0
		w.act(ASSASSIN, "flee")
		if not w.combat.active:
			got_away = true
			break
	assert_true(got_away)
	assert_true(w.combat.queued.is_empty())
	_run(w, 1.0)
	assert_false(w.combat.active, "no queued attack restarts the fight")


func test_recharging_abilities_dont_stop_auto_attacks() -> void:   # GDD §8.2 (review fix)
	var w := _world()
	var m := _dummy(w, Vector2i(4, 3))
	w.act(MARTIAL_ARTIST, "special")   # Iron Skin: 20 s of its own cooldown
	assert_false(w.act(MARTIAL_ARTIST, "special"), "not queued while recharging")
	assert_false(w.combat.queued.has(MARTIAL_ARTIST))
	var hp := m.stats.hp
	_run(w, 3.0)
	assert_lt(m.stats.hp, hp, "the front row keeps swinging")


func test_triage_uses_the_shared_formula() -> void:   # one formula, one place (review fix)
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.hp = h.max_hp * 0.2
	var before := h.hp
	assert_true(w.act(DOCTOR, "special"))
	assert_almost_eq(h.hp - before, CombatSim.triage_share(balance, 1) * h.max_hp, 0.001)


func test_spell_damage_formula() -> void:   # one formula for the game and the simulation
	assert_almost_eq(Rules.spell_damage(25.0, 0.4), 10.0, 0.0001)

extends GutTest
## Status effects, the damage order, forced movement and monster abilities in the live game (STS-01..06,
## GDD §8.4, Q-45, Q-109).

const SOLDIER := 0   # data/party.json's test party
const MARTIAL := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4

var dungeon: DungeonData
var balance: BalanceData

const ROOM := [
	"#########",
	"#.......#",
	"#.......#",
	"#...@...#",
	"#.......#",
	"#.......#",
	"#########",
]


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _world(rows := ROOM) -> WorldSim:
	var w := WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance)
	for k in w.combat.members.size():
		w.set_order(k, GridCombat.ORDER_HOLD)
	return w


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		w.update(0.05)


## A monster ahead of the party (north), alerted, that won't move or attack unless told.
func _foe(w: WorldSim, id := "gut_crawler", p := Vector2i(4, 2)) -> FloorMonster:
	var m := w.add_monster(id, p)
	m.stats.hp = 1e6
	m.stats.max_hp = 1e6
	m.move_cd_s = 1e6
	m.move_left = 1e6
	w.combat.alert(m)
	m.attack_left = 1e6
	return m


# --- Status itself ---------------------------------------------------------------------------------

func test_reapplying_keeps_the_stronger() -> void:
	var fx := {}
	Status.apply(fx, "cursed", 4.0, 0.2)
	Status.apply(fx, "cursed", 2.0, 0.4)
	assert_eq(Status.amt(fx, "cursed"), 0.4)
	assert_eq(float(fx["cursed"]["left"]), 4.0)
	Status.apply(fx, "blessed", 3.0, 2.0)
	assert_false(fx.has("cursed"), "Blessed and Cursed cancel")


func test_bleeding_stacks() -> void:
	var fx := {}
	Status.add_bleed(fx, 2, 4.0, 1.0, 3)
	Status.add_bleed(fx, 1, 1.0, 1.0, 3)
	Status.add_bleed(fx, 1, 6.0, 2.0, 3)   # a fourth replaces the one closest to running out
	var stacks: Array = fx["bleeding"]["stacks"]
	assert_eq(stacks.size(), 3)
	assert_false(stacks.any(func(s): return float(s[0]) == 1.0))
	assert_almost_eq(Status.tick(fx, 0.5), 0.5 * (1.0 + 1.0 + 2.0), 0.001, "each stack bleeds")
	assert_almost_eq(Status.heal(fx, 10.0, true), 10.0, 0.001)
	assert_eq((fx["bleeding"]["stacks"] as Array).size(), 2, "a heal removes a stack")
	Status.heal(fx, 10.0, false)
	assert_eq((fx["bleeding"]["stacks"] as Array).size(), 2, "food's heal over time doesn't")


func test_damage_order_steps() -> void:   # STS-06
	var rng := RandomNumberGenerator.new()
	var fx := {}
	Status.apply(fx, "warded", 5.0, 2.0)
	assert_eq(Status.stop_hit(fx, "melee", rng), "warded")
	assert_eq(Status.stop_hit(fx, "melee", rng), "warded")
	assert_eq(Status.stop_hit(fx, "melee", rng), "", "two layers, two hits")
	Status.apply(fx, "invulnerable", 2.0)
	assert_eq(Status.stop_hit(fx, "melee", rng), "invulnerable")
	assert_eq(Status.absorb(fx, 50.0), 0.0)
	assert_false(Status.apply(fx, "poisoned", 4.0, 1.0), "no new negative statuses")
	Status.tick(fx, 2.5)
	assert_true(fx.has("invulnerable_lock"))
	assert_false(Status.apply(fx, "invulnerable", 2.0), "10 s before it can come back")
	Status.apply(fx, "barrier", 10.0, 30.0)
	assert_almost_eq(Status.absorb(fx, 20.0), 0.0, 0.001)
	assert_almost_eq(Status.absorb(fx, 20.0), 10.0, 0.001, "what the pool doesn't cover carries through")
	assert_false(fx.has("barrier"))
	Status.apply(fx, "reflecting", 5.0, 1.0)
	fx["reflecting"]["kind"] = "ranged"
	assert_eq(Status.stop_hit(fx, "melee", rng), "", "covers ranged only")
	assert_eq(Status.stop_hit(fx, "ranged", rng), "reflected")


func test_cleanse_leaves_wounded() -> void:
	var fx := {}
	for id in ["poisoned", "slowed", "cursed", "wounded"]:
		Status.apply(fx, id, 5.0, 0.5)
	Status.cleanse(fx)
	assert_eq(fx.keys(), ["wounded"])


# --- In combat -------------------------------------------------------------------------------------

func test_a_monsters_hit_bleeds() -> void:   # Q-45 on_hit, STS-01
	var w := _world()
	var m := _foe(w, "rat")
	m.stats.ab["on_hit"] = [{"status": "bleeding", "chance": 1.0, "stacks": 1, "duration_s": 4.0}]
	m.stats.atk = 100
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	w.combat._monster_attack(m, 0)
	assert_true(Status.has(h.fx, "bleeding"))
	var hp := h.hp
	_run(w, 1.0)
	assert_lt(h.hp, hp, "it bleeds over time")
	assert_true(PartyCard.tags(h, balance).has("Bleeding 1"), "STS-02: a tag on the card")


func test_poison_on_death() -> void:   # Q-45 on_death
	var w := _world()
	var m := _foe(w)
	m.stats.ab["on_death"] = {"pct_max_hp_per_turn": 0.05, "turns": 2}
	m.stats.hp = 0.0
	w.combat.check_death(m)
	assert_true(Status.has(w.combat.members[SOLDIER].fx, "poisoned"), "the row facing it")
	assert_false(Status.has(w.combat.members[DOCTOR].fx, "poisoned"))


func test_hero_statuses() -> void:   # GDD §8.4
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	_foe(w)
	h.cd = 2.0
	Status.apply(h.fx, "slowed", 10.0)
	_run(w, 1.0)
	assert_almost_eq(h.cd, 1.5, 0.06, "Slowed: half speed")
	Status.apply(h.fx, "stunned", 1.0)
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "defend"), "Stunned")
	Status.apply(h.fx, "grappled", 5.0)
	assert_false(w.move(PartyMover.Move.BACK), "Grappled: the party can't step")
	assert_true(w.move(PartyMover.Move.TURN_LEFT), "but can turn")


func test_a_hit_through_the_order() -> void:   # STS-06
	var w := _world()
	var m := _foe(w)
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	Status.apply(h.fx, "warded", 5.0, 1.0)
	var hp := h.hp
	assert_eq(w.combat.hit_member(h, 10.0, 1.0, 0, m, "melee"), -1.0)
	assert_eq(h.hp, hp, "the ward took it")
	Status.apply(h.fx, "reflecting", 5.0, 1.0)
	var mhp := m.stats.hp
	assert_eq(w.combat.hit_member(h, 10.0, 1.0, 0, m, "melee"), -1.0)
	assert_eq(m.stats.hp, mhp - 10.0, "turned back on the attacker")
	h.fx.clear()
	Status.apply(h.fx, "cursed", 5.0, 0.4)
	Status.apply(h.fx, "barrier", 5.0, 1e6)
	assert_eq(w.combat.hit_member(h, 10.0, 1.0, 0, m, "melee"), 0.0, "the barrier soaks it")
	assert_lt(Status.amt(h.fx, "barrier"), 1e6)


func test_a_blow_reflected_by_a_monster() -> void:   # Q-45 reflect_melee
	var w := _world()
	var m := _foe(w)
	m.stats.ab["reflect_melee"] = 1.0
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.atk = 100
	var hp := h.hp
	w.combat.hero_strike(h, m, 1.0)
	assert_eq(m.stats.hp, 1e6)
	assert_lt(h.hp, hp)


func test_curl_up_and_flee() -> void:   # Q-45
	var w := _world()
	var pang := _foe(w, "pangolin")
	pang.stats.hp = 1000.0
	pang.stats.max_hp = 1000.0
	w.combat.damage_monster(pang, 600.0)
	assert_gt(pang.stats.curl_left, 0.0, "curled up below half")
	var hp := pang.stats.hp
	w.combat.damage_monster(pang, 100.0)
	assert_almost_eq(hp - pang.stats.hp, 100.0 * float(pang.stats.ab["curl_up"]["taken"]), 0.01, "and takes less")
	var rat := _foe(w, "rat", Vector2i(3, 3))
	rat.stats.hp = 100.0
	rat.stats.max_hp = 100.0
	w.combat.damage_monster(rat, 80.0)
	assert_false(rat.alive(), "it ran away")
	assert_false(w.combat.deaths.has(rat), "no kill: no drops or XP")


func test_knock_back_into_a_wall() -> void:   # GDD §8.4 forced movement
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	var hp := h.hp
	w.combat.knock_back_party(3, 2)   # south: two tiles free, then the wall
	assert_eq(w.party.pos, Vector2i(4, 5))
	assert_almost_eq(hp - h.hp, float(balance.c("COLLISION_HP_PER_TILE")) * h.max_hp, 0.01, "one tile short")
	assert_true(Status.has(h.fx, "stunned"))


func test_a_timed_knockback() -> void:   # Q-45 timed
	var w := _world()
	var m := _foe(w)
	m.stats.atk = 100
	m.stats.ab["timed"] = {"name": "Headbutt", "every_s": 1.0, "windup_s": 0.0, "mult": 1.0, "target": "front", "knockback": 1}
	m.stats.timed_cd = 0.0
	w.combat._monster_act(m, 0.05)
	assert_eq(w.party.pos, Vector2i(4, 4), "pushed one tile away from it")


func test_hold_the_line_pushes() -> void:   # class-abilities.md, GDD §8.4
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	h.level = 8
	h.attrs = Progression.attrs_at(balance, "Soldier", 8)
	h.ult_train = 1e6
	w.rederive(SOLDIER)
	var m := _foe(w)
	h.cd = 0.0
	assert_true(w.combat.get_actions().perform(SOLDIER, "ultimate"))
	assert_eq(m.pos, Vector2i(4, 1), "two tiles north, but the wall stops it after one")
	assert_lt(m.stats.hp, 1e6, "collision damage")
	assert_true(Status.has(h.fx, "guarding"))


func test_stun_immunity() -> void:   # STS-05
	var w := _world()
	var m := _foe(w)
	m.stats.ab["immune"] = ["stunned"]
	w.combat.stun(m, 5.0)
	assert_eq(m.stun_left, 0.0)


func test_a_ranged_monster_shoots() -> void:   # Q-45 ranged
	var w := _world()
	var m := _foe(w, "gut_crawler", Vector2i(4, 1))   # two tiles north, in line
	m.stats.ab["ranged"] = {"mult": 1.0}
	m.stats.atk = 100
	m.attack_left = 0.0
	var before: float = w.combat.members.reduce(func(a, x): return a + x.hp, 0.0)
	w.combat._monster_act(m, 0.05)
	var after: float = w.combat.members.reduce(func(a, x): return a + x.hp, 0.0)
	assert_lt(after, before, "it shot from two tiles off")
	assert_eq(m.pos, Vector2i(4, 1))


func test_miracle_cleanses() -> void:
	var w := _world()
	var doc: CombatSim.Hero = w.combat.members[DOCTOR]
	doc.level = 28
	doc.attrs = Progression.attrs_at(balance, "Doctor", 28)
	doc.ult_train = 1e6
	w.rederive(DOCTOR)
	var sol: CombatSim.Hero = w.combat.members[SOLDIER]
	Status.apply(sol.fx, "poisoned", 10.0, 1.0)
	sol.hp = 1.0
	_foe(w)
	doc.cd = 0.0
	assert_true(w.combat.get_actions().perform(DOCTOR, "ultimate"))
	assert_false(Status.has(sol.fx, "poisoned"), "Cleanse")
	assert_true(Status.has(sol.fx, "second_wind"), "rank III")
	w.combat.damage_member(sol, 1e6)
	assert_false(sol.down, "Second Wind holds them up")
	assert_almost_eq(sol.hp, 0.4 * sol.max_hp, 0.01)


func test_review_fixes() -> void:
	var w := _world()
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	Status.apply(h.fx, "blessed", 5.0)
	assert_eq(w.combat.hit_bonus(h), h.atk + int(balance.c("STATUS_DEFAULTS")["blessed_hit"]), "a default magnitude")
	Status.apply(h.fx, "parrying", 2.5)
	var m := _foe(w)
	assert_eq(w.combat.hit_member(h, 50.0, 1.0, 0, m, "melee"), -1.0, "parried")
	h.fx.clear()
	w.combat.queued[SOLDIER] = "defend"
	Status.apply(h.fx, "stunned", 0.2)
	_run(w, 0.1)
	assert_true(w.combat.queued.has(SOLDIER), "a stun only delays a queued action")
	var pang := _foe(w, "pangolin", Vector2i(3, 3))
	pang.stats.curl_left = 3.0
	pang.stats.ab["timed"] = {"name": "Spin", "every_s": 1.0, "windup_s": 0.0, "mult": 1.0, "target": "party"}
	pang.stats.timed_cd = 0.0
	var hp := h.hp
	w.combat._monster_act(pang, 0.05)
	assert_eq(h.hp, hp, "curled up: no timed ability")
	Status.apply(h.fx, "reflecting", 5.0, 1.0)
	pang.stats.curl_left = 0.0
	pang.stats.hp = 1000.0
	pang.stats.max_hp = 1000.0
	w.combat.hit_member(h, 600.0, 1.0, 0, pang, "melee")
	assert_gt(pang.stats.curl_left, 0.0, "a reflected blow wounds it like any other")


func test_rest_cures_poison() -> void:   # SRV-04 with statuses
	var map := FloorMap.from_rows(["#######", "#.....#", "#..S..#", "#..@..#", "#######"])
	map.rooms.append(Rect2i(1, 1, 5, 3))
	map.safe_rooms.append(0)
	var w := WorldSim.on_map(map, dungeon, balance)
	var h: CombatSim.Hero = w.combat.members[SOLDIER]
	Status.apply(h.fx, "poisoned", 600.0, 0.001)
	assert_eq(w.rest(), "")
	_run(w, float(balance.c("REST_DURATION_S")) + 0.1)
	assert_false(Status.has(h.fx, "poisoned"))


func test_fire_splash_ignores_the_targets_defences() -> void:   # review fix
	var w := _world()
	var occ: CombatSim.Hero = w.combat.members[OCCULTIST]
	occ.atk = 100
	occ.row = "front"
	var target := _foe(w)
	target.stats.ab["damage_taken"] = 0.0   # takes nothing
	var side := _foe(w, "gut_crawler", Vector2i(3, 2))
	occ.cd = 0.0
	assert_true(w.combat.get_actions().perform(OCCULTIST, "cast"))
	assert_lt(side.stats.hp, 1e6, "the neighbour still takes half the spell")


func test_statuses_are_saved() -> void:   # SAV-02
	var w := _world()
	var m := _foe(w)
	Status.apply(w.combat.members[SOLDIER].fx, "slowed", 7.0)
	Status.apply(m.fx, "burning", 4.0, 3.0)
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_true(Status.has(w2.combat.members[SOLDIER].fx, "slowed"))
	var m2 := FloorMonster.new()
	m2.stats = CombatSim.Monster.new()
	SaveGame.monster_from_dict(m2, SaveGame.monster_to_dict(m))   # a floor's monsters keep theirs
	assert_true(Status.has(m2.fx, "burning"))

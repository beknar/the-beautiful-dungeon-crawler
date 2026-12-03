class_name FloorMonster
extends RefCounted
## A monster standing on the floor grid. Its fighting numbers (hp, ac, atk, dmg) are a CombatSim.Monster
## built from its tier and the floor's balance row (balance.md §3), so the game and the balance
## simulation use the same monsters.

var id: String
var name: String
var pos: Vector2i
var from_pos: Vector2i   # where its last step started, for the view to animate
var stats: CombatSim.Monster
var alerted := false
var move_cd_s: float
var lost_s := 0.0          # seconds with no path to the party and no sight of it
var move_left := 0.0
var attack_left := 0.0
var stun_left := 0.0       # Stunned (Shield Bash): no moving, no attacking
var spawn := -1            # its index in the floor's spawns (FloorMap.spawns), for the floor's changes; -1 if added later
var fight := "regular"     # the kind of fight it makes (FATIGUE_PER_FIGHT, LootBudget.fight_kinds): regular, elite, wanderer, boss
var dead_counted := false  # its death has been counted (message, drops); not the simulation's `fled`
var fx: Dictionary = {}    # status effects (Status, STS-01); Stunned is stun_left
var wander := false        # a wandering monster (DGN-08): it walks the floor until it finds the party
var goal := Vector2i(-1, -1)   # where a wanderer is walking to


static func make(p_id: String, record: Dictionary, p_pos: Vector2i, balance: BalanceData, floor_num: int) -> FloorMonster:
	var m := FloorMonster.new()
	m.id = p_id
	m.name = String(record["name"])
	m.pos = p_pos
	m.from_pos = p_pos
	if balance.monster_types.has(p_id):   # its AI and abilities too (data/monsters.json, Q-45)
		m.stats = CombatSim.make_typed(balance, balance.row(floor_num), p_id)
	else:
		m.stats = CombatSim.make_monster(balance, balance.row(floor_num), int(record["tier"]))
	m.move_cd_s = float(record["move_cd_s"])   # attack speed is the balance model's (stats.attack_cd)
	return m


func alive() -> bool:
	return stats.alive()

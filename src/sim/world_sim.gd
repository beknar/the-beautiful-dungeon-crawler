class_name WorldSim
extends RefCounted
## One floor being explored: the map, the party's place on it, the auto-map, the game clock, combat and
## the message log. Views and UI read this state and send commands; they never own game rules.

var dungeon: DungeonData
var balance: BalanceData
var floor_num: int
var map: FloorMap
var automap: AutoMap
var party: PartyMover
var clock: GameClock
var light_radius: int
var combat: GridCombat
var messages: Array[String] = []   # every message, oldest first; the HUD shows the last 10 (UI-04)


static func create(p_floor: int, campaign_seed: int, p_dungeon: DungeonData, p_balance: BalanceData) -> WorldSim:
	var w := WorldSim.new()
	w.dungeon = p_dungeon
	w.balance = p_balance
	w.floor_num = p_floor
	w.map = FloorGenerator.generate(p_floor, FloorGenerator.floor_seed(campaign_seed, p_floor), p_dungeon)
	w._setup(FloorGenerator.floor_seed(campaign_seed ^ 0x5bd1e995, p_floor))
	for s in w.map.spawns:
		w.add_monster(String(s["monster"]), s["pos"])
	return w


## A world on a given map, for tests and tools. Monsters are added with add_monster.
static func on_map(p_map: FloorMap, p_dungeon: DungeonData, p_balance: BalanceData, combat_seed: int = 1) -> WorldSim:
	var w := WorldSim.new()
	w.dungeon = p_dungeon
	w.balance = p_balance
	w.floor_num = 1
	w.map = p_map
	w._setup(combat_seed)
	return w


func _setup(combat_seed: int) -> void:
	automap = AutoMap.new(map.width, map.height)
	party = PartyMover.new(map, float(balance.c("STEP_CD_S")))
	clock = GameClock.new(float(dungeon.c("TICK_S")), float(balance.c("TURN_S")), int(dungeon.c("MAX_TICKS_PER_UPDATE")))
	light_radius = int(dungeon.c("LIGHT_RADIUS_DEFAULT"))
	automap.reveal(map, party.pos, light_radius)
	combat = GridCombat.new()
	combat.balance = balance
	combat.floor_num = floor_num
	combat.map = map
	combat.party = party
	combat.rng.seed = combat_seed
	combat.light_radius = light_radius
	combat.alert_radius = int(dungeon.c("ALERT_RADIUS"))
	combat.lose_track_s = float(dungeon.c("LOSE_TRACK_S"))
	combat.level = int(dungeon.party["level"])
	var maker := CampaignSim.new(balance, 0, "careful")   # one source of hero stats for the game and the sim
	var shields: Dictionary = dungeon.party.get("shields", {})   # placeholder until items (data/party.json)
	for cls in dungeon.party["members"]:
		var h := maker.make_hero(String(cls), combat.level)
		var block := float(shields.get(cls, 0.0))
		if block > 0.0:   # the Soldier's shield blocks +30% (class-abilities.md, data/actions.json)
			block += float(combat.get_actions().data["classes"].get(cls, {}).get("shield_bonus", 0.0))
		h.shield = block
		combat.members.append(h)
		combat.orders.append(GridCombat.ORDER_ATTACK)



## Puts a monster of type `id` (data/monsters.json) on tile p.
func add_monster(id: String, p: Vector2i) -> FloorMonster:
	var m := FloorMonster.make(id, dungeon.monsters[id], p, balance, floor_num)
	combat.monsters.append(m)
	combat.update_occupancy()
	return m


## Living monsters the party can see: within the light radius and in line of sight (MOV-06).
func visible_monsters() -> Array[FloorMonster]:
	var out: Array[FloorMonster] = []
	for m in combat.monsters:
		if m.alive() and Vector2(m.pos - party.pos).length() <= light_radius + 0.5 \
				and AutoMap.line_of_sight(map, party.pos, m.pos):
			out.append(m)
	return out


## Changes the party's light radius. Sight (auto-map, visible monsters) and monster detection use the
## same value (MOV-06, MOV-07).
func set_light_radius(r: int) -> void:
	light_radius = r
	combat.light_radius = r
	automap.reveal(map, party.pos, light_radius)


## Sets a member's standing order ("attack" or "hold"). Works while paused (TIM-02).
func set_order(member: int, order: String) -> void:
	combat.orders[member] = order


## Member i uses a combat action (CMB-05): now if it can, or as soon as its cooldown is over, which is
## how actions chosen while paused work (TIM-02). Returns false if the action can't be used at all.
func act(member: int, action: String) -> bool:
	if combat.game_over:
		return false
	var ok := combat.queue(member, action, clock.paused)
	_drain_events()
	return ok


## Advances the world by real_delta seconds of real time. Does nothing while paused.
func update(real_delta: float) -> void:
	for i in clock.advance(real_delta):
		_tick()


func _tick() -> void:
	if party.tick(clock.tick_s):
		_after_move()
	_drain_events()
	combat.tick(clock.tick_s)
	_drain_events()


## A movement command (PartyMover.Move). Ignored while paused: the party doesn't move during a
## pause, though orders and menus still work (TIM-02). Returns true if it was taken.
func move(m: int) -> bool:
	if clock.paused or combat.game_over:
		return false
	var started := party.busy <= 0.0
	var ok := party.command(m, clock.alpha() * clock.tick_s)
	if ok and started:
		_after_move()
	_drain_events()
	return ok


## Uses whatever is on the tile ahead (opens or closes a door). Ignored while paused, like moving.
func interact() -> bool:
	if clock.paused or combat.game_over:
		return false
	var ok := party.interact()
	if ok:
		automap.reveal(map, party.pos, light_radius)
	_drain_events()
	return ok


## How far the party's current step or turn has played (0 to 1), including time since the last tick.
func move_progress() -> float:
	return party.progress(clock.alpha() * clock.tick_s)   # alpha holds still while paused


func set_paused(p: bool) -> void:
	if p == clock.paused:
		return
	clock.set_paused(p)
	add_message("Paused." if p else "Resumed.")


func add_message(text: String) -> void:
	messages.append(text)


## The last n messages, oldest first.
func recent_messages(n: int = 10) -> Array:
	return messages.slice(maxi(0, messages.size() - n))


func _after_move() -> void:
	automap.reveal(map, party.pos, light_radius)


func _drain_events() -> void:
	for e in party.events:
		add_message(String(e["text"]))
		if e["type"] == "bump_creature":   # bumping into a monster starts combat (CMB-02)
			combat.alert(combat.monster_at(e["pos"]))
	party.events.clear()
	for text in combat.messages:
		add_message(text)
	combat.messages.clear()

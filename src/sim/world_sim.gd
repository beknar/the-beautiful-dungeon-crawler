class_name WorldSim
extends RefCounted
## One floor of a Campaign being explored: the map, the party's place on it, the auto-map, the game
## clock, combat and the loot piles. The party, inventory and message log belong to the campaign and
## carry over between floors. Views and UI read this state and send commands; they never own game rules.

var campaign: Campaign
var dungeon: DungeonData
var balance: BalanceData
var floor_num: int
var map: FloorMap
var automap: AutoMap
var party: PartyMover
var clock: GameClock
var light_radius: int
var combat: GridCombat
var items: ItemDB
var inventory: Inventory
var gear: Gear
var messages: Array[String] = []   # the campaign's log, oldest first; the HUD shows the last 10 (UI-04)
## The floor's loot piles (ITM-05): {"pos": Vector2i, "items": [{"id", "count", "rarity"}]}. A pile
## the party has emptied stays with no items. Kept with the floor's changes (floor_state, SAV-02).
var loot: Array[Dictionary] = []
var loot_revision := 0   # goes up whenever a pile changes, for views
## Set to +1 or -1 when the party steps onto the stairs down or up (MOV-09); the screen then moves the
## campaign to that floor once the step has played (Campaign.travel).
var travel := 0
var resting := 0.0   # seconds of rest left (SRV-03); 0 when not resting
var trap_rng := RandomNumberGenerator.new()   # trap, door and search checks (TIL-02..04), kept with the floor
var dialog: Dictionary = {}   # an open dialogue: {title, text, options: {key: label}, quest} (QST-01); {} when none
var auto_path: Array[Vector2i] = []   # a walk the party is taking, next tile first (MOV-10)
var sounds: Array[String] = []   # sound cues since the view last looked (AUD-02, AudioDirector): step, door_open, ...
var _walk_seen := {}   # FloorMonster -> true: the monsters in sight when the walk began
var _checked_traps := {}   # tile -> true: traps and secret doors already checked from where the party stands
## Where this floor's survivor waits to join (PTY-04), or (-1, -1). Walking into them sets
## `recruit_met`; the screen then asks who they are and calls recruit().
var recruit_pos := Vector2i(-1, -1)
var recruit_met := false
## Monster drops (MON-02, Q-101): the equipment pieces held back for the floor's monsters, the kill food
## owed so far (satiety), the satiety a tier-3 kill earns, and the RNG the drops are rolled with.
var equipment_reserve: Array = []
var food_owed := 0.0
var kill_rate := 0.0
var drop_rng := RandomNumberGenerator.new()
## Ammunition the floor's kills drop for the party's ranged users (INV-10): rounds per tier-3 kill, and
## rounds owed so far, by ammunition id.
var ammo_rates: Dictionary = {}
var ammo_owed: Dictionary = {}
var _base: Array[Dictionary] = []  # each member's stats before gear (Gear.base_of); the campaign's
var _checked_pos := Vector2i(-1, -1)   # the tile last checked for loot, so a pile is picked up once per visit
var _generated := PackedByteArray()   # the tiles as generated, to tell this floor's changes apart

const COMBAT_SALT := 0x5bd1e995
const LOOT_SALT := 0x2c1b3c6d
const RECRUIT_SALT := 0x68e31da4
const DROP_SALT := 0x1b873593
const TRAP_SALT := 0x3c6ef372
const SOUNDS_KEPT := 32
const CHECK_S := 1.0   # seconds a search, a disarm or a bash takes (proposed, Q-110)
const GOLD := "gold"   # a pile entry of gold coins: its count is the amount (ECO-01)
const SURVIVOR := "survivor"


## Floor p_floor of a new campaign with the party from data/party.json (tests and tools).
static func create(p_floor: int, campaign_seed: int, p_dungeon: DungeonData, p_balance: BalanceData) -> WorldSim:
	return Campaign.new_game(campaign_seed, p_dungeon, p_balance).enter(p_floor)


## Floor f of campaign c, arriving at its start ("start") or its stairs down ("stairs_down"). The floor
## comes back from its seed; on a floor visited before, its changes are put back on top (Q-40), else
## its loot is rolled for the party now (ITM-05). `resume` (a loaded save) keeps the monsters' alert
## state as saved; arriving by the stairs, the monsters that chased the party have lost it.
static func enter(c: Campaign, f: int, arrive := "start", resume := false) -> WorldSim:
	var w := WorldSim.new()
	w.campaign = c
	w.dungeon = c.dungeon
	w.balance = c.balance
	w.floor_num = f
	w.map = FloorGenerator.generate(f, FloorGenerator.floor_seed(c.seed, f), c.dungeon, c.balance)
	w._generated = w.map.tiles.duplicate()
	w._setup(FloorGenerator.floor_seed(c.seed ^ COMBAT_SALT, f))
	w.clock.ticks = c.ticks
	w.trap_rng.seed = FloorGenerator.floor_seed(c.seed ^ TRAP_SALT, f)
	for i in w.map.spawns.size():
		var s: Dictionary = w.map.spawns[i]
		var m := w.add_monster(String(s["monster"]), s["pos"])
		m.spawn = i
		m.fight = String(s.get("fight", "regular"))
		m.wander = bool(s.get("wander", false))
		m.stats.max_hp *= float(s.get("hp_scale", 1.0))   # an elite fight's tougher monsters (Q-91)
		m.stats.hp = m.stats.max_hp
	w.combat.patrol_goals = w._patrol_goals()
	var state: Dictionary = c.floors.get(f, {})
	if state.is_empty():   # loot depends on the party, so it's rolled on the first visit (ITM-05)
		var loot_rng := RandomNumberGenerator.new()
		loot_rng.seed = FloorGenerator.floor_seed(c.seed ^ LOOT_SALT, f)
		var drops := 0.0   # the equipment the floor's monsters are expected to drop (MON-02)
		for m in w.combat.monsters:
			for e: Dictionary in c.dungeon.monsters.get(m.id, {}).get("loot", []):
				if e["what"] == "equipment":
					drops += float(e["chance"])
		w.loot = LootGenerator.generate(w.map, f, c.dungeon.is_boss_floor(f), w.combat.members, w.inventory,
				w.items, c.balance, loot_rng, drops, w.equipment_reserve)
		for qi: Dictionary in w.map.quest_items:   # a quest's item lies where the floor put it (QST-08)
			if not c.quests.is_done(String(qi["quest"])):
				w.loot.append({"pos": qi["pos"], "items": [{"id": String(qi["id"]), "count": 1, "rarity": 0}]})
		w._start_drops()
	else:
		w.apply_floor_state(state, resume)
	if c.has_recruit(f):
		w._place_recruit()
	if not resume:   # QST-04: class quests start when the party arrives with the class
		c.quests.arrive(f, c.members.map(func(h): return h.cls))
		w._quest_news()
	if arrive == "stairs_down":
		w._arrive_at(w.map.stairs_down)
	if not resume:
		w._clear_arrival()
	w.automap.reveal(w.map, w.party.pos, w.light_radius)
	return w


## A world on a given map, for tests and tools, with the party from data/party.json. Monsters are added
## with add_monster.
static func on_map(p_map: FloorMap, p_dungeon: DungeonData, p_balance: BalanceData, combat_seed: int = 1) -> WorldSim:
	var w := WorldSim.new()
	w.campaign = Campaign.new_game(0, p_dungeon, p_balance)
	w.dungeon = p_dungeon
	w.balance = p_balance
	w.floor_num = 1
	w.map = p_map
	w._generated = p_map.tiles.duplicate()
	w._setup(combat_seed)
	return w


func _setup(combat_seed: int) -> void:
	automap = AutoMap.new(map.width, map.height)
	party = PartyMover.new(map, float(balance.c("STEP_CD_S")))
	clock = GameClock.new(float(dungeon.c("TICK_S")), float(balance.c("TURN_S")), int(dungeon.c("MAX_TICKS_PER_UPDATE")))
	light_radius = int(dungeon.c("LIGHT_RADIUS_DEFAULT")) if campaign.torch_left > 0.0 \
		else int(dungeon.c("LIGHT_RADIUS_NO_TORCH"))   # MOV-07: a lit torch, or the dark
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
	combat.members = campaign.members     # shared with the campaign: they carry over between floors
	combat.orders = campaign.orders
	_base = campaign.base
	messages = campaign.messages
	items = campaign.items
	inventory = campaign.inventory
	combat.inventory = inventory
	gear = Gear.new(items, balance, combat.get_actions().data)
	combat.spawn_monster = add_monster   # a miniboss's called squad (QST-08)
	refresh_gear()


## Puts the party on tile p, facing an open tile (coming up the stairs onto a floor's stairs down).
func _arrive_at(p: Vector2i) -> void:
	party.pos = p
	party.from_pos = p
	for d in 4:
		if not map.blocks_move(p + FloorMap.DIRS[d]):
			party.facing = d
			break
	party.from_facing = party.facing
	_checked_pos = p


## The floor's kill-food rate for the party now (as the simulation sets it) and its drop RNG.
func _start_drops() -> void:
	var boss := dungeon.is_boss_floor(floor_num)
	var members := combat.members.size()
	var kinds := LootBudget.fight_kinds(balance, boss)
	kill_rate = LootBudget.kill_food_rate(balance, LootBudget.food_satiety(balance,
			LootBudget.floor_minutes(balance, boss), members), members, kinds)
	drop_rng.seed = FloorGenerator.floor_seed(campaign.seed ^ DROP_SALT, floor_num)
	ammo_rates.clear()
	for h in combat.members:   # the ranged users on arrival (INV-10)
		if h.ammo != "":
			ammo_rates[h.ammo] = float(ammo_rates.get(h.ammo, 0.0)) + LootBudget.kill_ammo_rate(balance, members, boss)


## Puts the floor's survivor (PTY-04) in the free room nearest half the walking distance to the stairs,
## as encounters are placed (no monsters, not the start or stairs room). They stand inside the room,
## off its edge row, so they never block a doorway or the way on: "Not now" leaves the floor passable.
func _place_recruit() -> void:
	var dist := map.reachable_from(map.start)
	var half := float(dist.get(map.stairs_down, 0)) / 2.0
	var taken := {map.start: true, map.stairs_down: true}
	for m in combat.monsters:
		taken[m.pos] = true
	for pile in loot:
		taken[pile["pos"]] = true
	var best := Vector2i(-1, -1)
	var best_gap := INF
	for r in map.rooms:
		if r.has_point(map.start) or r.has_point(map.stairs_down) \
				or map.spawns.any(func(s): return r.has_point(s["pos"])) or map.quest_rooms.has(map.rooms.find(r)):
			continue
		var inner := r.grow(-1)   # a rectangle of 3 × 3 or more stays connected without one inner tile
		for y in range(inner.position.y, inner.end.y):
			for x in range(inner.position.x, inner.end.x):
				var p := Vector2i(x, y)
				if map.get_tile(p) != FloorMap.Tile.FLOOR or taken.has(p) or not dist.has(p):
					continue
				var gap := absf(float(dist[p]) - half)
				if gap < best_gap:
					best_gap = gap
					best = p
	if best.x < 0:
		push_warning("WorldSim: no room for floor %d's survivor" % floor_num)
		return
	recruit_pos = best
	combat.blockers[best] = SURVIVOR
	combat.update_occupancy()


## The floor's survivor joins as `cls` with a name and looks (PTY-04). Returns why they can't, or ""
## when they've joined. On the floors with starting gear, their own upgrades are placed in a room the
## party hasn't seen (Q-99).
func recruit(cls: String, p_name: String, p_looks: String) -> String:
	if recruit_pos.x < 0:
		return "No one is waiting to join"
	var why := campaign.recruit_block(p_name, p_looks)
	if why != "":
		return why
	var i := campaign.add_member(cls, p_name, p_looks, floor_num)
	combat.blockers.erase(recruit_pos)
	recruit_pos = Vector2i(-1, -1)
	combat.update_occupancy()
	refresh_gear()
	if floor_num <= int(balance.c("STARTING_GEAR_FLOORS")):
		var entries: Array = []
		for id in GearPick.new(items, balance).upgrades_for(cls, inventory.worn[i], floor_num + 1,
				int(balance.c("STARTING_GEAR_FLOORS"))):
			entries.append({"id": id, "count": 1, "rarity": 0})
		var rng := RandomNumberGenerator.new()
		rng.seed = FloorGenerator.floor_seed(campaign.seed ^ RECRUIT_SALT, floor_num)
		loot.append_array(LootGenerator.place_extra(map, automap, loot, entries, party.occupied, rng))
		loot_revision += 1
	add_message("%s the %s joins the party." % [campaign.members[i].name, cls])
	return ""


## A monster left standing where the party arrives (it chased the party onto the stairs) steps aside
## to the nearest free tile.
func _clear_arrival() -> void:
	for m in combat.monsters:
		if not m.alive() or m.pos != party.pos:
			continue
		var reach := map.reachable_from(party.pos)
		var best := Vector2i(-1, -1)
		for p: Vector2i in reach:
			if p != party.pos and map.get_tile(p) == FloorMap.Tile.FLOOR and combat.monster_at(p) == null \
					and not combat.blockers.has(p) and (best.x < 0 or int(reach[p]) < int(reach[best])):
				best = p
		if best.x >= 0:
			m.pos = best
			m.from_pos = best
	combat.update_occupancy()


## Sets every member's combat stats from what they wear, and the party's step time from what they
## carry (MOV-11). Called after any change to the inventory.
func refresh_gear() -> void:
	for i in combat.members.size():
		gear.apply(combat.members[i], inventory.worn[i], _base[i])
	update_encumbrance()


## The party's step time from what its members carry (MOV-11): checked every tick, since using an
## item also lightens a pack.
func update_encumbrance() -> void:
	party.step_s = float(balance.c("ENCUMBERED_STEP_CD_S")) if inventory.encumbered() else float(balance.c("STEP_CD_S"))
	if combat.alive_members().any(func(h): return Status.has(h.fx, "prone")):   # Prone: moving takes longer
		party.step_s *= float(balance.c("STATUS_DEFAULTS")["prone_step_mult"])


## Moves an item (a drag and drop, INV-04). Returns "" or why it can't, which also goes in the log.
## Works while paused.
func move_item(from: Dictionary, to: Dictionary) -> String:
	return _item_result(inventory.move(from, to, combat.active))


## Gives an item to a member's pack (a drop on their party card).
func give_item(from: Dictionary, member: int) -> String:
	return _item_result(inventory.give(from, member, combat.active))


## Member i uses the item in their pack slot (a tap): now, or when their cooldown allows, like any
## combat action (TIM-02). Returns false if it can't be used.
func use_item_at(member: int, slot: int) -> bool:
	var acts := combat.get_actions()
	acts.item_choice[member] = slot
	var why := acts.blocked_reason(member, "use_item")
	if why != "" and why != "Cooling down":
		acts.item_choice.erase(member)
		add_message(why + ".")
		return false
	return _act(member, "use_item")


func _item_result(why: String) -> String:
	if why == "":
		refresh_gear()
		combat.get_actions().check_item_choices()
	else:
		add_message(why + ".")
	return why



## Puts a monster of type `id` (data/monsters.json) on tile p.
func add_monster(id: String, p: Vector2i) -> FloorMonster:
	var m := FloorMonster.make(id, dungeon.monsters[id], p, balance, monster_level())
	combat.monsters.append(m)
	combat.update_occupancy()
	return m


## The level this floor's monsters are made at (CMB-10): the floor's, but at most 1 above the party's
## lowest level (proposed, Q-110), so an under-levelled party meets easier monsters.
func monster_level() -> int:
	return clampi(campaign.party_level() + 1, 1, floor_num) if campaign != null else floor_num


## Where wanderers walk to (DGN-08): the centres of the rooms that aren't safe rooms.
func _patrol_goals() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in map.rooms.size():
		if not i in map.safe_rooms and not i in map.quest_rooms:   # quest rooms are locked or hidden
			out.append(map.rooms[i].get_center())
	return out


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
	combat.get_actions().item_choice.erase(member)   # Use Item from a key or button: the smart pick
	return _act(member, action)


func _act(member: int, action: String) -> bool:
	if combat.game_over:
		return false
	var ok := combat.queue(member, action, clock.paused)
	update_encumbrance()   # an item used at once lightens a pack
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
	var fighting := combat.active
	combat.tick(clock.tick_s)
	if combat.party_moved:   # knocked back onto a new tile: what's there counts (GDD §8.4)
		combat.party_moved = false
		_after_move()
	if fighting and not combat.active:   # the shared slots are usable again: retry a pile left behind
		pick_up()
	_tick_survival(clock.tick_s)
	_tick_torch(clock.tick_s)
	_tick_walk()
	if sounds.size() > SOUNDS_KEPT:   # nothing is listening (a tool, a test): keep only the latest
		sounds = sounds.slice(sounds.size() - SOUNDS_KEPT)
	update_encumbrance()
	_drain_events()


## Hunger and fatigue over unpaused time (SRV-01), the Famished HP loss (SRV-07), and a rest in progress
## (SRV-03): a fight starting interrupts it.
func _tick_survival(dt: float) -> void:
	for h in combat.members:
		if h.satiety < 0.0:
			continue
		h.satiety = Survival.drained(balance, h.satiety, dt)
		h.fatigue = Survival.fatigued(balance, h.fatigue, dt)
		if h.satiety <= 0.0 and not h.down:   # Famished: never below 1 HP
			h.hp = maxf(minf(h.hp, 1.0), h.hp - Survival.famished_loss(balance, h.max_hp, dt))
	if resting > 0.0 and not combat.game_over:
		if combat.active:
			resting = 0.0
			add_message("The rest is interrupted!")
		else:
			resting = maxf(0.0, resting - dt)
			if resting <= 0.0:
				_finish_rest()


## Why the party can't rest here now, or "" (SRV-03, SRV-08).
func rest_block() -> String:
	if combat.game_over:
		return "The party has fallen"
	if combat.active:
		return "Not during a fight"
	if resting > 0.0:
		return "Already resting"
	if map.safe_room_at(party.pos) < 0:
		return "Rest in a safe room (one with a shrine)"
	if combat.alive_members().any(func(h): return h.satiety == 0.0) and _food_left() <= 0.0:
		return "Too hungry to rest: find food first"
	return ""


## Starts a rest (SRV-03): REST_DURATION_S of game time in which the party stays put; a monster that
## finds the party interrupts it. Returns why it can't, or "".
func rest() -> String:
	var why := rest_block()
	if why != "":
		add_message(why + ".")
		return why
	for i in combat.members.size():   # the room's shrine revives the fallen first, while the party can pay
		if combat.members[i].down and _shrine_revive(i) != "":
			break
	resting = float(balance.c("REST_DURATION_S"))
	add_message("The party settles down to rest.")
	return ""


## The end of a rest (Survival, SRV-03/04/08): each conscious member eats a REST_MEAL_SATIETY meal from the
## packs (their own first, the least filling food first), then heals by CON, half on a short rest (not
## enough food) or while Starving; Mana, Faith, Ki and Stamina refill; fatigue clears (to
## SHORT_REST_FATIGUE on a short rest); Poisoned is cured. The room's shrine revived the fallen when the
## rest began (rest()), so they eat and heal too.
func _finish_rest() -> void:
	var meal := float(balance.c("REST_MEAL_SATIETY"))
	var short := 0
	for i in combat.members.size():
		var h := combat.members[i]
		if h.down:
			continue
		var eaten := _eat(i, meal)
		var full := eaten >= meal - 1e-9
		if not full:
			short += 1
		h.satiety = minf(float(balance.c("SATIETY_MAX")), h.satiety + eaten)
		var weak := not full or h.satiety < float(balance.c("STARVING_BELOW"))
		h.hp = minf(h.max_hp, h.hp + Survival.rest_heal(balance, h.max_hp, h.con_mod, weak))
		h.res = h.pool_max
		h.stamina = h.stamina_max
		h.fatigue = Survival.rest_fatigue(balance, full, h.fatigue)
		h.fx.erase("poisoned")   # SRV-04
	add_message("The party rests." if short == 0 else "Not enough food: a short rest for %d member%s." % [short, "" if short == 1 else "s"])
	update_encumbrance()


## Member i eats up to `need` satiety of food: from their own pack first, then the others', the least
## filling item first, a whole item at a time. Returns the satiety eaten.
func _eat(i: int, need: float) -> float:
	var eaten := 0.0
	while eaten < need - 1e-9:
		var best := {}
		var best_sat := INF
		for j in [i] + range(inventory.packs.size()).filter(func(k): return k != i):
			for slot in inventory.packs[j].size():
				var s: Inventory.Stack = inventory.packs[j][slot]
				if s == null or items.kind(s.id) != "food":
					continue
				var sat := float(items.item(s.id).get("satiety", 0.0))
				if sat > 0.0 and sat < best_sat:
					best_sat = sat
					best = Inventory.pack_at(j, slot)
			if not best.is_empty():
				break   # their own pack has food: eat from it first
		if best.is_empty():
			break
		inventory.take_one(best)
		eaten += best_sat
	return eaten


## Satiety of all the food in the packs.
func _food_left() -> float:
	var total := 0.0
	for pack: Array in inventory.packs:
		for s: Inventory.Stack in pack:
			if s != null and items.kind(s.id) == "food":
				total += float(items.item(s.id).get("satiety", 0.0)) * s.count
	return total


## The shrine ahead (DGN-09, PTY-08): revives the first unconscious member at 1 HP for
## SHRINE_REVIVE_GOLD (proposed until floors have a gold budget, Q-19). Returns what happened.
func use_shrine() -> String:
	if combat.active:
		add_message("Not during a fight.")
		return "Not during a fight"
	var down := -1
	for i in combat.members.size():
		if combat.members[i].down:
			down = i
			break
	if down < 0:
		add_message("A shrine. The party can rest in this room (T).")
		return ""
	return _shrine_revive(down)


## The shrine revives member i at 1 HP for SHRINE_REVIVE_GOLD. Returns why it can't, or "".
func _shrine_revive(i: int) -> String:
	var cost := int(balance.c("SHRINE_REVIVE_GOLD"))
	var h := combat.members[i]
	if inventory.gold < cost:
		var why := "The shrine asks %d gold to revive %s; the party has %d" % [cost, _who(h), inventory.gold]
		add_message(why + ".")
		return why
	inventory.gold -= cost
	h.down = false
	h.hp = 1.0
	add_message("The shrine revives %s (−%d gold)." % [_who(h), cost])
	return ""


## A movement command (PartyMover.Move). Ignored while paused: the party doesn't move during a
## pause, though orders and menus still work (TIM-02). Returns true if it was taken.
func move(m: int) -> bool:
	if not auto_path.is_empty():   # the player takes over from a walk (MOV-10)
		auto_path.clear()
	return _move(m)


func _move(m: int) -> bool:
	if clock.paused or combat.game_over or resting > 0.0:   # a resting party stays put (SRV-03)
		return false
	if m in [PartyMover.Move.FORWARD, PartyMover.Move.BACK, PartyMover.Move.STRAFE_LEFT, PartyMover.Move.STRAFE_RIGHT]:
		for h in combat.alive_members():
			if Status.has(h.fx, "grappled"):   # GDD §8.4: the party can't step while someone is held
				add_message("%s is grappled!" % GridCombat.who(h))
				return false
	var started := party.busy <= 0.0
	var ok := party.command(m, clock.alpha() * clock.tick_s)
	if ok and started:
		_after_move()
	_drain_events()
	return ok


## Uses whatever is on the tile ahead (opens or closes a door). Ignored while paused, like moving.
func interact() -> bool:
	if clock.paused or combat.game_over or resting > 0.0 or party.busy > 0.0:   # not mid-step, nor mid-try
		return false
	var ahead := party.ahead()
	if map.get_tile(ahead) == FloorMap.Tile.SHRINE:
		use_shrine()
		return true
	if map.get_tile(ahead) == FloorMap.Tile.OBJECT and map.objects.has(ahead):
		_use_object(map.objects[ahead])
		return true
	if map.traps.has(ahead) and map.traps[ahead]["found"] and map.traps[ahead]["armed"]:
		_disarm_trap(ahead)
		return true
	if map.get_tile(ahead) == FloorMap.Tile.WALL or map.get_tile(ahead) == FloorMap.Tile.SECRET:
		_search(ahead)
		return true
	if map.get_tile(ahead) == FloorMap.Tile.DOOR_CLOSED and map.door_state.has(ahead) and not _door_opens(ahead):
		return true
	var ok := party.interact()
	if ok:
		automap.reveal(map, party.pos, light_radius)
		sounds.append("door_open" if map.get_tile(ahead) == FloorMap.Tile.DOOR_OPEN else "door_close")
	_drain_events()
	return ok


## A quest object the party faces and uses (QST-01): an NPC talks, and starts the quests it gives; a
## thing advances the step that's about it ("use" lights a pilot flame, which needs fire: a torch burning
## or an Occultist; "choice" offers the step's choices in a dialogue; "reach" finds it).
func _use_object(obj: Dictionary) -> void:
	var q := campaign.quests
	var id := String(obj["id"])
	var name := String(obj["name"]) if String(obj["name"]) != "" else id
	if String(obj["kind"]) == "npc":
		for qid in q.offered_by(id):
			q.start(qid)
		q.event("talk", id)
		dialog = {"title": name.capitalize(), "text": String(obj["talk"]), "options": {}, "quest": ""}
		_quest_news()
		return
	for qid: String in q.state:
		var s := q.step(qid)
		if s.is_empty() or String(s.get("object", "")) != id:
			continue
		match String(s["type"]):
			"use":
				if bool(obj.get("done", false)):
					add_message("That's done already.")
					return
				if String(s.get("needs", "")) == "fire" and campaign.torch_left <= 0.0 \
						and not combat.alive_members().any(func(h): return h.cls == "Occultist"):
					add_message("It needs fire: a burning torch, or an Occultist's spell.")
					return
				obj["done"] = true
				loot_revision += 1   # views redraw it lit
				add_message("You light %s." % name)
				q.event("use", id, String(obj["key"]))
			"choice":
				var opts := {}
				for k: String in s["choices"]:
					opts[k] = String(s["choices"][k]["label"])
				dialog = {"title": name.capitalize(), "text": String(s["text"]) + ".", "options": opts, "quest": qid}
			"reach":
				q.event("reach", id)
				dialog = {"title": name.capitalize(), "text": String(obj["talk"]), "options": {}, "quest": ""}
		_quest_news()
		return
	add_message("%s." % name.capitalize() if not bool(obj.get("done", false)) else "%s, burning again." % name.capitalize())


## The answer to the open dialogue (MainScreen's DialogScreen): a choice key, or "" to close it.
func answer_dialog(choice: String) -> void:
	if choice != "" and String(dialog.get("quest", "")) != "":
		campaign.quests.choose(String(dialog["quest"]), choice)
	dialog = {}
	_quest_news()


## A quest mark on the party's tile (a clue): read once, and counted for its quest (QST-01 "inspect").
func _inspect_mark() -> void:
	var obj: Dictionary = map.objects.get(party.pos, {})
	if obj.is_empty() or String(obj["kind"]) != "mark" or bool(obj.get("done", false)):
		return
	add_message(String(obj["talk"]))
	if campaign.quests.event("inspect", String(obj["id"]), String(obj["key"])):
		obj["done"] = true   # counted only once its quest is on that step: earlier, it's just read
	_quest_news()


## Copies the quest log's news into the world's log and pays finished quests' rewards: each conscious
## member's share of the floor's quest XP (20% of a level over its XP quests, balance.md §3, proposed
## split Q-111), and gold.
func _quest_news() -> void:
	var q := campaign.quests
	var again := true
	while again:   # a collect step for an item already in a pack is done at once
		again = false
		for id: String in q.state.keys():
			var s := q.step(id)
			if not s.is_empty() and String(s["type"]) == "collect" and not inventory.find_first(String(s["item"])).is_empty():
				again = q.event("collect", String(s["item"])) or again
	for text in q.messages:
		add_message(text)
	q.messages.clear()
	while not q.rewards.is_empty():
		var r: Dictionary = q.rewards.pop_front()
		if bool(r["xp"]):
			var n := maxi(1, q.xp_quests_on(floor_num, campaign.members.map(func(h): return h.cls)))
			var xp := (1.0 - float(balance.c("XP_FROM_FIGHTS"))) * float(balance.c("XP_LEVEL_BASE")) * floor_num * floor_num / n
			for h in combat.alive_members():
				if Progression.gain_xp(balance, h, xp) > 0:
					rederive(combat.members.find(h))
					add_message("%s reaches level %d." % [_who(h), h.level])
		if String(r["gold"]) != "":
			var gold := LootBudget.gold_purse(balance, String(r["gold"]), floor_num)
			inventory.gold += gold
			add_message("Reward: %d gold." % gold)


## Searches the wall ahead for a secret door (TIL-02): d20 + the party's best WIS modifier against
## SECRET_DC. A plain wall gives the same answer as a failed search.
func _search(p: Vector2i) -> void:
	party.busy = maxf(party.busy, CHECK_S)   # a search takes the party a moment
	if map.get_tile(p) == FloorMap.Tile.SECRET and Traps.check(trap_rng, int(dungeon.c("SECRET_DC")), _best_mod("wis")):
		map.set_tile(p, FloorMap.Tile.DOOR_CLOSED)
		automap.reveal(map, party.pos, light_radius)
		add_message("A secret door!")
		return
	add_message("You search the wall and find nothing.")


## Whether the closed door at p opens now (TIL-03). A trapped door the party hasn't found goes off as
## it opens; a found one has to be disarmed first. A locked door, or a barred one from the side without
## the bar, is bashed: d20 + the front row's best STR modifier against BASH_DC (BARRED_BASH_DC), and the
## noise alerts monsters within ALERT_RADIUS. A barred door opens from the bar's side.
func _door_opens(p: Vector2i) -> bool:
	var st: Dictionary = map.door_state[p]
	if bool(st["trap"]):
		if bool(st["found"]):
			_disarm_trap(p)
			return false
		add_message("A trap on the door goes off!")
		Traps.spring(balance, trap_rng, combat.members)
		st["trap"] = false
	if String(st.get("key", "")) != "" and String(st["lock"]) == "locked":   # a quest's door: only its key opens it
		var key := String(st["key"])
		if inventory.find_first(key).is_empty():
			add_message("The door is locked fast. It needs the %s." % items.display_name(key))
			return false
		add_message("You unlock it with the %s." % items.display_name(key))
		st["lock"] = ""
		return true
	match String(st["lock"]):
		"barred":
			if party.pos - p == Vector2i(st.get("bar_side", Vector2i.ZERO)):
				add_message("You lift the bar.")
				st["lock"] = ""
			else:
				return _bash(p, int(dungeon.c("BARRED_BASH_DC")), "The door is barred from the other side.")
		"locked":
			return _bash(p, int(dungeon.c("BASH_DC")), "The door is locked.")
	return true


func _bash(p: Vector2i, dc: int, what: String) -> bool:
	var front := combat.alive_members().filter(func(h): return h.row == "front")
	var best := -5
	for h: CombatSim.Hero in (front if not front.is_empty() else combat.alive_members()):
		best = maxi(best, Progression.attr_mod(h, "str"))
	party.busy = maxf(party.busy, CHECK_S)   # a try takes the party a moment
	for m in combat.monsters:   # the noise carries (TIL-03): it starts a fight with whoever hears it
		if m.alive() and not m.alerted and Vector2(m.pos - p).length() <= float(dungeon.c("ALERT_RADIUS")):
			combat.alert(m)
	if Traps.check(trap_rng, dc, best):
		map.door_state[p]["lock"] = ""
		add_message(what + " You bash it open!")
		return true
	add_message(what + " You try to bash it, but it holds.")
	return false


## Disarms the found trap at p (TIL-04): d20 + the best DEX modifier against TRAP_DISARM_DC; failing by
## 5 or more sets it off.
func _disarm_trap(p: Vector2i) -> void:
	party.busy = maxf(party.busy, CHECK_S)
	var dc := int(balance.c("TRAP_DISARM_DC"))
	var mod := Traps.best_dex(combat.members)
	var roll := trap_rng.randi_range(1, 20)
	var is_door := map.door_state.has(p)
	if roll == 20 or (roll != 1 and roll + mod >= dc):
		if is_door:
			map.door_state[p]["trap"] = false
		else:
			map.traps[p]["armed"] = false
		add_message("You disarm the trap.")
	elif roll + mod <= dc - 5:
		add_message("The trap goes off!")
		Traps.spring(balance, trap_rng, combat.members)
		if is_door:
			map.door_state[p]["trap"] = false
		else:
			map.traps[p]["armed"] = false
	else:
		add_message("You can't disarm it this time.")
	loot_revision += 1


## The party's best modifier in attribute `a` among the conscious.
func _best_mod(a: String) -> int:
	var best := -5
	for h in combat.alive_members():
		best = maxi(best, Progression.attr_mod(h, a))
	return best


## After a step (TIL-02, TIL-04): a trap on the new tile goes off; traps and trapped doors next to the
## party may be spotted (d20 + best DEX against TRAP_SPOT_DC, once per tile the party stands on), and a
## secret door next to it noticed (d20 + best WIS against SECRET_DC + 5).
func _check_traps() -> void:
	if map.traps.has(party.pos) and map.traps[party.pos]["armed"]:
		add_message("A trap goes off!")
		Traps.spring(balance, trap_rng, combat.members)
		map.traps[party.pos]["armed"] = false
		map.traps[party.pos]["found"] = true
		loot_revision += 1
	for d in FloorMap.DIRS:
		var q: Vector2i = party.pos + d
		var key := [party.pos, q]
		if _checked_traps.has(key):
			continue
		var hidden_trap: bool = map.traps.has(q) and map.traps[q]["armed"] and not map.traps[q]["found"]
		var hidden_door: bool = map.door_state.has(q) and bool(map.door_state[q]["trap"]) and not bool(map.door_state[q]["found"])
		if hidden_trap or hidden_door:
			_checked_traps[key] = true
			if Traps.check(trap_rng, int(balance.c("TRAP_SPOT_DC")), Traps.best_dex(combat.members)):
				auto_path.clear()   # a walk stops at a spotted trap (MOV-10)
				if hidden_trap:
					map.traps[q]["found"] = true
				else:
					map.door_state[q]["found"] = true
				add_message("You spot a trap%s." % (" on the door" if hidden_door else ""))
				loot_revision += 1
		elif map.get_tile(q) == FloorMap.Tile.SECRET:
			_checked_traps[key] = true
			if Traps.check(trap_rng, int(dungeon.c("SECRET_DC")) + 5, _best_mod("wis")):
				map.set_tile(q, FloorMap.Tile.DOOR_CLOSED)
				automap.reveal(map, party.pos, light_radius)
				add_message("You notice a secret door.")


## Torches (MOV-07, GDD §11.5b): the lit torch burns down with unpaused time; when it's out the next one
## in a pack is lit, or the light falls to LIGHT_RADIUS_NO_TORCH.
func _tick_torch(dt: float) -> void:
	if campaign == null:
		return
	if campaign.torch_left <= 0.0:   # in the dark: light a torch as soon as one is found
		if not inventory.find_first("torch").is_empty():
			light_torch()
		return
	campaign.torch_left -= dt
	if campaign.torch_left > 0.0:
		return
	var place := inventory.find_first("torch")
	if not place.is_empty():
		inventory.take_one(place)
		campaign.torch_left = float(items.item("torch")["burn_s"])
		add_message("The torch burns out; you light another.")
		return
	campaign.torch_left = 0.0
	set_light_radius(int(dungeon.c("LIGHT_RADIUS_NO_TORCH")))
	add_message("The last torch burns out. It's dark.")


## Lights a torch from a pack when the party has none burning. Returns why it can't, or "".
func light_torch() -> String:
	if campaign.torch_left > 0.0:
		return "A torch is already burning"
	var place := inventory.find_first("torch")
	if place.is_empty():
		return "No torches"
	inventory.take_one(place)
	campaign.torch_left = float(items.item("torch")["burn_s"])
	set_light_radius(int(items.item("torch")["radius"]))
	add_message("You light a torch.")
	return ""


## Walks the party to tile `to` by the shortest path over tiles it has seen (MOV-10): open floor and
## open doors, never a wall, a closed door or someone's tile. Returns why it can't, or "".
func walk_to(to: Vector2i) -> String:
	if combat.active:
		return "Not during a fight"
	if not automap.is_seen(to) or map.blocks_move(to):
		return "You can't walk there"
	var came := {party.pos: party.pos}
	var queue: Array[Vector2i] = [party.pos]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		if p == to:
			auto_path.clear()
			while p != party.pos:
				auto_path.push_front(p)
				p = came[p]
			_walk_seen.clear()
			for vm in visible_monsters():
				_walk_seen[vm] = true
			return ""
		for d in FloorMap.DIRS:
			var q: Vector2i = p + d
			if came.has(q) or not automap.is_seen(q) or map.blocks_move(q) or party.occupied.has(q) \
					or (map.traps.has(q) and bool(map.traps[q]["found"]) and bool(map.traps[q]["armed"])):   # around found traps
				continue
			came[q] = p
			queue.append(q)
	return "No known way there"


## A walk's next step or turn, when the party is ready (MOV-10). It stops when a fight starts, when a
## monster comes into sight, at a trap the party spots, or when the way is blocked.
func _tick_walk() -> void:
	if auto_path.is_empty() or party.busy > 0.0:
		return
	if combat.active or resting > 0.0 or not dialog.is_empty():
		auto_path.clear()
		return
	for vm in visible_monsters():   # a threat appears: any monster not in sight when the walk began
		if not _walk_seen.has(vm):
			auto_path.clear()
			add_message("You stop: something's out there.")
			return
	if auto_path[0] == party.pos:
		auto_path.pop_front()
		if auto_path.is_empty():
			return
	var next: Vector2i = auto_path[0]
	var d := FloorMap.DIRS.find(next - party.pos)
	if d < 0:
		auto_path.clear()
		return
	var m := PartyMover.Move.FORWARD
	if d == (party.facing + 1) % 4:
		m = PartyMover.Move.TURN_RIGHT
	elif d != party.facing:
		m = PartyMover.Move.TURN_LEFT
	if not _move(m):
		auto_path.clear()
		add_message("The way is blocked.")


## Moves member `from` to place `to` in the party (PTY-06): their card, keys 1–5, pack and gear go with
## them. Dropped on a member of the other row, they join that row. Not during a fight. Returns why not,
## or "".
func reorder(from: int, to: int) -> String:
	if combat.active:
		return "Not during a fight"
	var n := combat.members.size()
	if from < 0 or to < 0 or from >= n or to >= n:
		return "No one there"
	if from == to:
		return ""   # nothing moves
	if combat.members[to].row != combat.members[from].row:
		combat.members[from].row = combat.members[to].row
	for list: Array in [campaign.members, campaign.orders, campaign.base, inventory.packs, inventory.worn, inventory.classes]:
		var v: Variant = list[from]
		list.remove_at(from)
		list.insert(to, v)
	combat.queued.clear()
	combat.get_actions().item_choice.clear()
	combat.get_actions().cd_total.clear()
	combat.out_of_ammo.clear()
	refresh_gear()
	return ""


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
	var tile := map.get_tile(party.pos)
	if tile != FloorMap.Tile.STAIRS_DOWN and tile != FloorMap.Tile.STAIRS_UP:
		travel = 0   # a step buffered on the stairs took the party off them again
	if party.pos != _checked_pos:
		_checked_pos = party.pos
		sounds.append("step")
		for h in combat.alive_members():   # Bleeding: the damage doubles on a tile the bleeder moves onto (GDD §8.4)
			if Status.has(h.fx, "bleeding"):
				var extra := 0.0
				for s: Array in h.fx["bleeding"]["stacks"]:
					extra += float(s[1]) * 0.5
				combat.damage_member(h, Status.absorb(h.fx, extra))
		_check_traps()
		_inspect_mark()
		pick_up()


## Puts a loot pile on tile p (tests and tools; create() rolls the floor's own).
func add_loot(p: Vector2i, entries: Array) -> void:
	var items_copy: Array = []
	for e: Dictionary in entries:
		items_copy.append({"id": String(e["id"]), "count": int(e.get("count", 1)), "rarity": int(e.get("rarity", 0))})
	loot.append({"pos": p, "items": items_copy})
	loot_revision += 1


## The loot pile on tile p with something in it, or {}.
func loot_at(p: Vector2i) -> Dictionary:
	for pile in loot:
		if pile["pos"] == p and not (pile["items"] as Array).is_empty():
			return pile
	return {}


## Picks up the pile on the party's tile, if any (walking over it, Q-99): each item goes to the first
## pack in party order with room for it that stays within the weight limit, stacks first, else the
## first pack with room (MOV-11); equipment no pack can take goes to the shared slots out of combat
## (INV-01). Whatever doesn't fit stays in the pile.
func pick_up() -> void:
	var pile := loot_at(party.pos)
	if pile.is_empty():
		return
	var found: Array[String] = []
	var collected: Array[String] = []
	var left_names: Array[String] = []
	var left: Array = []
	var limit := inventory.weight_limit()
	for e: Dictionary in pile["items"]:
		var id := String(e["id"])
		var rarity := int(e["rarity"])
		var rest := int(e["count"])
		if id == GOLD:   # gold goes to the party's purse, whatever the packs hold (ECO-01, UI-10)
			inventory.gold += rest
			found.append("%d gold" % rest)
			continue
		var w := items.weight(id)
		var order: Array = range(inventory.packs.size())
		if items.kind(id) == "ammo":   # ammunition goes to whoever shoots it, the one with fewest rounds first (INV-10)
			var shooters: Array = order.filter(func(i: int) -> bool: return combat.members[i].ammo == id)
			while rest > 0 and not shooters.is_empty():
				shooters.sort_custom(func(a: int, b: int) -> bool: return combat.ammo_count(a) < combat.ammo_count(b))
				var i: int = shooters[0]
				if inventory.weight(i) + w > limit + 1e-9 or inventory.add(i, id, 1, rarity) > 0:
					shooters.remove_at(0)   # full, or at the weight limit: the others take the rest
				else:
					rest -= 1
			order.sort_custom(func(a: int, b: int) -> bool:
				var ua := combat.members[a].ammo == id
				var ub := combat.members[b].ammo == id
				return ua and not ub or (ua == ub and a < b))
		for i: int in order:   # first, packs that stay within the weight limit
			if rest <= 0:
				break
			var fits := rest if w <= 0.0 else mini(rest, floori((limit - inventory.weight(i)) / w + 1e-9))
			if fits > 0:
				rest -= fits - inventory.add(i, id, fits, rarity)
		for i: int in order:   # then any pack with room
			if rest <= 0:
				break
			rest = inventory.add(i, id, rest, rarity)
		while rest > 0 and not combat.active and inventory.add_shared(id, rarity):
			rest -= 1
		var got := int(e["count"]) - rest
		if got > 0:
			found.append(_count_name(id, rarity, got))
			collected.append(id)
		if rest > 0:
			left.append({"id": id, "count": rest, "rarity": rarity})
			left_names.append(_count_name(id, rarity, rest))
	pile["items"] = left
	loot_revision += 1
	if not found.is_empty():
		sounds.append("pickup")
		add_message("Found: %s." % ", ".join(found))
		_item_result("")
	for id in collected:   # QST-01: a collect step
		campaign.quests.event("collect", id)
	_quest_news()
	if not left_names.is_empty():
		add_message("Left behind (packs full): %s." % ", ".join(left_names))


# --- The floor's changes and saved state (Q-40, SAV-01, SAV-02) ------------------------------------

## This floor's changes on top of its seed, for the campaign to keep when the party leaves: tiles that
## differ from the generated ones (doors), the explored map, each spawned monster (dead, or its
## state), and the loot piles. Monsters that weren't spawned by the floor (none yet) aren't kept.
func floor_state() -> Dictionary:
	var tiles: Array = []
	if _generated.size() == map.tiles.size():
		for i in map.tiles.size():
			if map.tiles[i] != _generated[i]:
				tiles.append([i, map.tiles[i]])
	var mons: Array = []
	for m in combat.monsters:
		if m.spawn >= 0:
			mons.append({"spawn": m.spawn, "dead": not m.alive(), "state": SaveGame.monster_to_dict(m)})
	return {"tiles": tiles, "seen": automap.seen.duplicate(), "monsters": mons, "loot": loot.duplicate(true),
		"reserve": equipment_reserve.duplicate(true), "food_owed": food_owed, "kill_rate": kill_rate,
		"drop_rng": [drop_rng.seed, drop_rng.state], "ammo_rates": ammo_rates.duplicate(),
		"ammo_owed": ammo_owed.duplicate(), "doors": map.door_state.duplicate(true), "traps": map.traps.duplicate(true),
		"trap_rng": [trap_rng.seed, trap_rng.state], "objects": map.objects.duplicate(true)}


## Puts a floor's kept changes back on the freshly generated floor (floor_state()). Monsters that were
## chasing the party when it left have lost it, unless `keep_alert` (a loaded save, mid-fight).
func apply_floor_state(state: Dictionary, keep_alert := false) -> void:
	for t: Array in state.get("tiles", []):
		var i := int(t[0])
		@warning_ignore("integer_division")
		map.set_tile(Vector2i(i % map.width, i / map.width), int(t[1]))
	if state.has("objects"):   # quest objects used (flames lit, clues seen)
		map.objects = (state["objects"] as Dictionary).duplicate(true)
	if state.has("doors"):   # TIL-02..04: locks broken, traps found or spent
		map.door_state = (state["doors"] as Dictionary).duplicate(true)
		map.traps = (state["traps"] as Dictionary).duplicate(true)
		trap_rng.seed = int(state["trap_rng"][0])
		trap_rng.state = int(state["trap_rng"][1])
	var seen: PackedByteArray = state.get("seen", PackedByteArray())
	if seen.size() == automap.seen.size():
		automap.seen = seen.duplicate()
	var by_spawn := {}
	for e: Dictionary in state.get("monsters", []):
		by_spawn[int(e["spawn"])] = e
	for m in combat.monsters:
		var e: Dictionary = by_spawn.get(m.spawn, {})
		if e.is_empty():
			continue
		SaveGame.monster_from_dict(m, e["state"])
		if bool(e["dead"]):
			m.stats.hp = 0.0
			m.dead_counted = true   # its death and drops are already counted
		if not keep_alert:
			m.alerted = false
			m.lost_s = 0.0
	combat.update_occupancy()
	loot.clear()
	for pile: Dictionary in state.get("loot", []):
		loot.append(pile.duplicate(true))
	loot_revision += 1
	equipment_reserve = (state.get("reserve", []) as Array).duplicate(true)
	food_owed = float(state.get("food_owed", 0.0))
	if state.has("kill_rate"):
		kill_rate = float(state["kill_rate"])
		var r: Array = state.get("drop_rng", [0, 0])
		drop_rng.seed = int(r[0])
		drop_rng.state = int(r[1])
		ammo_rates = (state.get("ammo_rates", {}) as Dictionary).duplicate()
	else:   # a floor kept before monster drops existed: start them now
		_start_drops()
	ammo_owed = (state.get("ammo_owed", {}) as Dictionary).duplicate()


func _count_name(id: String, rarity: int, n: int) -> String:
	var name := items.display_name(id, rarity)
	return name if n == 1 else "%s ×%d" % [name, n]


func _drain_events() -> void:
	for e in party.events:
		if e["type"] == "bump_creature" and e["pos"] == recruit_pos:   # PTY-04: a survivor asks to join
			recruit_met = true
			add_message("A survivor asks to join you.")
			continue
		add_message(String(e["text"]))
		match String(e["type"]):
			"bump_creature":   # bumping into a monster starts combat (CMB-02)
				combat.alert(combat.monster_at(e["pos"]))
			"stairs", "stairs_up":   # MOV-09: to the next floor or back, once the step has played
				var dir := 1 if e["type"] == "stairs" else -1
				if combat.active:   # no leaving a fight by the stairs (Q-102)
					add_message("The stairs can't be taken in a fight.")
				elif floor_num + dir >= 1 and floor_num + dir <= dungeon.floor_count():
					travel = dir
	party.events.clear()
	for text in combat.messages:
		add_message(text)
	combat.messages.clear()
	sounds.append_array(combat.sounds)
	combat.sounds.clear()
	drop_pending()


## Rolls the drops of monsters that died since the last look (GridCombat.deaths). A save calls it first,
## so no death is saved without its drops.
func drop_pending() -> void:
	while not combat.deaths.is_empty():
		var m: FloorMonster = combat.deaths.pop_front()
		_award_xp(m)
		_drop_for(m)
		campaign.quests.event("defeat", m.id)   # QST-01
		_quest_news()


## A kill's XP (PRG-01): the monster's (Progression.kill_xp), split among the conscious members. Each one
## who passes their next level levels up (PRG-02), keeping their share of HP and Mana, Faith or Ki.
func _award_xp(m: FloorMonster) -> void:
	var alive := combat.alive_members()
	if alive.is_empty():
		return
	var share := Progression.kill_xp(balance, floor_num, m.stats.tier) / alive.size()
	for h: CombatSim.Hero in alive:
		var was_trained := Progression.ult_rank(balance, h) > 0
		if Progression.gain_xp(balance, h, share) > 0:
			rederive(combat.members.find(h))
			add_message("%s reaches level %d." % [_who(h), h.level])
			if h.free_points > 0:
				add_message("%s has a stat point to place (C)." % _who(h))
		if not was_trained and Progression.ult_rank(balance, h) > 0:
			add_message("%s has mastered %s." % [_who(h), String(combat.get_actions().kit(h, "ultimate").get("name", "an ultimate"))])


## Sets member i's stats again from their level and scores (Progression.derive), then their gear, keeping
## their share of HP, Mana, Faith or Ki and Stamina.
func rederive(i: int) -> void:
	var h := combat.members[i]
	var hp_share := h.hp / h.max_hp if h.max_hp > 0.0 else 1.0
	var res_share := h.res / h.pool_max if h.pool_max > 0.0 else 1.0
	var st_share := h.stamina / h.stamina_max if h.stamina_max > 0.0 else 1.0
	Progression.derive(balance, h)
	_base[i] = Gear.base_of(h)
	gear.apply(h, inventory.worn[i], _base[i])
	h.hp = hp_share * h.max_hp
	h.res = res_share * h.pool_max
	h.stamina = st_share * h.stamina_max


## Places one of member i's free stat points in attribute `a` (PRG-02). Returns why it can't, or "".
func place_point(i: int, a: String) -> String:
	var h := combat.members[i]
	var why := Progression.spend_block(balance, h, a)
	if why != "":
		return why
	Progression.spend_point(balance, h, a)
	rederive(i)
	return ""


func _who(h: CombatSim.Hero) -> String:
	return h.name if h.name != "" else "The " + h.cls


## What a dead monster drops (MON-02, bestiary.md loot, Q-101), in a pile on its tile:
## - its share of the kill food (40% of the floor's food, by tier): the satiety it earns is owed, and
##   found food the owed satiety covers drops (a random one each time, while one fits); when the floor's
##   last monster dies, what's still owed drops as the smallest found food;
## - each `loot` entry of its record (data/monsters.json) by its chance: a family part, its act's essence,
##   a gold purse (LootBudget.gold_purse), the bestiary's ammunition;
## - each ranged user's share of the floor's dropped rounds (INV-10), whole rounds as they're owed;
## - for a monster with an "equipment" chance, one of the pieces held back for the floor's monsters at
##   that chance, and all that's left when the last such monster dies, so the floor's 6 are always found.
func _drop_for(m: FloorMonster) -> void:
	var rec: Dictionary = dungeon.monsters.get(m.id, {})
	var entries: Array = []
	if m.spawn >= 0 and String(map.spawns[m.spawn].get("drops", "")) != "":   # a quest monster's prize (QST-08)
		var prize := String(map.spawns[m.spawn]["drops"])
		entries.append({"id": prize, "count": 1, "rarity": int(items.item(prize).get("rarity", 0))})
	food_owed += float(balance.tier(m.stats.tier)["hp"]) * kill_rate
	var foods := LootGenerator.found_foods(items, balance, floor_num)
	while true:
		var fits := foods.filter(func(id: String) -> bool: return float(items.item(id)["satiety"]) <= food_owed + 1e-9)
		if fits.is_empty():
			break
		var food: String = fits[drop_rng.randi_range(0, fits.size() - 1)]
		food_owed -= float(items.item(food)["satiety"])
		_add_entry(entries, {"id": food, "count": 1, "rarity": 0})
	var last := not combat.monsters.any(func(o: FloorMonster) -> bool: return o.alive() or combat.deaths.has(o))
	if last and food_owed > 1e-9 and not foods.is_empty():   # the floor's last kill pays what's still owed
		var smallest := foods[0]
		for id in foods:
			if float(items.item(id)["satiety"]) < float(items.item(smallest)["satiety"]):
				smallest = id
		_add_entry(entries, {"id": smallest, "count": 1, "rarity": 0})
		food_owed = 0.0
	for ammo: String in ammo_rates:   # the ranged users' rounds (INV-10): whole rounds as they're owed
		var owed := float(ammo_owed.get(ammo, 0.0)) + float(balance.tier(m.stats.tier)["hp"]) * float(ammo_rates[ammo])
		var n := ceili(owed - 1e-9) if last else floori(owed + 1e-9)
		if n > 0:
			_add_entry(entries, {"id": ammo, "count": n, "rarity": 0})
		ammo_owed[ammo] = maxf(0.0, owed - n)
	var equipment_chance := 0.0
	for e: Dictionary in rec.get("loot", []):
		var chance := float(e["chance"])
		match String(e["what"]):
			"item":
				if drop_rng.randf() < chance:
					entries.append({"id": String(e["id"]), "count": 1, "rarity": 0})
			"essence":
				var essence := _essence_for(String(rec.get("act", "I")))
				if drop_rng.randf() < chance and essence != "":
					entries.append({"id": essence, "count": 1, "rarity": 0})
			"gold":
				if drop_rng.randf() < chance:
					entries.append({"id": GOLD, "count": LootBudget.gold_purse(balance, String(e["size"]), floor_num), "rarity": 0})
			"equipment":
				equipment_chance = chance
			"ammo":   # bestiary: "5-10 Nails or Arrows": what the party shoots, else Arrows
				if drop_rng.randf() < chance:
					var kind := "arrows"
					for h in combat.members:
						if h.ammo in ["nails", "arrows"]:
							kind = h.ammo
							break
					var rr: Array = e["rounds"]
					_add_entry(entries, {"id": kind, "count": drop_rng.randi_range(int(rr[0]), int(rr[1])), "rarity": 0})
	var pieces: Array = []
	if equipment_chance > 0.0 and not equipment_reserve.is_empty():
		var others := combat.monsters.any(func(o: FloorMonster) -> bool:   # still alive, or dead but not yet rolled
			return (o.alive() or combat.deaths.has(o)) \
				and dungeon.monsters.get(o.id, {}).get("loot", []).any(func(e): return e["what"] == "equipment"))
		if not others:
			pieces.append_array(equipment_reserve)
			equipment_reserve.clear()
		elif drop_rng.randf() < equipment_chance:
			pieces.append(equipment_reserve.pop_front())
	var gen := LootGenerator.new()
	gen.db = items
	gen.data = balance
	for piece: Dictionary in pieces:   # a ranged weapon comes with its rounds (GDD §11.2b)
		entries.append(piece)
		var rounds := gen.weapon_rounds(String(piece["id"]), drop_rng)
		if not rounds.is_empty():
			_add_entry(entries, rounds)
	if not entries.is_empty():
		_drop_pile(m.pos, entries)


## Adds an entry to a drop, joining one of the same item and rarity.
static func _add_entry(entries: Array, e: Dictionary) -> void:
	for have: Dictionary in entries:
		if have["id"] == e["id"] and have["rarity"] == e["rarity"]:
			have["count"] = int(have["count"]) + int(e["count"])
			return
	entries.append(e)


## The essence a tier-4 monster of an act drops (data/items.json essences list their acts).
func _essence_for(act: String) -> String:
	for id: String in items.items:
		var it := items.item(id)
		if String(it.get("material", "")) == "essence" and act in it.get("acts", []):
			return id
	return ""


## Puts entries on tile p: into the pile already there (even an emptied one), else a new pile.
func _drop_pile(p: Vector2i, entries: Array) -> void:
	for pile in loot:
		if pile["pos"] == p:
			var items_there: Array = pile["items"]
			for e: Dictionary in entries:
				var merged := false
				for have: Dictionary in items_there:
					if have["id"] == e["id"] and have["rarity"] == e["rarity"]:
						have["count"] = int(have["count"]) + int(e["count"])
						merged = true
						break
				if not merged:
					items_there.append(e.duplicate())
			loot_revision += 1
			return
	loot.append({"pos": p, "items": entries.duplicate(true)})
	loot_revision += 1

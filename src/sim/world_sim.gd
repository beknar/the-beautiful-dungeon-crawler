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
var items: ItemDB
var inventory: Inventory
var gear: Gear
var messages: Array[String] = []   # every message, oldest first; the HUD shows the last 10 (UI-04)
## The floor's loot piles (ITM-05): {"pos": Vector2i, "items": [{"id", "count", "rarity"}]}. A pile
## the party has emptied stays with no items. Part of the floor's changes until saving exists (SAV-02).
var loot: Array[Dictionary] = []
var loot_revision := 0   # goes up whenever a pile changes, for views
var _base: Array[Dictionary] = []  # each member's stats before gear (Gear.base_of)
var _checked_pos := Vector2i(-1, -1)   # the tile last checked for loot, so a pile is picked up once per visit

const COMBAT_SALT := 0x5bd1e995
const LOOT_SALT := 0x2c1b3c6d


static func create(p_floor: int, campaign_seed: int, p_dungeon: DungeonData, p_balance: BalanceData) -> WorldSim:
	var w := WorldSim.new()
	w.dungeon = p_dungeon
	w.balance = p_balance
	w.floor_num = p_floor
	w.map = FloorGenerator.generate(p_floor, FloorGenerator.floor_seed(campaign_seed, p_floor), p_dungeon)
	w._setup(FloorGenerator.floor_seed(campaign_seed ^ COMBAT_SALT, p_floor))
	for s in w.map.spawns:
		w.add_monster(String(s["monster"]), s["pos"])
	# Loot depends on the party, so it's rolled here with its own RNG, not by the floor generator (ITM-05).
	var loot_rng := RandomNumberGenerator.new()
	loot_rng.seed = FloorGenerator.floor_seed(campaign_seed ^ LOOT_SALT, p_floor)
	w.loot = LootGenerator.generate(w.map, p_floor, p_dungeon.is_boss_floor(p_floor), w.combat.members,
			w.inventory, w.items, p_balance, loot_rng)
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
	for cls in dungeon.party["members"]:
		var h := maker.make_hero(String(cls), combat.level)
		combat.members.append(h)
		combat.orders.append(GridCombat.ORDER_ATTACK)
		_base.append(Gear.base_of(h))
	items = ItemDB.load_from()
	inventory = Inventory.new(items, dungeon.party["members"])
	inventory.gold = int(dungeon.party.get("gold", 0))
	var loadout: Dictionary = dungeon.party.get("loadout", {})
	for i in combat.members.size():   # the starting gear and pack (data/party.json)
		var kit: Dictionary = loadout.get(combat.members[i].cls, {})
		var worn: Dictionary = kit.get("worn", {})
		for slot: String in worn:
			var why := inventory.equip_new(i, String(worn[slot]), slot)
			if why != "":
				push_error("party.json: %s can't wear %s: %s" % [combat.members[i].cls, worn[slot], why])
		for entry: Array in kit.get("pack", []):
			inventory.add(i, String(entry[0]), int(entry[1]))
	combat.inventory = inventory
	gear = Gear.new(items, balance, combat.get_actions().data)
	refresh_gear()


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
	if fighting and not combat.active:   # the shared slots are usable again: retry a pile left behind
		pick_up()
	update_encumbrance()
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
	if party.pos != _checked_pos:
		_checked_pos = party.pos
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
	var left_names: Array[String] = []
	var left: Array = []
	var limit := inventory.weight_limit()
	for e: Dictionary in pile["items"]:
		var id := String(e["id"])
		var rarity := int(e["rarity"])
		var rest := int(e["count"])
		var w := items.weight(id)
		for i in inventory.packs.size():   # first, packs that stay within the weight limit
			if rest <= 0:
				break
			var fits := rest if w <= 0.0 else mini(rest, floori((limit - inventory.weight(i)) / w + 1e-9))
			if fits > 0:
				rest -= fits - inventory.add(i, id, fits, rarity)
		for i in inventory.packs.size():   # then any pack with room
			if rest <= 0:
				break
			rest = inventory.add(i, id, rest, rarity)
		while rest > 0 and not combat.active and inventory.add_shared(id, rarity):
			rest -= 1
		var got := int(e["count"]) - rest
		if got > 0:
			found.append(_count_name(id, rarity, got))
		if rest > 0:
			left.append({"id": id, "count": rest, "rarity": rarity})
			left_names.append(_count_name(id, rarity, rest))
	pile["items"] = left
	loot_revision += 1
	if not found.is_empty():
		add_message("Found: %s." % ", ".join(found))
		_item_result("")
	if not left_names.is_empty():
		add_message("Left behind (packs full): %s." % ", ".join(left_names))


func _count_name(id: String, rarity: int, n: int) -> String:
	var name := items.display_name(id, rarity)
	return name if n == 1 else "%s ×%d" % [name, n]


func _drain_events() -> void:
	for e in party.events:
		add_message(String(e["text"]))
		if e["type"] == "bump_creature":   # bumping into a monster starts combat (CMB-02)
			combat.alert(combat.monster_at(e["pos"]))
	party.events.clear()
	for text in combat.messages:
		add_message(text)
	combat.messages.clear()

class_name SaveGame
extends RefCounted
## Save games (SAV-01..03, Q-39, Q-40): the whole campaign at any moment, even paused mid-fight. A
## save holds the campaign seed, the party (heroes, orders, inventory, gold), the message log, every
## visited floor's changes (Campaign.floors), and the current floor's live state: where the party
## stands, the clock, combat, and the combat RNG's state, so a loaded game plays on exactly as the
## saved one would have (NFR-DET-01). Floors themselves come back from their seeds.
##
## Files are JSON in user://saves: three manual slots and an autosave written on every floor change.
## Each holds a readable header and the save itself in Godot's binary variant format (base64), which
## keeps whole numbers, floats, vectors and byte arrays exactly, read without allowing objects.
## `version` lets older saves be recognised (SAV-03).

const VERSION := 3   # 3: floors hold quest rooms (2026-12-03); 2: the simulation's fights, doors and traps. Older floors would regenerate differently
const DIR := "user://saves"
const SLOTS := 3   # manual slots 1-3; slot 0 is the autosave
const MESSAGES_KEPT := 200


## The file for a slot: 0 is the autosave, 1-3 the manual slots.
static func slot_path(dir: String, slot: int) -> String:
	return dir.path_join("autosave.json" if slot == 0 else "slot_%d.json" % slot)


## The campaign and its current floor, as plain data. Monsters that died since the world last looked
## have their drops rolled first, so no death is saved without them.
static func to_dict(w: WorldSim) -> Dictionary:
	w.drop_pending()
	var c := w.campaign
	var heroes: Array = []
	for h in c.members:
		heroes.append(props(h))
	var acts := w.combat.get_actions()
	return {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"floor": w.floor_num,
		"play_s": w.clock.time(),
		"seed": c.seed,
		"level": c.level,
		"heroes": heroes,
		"orders": c.orders.duplicate(),
		"base": c.base.duplicate(true),
		"inventory": inventory_to_dict(c.inventory),
		"messages": _log(w).slice(maxi(0, _log(w).size() - MESSAGES_KEPT)),
		"floors": c.floors.duplicate(true),
		"recruited": c.recruited.duplicate(),
		"torch_left": c.torch_left,
		"quests": c.quests.to_dict(),
		"world": {
			"floor_state": w.floor_state(),
			"party": {"pos": w.party.pos, "facing": w.party.facing, "busy": w.party.busy,
				"from_pos": w.party.from_pos, "from_facing": w.party.from_facing,
				"buffered": w.party.buffered, "step_s": w.party.step_s},
			"clock": {"ticks": w.clock.ticks, "acc": w.clock._acc, "paused": w.clock.paused},
			"light_radius": w.light_radius,
			"combat": {"active": w.combat.active, "game_over": w.combat.game_over,
				"queued": w.combat.queued.duplicate(), "flee_grace": w.combat.flee_grace,
				"rng_seed": w.combat.rng.seed, "rng_state": w.combat.rng.state,
				"cd_total": acts.cd_total.duplicate(), "item_choice": acts.item_choice.duplicate()},
			"checked_pos": w._checked_pos,
			"travel": w.travel,
			"resting": w.resting,
			"fight_kind": w.combat.fight_kind,
			"dialog": w.dialog.duplicate(true),
		},
	}


## The message log with what combat said since the last tick, not yet copied into it.
static func _log(w: WorldSim) -> Array[String]:
	var out := w.campaign.messages.duplicate()
	out.append_array(w.combat.messages)
	return out


const _KEYS := {"floor": TYPE_INT, "seed": TYPE_INT, "level": TYPE_INT, "heroes": TYPE_ARRAY,
	"orders": TYPE_ARRAY, "base": TYPE_ARRAY, "inventory": TYPE_DICTIONARY, "messages": TYPE_ARRAY,
	"floors": TYPE_DICTIONARY, "world": TYPE_DICTIONARY}
const _WORLD_KEYS := {"floor_state": TYPE_DICTIONARY, "party": TYPE_DICTIONARY, "clock": TYPE_DICTIONARY,
	"combat": TYPE_DICTIONARY, "light_radius": TYPE_INT, "checked_pos": TYPE_VECTOR2I, "travel": TYPE_INT}


## Why a save can't be loaded, or "".
static func check(d: Dictionary) -> String:
	if d.is_empty():
		return "No saved game there"
	if not d.get("version") is int or int(d["version"]) != VERSION:
		return "That save is from another version of the game (%s)" % str(d.get("version", "?"))
	for k: String in _KEYS:
		if typeof(d.get(k)) != _KEYS[k]:
			return "That save is damaged (%s)" % k
	for k: String in _WORLD_KEYS:
		if typeof(d["world"].get(k)) != _WORLD_KEYS[k]:
			return "That save is damaged (world/%s)" % k
	return ""


## The world a save holds, ready to play on, or null (check() says why).
static func load_world(d: Dictionary, dungeon: DungeonData, balance: BalanceData) -> WorldSim:
	if check(d) != "":
		return null
	var c := Campaign.new()
	c.dungeon = dungeon
	c.balance = balance
	c.items = ItemDB.load_from()
	c.seed = int(d["seed"])
	c.level = int(d["level"])
	for hd: Dictionary in d["heroes"]:
		var h := CombatSim.Hero.new()
		apply_props(h, hd)
		if not hd.has("dex_mod"):   # saved before ranged attacks: work it out from the class
			h.dex_mod = CampaignSim.dex_mod_of(balance, h.cls, h.key_mod)
		Progression.restore(balance, h)   # saved before attributes: the class's scores at its level
		Survival.restore(balance, h)      # saved before hunger: the starting satiety
		c.members.append(h)
	c.orders.assign(d["orders"])
	c.base.assign(d["base"])
	c.inventory = inventory_from_dict(d["inventory"], c.items)
	c.messages.assign(d["messages"])
	c.floors = (d["floors"] as Dictionary).duplicate(true)
	c.recruited.assign(d.get("recruited", []))
	c.torch_left = float(d.get("torch_left", c.items.item("torch")["burn_s"]))   # older saves: a fresh torch
	c.quests = Quests.new(dungeon.quests)
	c.quests.from_dict(d.get("quests", {}))
	var wd: Dictionary = d["world"]
	var f := int(d["floor"])
	c.ticks = int(wd["clock"]["ticks"])
	var kept: Variant = c.floors.get(f)   # what the campaign kept of this floor from an earlier visit
	c.floors[f] = wd["floor_state"]        # entered with its changes as saved
	var w := c.enter(f, "start", true)
	if kept == null:
		c.floors.erase(f)
	else:
		c.floors[f] = kept
	var p: Dictionary = wd["party"]
	w.party.pos = p["pos"]
	w.party.facing = int(p["facing"])
	w.party.busy = float(p["busy"])
	w.party.from_pos = p["from_pos"]
	w.party.from_facing = int(p["from_facing"])
	w.party.buffered = int(p["buffered"])
	w.party.step_s = float(p["step_s"])
	w.clock._acc = float(wd["clock"]["acc"])
	w.clock.paused = bool(wd["clock"]["paused"])
	w.light_radius = int(wd["light_radius"])
	w.combat.light_radius = w.light_radius
	w.automap.seen = (wd["floor_state"]["seen"] as PackedByteArray).duplicate()   # as saved, not as revealed on entry
	var cb: Dictionary = wd["combat"]
	w.combat.active = bool(cb["active"])
	w.combat.game_over = bool(cb["game_over"])
	w.combat.queued = (cb["queued"] as Dictionary).duplicate()
	w.combat.flee_grace = float(cb["flee_grace"])
	w.combat.rng.seed = int(cb["rng_seed"])
	w.combat.rng.state = int(cb["rng_state"])
	var acts := w.combat.get_actions()
	acts.cd_total = (cb["cd_total"] as Dictionary).duplicate()
	acts.item_choice = (cb["item_choice"] as Dictionary).duplicate()
	w._checked_pos = wd["checked_pos"]
	w.travel = int(wd["travel"])
	w.resting = float(wd.get("resting", 0.0))
	w.dialog = (wd.get("dialog", {}) as Dictionary).duplicate(true)
	w.combat.fight_kind = String(wd.get("fight_kind", "regular" if w.combat.active else ""))
	w.combat.update_occupancy()
	w.update_encumbrance()
	return w


# --- Files -----------------------------------------------------------------------------------

## Writes a save to a temporary file and then moves it over the slot, so a save cut short leaves the
## old one as it was. The file is JSON: a readable header (version, floor, play time, date) and the
## whole save as `data`, Godot's binary variant format in base64, which keeps every number exactly.
static func write(path: String, d: Dictionary) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var file := {"version": d.get("version"), "floor": d.get("floor"), "play_s": d.get("play_s"),
		"saved_at": d.get("saved_at"), "data": Marshalls.raw_to_base64(var_to_bytes(d))}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(file, "\t"))
	f.close()
	err = f.get_error()
	if err != OK:
		return err
	return DirAccess.rename_absolute(tmp, path)


## The save at path, or {} if there's none or it can't be read.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:   # cut short or not a save
		return {}
	var data: Variant = (json.data as Dictionary).get("data")
	if not data is String:
		return {}
	var raw := Marshalls.base64_to_raw(data)
	if raw.is_empty():
		return {}
	var d: Variant = bytes_to_var(raw)   # objects aren't allowed
	return d if d is Dictionary else {}


## One line about a slot for the Save and Load lists: "Floor 3 · 12:05 · 2026-12-02 14:31", or "Empty".
static func describe(dir: String, slot: int) -> String:
	if not FileAccess.file_exists(slot_path(dir, slot)):
		return "Empty"
	var d := read(slot_path(dir, slot))
	if check(d) != "":
		return "Unreadable save"
	var s := int(float(d.get("play_s", 0.0)))
	@warning_ignore("integer_division")
	var time := "%d:%02d" % [s / 60, s % 60]
	return "Floor %d · %s · %s" % [int(d["floor"]), time, String(d.get("saved_at", "")).replace("T", " ").left(16)]


# --- Parts ---------------------------------------------------------------------------------

## An object's script variables that aren't objects (a hero, a monster), copied.
static func props(o: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(p["type"]) != TYPE_OBJECT:
			var v: Variant = o.get(p["name"])
			out[p["name"]] = v.duplicate(true) if v is Array or v is Dictionary else v
	return out


static func apply_props(o: Object, d: Dictionary) -> void:
	for k: String in d:
		if k in o:
			var v: Variant = d[k]
			o.set(k, v.duplicate(true) if v is Array or v is Dictionary else v)


static func monster_to_dict(m: FloorMonster) -> Dictionary:
	return {"floor_monster": props(m), "stats": props(m.stats)}


static func monster_from_dict(m: FloorMonster, d: Dictionary) -> void:
	apply_props(m, d["floor_monster"])
	apply_props(m.stats, d["stats"])


static func inventory_to_dict(inv: Inventory) -> Dictionary:
	var packs: Array = []
	for pack: Array in inv.packs:
		packs.append(pack.map(_stack_to))
	var worn: Array = []
	for w: Dictionary in inv.worn:
		var slots := {}
		for slot: String in w:
			slots[slot] = _stack_to(w[slot])
		worn.append(slots)
	return {"classes": inv.classes.duplicate(), "gold": inv.gold, "packs": packs, "worn": worn,
		"shared": inv.shared.map(_stack_to)}


static func inventory_from_dict(d: Dictionary, db: ItemDB) -> Inventory:
	var inv := Inventory.new(db, d["classes"])
	inv.gold = int(d["gold"])
	for i in inv.packs.size():
		var pack: Array = d["packs"][i]
		for k in pack.size():
			inv.packs[i][k] = _stack_from(pack[k])
		var w: Dictionary = d["worn"][i]
		for slot: String in w:
			inv.worn[i][slot] = _stack_from(w[slot])
	var shared: Array = d["shared"]
	for k in shared.size():
		inv.shared[k] = _stack_from(shared[k])
	return inv


static func _stack_to(s: Variant) -> Variant:
	if s == null:
		return null
	var st: Inventory.Stack = s
	return [st.id, st.count, st.rarity]


static func _stack_from(v: Variant) -> Inventory.Stack:
	if v == null:
		return null
	return Inventory.Stack.new(String(v[0]), int(v[1]), int(v[2]))

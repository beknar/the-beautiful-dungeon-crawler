class_name Quests
extends RefCounted
## The quest log (QST-01, QST-03, QST-04, QST-08; GDD §12): what the party has been asked to do, how far
## it has got, and the choices it made. Quests are data (data/quests.json); each step advances on one
## kind of event (AGENTS.md principle 5): talk, collect, use, inspect, reach, defeat, choice. The
## Campaign owns the log, so it outlives floors and goes into saves (SAV-02).

const PATH := "res://data/quests.json"

var data: Dictionary = {}      # quest id -> record
var state: Dictionary = {}     # quest id -> {state: "active"/"done", step, count, done: [object keys], choice}
var flags: Array[String] = []  # choices that change the ending (QST-03)
var tracked := ""              # the quest the quest list shows open (UI-09)
var messages: Array[String] = []   # what happened, for the world's log
var rewards: Array[Dictionary] = []   # finished quests' rewards waiting for the world to pay: {quest, xp, gold}


static func load_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		push_error("Quests: can't read %s" % PATH)
		return {}
	return parsed["quests"]


func _init(p_data: Dictionary = {}) -> void:
	data = p_data if not p_data.is_empty() else load_data()


func is_active(id: String) -> bool:
	return String(state.get(id, {}).get("state", "")) == "active"


func is_done(id: String) -> bool:
	return String(state.get(id, {}).get("state", "")) == "done"


## Starts quest id (if it isn't already started) and tracks it if nothing else is.
func start(id: String) -> void:
	if state.has(id) or not data.has(id):
		return
	state[id] = {"state": "active", "step": 0, "count": 0, "done": [], "choice": ""}
	messages.append("New quest: %s." % data[id]["name"])
	if tracked == "" or not is_active(tracked):
		tracked = id


## Starts the quests the party takes on just by arriving on floor f: class quests for a class in the party
## (QST-04), and the main quest at the very start.
func arrive(f: int, classes: Array) -> void:
	for id: String in data:
		var q: Dictionary = data[id]
		if q["type"] == "class" and int(q["floor"]) == f and String(q["class"]) in classes:
			start(id)
	if f == 1:
		start("find_a_way_out")


## The step quest id is on, or {} when it's not active.
func step(id: String) -> Dictionary:
	if not is_active(id):
		return {}
	return data[id]["steps"][int(state[id]["step"])]


## Something happened on the floor: `kind` is the step type it can advance ("talk", "collect", "use",
## "inspect", "reach", "defeat"), `what` the object, item or monster id, `key` the object instance (so the
## same flame doesn't count twice). Returns true if a quest moved on.
func event(kind: String, what: String, key := "") -> bool:
	var moved := false
	for id: String in state.keys():
		var s := step(id)
		if s.is_empty() or String(s["type"]) != kind:
			continue
		var target := String(s.get("object", s.get("item", s.get("monster", ""))))
		if target != what:
			continue
		var st: Dictionary = state[id]
		if key != "":
			if key in st["done"]:
				continue
			st["done"].append(key)
		st["count"] = int(st["count"]) + 1
		moved = true
		var need := int(s.get("count", 1))
		if int(st["count"]) < need:
			messages.append("%s: %s (%d / %d)." % [data[id]["name"], s["text"], st["count"], need])
		else:
			_next(id)
	return moved


## The quests a talk to NPC `who` would start: quests it gives that haven't started, on its floor.
func offered_by(who: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in data:
		if String(data[id].get("giver", "")) == who and not state.has(id):
			out.append(id)
	return out


## Records a choice for quest id's choice step (QST-03), and moves on.
func choose(id: String, choice: String) -> String:
	var s := step(id)
	if s.is_empty() or String(s["type"]) != "choice" or not (s["choices"] as Dictionary).has(choice):
		return ""
	var c: Dictionary = s["choices"][choice]
	state[id]["choice"] = choice
	if c.has("flag"):
		flags.append(String(c["flag"]))
	messages.append(String(c["text"]))
	_next(id)
	return String(c["text"])


func _next(id: String) -> void:
	var st: Dictionary = state[id]
	st["step"] = int(st["step"]) + 1
	st["count"] = 0
	var steps: Array = data[id]["steps"]
	if int(st["step"]) >= steps.size():
		st["state"] = "done"
		messages.append("Quest complete: %s." % data[id]["name"])
		rewards.append({"quest": id, "xp": bool(data[id]["reward"].get("xp", false)),
			"gold": String(data[id]["reward"].get("gold", ""))})
		if tracked == id:
			tracked = ""
			for other: String in state:
				if is_active(other):
					tracked = other
					break
	else:
		messages.append("%s: %s." % [data[id]["name"], steps[int(st["step"])]["text"]])


## The quests on floor f that give XP and the party can do (their share of the 20% of a level quests
## give, balance.md §3): a class quest counts only when it started or the class is in the party.
func xp_quests_on(f: int, classes: Array = []) -> int:
	var n := 0
	for id: String in data:
		var q: Dictionary = data[id]
		if int(q["floor"]) != f or not bool(q["reward"].get("xp", false)):
			continue
		if q["type"] == "class" and not state.has(id) and not String(q["class"]) in classes:
			continue
		n += 1
	return n


## The items of active quests that can't be dropped or sold (INV-06): every collect step's item and
## any quest item kind.
func held_items() -> Array[String]:
	var out: Array[String] = []
	for id: String in state:
		if not is_active(id):
			continue
		for s: Dictionary in data[id]["steps"]:
			if s.has("item"):
				out.append(String(s["item"]))
	return out


## The objects the tracked quest's current step is about, for the stars on the map (UI-08).
func tracked_targets() -> Array[String]:
	var s := step(tracked)
	if s.is_empty():
		return []
	return [String(s.get("object", s.get("item", s.get("monster", ""))))]


## The quest log as plain data, for saves.
func to_dict() -> Dictionary:
	return {"state": state.duplicate(true), "flags": flags.duplicate(), "tracked": tracked}


func from_dict(d: Dictionary) -> void:
	state = (d.get("state", {}) as Dictionary).duplicate(true)
	flags.assign(d.get("flags", []))
	tracked = String(d.get("tracked", ""))

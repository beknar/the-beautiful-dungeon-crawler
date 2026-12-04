class_name DungeonData
extends RefCounted
## Read-only access to data/dungeon.json: hand-authored exploration and floor-generation constants
## (GDD §5, §10). Time constants (STEP_CD_S, TURN_S) come from BalanceData.

var constants: Dictionary = {}   # data/dungeon.json
var monsters: Dictionary = {}    # data/monsters.json: id -> record
var party: Dictionary = {}       # data/party.json: the Prototype's test party
var quests: Dictionary = {}      # data/quests.json: quest id -> record (QST-01)


static func load_from(dir: String = "res://data") -> DungeonData:
	var data := DungeonData.new()
	data.constants = _load_json(dir.path_join("dungeon.json"))
	data.monsters = _load_json(dir.path_join("monsters.json"))
	data.party = _load_json(dir.path_join("party.json"))
	if data.constants.is_empty() or data.monsters.is_empty() or data.party.is_empty():
		return null
	data.monsters.erase("_about")
	data.quests = _load_json(dir.path_join("quests.json")).get("quests", {})
	return data


static func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("DungeonData: can't open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DungeonData: %s is not a JSON object" % path)
		return {}
	return parsed


func c(key: String) -> Variant:
	return constants[key]


func floor_name(floor_num: int) -> String:   # GDD §10.2
	return String(_per_floor("FLOOR_NAMES", floor_num))


## How many floors the dungeon has: one name per floor (GDD §10.2).
func floor_count() -> int:
	return (c("FLOOR_NAMES") as Array).size()


## The floor's goal (GDD §10.2), for example "Find the stairs down".
func floor_goal(floor_num: int) -> String:
	return String(_per_floor("FLOOR_GOALS", floor_num))


func _per_floor(key: String, floor_num: int) -> Variant:
	var list: Array = constants[key]
	if floor_num < 1 or floor_num > list.size():
		push_error("DungeonData: no floor %d in %s" % [floor_num, key])
		floor_num = clampi(floor_num, 1, list.size())
	return list[floor_num - 1]


func is_boss_floor(floor_num: int) -> bool:   # DGN-02
	for f in constants["BOSS_FLOORS"]:   # JSON numbers load as floats
		if int(f) == floor_num:
			return true
	return false

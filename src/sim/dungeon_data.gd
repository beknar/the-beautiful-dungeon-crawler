class_name DungeonData
extends RefCounted
## Read-only access to data/dungeon.json: hand-authored exploration and floor-generation constants
## (GDD §5, §10). Time constants (STEP_CD_S, TURN_S) come from BalanceData.

var constants: Dictionary = {}


static func load_from(path: String = "res://data/dungeon.json") -> DungeonData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("DungeonData: can't open %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DungeonData: %s is not a JSON object" % path)
		return null
	var data := DungeonData.new()
	data.constants = parsed
	return data


func c(key: String) -> Variant:
	return constants[key]


func is_boss_floor(floor_num: int) -> bool:   # DGN-02
	for f in constants["BOSS_FLOORS"]:   # JSON numbers load as floats
		if int(f) == floor_num:
			return true
	return false

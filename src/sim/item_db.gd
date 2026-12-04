class_name ItemDB
extends RefCounted
## Every item in the game (data/items.json, generated from GDD §11 by tools/gen_items.py; ITM-03) and
## the rules about where an item may go: stack sizes (INV-02), equipment slots (INV-03), the class gear
## limits (INV-08), two-handed weapons, and the Assassin's off-hand short blade (CMB-16).

const PATH := "res://data/items.json"

var rules: Dictionary
var items: Dictionary


static func load_from(path: String = PATH) -> ItemDB:
	var db := ItemDB.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("ItemDB: can't read %s" % path)
		return db
	db.rules = parsed["rules"]
	db.items = parsed["items"]
	return db


func has(id: String) -> bool:
	return items.has(id)


func item(id: String) -> Dictionary:
	return items.get(id, {})


func kind(id: String) -> String:
	return String(item(id).get("kind", ""))


## The item's name, with its rarity in front when it isn't Common ("Uncommon Dagger").
func display_name(id: String, rarity: int = 0) -> String:
	var n := String(item(id).get("name", id))
	return n if rarity <= 0 else "%s %s" % [rarity_name(rarity), n]


func rarity_name(rarity: int) -> String:
	return String(rules["rarity_names"][clampi(rarity, 0, 4)])


## The per-hit damage bonus of a rarity tier (Q-06): +0, +1, +2, +3, +5.
func rarity_bonus(rarity: int) -> float:
	return float(rules["rarity_bonus"][clampi(rarity, 0, 4)])


func weight(id: String) -> float:
	return float(item(id).get("weight", 0.0))


## How many fit in one slot (INV-02): 30 potions, food, ammunition or scrolls; 60 crafting materials; else 1.
func stack_max(id: String) -> int:
	return int(rules["stack"].get(kind(id), 1))


## Equipment can go in the shared slots and the equipment slots (INV-01); everything else can't.
func is_equipment(id: String) -> bool:
	return String(item(id).get("slot", "")) != ""


func two_handed(id: String) -> bool:
	return int(item(id).get("hands", 1)) == 2


func slots() -> Array:
	return rules["slots"]


func slot_name(slot: String) -> String:
	return String(rules["slot_names"].get(slot, slot))


## Why a character of class `cls` can't put item `id` in equipment slot `slot`, given what they wear
## (`worn`: slot -> item id), or "" if they can. Doesn't check combat (Inventory does).
func equip_block(cls: String, id: String, slot: String, worn: Dictionary = {}) -> String:
	var it := item(id)
	if it.is_empty():
		return "Unknown item"
	var gear: Dictionary = rules["class_gear"].get(cls, {})
	var home := String(it.get("slot", ""))
	if home == "":
		return "Can't be worn"
	var fits := home == slot or (home == "ring" and slot in ["ring_1", "ring_2"])
	var off_blade := slot == "off_hand" and kind(id) == "weapon" and String(it["type"]) == "Short Blade"
	if not fits and not off_blade:
		return "Goes in the %s slot" % slot_name("ring_1" if home == "ring" else home)
	match kind(id):
		"armor":
			if not String(it["armor_class"]) in gear["armor"]:
				return "%s can't wear armor" % _plural(cls) if gear["armor"].is_empty() \
					else "%s can't wear %s armor" % [_plural(cls), it["armor_class"]]
		"shield":
			if gear["shields"].is_empty():
				return "%s can't use shields" % _plural(cls)
			if not String(it["material"]) in gear["shields"]:
				return "%s shields only" % String(gear["shields"][0]).capitalize()
		"unarmed":
			if not bool(gear["unarmed"]):
				return "Martial Artists only"
		"weapon":
			var allowed: Variant = gear["weapons"]
			if allowed is Array and not String(it["type"]) in allowed:
				return "%s can't use %s weapons" % [_plural(cls), String(it["type"]).to_lower()]
			if off_blade and cls != "Assassin":
				return "Only the Assassin fights with two blades"
	if slot == "off_hand" and two_handed(String(worn.get("main_hand", ""))):
		return "Two-handed weapon: Off Hand is locked"
	return ""


## One line about an item, for its details (stats, weight, value).
func describe(id: String, rarity: int = 0) -> String:
	var it := item(id)
	var parts: Array[String] = [display_name(id, rarity)]
	match kind(id):
		"weapon":
			parts.append("%s, 1d%d%s" % [it["type"], int(it["die"]), "" if rarity <= 0 else " +%d" % int(rarity_bonus(rarity))])
			if int(it["hands"]) == 2:
				parts.append("two-handed")
			if String(it["ammo"]) != "":
				parts.append("uses %s" % item(String(it["ammo"])).get("name", ""))
		"unarmed":
			parts.append("%s, +%d per unarmed hit" % [it["type"], int(it["flat"]) + int(rarity_bonus(rarity))])
		"armor":
			parts.append("%s armor, takes %d%% less damage" % [String(it["armor_class"]).capitalize(), roundi(float(it["taken"]) * 100.0)])
		"shield":
			parts.append("%s shield, blocks %d%% while Defending" % [String(it["material"]).capitalize(), roundi(float(it["block"]) * 100.0)])
		"potion":
			if it["restores"] == "speed":   # CMB-12
				parts.append("%d cooldown points for a while" % int(it["points"]))
			else:
				parts.append("restores %d%% of %s" % [roundi(float(it["amount"]) * 100.0), "HP" if it["restores"] == "hp" else "Mana, Faith or Ki"])
		"food":
			parts.append("heals %d%% of HP over %d s" % [roundi(float(it["heal"]) * 100.0), roundi(float(it["heal_s"]))])
		"scroll":
			parts.append("brings an unconscious member back with %d%% HP" % roundi(float(it["revive_hp"]) * 100.0))
		"material":
			parts.append("%s, for crafting" % ("a monster family part" if it["material"] == "family" else "a tier essence"))
		"ring":
			parts.append("+%d%% %s" % [roundi(float(it["bonus"]) * 100.0), {"hp": "max HP", "magic": "max Mana, Faith or Ki", "dex": "DEX"}[it["ring_type"]]])
		"quest":
			parts.append(String(it["purpose"]))
	if it.has("speed") and int(it["speed"]) != 0:
		parts.append("speed %+d" % int(it["speed"]))
	parts.append("weight %s" % _num(weight(id)))
	if float(it.get("value", 0.0)) > 0.0:
		parts.append("value %s" % _num(float(it["value"])))
	return " · ".join(parts)


func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


func _plural(cls: String) -> String:
	return cls + "s"

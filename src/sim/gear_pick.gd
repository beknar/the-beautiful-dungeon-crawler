class_name GearPick
extends RefCounted
## Picks real items the way the balance simulation assumes the party has found them (Q-95, Q-97):
## the armor with the most protection the class can wear, then the weapon (or unarmed gear) with the
## best damage per second worn with that armor, scored as CampaignSim scores gear. Used for floor 1's
## upgrades (LootGenerator) and for the gear a recruit arrives in (PTY-04).

var db: ItemDB
var data: BalanceData


func _init(p_db: ItemDB, p_data: BalanceData) -> void:
	db = p_db
	data = p_data


## The upgrades over `worn` (slot -> Inventory.Stack) for a class, from the items first found on or
## before floor `max_first`, scored at `level`: the better armor, then the better weapon, if any beats
## what's worn.
func upgrades_for(cls: String, worn: Dictionary, level: int, max_first: int) -> Array[String]:
	var out: Array[String] = []
	var ids := {}
	for slot: String in worn:
		ids[slot] = (worn[slot] as Inventory.Stack).id
	var body: Inventory.Stack = worn.get("body")
	var armor_id := body.id if body != null else ""
	var best_taken := float(db.item(armor_id).get("taken", 0.0)) if armor_id != "" else 0.0
	for id: String in first_found(max_first, "armor"):
		if db.equip_block(cls, id, "body", ids) == "" and float(db.item(id)["taken"]) > best_taken:
			best_taken = float(db.item(id)["taken"])
			armor_id = id
	if (body == null and armor_id != "") or (body != null and armor_id != body.id):
		out.append(armor_id)
	var armor_pts := float(db.item(armor_id).get("speed", 0)) if armor_id != "" else 0.0
	var km := float(data.row(level)["key_mod"])
	var best_score := weapon_score(cls, worn, armor_pts, km, level)
	var best_id := ""
	for kind in ["weapon", "unarmed"]:
		for id: String in first_found(max_first, kind):
			if bool(db.item(id).get("ranged", false)) or db.equip_block(cls, id, "main_hand", ids) != "":
				continue
			var with_it := worn.duplicate()   # scored as worn, so twin blades keep their off hand (CMB-16)
			with_it["main_hand"] = Inventory.Stack.new(id)
			var score := weapon_score(cls, with_it, armor_pts, km, level)
			if score > best_score + 1e-9:
				best_score = score
				best_id = id
	if best_id != "":
		out.append(best_id)
	return out


## The gear a class is expected to wear on floor f (Q-97): its starting loadout (data/party.json),
## upgraded from the items first found by max(1, f − LAG_FLOORS), as the simulation assumes. On the
## floors with starting gear (STARTING_GEAR_FLOORS) it's the loadout as it is. slot -> item id.
func expected(cls: String, f: int, loadout: Dictionary) -> Dictionary:
	var worn := {}
	for slot: String in loadout.get("worn", {}):
		worn[slot] = Inventory.Stack.new(String(loadout["worn"][slot]))
	if f > int(data.c("STARTING_GEAR_FLOORS")):
		var cut := maxi(1, f - int(data.c("LAG_FLOORS")))
		for id in upgrades_for(cls, worn, f, cut):
			worn["body" if db.kind(id) == "armor" else "main_hand"] = Inventory.Stack.new(id)
			if db.two_handed(id):   # the simulation doesn't count a shield; a two-hander frees the off hand
				worn.erase("off_hand")
	var out := {}
	for slot: String in worn:
		out[slot] = (worn[slot] as Inventory.Stack).id
	return out


## Damage per second of what's worn in the main hand (and off hand, for twin blades).
func weapon_score(cls: String, worn: Dictionary, armor_pts: float, km: float, level: int) -> float:
	var main: Inventory.Stack = worn.get("main_hand")
	if main == null:
		return ((Rules.unarmed_die(level) + 1) / 2.0 + km) / _cooldown(armor_pts) if cls == "Martial Artist" \
			else (1.0 + km) / _cooldown(armor_pts)
	var score := _one_score(main.id, armor_pts, km, level)
	var off: Inventory.Stack = worn.get("off_hand")
	if off != null and db.kind(off.id) == "weapon" and db.kind(main.id) == "weapon" \
			and String(db.item(main.id)["type"]) == "Short Blade":   # twin blades: the off hand adds its die (CMB-16)
		score += ((int(db.item(off.id)["die"]) + 1) / 2.0) / _cooldown(float(db.item(main.id)["speed"]) + armor_pts)
	return score


func _one_score(id: String, armor_pts: float, km: float, level: int) -> float:
	var it := db.item(id)
	var cd := _cooldown(float(it.get("speed", 0)) + armor_pts)
	if db.kind(id) == "unarmed":
		return ((Rules.unarmed_die(level) + 1) / 2.0 + km + float(it["flat"])) / cd
	return ((int(it["die"]) + 1) / 2.0 + km) / cd


func _cooldown(points: float) -> float:
	return Rules.gear_cooldown(float(data.c("BASE_ACTION_CD_S")), points, float(data.c("CD_POINT")), data.c("CD_SUM_CLAMP"))


## Items of a kind first found on or before floor `upto`, in a fixed order.
func first_found(upto: int, kind: String) -> Array[String]:
	var out: Array[String] = []
	var ids: Array = db.items.keys()
	ids.sort()
	for id: String in ids:
		if db.kind(id) == kind and int(db.item(id)["floors"][0]) <= upto:
			out.append(id)
	return out

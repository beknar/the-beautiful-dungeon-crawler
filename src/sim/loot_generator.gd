class_name LootGenerator
extends RefCounted
## Rolls a floor's placed loot and lays it out in piles (ITM-05, balance.md §5): the food, healing and
## mana potions, revive scroll and equipment the floor's budget (LootBudget) allows for this party.
## Monster drops, gold and ammunition aren't placed yet.
##
## - Potions are the best tier found LAG_FLOORS floors after it starts dropping (mana potions too,
##   Q-100). Food is random found food until the placed share of the food budget is met.
## - Equipment: on floor 1 (STARTING_GEAR_FLOORS) first a weapon and an armor upgrade for each member
##   whose class has one among the floor-1 items (Q-95, Q-99), then random pieces whose floors include
##   this one, the newest items weighted up (LOOT_NEW_ITEM_*). Rarity is rolled from RARITY_WEIGHTS.
##   Floor 30 has no item ranges, so it uses LOOT_LAST_ITEM_FLOOR's (Q-100), until the
##   floor-30 boss's fixed loot (Q-32).
## - Each equipment piece and scroll is a pile of its own; potions and food lie in piles of 1 to
##   LOOT_PILE_MAX. Piles go to the rooms other than the start room in turn, on free reachable tiles.
##
## The loot depends on the party when the floor is first entered, so it isn't part of the floor's
## seed: it's rolled once, on the first visit, and a save keeps it with the floor's changes (SAV-02).
## A pile is {"pos": Vector2i, "items": [{"id", "count", "rarity"}]}. All randomness uses `rng`.

const EQUIPMENT_KINDS := ["weapon", "unarmed", "armor", "shield", "ring"]

var db: ItemDB
var data: BalanceData
var rng: RandomNumberGenerator


static func generate(m: FloorMap, f: int, boss: bool, heroes: Array, inv: Inventory, p_db: ItemDB,
		p_data: BalanceData, p_rng: RandomNumberGenerator) -> Array[Dictionary]:
	var g := LootGenerator.new()
	g.db = p_db
	g.data = p_data
	g.rng = p_rng
	return g._place(m, g._roll(f, boss, heroes, inv))


## The floor's loot as piles without positions: Array of Array of item entries.
func _roll(f: int, boss: bool, heroes: Array, inv: Inventory) -> Array:
	var members := heroes.size()
	var casters := heroes.filter(func(h): return h.uses_pool()).size()
	var pot_floor := maxi(1, f - int(data.c("LAG_FLOORS")))
	var loose: Array = []
	var heal := best_potion("hp", pot_floor)
	for i in LootBudget.heal_potions(data, f, members, boss):
		loose.append(_entry(heal))
	var mana := best_potion("pool", pot_floor)
	for i in LootBudget.mana_potions(data, casters):
		loose.append(_entry(mana))
	var want := LootBudget.food_satiety(data, LootBudget.floor_minutes(data, boss), members) * LootBudget.placed_food_share(data)
	var foods := _pool(f, func(id: String): return db.kind(id) == "food" and String(db.item(id)["source"]) == "found")
	var got := 0.0
	while got < want and not foods.is_empty():
		var id: String = foods[rng.randi_range(0, foods.size() - 1)]
		loose.append(_entry(id))
		got += float(db.item(id)["satiety"])
	_shuffle(loose)
	var piles: Array = []
	var k := 0
	while k < loose.size():
		var n := rng.randi_range(1, int(data.c("LOOT_PILE_MAX")))
		piles.append(_merge(loose.slice(k, k + n)))
		k += n
	for i in LootBudget.revive_scrolls(f):
		piles.append([_entry("revive_scroll")])
	var count := LootBudget.equipment_pieces(data)
	var pieces: Array[String] = []
	if f <= int(data.c("STARTING_GEAR_FLOORS")):
		# Each member's first upgrade, then each one's second, so a party with more upgrades than
		# pieces (only a test party of more than three on floor 1) loses second upgrades first.
		var per: Array = []
		for i in members:
			per.append(upgrades_for(heroes[i].cls, inv, i, f + 1))
		for nth in 2:
			for ups: Array in per:
				if nth < ups.size() and pieces.size() < count:
					pieces.append(ups[nth])
	var pool := _pool(f, func(id: String): return db.kind(id) in EQUIPMENT_KINDS)
	var weights: Array[float] = []
	var newest := mini(f, int(data.c("LOOT_LAST_ITEM_FLOOR"))) - int(data.c("LOOT_NEW_ITEM_FLOORS")) + 1
	for id: String in pool:
		weights.append(float(data.c("LOOT_NEW_ITEM_WEIGHT")) if int(db.item(id)["floors"][0]) >= newest else 1.0)
	while pieces.size() < count and not pool.is_empty():
		pieces.append(pool[rng.rand_weighted(PackedFloat32Array(weights))])
	for id in pieces:
		piles.append([_entry(id, roll_rarity(f))])
	return piles


## Items available on floor f (LOOT_LAST_ITEM_FLOOR's past it) that pass `want`, in a fixed order.
func _pool(f: int, want: Callable) -> Array[String]:
	var pf := mini(f, int(data.c("LOOT_LAST_ITEM_FLOOR")))
	var out: Array[String] = []
	var ids: Array = db.items.keys()
	ids.sort()
	for id: String in ids:
		var fl: Variant = db.item(id).get("floors")
		if fl is Array and int(fl[0]) <= pf and pf <= int(fl[1]) and want.call(id):
			out.append(id)
	return out


## The strongest healing ("hp") or mana ("pool") potion first found on or before floor `upto`.
func best_potion(restores: String, upto: int) -> String:
	var best := ""
	var best_tier := -1
	for id: String in db.items:
		var it := db.item(id)
		if db.kind(id) == "potion" and String(it["restores"]) == restores and int(it["floors"][0]) <= upto \
				and int(it["tier"]) > best_tier:
			best_tier = int(it["tier"])
			best = id
	return best


## A rarity tier rolled from the floor's RARITY_WEIGHTS band.
func roll_rarity(f: int) -> int:
	var bands: Dictionary = data.c("RARITY_WEIGHTS")
	for band: String in bands:
		var lo_hi := band.split("-")
		if int(lo_hi[0]) <= f and f <= int(lo_hi[1]):
			var w := PackedFloat32Array()
			for x in bands[band]:
				w.append(float(x))
			return rng.rand_weighted(w)
	return 0


## Member i's floor-1 upgrades (Q-95, Q-99): the armor with the most protection their class can wear
## from the items first found on floor 1, if it beats what they wear, then the weapon (or unarmed gear)
## with the best damage per second worn with that armor, scored as the balance simulation does at
## `level`, if it beats theirs.
func upgrades_for(cls: String, inv: Inventory, i: int, level: int) -> Array[String]:
	var out: Array[String] = []
	var max_first := int(data.c("STARTING_GEAR_FLOORS"))
	var worn: Dictionary = inv.worn[i]
	var ids := {}
	for slot: String in worn:
		ids[slot] = (worn[slot] as Inventory.Stack).id
	var body: Inventory.Stack = worn.get("body")
	var armor_id := body.id if body != null else ""
	var best_taken := float(db.item(armor_id).get("taken", 0.0)) if armor_id != "" else 0.0
	for id: String in _first_found(max_first, "armor"):
		if db.equip_block(cls, id, "body", ids) == "" and float(db.item(id)["taken"]) > best_taken:
			best_taken = float(db.item(id)["taken"])
			armor_id = id
	if (body == null and armor_id != "") or (body != null and armor_id != body.id):
		out.append(armor_id)
	var armor_pts := float(db.item(armor_id).get("speed", 0)) if armor_id != "" else 0.0
	var km := float(data.row(level)["key_mod"])
	var best_score := _weapon_score(cls, worn, armor_pts, km, level)
	var best_id := ""
	for kind in ["weapon", "unarmed"]:
		for id: String in _first_found(max_first, kind):
			if bool(db.item(id).get("ranged", false)) or db.equip_block(cls, id, "main_hand", ids) != "":
				continue
			var with_it := worn.duplicate()   # scored as worn, so twin blades keep their off hand (CMB-16)
			with_it["main_hand"] = Inventory.Stack.new(id)
			var score := _weapon_score(cls, with_it, armor_pts, km, level)
			if score > best_score + 1e-9:
				best_score = score
				best_id = id
	if best_id != "":
		out.append(best_id)
	return out


## Damage per second of what member wears in the main hand (and off hand, for twin blades).
func _weapon_score(cls: String, worn: Dictionary, armor_pts: float, km: float, level: int) -> float:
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
func _first_found(upto: int, kind: String) -> Array[String]:
	var out: Array[String] = []
	var ids: Array = db.items.keys()
	ids.sort()
	for id: String in ids:
		if db.kind(id) == kind and int(db.item(id)["floors"][0]) <= upto:
			out.append(id)
	return out


func _entry(id: String, rarity: int = 0) -> Dictionary:
	return {"id": id, "count": 1, "rarity": rarity}


## Joins entries of the same item and rarity into one.
func _merge(entries: Array) -> Array:
	var out: Array = []
	for e: Dictionary in entries:
		var found := false
		for o: Dictionary in out:
			if o["id"] == e["id"] and o["rarity"] == e["rarity"]:
				o["count"] += e["count"]
				found = true
				break
		if not found:
			out.append(e.duplicate())
	return out


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp


## Lays the piles out: one per room in turn, in shuffled order, never in the start room (unless it's
## the only one), on reachable floor tiles that aren't the stairs, a monster's spawn or another pile.
func _place(m: FloorMap, piles: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reach := m.reachable_from(m.start)
	var taken := {m.start: true, m.stairs_down: true}
	for s in m.spawns:
		taken[s["pos"]] = true
	var rooms: Array = []
	for r in range(1, m.rooms.size()):
		rooms.append(r)
	_shuffle(rooms)
	if rooms.is_empty():
		rooms.append(0)
	var next := 0
	for items in piles:
		var pos := Vector2i(-1, -1)
		for tries in rooms.size():
			var spots := _free_spots(m, m.rooms[rooms[(next + tries) % rooms.size()]], reach, taken)
			if not spots.is_empty():
				pos = spots[rng.randi_range(0, spots.size() - 1)]
				next = (next + tries + 1) % rooms.size()
				break
		if pos.x < 0:   # every room is full: any free reachable floor tile, so the budget is kept
			var spots := _free_spots(m, Rect2i(0, 0, m.width, m.height), reach, taken)
			if spots.is_empty():
				push_error("LootGenerator: no free tile left for a pile")
				continue
			pos = spots[rng.randi_range(0, spots.size() - 1)]
		taken[pos] = true
		out.append({"pos": pos, "items": items})
	return out


func _free_spots(m: FloorMap, r: Rect2i, reach: Dictionary, taken: Dictionary) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if m.get_tile(p) == FloorMap.Tile.FLOOR and reach.has(p) and not taken.has(p):
				spots.append(p)
	return spots

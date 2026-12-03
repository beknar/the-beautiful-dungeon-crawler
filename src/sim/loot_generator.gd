class_name LootGenerator
extends RefCounted
## Rolls a floor's placed loot and lays it out in piles (ITM-05, balance.md §5): the food, healing and
## mana potions, revive scroll and equipment the floor's budget (LootBudget) allows for this party.
## The floor's monsters' expected share of the equipment is held back in `reserve` for them to drop
## (WorldSim, MON-02), so fewer than 6 pieces may be placed. Ammunition (INV-10): a ranged weapon lies
## with AMMO_WITH_WEAPON rounds, and each member holding a ranged weapon gets AMMO_CACHE_SHARE of
## the floor's shots (LootBudget.ammo_shots) in caches; the floor's monsters drop the rest (WorldSim).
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


## `equipment_drops`: how many pieces the floor's monsters are expected to drop (the sum of their
## "equipment" loot chances, MON-02); that many of the floor's random pieces go into `reserve` for
## them instead of being placed, so the floor still holds its 6 (Q-101).
static func generate(m: FloorMap, f: int, boss: bool, heroes: Array, inv: Inventory, p_db: ItemDB,
		p_data: BalanceData, p_rng: RandomNumberGenerator, equipment_drops := 0.0, reserve: Array = []) -> Array[Dictionary]:
	var g := LootGenerator.new()
	g.db = p_db
	g.data = p_data
	g.rng = p_rng
	return g._place(m, g._roll(f, boss, heroes, inv, equipment_drops, reserve))


## Found food the floor can hold, in a fixed order (placed food and monsters' kill food).
static func found_foods(p_db: ItemDB, p_data: BalanceData, f: int) -> Array[String]:
	var g := LootGenerator.new()
	g.db = p_db
	g.data = p_data
	return g._pool(f, func(id: String): return p_db.kind(id) == "food" and String(p_db.item(id)["source"]) == "found")


## The floor's loot as piles without positions: Array of Array of item entries.
func _roll(f: int, boss: bool, heroes: Array, inv: Inventory, equipment_drops := 0.0, reserve: Array = []) -> Array:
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
	if db.has("torch") and f >= int(db.item("torch")["floors"][0]) and f <= int(db.item("torch")["floors"][1]):   # MOV-07: enough torches to light the floor's hour (proposed, Q-110)
		var torches := ceili(LootBudget.floor_minutes(data, boss) * 60.0 / float(db.item("torch")["burn_s"]))
		piles.append([{"id": "torch", "count": torches, "rarity": 0}])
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
	var upgrades := pieces.size()
	while pieces.size() < count and not pool.is_empty():
		pieces.append(pool[rng.rand_weighted(PackedFloat32Array(weights))])
	var held := mini(roundi(equipment_drops), pieces.size() - upgrades)   # the monsters' share, never an upgrade
	for p in pieces.size():
		var e := _entry(pieces[p], roll_rarity(f))
		if p >= pieces.size() - held:
			reserve.append(e)
		else:
			var pile: Array = [e]
			var rounds := weapon_rounds(pieces[p], rng)
			if not rounds.is_empty():
				pile.append(rounds)
			piles.append(pile)
	# Ammunition caches (INV-10, GDD §11.2b): AMMO_CACHE_SHARE of each ranged user's shots, in stacks.
	for i in inv.worn.size():
		var main: Inventory.Stack = inv.worn[i].get("main_hand")
		var ammo := String(db.item(main.id).get("ammo", "")) if main != null else ""
		if ammo == "":
			continue
		var left := roundi(LootBudget.ammo_shots(data, boss) * float(data.c("AMMO_CACHE_SHARE")))
		while left > 0:
			var n := mini(left, db.stack_max(ammo))
			piles.append([{"id": ammo, "count": n, "rarity": 0}])
			left -= n
	return piles


## The rounds found with a ranged weapon (AMMO_WITH_WEAPON, GDD §11.2b): an entry of its ammunition, or
## {} for any other item.
func weapon_rounds(id: String, p_rng: RandomNumberGenerator) -> Dictionary:
	var ammo := String(db.item(id).get("ammo", ""))
	if ammo == "":
		return {}
	var range_: Array = data.c("AMMO_WITH_WEAPON")
	return {"id": ammo, "count": p_rng.randi_range(int(range_[0]), int(range_[1])), "rarity": 0}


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


## Member i's floor-1 upgrades (Q-95, Q-99): GearPick's better armor and weapon from the items first
## found on floor 1, scored at `level`.
func upgrades_for(cls: String, inv: Inventory, i: int, level: int) -> Array[String]:
	return GearPick.new(db, data).upgrades_for(cls, inv.worn[i], level, int(data.c("STARTING_GEAR_FLOORS")))


## Places extra piles on free reachable floor tiles the party hasn't seen, in rooms it hasn't seen if
## it can (a recruit's floor-1 upgrades as they join, Q-99), else anywhere free. Returns the piles.
static func place_extra(m: FloorMap, seen: AutoMap, existing: Array[Dictionary], entries: Array,
		blocked: Dictionary, p_rng: RandomNumberGenerator) -> Array[Dictionary]:
	var reach := m.reachable_from(m.start)
	var taken := blocked.duplicate()
	taken[m.start] = true
	taken[m.stairs_down] = true
	for pile in existing:
		taken[pile["pos"]] = true
	var unseen_rooms: Array[Vector2i] = []
	var unseen: Array[Vector2i] = []
	for r in m.rooms:
		var room_seen := false
		var spots: Array[Vector2i] = []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2i(x, y)
				room_seen = room_seen or seen.is_seen(p)
				if m.get_tile(p) == FloorMap.Tile.FLOOR and reach.has(p) and not taken.has(p) and not seen.is_seen(p):
					spots.append(p)
		if room_seen:
			unseen.append_array(spots)
		else:
			unseen_rooms.append_array(spots)
	var pool := unseen_rooms if not unseen_rooms.is_empty() else unseen
	var out: Array[Dictionary] = []
	for e: Dictionary in entries:
		if pool.is_empty():
			push_warning("LootGenerator: no unseen tile left for a pile")
			break
		var k := p_rng.randi_range(0, pool.size() - 1)
		out.append({"pos": pool[k], "items": [e]})
		pool.remove_at(k)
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

class_name FloorGenerator
extends RefCounted
## Builds a floor from a seed: rooms joined by corridors, doors in doorways, the party's start in the
## first room and the stairs down in the room farthest from it (DGN-02..04). The same floor number,
## seed and data always give the same floor (NFR-DET-01). All randomness uses the generator's own RNG.

var data: DungeonData
var balance: BalanceData   # with it, a floor holds the simulation's fights and traps; without, ENCOUNTERS
var rng := RandomNumberGenerator.new()

const START_CLEAR := 6.5   # no monster starts within this many tiles of the party's start (light radius 5)


## The seed for one floor of a campaign, so each floor regenerates from the campaign seed (DGN-03).
## Uses its own integer mixer rather than the engine's hash(), which may change between Godot
## versions and would then regenerate saved floors differently. All 64 bits of the campaign seed count.
static func floor_seed(campaign_seed: int, floor_num: int) -> int:
	var lo := campaign_seed & 0xFFFFFFFF
	var hi := (campaign_seed >> 32) & 0xFFFFFFFF
	var a := _mix32(lo ^ _mix32(hi ^ _mix32(floor_num & 0xFFFFFFFF)))
	var b := _mix32(a ^ 0x9E3779B9)
	return ((a & 0x7FFFFFFF) << 32) | b   # 63 bits, never negative


## A 32-bit integer hash (lowbias32). Products are split into 16-bit halves so no step can overflow
## 64-bit integers, which keeps it exact on every platform.
static func _mix32(x: int) -> int:
	x &= 0xFFFFFFFF
	x ^= x >> 16
	x = _mul32(x, 0x7feb352d)
	x ^= x >> 15
	x = _mul32(x, 0x846ca68b)
	x ^= x >> 16
	return x


static func _mul32(a: int, b: int) -> int:
	var low := a * (b & 0xFFFF)
	var high := ((a * (b >> 16)) & 0xFFFF) << 16
	return (low + high) & 0xFFFFFFFF


static func generate(floor_num: int, seed_value: int, p_data: DungeonData, p_balance: BalanceData = null) -> FloorMap:
	var gen := FloorGenerator.new()
	gen.data = p_data
	gen.balance = p_balance
	gen.rng.seed = seed_value
	return gen._build(floor_num)


func _build(floor_num: int) -> FloorMap:
	var kind := "boss" if data.is_boss_floor(floor_num) else "regular"
	var size := int(data.c("FLOOR_SIZE")[kind])
	var room_cfg: Dictionary = data.c("ROOMS")[kind]
	var m := FloorMap.new(size, size)
	_place_rooms(m, room_cfg)
	_connect_rooms(m)
	_place_doors(m)
	_place_start_and_stairs(m, floor_num)
	if balance != null:
		_place_fights(m, floor_num)
	else:
		_place_encounters(m)
	_place_safe_rooms(m, kind)
	if balance != null:
		_place_doors_states(m)
		_place_secret_doors(m)
		_place_traps(m)
	return m


## The floor's fights, as the balance simulation plays them (DGN-08, CMB-10; Encounters): its
## FIGHT_MIX (11 regular, 4 elite, 3 wanderer), each made of the act's monster types for the party
## expected there. Room fights go one to a room, in rooms other than the start's and the stairs', in
## walking order from the start; past the halfway point on a recruit floor they're sized for the party
## with its recruit. Wanderers start in corridors away from the start and walk the floor. With more
## fights than rooms, the farthest rooms take a second fight (proposed, Q-110).
func _place_fights(m: FloorMap, floor_num: int) -> void:
	var kinds: Array = LootBudget.fight_kinds(balance, data.is_boss_floor(floor_num))
	for i in range(kinds.size() - 1, 0, -1):   # a shuffled order, as the simulation plays them
		var j := rng.randi_range(0, i)
		var tmp = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = tmp
	var dist := m.reachable_from(m.start)
	var rooms: Array[int] = []
	for i in m.rooms.size():
		var c := _center(m.rooms[i])
		if not m.rooms[i].has_point(m.start) and not m.rooms[i].has_point(m.stairs_down) and dist.has(c):
			rooms.append(i)
	rooms.sort_custom(func(a: int, b: int) -> bool:
		return int(dist[_center(m.rooms[a])]) < int(dist[_center(m.rooms[b])]))
	var party := int(balance.row(floor_num)["party"])
	var recruit: bool = floor_num in balance.c("RECRUIT_FLOORS").map(func(r): return int(r))
	var room_fights := kinds.filter(func(k): return k != "wanderer")
	var taken := {}
	for s: Dictionary in m.spawns:
		taken[s["pos"]] = true
	for k in room_fights.size():
		if rooms.is_empty():
			break
		var at: int = rooms[k % rooms.size()] if k < rooms.size() else rooms[rooms.size() - 1 - (k - rooms.size()) % rooms.size()]
		var n := party - (1 if recruit and k * 2 < room_fights.size() else 0)
		var spots := _room_spots(m, m.rooms[at], taken)
		if spots.is_empty():   # every tile near the start: the room's far tiles via the corridor
			spots = _line_from(m, m.rooms[at].get_center(), taken)
		_add_fight(m, floor_num, String(room_fights[k]), maxi(1, n), spots, taken, false)
	var corridor: Array[Vector2i] = []
	for p: Vector2i in dist:
		if m.get_tile(p) == FloorMap.Tile.FLOOR and not taken.has(p) and int(dist[p]) > 12 and Vector2(p - m.start).length() > START_CLEAR \
				and not m.rooms.any(func(r: Rect2i) -> bool: return r.has_point(p)):
			corridor.append(p)
	corridor.sort()
	for k in kinds.filter(func(k): return k == "wanderer").size():
		if corridor.is_empty():
			break
		var p: Vector2i = corridor[rng.randi_range(0, corridor.size() - 1)]
		var spots: Array[Vector2i] = [p]
		for q in _line_from(m, p, taken):
			spots.append(q)
		_add_fight(m, floor_num, "wanderer", maxi(1, party - (1 if recruit else 0)), spots, taken, true)   # they may meet the party before its recruit


## A fight's monsters on `spots` (the first ones free), as spawns.
func _add_fight(m: FloorMap, floor_num: int, kind: String, n: int, spots: Array[Vector2i], taken: Dictionary,
		wander: bool) -> void:
	var group := m.spawns.size()
	var list := Encounters.compose(balance, floor_num, kind, n, rng)
	var k := 0
	for mon: CombatSim.Monster in list:
		while k < spots.size() and taken.has(spots[k]):
			k += 1
		if k >= spots.size() and not spots.is_empty():   # no room left: the free tiles nearest the fight
			spots.append_array(_line_from(m, spots[0], taken))
			while k < spots.size() and taken.has(spots[k]):
				k += 1
		if k >= spots.size():
			push_warning("FloorGenerator: floor %d has no room for a %s fight's monster" % [floor_num, kind])
			return
		taken[spots[k]] = true
		var id := mon.type_id if mon.type_id != "" else "gut_crawler"
		m.spawns.append({"monster": id, "pos": spots[k], "fight": kind, "group": group, "wander": wander,
			"hp_scale": mon.max_hp / maxf(1.0, CombatSim.make_monster(balance, balance.row(floor_num), mon.tier).max_hp)})


## The free floor tiles of room r, in a shuffled order (the generator's RNG).
func _room_spots(m: FloorMap, r: Rect2i, taken: Dictionary) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if m.get_tile(p) == FloorMap.Tile.FLOOR and not taken.has(p) and p != _center(r) \
					and Vector2(p - m.start).length() > START_CLEAR:   # out of sight where the party starts
				spots.append(p)
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := spots[i]
		spots[i] = spots[j]
		spots[j] = tmp
	return spots


## Free floor tiles near p, nearest first (a wandering group stands together).
func _line_from(m: FloorMap, p: Vector2i, taken: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {p: true}
	var queue: Array[Vector2i] = [p]
	var head := 0
	while head < queue.size() and out.size() < Encounters.MAX_ENEMIES:
		var q := queue[head]
		head += 1
		for d in FloorMap.DIRS:
			var r: Vector2i = q + d
			if seen.has(r) or m.get_tile(r) != FloorMap.Tile.FLOOR or Vector2(r - m.start).length() <= START_CLEAR:
				continue
			seen[r] = true
			queue.append(r)
			if not taken.has(r):
				out.append(r)
	return out


## Locked, barred and trapped doors (TIL-03; DOORS in data/dungeon.json, proposed, Q-110). A barred door
## has its bar on one side, which can lift it; from the other side it has to be bashed.
func _place_doors_states(m: FloorMap) -> void:
	var cfg: Dictionary = data.c("DOORS")
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if m.get_tile(p) != FloorMap.Tile.DOOR_CLOSED:
				continue
			var roll := rng.randf()
			var state := {"lock": "", "trap": false, "found": false}
			if roll < float(cfg["locked"]):
				state["lock"] = "locked"
			elif roll < float(cfg["locked"]) + float(cfg["barred"]):
				state["lock"] = "barred"
				var sides: Array[Vector2i] = []
				for d in FloorMap.DIRS:
					if not m.blocks_move(p + d):
						sides.append(d)
				state["bar_side"] = sides[rng.randi_range(0, sides.size() - 1)] if not sides.is_empty() else Vector2i.ZERO
			if rng.randf() < float(cfg["trapped"]):
				state["trap"] = true
			if state["lock"] != "" or state["trap"]:
				m.door_state[p] = state


## Secret doors (TIL-02): SECRET_DOORS doors that look like wall until found, only where every room stays
## reachable without them (a loop), so nothing needed is hidden (proposed, Q-110).
func _place_secret_doors(m: FloorMap) -> void:
	var want := int(data.c("SECRET_DOORS"))
	var doors: Array[Vector2i] = []
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if m.get_tile(p) == FloorMap.Tile.DOOR_CLOSED and not m.door_state.has(p):
				doors.append(p)
	for i in range(doors.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := doors[i]
		doors[i] = doors[j]
		doors[j] = tmp
	var need := m.reachable_from(m.start).size()
	for p in doors:
		if want <= 0:
			break
		m.set_tile(p, FloorMap.Tile.SECRET)
		if m.reachable_from(m.start).size() == need - 1:   # only its own tile went missing
			want -= 1
			need -= 1
		else:
			m.set_tile(p, FloorMap.Tile.DOOR_CLOSED)


## Hidden traps (TIL-04, Traps): TRAPS_PER_FLOOR on corridor tiles away from the start, the stairs and
## the monsters.
func _place_traps(m: FloorMap) -> void:
	var dist := m.reachable_from(m.start)
	var taken := {}
	for s: Dictionary in m.spawns:
		taken[s["pos"]] = true
	var spots: Array[Vector2i] = []
	for p: Vector2i in dist:
		if m.get_tile(p) == FloorMap.Tile.FLOOR and int(dist[p]) > 4 and not taken.has(p) and p != m.stairs_down \
				and not m.rooms.any(func(r: Rect2i) -> bool: return r.has_point(p)):
			spots.append(p)
	spots.sort()
	for k in int(balance.c("TRAPS_PER_FLOOR")):
		if spots.is_empty():
			return
		var p: Vector2i = spots.pop_at(rng.randi_range(0, spots.size() - 1))
		m.traps[p] = {"found": false, "armed": true}


## Safe rooms (DGN-09, GDD §9): SAFE_ROOMS of the rooms with no monsters, not the start's or the stairs',
## spread evenly along the walk from the start (proposed placement, Q-108). Each has a shrine on its centre
## tile. No random draws, so the rest of the floor comes out as before.
func _place_safe_rooms(m: FloorMap, kind: String) -> void:
	var dist := m.reachable_from(m.start)
	var taken := {}
	for s: Dictionary in m.spawns:
		for i in m.rooms.size():
			if m.rooms[i].has_point(s["pos"]):
				taken[i] = true
	var free: Array[int] = []
	for i in m.rooms.size():
		var c := _center(m.rooms[i])
		if taken.has(i) or m.rooms[i].has_point(m.start) or m.rooms[i].has_point(m.stairs_down) \
				or not dist.has(c) or m.get_tile(c) != FloorMap.Tile.FLOOR:
			continue
		free.append(i)
	free.sort_custom(func(a: int, b: int) -> bool:
		var da := int(dist[_center(m.rooms[a])])
		var db := int(dist[_center(m.rooms[b])])
		return da < db or (da == db and a < b))
	var want := mini(int(data.c("SAFE_ROOMS")[kind]), free.size())
	for k in want:
		var i: int = free[floori((k + 0.5) * free.size() / want)]
		m.safe_rooms.append(i)
		m.set_tile(_center(m.rooms[i]), FloorMap.Tile.SHRINE)


## Each encounter in ENCOUNTERS gets its own room, the free one whose walking distance from the start
## is closest to half the distance to the stairs: on the way, not at the door. Its monsters stand on
## distinct floor tiles of that room.
func _place_encounters(m: FloorMap) -> void:
	var dist := m.reachable_from(m.start)
	var half := float(dist.get(m.stairs_down, 0)) / 2.0
	var used := {0: true}
	for i in m.rooms.size():
		if m.rooms[i].has_point(m.stairs_down):
			used[i] = true
	for enc in data.c("ENCOUNTERS"):
		var best := -1
		var best_gap := INF
		for i in m.rooms.size():
			var c := _center(m.rooms[i])
			if used.has(i) or not dist.has(c):
				continue
			var gap := absf(float(dist[c]) - half)
			if gap < best_gap:
				best_gap = gap
				best = i
		if best < 0:
			push_error("FloorGenerator: no free room for an encounter")
			return
		used[best] = true
		var spots: Array[Vector2i] = []
		var r := m.rooms[best]
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if m.get_tile(Vector2i(x, y)) == FloorMap.Tile.FLOOR:
					spots.append(Vector2i(x, y))
		for k in mini(int(enc["count"]), spots.size()):   # partial Fisher-Yates with our own RNG
			var j := rng.randi_range(k, spots.size() - 1)
			var tmp := spots[k]
			spots[k] = spots[j]
			spots[j] = tmp
			m.spawns.append({"monster": String(enc["monster"]), "pos": spots[k]})


func _place_rooms(m: FloorMap, cfg: Dictionary) -> void:
	var want := rng.randi_range(int(cfg["count"][0]), int(cfg["count"][1]))
	var lo := int(cfg["size"][0])
	var hi := int(cfg["size"][1])
	var attempts := want * int(data.c("ROOM_PLACE_ATTEMPTS"))
	while m.rooms.size() < want and attempts > 0:
		attempts -= 1
		var w := rng.randi_range(lo, hi)
		var h := rng.randi_range(lo, hi)
		# Leave the outer ring solid so the floor is closed.
		var r := Rect2i(rng.randi_range(1, m.width - w - 1), rng.randi_range(1, m.height - h - 1), w, h)
		var clash := false
		for other in m.rooms:
			if other.grow(2).intersects(r):   # at least two wall tiles between rooms
				clash = true
				break
		if clash:
			continue
		m.rooms.append(r)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				m.set_tile(Vector2i(x, y), FloorMap.Tile.FLOOR)


## Joins each room to the nearest room placed before it, so every room is reachable, then adds a
## few extra links so the floor has loops.
func _connect_rooms(m: FloorMap) -> void:
	for i in range(1, m.rooms.size()):
		var best := 0
		var best_d := INF
		for j in i:
			var d := _center(m.rooms[i]).distance_squared_to(_center(m.rooms[j]))
			if d < best_d:
				best_d = d
				best = j
		_carve_corridor(m, _center(m.rooms[i]), _center(m.rooms[best]))
	var loop_chance := float(data.c("LOOP_CHANCE"))
	for i in m.rooms.size():
		if m.rooms.size() > 2 and rng.randf() < loop_chance:
			var j := rng.randi_range(0, m.rooms.size() - 1)
			if j != i:
				_carve_corridor(m, _center(m.rooms[i]), _center(m.rooms[j]))


func _carve_corridor(m: FloorMap, a: Vector2i, b: Vector2i) -> void:
	var corner := Vector2i(b.x, a.y) if rng.randf() < 0.5 else Vector2i(a.x, b.y)
	_carve_line(m, a, corner)
	_carve_line(m, corner, b)


func _carve_line(m: FloorMap, a: Vector2i, b: Vector2i) -> void:
	var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var p := a
	while true:
		m.set_tile(p, FloorMap.Tile.FLOOR)
		if p == b:
			break
		p += step


## A door goes where a corridor meets a room wall and the gap is one tile wide: walls on both sides
## along the room's edge, open floor inside the room and outside it.
func _place_doors(m: FloorMap) -> void:
	var door_chance := float(data.c("DOOR_CHANCE"))
	for r in m.rooms:
		var ring: Array[Vector2i] = []
		for x in range(r.position.x, r.end.x):
			ring.append(Vector2i(x, r.position.y - 1))
			ring.append(Vector2i(x, r.end.y))
		for y in range(r.position.y, r.end.y):
			ring.append(Vector2i(r.position.x - 1, y))
			ring.append(Vector2i(r.end.x, y))
		for p in ring:
			if m.get_tile(p) == FloorMap.Tile.FLOOR and is_doorway(m, p) and not _next_to_door(m, p) \
					and rng.randf() < door_chance:
				m.set_tile(p, FloorMap.Tile.DOOR_CLOSED)


## Two rooms two tiles apart would otherwise get a door on each side of the gap.
static func _next_to_door(m: FloorMap, p: Vector2i) -> bool:
	for d in FloorMap.DIRS:
		if m.get_tile(p + d) == FloorMap.Tile.DOOR_CLOSED:
			return true
	return false


## True if p has walls on two opposite sides and open tiles on the other two.
static func is_doorway(m: FloorMap, p: Vector2i) -> bool:
	var n := m.get_tile(p + FloorMap.DIRS[0]) == FloorMap.Tile.WALL
	var e := m.get_tile(p + FloorMap.DIRS[1]) == FloorMap.Tile.WALL
	var s := m.get_tile(p + FloorMap.DIRS[2]) == FloorMap.Tile.WALL
	var w := m.get_tile(p + FloorMap.DIRS[3]) == FloorMap.Tile.WALL
	return (n and s and not e and not w) or (e and w and not n and not s)


func _place_start_and_stairs(m: FloorMap, floor_num: int) -> void:
	if m.rooms.size() < 2:   # only a badly tuned ROOMS entry gets here
		push_error("FloorGenerator: floor %d placed %d rooms; check ROOMS in data/dungeon.json" % [floor_num, m.rooms.size()])
		if m.rooms.is_empty():
			@warning_ignore("integer_division")
			var r := Rect2i(m.width / 2 - 2, m.height / 2 - 2, 4, 4)
			m.rooms.append(r)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					m.set_tile(Vector2i(x, y), FloorMap.Tile.FLOOR)
	m.start = _center(m.rooms[0])
	m.start_facing = 0
	for d in 4:   # face an open tile if there is one
		if not m.blocks_move(m.start + FloorMap.DIRS[d]):
			m.start_facing = d
			break
	if floor_num > 1:
		m.set_tile(m.start, FloorMap.Tile.STAIRS_UP)
	var dist := m.reachable_from(m.start)
	var far := m.start
	var far_d := -1
	for i in range(1, m.rooms.size()):
		var c := _center(m.rooms[i])
		if dist.has(c) and int(dist[c]) > far_d:
			far_d = int(dist[c])
			far = c
	if far == m.start:   # one room: the farthest tile from the start instead
		for p in dist:
			if int(dist[p]) > far_d:
				far_d = int(dist[p])
				far = p
	m.stairs_down = far
	m.set_tile(far, FloorMap.Tile.STAIRS_DOWN)


static func _center(r: Rect2i) -> Vector2i:
	return r.position + r.size / 2   # Vector2i division rounds down: tile centers

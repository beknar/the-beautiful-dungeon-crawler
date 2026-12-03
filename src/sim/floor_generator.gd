class_name FloorGenerator
extends RefCounted
## Builds a floor from a seed: rooms joined by corridors, doors in doorways, the party's start in the
## first room and the stairs down in the room farthest from it (DGN-02..04). The same floor number,
## seed and data always give the same floor (NFR-DET-01). All randomness uses the generator's own RNG.

var data: DungeonData
var rng := RandomNumberGenerator.new()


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


static func generate(floor_num: int, seed_value: int, p_data: DungeonData) -> FloorMap:
	var gen := FloorGenerator.new()
	gen.data = p_data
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
	_place_encounters(m)
	_place_safe_rooms(m, kind)
	return m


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

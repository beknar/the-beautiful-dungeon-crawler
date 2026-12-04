class_name FloorMap
extends RefCounted
## One floor's tile grid (DGN-02, GDD §10.3). (0, 0) is the north-west corner; x grows east and
## y grows south. Directions are 0 north, 1 east, 2 south, 3 west.

## SHRINE: a safe room's shrine (DGN-09), which blocks movement but not sight.
## SECRET: a secret door, which looks and acts like wall until it's found (TIL-02).
## OBJECT: a quest NPC or thing that stands on its tile, used by facing it (QST-01; FloorMap.objects).
enum Tile { WALL, FLOOR, DOOR_CLOSED, DOOR_OPEN, STAIRS_DOWN, STAIRS_UP, SHRINE, SECRET, OBJECT }

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIR_NAMES: Array[String] = ["North", "East", "South", "West"]

var width: int
var height: int
var tiles: PackedByteArray   # row by row; anything outside the grid reads as WALL
var start := Vector2i.ZERO
var start_facing := 0
var stairs_down := Vector2i(-1, -1)
var rooms: Array[Rect2i] = []
var spawns: Array[Dictionary] = []   # {monster: id in monsters.json, pos: Vector2i}
var safe_rooms: Array[int] = []      # indexes into rooms: the safe rooms, each with a shrine (DGN-09)
var door_state: Dictionary = {}      # door tile -> {lock: "", "locked" or "barred", bar_side, trap, found} (TIL-03)
var traps: Dictionary = {}           # floor tile -> {found, armed} (TIL-02, TIL-04)
var objects: Dictionary = {}         # tile -> quest object {id, quest, kind, name, key, ...} (QST-01, data/quests.json)
var quest_rooms: Array[int] = []     # rooms quests use: no fights or safe rooms there
var quest_items: Array[Dictionary] = []   # quest items lying on the floor: {id, quest, pos, key} (the world puts them in loot)
var revision := 0                    # bumped on every tile change (a door opening), for views to notice


func _init(w: int = 1, h: int = 1) -> void:
	width = w
	height = h
	tiles.resize(w * h)   # zero-filled: all WALL
	tiles.fill(Tile.WALL)


## Builds a map from text rows, for tests and debugging: '#' wall, '.' floor, '+' closed door,
## '/' open door, '>' stairs down, '<' stairs up, '@' floor where the party starts, 'S' a shrine.
static func from_rows(rows: Array) -> FloorMap:
	var m := FloorMap.new(String(rows[0]).length(), rows.size())
	var codes := {"#": Tile.WALL, ".": Tile.FLOOR, "+": Tile.DOOR_CLOSED, "/": Tile.DOOR_OPEN,
		">": Tile.STAIRS_DOWN, "<": Tile.STAIRS_UP, "@": Tile.FLOOR, "S": Tile.SHRINE}
	for y in rows.size():
		var line := String(rows[y])
		for x in line.length():
			var ch := line[x]
			m.set_tile(Vector2i(x, y), codes[ch])
			if ch == "@":
				m.start = Vector2i(x, y)
			elif ch == ">":
				m.stairs_down = Vector2i(x, y)
	return m


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func get_tile(p: Vector2i) -> int:
	if not in_bounds(p):
		return Tile.WALL
	return tiles[p.y * width + p.x]


func set_tile(p: Vector2i, t: int) -> void:
	if in_bounds(p):
		tiles[p.y * width + p.x] = t
		revision += 1


static func tile_blocks_move(t: int) -> bool:   # MOV-05, GDD §10.3
	return t == Tile.WALL or t == Tile.DOOR_CLOSED or t == Tile.SHRINE or t == Tile.SECRET or t == Tile.OBJECT


static func tile_blocks_sight(t: int) -> bool:   # GDD §10.3
	return t == Tile.WALL or t == Tile.DOOR_CLOSED or t == Tile.SECRET


## Drawn as solid wall (a secret door looks like one until it's found).
static func tile_solid(t: int) -> bool:
	return t == Tile.WALL or t == Tile.SECRET


func blocks_move(p: Vector2i) -> bool:
	return tile_blocks_move(get_tile(p))


func blocks_sight(p: Vector2i) -> bool:
	return tile_blocks_sight(get_tile(p))


## Every tile reachable from `from` on foot, treating closed doors as passable (they can be opened).
## Returns {Vector2i: steps}.
func reachable_from(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for d in DIRS:
			var q := p + d
			if dist.has(q) or get_tile(q) in [Tile.WALL, Tile.SHRINE, Tile.SECRET, Tile.OBJECT]:
				continue
			dist[q] = dist[p] + 1
			queue.append(q)
	return dist


## The index of the safe room holding p, or -1 (SRV-03: resting is allowed only there).
func safe_room_at(p: Vector2i) -> int:
	for i in safe_rooms:
		if rooms[i].has_point(p):
			return i
	return -1


func count_tiles(t: int) -> int:
	return tiles.count(t)

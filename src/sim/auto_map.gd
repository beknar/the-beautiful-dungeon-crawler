class_name AutoMap
extends RefCounted
## The tiles the party has seen on one floor (MOV-08). A tile is seen when it lies within the light
## radius and in line of sight; walls and closed doors block sight but are themselves seen (MOV-06).

var width: int
var height: int
var seen: PackedByteArray


func _init(w: int, h: int) -> void:
	width = w
	height = h
	seen.resize(w * h)
	seen.fill(0)


func is_seen(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height and seen[p.y * width + p.x] == 1


func seen_count() -> int:
	return seen.count(1)


## Marks every tile the party can see from `from`. Returns how many tiles were new.
## Open tiles need a clear line of sight. A wall or closed door is seen if a line reaches it, or if
## an open tile next to it is visible: the side walls of a corridor are seen along its length.
func reveal(map: FloorMap, from: Vector2i, radius: int) -> int:
	var r2 := (radius + 0.5) * (radius + 0.5)
	var visible := {}
	for y in range(from.y - radius, from.y + radius + 1):
		for x in range(from.x - radius, from.x + radius + 1):
			var p := Vector2i(x, y)
			if map.in_bounds(p) and Vector2(p - from).length_squared() <= r2 and line_of_sight(map, from, p):
				visible[p] = true
	var added := 0
	for y in range(from.y - radius, from.y + radius + 1):
		for x in range(from.x - radius, from.x + radius + 1):
			var p := Vector2i(x, y)
			if not map.in_bounds(p) or is_seen(p) or Vector2(p - from).length_squared() > r2:
				continue
			var shown: bool = visible.has(p)
			if not shown and map.blocks_sight(p):
				for d in FloorMap.DIRS:
					var q := p + d
					if visible.has(q) and not map.blocks_sight(q):
						shown = true
						break
			if shown:
				seen[p.y * width + p.x] = 1
				added += 1
	return added


## True if nothing between a and b blocks sight (a and b themselves may be walls). A diagonal step
## that squeezes between two sight-blocking tiles is blocked, so walls have no corner leaks. Symmetric:
## a sees b exactly when b sees a.
static func line_of_sight(map: FloorMap, a: Vector2i, b: Vector2i) -> bool:
	return _trace(map, a, b) or _trace(map, b, a)


static func _trace(map: FloorMap, a: Vector2i, b: Vector2i) -> bool:
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var p := a
	while p != b:
		var prev := p
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			p.x += sx
		if e2 <= dx:
			err += dx
			p.y += sy
		if p.x != prev.x and p.y != prev.y:
			if map.blocks_sight(Vector2i(p.x, prev.y)) and map.blocks_sight(Vector2i(prev.x, p.y)):
				return false
		if p != b and map.blocks_sight(p):
			return false
	return true

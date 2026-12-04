class_name MapCanvas
extends Control
## Draws the auto-map (MOV-08, UI-08): explored tiles, closed doors (filled), open doors (outlined),
## stairs, loot piles (a dot, ITM-05) and the party arrow. As the minimap it centers on the party at a fixed tile size; as the full
## map it fits the whole floor below a title strip. It redraws only when the party moves or turns,
## the auto-map grows, or a tile changes. Quest stars arrive with quests (Vertical Slice).

signal clicked
signal tile_clicked(tile: Vector2i)   # the full map: where on the floor the click was (MOV-10)

const FLOOR := Color("#5a4e40")
const WALL := Color("#2a231c")
const DOOR := Color("#c9a45c")
const STAIRS_DOWN := Color("#e8dfcf")
const STAIRS_UP := Color("#5d8fe0")
const ARROW := Color("#f4ecdf")
const LOOT := Color("#e8c25a")
const SURVIVOR := Color("#bfe3ef")
const SHRINE := Color("#8fd19e")   # a safe room's shrine (DGN-09)
const LOCKED := Color("#8a8f99")   # a locked or barred door (TIL-03)
const TRAP := Color("#e0503a")     # a found trap (TIL-04)
const QUEST_THING := Color("#e0b85a")   # a quest NPC or thing (QST-01)
const STAR := Color("#ffe27a")     # the tracked quest's next target (UI-08 quest marker)
const TITLE_H := 40.0   # full map only

var world: WorldSim
var tile_px := 8.0
var fit_whole_floor := false
var _origin := Vector2.ZERO
var _px := 8.0
var _drawn_key := []


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(func(): _drawn_key = [])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		update_layout()
		tile_clicked.emit(Vector2i((((event as InputEventMouseButton).position - _origin) / _px).floor()))
		clicked.emit()
		accept_event()


func _process(_delta: float) -> void:
	if world == null or not is_visible_in_tree():
		return
	var key := [world.party.pos, world.party.facing, world.automap.seen_count(), world.map.revision,
		world.loot_revision, world.recruit_pos, size, str(world.campaign.quests.state) + world.campaign.quests.tracked if world.campaign != null else ""]
	if key != _drawn_key:
		_drawn_key = key
		queue_redraw()


## A five-pointed star centred on c (a quest marker).
func _star(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, STAR)


## Works out where tile (0, 0) goes and how big a tile is, for this size and party position.
func update_layout() -> void:
	if world == null:
		return
	if fit_whole_floor:
		var area := size - Vector2(0, TITLE_H)
		_px = floorf(minf(area.x / world.map.width, area.y / world.map.height))
		_origin = Vector2(0, TITLE_H) + (area - Vector2(world.map.width, world.map.height) * _px) / 2.0
	else:
		_px = tile_px
		_origin = size / 2.0 - (Vector2(world.party.pos) + Vector2(0.5, 0.5)) * _px


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), HudTheme.BACKGROUND)
	if world == null:
		return
	update_layout()
	var map := world.map
	var auto := world.automap
	var first := Vector2i(maxi(0, floori(-_origin.x / _px)), maxi(0, floori(-_origin.y / _px)))
	var last := Vector2i(mini(map.width - 1, ceili((size.x - _origin.x) / _px)), mini(map.height - 1, ceili((size.y - _origin.y) / _px)))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var p := Vector2i(x, y)
			if not auto.is_seen(p):
				continue
			var r := Rect2(_origin + Vector2(p) * _px, Vector2(_px, _px))
			match map.get_tile(p):
				FloorMap.Tile.WALL, FloorMap.Tile.SECRET:   # a hidden secret door looks like wall (TIL-02)
					draw_rect(r, WALL)
				FloorMap.Tile.DOOR_CLOSED:
					draw_rect(r, FLOOR)
					var lock := String(map.door_state.get(p, {}).get("lock", ""))
					draw_rect(r.grow(-_px * 0.2), LOCKED if lock != "" else DOOR)   # TIL-03: locked or barred
				FloorMap.Tile.DOOR_OPEN:
					draw_rect(r, FLOOR)
					draw_rect(r.grow(-_px * 0.2), DOOR, false, maxf(1.0, _px * 0.12))
				FloorMap.Tile.STAIRS_DOWN:
					draw_rect(r, STAIRS_DOWN)
				FloorMap.Tile.STAIRS_UP:
					draw_rect(r, STAIRS_UP)
				FloorMap.Tile.SHRINE:
					draw_rect(r, FLOOR)
					draw_circle(r.get_center(), maxf(1.5, _px * 0.4), SHRINE)
				_:
					draw_rect(r, FLOOR)
	for p: Vector2i in map.traps:   # a cross on each trap the party has found and not dealt with
		var tr: Dictionary = map.traps[p]
		if bool(tr["found"]) and bool(tr["armed"]) and auto.is_seen(p):
			var r := Rect2(_origin + Vector2(p) * _px, Vector2(_px, _px)).grow(-_px * 0.2)
			draw_line(r.position, r.end, TRAP, maxf(1.0, _px * 0.15))
			draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), TRAP, maxf(1.0, _px * 0.15))
	var targets := world.campaign.quests.tracked_targets() if world.campaign != null else []
	for p: Vector2i in map.objects:   # quest NPCs and things (QST-01), and the tracked quest's stars
		if not auto.is_seen(p):
			continue
		var o: Dictionary = map.objects[p]
		var c := _origin + (Vector2(p) + Vector2(0.5, 0.5)) * _px
		if String(o["kind"]) != "mark":
			draw_circle(c, maxf(1.5, _px * 0.32), QUEST_THING)
		if String(o["id"]) in targets and not bool(o.get("done", false)):
			_star(c, maxf(3.0, _px * 0.55))
	for pile in world.loot:   # the tracked quest's item, if it's been seen
		if auto.is_seen(pile["pos"]) and (pile["items"] as Array).any(func(e): return String(e["id"]) in targets):
			_star(_origin + (Vector2(pile["pos"]) + Vector2(0.5, 0.5)) * _px, maxf(3.0, _px * 0.55))
	for pile in world.loot:   # a dot on each seen tile that still holds loot
		var p: Vector2i = pile["pos"]
		if auto.is_seen(p) and not (pile["items"] as Array).is_empty():
			draw_circle(_origin + (Vector2(p) + Vector2(0.5, 0.5)) * _px, maxf(1.5, _px * 0.25), LOOT)
	if world.recruit_pos.x >= 0 and auto.is_seen(world.recruit_pos):   # a survivor waiting to join (PTY-04)
		draw_circle(_origin + (Vector2(world.recruit_pos) + Vector2(0.5, 0.5)) * _px, maxf(2.0, _px * 0.35), SURVIVOR)
	_draw_arrow()
	if fit_whole_floor:
		draw_rect(Rect2(Vector2.ZERO, size), HudTheme.BORDER_STRONG, false, 2.0)
		var title := "%s  ·  click or press M to close" % world.dungeon.floor_name(world.floor_num)
		draw_string(ThemeDB.fallback_font, Vector2(16, 26), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HudTheme.ACCENT)


func _draw_arrow() -> void:
	var c := _origin + (Vector2(world.party.pos) + Vector2(0.5, 0.5)) * _px
	var f := Vector2(FloorMap.DIRS[world.party.facing])
	var side := Vector2(-f.y, f.x)
	var s := maxf(_px * 0.45, 4.0)
	draw_colored_polygon(PackedVector2Array([c + f * s, c - f * s * 0.7 + side * s * 0.7, c - f * s * 0.7 - side * s * 0.7]), ARROW)

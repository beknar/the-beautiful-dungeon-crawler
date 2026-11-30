class_name MapCanvas
extends Control
## Draws the auto-map (MOV-08, UI-08): explored tiles, doors, stairs and the party arrow. As the
## minimap it centers on the party at a fixed tile size; as the full map it fits the whole floor.
## Quest stars arrive with quests (Vertical Slice).

signal clicked

const FLOOR := Color("#5a4e40")
const WALL := Color("#2a231c")
const DOOR := Color("#c9a45c")
const STAIRS_DOWN := Color("#e8dfcf")
const STAIRS_UP := Color("#5d8fe0")
const ARROW := Color("#f4ecdf")

var world: WorldSim
var tile_px := 8.0
var fit_whole_floor := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
		accept_event()


func _process(_delta: float) -> void:
	queue_redraw()


## The screen position of the top-left corner of tile (0, 0), and the tile size, for this frame.
func layout() -> Array:
	if world == null:
		return [Vector2.ZERO, tile_px]
	var px := tile_px
	if fit_whole_floor:
		px = floorf(minf(size.x / world.map.width, size.y / world.map.height))
		return [(size - Vector2(world.map.width, world.map.height) * px) / 2.0, px]
	var center := Vector2(world.party.pos) + Vector2(0.5, 0.5)
	return [size / 2.0 - center * px, px]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), HudTheme.BACKGROUND)
	if world == null:
		return
	var l := layout()
	var origin: Vector2 = l[0]
	var px: float = l[1]
	var map := world.map
	var auto := world.automap
	var first := Vector2i(maxi(0, floori(-origin.x / px)), maxi(0, floori(-origin.y / px)))
	var last := Vector2i(mini(map.width - 1, ceili((size.x - origin.x) / px)), mini(map.height - 1, ceili((size.y - origin.y) / px)))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var p := Vector2i(x, y)
			if not auto.is_seen(p):
				continue
			var r := Rect2(origin + Vector2(p) * px, Vector2(px, px))
			match map.get_tile(p):
				FloorMap.Tile.WALL:
					draw_rect(r, WALL)
				FloorMap.Tile.DOOR_CLOSED, FloorMap.Tile.DOOR_OPEN:
					draw_rect(r, FLOOR)
					draw_rect(r.grow(-px * 0.25), DOOR)
				FloorMap.Tile.STAIRS_DOWN:
					draw_rect(r, STAIRS_DOWN)
				FloorMap.Tile.STAIRS_UP:
					draw_rect(r, STAIRS_UP)
				_:
					draw_rect(r, FLOOR)
	_draw_arrow(origin, px)
	if fit_whole_floor:
		draw_rect(Rect2(Vector2.ZERO, size), HudTheme.BORDER_STRONG, false, 2.0)
		var font := ThemeDB.fallback_font
		var title := "%s  ·  click or press M to close" % world.dungeon.floor_name(world.floor_num)
		draw_string(font, Vector2(16, 28), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HudTheme.ACCENT)


func _draw_arrow(origin: Vector2, px: float) -> void:
	var c := origin + (Vector2(world.party.pos) + Vector2(0.5, 0.5)) * px
	var f := Vector2(FloorMap.DIRS[world.party.facing])
	var side := Vector2(-f.y, f.x)
	var s := maxf(px * 0.45, 4.0)
	draw_colored_polygon(PackedVector2Array([c + f * s, c - f * s * 0.7 + side * s * 0.7, c - f * s * 0.7 - side * s * 0.7]), ARROW)

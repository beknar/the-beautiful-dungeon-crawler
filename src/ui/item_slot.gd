class_name ItemSlot
extends Control
## One inventory or equipment slot (GDD §14.1, INV-04, INV-05): a placeholder icon (the item's
## initials on its kind's colour), its stack count, and its rarity as a border colour plus a corner
## shape. Items move by drag and drop with mouse or touch (Godot's drag and drop; touch arrives as
## mouse events). A tap or click uses a potion or food from a pack; right-click or a 0.5 s long press
## shows the item's details.

signal details(text: String)   # the item's description, for the details line

const LONG_PRESS_S := 0.5
const CLICK_SLOP := 8.0   # px a press may move and still count as a tap

var world: WorldSim
var place: Dictionary   # Inventory place; {} = shows nothing
var locked := ""        # why nothing can go here ("Packs hold 25 items"); "" = a normal slot
var caption := ""       # shown in an empty slot (an equipment slot's name)
var _press_at := Vector2.INF
var _press_left := -1.0
var _sig := "-"


func _init(p_world: WorldSim, p_place: Dictionary, side: float = 56.0) -> void:
	world = p_world
	place = p_place
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_place(p: Dictionary) -> void:
	place = p
	_sig = "-"


func stack() -> Inventory.Stack:
	if locked != "" or place.is_empty():
		return null
	return world.inventory.at(place)


func _process(dt: float) -> void:
	if _press_left >= 0.0:
		_press_left -= dt
		if _press_left < 0.0:   # held: a long press
			_press_at = Vector2.INF
			_show_details()
	var s := stack()
	var sig := locked + ("" if s == null else "%s|%d|%d" % [s.id, s.count, s.rarity])
	if sig != _sig:
		_sig = sig
		tooltip_text = locked if locked != "" else (caption if s == null else world.items.describe(s.id, s.rarity))
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_at = mb.position
				_press_left = LONG_PRESS_S
			else:
				if _press_left >= 0.0 and mb.position.distance_to(_press_at) <= CLICK_SLOP:
					_tap()
				_press_at = Vector2.INF
				_press_left = -1.0
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_show_details()
			accept_event()
	elif event is InputEventMouseMotion and _press_at != Vector2.INF:
		if (event as InputEventMouseMotion).position.distance_to(_press_at) > CLICK_SLOP:
			_press_left = -1.0   # a drag, not a long press


## A tap uses a potion or food from a pack (the member whose pack it is); anything else shows its details.
func _tap() -> void:
	var s := stack()
	if s == null:
		return
	var k := world.items.kind(s.id)
	if place["where"] == "pack" and (k == "potion" or k == "food"):
		world.use_item_at(int(place["member"]), int(place["slot"]))
	else:
		_show_details()


func _show_details() -> void:
	var s := stack()
	details.emit(locked if s == null and locked != "" else ("" if s == null else world.items.describe(s.id, s.rarity)))


func _get_drag_data(_at: Vector2) -> Variant:
	var s := stack()
	if s == null:
		return null
	_press_left = -1.0
	if get_viewport() != null and get_viewport().gui_is_dragging():   # a real drag (not a test calling this)
		var preview := ItemSlot.new(world, place, size.x)
		preview.modulate = Color(1, 1, 1, 0.8)
		preview.set_process(false)
		preview.position = -size / 2.0
		var holder := Control.new()   # centres the preview on the pointer
		holder.add_child(preview)
		set_drag_preview(holder)
	return {"type": "item", "place": place}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type", "") == "item" and locked == "" and not place.is_empty()


func _drop_data(_at: Vector2, data: Variant) -> void:
	world.move_item(data["place"], place)


## Two letters for the placeholder icon: a potion's kind and tier ("H1", "M1"), else the first letters
## of the name's first two words ("VR" Viking Round Shield, "Da" Dagger).
static func initials(db: ItemDB, id: String) -> String:
	var it := db.item(id)
	if db.kind(id) == "potion":
		return "%s%d" % [{"hp": "H", "speed": "S"}.get(String(it["restores"]), "M"), int(it["tier"])]
	var words := String(it.get("name", id)).split(" ", false)
	if words.size() >= 2:
		return words[0].substr(0, 1) + words[1].substr(0, 1)
	return String(words[0]).substr(0, 2)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := ThemeDB.fallback_font
	var s := stack()
	if locked != "":
		draw_style_box(HudTheme.box(HudTheme.BACKGROUND, HudTheme.BORDER, HudTheme.SLOT_RADIUS), r)
		return
	if s == null:
		draw_style_box(HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.BORDER, HudTheme.SLOT_RADIUS), r)
		if caption != "":
			draw_string(font, Vector2(0, size.y / 2.0 + 4.0), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, HudTheme.TEXT_MUTED)
		return
	var rarity := clampi(s.rarity, 0, 4)
	var bg: Color = HudTheme.ITEM_KIND.get(world.items.kind(s.id), HudTheme.PANEL_RAISED)
	draw_style_box(HudTheme.box(bg, HudTheme.RARITY[rarity], HudTheme.SLOT_RADIUS, 2), r)
	var big := int(size.y * 0.3)
	draw_string(font, Vector2(0, size.y / 2.0 + big * 0.35), initials(world.items, s.id), HORIZONTAL_ALIGNMENT_CENTER,
		size.x, big, HudTheme.TEXT_BRIGHT)
	if s.count > 1:
		draw_string(font, Vector2(0, size.y - 5.0), str(s.count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5.0, 11, HudTheme.TEXT)
	_draw_shape(String(HudTheme.RARITY_SHAPES[rarity]), Vector2(size.x - 9.0, 9.0), HudTheme.RARITY[rarity])


## The rarity's corner mark (INV-05: shape as well as colour).
func _draw_shape(shape: String, c: Vector2, col: Color) -> void:
	match shape:
		"dot":
			draw_circle(c, 3.0, col)
		"diamond":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)]), col)
		"star":
			var pts := PackedVector2Array()
			for k in 10:
				var rad := 5.0 if k % 2 == 0 else 2.2
				var a := -PI / 2.0 + k * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			draw_colored_polygon(pts, col)
		"crown":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 4), c + Vector2(-5, -3), c + Vector2(-2.5, 0),
				c + Vector2(0, -4), c + Vector2(2.5, 0), c + Vector2(5, -3), c + Vector2(5, 4)]), col)

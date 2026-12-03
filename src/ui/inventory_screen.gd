class_name InventoryScreen
extends HBoxContainer
## The I screen (UI-15, GDD §11.1): every member's pack (25 slots each, with its weight against 240)
## and the party's 60 shared equipment slots, all at once, so items can be dragged between them
## (INV-04). The shared slots can't be used during a fight (INV-01).

const SLOT := 40.0
const GAP := 4
const PACK_COLS := 13    # 25 slots in two rows: 13 × 40 + 12 × 4 = 568 px
const SHARED_COLS := 10  # 60 slots in six rows: 10 × 40 + 9 × 4 = 436 px

var world: WorldSim
var pack_labels: Array[Label] = []
var detail_label: Label


func setup(p_world: WorldSim) -> void:
	world = p_world
	add_theme_constant_override("separation", 16)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 3)
	add_child(left)
	for i in world.combat.members.size():
		var l := HudTheme.label("", 12, HudTheme.TEXT)
		left.add_child(l)
		pack_labels.append(l)
		var grid := _grid("Pack%d" % (i + 1), PACK_COLS)
		left.add_child(grid)
		for k in world.inventory.packs[i].size():
			_add_slot(grid, Inventory.pack_at(i, k))
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0, 2)
		left.add_child(spacer)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	var head := HudTheme.label("SHARED EQUIPMENT  ·  60 slots, no weight", 12, HudTheme.ACCENT)
	head.tooltip_text = "Weapons, armor, shields and rings only. Not during a fight (INV-01)."
	right.add_child(head)
	var shared := _grid("Shared", SHARED_COLS)
	right.add_child(shared)
	for k in world.inventory.shared.size():
		_add_slot(shared, Inventory.shared_at(k))
	right.add_child(HudTheme.label("Drag items between packs, the shared slots, party cards\nand the character sheet. Tap a potion or food to use it.\nRight-click or long-press for details.", 11, HudTheme.TEXT_MUTED))
	detail_label = HudTheme.label("", 12, HudTheme.TEXT)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	detail_label.custom_minimum_size = Vector2(420, 0)
	right.add_child(detail_label)


func _grid(node_name: String, cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.name = node_name
	g.columns = cols
	g.add_theme_constant_override("h_separation", GAP)
	g.add_theme_constant_override("v_separation", GAP)
	return g


func _add_slot(grid: GridContainer, place: Dictionary) -> void:
	var s := ItemSlot.new(world, place, SLOT)
	s.details.connect(_on_details)
	grid.add_child(s)


func _on_details(text: String) -> void:
	if text != "":
		detail_label.text = text


func refresh() -> void:
	var limit := world.inventory.weight_limit()
	for i in pack_labels.size():
		var w := world.inventory.weight(i)
		pack_labels[i].text = "%d  %s  ·  weight %s / %d" % [i + 1, PartyCard.who(world.combat.members[i]), InventoryPanel._num(w), roundi(limit)]
		pack_labels[i].add_theme_color_override("font_color", HudTheme.OVER_LIMIT if w > limit else HudTheme.TEXT)

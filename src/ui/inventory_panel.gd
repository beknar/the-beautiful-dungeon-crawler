class_name InventoryPanel
extends PanelContainer
## The right column's inventory (UI-10, Q-21, GDD §14.1): the selected member's pack as 5 × 3 slots on
## two pages (25 items, so page 2 has 10 slots and 5 locked), their weight against 240 (red when
## over, MOV-11), the party's gold, and a details line for the item last long-pressed or right-clicked.

const COLS := 5
const PER_PAGE := 15
const SLOT := 56.0
const GAP := 7   # 5 × 56 + 4 × 7 = 308, the column's inner width

var world: WorldSim
var member := 0
var page := 0
var slots: Array[ItemSlot] = []
var title: Label
var page_label: Label
var weight_label: Label
var gold_label: Label
var detail_label: Label


func setup(p_world: WorldSim) -> void:
	world = p_world
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	title = HudTheme.label("INVENTORY", 14, HudTheme.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	head.add_child(_page_button("Prev", "‹", -1))
	page_label = HudTheme.label("1 / 2", 12, HudTheme.TEXT_MUTED)
	head.add_child(page_label)
	head.add_child(_page_button("Next", "›", 1))
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	v.add_child(grid)
	for k in PER_PAGE:
		var s := ItemSlot.new(world, {}, SLOT)
		s.details.connect(show_details)
		grid.add_child(s)
		slots.append(s)
	var foot := HBoxContainer.new()
	v.add_child(foot)
	weight_label = HudTheme.label("", 12, HudTheme.TEXT)
	weight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(weight_label)
	gold_label = HudTheme.label("", 12, HudTheme.ACCENT)
	foot.add_child(gold_label)
	detail_label = HudTheme.label("Tap a potion or food to use it. Drag to move or equip.", 11, HudTheme.TEXT_MUTED)
	detail_label.clip_text = true
	detail_label.custom_minimum_size = Vector2(300, 0)
	v.add_child(detail_label)
	show_member(0)


func _page_button(node_name: String, text: String, step: int) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.tooltip_text = "Page %s" % ("back" if step < 0 else "forward")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, 28)
	HudTheme.style_button(b, 14)
	b.pressed.connect(func(): set_page(page + step))
	return b


## Shows member i's pack (the selected party member).
func show_member(i: int) -> void:
	member = i
	set_page(page)


func pages() -> int:
	return ceili(float(world.inventory.packs[member].size()) / PER_PAGE)


func set_page(p: int) -> void:
	page = clampi(p, 0, pages() - 1)
	var n: int = world.inventory.packs[member].size()
	for k in PER_PAGE:
		var idx := page * PER_PAGE + k
		var s := slots[k]
		s.locked = "" if idx < n else "Packs hold %d items" % n
		s.set_place(Inventory.pack_at(member, idx) if idx < n else {})
	page_label.text = "%d / %d" % [page + 1, pages()]


func show_details(text: String) -> void:
	if text != "":
		detail_label.text = text
		detail_label.tooltip_text = text


func refresh() -> void:
	title.text = "INVENTORY  ·  %s" % PartyCard.who(world.combat.members[member])
	var w := world.inventory.weight(member)
	var limit := world.inventory.weight_limit()
	weight_label.text = "Weight %s / %d" % [_num(w), roundi(limit)]
	weight_label.add_theme_color_override("font_color", HudTheme.OVER_LIMIT if w > limit else HudTheme.TEXT)
	weight_label.tooltip_text = "Over the limit: the party can't run or flee, and steps take twice as long" if w > limit else ""
	gold_label.text = "Gold %d" % world.inventory.gold


static func _num(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v

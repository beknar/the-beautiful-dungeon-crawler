class_name QuestPanel
extends PanelContainer
## The quest list in the right column (UI-09, GDD §14.1): the tracked quest expanded, its steps checked
## off with counts; the others collapsed to their name and progress. Clicking a quest tracks it.

var world: WorldSim
var list: VBoxContainer
var _sig := ""


func setup(p_world: WorldSim, rect: Rect2) -> void:
	world = p_world
	name = "Quests"
	position = rect.position
	size = rect.size
	custom_minimum_size = rect.size
	add_theme_stylebox_override("panel", HudTheme.box(HudTheme.PANEL, HudTheme.BORDER, HudTheme.PANEL_RADIUS, 1, 16))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(HudTheme.label("QUESTS", 14, HudTheme.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	list = VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	refresh()


func _process(_delta: float) -> void:
	if world != null:
		refresh()


## Rebuilds the list when the quest log changed.
func refresh() -> void:
	var q := world.campaign.quests
	var sig := str(q.state) + q.tracked
	if sig == _sig:
		return
	_sig = sig
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if q.state.is_empty():
		list.add_child(HudTheme.label("No quests yet.", 13, HudTheme.TEXT_MUTED))
		return
	var ids: Array = q.state.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:   # the tracked one first, then active, then done
		return _rank(a) < _rank(b))
	for id: String in ids:
		list.add_child(_entry(id))


func _rank(id: String) -> int:
	var q := world.campaign.quests
	return 0 if id == q.tracked else (1 if q.is_active(id) else 2)


func _entry(id: String) -> Control:
	var q := world.campaign.quests
	var rec: Dictionary = q.data[id]
	var st: Dictionary = q.state[id]
	var v := VBoxContainer.new()
	v.name = "Quest_" + id
	var head := Button.new()
	head.name = "Head"
	head.flat = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_NONE
	var steps: Array = rec["steps"]
	var done := q.is_done(id)
	head.text = "%s%s  %s" % ["▾ " if id == q.tracked else "▸ ", rec["name"],
		"✓" if done else "%d/%d" % [int(st["step"]), steps.size()]]
	head.add_theme_font_size_override("font_size", 14)
	head.add_theme_color_override("font_color", HudTheme.TEXT_BRIGHT if not done else HudTheme.TEXT_MUTED)
	head.pressed.connect(func() -> void:
		if q.is_active(id):
			q.tracked = id)
	v.add_child(head)
	if id != q.tracked:
		return v
	var about := HudTheme.label(String(rec.get("summary", "")), 12, HudTheme.TEXT_MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(280, 0)
	v.add_child(about)
	for i in steps.size():
		if i > int(st["step"]):
			break   # steps not reached yet stay hidden
		var s: Dictionary = steps[i]
		var text := String(s["text"])
		if i == int(st["step"]) and int(s.get("count", 1)) > 1:
			text += " (%d/%d)" % [int(st["count"]), int(s["count"])]
		var l := HudTheme.label(("☑ " if i < int(st["step"]) or done else "☐ ") + text, 13,
			HudTheme.TEXT_MUTED if i < int(st["step"]) else HudTheme.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(280, 0)
		v.add_child(l)
	return v

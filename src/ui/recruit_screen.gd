class_name RecruitScreen
extends Control
## The recruitment screen (PTY-04, UI-11, Q-101): a survivor met on floors 1-4 asks to join. The
## player picks their class, a name (an unused one is suggested) and their looks (placeholders until
## portraits arrive; looks someone already has are greyed out). Join is offered once the choice is
## allowed: no two members share a name or looks. "Not now" leaves the survivor waiting. The owning
## screen pauses the game while it's open and does the joining (the signals below). No cinematic yet.

signal joined(cls: String, member_name: String, looks: String)
signal declined

const WIDTH := 520.0

## Why a name and looks can't be used, or "" (Campaign.recruit_block), set by the owning screen.
var block: Callable = func(_n: String, _l: String) -> String: return ""
var panel: PanelContainer
var class_buttons: Dictionary[String, Button] = {}
var look_buttons: Dictionary[String, Button] = {}
var name_edit: LineEdit
var join_button: Button
var not_now_button: Button
var note: Label
var chosen_class := ""
var chosen_looks := ""


func _init() -> void:
	name = "RecruitScreen"
	size = Vector2(DisplaySettings.BASE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(HudTheme.BACKGROUND, 0.7)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	var s := HudTheme.box(HudTheme.PANEL, HudTheme.ACCENT, HudTheme.PANEL_RADIUS, 1, 24)
	s.content_margin_top = 20
	s.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", s)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var title := HudTheme.label("A SURVIVOR", 20, HudTheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var intro := HudTheme.label("Someone else made it down here and wants to come with you. Who are they?", 14, HudTheme.TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(WIDTH - 48, 0)
	v.add_child(intro)
	v.add_child(HudTheme.label("Class", 14, HudTheme.TEXT_MUTED))
	var classes := HFlowContainer.new()
	classes.name = "Classes"
	classes.add_theme_constant_override("h_separation", 6)
	classes.add_theme_constant_override("v_separation", 6)
	v.add_child(classes)
	v.add_child(HudTheme.label("Name", 14, HudTheme.TEXT_MUTED))
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.custom_minimum_size = Vector2(0, 40)
	name_edit.add_theme_font_size_override("font_size", 16)
	name_edit.text_changed.connect(func(_t: String) -> void: _update())
	name_edit.text_submitted.connect(func(_t: String) -> void: _join())   # Enter joins when allowed
	v.add_child(name_edit)
	v.add_child(HudTheme.label("Looks", 14, HudTheme.TEXT_MUTED))
	var looks_row := HFlowContainer.new()
	looks_row.name = "Looks"
	looks_row.add_theme_constant_override("h_separation", 6)
	looks_row.add_theme_constant_override("v_separation", 6)
	v.add_child(looks_row)
	note = HudTheme.label("", 13, HudTheme.TEXT_MUTED)
	v.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	v.add_child(buttons)
	join_button = _button("Join", _join)
	join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(join_button)
	not_now_button = _button("Not now", func() -> void: declined.emit())
	not_now_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(not_now_button)
	panel.resized.connect(func() -> void:
		panel.reset_size()
		panel.position = ((size - panel.size) / 2.0).round())


## The classes to offer (balance.json CLASSES) and the longest name allowed (data/party.json).
func set_classes(classes: Array, name_max: int) -> void:
	var row: HFlowContainer = panel.find_child("Classes", true, false)
	for c in row.get_children():
		c.queue_free()
	class_buttons.clear()
	for cls: String in classes:
		var b := _toggle(cls)
		b.pressed.connect(func() -> void: choose_class(cls))
		row.add_child(b)
		class_buttons[cls] = b
	name_edit.max_length = name_max


## Esc, Start or B is "Not now", even while the name field has the keyboard.
func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu")):
		get_viewport().set_input_as_handled()
		declined.emit()


func _join() -> void:
	if not join_button.disabled:
		joined.emit(chosen_class, name_edit.text.strip_edges(), chosen_looks)


## The looks to offer (data/party.json `looks`: id, label, colour).
func set_looks(looks: Array) -> void:
	var row: HFlowContainer = panel.find_child("Looks", true, false)
	for c in row.get_children():
		c.queue_free()
	look_buttons.clear()
	for l: Dictionary in looks:
		var id := String(l["id"])
		var b := _toggle(String(l["label"]))
		b.name = "Look_" + id
		var swatch := HudTheme.box(Color(String(l["color"])), HudTheme.BORDER, HudTheme.SLOT_RADIUS, 2)
		b.add_theme_stylebox_override("normal", swatch)
		b.pressed.connect(func() -> void: choose_looks(id))
		row.add_child(b)
		look_buttons[id] = b


## Shows the screen with a suggested name; `taken` looks are greyed out.
func open(suggested_name: String, taken: Array) -> void:
	chosen_class = ""
	chosen_looks = ""
	name_edit.text = suggested_name
	for id: String in look_buttons:
		look_buttons[id].disabled = id in taken
		look_buttons[id].button_pressed = false
	for cls: String in class_buttons:
		class_buttons[cls].button_pressed = false
	for id: String in look_buttons:   # the first free looks to start with
		if not look_buttons[id].disabled:
			choose_looks(id)
			break
	visible = true
	_update()
	if not class_buttons.is_empty():
		class_buttons.values()[0].grab_focus()


func close() -> void:
	visible = false


func choose_class(cls: String) -> void:
	chosen_class = cls
	for c: String in class_buttons:
		class_buttons[c].button_pressed = c == cls
	_update()


func choose_looks(id: String) -> void:
	if look_buttons.has(id) and look_buttons[id].disabled:
		return
	chosen_looks = id
	for l: String in look_buttons:
		look_buttons[l].button_pressed = l == id
	_update()


## Join is offered once a class is picked and the name and looks are free.
func _update() -> void:
	var why := "Pick a class" if chosen_class == "" else String(block.call(name_edit.text, chosen_looks))
	join_button.disabled = why != ""
	note.text = why


func _toggle(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 40)
	HudTheme.style_button(b, 14)
	return b


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	HudTheme.style_button(b)
	b.pressed.connect(action)
	return b

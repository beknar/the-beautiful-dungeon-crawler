class_name DialogScreen
extends Control
## A dialogue (QST-01, QST-03): what a quest NPC says or a thing shows, and a choice when the quest asks
## for one. The owning screen pauses the game while it's open and passes the answer to
## WorldSim.answer_dialog. Esc or "Close" closes a dialogue without choices; a choice must be made to
## close one that has them (they can be made later, by using the thing again).

signal answered(choice: String)

const WIDTH := 520.0

var title_label: Label
var text_label: Label
var options_box: VBoxContainer


func _init() -> void:
	name = "DialogScreen"
	size = Vector2(DisplaySettings.BASE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(HudTheme.BACKGROUND, 0.6)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	var s := HudTheme.box(HudTheme.PANEL, HudTheme.ACCENT, HudTheme.PANEL_RADIUS, 1, 24)
	s.content_margin_top = 20
	s.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", s)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.position = Vector2((size.x - WIDTH) / 2.0, 220)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	title_label = HudTheme.label("", 20, HudTheme.ACCENT)
	v.add_child(title_label)
	text_label = HudTheme.label("", 15, HudTheme.TEXT)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(WIDTH - 48, 0)
	v.add_child(text_label)
	options_box = VBoxContainer.new()
	options_box.name = "Options"
	options_box.add_theme_constant_override("separation", 8)
	v.add_child(options_box)


## Shows dialogue `d` ({title, text, options: {key: label}}).
func open(d: Dictionary) -> void:
	title_label.text = String(d.get("title", ""))
	text_label.text = String(d.get("text", ""))
	for c in options_box.get_children():
		options_box.remove_child(c)
		c.queue_free()
	var options: Dictionary = d.get("options", {})
	if options.is_empty():
		options = {"": "Close"}
	for key: String in options:
		var b := Button.new()
		b.name = "Option_" + (key if key != "" else "close")
		b.text = String(options[key])
		b.custom_minimum_size = Vector2(0, 40)
		b.focus_mode = Control.FOCUS_ALL   # a gamepad moves between the options and presses one (ui_accept)
		HudTheme.style_button(b, 15)
		b.pressed.connect(func() -> void: answered.emit(key))
		options_box.add_child(b)
	visible = true
	(options_box.get_child(0) as Button).grab_focus.call_deferred()


func close() -> void:
	visible = false


## Esc closes a dialogue with no choice to make; 1-9 pick an option.
func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	var keys := options_box.get_children()
	if (event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel")) and keys.size() == 1 \
			and String(keys[0].name) == "Option_close":   # Esc, or a gamepad's B or Start
		answered.emit("")
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey:
		return
	var k: int = (event as InputEventKey).keycode - KEY_1
	if k >= 0 and k < keys.size():
		(keys[k] as Button).pressed.emit()
		get_viewport().set_input_as_handled()

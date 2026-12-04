class_name GameMenu
extends Control
## The Esc / Start menu (GDD §14.3, §15; UI-13): Resume, Save game, Load game, New game, Options and
## Quit. Options sets the window mode and resolution (NFR-RES-01), applied at once and saved for the
## next session. Save and Load list the three slots (and, for Load, the autosave) (SAV-01, Q-101);
## loading and a new game ask first. The screen that owns the menu pauses the game while it's open and
## does the saving and loading (the signals below); the menu never touches the world.

signal closed
signal save_requested(slot: int)
signal load_requested(slot: int)   # 0 = the autosave
signal new_game_requested

const WIDTH := 400.0

var settings_path := DisplaySettings.PATH
## Whether Options may change the real window. Off for a screen that isn't the game's own (tests),
## and where the platform sizes the window (Web, Android).
var window_control := false
## One line about a save slot (SaveGame.describe), set by the owning screen.
var describe_slot: Callable = func(_slot: int) -> String: return "Empty"
var settings: DisplaySettings
var volume_sliders: Dictionary[String, HSlider] = {}
var panel: PanelContainer
var main_page: VBoxContainer
var options_page: VBoxContainer
var save_page: VBoxContainer
var load_page: VBoxContainer
var confirm_page: VBoxContainer
var resume_button: Button
var save_button: Button
var load_button: Button
var new_game_button: Button
var options_button: Button
var quit_button: Button
var back_button: Button
var save_slots: Array[Button] = []   # slots 1-3
var load_slots: Array[Button] = []   # autosave, then slots 1-3
var confirm_label: Label
var confirm_yes: Button
var mode_select: OptionButton
var resolution_select: OptionButton
var note: Label
var _choices: Array[Vector2i] = []
var _confirm_action := Callable()
var _confirm_from: VBoxContainer


func _init() -> void:
	name = "GameMenu"
	size = Vector2(DisplaySettings.BASE)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under the menu can be clicked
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
	var pages := VBoxContainer.new()
	panel.add_child(pages)
	main_page = _page("MENU")
	pages.add_child(main_page)
	resume_button = _button(main_page, "Resume", close)
	save_button = _button(main_page, "Save game", show_save)
	load_button = _button(main_page, "Load game", show_load)
	new_game_button = _button(main_page, "New game", func() -> void:
		ask("Start a new game? Progress since your last save is lost.", main_page, new_game_requested.emit))
	options_button = _button(main_page, "Options", show_options)
	quit_button = _button(main_page, "Quit to desktop", func() -> void: get_tree().quit())
	quit_button.visible = not OS.has_feature("web")   # a browser tab can't close itself
	save_page = _page("SAVE GAME")
	pages.add_child(save_page)
	for slot in range(1, SaveGame.SLOTS + 1):
		save_slots.append(_button(save_page, "", func() -> void: save_requested.emit(slot)))
	_button(save_page, "Back", back)
	save_page.visible = false
	load_page = _page("LOAD GAME")
	pages.add_child(load_page)
	for slot in range(0, SaveGame.SLOTS + 1):
		load_slots.append(_button(load_page, "", func() -> void:
			ask("Load this save? Progress since your last save is lost.", load_page, load_requested.emit.bind(slot))))
	_button(load_page, "Back", back)
	load_page.visible = false
	confirm_page = _page("ARE YOU SURE?")
	pages.add_child(confirm_page)
	confirm_label = HudTheme.label("", 14, HudTheme.TEXT)
	confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm_label.custom_minimum_size = Vector2(WIDTH - 48, 0)
	confirm_page.add_child(confirm_label)
	confirm_yes = _button(confirm_page, "Yes", func() -> void:
		var act := _confirm_action
		_confirm_action = Callable()
		if act.is_valid():
			act.call())
	_button(confirm_page, "No", back)
	confirm_page.visible = false
	options_page = _page("OPTIONS")
	pages.add_child(options_page)
	mode_select = _select(options_page, "Display mode")
	mode_select.add_item("Windowed")
	mode_select.add_item("Fullscreen")
	mode_select.item_selected.connect(_on_mode_selected)
	resolution_select = _select(options_page, "Resolution")
	resolution_select.item_selected.connect(_on_resolution_selected)
	note = HudTheme.label("", 13, HudTheme.TEXT_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(WIDTH - 48, 0)
	options_page.add_child(note)
	for bus: String in ["Master", "Music", "SFX"]:   # AUD-02: volume per bus
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var what := HudTheme.label({"Master": "Volume", "Music": "Music", "SFX": "Sound effects"}[bus], 14, HudTheme.TEXT_MUTED)
		what.custom_minimum_size = Vector2(120, 0)
		row.add_child(what)
		var slider := HSlider.new()
		slider.name = "Volume" + bus
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size = Vector2(0, 22)
		row.add_child(slider)
		slider.value_changed.connect(func(v: float) -> void:   # heard at once, saved when the drag ends
			settings.volume[bus] = v
			settings.apply_audio())
		slider.drag_ended.connect(func(_changed: bool) -> void: _save_volume())
		slider.focus_exited.connect(_save_volume)   # a keyboard or gamepad change
		options_page.add_child(row)
		volume_sliders[bus] = slider
	back_button = _button(options_page, "Back", back)
	options_page.visible = false
	panel.resized.connect(_center_panel)


## Fits the panel to the page showing (a PanelContainer outside a container only ever grows) and
## centres it.
func _center_panel() -> void:
	panel.reset_size()
	panel.position = ((size - panel.size) / 2.0).round()


func open() -> void:
	visible = true
	show_main()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Esc / Start / B: a question goes back to the page that asked it; another page goes back to the
## menu; the menu closes.
func back() -> void:
	if confirm_page.visible:
		_show(_confirm_from)
	elif options_page.visible:
		show_main()
		options_button.grab_focus()
	elif save_page.visible:
		show_main()
		save_button.grab_focus()
	elif load_page.visible:
		show_main()
		load_button.grab_focus()
	else:
		close()


func show_main() -> void:
	_show(main_page)
	resume_button.grab_focus()


## The Save page: the three slots, each saying what's in it now.
func show_save() -> void:
	refresh_slots()
	_show(save_page)
	save_slots[0].grab_focus()


## The Load page: the autosave and the three slots; empty ones can't be chosen.
func show_load() -> void:
	refresh_slots()
	_show(load_page)
	for b in load_slots:
		if not b.disabled:
			b.grab_focus()
			return


func refresh_slots() -> void:
	for i in save_slots.size():
		save_slots[i].text = "Slot %d  ·  %s" % [i + 1, describe_slot.call(i + 1)]
	for i in load_slots.size():
		var what: String = describe_slot.call(i)
		load_slots[i].text = "%s  ·  %s" % ["Autosave" if i == 0 else "Slot %d" % i, what]
		load_slots[i].disabled = what == "Empty"


## Asks `question` with Yes and No; Yes runs `action`, No goes back to `from`.
func ask(question: String, from: VBoxContainer, action: Callable) -> void:
	confirm_label.text = question
	_confirm_action = action
	_confirm_from = from
	_show(confirm_page)
	confirm_yes.grab_focus()


func _show(page: VBoxContainer) -> void:
	for p in [main_page, options_page, save_page, load_page, confirm_page]:
		p.visible = p == page
	_center_panel()


func show_options() -> void:
	settings = DisplaySettings.load_from(settings_path)
	var window := get_window()
	if window_control and window != null:   # show what the window really is
		settings.fullscreen = window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		if window.mode == Window.MODE_WINDOWED:   # not maximized: keep the saved size for that
			settings.resolution = window.size
	_fill_options()
	_show(options_page)
	if mode_select.disabled:
		back_button.grab_focus()
	else:
		mode_select.grab_focus()


func _fill_options() -> void:
	var limit := Vector2i(16384, 16384)   # nothing to measure against: list them all
	var window := get_window()
	if window_control and window != null:
		limit = DisplaySettings.window_limit(window)
	_choices = DisplaySettings.choices(limit, settings.resolution)
	resolution_select.clear()
	for r: Vector2i in _choices:
		resolution_select.add_item(DisplaySettings.label(r))
	resolution_select.select(_choices.find(settings.resolution))
	mode_select.select(1 if settings.fullscreen else 0)
	for bus: String in volume_sliders:
		volume_sliders[bus].set_value_no_signal(float(settings.volume[bus]))
	var resizable := window_control
	mode_select.disabled = not resizable
	resolution_select.disabled = not resizable or settings.fullscreen
	for sel: OptionButton in [mode_select, resolution_select]:   # a control that's off looks off
		sel.modulate.a = 0.45 if sel.disabled else 1.0
	if not resizable and DisplaySettings.embedded():
		note.text = "Playing inside the editor's Game tab, the editor sets the window. To change it here, turn off \"Embed Game on Next Play\" in the Game tab's menu, or run the game on its own."
	elif not resizable:
		note.text = "The window size is set by the browser or device here."
	elif settings.fullscreen:
		note.text = "Fullscreen uses your screen's resolution. The game scales to fit it."
	else:
		note.text = "The game scales to fit the window, with bars if its shape isn't 16:10."


func _on_mode_selected(i: int) -> void:
	settings.fullscreen = i == 1
	_store()


func _on_resolution_selected(i: int) -> void:
	if i >= 0 and i < _choices.size():
		settings.resolution = _choices[i]
		_store()


func _save_volume() -> void:
	if settings == null:
		return
	var err := settings.save(settings_path)
	if err != OK:
		push_warning("GameMenu: couldn't save the volume (error %d)" % err)


func _store() -> void:
	if window_control:
		settings.apply(get_window())
	var err := settings.save(settings_path)
	if err != OK:
		push_warning("GameMenu: couldn't save %s (error %d)" % [settings_path, err])
	_fill_options()


# --- Building -------------------------------------------------------------------------------

func _page(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var t := HudTheme.label(title, 20, HudTheme.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	return v


func _button(page: VBoxContainer, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	HudTheme.style_button(b)
	b.pressed.connect(action)
	page.add_child(b)
	return b


func _select(page: VBoxContainer, title: String) -> OptionButton:
	var row := HBoxContainer.new()
	var l := HudTheme.label(title, 15, HudTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(190, 40)
	HudTheme.style_button(o)
	row.add_child(o)
	page.add_child(row)
	return o

class_name GameMenu
extends Control
## The Esc / Start menu (GDD §14.3, §15; UI-13): Resume, Options and Quit. Options sets the window mode
## and resolution (NFR-RES-01), applied at once and saved for the next session. The screen that owns
## the menu pauses the game while it's open.

signal closed

const WIDTH := 400.0

var settings_path := DisplaySettings.PATH
## Whether Options may change the real window. Off for a screen that isn't the game's own (tests),
## and where the platform sizes the window (Web, Android).
var window_control := false
var settings: DisplaySettings
var panel: PanelContainer
var main_page: VBoxContainer
var options_page: VBoxContainer
var resume_button: Button
var options_button: Button
var quit_button: Button
var back_button: Button
var mode_select: OptionButton
var resolution_select: OptionButton
var note: Label
var _choices: Array[Vector2i] = []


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
	options_button = _button(main_page, "Options", show_options)
	quit_button = _button(main_page, "Quit to desktop", func() -> void: get_tree().quit())
	quit_button.visible = not OS.has_feature("web")   # a browser tab can't close itself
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


## Esc / Start / B: the options page goes back to the menu; the menu closes.
func back() -> void:
	if options_page.visible:
		show_main()
		options_button.grab_focus()
	else:
		close()


func show_main() -> void:
	options_page.visible = false
	main_page.visible = true
	_center_panel()
	resume_button.grab_focus()


func show_options() -> void:
	settings = DisplaySettings.load_from(settings_path)
	var window := get_window()
	if window_control and window != null:   # show what the window really is
		settings.fullscreen = window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		if window.mode == Window.MODE_WINDOWED:   # not maximized: keep the saved size for that
			settings.resolution = window.size
	_fill_options()
	main_page.visible = false
	options_page.visible = true
	_center_panel()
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
	var resizable := window_control
	mode_select.disabled = not resizable
	resolution_select.disabled = not resizable or settings.fullscreen
	if not resizable:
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

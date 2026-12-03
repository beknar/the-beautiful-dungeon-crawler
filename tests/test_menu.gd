extends GutTest
## The Esc / Start menu and the display options (UI-13, NFR-RES-01, GDD §14.3, §18).

const TEST_PATH := "user://test_settings.cfg"

var screen: MainScreen


func before_each() -> void:
	screen = MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
	add_child_autofree(screen)
	screen.menu.settings_path = TEST_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _press(e: InputEvent) -> void:
	screen._unhandled_input(e)


func test_escape_opens_the_menu_and_pauses() -> void:
	var messages := screen.world.messages.size()
	_press(_key(KEY_ESCAPE))
	assert_true(screen.menu.visible)
	assert_true(screen.world.clock.paused, "the game waits while the menu is open")
	assert_true(screen.menu.main_page.visible)
	assert_eq(screen.world.messages.size(), messages, "opening the menu doesn't log 'Paused.'")
	screen._refresh(0.0)
	assert_false(screen.pause_banner.visible, "the menu covers the pause banner")
	_press(_key(KEY_ESCAPE))
	assert_false(screen.menu.visible)
	assert_false(screen.world.clock.paused, "the game goes on")


func test_a_paused_game_stays_paused_after_the_menu() -> void:   # CTL-03
	_press(_key(KEY_P))
	_press(_key(KEY_ESCAPE))
	screen.menu.resume_button.pressed.emit()
	assert_false(screen.menu.visible)
	assert_true(screen.world.clock.paused)


func test_start_opens_and_b_closes() -> void:   # GDD §15 gamepad
	_press(_pad(JOY_BUTTON_START))
	assert_true(screen.menu.visible)
	_press(_pad(JOY_BUTTON_B))
	assert_false(screen.menu.visible)
	assert_true(_pad(JOY_BUTTON_A).is_action_pressed("ui_accept"), "A presses the focused menu button")


func test_escape_closes_the_full_map_before_opening_the_menu() -> void:
	_press(_key(KEY_M))
	_press(_key(KEY_ESCAPE))
	assert_false(screen.full_map.visible)
	assert_false(screen.menu.visible)


func test_the_menu_blocks_game_keys() -> void:
	var w := screen.world
	var p := w.party.pos
	var f := w.party.facing
	_press(_key(KEY_ESCAPE))
	for k in [KEY_W, KEY_E, KEY_P, KEY_M, KEY_3]:
		_press(_key(k))
	assert_eq(w.party.pos, p)
	assert_eq(w.party.facing, f)
	assert_false(screen.full_map.visible)
	assert_eq(screen.selected, 0)
	assert_true(w.clock.paused, "P doesn't unpause under the menu")


func test_the_menu_covers_the_screen_and_takes_clicks() -> void:
	assert_eq(screen.menu.size, Vector2(1440, 900))
	assert_eq(screen.menu.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(screen.menu.get_index(), screen.get_child_count() - 1, "drawn over everything")


func test_options_page_and_back() -> void:
	_press(_key(KEY_ESCAPE))
	screen.menu.options_button.pressed.emit()
	assert_true(screen.menu.options_page.visible)
	assert_false(screen.menu.main_page.visible)
	assert_gt(screen.menu.resolution_select.item_count, 4, "common resolutions are offered")
	_press(_key(KEY_ESCAPE))
	assert_true(screen.menu.visible, "Esc on the options page goes back, not out")
	assert_true(screen.menu.main_page.visible)
	_press(_key(KEY_ESCAPE))
	assert_false(screen.menu.visible)


func test_choosing_a_resolution_is_saved() -> void:
	_press(_key(KEY_ESCAPE))
	screen.menu.show_options()
	var i := screen.menu._choices.find(Vector2i(1920, 1080))
	assert_gte(i, 0)
	screen.menu.resolution_select.item_selected.emit(i)
	assert_eq(DisplaySettings.load_from(TEST_PATH).resolution, Vector2i(1920, 1080))
	screen.menu.mode_select.item_selected.emit(1)
	assert_true(DisplaySettings.load_from(TEST_PATH).fullscreen)
	assert_eq(screen.menu.resolution_select.get_item_text(screen.menu.resolution_select.selected), "1920 × 1080")


func test_a_test_screen_never_touches_the_real_window() -> void:
	assert_false(screen.menu.window_control, "only the game's own screen (the current scene) sizes the window")
	_press(_key(KEY_ESCAPE))
	screen.menu.show_options()
	assert_true(screen.menu.mode_select.disabled)
	assert_true(screen.menu.back_button.has_focus(), "focus skips the greyed-out options")


func test_the_panel_fits_each_page() -> void:
	_press(_key(KEY_ESCAPE))
	await get_tree().process_frame
	var main_h := screen.menu.panel.size.y
	screen.menu.show_options()
	await get_tree().process_frame
	assert_lt(screen.menu.panel.size.y, main_h, "the options page is shorter than the menu: no empty space under Back")
	screen.menu.back_button.pressed.emit()
	await get_tree().process_frame
	assert_eq(screen.menu.panel.size.y, main_h, "the whole menu fits again")
	assert_true(screen.menu.options_button.has_focus(), "Back returns to Options")
	var centre := screen.menu.panel.position + screen.menu.panel.size / 2.0
	assert_almost_eq(centre.x, 720.0, 1.0)
	assert_almost_eq(centre.y, 450.0, 1.0)


func test_the_menu_works_after_game_over() -> void:
	screen.world.combat.game_over = true
	_press(_key(KEY_ESCAPE))
	assert_true(screen.menu.visible)
	_press(_key(KEY_ESCAPE))
	assert_false(screen.menu.visible)


func test_a_bad_settings_file_gives_the_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", "yes")
	cfg.set_value("display", "resolution", "big")
	cfg.save(TEST_PATH)
	var d := DisplaySettings.load_from(TEST_PATH)
	assert_not_null(d)
	assert_false(d.fullscreen)
	assert_eq(d.resolution, Vector2i(1440, 900))


func test_settings_round_trip_and_defaults() -> void:
	var d := DisplaySettings.load_from(TEST_PATH)
	assert_false(d.fullscreen, "no file: windowed")
	assert_eq(d.resolution, Vector2i(1440, 900), "no file: the base resolution")
	d.fullscreen = true
	d.resolution = Vector2i(2560, 1440)
	assert_eq(d.save(TEST_PATH), OK)
	var back := DisplaySettings.load_from(TEST_PATH)
	assert_true(back.fullscreen)
	assert_eq(back.resolution, Vector2i(2560, 1440))
	var cfg := ConfigFile.new()
	cfg.set_value("display", "resolution", Vector2i(10, 10))
	cfg.save(TEST_PATH)
	assert_eq(DisplaySettings.load_from(TEST_PATH).resolution, Vector2i(1440, 900), "a nonsense size is ignored")


func test_choices_fit_the_screen() -> void:
	var c := DisplaySettings.choices(Vector2i(1920, 1080))
	assert_has(c, Vector2i(1280, 720))
	assert_has(c, Vector2i(1440, 900))
	assert_has(c, Vector2i(1920, 1080))
	assert_does_not_have(c, Vector2i(1920, 1200), "taller than the screen")
	assert_does_not_have(c, Vector2i(2560, 1440))
	for i in c.size() - 1:
		assert_lt(c[i].x * c[i].y, c[i + 1].x * c[i + 1].y, "smallest first")


func test_a_hand_sized_window_is_listed() -> void:
	var c := DisplaySettings.choices(Vector2i(1920, 1080), Vector2i(1500, 950))
	assert_has(c, Vector2i(1500, 950))
	assert_eq(c.find(Vector2i(1500, 950)), c.find(Vector2i(1440, 900)) + 1, "in size order")
	var tiny := DisplaySettings.choices(Vector2i(800, 600))
	assert_eq(tiny.size(), 1, "always at least one")
	assert_eq(tiny[0], Vector2i(1280, 720))

extends GutTest
## Keyboard and gamepad controls (GDD §15; CTL-01, CTL-02, CTL-03).

var screen: MainScreen


func before_each() -> void:
	screen = MainScreen.new()
	screen.campaign_seed = 4
	add_child_autofree(screen)


func after_each() -> void:
	for action in Controls.BINDINGS:
		Input.action_release(action)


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


func _settle() -> void:
	for i in 8:
		screen.world.update(0.05)


func _keys_of(action: String) -> Array:
	var out := []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append(e.physical_keycode)
	return out


func test_keyboard_bindings_follow_the_gdd() -> void:   # CTL-01, GDD §15
	var expect := {"move_forward": KEY_W, "move_back": KEY_S, "turn_left": KEY_Q, "turn_right": KEY_E,
		"strafe_left": KEY_A, "strafe_right": KEY_D, "interact": KEY_SPACE, "full_map": KEY_M,
		"menu": KEY_ESCAPE, "pause": KEY_P}
	for action in expect:
		assert_has(_keys_of(action), expect[action], action)


func test_gamepad_bindings_follow_the_gdd() -> void:   # CTL-01, CTL-03
	var buttons := {"interact": JOY_BUTTON_A, "pause": JOY_BUTTON_Y, "full_map": JOY_BUTTON_BACK,
		"menu": JOY_BUTTON_START, "strafe_left": JOY_BUTTON_DPAD_LEFT, "strafe_right": JOY_BUTTON_DPAD_RIGHT,
		"select_prev": JOY_BUTTON_DPAD_UP, "select_next": JOY_BUTTON_DPAD_DOWN}
	for action in buttons:
		var found := false
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton and e.button_index == buttons[action]:
				found = true
		assert_true(found, action)
	var stick := false
	for e in InputMap.action_get_events("move_forward"):
		if e is InputEventJoypadMotion and e.axis == JOY_AXIS_LEFT_Y and e.axis_value < 0.0:
			stick = true
	assert_true(stick, "left stick forward walks forward")


func test_movement_keys_move_the_party() -> void:   # CTL-01, MOV-01..03
	var w := screen.world
	var facing := w.party.facing
	_press(_key(KEY_E))
	assert_eq(w.party.facing, (facing + 1) % 4, "E turns right")
	_settle()
	_press(_key(KEY_Q))
	assert_eq(w.party.facing, facing, "Q turns left")


func test_number_keys_select_members() -> void:   # CTL-02
	_press(_key(KEY_3))
	assert_eq(screen.selected, 2)
	_press(_key(KEY_5))
	assert_eq(screen.selected, 4)
	_press(_pad(JOY_BUTTON_DPAD_DOWN))
	assert_eq(screen.selected, 0, "D-pad down wraps to the first card")
	_press(_pad(JOY_BUTTON_DPAD_UP))
	assert_eq(screen.selected, 4)


func test_pause_key_and_button() -> void:   # CTL-03, TIM-01
	_press(_key(KEY_P))
	assert_true(screen.world.clock.paused)
	screen._refresh(0.0)
	assert_true(screen.pause_banner.visible)
	_press(_pad(JOY_BUTTON_Y))
	assert_false(screen.world.clock.paused)
	screen._refresh(0.0)
	assert_false(screen.pause_banner.visible)


func test_map_key_toggles_the_full_map_and_escape_closes_it() -> void:
	_press(_key(KEY_M))
	assert_true(screen.full_map.visible)
	_press(_key(KEY_ESCAPE))
	assert_false(screen.full_map.visible)


func test_holding_a_key_keeps_turning() -> void:
	var w := screen.world
	var last := w.party.facing
	var turns := 0
	Input.action_press("turn_right")
	for i in 48:   # 0.8 s of 60 fps frames
		screen._process(1.0 / 60.0)
		if w.party.facing != last:
			turns += 1
			last = w.party.facing
	Input.action_release("turn_right")
	assert_between(turns, 3, 4, "a turn every 0.25-0.3 s while held, not one per frame")


func test_a_held_move_into_a_wall_is_reported_once() -> void:
	var w := screen.world
	var p := w.party
	while not w.map.blocks_move(p.pos + FloorMap.DIRS[(p.facing + 3) % 4]):   # walk left to a wall
		w.move(PartyMover.Move.STRAFE_LEFT)
		_settle()
	var before := w.messages.size()
	Input.action_press("strafe_left")
	for i in 10:
		screen._process(0.05)
	Input.action_release("strafe_left")
	assert_eq(w.messages.size(), before + 1, "one bump message, not one per frame")


func test_space_opens_a_door() -> void:   # CTL-01 interact
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "##+##", "##@##", "#####"]), screen.world.dungeon, screen.world.balance)
	screen.world = w
	_press(_key(KEY_SPACE))
	assert_eq(w.map.get_tile(Vector2i(2, 1)), FloorMap.Tile.DOOR_OPEN)

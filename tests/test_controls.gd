extends GutTest
## Keyboard and gamepad controls (GDD §15; CTL-01, CTL-02, CTL-03).

var screen: MainScreen


func before_each() -> void:
	screen = MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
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
			out.append(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)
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
	var axes := {"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"turn_left": [JOY_AXIS_LEFT_X, -1.0], "turn_right": [JOY_AXIS_LEFT_X, 1.0]}
	for action in axes:
		var stick := false
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadMotion and e.axis == axes[action][0] and signf(e.axis_value) == axes[action][1]:
				stick = true
		assert_true(stick, "left stick drives %s" % action)


func test_movement_keys_move_the_party() -> void:   # CTL-01, MOV-01..03
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#...#", "#.@.#", "#...#", "#####"]),
		screen.world.dungeon, screen.world.balance)
	screen.world = w
	var expect := [[KEY_W, Vector2i(2, 1), 0], [KEY_S, Vector2i(2, 2), 0], [KEY_A, Vector2i(1, 2), 0],
		[KEY_D, Vector2i(2, 2), 0], [KEY_E, Vector2i(2, 2), 1], [KEY_Q, Vector2i(2, 2), 0]]
	for step in expect:
		_press(_key(step[0]))
		_press(_key(step[0], false))
		_settle()
		assert_eq(w.party.pos, step[1], OS.get_keycode_string(step[0]))
		assert_eq(w.party.facing, step[2], OS.get_keycode_string(step[0]))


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
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#...#", "#@..#", "#####"]), screen.world.dungeon, screen.world.balance)
	screen.world = w   # the party starts with a wall on its left
	Input.action_press("strafe_left")
	for i in 10:
		screen._process(0.05)
	Input.action_release("strafe_left")
	assert_eq(w.messages.count("A wall blocks the way."), 1, "one bump message, not one per frame")


func test_a_held_move_goes_on_once_the_way_is_clear() -> void:
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#...#", "#@..#", "#####"]), screen.world.dungeon, screen.world.balance)
	screen.world = w   # face west, into the wall
	w.move(PartyMover.Move.TURN_LEFT)
	_settle()
	Input.action_press("move_forward")
	for i in 6:
		screen._process(0.05)
	assert_eq(w.party.pos, Vector2i(1, 2), "blocked by the wall")
	_press(_key(KEY_E))   # turn to face north while W is still held
	for i in 12:
		screen._process(0.05)
	Input.action_release("move_forward")
	assert_eq(w.party.pos, Vector2i(1, 1), "walks on without letting go of W")


func test_the_stick_is_read_as_held_not_as_presses() -> void:   # CTL-01, MOV-04
	var w := screen.world
	var facing := w.party.facing
	for v in [0.55, 0.8, 1.0, 0.6, 0.2, 0.0]:   # one quick flick to the right
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_LEFT_X
		e.axis_value = v
		_press(e)
	assert_eq(w.party.facing, facing, "motion events alone don't queue turns")
	Input.action_press("turn_right", 0.8)
	screen._process(0.0)
	Input.action_release("turn_right")
	assert_eq(w.party.facing, (facing + 1) % 4, "one turn while the stick is pushed")


func test_the_strongest_stick_direction_wins() -> void:
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#...#", "#.@.#", "#...#", "#####"]), screen.world.dungeon, screen.world.balance)
	screen.world = w
	Input.action_press("move_forward", 0.9)
	Input.action_press("turn_right", 0.6)   # pushed forward and a bit to the right
	screen._process(0.0)
	assert_eq(w.party.pos, Vector2i(2, 1), "walks forward")
	assert_eq(w.party.facing, 0, "doesn't turn")


func test_the_key_pressed_last_wins() -> void:
	var w := WorldSim.on_map(FloorMap.from_rows(["#######", "#.....#", "#..@..#", "#.....#", "#######"]), screen.world.dungeon, screen.world.balance)
	screen.world = w
	Input.action_press("strafe_right")
	_press(_key(KEY_D))   # D held
	Input.action_press("move_forward")
	_press(_key(KEY_W))   # then W, still holding D
	for i in 12:
		screen._process(0.05)
	assert_eq(w.party.pos.y, 1, "W, pressed last, keeps winning")


func test_the_full_map_stops_movement() -> void:
	var w := screen.world
	var p := w.party.pos
	var f := w.party.facing
	_press(_key(KEY_M))
	_press(_key(KEY_E))
	_press(_key(KEY_W))
	assert_eq(w.party.pos, p)
	assert_eq(w.party.facing, f)


func test_space_opens_a_door() -> void:   # CTL-01 interact
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "##+##", "##@##", "#####"]), screen.world.dungeon, screen.world.balance)
	screen.world = w
	_press(_key(KEY_SPACE))
	assert_eq(w.map.get_tile(Vector2i(2, 1)), FloorMap.Tile.DOOR_OPEN)

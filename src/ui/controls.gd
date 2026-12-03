class_name Controls
extends RefCounted
## Default keyboard and gamepad bindings (GDD §15; CTL-01, CTL-02, CTL-03). They are installed as
## InputMap actions at startup, so rebinding (CTL-06, Beta) can replace them later without code
## changes. The combat-action keys (F1–F8, CTL-04) come with the combat actions (Vertical Slice).
## Mouse and touch use the on-screen buttons, the movement pad and the view (Q-29, CTL-05).

const DEADZONE := 0.5

## action -> {keys, labels, buttons, axis: [axis, direction]}. `keys` are positions on the keyboard (so
## WASD and the number row work on any layout); `labels` are the letter printed on the key, for
## keys named in hints ("M for the map", "P to pause").
const BINDINGS := {
	"move_forward": {"keys": [KEY_W], "axis": [JOY_AXIS_LEFT_Y, -1.0]},
	"move_back": {"keys": [KEY_S], "axis": [JOY_AXIS_LEFT_Y, 1.0]},
	"turn_left": {"keys": [KEY_Q], "axis": [JOY_AXIS_LEFT_X, -1.0]},
	"turn_right": {"keys": [KEY_E], "axis": [JOY_AXIS_LEFT_X, 1.0]},
	"strafe_left": {"keys": [KEY_A], "buttons": [JOY_BUTTON_DPAD_LEFT]},
	"strafe_right": {"keys": [KEY_D], "buttons": [JOY_BUTTON_DPAD_RIGHT]},
	"interact": {"keys": [KEY_SPACE], "buttons": [JOY_BUTTON_A]},
	"select_1": {"keys": [KEY_1]},
	"select_2": {"keys": [KEY_2]},
	"select_3": {"keys": [KEY_3]},
	"select_4": {"keys": [KEY_4]},
	"select_5": {"keys": [KEY_5]},
	"select_prev": {"buttons": [JOY_BUTTON_DPAD_UP]},
	"select_next": {"buttons": [JOY_BUTTON_DPAD_DOWN]},
	"full_map": {"labels": [KEY_M], "buttons": [JOY_BUTTON_BACK]},
	"menu": {"keys": [KEY_ESCAPE], "buttons": [JOY_BUTTON_START]},
	"pause": {"labels": [KEY_P], "buttons": [JOY_BUTTON_Y]},   # Q-29
	"inventory": {"labels": [KEY_I], "buttons": [JOY_BUTTON_X]},   # UI-15
	"character": {"labels": [KEY_C], "buttons": [JOY_BUTTON_RIGHT_STICK]},   # UI-15
	"rest": {"labels": [KEY_T]},   # SRV-03: rest in a safe room (proposed key, Q-108)
	# Combat actions (CTL-04, CMB-05 order): F1-F8. RT and LT are Attack and Defend; the shoulder
	# combinations (RB + X Cast, ...) are read by MainScreen, since they share the face buttons.
	"act_attack": {"keys": [KEY_F1], "axis": [JOY_AXIS_TRIGGER_RIGHT, 1.0]},
	"act_cast": {"keys": [KEY_F2]},
	"act_use_item": {"keys": [KEY_F3]},
	"act_defend": {"keys": [KEY_F4], "axis": [JOY_AXIS_TRIGGER_LEFT, 1.0]},
	"act_swap_row": {"keys": [KEY_F5]},
	"act_flee": {"keys": [KEY_F6]},
	"act_special": {"keys": [KEY_F7]},
	"act_ultimate": {"keys": [KEY_F8]},
}

## Gamepad shoulder combinations for the other combat actions (GDD §15, Q-29): [shoulder, face
## button, action]. LB + RB fires the ultimate.
const SHOULDER_COMBOS := [
	[JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_X, "cast"],
	[JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y, "use_item"],
	[JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A, "special"],
	[JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_B, "swap_row"],
	[JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_B, "flee"],
]


## The combat action a gamepad button press makes with the shoulder buttons held, or "".
static func shoulder_action(button: int, rb_held: bool, lb_held: bool) -> String:
	if (button == JOY_BUTTON_RIGHT_SHOULDER and lb_held) or (button == JOY_BUTTON_LEFT_SHOULDER and rb_held):
		return "ultimate"
	for c in SHOULDER_COMBOS:
		var held := rb_held if int(c[0]) == JOY_BUTTON_RIGHT_SHOULDER else lb_held
		if held and int(c[1]) == button:
			return String(c[2])
	return ""

## Movement actions and the party move each one sends.
const MOVES := {
	"move_forward": PartyMover.Move.FORWARD,
	"move_back": PartyMover.Move.BACK,
	"turn_left": PartyMover.Move.TURN_LEFT,
	"turn_right": PartyMover.Move.TURN_RIGHT,
	"strafe_left": PartyMover.Move.STRAFE_LEFT,
	"strafe_right": PartyMover.Move.STRAFE_RIGHT,
}


## Gamepad buttons for Godot's built-in menu actions, which have none by default: A presses the
## focused button and B steps back (the Esc menu, UI-13). The D-pad and stick already move focus.
const UI_BUTTONS := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}


## Adds any missing action with its default bindings. Actions that already exist (for example from
## the player's saved bindings) are left alone.
static func install() -> void:
	for action: String in UI_BUTTONS:
		var has_button := false
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventJoypadButton and e.button_index == UI_BUTTONS[action]:
				has_button = true
		if not has_button:
			var b := InputEventJoypadButton.new()
			b.button_index = UI_BUTTONS[action]
			InputMap.action_add_event(action, b)
	for action in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, DEADZONE)
		var spec: Dictionary = BINDINGS[action]
		for key in spec.get("keys", []):
			var k := InputEventKey.new()
			k.physical_keycode = key
			InputMap.action_add_event(action, k)
		for key in spec.get("labels", []):
			var l := InputEventKey.new()
			l.keycode = key
			InputMap.action_add_event(action, l)
		for button in spec.get("buttons", []):
			var b := InputEventJoypadButton.new()
			b.button_index = button
			InputMap.action_add_event(action, b)
		if spec.has("axis"):
			var m := InputEventJoypadMotion.new()
			m.axis = spec["axis"][0]
			m.axis_value = spec["axis"][1]
			InputMap.action_add_event(action, m)

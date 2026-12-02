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
}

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

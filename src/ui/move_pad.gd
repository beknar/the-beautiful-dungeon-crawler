class_name MovePad
extends GridContainer
## The on-screen movement pad (UI-05): a 3 × 2 grid of 52 px buttons. Top row: turn left, forward,
## turn right. Bottom row: strafe left, back, strafe right.

signal move(m: int)

const BUTTON := 52
const LAYOUT := [
	["↰", PartyMover.Move.TURN_LEFT, "Turn left (Q)"],
	["↑", PartyMover.Move.FORWARD, "Forward (W)"],
	["↱", PartyMover.Move.TURN_RIGHT, "Turn right (E)"],
	["←", PartyMover.Move.STRAFE_LEFT, "Strafe left (A)"],
	["↓", PartyMover.Move.BACK, "Back (S)"],
	["→", PartyMover.Move.STRAFE_RIGHT, "Strafe right (D)"],
]


func _init() -> void:
	columns = 3
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	for spec in LAYOUT:
		var b := Button.new()
		b.text = spec[0]
		b.tooltip_text = spec[2]
		b.custom_minimum_size = Vector2(BUTTON, BUTTON)
		b.focus_mode = Control.FOCUS_NONE   # keys go to the game, not the button
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_color_override("font_color", HudTheme.TEXT)
		b.add_theme_stylebox_override("normal", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.BORDER_STRONG, HudTheme.SLOT_RADIUS))
		b.add_theme_stylebox_override("hover", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.ACCENT, HudTheme.SLOT_RADIUS))
		b.add_theme_stylebox_override("pressed", HudTheme.box(HudTheme.BORDER_STRONG, HudTheme.ACCENT, HudTheme.SLOT_RADIUS))
		var m: int = spec[1]
		b.pressed.connect(func(): move.emit(m))
		add_child(b)
	size = Vector2(BUTTON * 3 + 12, BUTTON * 2 + 6)

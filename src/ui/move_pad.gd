class_name MovePad
extends GridContainer
## The on-screen movement pad (UI-05): a 3 × 2 grid of 52 px buttons. Top row: turn left, forward,
## turn right. Bottom row: strafe left, back, strafe right. The arrows are drawn, not font glyphs, so
## they look the same on every platform (the Web build has no system fonts to fall back on).
## A button moves the party as soon as it's pressed (mouse or touch), and keeps walking or turning
## while it's held, like a held key (Q-29): `held` is the move of the button held down, or -1.

signal move(m: int)
signal released

var held := -1

const BUTTON := 52
const LAYOUT := [
	["turn_left", PartyMover.Move.TURN_LEFT, "Turn left (Q)"],
	["up", PartyMover.Move.FORWARD, "Forward (W)"],
	["turn_right", PartyMover.Move.TURN_RIGHT, "Turn right (E)"],
	["left", PartyMover.Move.STRAFE_LEFT, "Strafe left (A)"],
	["down", PartyMover.Move.BACK, "Back (S)"],
	["right", PartyMover.Move.STRAFE_RIGHT, "Strafe right (D)"],
]


class PadButton extends Button:
	var arrow := "up"

	func _draw() -> void:
		var c := size / 2.0
		var col := HudTheme.TEXT
		match arrow:
			"up", "down", "left", "right":
				var d: Vector2 = {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}[arrow]
				draw_line(c - d * 11.0, c + d * 3.0, col, 3.0)
				_head(c + d * 11.0, d, col)
			"turn_left", "turn_right":
				var sx := -1.0 if arrow == "turn_left" else 1.0
				var pts := PackedVector2Array([c + Vector2(-5 * sx, 12), c + Vector2(-5 * sx, -4), c + Vector2(3 * sx, -4)])
				draw_polyline(pts, col, 3.0)
				_head(c + Vector2(11 * sx, -4), Vector2(sx, 0), col)

	func _head(tip: Vector2, d: Vector2, col: Color) -> void:
		var side := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([tip, tip - d * 9.0 + side * 7.0, tip - d * 9.0 - side * 7.0]), col)


func _init() -> void:
	columns = 3
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	for spec in LAYOUT:
		var b := PadButton.new()
		b.arrow = spec[0]
		b.tooltip_text = spec[2]
		b.custom_minimum_size = Vector2(BUTTON, BUTTON)
		b.focus_mode = Control.FOCUS_NONE   # keys go to the game, not the button
		b.add_theme_stylebox_override("normal", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.BORDER_STRONG, HudTheme.SLOT_RADIUS))
		b.add_theme_stylebox_override("hover", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.ACCENT, HudTheme.SLOT_RADIUS))
		b.add_theme_stylebox_override("pressed", HudTheme.box(HudTheme.BORDER_STRONG, HudTheme.ACCENT, HudTheme.SLOT_RADIUS))
		var m: int = spec[1]
		b.button_down.connect(func():
			held = m
			move.emit(m))
		b.button_up.connect(func():
			if held == m:
				held = -1
				released.emit())
		add_child(b)
	size = Vector2(BUTTON * 3 + 12, BUTTON * 2 + 6)

class_name ActionBar
extends VBoxContainer
## The selected member's combat actions (CMB-05, UI-14, GDD §14.1): eight buttons in CMB-05 order
## (F1–F8), each with a cooldown bar that grows and is full when the action can be used again. A
## button greys out when the action can't be used (its tooltip says why), and lights up while the
## action waits for its cooldown or for the game to be unpaused (TIM-02). It sits at the bottom
## centre of the first-person view, between the message log and the movement pad.

signal chosen(action: String)

const BUTTON := Vector2(40, 34)
const BAR_H := 5.0
const GAP := 4

var world: WorldSim
var title: Label
var buttons: Dictionary[String, Button] = {}
var bars: Dictionary[String, ProgressBar] = {}


func setup(p_world: WorldSim) -> void:
	world = p_world
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title = HudTheme.label("", 12, HudTheme.TEXT_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var acts := world.combat.get_actions()
	for a: String in acts.order():
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 1)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var b := Button.new()
		b.name = a
		b.text = String(acts.data["short"][a])
		b.focus_mode = Control.FOCUS_NONE   # keys go to the game, not the button
		b.custom_minimum_size = BUTTON
		b.clip_text = true
		HudTheme.style_button(b, 11)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:   # narrow buttons: thin side margins
			var sb := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			sb.content_margin_left = 2
			sb.content_margin_right = 2
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(func(): chosen.emit(a))
		cell.add_child(b)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(BUTTON.x, BAR_H)
		bar.max_value = 1.0
		bar.add_theme_stylebox_override("fill", HudTheme.box(HudTheme.ACCENT, HudTheme.ACCENT, 2, 0, 0))
		bar.add_theme_stylebox_override("background", HudTheme.box(HudTheme.PANEL, HudTheme.BORDER, 2, 0, 0))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(bar)
		row.add_child(cell)
		buttons[a] = b
		bars[a] = bar
	reset_size()


## Shows member i's actions: names in the tooltips, what's blocked, and the cooldown bars.
func refresh(i: int) -> void:
	var acts := world.combat.get_actions()
	var h: CombatSim.Hero = world.combat.members[i]
	title.text = "%s  ·  actions" % PartyCard.who(h)
	var waiting: String = world.combat.queued.get(i, "")
	var n := 0
	for a: String in acts.order():
		n += 1
		var reason := acts.blocked_reason(i, a)
		var b := buttons[a]
		b.disabled = reason != "" and reason != "Cooling down"
		var tip := "%s (F%d)" % [acts.label(i, a), n]
		if reason != "":
			tip += "\n" + reason
		b.tooltip_text = tip
		b.modulate = Color(1.25, 1.15, 0.85) if a == waiting else Color.WHITE
		var cd := acts.cooldown(i, a)
		bars[a].value = 1.0 if cd.y <= 0.0 else 1.0 - cd.x / cd.y

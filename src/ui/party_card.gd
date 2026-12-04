class_name PartyCard
extends PanelContainer
## One party member's compact card (GDD §14.1, Q-22): a 64 × 79 portrait placeholder on the left, and
## to its right the member's key number, name and level, the HP and resource bars with their numbers,
## and a line of status tags. The selected card has a gold outline; a card flashes red when its member
## takes damage. Animated portraits and class icons come with the art (UI-06, UI-07: Vertical Slice).

signal selected(index: int)
signal sheet_requested(index: int)   # right-click or long-press: this member's character sheet (Q-29)
signal item_given(from: Dictionary, index: int)   # an item dropped on the card: into this member's pack (INV-04)
signal member_moved(from: int, to: int)   # a card dropped on this one: that member moves to this place (PTY-06)

const SIZE := Vector2(197.6, 97)   # two rows of five fill the 1052 × 210 party bar (Q-22)
const PORTRAIT := Vector2(64, 79)
const LONG_PRESS_S := 0.5

var index := 0
var hero: CombatSim.Hero
var balance: BalanceData   # for the hunger and fatigue tags; null in bare tests
var _name: Label
var _portrait: Panel
var _bust: TextureRect
var _anim_t := 0.0   # drives the bust's idle breathing
var _level: Label
var _badge: Label
var _class: Label
var _hp_text: Label
var _hp_bar: ProgressBar
var _res_text: Label
var _res_bar: ProgressBar
var _tags: Label
var _last_hp := -1.0
var _flash := 0.0
var _looks := Color.WHITE   # the bust's tint
var _is_selected := false
var _style_state := ""
var _styles: Dictionary[String, StyleBoxFlat] = {}   # built once: normal, selected, flash
var _press_left := -1.0   # seconds left until a held press counts as a long press; -1: not pressed


func _init(p_index: int, p_hero: CombatSim.Hero) -> void:
	index = p_index
	hero = p_hero
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	add_child(body)
	var portrait := Panel.new()
	portrait.name = "Portrait"
	portrait.custom_minimum_size = PORTRAIT
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks and item drops are the card's
	portrait.add_theme_stylebox_override("panel", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.BORDER_STRONG, HudTheme.SLOT_RADIUS))
	body.add_child(portrait)
	_portrait = portrait
	_badge = HudTheme.label(hero.row.to_upper(), 9, HudTheme.ACCENT)
	_badge.position = Vector2(3, 1)
	portrait.add_child(_badge)
	_bust = TextureRect.new()   # ART-03: the class's stand-in bust, tinted by the member's looks
	_bust.name = "Bust"
	_bust.texture = bust_texture(hero.cls)
	_bust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bust.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bust.size = PORTRAIT
	_bust.clip_contents = true
	_bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.clip_contents = true
	portrait.add_child(_bust)
	portrait.move_child(_bust, 0)
	if _bust.texture == null:   # no bust: the class's initial
		var initial := HudTheme.label(hero.cls.substr(0, 1), 32, HudTheme.BORDER_STRONG)
		initial.position = Vector2(22, 22)
		portrait.add_child(initial)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size = Vector2(60, 0)
	col.add_theme_constant_override("separation", 1)
	body.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	col.add_child(head)
	var key := HudTheme.label(str(index + 1), 12, HudTheme.TEXT_MUTED)   # its 1-5 key (CTL-02)
	head.add_child(key)
	_name = HudTheme.label(who(hero), 13, HudTheme.TEXT_BRIGHT)   # PTY-04
	_name.tooltip_text = hero.cls
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.clip_text = true
	_name.custom_minimum_size = Vector2(40, 0)
	head.add_child(_name)
	_level = HudTheme.label("Lv %d" % hero.level, 11, HudTheme.ACCENT)
	head.add_child(_level)
	_class = _name   # a member without a name (the test party) shows the class
	_hp_text = HudTheme.label("", 10)
	_hp_text.clip_text = true
	col.add_child(_hp_text)
	_hp_bar = _bar(HudTheme.HP, HudTheme.HP_BACK)
	col.add_child(_hp_bar)
	_res_text = HudTheme.label("", 10)
	_res_text.clip_text = true
	col.add_child(_res_text)
	_res_bar = _bar(HudTheme.RESOURCE, HudTheme.RESOURCE_BACK)
	col.add_child(_res_bar)
	_tags = HudTheme.label("", 10, HudTheme.TEXT_MUTED)
	_tags.clip_text = true
	_tags.custom_minimum_size = Vector2(40, 0)
	col.add_child(_tags)
	_style()
	refresh(0.0)


func _bar(fill: Color, back: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 7)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("fill", HudTheme.box(fill, fill, 3, 0, 0))
	b.add_theme_stylebox_override("background", HudTheme.box(back, back, 3, 0, 0))
	return b


## Click or tap selects the member. Right-click, or holding a press (a touch long-press), opens their
## character sheet (Q-29, UI-15).
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			selected.emit(index)
			_press_left = LONG_PRESS_S
		else:
			_press_left = -1.0
		accept_event()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		selected.emit(index)
		sheet_requested.emit(index)
		accept_event()


## Dragging a card reorders the party (PTY-06): dropped on another card, this member takes its place
## (and its row).
func _get_drag_data(_at: Vector2) -> Variant:
	_press_left = -1.0   # a drag isn't a long press
	var preview := HudTheme.label(who(hero), 14, HudTheme.TEXT_BRIGHT)
	set_drag_preview(preview)
	return {"type": "member", "index": index}


## An item dragged from a slot (ItemSlot) can be dropped here: it goes into this member's pack. A card
## dropped here moves that member to this place.
func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data.get("type", "") == "item" or data.get("type", "") == "member")


func _drop_data(_at: Vector2, data: Variant) -> void:
	if data.get("type", "") == "member":
		member_moved.emit(int(data["index"]), index)
		return
	item_given.emit(data["place"], index)


## What to call a member: their name, or their class if they have none (the test party) (PTY-04).
static func who(h: CombatSim.Hero) -> String:
	return h.name if h.name != "" else h.cls


## Tints the placeholder portrait in the member's looks colour (PTY-04) until portraits arrive.
func set_looks_color(c: Color) -> void:
	_portrait.add_theme_stylebox_override("panel", HudTheme.box(c.darkened(0.35), HudTheme.BORDER_STRONG, HudTheme.SLOT_RADIUS))
	_looks = Color.WHITE.lerp(c, 0.3)


## The class's stand-in bust (assets/portraits, ART-03, Q-113), or null.
static func bust_texture(cls: String) -> Texture2D:
	var path := "res://assets/portraits/%s.png" % cls.to_lower().replace(" ", "_")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func set_selected(on: bool) -> void:
	if on != _is_selected:
		_is_selected = on
		_style()


## The card's tags (UI-06, STS-02): Unconscious or Defending, and hunger and fatigue past Fed and
## Rested (SRV-07).
static func tags(h: CombatSim.Hero, p_balance: BalanceData) -> Array[String]:
	var out: Array[String] = []
	if h.down:
		out.append("Unconscious")
	elif h.defending > 0.0:
		out.append("Defending")
	out.append_array(Status.tags(h.fx))   # STS-02
	if p_balance != null and h.satiety >= 0.0:
		var hunger := Survival.hunger_state(p_balance, h.satiety)
		if hunger != "Fed":
			out.append(hunger)
		var tired := Survival.fatigue_state(p_balance, h.fatigue)
		if tired != "Rested":
			out.append(tired)
	return out


## Updates the numbers and bars from the hero. dt drives the damage flash and the long press.
func refresh(dt: float) -> void:
	if _press_left >= 0.0:
		_press_left -= dt
		if _press_left < 0.0:   # held long enough: a long press
			_press_left = -1.0
			sheet_requested.emit(index)
	_hp_text.text = "HP %d/%d" % [ceili(hero.hp), roundi(hero.max_hp)]
	_hp_bar.max_value = hero.max_hp
	_hp_bar.value = hero.hp
	var res_name := _resource_name()
	var res := hero.res if hero.uses_pool() else hero.stamina
	var res_max: float = hero.pool_max if hero.uses_pool() else hero.stamina_max
	_res_text.text = "%s %d/%d" % [res_name, roundi(res), roundi(res_max)]
	_res_bar.max_value = maxf(1.0, res_max)
	_res_bar.value = res
	_tags.text = "  ·  ".join(tags(hero, balance))
	_badge.text = hero.row.to_upper()   # Swap Row changes it
	_level.text = "Lv %d%s" % [hero.level, "+" if hero.free_points > 0 else ""]   # +: a stat point to place (PRG-02)
	if _last_hp >= 0.0 and hero.hp < _last_hp:
		_flash = 0.4
	_last_hp = hero.hp
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt)
	_animate_bust(dt)
	_style()
	modulate = Color(1, 1, 1, 0.55) if hero.down else Color.WHITE


func _resource_name() -> String:   # CLS-03; short forms fit the card's narrow column
	match hero.cls:
		"Doctor":
			return "FTH"
		"Occultist":
			return "MP"
		"Martial Artist":
			return "Ki"
	return "STA"


## The bust's animation (ART-03, UI-07; placeholder until animated busts arrive): a slow breath while
## well; when hit, a grimace: a shake and a red wash for as long as the card flashes; still when down.
func _animate_bust(dt: float) -> void:
	if _bust == null:
		return
	_anim_t += dt
	var off := Vector2(0, roundf(sin(_anim_t * 1.6) * 1.0))
	var tint := _looks
	if _flash > 0.0:
		off += Vector2(sin(_anim_t * 70.0) * 2.0, 0)
		tint = tint.lerp(HudTheme.DAMAGE_FLASH, 0.5)
	if hero.down:
		off = Vector2.ZERO
		tint = tint.darkened(0.5)
	_bust.position = off
	_bust.modulate = tint


## Applies the border for the current state; does nothing unless the state changed.
func _style() -> void:
	if _styles.is_empty():
		_styles["normal"] = HudTheme.box(HudTheme.PANEL, HudTheme.BORDER, HudTheme.PANEL_RADIUS, 1)
		_styles["selected"] = HudTheme.box(HudTheme.PANEL, HudTheme.ACCENT, HudTheme.PANEL_RADIUS, 2)
		_styles["flash"] = HudTheme.box(HudTheme.PANEL, HudTheme.DAMAGE_FLASH, HudTheme.PANEL_RADIUS, 2)
	var state := "flash" if _flash > 0.0 else ("selected" if _is_selected else "normal")
	if state != _style_state:
		_style_state = state
		add_theme_stylebox_override("panel", _styles[state])

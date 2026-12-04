class_name CharacterSheet
extends HBoxContainer
## The C screen (UI-15, GDD §14.1): the selected member's bust (96 × 118 placeholder), their 8
## equipment slots (INV-03) and what their gear gives them (Gear: damage, action cooldown, armor,
## shield, rings). Gear is dragged between these slots and the pack in the right column (INV-04).
## It also shows the six attribute scores with their modifiers, XP toward the next level, and a "+"
## beside each score while the member has free stat points to place (ATR-01, PRG-01/02).

const SLOT := 56.0
const BUST := Vector2(96, 118)

var world: WorldSim
var member := 0
var slots: Dictionary[String, ItemSlot] = {}
var name_label: Label
var stats_label: Label
var detail_label: Label
var xp_label: Label
var attr_labels: Dictionary[String, Label] = {}
var attr_buttons: Dictionary[String, Button] = {}
var _initial: Label
var _bust_image: TextureRect


func setup(p_world: WorldSim) -> void:
	world = p_world
	add_theme_constant_override("separation", 24)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	var bust := Panel.new()
	bust.name = "Bust"
	bust.custom_minimum_size = BUST
	bust.add_theme_stylebox_override("panel", HudTheme.box(HudTheme.PANEL_RAISED, HudTheme.BORDER_STRONG, HudTheme.SLOT_RADIUS))
	left.add_child(bust)
	_initial = HudTheme.label("", 48, HudTheme.BORDER_STRONG)
	_initial.position = Vector2(30, 26)
	bust.add_child(_initial)
	_bust_image = TextureRect.new()   # ART-03: full size here, 96 × 118
	_bust_image.name = "BustImage"
	_bust_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bust_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bust_image.size = BUST
	bust.add_child(_bust_image)
	name_label = HudTheme.label("", 15, HudTheme.TEXT_BRIGHT)
	left.add_child(name_label)
	xp_label = HudTheme.label("", 12, HudTheme.TEXT_MUTED)
	left.add_child(xp_label)
	left.add_child(HudTheme.label("ATTRIBUTES", 13, HudTheme.ACCENT))
	var attrs := GridContainer.new()
	attrs.name = "Attributes"
	attrs.columns = 2
	attrs.add_theme_constant_override("h_separation", 6)
	attrs.add_theme_constant_override("v_separation", 2)
	left.add_child(attrs)
	for a: String in Progression.ATTRS:
		var l := HudTheme.label("", 13, HudTheme.TEXT)
		l.custom_minimum_size = Vector2(110, 0)
		attrs.add_child(l)
		attr_labels[a] = l
		var b := Button.new()
		b.name = "Raise" + Progression.NAMES[a]
		b.text = "+"
		b.custom_minimum_size = Vector2(24, 20)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Place a stat point in %s" % Progression.NAMES[a]
		b.pressed.connect(_on_raise.bind(a))
		attrs.add_child(b)
		attr_buttons[a] = b
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	add_child(mid)
	mid.add_child(HudTheme.label("EQUIPMENT", 13, HudTheme.ACCENT))
	var grid := GridContainer.new()
	grid.name = "Equipment"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	mid.add_child(grid)
	for slot: String in world.items.slots():
		var s := ItemSlot.new(world, {}, SLOT)
		s.name = slot
		s.caption = world.items.slot_name(slot)
		s.details.connect(_on_details)
		grid.add_child(s)
		slots[slot] = s
	mid.add_child(HudTheme.label("Head, Amulet and Cloak items don't exist yet.", 11, HudTheme.TEXT_MUTED))
	detail_label = HudTheme.label("", 12, HudTheme.TEXT)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	detail_label.custom_minimum_size = Vector2(260, 0)
	mid.add_child(detail_label)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	right.add_child(HudTheme.label("COMBAT", 13, HudTheme.ACCENT))
	stats_label = HudTheme.label("", 13, HudTheme.TEXT)
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	stats_label.custom_minimum_size = Vector2(330, 0)
	right.add_child(stats_label)
	show_member(0)


func _on_raise(a: String) -> void:
	var why := world.place_point(member, a)
	if why != "":
		world.add_message(why)
	refresh()


func _on_details(text: String) -> void:
	if text != "":
		detail_label.text = text


func show_member(i: int) -> void:
	member = i
	for slot: String in slots:
		slots[slot].set_place(Inventory.worn_at(i, slot))


func refresh() -> void:
	var h: CombatSim.Hero = world.combat.members[member]
	var inv := world.inventory
	var db := world.items
	_bust_image.texture = PartyCard.bust_texture(h.cls)
	_initial.text = h.cls.substr(0, 1) if _bust_image.texture == null else ""
	var who := h.cls if h.name == "" else "%s, %s" % [h.name, h.cls]   # PTY-04
	name_label.text = "%s\nLevel %d  ·  %s row" % [who, h.level, h.row.capitalize()]
	var need := Progression.xp_to_next(world.balance, h.level)
	xp_label.text = ("XP %d / %d" % [floori(h.xp), roundi(need)] if need > 0.0 else "Highest level") \
		+ ("\n%d stat point%s to place" % [h.free_points, "" if h.free_points == 1 else "s"] if h.free_points > 0 else "")
	var key := Progression.key_attr(world.balance, h.cls)
	for a: String in Progression.ATTRS:
		var score := int(h.attrs.get(a, 10))
		attr_labels[a].text = "%s %d (%+d)%s" % [Progression.NAMES[a], score, Rules.mod(score), "  key" if a == key else ""]
		attr_buttons[a].modulate.a = 1.0 if h.free_points > 0 else 0.0   # keeps its place, so the grid doesn't reflow
		attr_buttons[a].disabled = Progression.spend_block(world.balance, h, a) != ""
	var main := inv.at(Inventory.worn_at(member, "main_hand"))
	var off_lock := "Two-handed weapon: Off Hand is locked" if main != null and db.two_handed(main.id) else ""
	if slots["off_hand"].locked != off_lock:
		slots["off_hand"].locked = off_lock
	var lines: Array[String] = []
	lines.append("HP %d / %d" % [ceili(h.hp), roundi(h.max_hp)])
	if h.uses_pool():
		lines.append("%s %d / %d" % [_pool_name(h), roundi(h.res), roundi(h.pool_max)])
	else:
		lines.append("Stamina %d / %d" % [roundi(h.stamina), roundi(h.stamina_max)])
	var weapon := "bare hands" if main == null else db.display_name(main.id, main.rarity)
	if h.cls == "Martial Artist" and (main == null or db.kind(main.id) == "unarmed"):
		lines.append("Unarmed 1d%d, +%d per hit (%s)" % [h.die, roundi(h.flat + h.rarity), weapon])
	else:
		lines.append("Damage 1d%d%s (%s)" % [h.die, "" if h.rarity <= 0.0 else " +%d" % roundi(h.rarity), weapon])
	if h.twin:
		var with_mod := bool(world.balance.c("OFFHAND_ADDS_STAT_MOD"))   # CMB-16, Q-80
		lines.append("Off-hand blade 1d%d, %s" % [h.off_die if h.off_die > 0 else h.die, "plus the stat bonus" if with_mod else "no stat bonus"])
	if h.ranged:
		lines.append("Shoots with DEX (%s)" % db.display_name(h.ammo))
	lines.append("Attack +%d  ·  AC %d" % [h.atk, roundi(h.ac)])
	if h.satiety >= 0.0:   # SRV-01, SRV-07
		lines.append("Satiety %d / %d (%s)  ·  Fatigue %d (%s)" % [roundi(h.satiety), int(world.balance.c("SATIETY_MAX")),
			Survival.hunger_state(world.balance, h.satiety), roundi(h.fatigue), Survival.fatigue_state(world.balance, h.fatigue)])
	var ult := Progression.ult_rank(world.balance, h)
	if ult > 0:
		lines.append("Ultimate rank %s, recharges in %d s of combat" % [["I", "II", "III"][ult - 1],
			roundi(Progression.ult_cooldown(world.balance, h.cls, Progression.attr_mod(h, "cha")))])
	lines.append("Action cooldown %.2f s" % h.weapon_cd)
	lines.append("Armor: takes %d%% less damage" % roundi(h.armor * 100.0))
	lines.append("Shield: blocks %d%% while Defending" % roundi(h.shield * 100.0) if h.shield > 0.0 else "No shield")
	for t: String in ["hp", "magic", "dex"]:
		var b := world.gear.ring_bonus(inv.worn[member], t)
		if b > 0.0:
			var what: String = {"hp": "max HP", "magic": "max " + _pool_name(h), "dex": "DEX"}[t]
			lines.append("Ring: +%d%% %s" % [roundi(b * 100.0), what])
	stats_label.text = "\n".join(lines)


func _pool_name(h: CombatSim.Hero) -> String:
	match h.cls:
		"Doctor":
			return "Faith"
		"Occultist":
			return "Mana"
		"Martial Artist":
			return "Ki"
	return "Mana"

class_name CharacterSheet
extends HBoxContainer
## The C screen (UI-15, GDD §14.1): the selected member's bust (96 × 118 placeholder), their 8
## equipment slots (INV-03) and what their gear gives them (Gear: damage, action cooldown, armor,
## shield, rings). Gear is dragged between these slots and the pack in the right column (INV-04).
## Attributes and skills come with character attributes.

const SLOT := 56.0
const BUST := Vector2(96, 118)

var world: WorldSim
var member := 0
var slots: Dictionary[String, ItemSlot] = {}
var name_label: Label
var stats_label: Label
var detail_label: Label
var _initial: Label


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
	name_label = HudTheme.label("", 15, HudTheme.TEXT_BRIGHT)
	left.add_child(name_label)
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
	_initial.text = h.cls.substr(0, 1)
	var who := h.cls if h.name == "" else "%s, %s" % [h.name, h.cls]   # PTY-04
	name_label.text = "%s\nLevel %d  ·  %s row" % [who, h.level, h.row.capitalize()]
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
		lines.append("Ranged attacks come later")
	lines.append("Action cooldown %.2f s" % h.weapon_cd)
	lines.append("Armor: takes %d%% less damage" % roundi(h.armor * 100.0))
	lines.append("Shield: blocks %d%% while Defending" % roundi(h.shield * 100.0) if h.shield > 0.0 else "No shield")
	for t: String in ["hp", "magic", "dex"]:
		var b := world.gear.ring_bonus(inv.worn[member], t)
		if b > 0.0:
			var what: String = {"hp": "max HP", "magic": "max " + _pool_name(h), "dex": "DEX (comes with attributes)"}[t]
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

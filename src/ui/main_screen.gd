class_name MainScreen
extends Control
## The main game screen at the 1440 × 900 base resolution (GDD §14.1, UI-01). It owns the WorldSim and
## advances it every frame; the view and panels only read sim state and send commands.
##
## Layout: 16 px outer padding and gaps. Left: the first-person view (with the compass, message log
## and movement pad over it) and the party bar below. Right column, 340 px: minimap, quests,
## inventory. Quests and inventory are placeholders until the Vertical Slice.

const PAD := 16.0
const VIEW_RECT := Rect2(PAD, PAD, 1052, 642)                                 # UI-02
const PARTY_RECT := Rect2(PAD, VIEW_RECT.end.y + PAD, 1052, 210)              # 5 cards, 210 px tall
const RIGHT := Rect2(VIEW_RECT.end.x + PAD, PAD, 340, 900 - PAD * 2)          # the right column
const MAP_PANEL_RECT := Rect2(RIGHT.position, Vector2(RIGHT.size.x, 296))      # header + 308 × 242 minimap
const MINIMAP_SIZE := Vector2(308, 242)                                       # 340 − 2 × 16 padding
const QUEST_RECT := Rect2(RIGHT.position.x, MAP_PANEL_RECT.end.y + PAD, RIGHT.size.x, 250)
const INVENTORY_RECT := Rect2(RIGHT.position.x, QUEST_RECT.end.y + PAD, RIGHT.size.x, RIGHT.end.y - QUEST_RECT.end.y - PAD)
const LOG_WIDTH := 480.0
const LOG_LINES := 10                                                         # UI-04
const LOG_FONT := 13
const LOG_SCROLLBACK := 500                                                   # lines kept for scrolling back

## Campaign seed for floor generation (DGN-03). -1 picks a new one; `-- --seed=N` on the command
## line overrides it. The seed in use is written to the log so any run can be replayed (NFR-DET-01).
@export var campaign_seed := -1

var world: WorldSim
var view: DungeonView
var view_port: SubViewport
var compass: Label
var facing_label: Label
var message_log: RichTextLabel
var move_pad: MovePad
var minimap: MapCanvas
var full_map: MapCanvas
var cards: Array[PartyCard] = []
var selected := 0
var _shown_messages := 0


func _ready() -> void:
	var dungeon := DungeonData.load_from()
	var balance := BalanceData.load_from()
	var seed_value := _pick_seed()
	world = WorldSim.create(1, seed_value, dungeon, balance)
	world.add_message("Campaign seed %d." % seed_value)
	print("Campaign seed %d" % seed_value)
	world.add_message("%s. %s." % [dungeon.floor_name(1), dungeon.floor_goal(1)])
	var bg := ColorRect.new()
	bg.color = HudTheme.BACKGROUND
	bg.size = Vector2(1440, 900)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build_view()
	_build_overlays()
	_build_party_bar()
	_build_right_column()
	_build_full_map()
	select_member(0)


func _pick_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var text := arg.get_slice("=", 1)
			if text.is_valid_int():
				return int(text)
			push_warning("MainScreen: --seed=%s isn't a whole number; picking a new seed" % text)
	if campaign_seed >= 0:
		return campaign_seed
	var rng := RandomNumberGenerator.new()   # only the new campaign's seed is random
	rng.randomize()
	return rng.randi()


func _process(delta: float) -> void:
	world.update(delta)
	_refresh(delta)


## Selects a party member's card (CTL-02 uses this for keys 1-5).
func select_member(i: int) -> void:
	selected = clampi(i, 0, cards.size() - 1)
	for c in cards:
		c.set_selected(c.index == selected)


func toggle_full_map() -> void:
	full_map.visible = not full_map.visible


# --- Building -------------------------------------------------------------------------------

func _build_view() -> void:
	var box := SubViewportContainer.new()
	box.name = "View"
	box.position = VIEW_RECT.position
	box.size = VIEW_RECT.size
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	view_port = SubViewport.new()
	view_port.size = Vector2i(VIEW_RECT.size)
	view_port.handle_input_locally = false
	box.add_child(view_port)
	view = DungeonView.new()
	view.name = "Dungeon"
	view.process_priority = 1   # sync after this screen has advanced the world this frame
	view_port.add_child(view)
	view.setup(world)
	var frame := Panel.new()   # border around the view
	frame.position = VIEW_RECT.position
	frame.size = VIEW_RECT.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := HudTheme.box(Color(0, 0, 0, 0), HudTheme.BORDER_STRONG, 0)   # square, like the view under it
	frame.add_theme_stylebox_override("panel", s)
	add_child(frame)


func _build_overlays() -> void:
	# Compass pill, top center of the view (UI-03).
	var pill := PanelContainer.new()
	pill.name = "Compass"
	pill.add_theme_stylebox_override("panel", HudTheme.box(Color(HudTheme.PANEL, 0.9), HudTheme.ACCENT, HudTheme.PILL_RADIUS))
	compass = HudTheme.label("", 15, HudTheme.TEXT_BRIGHT)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(compass)
	pill.custom_minimum_size = Vector2(280, 0)
	pill.position = Vector2(VIEW_RECT.position.x + (VIEW_RECT.size.x - 280) / 2.0, VIEW_RECT.position.y + 12)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks go through to the view
	add_child(pill)
	# Message log, bottom left of the view, 480 px wide (UI-04).
	var log_panel := PanelContainer.new()
	log_panel.name = "MessageLog"
	log_panel.add_theme_stylebox_override("panel", HudTheme.box(Color(HudTheme.PANEL, 0.85)))
	log_panel.mouse_filter = Control.MOUSE_FILTER_PASS   # the label inside scrolls with the wheel
	var line_h := ThemeDB.fallback_font.get_height(LOG_FONT)
	var log_h := ceilf(LOG_LINES * line_h) + 12.0 + 4.0   # 10 full lines + stylebox margins + slack
	log_panel.position = Vector2(VIEW_RECT.position.x + PAD, VIEW_RECT.end.y - PAD - log_h)
	log_panel.size = Vector2(LOG_WIDTH, log_h)
	message_log = RichTextLabel.new()
	message_log.scroll_active = true
	message_log.scroll_following = true
	message_log.add_theme_font_size_override("normal_font_size", LOG_FONT)
	message_log.add_theme_color_override("default_color", HudTheme.TEXT)
	message_log.custom_minimum_size = Vector2(LOG_WIDTH - 20, log_h - 12)
	log_panel.add_child(message_log)
	add_child(log_panel)
	# Movement pad, bottom right of the view (UI-05).
	move_pad = MovePad.new()
	move_pad.name = "MovePad"
	move_pad.position = VIEW_RECT.end - Vector2(PAD, PAD) - move_pad.size
	move_pad.move.connect(func(m: int): world.move(m))
	add_child(move_pad)


func _build_party_bar() -> void:
	var gap := 16.0
	var w := (PARTY_RECT.size.x - gap * 4) / 5.0
	for i in world.combat.members.size():
		var card := PartyCard.new(i, world.combat.members[i])
		card.name = "Card%d" % (i + 1)
		card.position = PARTY_RECT.position + Vector2(i * (w + gap), 0)
		card.size = Vector2(w, PARTY_RECT.size.y)
		card.custom_minimum_size = card.size
		card.selected.connect(select_member)
		add_child(card)
		cards.append(card)


func _build_right_column() -> void:
	var map_panel := HudTheme.panel("MapPanel", MAP_PANEL_RECT, int(PAD))
	add_child(map_panel)
	var v := VBoxContainer.new()
	map_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := HudTheme.label("MAP", 14, HudTheme.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	facing_label = HudTheme.label("", 13, HudTheme.TEXT_MUTED)
	head.add_child(facing_label)
	minimap = MapCanvas.new()
	minimap.name = "Minimap"
	minimap.world = world
	minimap.custom_minimum_size = MINIMAP_SIZE
	minimap.tooltip_text = "Click to open the full map (M)"
	minimap.clicked.connect(toggle_full_map)
	v.add_child(minimap)
	add_child(_placeholder("Quests", QUEST_RECT, "QUESTS", "No quests yet."))
	add_child(_placeholder("Inventory", INVENTORY_RECT, "INVENTORY", "0 / 240 wt\n\nGold 0"))


func _placeholder(node_name: String, rect: Rect2, title: String, body: String) -> PanelContainer:
	var p := HudTheme.panel(node_name, rect, int(PAD))
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(HudTheme.label(title, 14, HudTheme.ACCENT))
	v.add_child(HudTheme.label(body, 13, HudTheme.TEXT_MUTED))
	return p


func _build_full_map() -> void:
	full_map = MapCanvas.new()
	full_map.name = "FullMap"
	full_map.world = world
	full_map.fit_whole_floor = true
	full_map.position = Vector2(PAD, PAD)
	full_map.size = Vector2(1440 - PAD * 2, 900 - PAD * 2)
	full_map.tooltip_text = "Click to close (M)"
	full_map.clicked.connect(toggle_full_map)
	full_map.visible = false
	add_child(full_map)


# --- Refresh ------------------------------------------------------------------------------

func _refresh(delta: float) -> void:
	var dir := FloorMap.DIR_NAMES[world.party.facing]
	compass.text = "%s  ·  %s" % [dir, world.dungeon.floor_name(world.floor_num)]
	facing_label.text = "Facing %s" % dir.substr(0, 1)
	while _shown_messages < world.messages.size():
		if _shown_messages > 0:
			message_log.newline()
		message_log.add_text(world.messages[_shown_messages])
		_shown_messages += 1
	while message_log.get_paragraph_count() > LOG_SCROLLBACK:
		message_log.remove_paragraph(0)
	for c in cards:
		c.refresh(delta)

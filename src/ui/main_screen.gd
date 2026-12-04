class_name MainScreen
extends Control
## The main game screen at the 1440 × 900 base resolution (GDD §14.1, UI-01). It owns the WorldSim and
## advances it every frame; the view and panels only read sim state and send commands. When the world
## changes (the stairs, a loaded game, a new game) the screen is rebuilt around the new one (set_world).
## Floor changes autosave; the Esc menu saves to and loads from three slots (SAV-01, Q-101).
##
## Layout: 16 px outer padding and gaps. Left: the first-person view (with the compass, message log
## and movement pad over it) and the party bar below. Right column, 340 px: minimap, quests (a
## placeholder until quests), and the selected member's pack (InventoryPanel, UI-10).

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
const HUD_BUTTON_H := 40.0                                                    # on-screen buttons: big enough to tap

## Campaign seed for floor generation (DGN-03). -1 picks a new one; `-- --seed=N` on the command
## line overrides it. The seed in use is written to the log so any run can be replayed (NFR-DET-01).
@export var campaign_seed := -1
## Where saves go (SaveGame). Tests point it somewhere of their own.
var saves_dir := SaveGame.DIR
## Start new games with the five-member test party (data/party.json `members`) instead of the lone
## starting character (PTY-03). `-- --test-party` on the command line sets it; so do tests.
@export var test_party := false
var recruit_screen: RecruitScreen
var _paused_before_recruit := false

var world: WorldSim
var dungeon: DungeonData
var balance: BalanceData
var _owns_window := false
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
var pause_banner: PanelContainer
var quest_panel: QuestPanel
var audio: AudioDirector
var dialog_screen: DialogScreen
var _paused_before_dialog := false
var rest_banner: PanelContainer
var _rest_label: Label
var menu: GameMenu
var _paused_before_menu := false
var _held_blocked := ""   # a held move that just bumped; not repeated until the way clears or the key is let go
var _press_order: Dictionary[String, int] = {}   # movement keys held down, by when they were pressed
var _press_counter := 0
var _pad_blocked := false   # a held movement-pad button that bumped; not repeated until it's let go
var hud_buttons: Dictionary[String, Button] = {}   # the on-screen Inventory, Character, Pause, Menu buttons (Q-29)
var screen_panel: PanelContainer   # the Inventory / Character screen, over the view (UI-15)
var _screen_title: Label
var _screen_paused: Label
var screen_shown := ""   # "inventory", "character" or "" when closed
var inventory_panel: InventoryPanel     # right column: the selected member's pack (UI-10)
var inventory_screen: InventoryScreen   # I: every pack and the shared slots
var character_sheet: CharacterSheet     # C: the selected member's equipment and combat stats
var action_bar: ActionBar   # the selected member's combat actions (CMB-05, UI-14)
var _rows_sig := ""   # the members' rows at the last party-bar layout
var _trigger_down: Dictionary = {}   # "act_attack" / "act_defend" -> the trigger is held past the deadzone


func _ready() -> void:
	Controls.install()
	RenderingServer.set_default_clear_color(HudTheme.BACKGROUND)   # the bars around a scaled screen
	# Only the game's own screen sizes the window: not a copy made by a test or a tool.
	_owns_window = DisplaySettings.can_resize_window() and get_tree().current_scene == self
	var settings := DisplaySettings.load_from()
	if _owns_window:
		settings.apply(get_window())
	if get_tree().current_scene == self:
		settings.apply_audio()   # AUD-02: the saved volumes, on every platform
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()
	if "--test-party" in OS.get_cmdline_user_args():
		test_party = true
	world = _new_campaign(_pick_seed())
	_build_ui()
	get_viewport().size_changed.connect(_fit_view_to_window)


## A new campaign on floor 1: the lone starting character (PTY-03), or the test party.
func _new_campaign(seed_value: int) -> WorldSim:
	var c := Campaign.new_game(seed_value, dungeon, balance) if test_party else Campaign.new_story(seed_value, dungeon, balance)
	var w := c.enter(1)
	w.add_message("Campaign seed %d." % seed_value)
	print("Campaign seed %d" % seed_value)
	w.add_message("%s. %s." % [dungeon.floor_name(1), dungeon.floor_goal(1)])
	return w


## Puts another world on the screen (the next floor, a loaded game, a new game): everything built
## around the old one is thrown away and built again.
func set_world(w: WorldSim) -> void:
	world = w
	for c in get_children():
		if c == audio:
			continue   # the music plays on across floors and loads (AUD-02)
		remove_child(c)
		c.queue_free()
	cards.clear()
	hud_buttons.clear()
	_shown_messages = 0
	screen_shown = ""
	_rows_sig = ""
	_held_blocked = ""
	_press_order.clear()
	_pad_blocked = false
	_trigger_down.clear()
	_build_ui()


func _build_ui() -> void:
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
	_build_pause_banner()
	_build_screen_panel()
	if audio == null:   # AUD-02, CMB-14: made once; a new floor or a loaded game keeps it
		audio = AudioDirector.new()
		audio.name = "Audio"
		add_child(audio)
	audio.setup(world)
	_build_menu()
	menu.window_control = _owns_window
	select_member(clampi(selected, 0, cards.size() - 1))
	_fit_view_to_window()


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
	if world.travel != 0 and world.party.busy <= 0.0:   # the step onto the stairs has played (MOV-09)
		travel()
	if world.recruit_met:   # the party walked into a survivor (PTY-04)
		world.recruit_met = false
		open_recruit()
	if not world.dialog.is_empty() and not dialog_screen.visible and not menu.visible:   # QST-01: a quest dialogue
		_paused_before_dialog = world.clock.paused
		world.clock.set_paused(true)
		dialog_screen.open(world.dialog)
	_repeat_held_move()
	_refresh(delta)


## Takes the party to the floor the stairs lead to, then autosaves (Q-101).
func travel() -> void:
	set_world(world.campaign.travel(world, world.travel))
	var err := SaveGame.write(SaveGame.slot_path(saves_dir, 0), SaveGame.to_dict(world))
	if err != OK:
		world.add_message("The autosave failed (error %d)." % err)


## Saves to slot 1-3 from the menu. The save records the game as it was before the menu paused it.
func save_to(slot: int) -> void:
	var paused := world.clock.paused
	world.clock.paused = _paused_before_menu
	var d := SaveGame.to_dict(world)
	world.clock.paused = paused
	var err := SaveGame.write(SaveGame.slot_path(saves_dir, slot), d)
	world.add_message("Saved to slot %d." % slot if err == OK else "Saving failed (error %d)." % err)
	menu.refresh_slots()


## Loads slot 0-3 (0 = the autosave) and plays on from there.
func load_from(slot: int) -> void:
	var d := SaveGame.read(SaveGame.slot_path(saves_dir, slot))
	var why := SaveGame.check(d)
	if why != "":
		world.add_message(why + ".")
		menu.show_main()
		return
	set_world(SaveGame.load_world(d, dungeon, balance))
	world.add_message("Loaded %s." % ("the autosave" if slot == 0 else "slot %d" % slot))


## Asks who the survivor is (PTY-04). The game is paused while the screen is open.
func open_recruit() -> void:
	if recruit_screen.visible or menu.visible:
		return
	_paused_before_recruit = world.clock.paused
	world.clock.set_paused(true)
	var used: Array = world.combat.members.map(func(h): return String(h.name).to_lower())
	var suggestion := ""
	for n: String in dungeon.party.get("names", []):   # the first suggested name nobody has
		if not n.to_lower() in used:
			suggestion = n
			break
	var taken: Array = world.combat.members.map(func(h): return h.looks)
	recruit_screen.open(suggestion, taken)


func _on_recruit_joined(cls: String, member_name: String, looks: String) -> void:
	var why := world.recruit(cls, member_name, looks)
	if why != "":
		recruit_screen.note.text = why
		return
	recruit_screen.close()
	world.clock.set_paused(_paused_before_recruit)
	set_world(world)   # the party bar and packs gain the new member
	select_member(world.combat.members.size() - 1)


func _on_recruit_declined() -> void:
	recruit_screen.close()
	world.clock.set_paused(_paused_before_recruit)
	world.add_message("The survivor waits here for now.")


func _on_dialog_answered(choice: String) -> void:
	dialog_screen.close()
	world.answer_dialog(choice)
	world.clock.set_paused(_paused_before_dialog)


func new_game() -> void:
	var rng := RandomNumberGenerator.new()   # only the new campaign's seed is random
	rng.randomize()
	set_world(_new_campaign(rng.randi()))


## One key press, one step or turn (buffered during a step, MOV-04). Everything else on the controls
## list (GDD §15) is a single press too. The stick sends a stream of motion events, so it isn't
## handled here: _repeat_held_move reads it as a held direction instead.
func _unhandled_input(event: InputEvent) -> void:
	if dialog_screen.visible:   # a dialogue takes every key it doesn't use itself (QST-01)
		get_viewport().set_input_as_handled()
		return
	if recruit_screen.visible:   # the recruitment screen takes every key; Esc, Start or B is "Not now"
		if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
			_on_recruit_declined()
		get_viewport().set_input_as_handled()
		return
	if menu.visible:   # the menu takes every key; Esc, Start or B steps back out of it
		for action in Controls.MOVES:
			if event.is_action_released(action):
				_press_order.erase(action)
		if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
			menu.back()
		get_viewport().set_input_as_handled()
		return
	if screen_panel.visible:   # the Inventory or Character screen is in front: Esc, I or C closes it
		if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel") \
				or event.is_action_pressed("inventory") or event.is_action_pressed("character"):
			close_screen()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("pause"):   # time keeps running here, so P / Y still pause (CTL-03)
			toggle_pause()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and not full_map.visible:   # RB/LB + face button
		var jb := event as InputEventJoypadButton
		var combo := Controls.shoulder_action(jb.button_index,
				Input.is_joy_button_pressed(jb.device, JOY_BUTTON_RIGHT_SHOULDER),
				Input.is_joy_button_pressed(jb.device, JOY_BUTTON_LEFT_SHOULDER))
		if combo != "":
			choose_action(combo)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadMotion:   # RT / LT: one action per pull, when the trigger crosses the deadzone
		for act: String in ["act_attack", "act_defend"]:
			if event.is_action(act):
				var down := event.is_action_pressed(act)
				var was: bool = _trigger_down.get(act, false)
				_trigger_down[act] = down
				if down and not was and not full_map.visible:
					choose_action(act.substr(4))
				get_viewport().set_input_as_handled()
				return
	elif not full_map.visible:
		for a: String in world.combat.get_actions().order():   # F1-F8 (CTL-04)
			if event.is_action_pressed("act_" + a):
				choose_action(a)
				get_viewport().set_input_as_handled()
				return
	var movement_allowed := not full_map.visible   # the full map is in front; only M and Esc act on it
	for action in Controls.MOVES:
		if event.is_action_pressed(action):
			if event is InputEventJoypadMotion:
				return
			if movement_allowed:
				_press_order[action] = _press_counter
				_press_counter += 1
				_try_move(action)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(action):
			_press_order.erase(action)
	if event.is_action_pressed("interact"):
		if movement_allowed:
			world.interact()
	elif event.is_action_pressed("pause"):   # CTL-03
		toggle_pause()
	elif event.is_action_pressed("rest"):   # SRV-03
		try_rest()
	elif event.is_action_pressed("full_map"):
		toggle_full_map()
	elif event.is_action_pressed("inventory"):   # UI-15
		open_screen("inventory")
	elif event.is_action_pressed("character"):   # UI-15
		open_screen("character")
	elif event.is_action_pressed("menu"):   # Esc / Start: closes the full map, or opens the menu
		if full_map.visible:
			toggle_full_map()
		else:
			open_menu()
	elif event.is_action_pressed("select_prev"):
		select_member((selected + cards.size() - 1) % cards.size())
	elif event.is_action_pressed("select_next"):
		select_member((selected + 1) % cards.size())
	else:
		for i in 5:   # CTL-02: keys 1-5, left to right
			if event.is_action_pressed("select_%d" % (i + 1)):
				select_member(i)
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()


## Holding a key or the stick keeps walking or turning: the next move starts as soon as the last one
## ends. With several held, the key pressed last wins; on the stick, the strongest direction wins, so
## pushing mostly forward walks instead of turning. A held move into a wall is tried once, so the log
## isn't flooded, and tried again once the way is clear.
func _repeat_held_move() -> void:
	if _held_blocked != "" and (not Input.is_action_pressed(_held_blocked) or not _still_blocked(_held_blocked)):
		_held_blocked = ""
	if world.clock.paused or world.party.busy > 0.0 or full_map.visible or menu.visible or screen_panel.visible \
			or recruit_screen.visible or world.combat.game_over:
		return
	var best := ""
	var best_order := -1
	var best_strength := 0.0
	for action in Controls.MOVES:
		if action == _held_blocked or not Input.is_action_pressed(action):
			continue
		var order: int = _press_order.get(action, -1)
		var strength := Input.get_action_strength(action)
		if order > best_order or (order == best_order and strength > best_strength):
			best = action
			best_order = order
			best_strength = strength
	if best != "":
		_try_move(best)
	elif move_pad.held >= 0:   # a movement-pad button held down walks too (Q-29), like a held key
		if _pad_blocked and not _move_still_blocked(move_pad.held):
			_pad_blocked = false   # the way has cleared
		if not _pad_blocked:
			_pad_blocked = not world.move(move_pad.held)


## A movement-pad button pressed (mouse or touch): one move now, more while it's held.
func _on_pad_move(m: int) -> void:
	if full_map.visible or menu.visible or screen_panel.visible or recruit_screen.visible:
		return
	_pad_blocked = not world.move(m) and world.party.busy <= 0.0 and not world.clock.paused and not world.combat.game_over


## Mouse and touch on the first-person view (Q-29, ViewClick): the left and right thirds turn, the
## bottom of the middle third steps back, the rest of the middle steps forward. Clicks on the
## message log, the movement pad and the buttons are theirs, not the view's.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if full_map.visible or menu.visible or screen_panel.visible or recruit_screen.visible:
		return
	var p: Vector2 = (event as InputEventMouseButton).position
	for node_name in ["MessageLog", "HudButtons", "ActionBar"]:   # their clicks, including the gaps between buttons
		if (get_node(node_name) as Control).get_rect().has_point(p):
			return
	if not VIEW_RECT.has_point(p) or move_pad.get_rect().has_point(p):
		return
	var m := ViewClick.move_for(p - VIEW_RECT.position, VIEW_RECT.size)
	if m >= 0:
		world.move(m)
		accept_event()


func _try_move(action: String) -> void:
	if world.move(Controls.MOVES[action]):
		return
	if not world.clock.paused and not world.combat.game_over:   # only a real obstacle counts
		_held_blocked = action


## True while the tile a blocked move would enter still blocks it (a wall, a closed door, a monster).
func _still_blocked(action: String) -> bool:
	return _move_still_blocked(Controls.MOVES[action])


func _move_still_blocked(m: int) -> bool:
	if m == PartyMover.Move.TURN_LEFT or m == PartyMover.Move.TURN_RIGHT:
		return false
	var p := world.party
	var dir: int = {PartyMover.Move.FORWARD: p.facing, PartyMover.Move.BACK: (p.facing + 2) % 4,
		PartyMover.Move.STRAFE_LEFT: (p.facing + 3) % 4, PartyMover.Move.STRAFE_RIGHT: (p.facing + 1) % 4}[m]
	var to := p.pos + FloorMap.DIRS[dir]
	return world.map.blocks_move(to) or p.occupied.has(to)


## Selects a party member's card (CTL-02 uses this for keys 1-5).
func select_member(i: int) -> void:
	selected = clampi(i, 0, cards.size() - 1)
	for c in cards:
		c.set_selected(c.index == selected)
	inventory_panel.show_member(selected)
	character_sheet.show_member(selected)
	if screen_shown == "character":   # the open sheet follows the selection
		open_screen("character")


func toggle_full_map() -> void:
	full_map.visible = not full_map.visible


## Opens the Inventory screen (every pack and the shared slots) or the selected member's Character
## sheet (UI-15). Both cover the first-person view; the pack panel in the right column stays, so gear
## can be dragged between it and the sheet. Time keeps running, as with the full map: pause with P or
## the Pause button.
func open_screen(which: String) -> void:
	if menu.visible:
		return
	full_map.visible = false
	screen_shown = which
	var hero: CombatSim.Hero = world.combat.members[selected]
	if which == "inventory":
		_screen_title.text = "INVENTORY  ·  every pack and the shared equipment"
	else:
		_screen_title.text = "CHARACTER  ·  %s, level %d" % [hero.cls if hero.name == "" else "%s the %s" % [hero.name, hero.cls], hero.level]
	inventory_screen.visible = which == "inventory"
	character_sheet.visible = which == "character"
	screen_panel.visible = true


func close_screen() -> void:
	screen_panel.visible = false
	screen_shown = ""


func toggle_pause() -> void:   # the on-screen Pause button and P / Y (CTL-03)
	world.set_paused(not world.clock.paused)


## The selected member uses a combat action (a button, F1–F8 or the gamepad). Refused actions say why
## in the log; while paused the action waits for the game to resume (TIM-02).
func choose_action(action: String) -> void:
	if not world.act(selected, action):
		var reason := world.combat.get_actions().blocked_reason(selected, action)
		if reason != "" and reason != "Cooling down":
			world.add_message("%s: %s." % [world.combat.get_actions().label(selected, action), reason])
	_relayout_if_rows_changed()


## Re-places the party cards when a member has changed rows (Swap Row).
func _relayout_if_rows_changed() -> void:
	var sig := ""
	for h in world.combat.members:
		sig += h.row.substr(0, 1)
	if sig != _rows_sig:
		_rows_sig = sig
		layout_party_bar()


## Opens the Esc menu (UI-13). The game stays paused while it's open, then goes back to how it was,
## so a game paused with P stays paused.
func open_menu() -> void:
	if menu.visible:
		return
	_paused_before_menu = world.clock.paused
	world.clock.set_paused(true)   # the clock directly: no "Paused." in the log for opening a menu
	menu.open()


func _on_menu_closed() -> void:
	world.clock.set_paused(_paused_before_menu)


## The screen is laid out at 1440 × 900 and scaled to the window (GDD §18). The 3D view is rendered
## at the window's real pixel size, not at 1052 × 642 and stretched, and placed on whole pixels, so
## each rendered pixel lands on one screen pixel. The frame's border hides the under-a-pixel
## difference at the right and bottom edges.
func _fit_view_to_window() -> void:
	var box: SubViewportContainer = get_node("View")
	var to_screen := Transform2D.IDENTITY
	if DisplayServer.get_name() != "headless":   # a headless run has no real window to match
		to_screen = get_viewport().get_screen_transform() * get_global_transform()
	var s := to_screen.get_scale().x
	if s <= 0.0:
		to_screen = Transform2D.IDENTITY
		s = 1.0
	box.scale = Vector2.ONE / s
	box.position = to_screen.affine_inverse() * (to_screen * VIEW_RECT.position).round()
	box.size = (VIEW_RECT.size * s).round()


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
	move_pad.move.connect(_on_pad_move)
	move_pad.released.connect(func(): _pad_blocked = false)
	add_child(move_pad)
	# On-screen buttons, top right of the view, for mouse and touch (Q-29, UI-15, CTL-05).
	var bar := HBoxContainer.new()
	bar.name = "HudButtons"
	bar.add_theme_constant_override("separation", 6)
	var specs := [["Inventory", "Inventory (I)", func(): open_screen("inventory")],
		["Character", "Character sheet (C)", func(): open_screen("character")],
		["Rest", "Rest in a safe room (T)", try_rest],
		["Pause", "Pause (P)", toggle_pause],
		["Menu", "Menu (Esc)", open_menu]]
	for spec in specs:
		var b := Button.new()
		b.name = String(spec[0])
		b.text = String(spec[0])
		b.tooltip_text = String(spec[1])
		b.focus_mode = Control.FOCUS_NONE   # keys go to the game, not the button
		b.custom_minimum_size = Vector2(0, HUD_BUTTON_H)
		HudTheme.style_button(b, 14)
		b.pressed.connect(spec[2])
		bar.add_child(b)
		hud_buttons[String(spec[0])] = b
	add_child(bar)
	bar.reset_size()
	bar.position = Vector2(VIEW_RECT.end.x - PAD - bar.size.x, VIEW_RECT.position.y + 12)
	# Combat actions, bottom centre of the view between the log and the movement pad (UI-14, Q-29).
	action_bar = ActionBar.new()
	action_bar.name = "ActionBar"
	action_bar.setup(world)
	action_bar.chosen.connect(choose_action)
	add_child(action_bar)
	var left := VIEW_RECT.position.x + PAD + LOG_WIDTH
	var right := move_pad.position.x
	action_bar.position = Vector2(left + (right - left - action_bar.size.x) / 2.0, VIEW_RECT.end.y - PAD - action_bar.size.y)


## The party bar (GDD §14.1, Q-22): two rows of five 198 × 97 columns with 16 px gaps. Front-row
## members go on the top row and back-row members on the bottom row, each in party order from the left.
func _build_party_bar() -> void:
	for i in world.combat.members.size():
		var card := PartyCard.new(i, world.combat.members[i])
		card.balance = world.balance
		card.name = "Card%d" % (i + 1)
		for l: Dictionary in dungeon.party.get("looks", []):
			if String(l["id"]) == world.combat.members[i].looks:
				card.set_looks_color(Color(String(l["color"])))
		card.selected.connect(select_member)
		card.sheet_requested.connect(func(i: int):
			select_member(i)
			open_screen("character"))
		card.item_given.connect(func(from: Dictionary, i: int): world.give_item(from, i))
		card.member_moved.connect(_on_member_moved)
		add_child(card)
		cards.append(card)
	layout_party_bar()


## Places each card by its member's row (call again after a row change, e.g. Swap Row).
func layout_party_bar() -> void:
	var gap := PAD
	var w := (PARTY_RECT.size.x - gap * 4) / 5.0
	var h := (PARTY_RECT.size.y - gap) / 2.0
	var col := {"front": 0, "back": 0}
	for card in cards:
		var row: String = "back" if card.hero.row == "back" else "front"
		var y := PARTY_RECT.position.y + (h + gap if row == "back" else 0.0)
		card.position = Vector2(PARTY_RECT.position.x + col[row] * (w + gap), y)
		card.size = Vector2(w, h)
		card.custom_minimum_size = card.size
		col[row] += 1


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
	quest_panel = QuestPanel.new()   # UI-09
	add_child(quest_panel)
	quest_panel.setup(world, QUEST_RECT)
	inventory_panel = InventoryPanel.new()
	inventory_panel.name = "Inventory"
	inventory_panel.position = INVENTORY_RECT.position
	inventory_panel.size = INVENTORY_RECT.size
	var s := HudTheme.box(HudTheme.PANEL, HudTheme.BORDER, HudTheme.PANEL_RADIUS, 1, int(PAD))
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	inventory_panel.add_theme_stylebox_override("panel", s)
	add_child(inventory_panel)
	inventory_panel.setup(world)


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
	full_map.tooltip_text = "Click a tile to walk there, anywhere else to close (M)"
	full_map.tile_clicked.connect(_on_full_map_click)
	full_map.visible = false
	add_child(full_map)


## Rest (T or the Rest button, SRV-03), unless the full map is in front.
func try_rest() -> void:
	if not full_map.visible:
		world.rest()


## A click on the full map (MOV-10): on a tile the party has seen and can stand on, it walks there by
## the shortest known way and the map closes; anywhere else, the map just closes.
func _on_full_map_click(tile: Vector2i) -> void:
	if world.map.in_bounds(tile) and world.automap.is_seen(tile) and not world.map.blocks_move(tile):
		var why := world.walk_to(tile)
		if why != "":
			world.add_message(why + ".")
	toggle_full_map()


## A party card dropped on another (PTY-06): that member moves to its place, and the bar is rebuilt.
func _on_member_moved(from: int, to: int) -> void:
	if from == to:
		return   # dropped back on its own card
	var why := world.reorder(from, to)
	if why != "":
		world.add_message(why + ".")
		return
	set_world(world)
	select_member(to)


func _build_pause_banner() -> void:
	pause_banner = PanelContainer.new()
	pause_banner.name = "PauseBanner"
	pause_banner.add_theme_stylebox_override("panel", HudTheme.box(Color(HudTheme.PANEL, 0.9), HudTheme.ACCENT, HudTheme.PILL_RADIUS))
	var l := HudTheme.label("PAUSED  ·  P or Y to resume", 18, HudTheme.ACCENT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_banner.add_child(l)
	pause_banner.custom_minimum_size = Vector2(300, 0)
	pause_banner.position = Vector2(VIEW_RECT.position.x + (VIEW_RECT.size.x - 300) / 2.0, VIEW_RECT.position.y + 64)
	pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_banner.visible = false
	add_child(pause_banner)
	rest_banner = PanelContainer.new()   # SRV-03: a rest in progress
	rest_banner.name = "RestBanner"
	rest_banner.add_theme_stylebox_override("panel", HudTheme.box(Color(HudTheme.PANEL, 0.9), HudTheme.ACCENT, HudTheme.PILL_RADIUS))
	_rest_label = HudTheme.label("", 18, HudTheme.ACCENT)
	_rest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rest_banner.add_child(_rest_label)
	rest_banner.custom_minimum_size = Vector2(300, 0)
	rest_banner.position = pause_banner.position
	rest_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest_banner.visible = false
	add_child(rest_banner)


func _build_screen_panel() -> void:
	screen_panel = HudTheme.panel("ScreenPanel", VIEW_RECT, int(PAD))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	screen_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_screen_title = HudTheme.label("", 18, HudTheme.ACCENT)
	_screen_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_screen_title)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.tooltip_text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(0, HUD_BUTTON_H)
	HudTheme.style_button(close, 14)
	close.pressed.connect(close_screen)
	_screen_paused = HudTheme.label("PAUSED", 16, HudTheme.ACCENT)   # the pause banner is under this screen
	_screen_paused.name = "Paused"
	head.add_child(_screen_paused)
	head.add_child(close)
	var bar: Control = get_node("HudButtons")   # stays on top, at the right of this row (Pause still works)
	var room := Control.new()
	room.custom_minimum_size = Vector2(bar.size.x + 4.0, 0)
	head.add_child(room)
	inventory_screen = InventoryScreen.new()
	inventory_screen.name = "InventoryScreen"
	v.add_child(inventory_screen)
	inventory_screen.setup(world)
	character_sheet = CharacterSheet.new()
	character_sheet.name = "CharacterSheet"
	v.add_child(character_sheet)
	character_sheet.setup(world)
	screen_panel.visible = false
	add_child(screen_panel)
	move_child(bar, -1)


func _build_menu() -> void:
	recruit_screen = RecruitScreen.new()
	recruit_screen.set_classes((balance.c("CLASSES") as Dictionary).keys(), int(dungeon.party.get("name_max_length", 16)))
	recruit_screen.set_looks(dungeon.party.get("looks", []))
	recruit_screen.block = func(n: String, l: String) -> String: return world.campaign.recruit_block(n, l)
	recruit_screen.joined.connect(_on_recruit_joined)
	recruit_screen.declined.connect(_on_recruit_declined)
	add_child(recruit_screen)
	dialog_screen = DialogScreen.new()
	dialog_screen.answered.connect(_on_dialog_answered)
	add_child(dialog_screen)
	menu = GameMenu.new()
	menu.closed.connect(_on_menu_closed)
	menu.describe_slot = func(slot: int) -> String: return SaveGame.describe(saves_dir, slot)
	menu.save_requested.connect(save_to)
	menu.load_requested.connect(load_from)
	menu.new_game_requested.connect(new_game)
	add_child(menu)   # last, so it sits over everything


# --- Refresh ------------------------------------------------------------------------------

func _refresh(delta: float) -> void:
	var dir := FloorMap.DIR_NAMES[world.party.facing]
	compass.text = "%s  ·  %s" % [dir, world.dungeon.floor_name(world.floor_num)]
	facing_label.text = "Facing %s" % dir.substr(0, 1)
	pause_banner.visible = world.clock.paused and not menu.visible and not recruit_screen.visible and not dialog_screen.visible
	rest_banner.visible = world.resting > 0.0 and not pause_banner.visible
	if rest_banner.visible:
		_rest_label.text = "RESTING  ·  %d s" % ceili(world.resting)
	_screen_paused.visible = world.clock.paused
	while _shown_messages < world.messages.size():
		if _shown_messages > 0:
			message_log.newline()
		message_log.add_text(world.messages[_shown_messages])
		_shown_messages += 1
	while message_log.get_paragraph_count() > LOG_SCROLLBACK:
		message_log.remove_paragraph(0)
	_relayout_if_rows_changed()   # a Swap Row chosen while paused lands later
	for c in cards:
		c.refresh(delta)
	action_bar.refresh(selected)
	inventory_panel.refresh()
	if screen_shown == "inventory":
		inventory_screen.refresh()
	elif screen_shown == "character":
		character_sheet.refresh()

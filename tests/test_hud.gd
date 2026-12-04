extends GutTest
## The main screen layout at 1440 × 900 (GDD §14.1; UI-01..05, UI-08). The look is checked with
## godot-ai screenshots; these tests pin the measurements and the wiring.

const M := PartyMover.Move

var screen: MainScreen


func before_each() -> void:
	screen = MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
	add_child_autofree(screen)


func _rect(node_name: String) -> Rect2:
	var c: Control = screen.get_node(node_name)
	return Rect2(c.position, c.size * c.scale)   # the view is rendered at window pixels and scaled


func test_view_and_columns() -> void:   # UI-01, UI-02
	assert_eq(_rect("View"), Rect2(16, 16, 1052, 642))
	assert_eq(_rect("MapPanel").position.x, 1084.0, "right column after a 16 px gap")
	assert_eq(_rect("MapPanel").size.x, 340.0)
	assert_eq(_rect("Inventory").end.y, 884.0, "16 px bottom padding")


func test_party_bar_has_two_rows_of_cards() -> void:   # UI-01, PTY-01, Q-22
	await get_tree().process_frame   # let the cards lay out
	assert_eq(screen.cards.size(), 5)
	var front: Array[Rect2] = []
	var back: Array[Rect2] = []
	for i in 5:
		var r := _rect("Card%d" % (i + 1))
		assert_almost_eq(r.size.x, 197.6, 0.5)
		assert_almost_eq(r.size.y, 97.0, 0.5, "two rows and a 16 px gap fill 210 px")
		if screen.cards[i].hero.row == "back":
			back.append(r)
		else:
			front.append(r)
	assert_false(front.is_empty())
	assert_false(back.is_empty())
	for r in front:
		assert_eq(r.position.y, 674.0, "front row on top")
	for r in back:
		assert_almost_eq(r.position.y, 787.0, 0.5, "back row below, 16 px gap")
		assert_almost_eq(r.end.y, 884.0, 0.5, "16 px bottom padding")
	assert_eq(front[0].position.x, 16.0, "each row starts at the left")
	assert_eq(back[0].position.x, 16.0)
	for row in [front, back]:
		for i in row.size() - 1:
			assert_almost_eq(row[i + 1].position.x - row[i].end.x, 16.0, 0.5, "16 px gaps")
	var portrait: Control = screen.cards[0].find_child("Portrait", true, false)
	assert_eq(portrait.custom_minimum_size, Vector2(64, 79))


func test_compass_shows_facing_and_floor() -> void:   # UI-03
	screen._refresh(0.0)
	assert_string_contains(screen.compass.text, FloorMap.DIR_NAMES[screen.world.party.facing])
	assert_string_contains(screen.compass.text, "Sewer Level 1")


func test_message_log_keeps_history() -> void:   # UI-04
	for i in 25:
		screen.world.add_message("event %d" % i)
	screen._refresh(0.0)
	var text := screen.message_log.get_parsed_text()
	assert_string_contains(text, "event 0", "older events stay for scrolling back")
	assert_string_contains(text, "event 24")
	assert_true(screen.message_log.scroll_following, "new events scroll into view")
	await get_tree().process_frame
	assert_almost_eq(screen.message_log.get_parent().size.x, 480.0, 0.5)
	var line_h := ThemeDB.fallback_font.get_height(MainScreen.LOG_FONT)
	assert_gte(screen.message_log.size.y, line_h * MainScreen.LOG_LINES, "ten whole lines fit")


func test_move_pad_has_six_buttons_that_move() -> void:   # UI-05
	assert_eq(screen.move_pad.get_child_count(), 6)
	for b in screen.move_pad.get_children():
		assert_eq((b as Button).custom_minimum_size, Vector2(52, 52))
	var facing := screen.world.party.facing
	var b := screen.move_pad.get_child(2) as Button   # turn right
	b.button_down.emit()   # moves on press, not on release (Q-29)
	assert_eq(screen.world.party.facing, (facing + 1) % 4)
	assert_eq(screen.move_pad.held, M.TURN_RIGHT, "held down")
	b.button_up.emit()
	assert_eq(screen.move_pad.held, -1)


func test_holding_a_pad_button_keeps_turning() -> void:   # Q-29: hold to walk or turn, like a key
	var facing := screen.world.party.facing
	var b := screen.move_pad.get_child(2) as Button
	b.button_down.emit()
	for i in 200:   # let the first turn finish; the held button starts the next one
		screen.world.update(0.05)
		screen._repeat_held_move()
		if screen.world.party.facing == (facing + 2) % 4:
			break
	assert_eq(screen.world.party.facing, (facing + 2) % 4, "a second turn while held")
	b.button_up.emit()


func test_view_clicks_move_the_party() -> void:   # Q-29, CTL-05
	var facing := screen.world.party.facing
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = MainScreen.VIEW_RECT.position + Vector2(60, 300)   # left third
	screen._gui_input(click)
	assert_eq(screen.world.party.facing, (facing + 3) % 4, "the left third turns left")


func test_on_screen_buttons() -> void:   # Q-29, UI-15: Inventory, Character, Pause, Menu
	for n in ["Inventory", "Character", "Pause", "Menu"]:
		assert_true(screen.hud_buttons.has(n), n)
		assert_gte(screen.hud_buttons[n].custom_minimum_size.y, 40.0, "big enough to tap")
	var bar: Control = screen.get_node("HudButtons")
	assert_true(MainScreen.VIEW_RECT.encloses(Rect2(bar.position, bar.size)), "inside the view")
	screen.hud_buttons["Inventory"].pressed.emit()
	assert_true(screen.screen_panel.visible)
	assert_eq(screen.screen_shown, "inventory")
	screen.close_screen()
	assert_false(screen.screen_panel.visible)
	var paused := screen.world.clock.paused
	screen.hud_buttons["Pause"].pressed.emit()
	assert_ne(screen.world.clock.paused, paused, "Pause toggles the pause")
	screen.hud_buttons["Menu"].pressed.emit()
	assert_true(screen.menu.visible)


func test_action_bar() -> void:   # UI-14, CMB-05
	await get_tree().process_frame
	var bar := screen.action_bar
	assert_eq(bar.buttons.size(), 8)
	var r := Rect2(bar.position, bar.size)
	assert_true(MainScreen.VIEW_RECT.encloses(r), "inside the view")
	var log_panel: Control = screen.get_node("MessageLog")
	assert_false(r.intersects(log_panel.get_rect()), "clear of the message log")
	assert_false(r.intersects(screen.move_pad.get_rect()), "clear of the movement pad")
	screen.select_member(4)
	screen._refresh(0.0)
	assert_string_contains(bar.title.text, "Occultist")
	assert_string_contains(bar.buttons["cast"].tooltip_text, "Fire")
	assert_true(bar.buttons["use_item"].disabled, "no items yet")
	screen.select_member(4)
	bar.buttons["swap_row"].pressed.emit()
	screen._refresh(0.0)
	assert_eq(screen.cards[4].hero.row, "front")
	assert_eq(screen.cards[4].position.y, 674.0, "its card moves to the top row")


func test_f_keys_and_shoulder_combos() -> void:   # CTL-04
	assert_eq(Controls.shoulder_action(JOY_BUTTON_X, true, false), "cast")
	assert_eq(Controls.shoulder_action(JOY_BUTTON_B, false, true), "flee")
	assert_eq(Controls.shoulder_action(JOY_BUTTON_RIGHT_SHOULDER, false, true), "ultimate")
	assert_eq(Controls.shoulder_action(JOY_BUTTON_X, false, false), "", "X alone is still the inventory")
	var f4 := InputEventAction.new()
	f4.action = "act_defend"
	f4.pressed = true
	screen.select_member(0)
	screen._unhandled_input(f4)
	assert_gt(screen.world.combat.members[0].defending, 0.0, "F4 Defends")


func test_one_trigger_pull_one_action() -> void:   # CTL-04 (review fix)
	screen.select_member(0)
	var w := screen.world
	var calls := 0
	for v in [0.3, 0.6, 0.8, 1.0, 0.9]:   # one pull past the deadzone
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_TRIGGER_LEFT
		e.axis_value = v
		var before: float = w.combat.members[0].defending
		w.combat.members[0].cd = 0.0
		screen._unhandled_input(e)
		if w.combat.members[0].defending > before:
			calls += 1
	assert_eq(calls, 1, "Defend once per pull")
	var release := InputEventJoypadMotion.new()
	release.axis = JOY_AXIS_TRIGGER_LEFT
	release.axis_value = 0.0
	screen._unhandled_input(release)
	w.combat.members[0].cd = 0.0
	w.combat.members[0].defending = 0.0
	var again := InputEventJoypadMotion.new()
	again.axis = JOY_AXIS_TRIGGER_LEFT
	again.axis_value = 1.0
	screen._unhandled_input(again)
	assert_gt(w.combat.members[0].defending, 0.0, "a new pull Defends again")


func test_p_pauses_while_a_screen_is_open() -> void:   # CTL-03 (review fix)
	screen.open_screen("inventory")
	var p := InputEventAction.new()
	p.action = "pause"
	p.pressed = true
	screen._unhandled_input(p)
	assert_true(screen.world.clock.paused)
	assert_true(screen.screen_panel.visible, "the screen stays open")


func test_clicks_between_the_hud_buttons_do_not_move() -> void:   # review fix
	var bar: Control = screen.get_node("HudButtons")
	var facing := screen.world.party.facing
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = bar.position + Vector2(bar.size.x - 1, bar.size.y / 2)
	screen._gui_input(click)
	assert_eq(screen.world.party.facing, facing)


func test_the_open_sheet_follows_the_selection() -> void:   # review fix
	screen.open_screen("character")
	screen.select_member(3)
	assert_string_contains(screen._screen_title.text, screen.cards[3].hero.cls)


func test_inventory_panel_shows_the_selected_pack() -> void:   # UI-10, Q-21
	var panel := screen.inventory_panel
	panel.refresh()
	assert_eq(panel.slots.size(), 15, "5 × 3 slots")
	assert_eq(panel.slots[0].stack().id, "small_healing_potion")
	assert_eq(panel.slots[1].stack().id, "bread")
	assert_string_contains(panel.weight_label.text, "Weight 3 / 240")
	assert_eq(panel.gold_label.text, "Gold 0")
	screen.select_member(3)   # the Doctor also carries a mana potion
	assert_eq(panel.slots[1].stack().id, "small_mana_potion")
	assert_eq(panel.page_label.text, "1 / 2")
	panel.set_page(1)
	assert_eq(panel.page_label.text, "2 / 2")
	assert_eq(panel.slots[9].locked, "", "slot 25")
	assert_eq(panel.slots[10].locked, "Packs hold 25 items", "no slot 26")


func test_drag_and_drop_moves_and_equips() -> void:   # INV-04
	var w := screen.world
	var bread := screen.inventory_panel.slots[1]
	var target := screen.inventory_panel.slots[7]
	var data: Variant = bread._get_drag_data(Vector2.ZERO)
	assert_true(target._can_drop_data(Vector2.ZERO, data))
	target._drop_data(Vector2.ZERO, data)
	assert_eq(w.inventory.at(Inventory.pack_at(0, 7)).id, "bread")
	# The Soldier's shield, from the character sheet to the pack and back.
	var shield_slot: ItemSlot = screen.character_sheet.slots["off_hand"]
	data = shield_slot._get_drag_data(Vector2.ZERO)
	screen.inventory_panel.slots[2]._drop_data(Vector2.ZERO, data)
	assert_eq(w.combat.members[0].shield, 0.0, "the shield came off")
	shield_slot._drop_data(Vector2.ZERO, screen.inventory_panel.slots[2]._get_drag_data(Vector2.ZERO))
	assert_almost_eq(w.combat.members[0].shield, 0.34, 0.001)
	# Bread can't be worn: refused, with the reason in the log.
	shield_slot._drop_data(Vector2.ZERO, screen.inventory_panel.slots[7]._get_drag_data(Vector2.ZERO))
	assert_eq(w.inventory.at(Inventory.pack_at(0, 7)).id, "bread")
	assert_eq(w.messages[-1], "Can't be worn.")


func test_drop_on_a_party_card_gives_the_item() -> void:   # INV-04, GDD §14.1
	var data: Variant = screen.inventory_panel.slots[1]._get_drag_data(Vector2.ZERO)
	assert_true(screen.cards[4]._can_drop_data(Vector2.ZERO, data))
	screen.cards[4]._drop_data(Vector2.ZERO, data)
	assert_null(screen.world.inventory.at(Inventory.pack_at(0, 1)))
	assert_eq(screen.world.inventory.at(Inventory.pack_at(4, 2)).count, 4, "the Occultist's 2 bread plus 2")


func test_tapping_a_potion_drinks_it() -> void:   # INV-04: tap to use
	var h := screen.world.combat.members[0]
	h.hp = h.max_hp * 0.5
	var slot := screen.inventory_panel.slots[0]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	slot._gui_input(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	slot._gui_input(release)
	assert_almost_eq(h.hp, h.max_hp * 0.6, 0.01)
	assert_null(slot.stack(), "used up")


func test_character_sheet_shows_gear_stats() -> void:   # UI-15
	screen.open_screen("character")
	screen.character_sheet.refresh()
	var text := screen.character_sheet.stats_label.text
	assert_string_contains(text, "Damage 1d1 (Dagger)")
	assert_string_contains(text, "Action cooldown 1.05 s")
	assert_string_contains(text, "Armor: takes 10% less damage")
	assert_string_contains(text, "Shield: blocks 34% while Defending")
	assert_eq(screen.character_sheet.slots.size(), 8, "INV-03")
	assert_eq(screen.character_sheet.slots["main_hand"].stack().id, "dagger")


func test_inventory_screen_shows_every_pack_and_the_shared_slots() -> void:   # UI-15
	screen.open_screen("inventory")
	screen.inventory_screen.refresh()
	var shared: GridContainer = screen.inventory_screen.find_child("Shared", true, false)
	assert_eq(shared.get_child_count(), 60, "INV-01")
	var pack: GridContainer = screen.inventory_screen.find_child("Pack5", true, false)
	assert_eq(pack.get_child_count(), 25)
	assert_string_contains(screen.inventory_screen.pack_labels[4].text, "Occultist")


func test_card_right_click_opens_the_character_sheet() -> void:   # Q-29
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	screen.cards[3]._gui_input(right)
	assert_eq(screen.selected, 3)
	assert_eq(screen.screen_shown, "character")


func test_card_long_press_opens_the_character_sheet() -> void:   # Q-29: touch
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	screen.cards[1]._gui_input(press)
	assert_eq(screen.screen_shown, "", "a tap only selects")
	screen.cards[1].refresh(0.6)
	assert_eq(screen.screen_shown, "character", "held for half a second: the sheet")


func test_minimap_opens_the_full_map() -> void:   # UI-08
	await get_tree().process_frame   # let the containers lay out before measuring
	assert_eq(screen.minimap.size, Vector2(308, 242))
	var panel: Control = screen.get_node("MapPanel")
	assert_almost_eq(screen.minimap.global_position.x - panel.global_position.x, 16.0, 0.5, "16 px padding")
	assert_false(screen.full_map.visible)
	screen.minimap.clicked.emit()
	assert_true(screen.full_map.visible)
	screen.full_map.tile_clicked.emit(Vector2i(-1, -1))   # off the floor: it just closes (MOV-10)
	assert_false(screen.full_map.visible)


func test_selecting_a_card() -> void:
	screen.cards[2].selected.emit(2)
	assert_eq(screen.selected, 2)
	assert_true(screen.cards[2]._is_selected)
	assert_false(screen.cards[0]._is_selected)


func test_card_numbers_follow_the_hero() -> void:   # UI-06 basics: HP and resource with numbers
	var hero: CombatSim.Hero = screen.cards[0].hero
	hero.hp = 7.0
	screen.cards[0].refresh(0.1)
	assert_string_contains(screen.cards[0]._hp_text.text, "7/")
	assert_true(screen.cards[0]._flash > 0.0, "damage flashes the card (UI-07)")


func test_every_floor_has_a_name_and_goal() -> void:   # GDD §10.2
	var d := screen.world.dungeon
	assert_eq((d.c("FLOOR_NAMES") as Array).size(), 30)
	assert_eq((d.c("FLOOR_GOALS") as Array).size(), 30)
	assert_eq(d.floor_name(30), "Cyberspace Boss Level")
	assert_eq(d.floor_goal(5), "Fight the boss")
	assert_eq(d.floor_goal(27), "Find the exit to meatspace")
	assert_has(screen.world.messages, "Sewer Level 1. Find the stairs down.")


func test_message_log_keeps_a_bounded_scrollback() -> void:   # UI-04
	for i in MainScreen.LOG_SCROLLBACK + 50:
		screen.world.add_message("line %d" % i)
	screen._refresh(0.0)
	assert_lte(screen.message_log.get_paragraph_count(), MainScreen.LOG_SCROLLBACK)
	assert_string_contains(screen.message_log.get_parsed_text(), "line %d" % (MainScreen.LOG_SCROLLBACK + 49))


func test_full_map_title_sits_above_the_map() -> void:
	screen.full_map.update_layout()
	assert_gte(screen.full_map._origin.y, MapCanvas.TITLE_H)
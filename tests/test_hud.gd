extends GutTest
## The main screen layout at 1440 × 900 (GDD §14.1; UI-01..05, UI-08). The look is checked with
## godot-ai screenshots; these tests pin the measurements and the wiring.

const M := PartyMover.Move

var screen: MainScreen


func before_each() -> void:
	screen = MainScreen.new()
	screen.campaign_seed = 4
	add_child_autofree(screen)


func _rect(node_name: String) -> Rect2:
	var c: Control = screen.get_node(node_name)
	return Rect2(c.position, c.size)


func test_view_and_columns() -> void:   # UI-01, UI-02
	assert_eq(_rect("View"), Rect2(16, 16, 1052, 642))
	assert_eq(_rect("MapPanel").position.x, 1084.0, "right column after a 16 px gap")
	assert_eq(_rect("MapPanel").size.x, 340.0)
	assert_eq(_rect("Inventory").end.y, 884.0, "16 px bottom padding")


func test_party_bar_has_five_cards_that_fit() -> void:   # UI-01, PTY-01
	assert_eq(screen.cards.size(), 5)
	var first := _rect("Card1")
	var last := _rect("Card5")
	assert_eq(first.position, Vector2(16, 674))
	assert_almost_eq(last.end.x, 1068.0, 0.5, "the bar spans the view's width")
	assert_almost_eq(first.size.x, 197.6, 0.5)
	assert_eq(first.size.y, 210.0)
	for i in 4:
		var a := _rect("Card%d" % (i + 1))
		var b := _rect("Card%d" % (i + 2))
		assert_almost_eq(b.position.x - a.end.x, 16.0, 0.5, "16 px gaps")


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
	assert_almost_eq(screen.message_log.get_parent().size.x, 480.0, 0.5)


func test_move_pad_has_six_buttons_that_move() -> void:   # UI-05
	assert_eq(screen.move_pad.get_child_count(), 6)
	for b in screen.move_pad.get_children():
		assert_eq((b as Button).custom_minimum_size, Vector2(52, 52))
	var facing := screen.world.party.facing
	(screen.move_pad.get_child(2) as Button).pressed.emit()   # turn right
	assert_eq(screen.world.party.facing, (facing + 1) % 4)


func test_minimap_opens_the_full_map() -> void:   # UI-08
	assert_eq(screen.minimap.size, Vector2(308, 242))
	assert_false(screen.full_map.visible)
	screen.minimap.clicked.emit()
	assert_true(screen.full_map.visible)
	screen.full_map.clicked.emit()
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

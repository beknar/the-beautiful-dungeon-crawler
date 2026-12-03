extends GutTest
## Recruiting (PTY-03..05, Q-27, Q-97, Q-99, Q-101).

const M := PartyMover.Move
const DIR := "user://test_saves"

var dungeon: DungeonData
var balance: BalanceData


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _story(f := 1, seed_value := 11) -> WorldSim:
	return Campaign.new_story(seed_value, dungeon, balance).enter(f)


## Puts the party next to the survivor, facing them, and walks into them.
func _meet(w: WorldSim) -> void:
	for d in 4:
		var p: Vector2i = w.recruit_pos - FloorMap.DIRS[d]
		if not w.map.blocks_move(p) and not w.party.occupied.has(p):
			w.party.pos = p
			w.party.from_pos = p
			w.party.facing = d
			w.party.from_facing = d
			break
	w.move(M.FORWARD)


func test_a_new_game_starts_with_one_named_soldier() -> void:   # PTY-03
	var w := _story()
	assert_eq(w.combat.members.size(), 1)
	assert_eq([w.combat.members[0].cls, w.combat.members[0].name, w.combat.members[0].looks], ["Soldier", "Mara", "slate"])
	assert_eq(w.inventory.packs.size(), 1)


func test_floors_1_to_4_have_a_survivor() -> void:   # PTY-04
	for f in [1, 2, 3, 4]:
		var w := _story(f)
		assert_true(w.recruit_pos.x >= 0, "floor %d" % f)
		assert_eq(w.map.get_tile(w.recruit_pos), FloorMap.Tile.FLOOR)
		assert_true(w.map.reachable_from(w.map.start).has(w.recruit_pos), "reachable")
		assert_eq(w.party.occupied.get(w.recruit_pos), WorldSim.SURVIVOR, "they block the way")
		for r in w.map.rooms:   # never on a room's edge row: they can't stand in a doorway
			if r.has_point(w.recruit_pos):
				assert_true(r.grow(-1).has_point(w.recruit_pos), "floor %d: inside the room" % f)
	for s in range(20, 32):   # with the survivor standing there, the stairs can still be reached
		var w := _story(1 + s % 4, s)
		var tile := w.map.get_tile(w.recruit_pos)
		w.map.set_tile(w.recruit_pos, FloorMap.Tile.WALL)
		assert_true(w.map.reachable_from(w.map.start).has(w.map.stairs_down), "seed %d: the way on stays open" % s)
		w.map.set_tile(w.recruit_pos, tile)
	assert_eq(_story(5).recruit_pos, Vector2i(-1, -1), "none from floor 5")
	var full := WorldSim.create(1, 11, dungeon, balance)   # the five-member test party
	assert_eq(full.recruit_pos, Vector2i(-1, -1), "no recruits once the party is full (PTY-05)")


func test_walking_into_the_survivor_asks_to_join() -> void:   # PTY-04
	var w := _story()
	_meet(w)
	assert_true(w.recruit_met)
	assert_string_contains(w.messages[-1], "A survivor asks to join you")
	assert_false(w.combat.active, "not a fight")


func test_joining_adds_a_member_everywhere() -> void:   # PTY-04, Q-97
	var w := _story()
	assert_eq(w.recruit("Doctor", "Dex", "copper"), "")
	assert_eq(w.combat.members.size(), 2)
	var doc: CombatSim.Hero = w.combat.members[1]
	assert_eq([doc.cls, doc.name, doc.looks, doc.level], ["Doctor", "Dex", "copper", 1])
	assert_eq(w.combat.orders.size(), 2)
	assert_eq(w.inventory.packs.size(), 2)
	assert_eq(w.inventory.worn[1]["main_hand"].id, "dagger", "a floor-1 recruit wears the starting loadout")
	assert_eq(w.inventory.worn[1]["body"].id, "orc_warriors_armor")
	assert_eq(w.inventory.at(Inventory.pack_at(1, 0)).id, "small_healing_potion", "with the starting pack")
	assert_almost_eq(doc.armor, 0.1, 0.001, "gear applied")
	assert_eq(w.recruit_pos, Vector2i(-1, -1))
	assert_false(w.party.occupied.values().has(WorldSim.SURVIVOR))
	assert_string_contains(w.messages[-1], "Dex the Doctor joins the party")
	assert_false(w.campaign.has_recruit(1), "floor 1's survivor has joined")
	assert_eq(w.campaign.travel(w, 1).recruit_pos.x >= 0, true, "floor 2 has its own")


func test_a_floor_1_recruit_gets_upgrades_out_of_sight() -> void:   # Q-99
	var w := _story()
	var before := w.loot.size()
	w.recruit("Doctor", "Dex", "copper")
	var added := w.loot.slice(before)
	assert_eq(added.size(), 2, "Templar's Armor and a better weapon for the Doctor")
	for pile in added:
		assert_false(w.automap.is_seen(pile["pos"]), "placed where the party hasn't looked")
		assert_eq(w.map.get_tile(pile["pos"]), FloorMap.Tile.FLOOR)


func test_names_and_looks_must_differ() -> void:   # PTY-04
	var w := _story()
	assert_string_contains(w.recruit("Doctor", "mara", "copper"), "already in the party")
	assert_string_contains(w.recruit("Doctor", "Dex", "slate"), "already has those looks")
	assert_eq(w.recruit("Doctor", "  ", "copper"), "Give them a name")
	assert_eq(w.combat.members.size(), 1, "nobody joined")
	assert_eq(w.recruit("Soldier", "Dex", "copper"), "", "a class can be picked again")


## Q-97: a recruit arrives in the gear the simulation's heroes wear on that floor.
func test_recruit_gear_matches_the_simulation() -> void:
	var sim := CampaignSim.new(balance, 1, "careful")
	for f in [2, 3, 4]:
		for cls in ["Soldier", "Doctor", "Assassin", "Occultist", "Martial Artist"]:
			var c := Campaign.new_story(3, dungeon, balance)
			for m in c.members:   # recruits join at the party's level (its lowest member's)
				m.level = f
			var i := c.add_member(cls, "Rook", "moss", f)
			var w := c.enter(f)
			var h: CombatSim.Hero = w.combat.members[i]
			var s := sim.make_hero(cls, f)
			assert_eq(h.die, s.die, "floor %d %s die" % [f, cls])
			assert_almost_eq(h.armor, s.armor, 0.001, "floor %d %s armor" % [f, cls])
			assert_almost_eq(h.weapon_cd, s.weapon_cd, 0.001, "floor %d %s cooldown" % [f, cls])
			assert_eq(h.twin, s.twin, "floor %d %s two blades" % [f, cls])
			assert_almost_eq(h.flat, s.flat, 0.001, "floor %d %s flat bonus" % [f, cls])


func test_recruits_are_saved() -> void:   # SAV-02
	var w := _story()
	w.recruit("Occultist", "Nia", "plum")
	var w2 := SaveGame.load_world(SaveGame.to_dict(w), dungeon, balance)
	assert_eq(w2.combat.members.size(), 2)
	assert_eq([w2.combat.members[1].name, w2.combat.members[1].looks], ["Nia", "plum"])
	assert_eq(w2.campaign.recruited, [1] as Array[int])
	assert_eq(w2.recruit_pos, Vector2i(-1, -1), "the survivor doesn't come back")


func test_screen_recruits() -> void:   # PTY-04, UI-11
	var screen := MainScreen.new()
	screen.campaign_seed = 11
	screen.saves_dir = DIR
	add_child_autofree(screen)
	assert_eq(screen.cards.size(), 1, "a new game: one card")
	screen.world.recruit_met = true
	screen._process(0.0)
	assert_true(screen.recruit_screen.visible)
	assert_true(screen.world.clock.paused, "paused while choosing")
	assert_true(screen.recruit_screen.join_button.disabled, "pick a class first")
	screen.recruit_screen.choose_class("Assassin")
	screen.recruit_screen.name_edit.text = "Mara"
	screen.recruit_screen._update()
	assert_true(screen.recruit_screen.join_button.disabled, "the name is taken")
	assert_true(screen.recruit_screen.look_buttons["slate"].disabled, "Mara's looks are taken")
	screen.recruit_screen.name_edit.text = "Juno"
	screen.recruit_screen._update()
	assert_false(screen.recruit_screen.join_button.disabled)
	screen.recruit_screen.join_button.pressed.emit()
	assert_false(screen.recruit_screen.visible)
	assert_eq(screen.cards.size(), 2, "a second card")
	assert_eq(screen.selected, 1, "the new member is selected")
	assert_false(screen.world.clock.paused)


func test_recruit_screen_keys() -> void:   # review fix: Esc while typing, Enter to join
	var screen := MainScreen.new()
	screen.campaign_seed = 11
	screen.saves_dir = DIR
	add_child_autofree(screen)
	screen.world.recruit_met = true
	screen._process(0.0)
	screen.recruit_screen.name_edit.grab_focus()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	screen.recruit_screen._input(esc)
	assert_false(screen.recruit_screen.visible, "Esc is Not now, even in the name field")
	assert_eq(screen.cards.size(), 1)
	screen.world.recruit_met = true
	screen._process(0.0)
	screen.recruit_screen.choose_class("Occultist")
	screen.recruit_screen.name_edit.text = "Nia"
	screen.recruit_screen._update()
	screen.recruit_screen.name_edit.text_submitted.emit("Nia")
	assert_eq(screen.cards.size(), 2, "Enter joins")

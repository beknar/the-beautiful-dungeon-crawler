extends GutTest
## Items, packs, equipment and Use Item (GDD §11, INV-01..09, CMB-05, MOV-11; data/items.json).

var dungeon: DungeonData
var balance: BalanceData
var db: ItemDB

const ARENA := [
	"#######",
	"#.....#",
	"#.....#",
	"#..@..#",
	"#.....#",
	"#.....#",
	"#######",
]

const SOLDIER := 0
const MARTIAL_ARTIST := 1
const ASSASSIN := 2
const DOCTOR := 3
const OCCULTIST := 4


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()
	db = ItemDB.load_from()


func _world() -> WorldSim:
	return WorldSim.on_map(FloorMap.from_rows(ARENA), dungeon, balance, 7)


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		w.update(0.05)


func _count(kind: String) -> int:
	return db.items.values().filter(func(it): return it["kind"] == kind).size()


# ---- data ---------------------------------------------------------------------

func test_items_match_the_gdd_tables() -> void:   # ITM-03: generated from GDD §11
	assert_eq(_count("weapon"), 42, "29 medieval + 12 modern weapons (§11.2) + The Commander's Sword (§11.7a)")
	assert_eq(_count("unarmed"), 12, "§11.2a")
	assert_eq(_count("armor"), 25, "§11.3")
	assert_eq(_count("shield"), 15, "§11.4")
	assert_eq(_count("potion"), 24, "8 tiers of healing, mana and speed potions (§11.5)")
	assert_eq(_count("food"), 20, "§11.6")
	assert_eq(_count("ammo"), 6, "§11.2b")
	assert_eq(_count("ring"), 30, "3 types × 10 tiers (§11.8)")
	assert_eq(_count("quest"), 12, "§11.7")
	var d := db.item("dagger")
	assert_eq([int(d["die"]), int(d["speed"]), float(d["weight"]), d["type"]], [1, -8, 1.0, "Short Blade"])
	assert_eq(db.item("orc_warriors_armor")["taken"], 0.1)
	assert_eq(db.item("viking_round_shield")["block"], 0.04)
	assert_eq(db.item("nail_gun")["ammo"], "nails")
	assert_true(db.two_handed("plate_knights_sword"))
	assert_false(db.two_handed("viking_short_sword"))


func test_stack_sizes() -> void:   # INV-02
	assert_eq(db.stack_max("small_healing_potion"), 30)
	assert_eq(db.stack_max("bread"), 30)
	assert_eq(db.stack_max("arrows"), 30)
	assert_eq(db.stack_max("dagger"), 1)
	assert_eq(db.stack_max("hp_ring_1"), 1, "rings don't stack (Q-16)")


# ---- class gear limits (INV-08) -------------------------------------------------

func test_class_gear_limits() -> void:
	assert_eq(db.equip_block("Occultist", "orc_warriors_armor", "body"), "Occultists can't wear armor")
	assert_eq(db.equip_block("Occultist", "viking_short_sword", "main_hand"), "Occultists can't use short sword weapons")
	assert_eq(db.equip_block("Occultist", "dagger", "main_hand"), "")
	assert_eq(db.equip_block("Martial Artist", "templars_armor", "body"), "Martial Artists can't wear medium armor")
	assert_eq(db.equip_block("Martial Artist", "cotton_wraps", "main_hand"), "")
	assert_eq(db.equip_block("Soldier", "cotton_wraps", "main_hand"), "Martial Artists only")
	assert_eq(db.equip_block("Martial Artist", "viking_round_shield", "off_hand"), "Martial Artists can't use shields")
	assert_eq(db.equip_block("Assassin", "beast_shield", "off_hand"), "Wood shields only")
	assert_eq(db.equip_block("Assassin", "viking_round_shield", "off_hand"), "")
	assert_eq(db.equip_block("Assassin", "bear_warriors_armor", "body"), "Assassins can't wear heavy armor")
	assert_eq(db.equip_block("Doctor", "arming_sword", "main_hand"), "Doctors can't use 1h sword weapons")
	assert_eq(db.equip_block("Doctor", "viking_short_sword", "main_hand"), "")
	assert_eq(db.equip_block("Soldier", "baseball_bat", "main_hand"), "")
	assert_eq(db.equip_block("Soldier", "dagger", "body"), "Goes in the Main Hand slot")
	assert_eq(db.equip_block("Soldier", "hp_ring_1", "ring_2"), "")
	assert_eq(db.equip_block("Soldier", "bread", "main_hand"), "Can't be worn")


func test_only_the_assassin_holds_a_second_blade() -> void:   # CMB-16
	assert_eq(db.equip_block("Assassin", "dagger", "off_hand"), "")
	assert_eq(db.equip_block("Soldier", "dagger", "off_hand"), "Only the Assassin fights with two blades")
	assert_eq(db.equip_block("Assassin", "viking_short_sword", "off_hand"), "Goes in the Main Hand slot")


func test_two_handed_weapon_locks_the_off_hand() -> void:
	var inv := Inventory.new(db, ["Soldier"])
	assert_eq(inv.equip_new(0, "viking_round_shield", "off_hand"), "")
	inv.add(0, "plate_knights_sword")
	assert_eq(inv.move(Inventory.pack_at(0, 0), Inventory.worn_at(0, "main_hand")), "")
	assert_null(inv.at(Inventory.worn_at(0, "off_hand")), "the shield came off")
	assert_eq(inv.at(Inventory.pack_at(0, 0)).id, "viking_round_shield", "into the pack")
	assert_eq(inv.move(Inventory.pack_at(0, 0), Inventory.worn_at(0, "off_hand")), "Two-handed weapon: Off Hand is locked")


func test_two_handed_weapon_swapped_in_from_the_hand_side() -> void:   # review fix
	var inv := Inventory.new(db, ["Soldier"])
	inv.equip_new(0, "dagger", "main_hand")
	inv.equip_new(0, "viking_round_shield", "off_hand")
	inv.add(0, "plate_knights_sword")
	assert_eq(inv.move(Inventory.worn_at(0, "main_hand"), Inventory.pack_at(0, 0)), "")
	assert_eq(inv.at(Inventory.worn_at(0, "main_hand")).id, "plate_knights_sword")
	assert_null(inv.at(Inventory.worn_at(0, "off_hand")), "the shield came off")
	assert_eq(inv.at(Inventory.pack_at(0, 0)).id, "dagger")
	assert_eq(inv.at(Inventory.pack_at(0, 1)).id, "viking_round_shield")


func test_two_handed_weapon_from_a_full_pack() -> void:   # review fix
	var inv := Inventory.new(db, ["Soldier"])
	inv.equip_new(0, "viking_round_shield", "off_hand")
	inv.add(0, "plate_knights_sword")
	for i in 24:
		inv.add(0, "dagger")
	assert_eq(inv.move(Inventory.pack_at(0, 0), Inventory.worn_at(0, "main_hand")), "", "the sword's slot takes the shield")
	assert_eq(inv.at(Inventory.pack_at(0, 0)).id, "viking_round_shield")
	inv.move(Inventory.worn_at(0, "main_hand"), Inventory.shared_at(0))
	inv.move(Inventory.pack_at(0, 0), Inventory.worn_at(0, "off_hand"))
	inv.add(0, "bread")   # full again, and the sword is in the shared slots
	assert_eq(inv.move(Inventory.shared_at(0), Inventory.worn_at(0, "main_hand")), "No room in the pack for the Off Hand item")
	assert_eq(inv.at(Inventory.shared_at(0)).id, "plate_knights_sword", "undone")
	assert_eq(inv.at(Inventory.worn_at(0, "off_hand")).id, "viking_round_shield")


# ---- packs, stacks and the shared slots ------------------------------------------

func test_stacks_fill_up_to_30() -> void:   # INV-02
	var inv := Inventory.new(db, ["Soldier"])
	assert_eq(inv.add(0, "bread", 45), 0)
	assert_eq([inv.at(Inventory.pack_at(0, 0)).count, inv.at(Inventory.pack_at(0, 1)).count], [30, 15])
	inv.add(0, "bread", 10)
	assert_eq(inv.at(Inventory.pack_at(0, 1)).count, 25, "fills the stack that has room")
	inv.packs[0][2] = Inventory.Stack.new("bread", 4)
	assert_eq(inv.move(Inventory.pack_at(0, 2), Inventory.pack_at(0, 1)), "")
	assert_eq(inv.at(Inventory.pack_at(0, 1)).count, 29)
	assert_null(inv.at(Inventory.pack_at(0, 2)), "merged away")


func test_merge_moves_only_what_fits() -> void:
	var inv := Inventory.new(db, ["Soldier"])
	inv.add(0, "bread", 28)
	inv.packs[0][1] = Inventory.Stack.new("bread", 5)
	assert_eq(inv.move(Inventory.pack_at(0, 1), Inventory.pack_at(0, 0)), "")
	assert_eq([inv.at(Inventory.pack_at(0, 0)).count, inv.at(Inventory.pack_at(0, 1)).count], [30, 3])


func test_pack_holds_25() -> void:   # INV-07
	var inv := Inventory.new(db, ["Soldier"])
	assert_eq(inv.packs[0].size(), 25)
	for i in 25:
		inv.add(0, "dagger")
	assert_eq(inv.add(0, "dagger"), 1, "the 26th doesn't fit")


func test_weight_and_encumbrance() -> void:   # INV-07, MOV-11
	var inv := Inventory.new(db, ["Soldier", "Doctor"])
	assert_eq(inv.equip_new(0, "orc_warriors_armor", "body"), "")
	assert_eq(inv.weight(0), 0.0, "worn gear doesn't count")
	inv.add(0, "bread", 3)
	inv.add(0, "small_healing_potion", 2)
	assert_almost_eq(inv.weight(0), 5.0, 0.001)
	assert_false(inv.encumbered())
	for i in 10:
		inv.add(1, "epic_plate")   # 31 each
	assert_true(inv.weight(1) > 240.0)
	assert_true(inv.encumbered(), "one member over the limit slows the party")


func test_shared_slots_hold_equipment_only_and_not_in_a_fight() -> void:   # INV-01
	var inv := Inventory.new(db, ["Soldier"])
	inv.add(0, "bread")
	inv.add(0, "dagger")
	assert_eq(inv.shared.size(), 60)
	assert_eq(inv.move(Inventory.pack_at(0, 0), Inventory.shared_at(0)), "Only equipment goes in the shared slots")
	assert_eq(inv.move(Inventory.pack_at(0, 1), Inventory.shared_at(0), true), "Not during a fight")
	assert_eq(inv.move(Inventory.pack_at(0, 1), Inventory.shared_at(0)), "")
	assert_eq(inv.at(Inventory.shared_at(0)).id, "dagger")


func test_swap_checks_both_ways() -> void:
	var inv := Inventory.new(db, ["Occultist"])
	assert_eq(inv.equip_new(0, "dagger", "main_hand"), "")
	inv.add(0, "viking_short_sword")
	assert_eq(inv.move(Inventory.pack_at(0, 0), Inventory.worn_at(0, "main_hand")), "Occultists can't use short sword weapons")
	assert_eq(inv.at(Inventory.worn_at(0, "main_hand")).id, "dagger", "nothing changed")
	inv.add(0, "bread")
	assert_eq(inv.move(Inventory.worn_at(0, "main_hand"), Inventory.pack_at(0, 1)), "Can't be worn",
		"bread can't swap into the hand")


func test_give_to_a_member() -> void:
	var inv := Inventory.new(db, ["Soldier", "Doctor"])
	inv.add(0, "bread", 2)
	inv.add(1, "bread", 29)
	assert_eq(inv.give(Inventory.pack_at(0, 0), 1), "")
	assert_eq(inv.at(Inventory.pack_at(1, 0)).count, 30)
	assert_eq(inv.at(Inventory.pack_at(1, 1)).count, 1)
	assert_null(inv.at(Inventory.pack_at(0, 0)))


# ---- gear sets the stats ----------------------------------------------------------

func test_starting_gear_sets_the_stats() -> void:
	var w := _world()
	var s := w.combat.members[SOLDIER]
	assert_eq(s.die, 1, "Dagger")
	assert_almost_eq(s.armor, 0.10, 0.001, "Orc Warrior's Armor")
	assert_almost_eq(s.shield, 0.04 + 0.30, 0.001, "Viking Round Shield plus the Soldier's +30%")
	assert_almost_eq(s.weapon_cd, 1.05, 0.001, "Dagger (-8) + Orc Warrior's Armor (-11): -47.5% (balance.md §1)")
	var a := w.combat.members[ASSASSIN]
	assert_true(a.twin, "two daggers")
	assert_eq(a.off_die, 1)
	var ma := w.combat.members[MARTIAL_ARTIST]
	assert_eq(ma.die, Rules.unarmed_die(1), "her unarmed die with Cotton Wraps")
	assert_almost_eq(ma.weapon_cd, 2.0 * (1.0 - 0.025 * 12), 0.001)
	var occ := w.combat.members[OCCULTIST]
	assert_eq(occ.armor, 0.0)
	assert_almost_eq(occ.weapon_cd, 1.6, 0.001, "Dagger only")
	assert_eq(w.inventory.at(Inventory.pack_at(DOCTOR, 1)).id, "small_mana_potion")


## Q-94: the balance simulation's floor-1 heroes act exactly like the live game's with the same starting
## gear: die, armor and the action cooldown from weapon plus armor points.
func test_simulation_starting_gear_matches_the_live_game() -> void:
	var w := _world()
	var sim := CampaignSim.new(balance, 1, "careful")
	for m: CombatSim.Hero in w.combat.members:
		var h := sim.make_hero(m.cls, 1)
		assert_eq(h.die, m.die, "%s die" % m.cls)
		assert_almost_eq(h.armor, m.armor, 0.001, "%s armor" % m.cls)
		assert_almost_eq(h.weapon_cd, m.weapon_cd, 0.001, "%s action cooldown" % m.cls)
		assert_eq(h.twin, m.twin, "%s two blades" % m.cls)
		assert_almost_eq(h.flat, m.flat, 0.001, "%s flat bonus" % m.cls)


## Q-95: from floor 2 the simulation's party has floor 1's found gear; later armor brings its own points.
func test_simulation_gear_after_floor_1() -> void:
	var sim := CampaignSim.new(balance, 1, "careful")
	var s2 := sim.make_hero("Soldier", 2)
	assert_eq(s2.die, 9, "the best floor-1 weapon")
	assert_almost_eq(s2.armor, 0.42, 0.001, "Templar's Armor")
	assert_almost_eq(s2.weapon_cd, 2.0 * (1.0 - 0.025 * 3), 0.001, "weapon 0 + Templar's Armor -3")
	var occ := sim.make_hero("Occultist", 20)
	assert_almost_eq(occ.weapon_cd, 1.6, 0.001, "the Occultist keeps her Dagger (-8)")
	var s20 := sim.make_hero("Soldier", 20)
	var row := balance.row(20)
	var pts := float(row["weapon_cd_pts"]) + float(row["armor_cd_pts_by_class"]["Soldier"])
	assert_gt(float(row["armor_cd_pts_by_class"]["Soldier"]), 0.0, "heavy armor slows the Soldier")
	assert_almost_eq(s20.weapon_cd, 2.0 * (1.0 + 0.025 * pts), 0.001)


func test_equipment_changes_update_the_stats() -> void:
	var w := _world()
	assert_eq(w.move_item(Inventory.worn_at(SOLDIER, "off_hand"), Inventory.pack_at(SOLDIER, 10)), "")
	assert_eq(w.combat.members[SOLDIER].shield, 0.0)
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "special"), "Needs a shield")
	w.inventory.add(SOLDIER, "viking_short_sword", 1, 2)
	var slot := 2   # the first empty slot, after the potion and the bread
	assert_eq(w.move_item(Inventory.pack_at(SOLDIER, slot), Inventory.worn_at(SOLDIER, "main_hand")), "")
	var s := w.combat.members[SOLDIER]
	assert_eq(s.die, 9)
	assert_eq(s.rarity, 2.0, "Rare: +2 per hit")
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, slot)).id, "dagger", "swapped into the pack")


func test_rings_of_one_type_dont_stack() -> void:   # INV-09
	var w := _world()
	var s := w.combat.members[SOLDIER]
	var base := s.max_hp
	w.inventory.equip_new(SOLDIER, "hp_ring_1", "ring_1")
	w.inventory.equip_new(SOLDIER, "hp_ring_2", "ring_2")
	w.refresh_gear()
	assert_almost_eq(s.max_hp, base * 1.2, 0.001, "only the stronger HP ring")
	var doc := w.combat.members[DOCTOR]
	var pool := doc.pool_max
	w.inventory.equip_new(DOCTOR, "magic_ring_1", "ring_1")
	w.inventory.equip_new(DOCTOR, "hp_ring_1", "ring_2")
	w.refresh_gear()
	assert_almost_eq(doc.pool_max, pool * 1.1, 0.001, "different types both count")


func test_encumbered_party_steps_slowly_and_cant_flee() -> void:   # MOV-11
	var w := _world()
	assert_eq(w.party.step_s, float(balance.c("STEP_CD_S")))
	for i in 10:
		w.inventory.add(SOLDIER, "epic_plate")
	w.refresh_gear()
	assert_eq(w.party.step_s, 0.5)
	w.combat.active = true
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "flee"), "Over-encumbered")


# ---- Use Item (CMB-05) ------------------------------------------------------------

func test_smart_pick_heals_the_lower_share() -> void:
	var w := _world()
	var acts := w.combat.get_actions()
	var doc := w.combat.members[DOCTOR]
	doc.hp = doc.max_hp * 0.5
	assert_eq(w.inventory.at(Inventory.pack_at(DOCTOR, acts.item_slot(DOCTOR))).id, "small_healing_potion")
	doc.hp = doc.max_hp
	doc.res = doc.pool_max * 0.5
	assert_eq(w.inventory.at(Inventory.pack_at(DOCTOR, acts.item_slot(DOCTOR))).id, "small_mana_potion")
	doc.res = doc.pool_max
	assert_eq(acts.item_slot(DOCTOR), -1)
	assert_eq(acts.blocked_reason(DOCTOR, "use_item"), "HP and Faith are full")


func test_stamina_users_skip_mana_potions() -> void:   # Q-48
	var w := _world()
	var s := w.combat.members[SOLDIER]
	w.inventory.add(SOLDIER, "small_mana_potion")
	s.stamina = 0.0
	assert_eq(w.combat.get_actions().item_slot(SOLDIER), -1)
	w.combat.get_actions().item_choice[SOLDIER] = 2
	assert_eq(w.combat.get_actions().blocked_reason(SOLDIER, "use_item"), "The Soldier uses Stamina")


func test_potion_heals_and_is_used_up() -> void:
	var w := _world()
	var s := w.combat.members[SOLDIER]
	s.hp = s.max_hp * 0.5
	var before := s.hp
	assert_true(w.act(SOLDIER, "use_item"))
	assert_almost_eq(s.hp, before + 0.10 * s.max_hp, 0.001, "Small Healing Potion: 10%")
	assert_null(w.inventory.at(Inventory.pack_at(SOLDIER, 0)), "the only one is gone")
	assert_almost_eq(s.cd, s.weapon_cd, 0.001, "starts the action cooldown")


func test_food_heals_over_ten_seconds() -> void:   # SRV-05
	var w := _world()
	var s := w.combat.members[SOLDIER]
	w.inventory.take_one(Inventory.pack_at(SOLDIER, 0))   # no potion: bread is next
	s.hp = s.max_hp * 0.5
	var before := s.hp
	assert_true(w.act(SOLDIER, "use_item"))
	assert_eq(s.hp, before, "not at once")
	_run(w, 5.0)
	assert_almost_eq(s.hp, before + 0.05 * s.max_hp, 0.02 * s.max_hp)
	_run(w, 6.0)
	assert_almost_eq(s.hp, before + 0.10 * s.max_hp, 0.001)
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count, 1)


func test_second_food_adds_to_the_first() -> void:   # review fix
	var w := _world()
	var s := w.combat.members[SOLDIER]
	w.inventory.take_one(Inventory.pack_at(SOLDIER, 0))
	s.hp = s.max_hp * 0.5
	var before := s.hp
	assert_true(w.act(SOLDIER, "use_item"))
	_run(w, 2.0)
	assert_true(w.act(SOLDIER, "use_item"), "the second bread")
	_run(w, 12.0)
	assert_almost_eq(s.hp, before + 0.20 * s.max_hp, 0.001, "both breads heal in full")


func test_using_an_item_rechecks_encumbrance() -> void:   # review fix, MOV-11
	var w := _world()
	var s := w.combat.members[SOLDIER]
	for i in 7:
		w.inventory.add(SOLDIER, "epic_plate")   # 217 + the potion and 2 bread = 220
	w.inventory.add(SOLDIER, "templars_armor")   # +18 = 238
	w.inventory.add(SOLDIER, "small_healing_potion", 2)   # 240.0... plus one more
	w.inventory.add(SOLDIER, "bread")   # 241
	w.refresh_gear()
	assert_eq(w.party.step_s, 0.5)
	s.hp = s.max_hp * 0.5
	assert_true(w.act(SOLDIER, "use_item"))   # a potion: 240
	assert_eq(w.party.step_s, float(balance.c("STEP_CD_S")), "back under the limit")


func test_dragged_away_tapped_item_is_forgotten() -> void:   # review fix
	var w := _world()
	var s := w.combat.members[SOLDIER]
	s.hp = s.max_hp * 0.5
	s.cd = 5.0
	w.set_paused(true)
	assert_true(w.use_item_at(SOLDIER, 0))
	assert_eq(w.give_item(Inventory.pack_at(SOLDIER, 0), DOCTOR), "")
	assert_false(w.combat.get_actions().item_choice.has(SOLDIER))
	assert_false(w.combat.queued.has(SOLDIER), "the queued use is dropped")
	assert_eq(w.combat.get_actions().label(SOLDIER, "use_item"), "Use Item: Bread", "the smart pick again")


func test_tap_use_waits_while_paused() -> void:   # TIM-02
	var w := _world()
	var s := w.combat.members[SOLDIER]
	s.hp = s.max_hp * 0.5
	w.set_paused(true)
	assert_true(w.use_item_at(SOLDIER, 1), "bread, chosen by tap")
	var before := s.hp
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count, 2, "nothing yet")
	w.update(1.0)
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count, 2, "still paused")
	w.set_paused(false)
	_run(w, 0.2)
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 1)).count, 1, "eaten on resume")
	assert_true(s.regen_left > 0.0)
	assert_eq(w.inventory.at(Inventory.pack_at(SOLDIER, 0)).count, 1, "the potion wasn't picked")
	assert_true(s.hp >= before)


func test_use_item_label_names_the_pick() -> void:
	var w := _world()
	var s := w.combat.members[SOLDIER]
	s.hp = s.max_hp * 0.5
	assert_eq(w.combat.get_actions().label(SOLDIER, "use_item"), "Use Item: Small Healing Potion")


# ---- shared formulas --------------------------------------------------------------

func test_gear_cooldown_matches_balance_examples() -> void:   # balance.md §1
	var clamp := [-0.5, 0.5]
	assert_almost_eq(Rules.gear_cooldown(2.0, -19, 0.025, clamp), 1.05, 0.001)
	assert_almost_eq(Rules.gear_cooldown(2.0, -3, 0.025, clamp), 1.85, 0.001)
	assert_almost_eq(Rules.gear_cooldown(2.0, 10, 0.025, clamp), 2.5, 0.001)
	assert_almost_eq(Rules.gear_cooldown(2.0, -40, 0.025, clamp), 1.0, 0.001, "clamped at -50%")

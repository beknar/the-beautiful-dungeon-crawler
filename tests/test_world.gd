extends GutTest
## Exploration core: floor generation, movement, the game clock and the auto-map (Prototype:
## MOV-01..06, MOV-08, TIM-01..05, DGN-02..04).

const M := PartyMover.Move
const T := FloorMap.Tile

var dungeon: DungeonData
var balance: BalanceData


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _world(rows: Array) -> WorldSim:
	return WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance)


## Runs the world for `seconds` of real time in 1/60 s frames.
func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		w.update(1.0 / 60.0)


# --- Floor generation -------------------------------------------------------------------------

func test_floor_sizes() -> void:   # DGN-02
	assert_eq(FloorGenerator.generate(1, 1, dungeon).width, 60)
	assert_eq(FloorGenerator.generate(4, 1, dungeon).height, 60)
	for f in [5, 10, 15, 20, 25, 30]:
		var boss := FloorGenerator.generate(f, 1, dungeon)
		assert_eq(boss.width, 100, "boss floor %d" % f)
		assert_eq(boss.height, 100, "boss floor %d" % f)
	assert_eq(FloorGenerator.generate(29, 1, dungeon).width, 60)


func test_same_seed_same_floor() -> void:   # DGN-03, NFR-DET-01
	var a := FloorGenerator.generate(3, 12345, dungeon)
	var b := FloorGenerator.generate(3, 12345, dungeon)
	var c := FloorGenerator.generate(3, 12346, dungeon)
	assert_eq(a.tiles, b.tiles)
	assert_eq(a.start, b.start)
	assert_eq(a.start_facing, b.start_facing)
	assert_eq(a.stairs_down, b.stairs_down)
	assert_eq(a.rooms, b.rooms)
	assert_ne(a.tiles, c.tiles)


func test_floor_seed_differs_by_floor_and_campaign() -> void:   # DGN-03
	assert_eq(FloorGenerator.floor_seed(7, 3), FloorGenerator.floor_seed(7, 3))
	assert_ne(FloorGenerator.floor_seed(7, 3), FloorGenerator.floor_seed(7, 4))
	assert_ne(FloorGenerator.floor_seed(7, 3), FloorGenerator.floor_seed(8, 3))
	assert_ne(FloorGenerator.floor_seed(7, 3), FloorGenerator.floor_seed(7 + (1 << 32), 3), "high bits count")
	assert_gte(FloorGenerator.floor_seed(-5, 30), 0)


func test_floor_seed_is_pinned() -> void:   # DGN-03: saved floors must regenerate identically
	# Reference values computed independently (Python, plain 32-bit lowbias32). If these change,
	# every saved game regenerates different floors.
	assert_eq(FloorGenerator._mix32(0), 0)
	assert_eq(FloorGenerator._mix32(1), 0x688990c0)
	assert_eq(FloorGenerator.floor_seed(0, 1), 2594245379498758230)
	assert_eq(FloorGenerator.floor_seed(42, 7), 6484384380367856511)
	assert_eq(FloorGenerator.floor_seed(-5, 30), 1292983379782272647)
	assert_eq(FloorGenerator._mul32(0xFFFFFFFF, 0xFFFFFFFF), 1, "(2^32-1)^2 mod 2^32")
	assert_eq(FloorGenerator._mul32(0x12345678, 0x9abcdef0), (0x12345678 * 0x9abcdef0) & 0xFFFFFFFF)


func test_generated_floors_can_be_finished() -> void:   # DGN-04
	for floor_num in [1, 2, 5]:
		for s in 12:
			var m := FloorGenerator.generate(floor_num, FloorGenerator.floor_seed(s, floor_num), dungeon)
			var tag := "floor %d seed %d" % [floor_num, s]
			assert_false(m.blocks_move(m.start), tag + ": start is walkable")
			assert_eq(m.get_tile(m.stairs_down), T.STAIRS_DOWN, tag + ": stairs placed")
			assert_ne(m.stairs_down, m.start, tag + ": stairs away from the start")
			var reach := m.reachable_from(m.start)
			var open := 0
			for i in m.tiles.size():
				if m.tiles[i] != T.WALL and m.tiles[i] != T.SHRINE:   # a shrine stands in the way (DGN-09)
					open += 1
			assert_eq(reach.size(), open, tag + ": every open tile is reachable")
			assert_gte(m.rooms.size(), 10, tag + ": enough rooms")


func test_outer_ring_is_wall() -> void:
	var m := FloorGenerator.generate(1, 99, dungeon)
	for i in m.width:
		assert_eq(m.get_tile(Vector2i(i, 0)), T.WALL)
		assert_eq(m.get_tile(Vector2i(i, m.height - 1)), T.WALL)
		assert_eq(m.get_tile(Vector2i(0, i)), T.WALL)
		assert_eq(m.get_tile(Vector2i(m.width - 1, i)), T.WALL)


func test_doors_sit_in_doorways() -> void:   # GDD §10.3
	var doors := 0
	for s in 5:
		var m := FloorGenerator.generate(2, s, dungeon)
		for y in m.height:
			for x in m.width:
				var p := Vector2i(x, y)
				if m.get_tile(p) != T.DOOR_CLOSED:
					continue
				doors += 1
				var tn := m.get_tile(p + Vector2i(0, -1))
				var ts := m.get_tile(p + Vector2i(0, 1))
				var te := m.get_tile(p + Vector2i(1, 0))
				var tw := m.get_tile(p + Vector2i(-1, 0))
				var ns_walls := tn == T.WALL and ts == T.WALL and te != T.WALL and tw != T.WALL
				var ew_walls := te == T.WALL and tw == T.WALL and tn != T.WALL and ts != T.WALL
				assert_true(ns_walls or ew_walls, "door at %s has walls on two opposite sides" % p)
				for t in [tn, ts, te, tw]:
					assert_ne(t, T.DOOR_CLOSED, "no door right next to the door at %s" % p)
	assert_gt(doors, 0, "the generator places doors")


func test_start_faces_an_open_tile() -> void:
	for s in 10:
		var m := FloorGenerator.generate(1, s, dungeon)
		assert_false(m.blocks_move(m.start + FloorMap.DIRS[m.start_facing]))


# --- Movement ---------------------------------------------------------------------------------

const ROOM := [
	"#######",
	"#.....#",
	"#.....#",
	"#..@..#",
	"#.....#",
	"###+###",
	"#.....#",
	"#######",
]


func test_step_forward_and_back() -> void:   # MOV-01
	var w := _world(ROOM)
	assert_true(w.move(M.FORWARD))
	assert_eq(w.party.pos, Vector2i(3, 2))
	_run(w, 0.3)
	assert_true(w.move(M.BACK))
	assert_eq(w.party.pos, Vector2i(3, 3))
	assert_eq(w.party.facing, 0, "stepping back keeps facing")


func test_turns_are_90_degrees() -> void:   # MOV-02
	var w := _world(ROOM)
	w.move(M.TURN_RIGHT)
	assert_eq(w.party.facing, 1)
	_run(w, 0.3)
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.TURN_RIGHT)
	assert_eq(w.party.facing, 0, "four right turns come back to north")
	_run(w, 0.3)
	w.move(M.TURN_LEFT)
	assert_eq(w.party.facing, 3)
	assert_eq(w.party.pos, Vector2i(3, 3), "turning doesn't move")


func test_strafe_keeps_facing() -> void:   # MOV-03
	var w := _world(ROOM)
	w.move(M.STRAFE_LEFT)
	assert_eq(w.party.pos, Vector2i(2, 3))
	_run(w, 0.3)
	w.move(M.STRAFE_RIGHT)
	_run(w, 0.3)
	w.move(M.STRAFE_RIGHT)
	assert_eq(w.party.pos, Vector2i(4, 3))
	assert_eq(w.party.facing, 0)


func test_step_takes_step_time() -> void:   # MOV-04, TIM-04
	var w := _world(ROOM)
	w.move(M.FORWARD)
	_run(w, 0.2)
	assert_gt(w.party.busy, 0.0, "still stepping after 0.2 s")
	assert_lt(w.party.progress(), 1.0)
	_run(w, 0.06)
	assert_eq(w.party.busy, 0.0, "done after 0.25 s")
	assert_eq(w.party.progress(), 1.0)


func test_input_during_a_step_is_buffered() -> void:   # MOV-04
	var w := _world(ROOM)
	w.move(M.FORWARD)
	assert_true(w.move(M.TURN_RIGHT), "taken while stepping")
	assert_eq(w.party.facing, 0, "not applied mid-tile")
	_run(w, 0.26)
	assert_eq(w.party.facing, 1, "applied when the step ends")
	assert_eq(w.party.pos, Vector2i(3, 2))


func test_latest_buffered_command_wins() -> void:   # MOV-04
	var w := _world(ROOM)
	w.move(M.FORWARD)
	w.move(M.TURN_RIGHT)
	w.move(M.TURN_LEFT)
	_run(w, 0.3)
	assert_eq(w.party.facing, 3, "the turn left replaced the turn right")


func test_buffered_move_into_a_wall_is_reported() -> void:   # MOV-04, MOV-05
	var w := _world(ROOM)
	w.move(M.FORWARD)    # (3, 2)
	_run(w, 0.3)
	w.move(M.FORWARD)    # (3, 1)
	w.move(M.FORWARD)    # buffered; wall ahead when it runs
	_run(w, 0.3)
	assert_eq(w.party.pos, Vector2i(3, 1))
	assert_eq(w.recent_messages(1), ["A wall blocks the way."])


func test_view_state_during_a_step() -> void:   # what the view animates from
	var w := _world(ROOM)
	w.move(M.FORWARD)
	assert_eq(w.party.from_pos, Vector2i(3, 3))
	assert_eq(w.party.pos, Vector2i(3, 2))
	_run(w, 0.3)
	assert_eq(w.party.from_pos, Vector2i(3, 2), "settles when the step ends")
	w.move(M.TURN_LEFT)
	assert_eq(w.party.from_facing, 0)
	assert_eq(w.party.facing, 3)
	w.update(0.07)   # one tick (0.05 s) plus 0.02 s into the next
	assert_almost_eq(w.move_progress(), 0.07 / 0.25, 0.01, "progress includes time since the last tick")


func test_buffered_move_survives_a_pause() -> void:   # MOV-04, TIM-03
	var w := _world(ROOM)
	w.move(M.FORWARD)
	w.move(M.TURN_RIGHT)
	w.set_paused(true)
	_run(w, 1.0)
	w.set_paused(false)
	_run(w, 0.3)
	assert_eq(w.party.facing, 1)


func test_no_interacting_mid_step() -> void:
	var w := _world(ROOM)
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.TURN_RIGHT)   # face south
	_run(w, 0.3)
	w.move(M.FORWARD)      # stepping to (3, 4), the door is ahead once it arrives
	assert_false(w.interact(), "refused while the step plays")
	assert_eq(w.map.get_tile(Vector2i(3, 5)), T.DOOR_CLOSED)
	_run(w, 0.3)
	assert_true(w.interact())


func test_walls_and_closed_doors_block() -> void:   # MOV-05
	var w := _world(ROOM)
	w.move(M.FORWARD)
	_run(w, 0.3)
	w.move(M.FORWARD)
	_run(w, 0.3)
	assert_eq(w.party.pos, Vector2i(3, 1))
	assert_false(w.move(M.FORWARD), "wall ahead")
	assert_eq(w.party.pos, Vector2i(3, 1))
	assert_eq(w.recent_messages(1), ["A wall blocks the way."], "the bump is reported")


func test_doors_open_and_close() -> void:   # MOV-05, GDD §5
	var w := _world(ROOM)
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.TURN_RIGHT)   # face south
	_run(w, 0.3)
	w.move(M.FORWARD)      # (3, 4), door ahead
	_run(w, 0.3)
	assert_false(w.move(M.FORWARD), "closed door blocks")
	assert_eq(w.recent_messages(1), ["The door is closed."])
	assert_true(w.interact())
	assert_eq(w.map.get_tile(Vector2i(3, 5)), T.DOOR_OPEN)
	assert_true(w.move(M.FORWARD))
	assert_eq(w.party.pos, Vector2i(3, 5))
	_run(w, 0.3)
	w.move(M.FORWARD)
	_run(w, 0.3)
	w.move(M.TURN_LEFT)
	_run(w, 0.3)
	w.move(M.TURN_LEFT)    # face north, open door ahead
	_run(w, 0.3)
	assert_true(w.interact(), "close it again")
	assert_eq(w.map.get_tile(Vector2i(3, 5)), T.DOOR_CLOSED)


# --- Clock and pause --------------------------------------------------------------------------

func test_clock_counts_fixed_ticks() -> void:   # TIM-01, TIM-05
	var c := GameClock.new(0.05, 2.0)
	var n := 0
	for i in 60:
		n += c.advance(1.0 / 60.0)
	assert_eq(n, 20, "1 s of real time is 20 ticks of 0.05 s")
	assert_almost_eq(c.time(), 1.0, 1e-9)
	assert_almost_eq(c.turns(), 0.5, 1e-9, "a turn is TURN_S = 2 s")


func test_pause_freezes_time_and_moves() -> void:   # TIM-01, TIM-03
	var w := _world(ROOM)
	w.move(M.FORWARD)
	w.set_paused(true)
	var busy := w.party.busy
	var t := w.clock.time()
	_run(w, 2.0)
	assert_eq(w.party.busy, busy, "the step doesn't advance while paused")
	assert_eq(w.clock.time(), t, "no game time passes")
	assert_false(w.move(M.TURN_LEFT), "no moving while paused")
	assert_eq(w.recent_messages(1), ["Paused."])
	w.set_paused(false)
	_run(w, 0.3)
	assert_eq(w.party.busy, 0.0, "resumes after unpausing")


func test_long_frame_is_capped() -> void:
	var c := GameClock.new(0.05, 2.0, 10)
	assert_eq(c.advance(5.0), 10)
	assert_eq(c.advance(0.0), 0, "the dropped time doesn't come back")


# --- Auto-map ---------------------------------------------------------------------------------

func test_automap_reveals_within_light_radius() -> void:   # MOV-06, MOV-08
	var rows := ["###############", "#.............#", "#@............#", "#.............#", "###############"]
	var w := _world(rows)
	assert_true(w.automap.is_seen(Vector2i(6, 2)), "5 tiles away is seen")
	assert_false(w.automap.is_seen(Vector2i(7, 2)), "6 tiles away isn't")
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.FORWARD)
	assert_true(w.automap.is_seen(Vector2i(7, 2)), "walking reveals more")


func test_walls_and_closed_doors_block_sight() -> void:   # MOV-06
	var rows := ["#########", "#@..+...#", "#########"]
	var w := _world(rows)
	assert_true(w.automap.is_seen(Vector2i(4, 1)), "the door itself is seen")
	assert_false(w.automap.is_seen(Vector2i(5, 1)), "nothing behind a closed door")
	w.move(M.TURN_RIGHT)
	_run(w, 0.3)
	w.move(M.FORWARD)
	_run(w, 0.3)
	w.move(M.FORWARD)
	_run(w, 0.3)
	w.interact()
	assert_true(w.automap.is_seen(Vector2i(5, 1)), "opening the door reveals the far side")


func test_corridor_walls_and_side_doors_are_mapped() -> void:   # MOV-08
	var rows := ["####+######", "#@........#", "###########"]
	var w := _world(rows)
	for x in range(1, 7):   # (6, 1) is 5 tiles away
		assert_true(w.automap.is_seen(Vector2i(x, 1)), "floor (%d, 1)" % x)
		assert_true(w.automap.is_seen(Vector2i(x, 0)), "wall above (%d, 0)" % x)
		assert_true(w.automap.is_seen(Vector2i(x, 2)), "wall below (%d, 2)" % x)
	assert_true(w.automap.is_seen(Vector2i(4, 0)), "the side door is mapped")
	assert_false(w.automap.is_seen(Vector2i(7, 1)), "beyond the light radius")


func test_room_walls_at_shallow_angles_are_mapped() -> void:   # MOV-08
	var rows := ["#########", "#.......#", "#@......#", "#########"]
	var w := _world(rows)
	assert_true(w.automap.is_seen(Vector2i(5, 0)))
	assert_true(w.automap.is_seen(Vector2i(6, 0)))


func test_line_of_sight_is_symmetric() -> void:
	var m := FloorGenerator.generate(1, 0, dungeon)
	var bad := 0
	for i in 400:
		var a := Vector2i(1 + (i * 7) % 58, 1 + (i * 13) % 58)
		for d in [Vector2i(3, 1), Vector2i(-2, 4), Vector2i(5, -2), Vector2i(1, -3)]:
			var b: Vector2i = a + d
			if AutoMap.line_of_sight(m, a, b) != AutoMap.line_of_sight(m, b, a):
				bad += 1
	assert_eq(bad, 0)


func test_no_sight_through_wall_corners() -> void:
	var rows := ["#####", "#@#.#", "##..#", "#####"]
	var m := FloorMap.from_rows(rows)
	assert_false(AutoMap.line_of_sight(m, Vector2i(1, 1), Vector2i(2, 2)), "diagonal squeeze between walls")


func test_generated_floor_world_starts_with_a_seen_area() -> void:
	var w := WorldSim.create(1, 42, dungeon, balance)
	assert_true(w.automap.is_seen(w.party.pos))
	assert_gt(w.automap.seen_count(), 9)
	assert_eq(w.party.facing, w.map.start_facing)

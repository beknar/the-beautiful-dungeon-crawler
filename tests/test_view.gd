extends GutTest
## The first-person view follows the sim (CMB-01, MOV-06, UI-02). Rendering itself is checked with
## godot-ai screenshots; these tests cover the mapping from sim state to the scene.

const M := PartyMover.Move

var dungeon: DungeonData
var balance: BalanceData

const ROWS := [
	"###########",
	"#.........#",
	"#....@....#",
	"#.........#",
	"#####+#####",
	"#.........#",
	"###########",
]   # party at (5, 2) facing north; door at (5, 4)


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func _setup(rows: Array = ROWS) -> DungeonView:
	var w := WorldSim.on_map(FloorMap.from_rows(rows), dungeon, balance)
	var v := DungeonView.new()
	add_child_autofree(v)
	v.setup(w)
	return v


func test_builds_floor_geometry() -> void:
	var v := _setup()
	for node_name in ["Walls", "Floor", "Ceiling"]:
		assert_not_null(v.get_node_or_null(node_name), node_name)
	var floor_mesh: Mesh = (v.get_node("Floor") as MeshInstance3D).mesh
	var open_tiles := 0
	for t in v.world.map.tiles:
		if t != FloorMap.Tile.WALL:
			open_tiles += 1
	assert_eq(floor_mesh.surface_get_array_len(0), open_tiles * 6, "one floor quad per open tile")


func test_camera_stands_on_the_party_tile() -> void:
	var v := _setup()
	var c := DungeonView.tile_center(Vector2i(5, 2))
	assert_almost_eq(v.camera.position.x, c.x, 1e-4)
	assert_almost_eq(v.camera.position.z, c.z, 1e-4)
	assert_almost_eq(v.camera.rotation.y, 0.0, 1e-4, "north looks down -Z")


func test_camera_follows_a_step_and_a_turn() -> void:
	var v := _setup()
	var w := v.world
	w.move(M.TURN_RIGHT)
	for i in 6:
		w.update(0.05)
	v.sync()
	assert_almost_eq(v.camera.rotation.y, -PI / 2.0, 1e-4, "east")
	w.move(M.FORWARD)
	w.update(0.05)
	w.update(0.05)   # 40% of the way through the 0.25 s step
	v.sync()
	var a := DungeonView.tile_center(Vector2i(5, 2)).x
	var b := DungeonView.tile_center(Vector2i(6, 2)).x
	assert_between(v.camera.position.x, a + 0.1, b - 0.1, "between the two tiles mid-step")
	for i in 6:
		w.update(0.05)
	v.sync()
	assert_almost_eq(v.camera.position.x, b, 1e-4)


func test_doors_show_only_when_closed() -> void:
	var v := _setup()
	var door: MeshInstance3D = v.get_node("Door_5_4")
	assert_true(door.visible)
	var w := v.world
	w.move(M.TURN_RIGHT)
	for i in 6:
		w.update(0.05)
	w.move(M.TURN_RIGHT)   # face south
	for i in 6:
		w.update(0.05)
	w.move(M.FORWARD)      # (5, 3), door ahead
	for i in 6:
		w.update(0.05)
	assert_true(w.interact())
	v.sync()
	assert_false(door.visible, "an open door is out of the way")


func test_loot_box_shows_until_picked_up() -> void:   # ITM-05, Q-99
	var v := _setup()
	var w := v.world
	w.add_loot(Vector2i(5, 1), [{"id": "dagger", "rarity": 2}])
	v.sync()
	var box: MeshInstance3D = v.get_node("Loot_5_1")
	assert_true(box.visible)
	assert_eq((box.material_override as ShaderMaterial).get_shader_parameter("base_color"), HudTheme.RARITY[2], "the rarest item's colour")
	w.move(M.FORWARD)   # onto (5, 1): picked up
	v.sync()
	assert_false(box.visible, "an empty pile isn't drawn")


func test_monsters_show_only_in_the_light() -> void:   # MOV-06
	var v := _setup(["###############", "#@............#", "###############"])
	var w := v.world
	w.combat.light_radius = 0   # keep them still
	var near := w.add_monster("gut_crawler", Vector2i(4, 1))
	var far := w.add_monster("gut_crawler", Vector2i(10, 1))
	v.sync()
	assert_true(v._monsters[near].visible)
	assert_false(v._monsters[far].visible, "9 tiles away is beyond the light radius")


func test_view_fits_the_main_screen() -> void:   # UI-02
	var screen := MainScreen.new()
	screen.campaign_seed = 4
	screen.test_party = true
	add_child_autofree(screen)
	var box: SubViewportContainer = screen.get_node("View")
	assert_eq(Rect2(box.position, box.size), Rect2(16, 16, 1052, 642))
	assert_eq(screen.view_port.size, Vector2i(1052, 642))
	assert_has(screen.world.messages, "Campaign seed 4.", "the seed is logged so the run can be replayed")


func test_turning_west_to_north_takes_the_short_way() -> void:
	var v := _setup()
	var w := v.world
	w.move(M.TURN_LEFT)   # north -> west
	for i in 6:
		w.update(0.05)
	w.move(M.TURN_RIGHT)  # west -> north
	w.update(0.05)
	w.update(0.05)
	v.sync()
	assert_between(v.camera.rotation.y, PI / 2.0 * 0.4, PI / 2.0 * 0.9, "between west (+90°) and north (0°)")


func test_strafing_slides_sideways() -> void:
	var v := _setup()
	var w := v.world
	w.move(M.STRAFE_LEFT)
	w.update(0.05)
	w.update(0.05)
	v.sync()
	var a := DungeonView.tile_center(Vector2i(5, 2)).x
	var b := DungeonView.tile_center(Vector2i(4, 2)).x
	assert_between(v.camera.position.x, b + 0.1, a - 0.1)
	assert_almost_eq(v.camera.rotation.y, 0.0, 1e-4, "still facing north")


func test_a_move_started_between_ticks_starts_its_animation_at_zero() -> void:   # MOV-04
	var v := _setup()
	var w := v.world
	w.update(0.04)   # 0.04 s into the next tick
	w.move(M.FORWARD)
	assert_almost_eq(w.move_progress(), 0.0, 1e-6)
	w.update(0.02)   # a tick runs; 0.02 s since the key
	assert_almost_eq(w.move_progress(), 0.02 / 0.25, 1e-4)
	w.set_paused(true)
	assert_almost_eq(w.move_progress(), 0.02 / 0.25, 1e-4, "a pause holds the pose instead of jumping back")


func test_dead_monsters_are_hidden() -> void:
	var v := _setup(["###############", "#@............#", "###############"])
	var w := v.world
	w.combat.light_radius = 0
	var m := w.add_monster("gut_crawler", Vector2i(4, 1))
	v.sync()
	assert_true(v._monsters[m].visible)
	m.stats.hp = 0.0
	v.sync()
	assert_false(v._monsters[m].visible)


func test_light_radius_changes_reach_the_walls() -> void:   # MOV-07 groundwork
	var v := _setup()
	var mat: ShaderMaterial = (v.get_node("Walls") as MeshInstance3D).material_override
	v.world.set_light_radius(7)
	v.sync()
	assert_almost_eq(float(mat.get_shader_parameter("light_radius")), 7.5 * DungeonView.TILE, 1e-4)


func test_the_tenth_tile_is_still_drawn() -> void:   # Q-04
	var v := _setup()
	var depth := float(v.world.dungeon.c("DRAW_DEPTH")) * DungeonView.TILE
	assert_gt(v._draw_depth(), depth + DungeonView.TILE * 0.5, "the fade ends past the 10th tile")
	assert_gt(v.camera.far, v._draw_depth())


func test_door_tiles_get_their_side_walls() -> void:
	var v := _setup()
	var walls: Mesh = (v.get_node("Walls") as MeshInstance3D).mesh
	var arrays := walls.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var door_x0 := 5 * DungeonView.TILE
	var door_x1 := door_x0 + DungeonView.TILE
	var z_mid := 4.5 * DungeonView.TILE
	var west := false
	var east := false
	for i in verts.size():
		var p := verts[i]
		if absf(p.z - z_mid) > DungeonView.TILE / 2.0 + 0.001:
			continue
		west = west or (is_equal_approx(p.x, door_x0) and normals[i].dot(Vector3.RIGHT) > 0.9)
		east = east or (is_equal_approx(p.x, door_x1) and normals[i].dot(Vector3.LEFT) > 0.9)
	assert_true(west and east, "the doorway at (5, 4) has wall faces on both sides")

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
	w.update(0.05)   # halfway through the 0.25 s step plus a bit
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
	assert_eq(MainScreen.VIEW_RECT.size, Vector2(1052, 642))
	assert_eq(MainScreen.VIEW_RECT.position, Vector2(16, 16))

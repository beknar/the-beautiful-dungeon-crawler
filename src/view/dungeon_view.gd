class_name DungeonView
extends Node3D
## The first-person view of a WorldSim (CMB-01, MOV-06, UI-02). It only reads sim state: walls, floor
## and ceiling are built once from the FloorMap; doors, loot piles, monsters and the camera follow the
## sim every frame. Placeholder geometry and colors until real art arrives (assets/MANIFEST.md).
##
## Lighting (Q-04): bright within the party's light radius (dimming a little toward its edge), then
## fading to dark so the 10th tile is still faintly visible. Monsters are drawn only within the light
## radius and in line of sight.

const TILE := 2.0     # world units per 5 ft tile
const HEIGHT := 2.2   # wall height
const EYE := 1.15     # camera height
const SHADER := preload("res://src/view/dungeon.gdshader")

const WALL_COLOR := Color(0.42, 0.38, 0.32)
const FLOOR_COLOR := Color(0.30, 0.28, 0.25)
const CEILING_COLOR := Color(0.18, 0.17, 0.15)
const DOOR_COLOR := Color(0.40, 0.26, 0.14)
const STAIRS_DOWN_COLOR := Color(0.55, 0.45, 0.20)
const STAIRS_UP_COLOR := Color(0.35, 0.45, 0.50)
const SHRINE_COLOR := Color(0.45, 0.70, 0.52)   # a safe room's shrine (DGN-09): a placeholder pillar
const MONSTER_COLOR := Color(0.55, 0.22, 0.18)
const TIER_COLORS := [Color(0.50, 0.45, 0.30), Color(0.55, 0.35, 0.20), Color(0.55, 0.22, 0.18), Color(0.50, 0.12, 0.35), Color(0.30, 0.10, 0.45)]   # tiers 1-5
const LOCKED_COLOR := Color(0.30, 0.30, 0.34)   # TIL-03: a locked door, iron-bound
const BARRED_COLOR := Color(0.50, 0.20, 0.10)   # a barred door
const TRAP_COLOR := Color(0.85, 0.20, 0.15)     # TIL-04: a trap the party has found
const NPC_COLOR := Color(0.75, 0.70, 0.55)      # QST-01: a quest NPC (the Old Man, the radio)
const THING_COLOR := Color(0.45, 0.42, 0.40)    # a quest thing not yet used (a cold pilot flame, the bell)
const LIT_COLOR := Color(0.95, 0.65, 0.20)      # one that's been used (a lit flame)
const SURVIVOR_COLOR := Color(0.72, 0.78, 0.80)

var world: WorldSim
var camera: Camera3D
var _doors: Dictionary[Vector2i, MeshInstance3D] = {}
var _monsters: Dictionary[FloorMonster, MeshInstance3D] = {}
var _loot: Dictionary[Vector2i, MeshInstance3D] = {}
var _loot_applied := -1   # the world's loot_revision the loot boxes last matched
var _materials: Dictionary[String, ShaderMaterial] = {}
var _light_applied := -1   # the light radius the materials were last given
var _secrets := -1         # secret doors still hidden when the geometry was built (TIL-02)
var _map_rev := -1         # the map's revision last checked for found secret doors
var _traps: Dictionary[Vector2i, MeshInstance3D] = {}
var _objects: Dictionary[Vector2i, MeshInstance3D] = {}


func setup(p_world: WorldSim) -> void:
	world = p_world
	for c in get_children():   # a new floor: drop the old nodes now, not at the end of the frame
		remove_child(c)
		c.queue_free()
	_doors.clear()
	_traps.clear()
	_objects.clear()
	_secrets = world.map.count_tiles(FloorMap.Tile.SECRET)
	_monsters.clear()
	_loot.clear()
	_loot_applied = -1
	_materials.clear()
	_light_applied = world.light_radius
	_build_static()
	_build_doors()
	_build_loot()
	_build_objects()
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = _draw_depth() + TILE
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	camera.environment = env
	add_child(camera)
	camera.make_current()
	sync()


func _process(_delta: float) -> void:
	if world != null:
		sync()


## Moves the camera, doors and monsters to match the sim.
func sync() -> void:
	var p := world.party
	var t := world.move_progress()
	camera.position = tile_center(p.from_pos).lerp(tile_center(p.pos), t) + Vector3(0, EYE, 0)
	camera.rotation = Vector3(0, wrapf(lerp_angle(yaw(p.from_facing), yaw(p.facing), t), -PI, PI), 0)
	if world.light_radius != _light_applied:   # a torch or spell changed it (MOV-07)
		_light_applied = world.light_radius
		for m: ShaderMaterial in _materials.values():
			m.set_shader_parameter("light_radius", _light_radius())
	if world.map.revision != _map_rev:   # a tile changed: if a secret door was found, rebuild the walls
		_map_rev = world.map.revision
		if world.map.count_tiles(FloorMap.Tile.SECRET) != _secrets:
			setup(world)
			return
	for pos: Vector2i in _doors:
		_doors[pos].visible = world.map.get_tile(pos) == FloorMap.Tile.DOOR_CLOSED
	if world.loot_revision != _loot_applied:
		_sync_loot()
		_sync_traps()
		_sync_objects()
	_sync_monsters()
	_sync_survivor()


static func tile_center(p: Vector2i) -> Vector3:
	return Vector3((p.x + 0.5) * TILE, 0.0, (p.y + 0.5) * TILE)


## Camera yaw for a facing: north looks down -Z, east down +X.
static func yaw(facing: int) -> float:
	return -facing * PI / 2.0


func _light_radius() -> float:
	return (world.light_radius + 0.5) * TILE


## Where the fade reaches black: a tile and a half past the draw depth, so the last drawn tile
## (10 deep, Q-04) still shows faintly.
func _draw_depth() -> float:
	return (float(world.dungeon.c("DRAW_DEPTH")) + 1.5) * TILE


func _material(key: String, color: Color, bricks: bool) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("line_color", color.darkened(0.45))
	m.set_shader_parameter("light_radius", _light_radius())
	m.set_shader_parameter("draw_depth", _draw_depth())
	m.set_shader_parameter("tile", TILE)
	m.set_shader_parameter("bricks", 1.0 if bricks else 0.0)
	_materials[key] = m
	return m


# --- Static geometry --------------------------------------------------------------------------

func _build_static() -> void:
	var walls := SurfaceTool.new()
	var floors := SurfaceTool.new()
	var ceilings := SurfaceTool.new()
	var down := SurfaceTool.new()
	var up := SurfaceTool.new()
	for st: SurfaceTool in [walls, floors, ceilings, down, up]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var map := world.map
	for y in map.height:
		for x in map.width:
			var p := Vector2i(x, y)
			var tile := map.get_tile(p)
			if FloorMap.tile_solid(tile):   # a hidden secret door is drawn as wall
				continue
			var x0 := x * TILE
			var z0 := y * TILE
			var x1 := x0 + TILE
			var z1 := z0 + TILE
			var floor_st: SurfaceTool = floors
			if tile == FloorMap.Tile.STAIRS_DOWN:
				floor_st = down
			elif tile == FloorMap.Tile.STAIRS_UP:
				floor_st = up
			_quad(floor_st, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
			_quad(ceilings, Vector3(x0, HEIGHT, z1), Vector3(x1, HEIGHT, z1), Vector3(x1, HEIGHT, z0), Vector3(x0, HEIGHT, z0), Vector3.DOWN)
			# A wall face on each side that borders solid rock, facing into this tile.
			if FloorMap.tile_solid(map.get_tile(p + Vector2i(0, -1))):
				_quad(walls, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, HEIGHT, z0), Vector3(x0, HEIGHT, z0), Vector3.BACK)
			if FloorMap.tile_solid(map.get_tile(p + Vector2i(0, 1))):
				_quad(walls, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(x0, HEIGHT, z1), Vector3(x1, HEIGHT, z1), Vector3.FORWARD)
			if FloorMap.tile_solid(map.get_tile(p + Vector2i(-1, 0))):
				_quad(walls, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(x0, HEIGHT, z0), Vector3(x0, HEIGHT, z1), Vector3.RIGHT)
			if FloorMap.tile_solid(map.get_tile(p + Vector2i(1, 0))):
				_quad(walls, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x1, HEIGHT, z1), Vector3(x1, HEIGHT, z0), Vector3.LEFT)
	_add_mesh("Walls", walls, _material("wall", WALL_COLOR, true))
	_add_mesh("Floor", floors, _material("floor", FLOOR_COLOR, false))
	_add_mesh("Ceiling", ceilings, _material("ceiling", CEILING_COLOR, false))
	_add_mesh("StairsDown", down, _material("stairs_down", STAIRS_DOWN_COLOR, false))
	_add_mesh("StairsUp", up, _material("stairs_up", STAIRS_UP_COLOR, false))
	for p in _tiles_of(FloorMap.Tile.SHRINE):
		var pillar := CylinderMesh.new()
		pillar.top_radius = TILE * 0.22
		pillar.bottom_radius = TILE * 0.3
		pillar.height = HEIGHT * 0.55
		var mi := MeshInstance3D.new()
		mi.name = "Shrine_%d_%d" % [p.x, p.y]
		mi.mesh = pillar
		mi.material_override = _material("shrine", SHRINE_COLOR, false)
		mi.position = tile_center(p) + Vector3(0, pillar.height / 2.0, 0)
		add_child(mi)


func _tiles_of(t: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in world.map.height:
		for x in world.map.width:
			if world.map.get_tile(Vector2i(x, y)) == t:
				out.append(Vector2i(x, y))
	return out


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(normal)
		st.add_vertex(v)


func _add_mesh(node_name: String, st: SurfaceTool, mat: Material) -> void:
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)


func _build_doors() -> void:
	var map := world.map
	for y in map.height:
		for x in map.width:
			var p := Vector2i(x, y)
			var tile := map.get_tile(p)
			if tile != FloorMap.Tile.DOOR_CLOSED and tile != FloorMap.Tile.DOOR_OPEN:
				continue
			var box := BoxMesh.new()
			var ew_passage := map.get_tile(p + Vector2i(0, -1)) == FloorMap.Tile.WALL   # walls north and south
			box.size = Vector3(TILE * 0.12, HEIGHT * 0.96, TILE) if ew_passage else Vector3(TILE, HEIGHT * 0.96, TILE * 0.12)
			var mi := MeshInstance3D.new()
			mi.name = "Door_%d_%d" % [x, y]
			mi.mesh = box
			mi.material_override = _material("door", DOOR_COLOR, false)
			mi.position = tile_center(p) + Vector3(0, HEIGHT * 0.48, 0)
			add_child(mi)
			_doors[p] = mi
	_sync_traps()


## Found traps (a red plate on the floor) and the colour of locked and barred doors (TIL-02..04).
func _sync_traps() -> void:
	for p: Vector2i in world.map.traps:
		var tr: Dictionary = world.map.traps[p]
		if not bool(tr["found"]) or not bool(tr["armed"]):
			if _traps.has(p):
				_traps[p].visible = false
			continue
		if not _traps.has(p):
			var plate := BoxMesh.new()
			plate.size = Vector3(TILE * 0.6, 0.04, TILE * 0.6)
			var mi := MeshInstance3D.new()
			mi.name = "Trap_%d_%d" % [p.x, p.y]
			mi.mesh = plate
			mi.material_override = _material("trap", TRAP_COLOR, false)
			mi.position = tile_center(p) + Vector3(0, 0.02, 0)
			add_child(mi)
			_traps[p] = mi
		_traps[p].visible = true
	for p: Vector2i in _doors:
		var lock := String(world.map.door_state.get(p, {}).get("lock", ""))
		match lock:
			"locked":
				_doors[p].material_override = _material("door_locked", LOCKED_COLOR, false)
			"barred":
				_doors[p].material_override = _material("door_barred", BARRED_COLOR, false)
			_:
				_doors[p].material_override = _material("door", DOOR_COLOR, false)


# --- Quest objects ------------------------------------------------------------------------------

## Quest NPCs and things (QST-01): placeholder shapes until art arrives. An NPC is a figure, a thing a
## pillar (lit once it's been used); clues on the floor are left to the log.
func _build_objects() -> void:
	for p: Vector2i in world.map.objects:
		var o: Dictionary = world.map.objects[p]
		if String(o["kind"]) == "mark":
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Quest_%s_%d_%d" % [o["id"], p.x, p.y]
		if String(o["kind"]) == "npc":
			var capsule := CapsuleMesh.new()
			capsule.radius = TILE * 0.18
			capsule.height = HEIGHT * 0.72
			mi.mesh = capsule
			mi.material_override = _material("npc", NPC_COLOR, false)
			mi.position = tile_center(p) + Vector3(0, HEIGHT * 0.36, 0)
		else:
			var box := BoxMesh.new()
			box.size = Vector3(TILE * 0.4, HEIGHT * 0.5, TILE * 0.4)
			mi.mesh = box
			mi.position = tile_center(p) + Vector3(0, HEIGHT * 0.25, 0)
		add_child(mi)
		_objects[p] = mi
	_sync_objects()


func _sync_objects() -> void:
	for p: Vector2i in _objects:
		var o: Dictionary = world.map.objects.get(p, {})
		if String(o.get("kind", "")) == "interactable":
			_objects[p].material_override = _material("lit", LIT_COLOR, false) if bool(o.get("done", false)) \
				else _material("thing", THING_COLOR, false)


# --- Loot -------------------------------------------------------------------------------------

## A small box on each loot pile's tile (ITM-05), coloured by the rarest item in it (HudTheme.RARITY,
## INV-05). Placeholder until item art arrives. Adds boxes only for tiles that don't have one yet.
func _build_loot() -> void:
	for pile in world.loot:
		var p: Vector2i = pile["pos"]
		if _loot.has(p):
			continue
		var box := BoxMesh.new()
		box.size = Vector3(TILE * 0.3, TILE * 0.18, TILE * 0.22)
		var mi := MeshInstance3D.new()
		mi.name = "Loot_%d_%d" % [p.x, p.y]
		mi.mesh = box
		mi.position = tile_center(p) + Vector3(0, TILE * 0.09, 0)
		add_child(mi)
		_loot[p] = mi


## Shows the boxes of piles with something in them, each in its rarest item's colour.
func _sync_loot() -> void:
	_loot_applied = world.loot_revision
	_build_loot()   # piles added after setup (tests, tools)
	for p: Vector2i in _loot:
		var pile := world.loot_at(p)
		_loot[p].visible = not pile.is_empty()
		if pile.is_empty():
			continue
		var best := 0
		for e: Dictionary in pile["items"]:
			best = maxi(best, int(e["rarity"]))
		_loot[p].material_override = _material("loot_%d" % best, HudTheme.RARITY[best], false)


# --- The survivor -----------------------------------------------------------------------------

## The floor's survivor waiting to be recruited (PTY-04): a pale capsule, drawn like a monster only in
## the light and in line of sight. Placeholder until character models arrive.
func _sync_survivor() -> void:
	var node: MeshInstance3D = get_node_or_null("Survivor")
	var p := world.recruit_pos
	if p.x < 0:
		if node != null:
			node.visible = false
		return
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Survivor"
		var capsule := CapsuleMesh.new()
		capsule.radius = TILE * 0.2
		capsule.height = HEIGHT * 0.75
		node.mesh = capsule
		node.material_override = _material("survivor", SURVIVOR_COLOR, false)
		add_child(node)
	node.position = tile_center(p) + Vector3(0, HEIGHT * 0.375, 0)
	node.visible = Vector2(p - world.party.pos).length() <= world.light_radius + 0.5 \
		and AutoMap.line_of_sight(world.map, world.party.pos, p)


# --- Monsters ---------------------------------------------------------------------------------

## A monster slides from its last tile to its new one over STEP_ANIM_S after it steps.
const STEP_ANIM_S := 0.25


func _sync_monsters() -> void:
	var lit := {}
	for m in world.visible_monsters():
		lit[m] = true
	for m in world.combat.monsters:
		var node: MeshInstance3D = _monsters.get(m)
		if node == null:
			if not m.alive():
				continue
			node = MeshInstance3D.new()
			var capsule := CapsuleMesh.new()
			capsule.radius = TILE * 0.22
			capsule.height = HEIGHT * 0.7
			node.mesh = capsule
			var tier := clampi(m.stats.tier, 1, 5)   # placeholder colour by tier until models arrive
			node.material_override = _material("monster_%d" % tier, TIER_COLORS[tier - 1], false)
			node.position = tile_center(m.pos) + Vector3(0, HEIGHT * 0.35, 0)
			add_child(node)
			_monsters[m] = node
		node.visible = lit.has(m)
		var t := clampf((m.move_cd_s - m.move_left) / STEP_ANIM_S, 0.0, 1.0) if m.from_pos != m.pos else 1.0
		node.position = tile_center(m.from_pos).lerp(tile_center(m.pos), t) + Vector3(0, HEIGHT * 0.35, 0)

class_name MainScreen
extends Control
## The main game screen at the 1440 × 900 base resolution (GDD §14.1, UI-01). It owns the WorldSim and
## advances it every frame; the view and panels only read sim state and send commands.

const VIEW_RECT := Rect2(16, 16, 1052, 642)   # UI-02

## Campaign seed for floor generation (DGN-03). 0 picks a new one; `-- --seed=N` on the command
## line overrides it.
@export var campaign_seed := 0

var world: WorldSim
var view: DungeonView
var view_port: SubViewport


func _ready() -> void:
	var dungeon := DungeonData.load_from()
	var balance := BalanceData.load_from()
	world = WorldSim.create(1, _pick_seed(), dungeon, balance)
	_build_view()


func _pick_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			return int(arg.get_slice("=", 1))
	if campaign_seed != 0:
		return campaign_seed
	var rng := RandomNumberGenerator.new()   # only the new campaign's seed is random
	rng.randomize()
	return rng.randi()


func _process(delta: float) -> void:
	world.update(delta)


func _build_view() -> void:
	var box := SubViewportContainer.new()
	box.name = "View"
	box.position = VIEW_RECT.position
	box.size = VIEW_RECT.size
	box.stretch = true
	add_child(box)
	view_port = SubViewport.new()
	view_port.size = Vector2i(VIEW_RECT.size)
	view_port.handle_input_locally = false
	box.add_child(view_port)
	view = DungeonView.new()
	view.name = "Dungeon"
	view_port.add_child(view)
	view.setup(world)

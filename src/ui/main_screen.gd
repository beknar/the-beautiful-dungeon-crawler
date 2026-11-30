class_name MainScreen
extends Control
## The main game screen at the 1440 × 900 base resolution (GDD §14.1, UI-01). It owns the WorldSim and
## advances it every frame; the view and panels only read sim state and send commands.

const VIEW_RECT := Rect2(16, 16, 1052, 642)   # UI-02

## Campaign seed for floor generation (DGN-03). -1 picks a new one; `-- --seed=N` on the command
## line overrides it. The seed in use is written to the log so any run can be replayed (NFR-DET-01).
@export var campaign_seed := -1

var world: WorldSim
var view: DungeonView
var view_port: SubViewport


func _ready() -> void:
	var dungeon := DungeonData.load_from()
	var balance := BalanceData.load_from()
	var seed_value := _pick_seed()
	world = WorldSim.create(1, seed_value, dungeon, balance)
	world.add_message("Campaign seed %d." % seed_value)
	print("Campaign seed %d" % seed_value)
	_build_view()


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
	view.process_priority = 1   # sync after this screen has advanced the world this frame
	view_port.add_child(view)
	view.setup(world)

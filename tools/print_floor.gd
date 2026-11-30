extends SceneTree
## Prints a generated floor as text: '#' wall, '.' floor, '+' door, '>' stairs down, '<' stairs up,
## '@' the party's start. Usage:
##   godot --headless --path . -s res://tools/print_floor.gd -- --floor=1 --seed=0


func _init() -> void:
	var floor_num := 1
	var campaign_seed := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--floor="):
			floor_num = int(arg.get_slice("=", 1))
		elif arg.begins_with("--seed="):
			campaign_seed = int(arg.get_slice("=", 1))
		else:
			printerr("Unknown option: %s" % arg)
			quit(1)
			return
	var m := FloorGenerator.generate(floor_num, FloorGenerator.floor_seed(campaign_seed, floor_num), DungeonData.load_from())
	var chars := {FloorMap.Tile.WALL: "#", FloorMap.Tile.FLOOR: ".", FloorMap.Tile.DOOR_CLOSED: "+",
		FloorMap.Tile.DOOR_OPEN: "/", FloorMap.Tile.STAIRS_DOWN: ">", FloorMap.Tile.STAIRS_UP: "<"}
	for y in m.height:
		var line := ""
		for x in m.width:
			line += "@" if Vector2i(x, y) == m.start else String(chars[m.get_tile(Vector2i(x, y))])
		print(line)
	print("Floor %d, campaign seed %d: %d × %d, %d rooms, %d doors, start %s facing %s, stairs %s" % [
		floor_num, campaign_seed, m.width, m.height, m.rooms.size(), m.count_tiles(FloorMap.Tile.DOOR_CLOSED),
		m.start, FloorMap.DIR_NAMES[m.start_facing], m.stairs_down])
	quit(0)

extends SceneTree
## Debug helper: plays a few floors of one campaign and prints timing per floor and per fight.
##   godot --headless --path . -s res://tools/debug_sim.gd -- --floors=3 --policy=typical


func _init() -> void:
	var floors := 3
	var policy := "careful"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--floors="):
			floors = int(arg.trim_prefix("--floors="))
		elif arg.begins_with("--policy="):
			policy = arg.trim_prefix("--policy=")
	var data := BalanceData.load_from()
	var sim := CampaignSim.new(data, 1000, policy)
	sim.satiety = float(data.c("SATIETY_START"))
	sim.party = [sim.make_hero("Soldier", 1)]
	for f in range(1, floors + 1):
		var t0 := Time.get_ticks_msec()
		var st: Dictionary = sim._play_floor(f)
		var reg: Dictionary = st["fights"]["regular"]
		print("floor %d: %d ms, party %d, regular fights %d avg %.1f s won %d, wipes %d, rests %d, satiety %.0f, food %.0f" % [
			f, Time.get_ticks_msec() - t0, sim.party.size(), reg["n"], reg["dur"] / maxf(1.0, reg["n"]), reg["won"],
			st["wipes"], st["rests"], st["satiety_end"], st["food_end"]])
	quit(0)

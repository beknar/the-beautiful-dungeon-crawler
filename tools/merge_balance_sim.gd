extends SceneTree
## Merges balance simulation part files (from run_balance_sim.gd --part=...) into
## reports/balance_sim.md and reports/balance_sim.json.
##   godot --headless --path . -s res://tools/merge_balance_sim.gd -- --dir=reports/parts
##   godot --headless --path . -s res://tools/merge_balance_sim.gd -- a.part b.part c.part
## --dir merges every *.part file in the folder.
## Relative paths are relative to the project. Refuses parts made from different
## data/balance.json or src/sim/ code, or with overlapping seeds. Warns about gaps in the seeds
## and mixed Godot versions. Parts may come from different machines and operating systems.

const Report := preload("res://tools/balance_report.gd")


func _init() -> void:
	var paths: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			var dir := Report.resolve_path(arg.trim_prefix("--dir="))
			var files := Array(DirAccess.get_files_at(dir))
			files.sort()
			for f in files:
				if String(f).ends_with(".part"):
					paths.append(dir.path_join(f))
		elif arg.begins_with("--"):
			printerr("Unknown option: %s" % arg)
			quit(2)
			return
		else:
			paths.append(arg)
	var parts: Array = []
	for path in paths:
		var part := Report.load_part(path)
		if part.has("error"):
			printerr(part["error"])
			quit(1)
			return
		parts.append(part)
	var merged := Report.merge_parts(parts)
	if merged.has("error"):
		printerr("Merge refused: %s" % merged["error"])
		quit(1)
		return
	for w in merged["warnings"]:
		printerr("Warning: %s" % w)
	var seed_list: Array = merged["seed_list"]
	var results := Report.aggregate_all(merged["runs"])
	var source := "Merged by `tools/merge_balance_sim.gd` from %d parts of `tools/run_balance_sim.gd` (%s, Godot %s), using `data/balance.json`: %d seeds per policy (seeds %s), 30 floors each, %.1f s of simulation in total." % [
		merged["parts"], ", ".join(merged["platforms"]), ", ".join(merged["godot"]), seed_list.size(),
		Report.describe_seeds(seed_list), merged["elapsed"]]
	if Report.write_reports(results, source) != OK:
		quit(1)
		return
	print("Merged %d parts: %d seeds x %d play styles" % [merged["parts"], seed_list.size(), Report.POLICIES.size()])
	print(Report.summary(results))
	quit(0)

extends SceneTree
## Boss tuning grid (balance.md §4 boss targets). Plays full campaigns in every play style. At each
## boss, before the real fight, a copy of the party also fights trial copies of the boss with its HP
## and damage scaled by a grid of multipliers. The trials use their own RNG, so the campaign itself
## plays out exactly as in run_balance_sim.gd. The report gives first-attempt win rates per boss
## floor and multiplier pair. The multipliers apply on top of BOSS_HP_MULT and BOSS_DMG_MULT.
##   godot --headless --path . -s res://tools/boss_grid.gd -- --seeds=10 --hp=0.5,1,1.5 --dmg=0.75,1,1.25
## Options (after `--`):
##   --seeds=N --seed-start=S   seeds to play, as in run_balance_sim.gd (default 10 from 0)
##   --hp=LIST --dmg=LIST       comma-separated multipliers (default 0.5,0.75,1,1.25,1.5 each)
##   --reps=N                   trial fights per cell per boss (default 3)
##   --part=PATH                write counts to a part file instead of the report
##   --merge=DIR                merge every *.json part in DIR into the report
## Writes reports/boss_grid.md. Relative paths are relative to the project.

const Report := preload("res://tools/balance_report.gd")
const REPORT_MD := "res://reports/boss_grid.md"
const PART_FORMAT := "tbdc-boss-grid-part/1"
const DEFAULT_GRID := [0.5, 0.75, 1.0, 1.25, 1.5]


class GridSim extends CampaignSim:
	var hp_m: Array = []
	var dmg_m: Array = []
	var reps := 3
	var cells := {}   # "floor|hp|dmg" -> [wins, trials, total seconds]
	var trial_rng := RandomNumberGenerator.new()

	func _init(p_data: BalanceData, seed_value: int, p_policy: String) -> void:
		super(p_data, seed_value, p_policy)
		trial_rng.seed = seed_value * 7919 + Report.POLICIES.find(p_policy)

	func _clone(h: CombatSim.Hero) -> CombatSim.Hero:
		var c := CombatSim.Hero.new()
		for p in h.get_property_list():
			if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var v: Variant = h.get(p["name"])
				if v is Dictionary or v is Array:
					v = v.duplicate(true)
				c.set(p["name"], v)
		return c

	func _fight(f: int, kind: String, st: Dictionary) -> Dictionary:
		if kind == "boss" and not _alive().is_empty():
			for hm in hp_m:
				for dm in dmg_m:
					for r in range(reps):
						var team: Array = party.map(func(h): return _clone(h))
						var ctx := make_context(f, "boss")
						ctx.rng = trial_rng
						var mons := _make_monsters(f, "boss", _alive().size())   # the boss path uses no RNG
						var b: CombatSim.Monster = mons[0]
						b.max_hp *= float(hm)
						b.hp = b.max_hp
						b.dps *= float(dm)
						b.dmg *= float(dm)
						var res := CombatSim.new().run(team, mons, ctx)
						var key := cell_key(f, float(hm), float(dm))
						var t: Array = cells.get(key, [0, 0, 0.0])
						t[0] += 1 if bool(res["won"]) else 0
						t[1] += 1
						t[2] += float(res["duration"])
						cells[key] = t
		return super._fight(f, kind, st)

	static func cell_key(f: int, hm: float, dm: float) -> String:
		return "%d|%.2f|%.2f" % [f, hm, dm]


func _init() -> void:
	var seeds := 10
	var seed_start := 0
	var part_path := ""
	var merge_dir := ""
	var hp_m: Array = DEFAULT_GRID.duplicate()
	var dmg_m: Array = DEFAULT_GRID.duplicate()
	var reps := 3
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--seeds="):
			seeds = int(value)
		elif arg.begins_with("--seed-start="):
			seed_start = int(value)
		elif arg.begins_with("--part="):
			part_path = value
		elif arg.begins_with("--merge="):
			merge_dir = value
		elif arg.begins_with("--hp="):
			hp_m = Array(value.split_floats(","))
		elif arg.begins_with("--dmg="):
			dmg_m = Array(value.split_floats(","))
		elif arg.begins_with("--reps="):
			reps = int(value)
		else:
			printerr("Unknown option: %s" % arg)
			quit(2)
			return
	if merge_dir != "":
		quit(_merge(merge_dir))
		return
	var data := BalanceData.load_from()
	if data == null:
		quit(1)
		return
	var started := Time.get_ticks_msec()
	var cells := {}
	for policy in Report.POLICIES:
		var sum := {}
		for s in range(seed_start, seed_start + seeds):
			var sim := GridSim.new(data, Report.SEED_BASE + s, policy)
			sim.hp_m = hp_m
			sim.dmg_m = dmg_m
			sim.reps = reps
			sim.run()
			_add(sum, sim.cells)
		cells[policy] = sum
	var part := {"format": PART_FORMAT, "fingerprint": Report.sim_fingerprint(), "hp": hp_m, "dmg": dmg_m,
		"reps": reps, "seed_start": seed_start, "seeds": seeds, "cells": cells,
		"elapsed_s": (Time.get_ticks_msec() - started) / 1000.0}
	if part_path != "":
		var target := Report.resolve_path(part_path)
		var dir := target.get_base_dir()
		if dir.begins_with("res://") or dir.begins_with("user://"):
			dir = ProjectSettings.globalize_path(dir)
		DirAccess.make_dir_recursive_absolute(dir)
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			printerr("Could not write %s" % part_path)
			quit(1)
			return
		file.store_string(JSON.stringify(part))
		print("Boss grid part: seeds %s -> %s" % [Report.describe_seeds(range(seed_start, seed_start + seeds)), part_path])
		quit(0)
		return
	quit(_write_report([part]))


static func _add(into: Dictionary, cells: Dictionary) -> void:
	for key in cells.keys():
		var t: Array = into.get(key, [0, 0, 0.0])
		var c: Array = cells[key]
		into[key] = [int(t[0]) + int(c[0]), int(t[1]) + int(c[1]), float(t[2]) + float(c[2])]


func _merge(dir_path: String) -> int:
	var dir := Report.resolve_path(dir_path)
	var parts: Array = []
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f in files:
		if not String(f).ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
		if not parsed is Dictionary or parsed.get("format", "") != PART_FORMAT:
			printerr("%s: not a boss grid part" % f)
			return 1
		parts.append(parsed)
	if parts.is_empty():
		printerr("No boss grid parts in %s" % dir_path)
		return 1
	var first: Dictionary = parts[0]
	var seen := {}
	for p: Dictionary in parts:
		if p["fingerprint"] != first["fingerprint"] or p["hp"] != first["hp"] or p["dmg"] != first["dmg"] or p["reps"] != first["reps"]:
			printerr("Parts were made with different data, code or grids; re-run them")
			return 1
		for s in range(int(p["seed_start"]), int(p["seed_start"]) + int(p["seeds"])):
			if seen.has(s):
				printerr("Seed %d is in two parts" % s)
				return 1
			seen[s] = true
	return _write_report(parts)


func _write_report(parts: Array) -> int:
	var first: Dictionary = parts[0]
	var cells := {}
	var seed_list: Array = []
	var elapsed := 0.0
	for policy in Report.POLICIES:
		cells[policy] = {}
	for p: Dictionary in parts:
		for policy in Report.POLICIES:
			_add(cells[policy], p["cells"][policy])
		for s in range(int(p["seed_start"]), int(p["seed_start"]) + int(p["seeds"])):
			seed_list.append(s)
		elapsed += float(p["elapsed_s"])
	seed_list.sort()
	var hp_m: Array = first["hp"]
	var dmg_m: Array = first["dmg"]
	var data := BalanceData.load_from()
	if data == null:
		return 1
	var targets: Dictionary = data.c("BOSS_WIN_TARGETS")
	var late_from := int(targets["late_from_floor"])
	var md: Array[String] = []
	md.append("# Boss tuning grid")
	md.append("")
	md.append("Generated by `tools/boss_grid.gd` from `data/balance.json`: seeds %s, %d trial fights per cell per seed and play style, %.0f s of simulation. Each cell is the **first-attempt win rate** for careful / typical / careless play, then the careful fight's average length. Rows scale the boss's HP and columns its damage, on top of `BOSS_HP_MULT` and `BOSS_DMG_MULT`. ✓ marks cells where all three are on target (`BOSS_WIN_TARGETS`, with 5 points either side allowed for noise): careful %s, typical %s (%s from floor %d), careless %s, and a careful fight of 2–4 minutes." % [
		Report.describe_seeds(seed_list), int(first["reps"]), elapsed, _range_txt(targets["careful"]),
		_range_txt(targets["typical"]), _range_txt(targets["typical_late"]), late_from, _range_txt(targets["careless"])])
	for f in [5, 10, 15, 20, 25, 30]:
		md.append("")
		md.append("## Floor %d" % f)
		md.append("")
		var header := "| HP \\ damage |"
		var line := "|---|"
		for dm in dmg_m:
			header += " ×%s |" % _num(float(dm))
			line += "---|"
		md.append(header)
		md.append(line)
		for hm in hp_m:
			var row := "| ×%s |" % _num(float(hm))
			for dm in dmg_m:
				var key := GridSim.cell_key(f, float(hm), float(dm))
				var rates: Array[float] = []
				var parts_txt: Array[String] = []
				for policy in Report.POLICIES:
					var t: Array = cells[policy].get(key, [0, 0, 0.0])
					var rate := float(t[0]) / float(t[1]) if int(t[1]) > 0 else -1.0
					rates.append(rate)
					parts_txt.append("%d" % int(round(rate * 100.0)) if rate >= 0.0 else "–")
				var c: Array = cells["careful"].get(key, [0, 0, 0.0])
				var dur := float(c[2]) / float(c[1]) if int(c[1]) > 0 else 0.0
				var typical_key := "typical_late" if f >= late_from else "typical"
				var on_target := _within(rates[0], targets["careful"]) and _within(rates[1], targets[typical_key]) \
					and _within(rates[2], targets["careless"]) and dur >= 120.0 and dur <= 240.0
				row += " %s (%.0f s)%s |" % ["/".join(parts_txt), dur, " ✓" if on_target else ""]
			md.append(row)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://reports"))
	var file := FileAccess.open(REPORT_MD, FileAccess.WRITE)
	if file == null:
		printerr("Could not write %s" % REPORT_MD)
		return 1
	file.store_string("\n".join(md) + "\n")
	print("Boss grid: seeds %s -> %s" % [Report.describe_seeds(seed_list), REPORT_MD])
	return 0


static func _within(rate: float, band: Array) -> bool:   # 5 points of slack for noise
	return rate >= float(band[0]) - 0.05 and rate <= float(band[1]) + 0.05


static func _range_txt(band: Array) -> String:
	return "%d–%d%%" % [int(round(float(band[0]) * 100.0)), int(round(float(band[1]) * 100.0))]


static func _num(x: float) -> String:
	return ("%.2f" % x).trim_suffix("0").trim_suffix("0").trim_suffix(".")

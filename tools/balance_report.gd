extends RefCounted
## Shared code for the balance simulation runner and the merge script (NFR-BAL-02):
## running a range of seeds, saving and checking part files, aggregating runs, and writing
## reports/balance_sim.md and reports/balance_sim.json.

const SEED_BASE := 1000
const POLICIES: Array[String] = ["careful", "typical", "careless"]   # keys of SIM_POLICIES
const PART_FORMAT := "tbdc-balance-part/2"   # /2: three play styles
const REPORT_MD := "res://reports/balance_sim.md"
const REPORT_JSON := "res://reports/balance_sim.json"


## Plays seeds [seed_start, seed_start + seeds) under every play style.
## Returns {"careful": [run, ...], "typical": [...], "careless": [...]}, runs in seed order.
static func run_seeds(data: BalanceData, seed_start: int, seeds: int) -> Dictionary:
	var runs := {}
	for policy in POLICIES:
		var list: Array = []
		for s in range(seed_start, seed_start + seeds):
			var sim := CampaignSim.new(data, SEED_BASE + s, policy)
			list.append(sim.run())
		runs[policy] = list
	return runs


## Fingerprint of everything that changes results: data/balance.json, data/monsters.json (the monster
## types and their abilities) and every script in src/sim/. Parts with different fingerprints must
## not be merged.
static func sim_fingerprint() -> String:
	var parts: Array[String] = [FileAccess.get_md5("res://data/balance.json"),
		"monsters:%s" % FileAccess.get_md5("res://data/monsters.json")]
	var files := Array(DirAccess.get_files_at("res://src/sim"))
	files.sort()
	for f in files:
		if String(f).ends_with(".gd"):
			parts.append("%s:%s" % [f, FileAccess.get_md5("res://src/sim/" + f)])
	return ",".join(parts).md5_text()


## Turns a path from the command line into one FileAccess can open.
## Relative paths are relative to the project folder.
static func resolve_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://") or path.is_absolute_path():
		return path
	return "res://" + path


static func make_part(runs: Dictionary, seed_start: int, seeds: int, elapsed: float) -> Dictionary:
	return {
		"format": PART_FORMAT,
		"seed_base": SEED_BASE,
		"seed_start": seed_start,
		"seeds": seeds,
		"fingerprint": sim_fingerprint(),
		"godot": Engine.get_version_info()["string"],
		"platform": OS.get_name(),
		"elapsed_s": elapsed,
		"runs": runs,
	}


static func save_part(part: Dictionary, path: String) -> Error:
	var target := resolve_path(path)
	var dir := target.get_base_dir()
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# Godot's binary Variant format: floats are stored bit-for-bit (JSON text is not read back
	# exactly), and it reads the same on every OS, so a merged report matches a single run.
	file.store_var(part)
	return OK


## Returns the loaded part, or {"error": "..."}.
static func load_part(path: String) -> Dictionary:
	var target := resolve_path(path)
	var file := FileAccess.open(target, FileAccess.READ)
	if file == null:
		return {"error": "%s: can't open (%s)" % [path, error_string(FileAccess.get_open_error())]}
	var parsed: Variant = file.get_var() if file.get_length() >= 8 else null
	if not parsed is Dictionary or parsed.get("format", "") != PART_FORMAT:
		return {"error": "%s: not a balance simulation part file" % path}
	var part: Dictionary = parsed
	part["path"] = path
	return part


## Checks parts against each other and joins their runs in seed order.
## Returns {"runs", "seed_list", "parts", "elapsed", "platforms", "godot", "warnings"}, or {"error": "..."}.
static func merge_parts(parts: Array) -> Dictionary:
	if parts.is_empty():
		return {"error": "no part files given"}
	var first: Dictionary = parts[0]
	var by_seed := {}
	var warnings: Array[String] = []
	var platforms: Array[String] = []
	var versions: Array[String] = []
	var elapsed := 0.0
	for part: Dictionary in parts:
		if part.get("fingerprint") != first.get("fingerprint"):
			return {"error": "%s was made from different data/balance.json or src/sim/ code than %s; re-run it" % [part.get("path", "?"), first.get("path", "?")]}
		if int(part.get("seed_base", -1)) != int(first.get("seed_base", -1)):
			return {"error": "%s uses a different seed base" % part.get("path", "?")}
		var start := int(part["seed_start"])
		for i in range(int(part["seeds"])):
			var s := start + i
			if by_seed.has(s):
				return {"error": "seed %d is in both %s and %s" % [s, by_seed[s]["path"], part.get("path", "?")]}
			by_seed[s] = {"path": part.get("path", "?"), "part": part, "index": i}
		if not platforms.has(String(part["platform"])):
			platforms.append(String(part["platform"]))
		if not versions.has(String(part["godot"])):
			versions.append(String(part["godot"]))
		elapsed += float(part["elapsed_s"])
	if versions.size() > 1:
		warnings.append("parts ran on different Godot versions: %s" % ", ".join(versions))
	var seed_list: Array = by_seed.keys()
	seed_list.sort()
	if int(seed_list[-1]) - int(seed_list[0]) + 1 != seed_list.size():
		warnings.append("the seeds have gaps: %s" % describe_seeds(seed_list))
	var runs := {}
	for policy in POLICIES:
		var list: Array = []
		for s in seed_list:
			var entry: Dictionary = by_seed[s]
			list.append(entry["part"]["runs"][policy][entry["index"]])
		runs[policy] = list
	return {"runs": runs, "seed_list": seed_list, "parts": parts.size(), "elapsed": elapsed,
		"platforms": platforms, "godot": versions, "warnings": warnings}


## "0–9" or "0–3, 6–9".
static func describe_seeds(seed_list: Array) -> String:
	var ranges: Array[String] = []
	var i := 0
	while i < seed_list.size():
		var j := i
		while j + 1 < seed_list.size() and int(seed_list[j + 1]) == int(seed_list[j]) + 1:
			j += 1
		ranges.append(str(seed_list[i]) if i == j else "%d–%d" % [seed_list[i], seed_list[j]])
		i = j + 1
	return ", ".join(ranges)


static func aggregate_all(runs: Dictionary) -> Dictionary:
	var results := {}
	for policy in POLICIES:
		results[policy] = aggregate(runs[policy])
	return results


static func aggregate(runs: Array) -> Array:
	var floors: Array = []
	for f in range(30):
		var a := {"floor": f + 1}
		var keys := ["wipes", "rests", "short_rests", "rest_blocked", "shrine_revives", "potions_used",
			"food_found", "food_eaten", "satiety_min", "satiety_end", "food_end", "time_s", "hungry_s", "starving_s"]
		for k in keys:
			var total := 0.0
			for run in runs:
				total += float(run[f][k])
			a[k] = total / runs.size()
		var rest_total := 0.0
		var fatigue_total := 0.0
		for run in runs:
			rest_total += float(run[f]["rests"])
			fatigue_total += float(run[f]["fatigue_at_rest"])
		a["fatigue_at_rest"] = fatigue_total / maxf(1.0, rest_total)
		for kind in ["regular", "elite", "wanderer", "boss", "miniboss"]:
			var n := 0.0
			var dur := 0.0
			var gross := 0.0
			var net := 0.0
			var fallen := 0.0
			var won := 0.0
			for run in runs:
				var k: Dictionary = run[f]["fights"].get(kind, {"n": 0, "dur": 0.0, "gross_pct": 0.0, "net_pct": 0.0, "fallen_fights": 0, "won": 0})
				n += k["n"]
				dur += k["dur"]
				gross += k["gross_pct"]
				net += k["net_pct"]
				fallen += k["fallen_fights"]
				won += k["won"]
			a[kind] = {"n": n / runs.size(), "dur": dur / maxf(1.0, n), "gross": gross / maxf(1.0, n),
				"net": net / maxf(1.0, n), "fallen": fallen / maxf(1.0, n), "won": won / maxf(1.0, n)}
		var spent := {}
		for cls in ["Occultist", "Doctor", "Martial Artist"]:
			var s := 0.0
			var cnt := 0.0
			for run in runs:
				s += float(run[f]["spent"].get(cls, 0.0))
				cnt += float(run[f]["spent_n"].get(cls, 0))
			spent[cls] = s / cnt if cnt > 0.0 else -1.0
		a["spent"] = spent
		var reasons := {}
		for run in runs:
			var rr: Dictionary = run[f]["rest_reasons"]
			for key in rr.keys():
				reasons[key] = float(reasons.get(key, 0.0)) + float(rr[key]) / runs.size()
		a["rest_reasons"] = reasons
		floors.append(a)
	return floors


static func _pct(x: float) -> String:
	return "%d%%" % int(round(x * 100.0))


static func table(rows: Array) -> String:
	var lines: Array[String] = []
	lines.append("| Floor | Regular s | Regular dmg | Regular net | Regular falls | Elite s | Elite falls | Boss s (win) | Wipes | Rests (fights/rest) | Rest reasons | Potions | Food found / eaten | Satiety end (min) | Hungry / starving time | Fatigue at rest | Minutes | Spent per fight Occ / Doc / MA |")
	lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for a in rows:
		var reg: Dictionary = a["regular"]
		var eli: Dictionary = a["elite"]
		var boss: Dictionary = a["boss"]
		var fights: float = reg["n"] + eli["n"] + a["wanderer"]["n"]
		var boss_s := "%.0f (%s)" % [boss["dur"], _pct(boss["won"])] if boss["n"] > 0.0 else "–"
		var mini: Dictionary = a["miniboss"]
		if mini["n"] > 0.0:   # a floor's quest miniboss (QST-08): its fight's length and first-attempt wins
			boss_s = "%.0f (%s) mini" % [mini["dur"], _pct(mini["won"])]
		var per_rest := "%.1f" % (fights / a["rests"]) if a["rests"] > 0.0 else "–"
		if a["short_rests"] >= 0.05:
			per_rest += ", %.1f short" % a["short_rests"]
		var sp: Dictionary = a["spent"]
		var spent := []
		for cls in ["Occultist", "Doctor", "Martial Artist"]:
			spent.append(_pct(sp[cls]) if sp[cls] >= 0.0 else "–")
		var rr: Dictionary = a["rest_reasons"]
		var reason_parts := []
		for key in ["fatigue", "resource", "hp", "down"]:
			if float(rr.get(key, 0.0)) >= 0.05:
				reason_parts.append("%s %.1f" % [key, float(rr[key])])
		lines.append("| %d | %.0f | %s | %s | %s | %.0f | %s | %s | %.2f | %.1f (%s) | %s | %.1f | %.0f / %.0f | %.0f (%.0f) | %s / %s | %.0f | %.0f | %s |" % [
			a["floor"], reg["dur"], _pct(reg["gross"]), _pct(reg["net"]), _pct(reg["fallen"]),
			eli["dur"], _pct(eli["fallen"]), boss_s, a["wipes"], a["rests"], per_rest, ", ".join(reason_parts), a["potions_used"],
			a["food_found"], a["food_eaten"], a["satiety_end"], a["satiety_min"],
			_pct(a["hungry_s"] / a["time_s"]), _pct(a["starving_s"] / a["time_s"]), a["fatigue_at_rest"],
			a["time_s"] / 60.0, " / ".join(spent)])
	return "\n".join(lines)


static func summary(results: Dictionary) -> String:
	var out: Array[String] = []
	for policy in results.keys():
		var rows: Array = results[policy]
		var dur := 0.0
		var gross := 0.0
		var fallen := 0.0
		var wipes := 0.0
		var rests := 0.0
		var fights := 0.0
		var hungry := 0.0
		var starving := 0.0
		var time := 0.0
		var elite := 0.0
		var boss_won := 0.0
		var boss_floors := 0.0
		for a in rows:
			elite += a["elite"]["dur"]
			if a["boss"]["n"] > 0.0:
				boss_won += a["boss"]["won"]
				boss_floors += 1.0
			dur += a["regular"]["dur"]
			gross += a["regular"]["gross"]
			fallen += a["regular"]["fallen"]
			wipes += a["wipes"]
			rests += a["rests"]
			fights += a["regular"]["n"] + a["elite"]["n"] + a["wanderer"]["n"]
			hungry += a["hungry_s"]
			starving += a["starving_s"]
			time += a["time_s"]
		out.append("%s: regular fight %.0f s, damage %s of party HP, a member falls in %s of regular fights, elite fight %.0f s, bosses beaten at the first attempt %s, %.1f wipes per campaign, %.1f fights per rest, hungry %s / starving %s of the time" % [
			policy, dur / rows.size(), _pct(gross / rows.size()), _pct(fallen / rows.size()), elite / rows.size(),
			_pct(boss_won / maxf(1.0, boss_floors)), wipes, fights / maxf(1.0, rests), _pct(hungry / time), _pct(starving / time)])
	return "\n".join(out)


## `source` is the first line of the report, saying how the runs were made.
## Returns an error (and prints it) if a report file can't be written, for example when it's locked.
static func write_reports(results: Dictionary, source: String) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://reports"))
	var md: Array[String] = []
	md.append("# Balance simulation report")
	md.append("")
	md.append(source + " Each value is an average over the seeds. Percentages of HP are of the party's total max HP at the start of the fight.")
	md.append("")
	md.append("**Summary**")
	md.append("")
	for line in summary(results).split("\n"):
		md.append("- " + line)
	for policy in results.keys():
		md.append("")
		md.append("## %s play" % policy.capitalize())
		md.append("")
		md.append(table(results[policy]))
	var outputs := {REPORT_MD: "\n".join(md) + "\n", REPORT_JSON: JSON.stringify(results, " ")}
	for path: String in outputs.keys():
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			var err := FileAccess.get_open_error()
			printerr("Could not write %s: %s" % [path, error_string(err)])
			return err
		file.store_string(outputs[path])
	return OK

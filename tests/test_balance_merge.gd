extends GutTest
## Tests for splitting the balance simulation into seed ranges and merging the parts (NFR-BAL-02).

const Report := preload("res://tools/balance_report.gd")
const TMP := "user://test_balance_part.part"


## A fake part whose runs are just their seed numbers, enough to check ordering and validation.
func _part(seed_start: int, seeds: int, fingerprint: String = "abc", path: String = "") -> Dictionary:
	var runs := {}
	for policy in Report.POLICIES:
		var list: Array = []
		for s in range(seed_start, seed_start + seeds):
			list.append(s)
		runs[policy] = list
	return {"format": Report.PART_FORMAT, "seed_base": Report.SEED_BASE, "seed_start": seed_start,
		"seeds": seeds, "fingerprint": fingerprint, "godot": "4.7.2", "platform": "Linux",
		"elapsed_s": 1.5, "runs": runs, "path": path if path != "" else "part_%d" % seed_start}


func after_all() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_merge_orders_runs_by_seed() -> void:
	var merged := Report.merge_parts([_part(4, 2), _part(0, 4)])
	assert_false(merged.has("error"))
	assert_eq(merged["seed_list"], [0, 1, 2, 3, 4, 5])
	assert_eq(merged["runs"]["careful"], [0, 1, 2, 3, 4, 5])
	assert_eq(merged["runs"]["careless"], [0, 1, 2, 3, 4, 5])
	assert_almost_eq(float(merged["elapsed"]), 3.0, 0.001)
	assert_eq(merged["warnings"].size(), 0)


func test_merge_refuses_overlapping_seeds() -> void:
	var merged := Report.merge_parts([_part(0, 3), _part(2, 3)])
	assert_true(merged.has("error"))
	assert_string_contains(merged["error"], "seed 2")


func test_merge_refuses_different_sim_code_or_data() -> void:
	var merged := Report.merge_parts([_part(0, 2, "abc"), _part(2, 2, "xyz")])
	assert_true(merged.has("error"))


func test_merge_warns_about_gaps() -> void:
	var merged := Report.merge_parts([_part(0, 2), _part(5, 2)])
	assert_false(merged.has("error"))
	assert_eq(merged["warnings"].size(), 1)
	assert_string_contains(merged["warnings"][0], "0–1, 5–6")


func test_describe_seeds() -> void:
	assert_eq(Report.describe_seeds([0, 1, 2, 3]), "0–3")
	assert_eq(Report.describe_seeds([7]), "7")
	assert_eq(Report.describe_seeds([0, 1, 4, 6, 7]), "0–1, 4, 6–7")


func test_relative_paths_are_project_paths() -> void:
	assert_eq(Report.resolve_path("reports/parts/a.json"), "res://reports/parts/a.json")
	assert_eq(Report.resolve_path("user://a.json"), "user://a.json")
	assert_eq(Report.resolve_path("/tmp/a.json"), "/tmp/a.json")


func test_part_file_round_trip_gives_identical_aggregate() -> void:
	# Saving and loading a part must not change any number, or merged reports would drift.
	var data := BalanceData.load_from()
	var sim := CampaignSim.new(data, 42, "careful")
	sim.satiety = float(data.c("SATIETY_START"))
	sim.party = [sim.make_hero("Soldier", 1)]
	var floor_stats: Dictionary = sim._play_floor(1)
	var run: Array = []
	for f in range(30):
		run.append(floor_stats)
	var runs := {}
	for policy in Report.POLICIES:
		runs[policy] = [run]
	assert_eq(Report.save_part(Report.make_part(runs, 0, 1, 0.0), TMP), OK)
	var loaded := Report.load_part(TMP)
	assert_false(loaded.has("error"))
	assert_eq(JSON.stringify(Report.aggregate_all(loaded["runs"]), "", true, true),
		JSON.stringify(Report.aggregate_all(runs), "", true, true))

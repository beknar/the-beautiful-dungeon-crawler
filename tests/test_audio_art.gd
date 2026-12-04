extends GutTest
## Sound, music and portraits (AUD-02, CMB-14, ART-03, UI-06, UI-07; Q-113).

const M := PartyMover.Move
const SETTINGS := "user://test_settings_audio.cfg"

var dungeon: DungeonData
var balance: BalanceData


func before_all() -> void:
	dungeon = DungeonData.load_from()
	balance = BalanceData.load_from()


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


func _run(w: WorldSim, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		w.update(0.05)


func test_every_cue_has_its_files() -> void:   # AUD-02, assets/MANIFEST.md
	for cue: String in AudioDirector.CUES:
		for f: String in AudioDirector.CUES[cue]:
			assert_true(ResourceLoader.exists(AudioDirector.SFX_DIR + f), "%s: %s" % [cue, f])
	for track: String in AudioDirector.MUSIC:
		assert_true(ResourceLoader.exists(AudioDirector.MUSIC_DIR + String(AudioDirector.MUSIC[track])), track)


func test_the_world_raises_sound_cues() -> void:   # AUD-02: steps, doors, hits, spells
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#.@.#", "##+##", "#...#", "#####"]), dungeon, balance)
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.FORWARD)
	_run(w, 0.5)
	assert_true("step" in w.sounds)
	w.sounds.clear()
	w.move(M.TURN_RIGHT)
	_run(w, 0.5)
	w.move(M.STRAFE_RIGHT)
	_run(w, 0.5)
	w.move(M.STRAFE_LEFT)
	_run(w, 0.5)
	var m := w.add_monster("rat", Vector2i(3, 2))
	m.stats.hp = 1e6
	w.combat.alert(m)
	assert_true("growl" in w.combat.sounds, "a fight starts with a growl")
	w.combat.hero_strike(w.combat.members[0], m, 1.0)
	assert_true("hit" in w.combat.sounds or "swing" in w.combat.sounds)
	w._drain_events()
	assert_true(w.combat.sounds.is_empty() and "growl" in w.sounds, "handed to the world for the view")


func test_music_follows_the_game() -> void:   # CMB-14
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#.@.#", "#####"]), dungeon, balance)
	assert_eq(AudioDirector.music_for(w), "explore")
	var m := w.add_monster("rat", Vector2i(1, 1))
	w.combat.alert(m)
	assert_eq(AudioDirector.music_for(w), "combat")
	w.combat.fight_kind = "miniboss"
	assert_eq(AudioDirector.music_for(w), "boss", "a boss or miniboss")


func test_the_director_plays() -> void:
	var w := WorldSim.on_map(FloorMap.from_rows(["#####", "#.@.#", "#####"]), dungeon, balance)
	var a := AudioDirector.new()
	add_child_autofree(a)
	a.setup(w)
	w.sounds.append("step")
	a._process(0.1)
	assert_true(w.sounds.is_empty(), "the cues are taken")
	assert_eq(a._playing, "explore")
	assert_true(AudioServer.get_bus_index("Music") >= 0 and AudioServer.get_bus_index("SFX") >= 0)


func test_volumes_are_saved() -> void:   # Options (UI-13)
	var s := DisplaySettings.load_from(SETTINGS)
	s.volume["Music"] = 0.25
	assert_eq(s.save(SETTINGS), OK)
	var back := DisplaySettings.load_from(SETTINGS)
	assert_almost_eq(float(back.volume["Music"]), 0.25, 0.001)
	back.apply_audio()
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.25), 0.01)
	back.volume["Music"] = 1.0
	back.apply_audio()


func test_every_class_has_a_bust() -> void:   # ART-03 (stand-ins, Q-113)
	if PartyCard.bust_texture("Soldier") == null:   # made locally by tools/make_portraits.gd, not committed yet
		pending("no stand-in busts here: run tools/make_portraits.gd")
		return
	for cls in ["Soldier", "Doctor", "Assassin", "Occultist", "Martial Artist"]:
		var tex := PartyCard.bust_texture(cls)
		assert_not_null(tex, cls)
		assert_eq(Vector2i(tex.get_size()), Vector2i(96, 118), cls + ": 96 × 118")


func test_a_hit_makes_the_bust_grimace() -> void:   # UI-07
	var h := CombatSim.Hero.new()
	h.cls = "Soldier"
	h.max_hp = 20.0
	h.hp = 20.0
	var card := PartyCard.new(0, h)
	add_child_autofree(card)
	card.refresh(0.1)
	h.hp = 10.0
	card.refresh(0.05)
	var bust: TextureRect = card.find_child("Bust", true, false)
	assert_ne(bust.modulate, Color.WHITE, "a red wash while the card flashes (with or without a bust image)")

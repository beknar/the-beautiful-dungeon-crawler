class_name AudioDirector
extends Node
## Sound and music (AUD-02, CMB-14; GDD §17): plays the sound cues the world raises (WorldSim.sounds:
## steps, doors, hits, swings, spells, growls, pickups), a drip now and then while exploring, and music
## that follows the game: exploring, a fight, and a boss or miniboss fight, crossfading between them.
## The files are in assets/audio (assets/MANIFEST.md); the Music and SFX buses' volumes come from the
## Options menu (DisplaySettings).

const CUES := {
	"step": ["step_1.ogg", "step_2.ogg", "step_3.ogg", "step_4.ogg"],
	"door_open": ["door_open_1.ogg", "door_open_2.ogg"],
	"door_close": ["door_close_1.ogg", "door_close_2.ogg"],
	"drip": ["drip_1.ogg", "drip_2.ogg", "drip_3.ogg", "drip_4.ogg"],
	"hit": ["hit_1.ogg", "hit_2.ogg"],
	"swing": ["swing_1.ogg", "swing_2.ogg", "swing_3.ogg"],
	"spell": ["spell_1.wav", "spell_2.wav", "spell_3.wav"],
	"growl": ["growl_1.wav", "growl_2.wav"],
	"pickup": ["pickup.wav"],
	"click": ["click.ogg"],
}
const MUSIC := {"explore": "explore.ogg", "combat": "combat.ogg", "boss": "boss.ogg"}
const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
const VOICES := 8          # sound effects that can play at once
const FADE_S := 1.5        # music crossfade
const DRIP_EVERY := Vector2(5.0, 12.0)   # seconds between drips while exploring (proposed, Q-113)
const DRIP_DB := -14.0
const MUSIC_DB := -6.0

var world: WorldSim
var rng := RandomNumberGenerator.new()   # presentation only: which variant plays, when it drips
var _voices: Array[AudioStreamPlayer] = []
var _music: Array[AudioStreamPlayer] = []   # two, for crossfades
var _playing := ""   # the track playing now
var _fade := 0.0
var _drip_in := 6.0
var _streams := {}
var _next_voice := 0
var _out_from := MUSIC_DB


func _ready() -> void:
	ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
	rng.randomize()


## Adds the Music and SFX buses, sending to Master, if the project doesn't have them.
static func ensure_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")


func setup(p_world: WorldSim) -> void:
	world = p_world


## The track the game calls for now: a boss's (or miniboss's) fight, any other fight, or exploring.
static func music_for(w: WorldSim) -> String:
	if w == null or not w.combat.active:
		return "explore"
	return "boss" if w.combat.fight_kind in ["boss", "miniboss"] else "combat"


func _process(delta: float) -> void:
	if world == null:
		return
	for cue in world.sounds:
		play(cue)
	world.sounds.clear()
	_update_music(delta)
	if not world.combat.active and not world.clock.paused:
		_drip_in -= delta
		if _drip_in <= 0.0:
			_drip_in = rng.randf_range(DRIP_EVERY.x, DRIP_EVERY.y)
			play("drip", DRIP_DB)


## Plays one of cue's variants on a free voice (or the oldest one).
func play(cue: String, volume_db := 0.0) -> void:
	var files: Array = CUES.get(cue, [])
	if files.is_empty():
		return
	var stream := _stream(SFX_DIR + String(files[rng.randi() % files.size()]))
	if stream == null:
		return
	var voice: AudioStreamPlayer = null
	for v in _voices:
		if not v.playing:
			voice = v
			break
	if voice == null:   # all busy: the next in turn, so the oldest sound gives way
		voice = _voices[_next_voice]
		_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = rng.randf_range(0.94, 1.06)
	voice.play()


func _update_music(delta: float) -> void:
	var want := music_for(world)
	if want != _playing:
		_playing = want
		var stream := _stream(MUSIC_DIR + String(MUSIC[want]))
		if stream != null:
			_music.reverse()   # the new track goes on the other player and fades in
			_out_from = _music[1].volume_db   # the old one fades from wherever it is (it may be mid-fade)
			_music[0].stream = stream
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			_music[0].volume_db = -40.0
			_music[0].play()
			_fade = FADE_S
	if _fade > 0.0:
		_fade = maxf(0.0, _fade - delta)
		var t := 1.0 - _fade / FADE_S
		_music[0].volume_db = lerpf(-40.0, MUSIC_DB, t)
		_music[1].volume_db = lerpf(_out_from, -60.0, t)
		if _fade <= 0.0:
			_music[1].stop()


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]

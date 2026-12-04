class_name DisplaySettings
extends RefCounted
## Window mode and resolution, chosen in the Options menu and kept between sessions (UI-13,
## NFR-RES-01). The screen is laid out at 1440 × 900 and scaled to the window by the project's
## stretch settings (GDD §18), so any size works; these are the common ones offered.

const PATH := "user://settings.cfg"
const BASE := Vector2i(1440, 900)

## Common 16:9, 16:10 and 21:9 window sizes, smallest first.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768), Vector2i(1440, 900),
	Vector2i(1600, 900), Vector2i(1680, 1050), Vector2i(1920, 1080), Vector2i(1920, 1200),
	Vector2i(2560, 1080), Vector2i(2560, 1440), Vector2i(2560, 1600), Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]

var fullscreen := false
var resolution := BASE   # the window size in windowed mode; fullscreen uses the screen's own
var volume := {"Master": 1.0, "Music": 0.8, "SFX": 1.0}   # 0-1 per bus (AUD-02, Options)


## Reads the saved settings. A missing, unreadable or hand-edited file gives the defaults for
## anything it gets wrong, so a bad file can't stop the game from starting.
static func load_from(path: String = PATH) -> DisplaySettings:
	var s := DisplaySettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return s
	var f: Variant = cfg.get_value("display", "fullscreen", false)
	s.fullscreen = f if f is bool else false
	var r: Variant = cfg.get_value("display", "resolution", BASE)
	if r is Vector2i and r.x >= 640 and r.y >= 400:
		s.resolution = r
	for bus: String in s.volume:
		var v: Variant = cfg.get_value("audio", bus.to_lower(), s.volume[bus])
		if v is float or v is int:
			s.volume[bus] = clampf(float(v), 0.0, 1.0)
	return s


func save(path: String = PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other sections
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "resolution", resolution)
	for bus: String in volume:
		cfg.set_value("audio", bus.to_lower(), volume[bus])
	return cfg.save(path)


## Sets the audio buses' volumes (0 mutes a bus).
func apply_audio() -> void:
	AudioDirector.ensure_buses()
	for bus: String in volume:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(float(volume[bus]), 0.0001)))
			AudioServer.set_bus_mute(i, float(volume[bus]) <= 0.001)


## Window sizes that fit in `limit` pixels, plus `current` if it isn't one of them (a window the
## player resized by hand), smallest first. There is always at least one.
static func choices(limit: Vector2i, current: Vector2i = Vector2i.ZERO) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r: Vector2i in RESOLUTIONS:
		if r.x <= limit.x and r.y <= limit.y:
			out.append(r)
	if out.is_empty():
		out.append(RESOLUTIONS[0])
	if current.x > 0 and current.y > 0 and not out.has(current):
		out.append(current)
		out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y or (a.x * a.y == b.x * b.y and a.x < b.x))
	return out


static func label(r: Vector2i) -> String:
	return "%d × %d" % [r.x, r.y]


## True where the game can size its own window (desktop). On the Web the page sizes the canvas,
## and on Android the game is always fullscreen. Played inside the editor's Game tab, the editor owns
## the window and ignores the game's mode and size, so it can't either (embedded()).
static func can_resize_window() -> bool:
	return OS.has_feature("pc") and DisplayServer.get_name() != "headless" and not embedded()


## True when the game is running inside the Godot editor's Game tab.
static func embedded() -> bool:
	return Engine.is_embedded_in_editor()


## The largest window that fits on the window's screen with its title bar and borders, clear of
## the taskbar.
static func window_limit(window: Window) -> Vector2i:
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	return usable.size - _decorations(window)


## Sets the window's mode and size. A windowed size that doesn't fit is shrunk to fit, and the
## window is centred in the screen's usable area.
func apply(window: Window) -> void:
	if not can_resize_window():
		return
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		return
	var was_fullscreen := window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	var limit := window_limit(window)
	window.size = Vector2i(mini(resolution.x, limit.x), mini(resolution.y, limit.y))
	_center(window)
	if was_fullscreen:   # the title bar may only be measurable once the window has left fullscreen
		var refit := func() -> void:
			if window.mode == Window.MODE_WINDOWED:
				var again := window_limit(window)
				window.size = Vector2i(mini(window.size.x, again.x), mini(window.size.y, again.y))
				_center(window)
		window.get_tree().process_frame.connect(refit, CONNECT_ONE_SHOT)


static func _decorations(window: Window) -> Vector2i:
	if window.mode != Window.MODE_WINDOWED or window.borderless:
		return Vector2i.ZERO
	var id := window.get_window_id()
	return DisplayServer.window_get_size_with_decorations(id) - DisplayServer.window_get_size(id)


## Centres the whole window, title bar included, in the usable area of its screen.
static func _center(window: Window) -> void:
	var id := window.get_window_id()
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var inset := DisplayServer.window_get_position(id) - DisplayServer.window_get_position_with_decorations(id)
	var outer := window.size + _decorations(window)
	window.position = usable.position + (usable.size - outer) / 2 + inset

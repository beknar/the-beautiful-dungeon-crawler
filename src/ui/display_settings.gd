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


static func load_from(path: String = PATH) -> DisplaySettings:
	var s := DisplaySettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return s
	s.fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	var r: Variant = cfg.get_value("display", "resolution", BASE)
	if r is Vector2i and r.x >= 640 and r.y >= 400:
		s.resolution = r
	return s


func save(path: String = PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other sections
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "resolution", resolution)
	return cfg.save(path)


## Window sizes that fit on a screen of `screen` pixels, plus `current` if it isn't one of them
## (a window the player resized by hand), smallest first.
static func choices(screen: Vector2i, current: Vector2i = Vector2i.ZERO) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			out.append(r)
	if out.is_empty():
		out.append(RESOLUTIONS[0])
	if current.x > 0 and current.y > 0 and not out.has(current):
		out.append(current)
		out.sort_custom(func(a: Vector2i, b: Vector2i): return a.x * a.y < b.x * b.y or (a.x * a.y == b.x * b.y and a.x < b.x))
	return out


static func label(r: Vector2i) -> String:
	return "%d × %d" % [r.x, r.y]


## True where the game can size its own window (desktop). On the Web the page sizes the canvas,
## and on Android the game is always fullscreen.
static func can_resize_window() -> bool:
	return OS.has_feature("pc") and DisplayServer.get_name() != "headless"


## Sets the window's mode and size. A windowed resolution larger than the screen is shrunk to fit.
func apply(window: Window) -> void:
	if not can_resize_window():
		return
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		return
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	var screen := DisplayServer.screen_get_size(window.current_screen)
	window.size = Vector2i(mini(resolution.x, screen.x), mini(resolution.y, screen.y))
	window.move_to_center()

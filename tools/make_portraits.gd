extends SceneTree
## Makes the stand-in portrait busts (ART-03, Q-113) from the class turnarounds' front views: the head and
## shoulders (the top of the image, centred), scaled to 96 × 118, saved as assets/portraits/<class>.png.
## Real animated busts replace these later.
##
##   & $env:GODOT --headless --path . -s res://tools/make_portraits.gd '--' '--src=<turnaround folder>'
##
## Arguments: --src (the folder with <class>-front.webp), --top (share of the height where the crop
## starts, default 0.02), --height (share of the height the crop covers, default 0.36).

const CLASSES := {"soldier": "soldier", "doctor": "doctor", "assassin": "assassin", "occultist": "occultist",
	"martial_artist": "martialartist"}
const SIZE := Vector2i(96, 118)


func _init() -> void:
	var src := ""
	var top := 0.02
	var share := 0.36
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--src="):
			src = arg.get_slice("=", 1)
		elif arg.begins_with("--top="):
			top = float(arg.get_slice("=", 1))
		elif arg.begins_with("--height="):
			share = float(arg.get_slice("=", 1))
	if src == "":
		push_error("make_portraits: pass --src=<turnaround folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/portraits"))
	for out: String in CLASSES:
		var img := Image.load_from_file(src.path_join("%s-front.webp" % CLASSES[out]))
		if img == null or img.is_empty():
			push_error("make_portraits: can't read %s-front.webp" % CLASSES[out])
			continue
		var h := int(img.get_height() * share)
		var w := mini(img.get_width(), int(h * float(SIZE.x) / float(SIZE.y)))
		var rect := Rect2i((img.get_width() - w) / 2, int(img.get_height() * top), w, h)
		var bust := img.get_region(rect)
		bust.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		var path := ProjectSettings.globalize_path("res://assets/portraits/%s.png" % out)
		var err := bust.save_png(path)
		print("%s: %s (%dx%d from %dx%d) %s" % [out, path, SIZE.x, SIZE.y, img.get_width(), img.get_height(), "ok" if err == OK else "error %d" % err])
	quit()

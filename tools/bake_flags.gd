extends SceneTree
## Headless ThorVG SVG-to-PNG rasterizer for crisp 240x160 national flags.

const SVG_DIR := "res://tools/cache/flags_svg"
const OUT_DIR := "res://assets/flags"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var d := DirAccess.open(SVG_DIR)
	if d == null:
		printerr("Cannot open SVG dir: ", SVG_DIR)
		quit(1)
		return
	var baked := 0
	var errs := 0
	d.list_dir_begin()
	var fname := d.get_next()
	while fname != "":
		if not d.current_is_dir() and fname.ends_with(".svg"):
			var raw := FileAccess.get_file_as_bytes(SVG_DIR + "/" + fname)
			var img := Image.new()
			var err := img.load_svg_from_buffer(raw, 1.0)
			if err != OK or img.is_empty():
				printerr("SVG rasterize failed: ", fname, " err=", err)
				errs += 1
			else:
				var out_path := OUT_DIR + "/" + fname.get_basename() + ".png"
				var serr := img.save_png(out_path)
				if serr != OK:
					printerr("PNG save failed: ", out_path, " err=", serr)
					errs += 1
				else:
					baked += 1
		fname = d.get_next()
	d.list_dir_end()
	print("[bake_flags] Rasterized %d flags (%d errors)" % [baked, errs])
	quit(0 if errs == 0 else 1)

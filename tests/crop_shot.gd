extends SceneTree
## Crops and magnifies a region of a screenshot so shoreline artefacts can be inspected.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var src: String = args[0] if args.size() > 0 else "res://build/screenshots/wip_coast_chesapeake_ultra.png"
	var dst: String = args[1] if args.size() > 1 else "res://build/screenshots/_crop.png"
	var rx: int = int(args[2]) if args.size() > 2 else 500
	var ry: int = int(args[3]) if args.size() > 3 else 350
	var rw: int = int(args[4]) if args.size() > 4 else 400
	var rh: int = int(args[5]) if args.size() > 5 else 250
	var scale_f: int = int(args[6]) if args.size() > 6 else 3
	var img: Image = Image.load_from_file(src)
	if img == null:
		print("LOAD_FAIL ", src)
		quit(1)
		return
	var sub: Image = img.get_region(Rect2i(rx, ry, rw, rh))
	sub.resize(rw * scale_f, rh * scale_f, Image.INTERPOLATE_NEAREST)
	sub.save_png(dst)
	print("cropped ", src, " region=", Rect2i(rx, ry, rw, rh), " x", scale_f, " -> ", dst)
	quit(0)

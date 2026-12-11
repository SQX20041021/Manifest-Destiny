extends SceneTree
## Inspects assets/world_water.png channels to diagnose riverbank/coast SDF coverage.
## R = lake, G = ocean, B = wetland, A = river valley SDF (drives riverbank detail).

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var tex: Texture2D = load("res://assets/world_water.png")
	if tex == null:
		print("LOAD_FAIL")
		quit(1)
		return
	var img: Image = tex.get_image()
	print("size=", img.get_size(), " format=", img.get_format())
	var w: int = img.get_width()
	var h: int = img.get_height()
	var names := ["R(lake)", "G(ocean)", "B(wetland)", "A(river_valley_sdf)"]
	var sum := [0.0, 0.0, 0.0, 0.0]
	var nz := [0, 0, 0, 0]
	var mx := [0.0, 0.0, 0.0, 0.0]
	var n: int = 0
	# Sample a stride grid for speed.
	var sx: int = maxi(1, w / 1024)
	var sy: int = maxi(1, h / 512)
	for y in range(0, h, sy):
		for x in range(0, w, sx):
			var c: Color = img.get_pixel(x, y)
			var comps := [c.r, c.g, c.b, c.a]
			for i in range(4):
				sum[i] += comps[i]
				if comps[i] > 0.004:
					nz[i] += 1
				if comps[i] > mx[i]:
					mx[i] = comps[i]
			n += 1
	for i in range(4):
		print("%s mean=%.4f max=%.3f nonzero=%.2f%%" % [names[i], sum[i] / float(n), mx[i], 100.0 * float(nz[i]) / float(n)])

	# Count how much of the river-valley SDF exceeds the thresholds the terrain shader uses
	# for dry sandbar (0.55) and wet mud (0.73) — these drive the visible riverbank band.
	var sand_hits: int = 0
	var mud_hits: int = 0
	var any_valley: int = 0
	for y in range(0, h, sy):
		for x in range(0, w, sx):
			var a: float = img.get_pixel(x, y).a
			if a > 0.01:
				any_valley += 1
			if a > 0.55:
				sand_hits += 1
			if a > 0.73:
				mud_hits += 1
	print("valley>0.01: %d  >0.55(sandbar): %d  >0.73(wetmud): %d  of %d samples" % [any_valley, sand_hits, mud_hits, n])
	quit(0)

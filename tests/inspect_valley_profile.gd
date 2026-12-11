extends SceneTree
## Prints a cross-section of the river-valley SDF (world_water.png alpha) across a known
## river so we can see how wide the usable riverbank band actually is.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var img: Image = load("res://assets/world_water.png").get_image()
	var w: int = img.get_width()
	var h: int = img.get_height()

	# Nile near Cairo: lon ~31.2E, lat ~30.0N on this projection.
	# uv.x = (lon+180)/360 ; uv.y from the shader's lat mapping.
	for probe in [["Nile@31.2E", 31.2, 30.0], ["Mississippi@-90.0", -90.0, 30.5], ["Rhine@8.0E", 8.0, 50.0]]:
		var lon: float = probe[1]
		var lat: float = probe[2]
		var ux: float = (lon + 180.0) / 360.0
		# Shader: lon = uv.x*360-180 ; lat = 80 - uv.y*158.9  (approx mapping used in terrain)
		var uy: float = clampf((80.0 - lat) / 158.9, 0.0, 1.0)
		var cx: int = int(ux * float(w))
		var cy: int = int(uy * float(h))
		print("── %s  px=(%d,%d)" % [probe[0], cx, cy])
		# Scan horizontally ±60 px and report the alpha profile.
		var line := ""
		var peak: float = 0.0
		var peak_dx: int = 0
		for dx in range(-60, 61, 4):
			var px: int = clampi(cx + dx, 0, w - 1)
			var a: float = img.get_pixel(px, cy).a
			if a > peak:
				peak = a
				peak_dx = dx
			line += "%.2f " % a
		print("  alpha profile (dx -60..+60 step 4): ", line)
		print("  peak=%.3f at dx=%d" % [peak, peak_dx])
		# Count pixels above the shader's sandbar / wet-mud thresholds within ±60px.
		var n_sand: int = 0
		var n_mud: int = 0
		var n_any: int = 0
		for dx in range(-60, 61):
			var px2: int = clampi(cx + dx, 0, w - 1)
			var a2: float = img.get_pixel(px2, cy).a
			if a2 > 0.01:
				n_any += 1
			if a2 > 0.55:
				n_sand += 1
			if a2 > 0.73:
				n_mud += 1
		print("  within ±60px: any=%d  sandbar(>0.55)=%d  wetmud(>0.73)=%d  (of 121)" % [n_any, n_sand, n_mud])
	quit(0)

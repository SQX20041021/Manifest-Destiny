extends SceneTree
## Inspects the lake (R) and ocean (G) channels of world_water.png to measure how
## sharp/aliased the land-water boundary is, and how much of it is binary (0 or 255)
## versus smoothly graded. A binary mask magnified at high zoom is what produces the
## stair-stepped shoreline.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var img: Image = load("res://assets/world_water.png").get_image()
	var w: int = img.get_width()
	var h: int = img.get_height()
	print("size=", w, "x", h, " world=1600x706.25  => world_units_per_texel=", 1600.0 / float(w))

	# Histogram of R (lake) and G (ocean) into 8 buckets: how binary is the mask?
	for ch in [[0, "R(lake)"], [1, "G(ocean)"]]:
		var idx: int = ch[0]
		var buckets := [0, 0, 0, 0, 0, 0, 0, 0]
		var n: int = 0
		for y in range(0, h, 2):
			for x in range(0, w, 2):
				var c: Color = img.get_pixel(x, y)
				var v: float = c.r if idx == 0 else c.g
				buckets[clampi(int(v * 8.0), 0, 7)] += 1
				n += 1
		print("── %s histogram (8 buckets, 0.0→1.0):" % ch[1])
		for b in range(8):
			print("   [%.3f-%.3f) %6.2f%%" % [b / 8.0, (b + 1) / 8.0, 100.0 * float(buckets[b]) / float(n)])

	# Measure the actual transition width across the lake boundary at a known lake.
	# Great Lakes region: lon ~-87, lat ~42.
	var ux: float = (-87.0 + 180.0) / 360.0
	var uy: float = clampf((80.0 - 42.0) / 158.9, 0.0, 1.0)
	var cx: int = int(ux * float(w))
	var cy: int = int(uy * float(h))
	print("── Lake boundary scan around px=(%d,%d)" % [cx, cy])
	var line := ""
	var trans: int = 0
	for dx in range(-40, 41):
		var px: int = clampi(cx + dx, 0, w - 1)
		var v2: float = img.get_pixel(px, cy).r
		line += "%d " % int(v2 * 9.0)
		if v2 > 0.02 and v2 < 0.98:
			trans += 1
	print("   R values (0-9 scale, dx -40..40): ", line)
	print("   intermediate (0.02<v<0.98) texels in scan: %d of 81" % trans)

	# Same for ocean at the US east coast: lon ~-76, lat ~37.
	var ux2: float = (-76.0 + 180.0) / 360.0
	var uy2: float = clampf((80.0 - 37.0) / 158.9, 0.0, 1.0)
	var cx2: int = int(ux2 * float(w))
	var cy2: int = int(uy2 * float(h))
	print("── Ocean boundary scan around px=(%d,%d)" % [cx2, cy2])
	var line2 := ""
	var trans2: int = 0
	for dx in range(-40, 41):
		var px2: int = clampi(cx2 + dx, 0, w - 1)
		var v3: float = img.get_pixel(px2, cy2).g
		line2 += "%d " % int(v3 * 9.0)
		if v3 > 0.02 and v3 < 0.98:
			trans2 += 1
	print("   G values (0-9 scale, dx -40..40): ", line2)
	print("   intermediate (0.02<v<0.98) texels in scan: %d of 81" % trans2)
	quit(0)

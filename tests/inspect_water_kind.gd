extends SceneTree
## Reports which water mask channel (lake R / ocean G / river A) covers a given lon/lat,
## so a screenshot region can be attributed to the correct water shader.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var img: Image = load("res://assets/world_water.png").get_image()
	var w: int = img.get_width()
	var h: int = img.get_height()
	var probes := [
		["Chesapeake Bay", -76.0, 37.5],
		["Outer Banks", -75.5, 35.3],
		["Long Island Sound", -72.0, 41.0],
		["Maine coast", -69.0, 44.0],
		["Great Lakes", -87.0, 42.0],
	]
	for p in probes:
		var lon: float = p[1]
		var lat: float = p[2]
		var ux: float = (lon + 180.0) / 360.0
		var uy: float = clampf((80.0 - lat) / 158.9, 0.0, 1.0)
		var cx: int = int(ux * float(w))
		var cy: int = int(uy * float(h))
		# Sample a 9x9 neighbourhood and report the dominant channel.
		var sum_r: float = 0.0
		var sum_g: float = 0.0
		var sum_a: float = 0.0
		var cnt: int = 0
		for dy in range(-40, 41, 8):
			for dx in range(-40, 41, 8):
				var px: int = clampi(cx + dx, 0, w - 1)
				var py: int = clampi(cy + dy, 0, h - 1)
				var c: Color = img.get_pixel(px, py)
				sum_r += c.r
				sum_g += c.g
				sum_a += c.a
				cnt += 1
		print("%-20s px=(%4d,%4d)  lakeR=%.3f  oceanG=%.3f  riverA=%.3f" % [
			p[0], cx, cy, sum_r / float(cnt), sum_g / float(cnt), sum_a / float(cnt)
		])
	quit(0)

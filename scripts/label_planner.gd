extends RefCounted

# Cartographic curved map label placement: font size scales with a country's on-screen
# area, small polities hide until zoomed in, letters spread across wide territory,
# and overlapping labels are culled by priority. Pure logic, no rendering.

const MAX_SIZE := 20.0
const MIN_READABLE := 7.0

const CELL := 128.0

func plan(candidates: Array, zoom: float, viewport: Rect2, max_labels: int = 50, strict_inside: bool = false) -> Array:
	var filtered: Array = []
	for c in candidates:
		if not _visible_tier(c, zoom):
			continue
		var size = _font_size(c.area, c.width, c.name.length())
		if size <= 0:
			continue
		var spacing = _letter_spacing(c.width, c.name.length(), size)
		var natural_w: float = float(c.get("measured_w", 0.0))
		var measured_sz: float = float(c.get("measured_sz", size))
		if natural_w <= 0.0:
			natural_w = float(c.name.length()) * size
		elif absf(measured_sz - size) > 0.25:
			natural_w *= size / maxf(measured_sz, 1.0)
		var text_w = natural_w + float(maxi(c.name.length() - 1, 0)) * spacing
		var text_h = size * 1.35
		var pad := float(c.get("pad", 4.0))
		var rect = Rect2(c.center.x - text_w * 0.5 - pad, c.center.y - text_h * 0.5 - pad, text_w + pad * 2.0, text_h + pad * 2.0)
		if strict_inside:
			if rect.position.x < viewport.position.x or rect.position.x + rect.size.x > viewport.position.x + viewport.size.x:
				continue
			if rect.position.y < viewport.position.y or rect.position.y + rect.size.y > viewport.position.y + viewport.size.y:
				continue
		elif not viewport.intersects(rect):
			continue
		filtered.append({"c": c, "size": size, "spacing": spacing, "rect": rect, "pri": _priority(c)})
	filtered.sort_custom(func(a, b): return a.pri > b.pri)
	var placed: Array = []
	var grid: Dictionary = {}
	for item in filtered:
		if placed.size() >= max_labels:
			break
		var rect: Rect2 = item.rect
		if _grid_overlaps(rect, grid):
			continue
		_grid_insert(rect, grid)
		var c = item.c
		placed.append({"id": c.id, "text": c.name, "pos": c.center, "size": int(item.size), "spacing": item.spacing, "alpha": _alpha(c), "kind": c.get("kind", "country"), "decentralized": bool(c.get("decentralized", false)), "rect": rect})
	return placed

func _grid_overlaps(rect: Rect2, grid: Dictionary) -> bool:
	var cx0 = int(floor(rect.position.x / CELL))
	var cx1 = int(floor((rect.position.x + rect.size.x) / CELL))
	var cy0 = int(floor(rect.position.y / CELL))
	var cy1 = int(floor((rect.position.y + rect.size.y) / CELL))
	for gx in range(cx0, cx1 + 1):
		for gy in range(cy0, cy1 + 1):
			var key = Vector2i(gx, gy)
			if grid.has(key):
				for r in grid[key]:
					if rect.intersects(r):
						return true
	return false

func _grid_insert(rect: Rect2, grid: Dictionary) -> void:
	var cx0 = int(floor(rect.position.x / CELL))
	var cx1 = int(floor((rect.position.x + rect.size.x) / CELL))
	var cy0 = int(floor(rect.position.y / CELL))
	var cy1 = int(floor((rect.position.y + rect.size.y) / CELL))
	for gx in range(cx0, cx1 + 1):
		for gy in range(cy0, cy1 + 1):
			var key = Vector2i(gx, gy)
			if not grid.has(key):
				grid[key] = []
			grid[key].append(rect)

func _priority(c: Dictionary) -> float:
	return (1000.0 if c.get("playable", false) else 0.0) + float(c.get("prestige", 0)) * 10.0 + sqrt(maxf(c.area, 0.0))

func _font_size(area: float, width: float, name_len: int) -> float:
	if area <= 0 or name_len <= 0:
		return 0.0
	var s = sqrt(area) * 0.08
	var fit = width / float(name_len) * 0.8
	s = minf(s, fit)
	if s < MIN_READABLE:
		return 0.0
	return minf(s, MAX_SIZE)

func _visible_tier(c: Dictionary, zoom: float) -> bool:
	var min_area = 2600.0 / maxf(zoom * zoom, 0.01)
	if c.get("playable", false) or c.get("prestige", 0) >= 60:
		min_area *= 0.2
	elif c.get("prestige", 0) >= 30:
		min_area *= 0.55
	return c.area >= min_area

func _letter_spacing(width: float, name_len: int, size: float) -> float:
	if name_len <= 1:
		return 0.0
	var target = width * 0.3
	var natural = name_len * size
	var extra = (target - natural) / float(name_len - 1)
	return clampf(extra, 0.0, size * 0.6)

func _alpha(c: Dictionary) -> float:
	return 0.9 if (c.get("playable", false) or c.get("prestige", 0) >= 60) else 0.72


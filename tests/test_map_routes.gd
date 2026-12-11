extends SceneTree
## 地图修正③：全球贸易航线不得穿越陆地。
## 航线 = 内陆中心->最近海岸点（短接驳）+ 仅经水格的 A* 路径（粗粒度陆地掩膜）。
## 断言：水路顶点/密集采样点均在水格内；主要远洋航线顶点不落在任何陆地多边形内。

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const MapDecorations = preload("res://scripts/map/map_decorations.gd")

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func wrap_dx(a: float, b: float) -> float:
	var dx := b - a
	if dx > 180.0:
		dx -= 360.0
	elif dx < -180.0:
		dx += 360.0
	return dx

func geo_dist(a: Vector2, b: Vector2) -> float:
	var dx := wrap_dx(a.x, b.x)
	return sqrt(dx * dx + (b.y - a.y) * (b.y - a.y))

func polyline_len(pts: Array) -> float:
	var total := 0.0
	for i in range(pts.size() - 1):
		total += geo_dist(pts[i], pts[i + 1])
	return total

func in_land(layers, g: Vector2) -> bool:
	for rid in layers.region_geo_poly:
		var bb: Rect2 = layers.region_geo_bbox[rid]
		if not bb.has_point(g):
			continue
		var polys: Array = layers.region_geo_poly[rid]
		var holes: Dictionary = layers.region_geo_holes.get(rid, {})
		for pi in range(polys.size()):
			if not Geometry2D.is_point_in_polygon(g, polys[pi]):
				continue
			var in_hole := false
			for hp: PackedVector2Array in holes.get(pi, []):
				if Geometry2D.is_point_in_polygon(g, hp):
					in_hole = true
					break
			if not in_hole:
				return true
	return false

func _initialize() -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	var painter = MapPainter.new(null)
	var layers = painter.layers
	var dec = painter.decorations
	layers.sync_dynamic_world(sim)
	dec.ensure_water_grid(layers)

	# 1) 各大贸易伙伴：水路部分全部在水格内，密集采样不压陆
	var ocean_pids := ["GBR", "CHI", "BRZ", "JAP"]
	var all_pids := ["GBR", "CHI", "RUS", "BRZ", "JAP", "AUS"]
	for pid in all_pids:
		var route: Array = dec.trade_route_geo(layers, sim, pid)
		check(route.size() >= 2, "Route USA->%s has waypoints (%d)" % [pid, route.size()])
		if route.size() < 2:
			continue
		var water: Array = route.slice(1)
		var bad_cell := 0
		var bad_poly := 0
		for p in water:
			if not dec.is_water_geo(layers, p):
				bad_cell += 1
			if pid in ocean_pids and in_land(layers, p):
				bad_poly += 1
		check(bad_cell == 0, "USA->%s water waypoints all sit in water cells (%d off)" % [pid, bad_cell])
		if pid in ocean_pids:
			check(bad_poly == 0, "USA->%s water waypoints avoid land polygons (%d inside)" % [pid, bad_poly])
		var bad_sample := 0
		var samples := 0
		for i in range(water.size() - 1):
			var a: Vector2 = water[i]
			var b: Vector2 = water[i + 1]
			var dx := wrap_dx(a.x, b.x)
			var n := maxi(1, int(ceil(geo_dist(a, b) / 0.4)))
			for k in range(n + 1):
				var t := float(k) / float(n)
				var g := Vector2(wrapf(a.x + dx * t, -180.0, 180.0), lerpf(a.y, b.y, t))
				samples += 1
				if not dec.is_water_geo(layers, g):
					bad_sample += 1
		check(bad_sample == 0, "USA->%s dense samples stay in water (%d/%d off)" % [pid, bad_sample, samples])
		check(geo_dist(route[0], route[1]) <= 45.0, "USA->%s inland connector reaches nearest coast quickly (%.1f deg)" % [pid, geo_dist(route[0], route[1])])

	# 2) 苏伊士运河：开凿后地中海->印度水路显著缩短，且全程水格
	var egy = Simulation.new()
	egy.reset("EGY")
	var r_closed: Array = dec.trade_route_geo(layers, egy, "BIC")
	var l_closed := polyline_len(r_closed)
	egy.completed_decisions.append("build_suez")
	var r_open: Array = dec.trade_route_geo(layers, egy, "BIC")
	var l_open := polyline_len(r_open)
	check(r_closed.size() >= 2 and r_open.size() >= 2, "EGY->BIC routes exist closed/open")
	check(l_open < l_closed * 0.85, "Suez Canal shortens EGY->BIC water route (%.1f -> %.1f deg)" % [l_closed, l_open])
	var open_bad := 0
	for p in r_open.slice(1):
		if not dec.is_water_geo(layers, p, true, false):
			open_bad += 1
	check(open_bad == 0, "Suez-open route stays in water cells incl. canal corridor (%d off)" % open_bad)

	# 3) 缓存：重复命中；几何修订（geometry_revision）变化后失效
	# （水网格是纯几何缓存：国名/政体/归属变化不再触发重扫，仅几何分割才失效）
	var c1: Array = dec.trade_route_geo(layers, sim, "GBR")
	var c2: Array = dec.trade_route_geo(layers, sim, "GBR")
	check(c1 == c2 and not dec._water_route_cache.is_empty(), "Repeated route query hits the path cache")
	layers.geometry_revision += 1
	dec.ensure_water_grid(layers)
	check(dec._water_route_cache.is_empty(), "Geometry revision bump invalidates cached water routes")

	# 4) 海运干线（trunk）同样只走水格
	for edge in [["channel", "north_sea"], ["nyc", "mid_atl"], ["hawaii", "yokohama"]]:
		var tp: Array = dec.sea_trunk_geo(layers, edge[0], edge[1], false, false)
		var tbad := 0
		for p in tp:
			if not dec.is_water_geo(layers, p):
				tbad += 1
		check(tp.size() >= 2 and tbad == 0, "Sea trunk %s->%s follows water only (%d pts, %d off)" % [edge[0], edge[1], tp.size(), tbad])

	# 5) 旧版 _route_waypoints 保留（test_empire_and_trade 依赖其节点数语义）
	var leg_closed: Array = dec._route_waypoints("med_mid", "bombay", Vector2(14.0, 36.2), Vector2(72.0, 18.5), false, false)
	var leg_suez: Array = dec._route_waypoints("med_mid", "bombay", Vector2(14.0, 36.2), Vector2(72.0, 18.5), true, false)
	check(leg_closed.size() > leg_suez.size(), "Legacy sea-node waypoint API preserved for empire/trade tests")

	print("MAP ROUTE TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
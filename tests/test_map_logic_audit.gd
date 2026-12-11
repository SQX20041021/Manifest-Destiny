extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const MapLayers = preload("res://scripts/map/map_layers.gd")

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func signed_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	return area * 0.5


func triangles_area(tris: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(0, tris.size(), 3):
		area += absf((tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i])) * 0.5
	return area


func triangles_avoid_holes(tris: PackedVector2Array, holes: Array) -> bool:
	for i in range(0, tris.size(), 3):
		var tri := PackedVector2Array([tris[i], tris[i + 1], tris[i + 2]])
		for hole: PackedVector2Array in holes:
			var overlap := Geometry2D.intersect_polygons(tri, hole)
			for piece: PackedVector2Array in overlap:
				if absf(signed_area(piece)) > 0.0001:
					return false
	return true


func check_triangulation(layers, outer: PackedVector2Array, holes: Array, expected_area: float, description: String) -> void:
	var tris := PackedVector2Array()
	layers._append_triangulated(outer, holes, tris)
	check(tris.size() % 3 == 0 and not tris.is_empty(), description + ": emits complete triangles")
	check(absf(triangles_area(tris) - expected_area) <= maxf(0.001, expected_area * 0.000001), description + ": conserves exact area (%.6f vs %.6f)" % [triangles_area(tris), expected_area])
	check(triangles_avoid_holes(tris, holes), description + ": has no positive-area overlap with holes")


func _initialize() -> void:
	var layers := MapLayers.new()
	var square := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	var lake := PackedVector2Array([Vector2(4, 4), Vector2(6, 4), Vector2(6, 6), Vector2(4, 6)])
	check_triangulation(layers, square, [lake], 96.0, "Single lake hole")

	var concave := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(20, 8), Vector2(8, 8), Vector2(8, 20), Vector2(0, 20)])
	var holes := [
		PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(6, 6), Vector2(2, 6)]),
		PackedVector2Array([Vector2(12, 2), Vector2(12, 6), Vector2(16, 6), Vector2(16, 2)]),
		PackedVector2Array([Vector2(2, 12), Vector2(6, 12), Vector2(6, 16), Vector2(2, 16)]),
	]
	check_triangulation(layers, concave, holes, 208.0, "Concave outer with multiple mixed-winding holes")

	var reversed_outer := PackedVector2Array([Vector2(0, 0), Vector2(0, 10), Vector2(10, 10), Vector2(10, 0)])
	var reversed_lake := PackedVector2Array([Vector2(4, 4), Vector2(4, 6), Vector2(6, 6), Vector2(6, 4)])
	check_triangulation(layers, reversed_outer, [reversed_lake], 96.0, "Clockwise outer and counterclockwise hole")

	var touching_lake := PackedVector2Array([Vector2(0, 4), Vector2(0, 8), Vector2(4, 8), Vector2(4, 4)])
	check_triangulation(layers, square, [touching_lake], 84.0, "Lake tangent to outer edge")

	var crossing_lake := PackedVector2Array([Vector2(8, 4), Vector2(12, 4), Vector2(12, 6), Vector2(8, 6)])
	check_triangulation(layers, square, [crossing_lake], 96.0, "Lake crossing outer boundary")

	var cutting_lake := PackedVector2Array([Vector2(-1, 4), Vector2(11, 4), Vector2(11, 6), Vector2(-1, 6)])
	check_triangulation(layers, square, [cutting_lake], 80.0, "Lake cutting outer into disconnected components")

	var dirty_outer := PackedVector2Array([Vector2(0, 0), Vector2(0, 0), Vector2(5, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10), Vector2(0, 0)])
	var dirty_lake := PackedVector2Array([Vector2(4, 4), Vector2(6, 4), Vector2(6, 4), Vector2(6, 6), Vector2(4, 6), Vector2(4, 4)])
	check_triangulation(layers, dirty_outer, [dirty_lake], 96.0, "Repeated and collinear ring vertices are cleaned")

	var bowtie_lakes := [
		PackedVector2Array([Vector2(2, 2), Vector2(5, 5), Vector2(2, 5)]),
		PackedVector2Array([Vector2(5, 5), Vector2(8, 5), Vector2(8, 8)]),
	]
	check_triangulation(layers, square, bowtie_lakes, 91.0, "Two lakes touching at a shared vertex conserve exact area")

	var vertex_touch_lake := PackedVector2Array([Vector2(0, 5), Vector2(3, 3), Vector2(3, 7)])
	check_triangulation(layers, square, [vertex_touch_lake], 94.0, "Lake touching outer ring at a single vertex")

	var touching_chain := [
		PackedVector2Array([Vector2(0, 5), Vector2(3, 3), Vector2(3, 7)]),
		PackedVector2Array([Vector2(3, 3), Vector2(6, 2), Vector2(6, 5)]),
	]
	check_triangulation(layers, square, touching_chain, 89.5, "Chained lakes touching outer vertex and each other")

	var game = load("res://scripts/main.gd").new()
	game.sim = Simulation.new()
	game.sim.reset("USA")
	game.atlas = MapPainter.new(null)
	var world_layers = game.atlas.layers
	var bad_world_tris := 0
	var lake_regions_checked := 0
	for region in world_layers.regions:
		var rid: String = str(region.id)
		var btris: PackedVector2Array = world_layers.region_base_tris.get(rid, PackedVector2Array())
		if btris.is_empty() or (btris.size() % 3 != 0):
			bad_world_tris += 1
			continue
		if world_layers.region_base_holes.has(rid):
			lake_regions_checked += 1
	check(world_layers.regions.size() == 1198 and bad_world_tris == 0 and lake_regions_checked > 0, "All %d world regions and %d lake-hole regions triangulate cleanly (bad=%d)" % [world_layers.regions.size(), lake_regions_checked, bad_world_tris])
	game.sim.colonies["STATE_TEST"] = 25.0
	game.sim.colony_states["STATE_TEST"] = {
		"total_provinces": 4, "claimed_provinces": 1, "tile_progress": 0.0,
		"origin": [0.0, 0.0], "owner_cid": "USA", "paused_interest": false,
	}
	var progress_sig: String = game._map_sig()
	game.sim.colony_states["STATE_TEST"]["tile_progress"] = 10.0
	check(game._map_sig() != progress_sig, "Main map signature tracks colonial tile progress")
	progress_sig = game._map_sig()
	game.sim.colony_states["STATE_TEST"]["paused_interest"] = true
	check(game._map_sig() != progress_sig, "Main map signature tracks colonial pause state")
	var ai_rid := ""
	var ai_cnt := 14
	for candidate in game.sim.regions_meta:
		var cnt_c := DiplomacyEngine.colony_province_count(game.sim.regions_meta[candidate])
		if cnt_c == 14:
			ai_rid = str(candidate)
			ai_cnt = cnt_c
			break
	if ai_rid == "":
		for candidate in game.sim.regions_meta:
			var cnt_c := DiplomacyEngine.colony_province_count(game.sim.regions_meta[candidate])
			if cnt_c >= 14:
				ai_rid = str(candidate)
				ai_cnt = cnt_c
				break
	check(ai_rid != "", "Found fine-tile region for AI texture signature boundary")
	if ai_rid != "":
		var b_pct: float = 200.0 / float(ai_cnt)
		game.sim.ai_ledgers["GBR"] = {"diplo": {"colonies": {ai_rid: b_pct - 0.1}}}
		var ai_sig: String = game.sim.colony_texture_signature()
		game.sim.ai_ledgers["GBR"]["diplo"]["colonies"][ai_rid] = b_pct + 0.1
		check(game.sim.colony_texture_signature() != ai_sig, "AI texture signature tracks claimed-cell boundaries")
	game.atlas.hover_country = "GBR"
	game._notification(game.NOTIFICATION_WM_MOUSE_EXIT)
	check(game.atlas.hover_country == "", "Leaving the window clears country hover highlight")
	game.free()

	var stale_sim := Simulation.new()
	stale_sim.reset("USA")
	stale_sim.enact_law_immediate("colonization")
	var owned_rid: String = str(stale_sim.capital_region())
	stale_sim.colonies[owned_rid] = 50.0
	stale_sim.colony_states[owned_rid] = {
		"total_provinces": 4, "claimed_provinces": 1, "tile_progress": 0.0,
		"origin": [0.0, 0.0], "owner_cid": "USA",
	}
	DiplomacyEngine.tick_colonies(stale_sim, 1.0)
	check(not stale_sim.colonies.has(owned_rid) and not stale_sim.colony_states.has(owned_rid), "Colonization discards stale claims on non-colonizable legal owners")

	print("MAP LOGIC AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")


class TestHost extends Control:
	var sim

	func _init(p_sim) -> void:
		sim = p_sim


var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("run")


func frame() -> void:
	await process_frame
	await process_frame


func route_length(points: Array) -> float:
	var total := 0.0
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var dx: float = wrapf(b.x - a.x, -180.0, 180.0)
		total += sqrt(dx * dx + (b.y - a.y) * (b.y - a.y))
	return total


func run() -> void:
	var route_sim := Simulation.new()
	route_sim.reset("USA")
	var painter = MapPainter.new(null)
	var layers = painter.layers
	layers.sync_dynamic_world(route_sim)
	var decorations = painter.decorations
	decorations.ensure_water_grid(layers)
	var egy := Simulation.new()
	egy.reset("EGY")
	var closed_route: Array = decorations.trade_route_geo(layers, egy, "BIC")
	egy.completed_decisions.append("build_suez")
	var open_route: Array = decorations.trade_route_geo(layers, egy, "BIC")
	check(route_length(open_route) < route_length(closed_route) * 0.85, "Suez Canal shortens the Egypt-to-India water route")
	check(not decorations._canal_open(Vector2(28.0, 10.0), true, false), "Suez corridor does not open unrelated inland Africa")
	var land_samples := 0
	for i in range(1, open_route.size() - 1):
		var a: Vector2 = open_route[i]
		var b: Vector2 = open_route[i + 1]
		var dx: float = wrapf(b.x - a.x, -180.0, 180.0)
		var steps: int = maxi(1, int(ceil(sqrt(dx * dx + (b.y - a.y) * (b.y - a.y)) / 0.05)))
		for k in range(steps + 1):
			var t: float = float(k) / float(steps)
			var point := Vector2(wrapf(a.x + dx * t, -180.0, 180.0), lerpf(a.y, b.y, t))
			if decorations._geo_in_land(point) and not decorations._canal_open(point, true, false):
				land_samples += 1
	check(land_samples == 0, "Suez route does not cross land outside the narrow canal corridor (%d samples)" % land_samples)

	var panama_closed: Array = decorations.sea_trunk_geo(layers, "carib", "valparaiso", false, false)
	var panama_open: Array = decorations.sea_trunk_geo(layers, "carib", "valparaiso", false, true)
	check(route_length(panama_open) < route_length(panama_closed) * 0.85, "Panama Canal shortens the Caribbean-to-Pacific route")
	var panama_land_samples := 0
	for i in range(panama_open.size() - 1):
		var a: Vector2 = panama_open[i]
		var b: Vector2 = panama_open[i + 1]
		var dx: float = wrapf(b.x - a.x, -180.0, 180.0)
		var steps: int = maxi(1, int(ceil(sqrt(dx * dx + (b.y - a.y) * (b.y - a.y)) / 0.05)))
		for k in range(steps + 1):
			var t: float = float(k) / float(steps)
			var point := Vector2(wrapf(a.x + dx * t, -180.0, 180.0), lerpf(a.y, b.y, t))
			if decorations._geo_in_land(point) and not decorations._canal_open(point, false, true):
				panama_land_samples += 1
	check(panama_land_samples == 0, "Panama route does not cross land outside the narrow canal corridor (%d samples)" % panama_land_samples)

	var prop_sim := Simulation.new()
	prop_sim.reset("USA")
	prop_sim.trade_partners = [{"cid": "GBR", "dir": "export", "value": 100.0}, {"cid": "FRA", "dir": "import", "value": 80.0}]
	var host := TestHost.new(prop_sim)
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var prop_painter = MapPainter.new(host)
	prop_painter.layer = "trade"
	prop_painter.zoom = 1.0
	await frame()
	prop_painter.sync_stage()
	var signature_before: String = prop_painter._prop_sig
	prop_sim.trade_partners = [{"cid": "PRU", "dir": "export", "value": 100.0}, {"cid": "RUS", "dir": "import", "value": 80.0}]
	prop_painter.sync_stage()
	check(prop_painter._prop_sig != signature_before, "Trade prop signature changes when partner IDs change at equal count")

	print("Map regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const UITheme = preload("res://scripts/ui/theme.gd")

class CountingSimulation:
	extends "res://scripts/simulation.gd"
	var observer_calls: int = 0
	var recalculate_calls: int = 0
	func tick_observer_ai() -> void:
		observer_calls += 1
		super.tick_observer_ai()
	func recalculate(update_shortage: bool = false, force_world_ranks: bool = true) -> void:
		recalculate_calls += 1
		super.recalculate(update_shortage, force_world_ranks)
	func save_game(path: String = "user://campaign.json", skip_validation: bool = false) -> bool:
		return true
	func save_game_async(path: String = "user://autosave.json", skip_validation: bool = true) -> bool:
		return true

class SimHost:
	extends Control
	var sim
	var right_panel_open: bool = true

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var controller = load("res://scripts/main.gd").new()
	controller.sim = CountingSimulation.new()
	controller.sim.reset("USA")
	controller.sim.week = 12
	controller.sim.day = 83
	controller.sim.observer_mode = true
	controller.observer_mode = true
	controller.modal = ""
	controller.paused = true
	controller._step_day()
	check(controller.sim.week == 13, "Weekly settlement advances to the quarter boundary")
	check(controller.sim.observer_calls == 1, "Weekly settlement runs observer AI exactly once (got %d)" % controller.sim.observer_calls)
	controller.free()

	var pm_sim := CountingSimulation.new()
	pm_sim.reset("USA")
	pm_sim.unlock_tech_with_prereqs("mechanization")
	pm_sim.recalculate_calls = 0
	pm_sim._obs_tick_pms()
	var queued_steam_refits := 0
	for q_it in pm_sim.queue:
		if str(q_it.get("kind", "build")) == "refit" and str(q_it.get("target_pm", "")) == "steam":
			queued_steam_refits += 1
	check(queued_steam_refits > 0, "Observer quarterly PM sweep queues refits for eligible buildings")
	check(pm_sim.recalculate_calls == 1, "Observer PM sweep batches economic recalculation (got %d)" % pm_sim.recalculate_calls)

	var sim := Simulation.new()
	sim.reset("USA")
	var host := SimHost.new()
	host.sim = sim
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var painter := MapPainter.new(host, UITheme.new())
	painter.layer = "political"
	painter.zoom = 18.5
	painter.pan = Vector2.ZERO
	painter.sync_stage()
	await process_frame
	painter.sync_stage()
	await process_frame
	var dio = painter.diorama
	var visual_sig: String = str(dio._props_sig)
	var border_sig: String = str(dio._border_own_sig)
	var political_sig: String = str(dio._pol_sig)
	var coastal_count: int = dio._coastal_waves.size() + dio._coastal_sprays.size() + dio._coastal_gulls.size() + dio._coastal_sparkles.size()
	check(visual_sig != "", "Active diorama builds its static world once")
	sim.world_state_rev += 7
	sim.topology_rev += 3
	painter.sync_stage()
	check(str(dio._props_sig) == visual_sig, "Non-visual revision bumps do not rebuild the static 3D world")
	check(str(dio._border_own_sig) == border_sig, "Non-visual revision bumps do not rebuild ownership borders")
	check(str(dio._pol_sig) == political_sig, "Non-visual revision bumps do not repaint the political texture")
	sim.buildings["STATE_NEW_YORK"]["textile"] = int(sim.buildings["STATE_NEW_YORK"].get("textile", 0)) + 1
	sim.topology_rev += 1
	painter.sync_stage()
	check(str(dio._props_sig) != visual_sig, "Real building-level changes still invalidate the static 3D world")
	check(dio._coastal_waves.size() + dio._coastal_sprays.size() + dio._coastal_gulls.size() + dio._coastal_sparkles.size() == coastal_count, "Rebuilding dynamic geometry does not accumulate coastal effects")

	var political_before_geometry: String = str(dio._pol_sig)
	painter.layers.geometry_revision += 1
	sim.world_state_rev += 1
	painter.sync_stage()
	check(str(dio._pol_sig) != political_before_geometry, "Geometry-only changes invalidate the 3D political texture")
	var border_topo_sig: String = str(dio._border_topo_sig)
	painter.layers.geometry_revision += 1
	dio._build_border_topology(painter.layers)
	check(str(dio._border_topo_sig) != border_topo_sig, "Geometry-only changes invalidate draped border topology")

	sim.countries["MEX"]["subject_of"] = "USA"
	sim.countries["MEX"]["subject_type"] = "vassal"
	sim.subject_autonomy["MEX"] = 3
	sim.world_state_rev += 1
	painter.sync_stage()
	var subject_political_sig: String = str(dio._pol_sig)
	sim.subject_autonomy["MEX"] = 0
	sim.world_state_rev += 1
	painter.sync_stage()
	check(str(dio._pol_sig) != subject_political_sig, "Subject autonomy changes invalidate the 3D political texture")
	var population_sig: String = str(dio._props_sig)
	sim.region_pops["STATE_NEW_YORK"]["pop_m"] = float(sim.region_pops["STATE_NEW_YORK"].get("pop_m", 0.1)) + 0.2
	sim.topology_rev += 1
	painter.sync_stage()
	check(str(dio._props_sig) != population_sig, "Visible population changes invalidate cached city geometry")
	sim.colonies["STATE_TEST"] = 25.0
	sim.colony_states["STATE_TEST"] = {"total_provinces": 4, "claimed_provinces": 1, "tile_progress": 0.0, "paused_interest": false}
	painter.sync_stage()
	var colony_political_sig: String = str(dio._pol_sig)
	sim.colony_states["STATE_TEST"]["tile_progress"] = 10.0
	painter.sync_stage()
	check(str(dio._pol_sig) == colony_political_sig, "Continuous tile progress does not repaint the 3D political texture")
	sim.colony_states["STATE_TEST"]["paused_interest"] = true
	painter.sync_stage()
	check(str(dio._pol_sig) != colony_political_sig, "Colonial pause state still invalidates the 3D political texture")
	host.free()
	print("PERIODIC STALL TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

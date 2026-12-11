extends SceneTree
## Verifies all 6 imported 3D military GLB models, shader loading, MultiMesh wiring,
## combined-arms corps & naval fleet spawning, tier upgrades, and battlefront smoke emitters.

const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const Map3DDiorama = preload("res://scripts/map/map_3d_diorama.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")
const UITheme = preload("res://scripts/ui/theme.gd")

class SimHost:
	extends Control
	var sim
	var right_panel_open: bool = false

var checks := 0
var failures: Array[String] = []

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)
		print("FAIL: ", msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# 1. Verify all 10 GLB files (8 military + 2 trade ships) exist on disk and are recognized by Godot ResourceLoader
	for k in Map3DDiorama.UNIT_MESH_KEYS:
		var path: String = str(Map3DDiorama.UNIT_GLB_PATHS[k])
		check(FileAccess.file_exists(ProjectSettings.globalize_path(path)), "GLB exists on disk: %s" % path)
		check(ResourceLoader.exists(path), "Godot ResourceLoader recognizes imported GLB: %s" % path)
	for sk in Map3DDiorama.TRADE_SHIP_GLB_PATHS.keys():
		var spath: String = str(Map3DDiorama.TRADE_SHIP_GLB_PATHS[sk])
		check(FileAccess.file_exists(ProjectSettings.globalize_path(spath)), "Trade ship GLB exists on disk: %s" % spath)
		check(ResourceLoader.exists(spath), "Godot ResourceLoader recognizes trade ship GLB: %s" % spath)

	# 2. Boot real Simulation + MapPainter + 3D Diorama
	var sim = Simulation.new()
	sim.reset("GBR")
	var host := SimHost.new()
	host.sim = sim
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var painter = MapPainter.new(host, UITheme.new())
	painter.layer = "political"

	var loaded_keys: Array = painter.diorama.loaded_unit_model_keys()
	check(loaded_keys.size() == Map3DDiorama.UNIT_MESH_KEYS.size(), "All %d military/naval GLB models loaded into Map3DDiorama (got %d: %s)" % [Map3DDiorama.UNIT_MESH_KEYS.size(), loaded_keys.size(), str(loaded_keys)])
	var loaded_trade: Array = painter.diorama.loaded_trade_ship_model_keys()
	check(loaded_trade.size() == Map3DDiorama.TRADE_SHIP_GLB_PATHS.size(), "All %d trade ship GLB models loaded into Map3DDiorama (got %d: %s)" % [Map3DDiorama.TRADE_SHIP_GLB_PATHS.size(), loaded_trade.size(), str(loaded_trade)])
	var all_glb_keys: Array = []
	all_glb_keys.append_array(Map3DDiorama.UNIT_MESH_KEYS)
	for sk2 in Map3DDiorama.TRADE_SHIP_GLB_PATHS.keys():
		all_glb_keys.append(str(sk2))
	for k in all_glb_keys:
		var m: Mesh = painter.diorama._meshes.get(k)
		check(m != null and m.get_surface_count() > 0, "Loaded mesh '%s' has valid geometry surfaces" % k)
		if m != null and m.get_surface_count() > 0:
			var arrs := m.surface_get_arrays(0)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var cols = arrs[Mesh.ARRAY_COLOR]
			var uvs = arrs[Mesh.ARRAY_TEX_UV]
			check(verts.size() >= 1000, "Mesh '%s' has high-detail sculpted vertices (%d)" % [k, verts.size()])
			check(cols != null and cols.size() == verts.size(), "Mesh '%s' preserves linear vertex colors" % k)
			check(uvs != null and uvs.size() == verts.size(), "Mesh '%s' preserves material/tint UVs" % k)

	check(painter.diorama._mat_unit is ShaderMaterial, "Custom 3D military PBR shader loaded on diorama")

	# 3. Focus camera onto London / English Channel at 3D diorama zoom (zoom = 24)
	var cap_rid: String = sim.capital_region()
	var cap_meta: Dictionary = sim.regions_meta.get(cap_rid, {})
	var cap_c: Array = cap_meta.get("center", [-0.1, 51.5])
	var cap_base: Vector2 = MapCamera.geo_to_base(Vector2(float(cap_c[0]), float(cap_c[1])))
	painter.zoom = 24.0
	painter.pan = (MapCamera.CENTER - cap_base) * painter.zoom
	painter.sync_stage()
	painter.diorama.step(0.05)

	var counts: Dictionary = painter.diorama.unit_instance_counts()
	check(int(counts.get("unit_infantry_line", 0)) >= 1, "3D Line Infantry models visible near London (got %d)" % int(counts.get("unit_infantry_line", 0)))
	check(int(counts.get("unit_artillery", 0)) >= 1, "3D Artillery Battery models visible near London (got %d)" % int(counts.get("unit_artillery", 0)))
	check(int(counts.get("unit_cavalry", 0)) >= 1, "3D Cavalry Squadron models visible near London (got %d)" % int(counts.get("unit_cavalry", 0)))
	var ships_vis: int = int(counts.get("unit_warship_frigate", 0)) + int(counts.get("unit_warship_ironclad", 0))
	check(ships_vis >= 1, "3D Warship models visible in English Channel (got %d)" % ships_vis)

	# 4. Upgrade infantry to Tier 3 (Trench Infantry) and ironclads, re-sync and verify automatic model upgrade
	sim.armies[0]["unit_tiers"]["infantry"] = 3
	sim.fleets[0]["units"]["ironclads"] = 12
	sim.world_state_rev += 1
	painter.sync_stage()
	painter.diorama.step(0.05)
	var counts2: Dictionary = painter.diorama.unit_instance_counts()
	check(int(counts2.get("unit_infantry_trench", 0)) >= 1, "Tier 3 infantry switches cleanly to Trench Infantry 3D model (got %d)" % int(counts2.get("unit_infantry_trench", 0)))
	check(int(counts2.get("unit_warship_ironclad", 0)) >= 1, "Fleet with ironclads spawns Ironclad Battleship 3D model (got %d)" % int(counts2.get("unit_warship_ironclad", 0)))

	# 4b. Unlock Dreadnoughts tech -> flagship upgrades cleanly to 3D Dreadnought Battleship
	sim.completed_tech.append("dreadnoughts")
	sim.world_state_rev += 1
	painter.sync_stage()
	painter.diorama.step(0.05)
	var counts3: Dictionary = painter.diorama.unit_instance_counts()
	check(int(counts3.get("unit_warship_dreadnought", 0)) >= 1, "Dreadnoughts tech upgrades capital flagship to 3D Dreadnought model (got %d)" % int(counts3.get("unit_warship_dreadnought", 0)))
	var clip_mm: MultiMesh = painter.diorama._mm_nodes["fx_ship"].multimesh
	var stm_mm: MultiMesh = painter.diorama._mm_nodes["fx_ship_steamer"].multimesh
	check(clip_mm.instance_count > 0 and stm_mm.instance_count > 0, "Ocean trade lanes initialize both 3D Clipper and 3D Steamer MultiMeshes")
	check(clip_mm.visible_instance_count + stm_mm.visible_instance_count >= 1, "Sculpted 3D trade ships actively cruise visible Atlantic/Channel shipping lanes (clippers=%d, steamers=%d)" % [clip_mm.visible_instance_count, stm_mm.visible_instance_count])

	# 5. Start a real war and verify opposing frontline formations & battlefield gunsmoke emitters
	sim.start_play("FRA", "STATE_NORMANDY", "conquer")
	sim.conflict.state["phase"] = "war"
	sim.world_state_rev += 1
	painter.sync_stage()
	painter.diorama.step(0.05)
	check(painter.diorama._unit_smoke_pts.size() >= 1, "Active war emits 3D battlefield/warship smoke plumes (got %d)" % painter.diorama._unit_smoke_pts.size())

	# 6. Verify Victoria 3 coastal landmarks (lighthouses + watchtowers) & seasonal winter snow shader sync
	check(painter.diorama._meshes.has("prop_lighthouse") and painter.diorama._meshes["prop_lighthouse"] != null, "Sculpted 3D coastal lighthouse mesh is built")
	check(painter.diorama._meshes.has("prop_coastal_tower") and painter.diorama._meshes["prop_coastal_tower"] != null, "Sculpted 3D coastal watchtower mesh is built")
	var lh_total := int(painter.diorama._mm_nodes["prop_lighthouse"].multimesh.instance_count)
	for cmmi in painter.diorama._mm_chunks.get("prop_lighthouse", []):
		lh_total += int((cmmi as MultiMeshInstance3D).multimesh.instance_count)
	var ct_total := int(painter.diorama._mm_nodes["prop_coastal_tower"].multimesh.instance_count)
	for cmmi in painter.diorama._mm_chunks.get("prop_coastal_tower", []):
		ct_total += int((cmmi as MultiMeshInstance3D).multimesh.instance_count)
	check(lh_total > 0 and ct_total > 0, "Coastal headlands populate 3D lighthouses (%d) and watchtowers (%d)" % [lh_total, ct_total])

	# Verify hemisphere-aware seasonal winter uniform flips cleanly between Northern Jan (+1) and Southern Jul (-1) across all 4 shaders
	sim.week = 0
	painter.sync_stage()
	var sw_jan_t: float = float(painter.diorama._terrain_core_mat.get_shader_parameter("season_winter"))
	var sw_jan_f: float = float(painter.diorama._mat_foliage.get_shader_parameter("season_winter"))
	var sw_jan_b: float = float((painter.diorama._mat_prop as ShaderMaterial).get_shader_parameter("season_winter"))
	check(sw_jan_t > 0.95 and sw_jan_f > 0.95 and sw_jan_b > 0.95, "January week 0 drives peak Northern winter snow across terrain/foliage/building shaders (got %.2f/%.2f/%.2f)" % [sw_jan_t, sw_jan_f, sw_jan_b])
	if painter.diorama._river_mat != null:
		var sw_jan_r: float = float(painter.diorama._river_mat.get_shader_parameter("season_winter"))
		check(sw_jan_r > 0.95, "January week 0 drives icy winter river shader uniform (got %.2f)" % sw_jan_r)
	sim.week = 26
	painter.sync_stage()
	var sw_jul_t: float = float(painter.diorama._terrain_core_mat.get_shader_parameter("season_winter"))
	var sw_jul_f: float = float(painter.diorama._mat_foliage.get_shader_parameter("season_winter"))
	check(sw_jul_t < -0.95 and sw_jul_f < -0.95, "July week 26 flips seasonal snow cleanly to Southern winter / Northern summer (got %.2f/%.2f)" % [sw_jul_t, sw_jul_f])

	host.free()
	print("3D UNIT MODEL TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Real-gameplay pan benchmark for the 3D diorama (Phase 2 baseline).
## Unlike capture_3d_stage0.gd's synced-frame loop (which force-syncs every frame),
## this drives the camera exactly like a player drag: atlas.pan_by() + the game's own
## _process/atlas.step() path, then measures wall-frame intervals over process_frame.
## Run (windowed, Forward+): .tools\Godot_v4.5.1-stable_win64_console.exe --path . -s tests/bench_3d_pan.gd

var _game = null

func _initialize() -> void:
	call_deferred("run")

func frame(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func focus(pt: Vector2, zoom: float) -> void:
	_game.atlas._sync_camera()
	_game.atlas.camera.focus_point(pt, zoom)
	_game.atlas.camera.snap_smooth()
	_game.atlas._pull_camera()
	_game.atlas.sync_stage()
	_game.atlas.step(0.25, true)

func bench(label: String, pt: Vector2, zoom: float, panning: bool) -> void:
	focus(pt, zoom)
	# Warmup: let shader compiles / chunk loads settle.
	for i in range(20):
		if panning:
			_game.atlas.pan_by(Vector2(14.0, 0.0))
		await process_frame
	await RenderingServer.frame_post_draw
	var frames := 90
	var t0 := Time.get_ticks_msec()
	for i in range(frames):
		if panning:
			_game.atlas.pan_by(Vector2(14.0, 3.0 if (i / 30) % 2 == 0 else -3.0))
		await process_frame
	var elapsed_ms := float(Time.get_ticks_msec() - t0)
	var avg_ms := elapsed_ms / float(frames)
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var tex_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	print("BENCH ", label, " zoom=", zoom, " panning=", panning,
		" avg_frame_ms=", snappedf(avg_ms, 0.02), " (~", snappedf(1000.0 / maxf(avg_ms, 0.01), 0.1), " fps wall)",
		" TIME_FPS=", snappedf(fps, 0.1), " process_ms=", snappedf(proc_ms, 0.02),
		" draws=", draws, " prims=", prims, " texMB=", snappedf(tex_mb, 0.1))

func run() -> void:
	root.size = Vector2i(1600, 1000)
	_game = load("res://main.tscn").instantiate()
	root.add_child(_game)
	await frame(3)
	_game.start_country("GBR")
	await frame(4)
	var london := Vector2(-0.1414, 43.3507)
	for z in [12.0, 48.0, 96.0]:
		await bench("london-pan", london, z, true)
	await bench("london-static", london, 96.0, false)
	await bench("london-static", london, 48.0, false)

	# --- Function-level timing at z48 (called directly; side effects are bench-only) ---
	focus(london, 48.0)
	await frame(4)
	var dio0 = _game.atlas.diorama
	var n_rep := 30
	var t_pan := Time.get_ticks_usec()
	for i in range(n_rep):
		_game.atlas.pan_by(Vector2(14.0, 0.0))
	print("SECTION pan_by_ms=", snappedf(float(Time.get_ticks_usec() - t_pan) / 1000.0 / n_rep, 0.02))
	var t_atlas_step := Time.get_ticks_usec()
	for i in range(n_rep):
		_game.atlas.step(0.016, true)
	print("SECTION atlas_step_ms=", snappedf(float(Time.get_ticks_usec() - t_atlas_step) / 1000.0 / n_rep, 0.02))
	var t_dio_step := Time.get_ticks_usec()
	for i in range(n_rep):
		dio0.step(0.016)
	print("SECTION diorama_step_ms=", snappedf(float(Time.get_ticks_usec() - t_dio_step) / 1000.0 / n_rep, 0.02))
	var t_sync := Time.get_ticks_usec()
	for i in range(n_rep):
		_game.atlas.pan_by(Vector2(14.0, 0.0))
		_game.atlas.sync_stage()
	print("SECTION pan_by+sync_stage_ms=", snappedf(float(Time.get_ticks_usec() - t_sync) / 1000.0 / n_rep, 0.02))

	# --- Runtime A/B at z48 (toggles restored after each; production code untouched) ---
	var dio = _game.atlas.diorama
	var chunks: Dictionary = dio.get("_mm_chunks")
	var rect = dio.get("_diorama_rect")
	var light = dio.get("_light")
	var orig_post: Material = rect.material if rect != null else null
	var forest_keys := ["prop_pine", "prop_broadleaf", "prop_palm", "prop_pine_lod1", "prop_broadleaf_lod1", "prop_palm_lod1"]

	await bench("ab-baseline", london, 48.0, true)

	for fk in forest_keys:
		for cmmi in chunks.get(fk, []):
			(cmmi as Node3D).visible = false
	await bench("ab-noforest", london, 48.0, true)
	for fk in forest_keys:
		for cmmi in chunks.get(fk, []):
			(cmmi as Node3D).visible = true

	if rect != null:
		rect.material = null
	await bench("ab-nopost", london, 48.0, true)
	if rect != null:
		rect.material = orig_post

	# True shadow A/B: light.shadow_enabled is reset by sync() every frame, so instead
	# turn off shadow casting on terrain + all prop chunks (sync only re-toggles the
	# detail list when its cached flag flips, so this persists at fixed zoom).
	var terr_inner = dio.get("_terrain_inner")
	var cast_nodes: Array = []
	for key_v in chunks.keys():
		for cmmi_v in chunks[key_v]:
			cast_nodes.append(cmmi_v)
	if terr_inner != null:
		cast_nodes.append(terr_inner)
	for cn in cast_nodes:
		(cn as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await bench("ab-nocasting", london, 48.0, true)
	for cn in cast_nodes:
		(cn as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	await bench("ab-baseline-restored", london, 48.0, true)

	# --- Quality tier A/B at z48 (Phase 3) ---
	for qt in [0, 1, 2]:
		dio.set_quality_tier(qt)
		await bench("tier%d" % qt, london, 48.0, true)
	dio.set_quality_tier(2)

	# --- Tree shadow-caster A/B at z48 High (Phase 5): LOD0 trees cast or not ---
	var tree_keys := ["prop_pine", "prop_broadleaf", "prop_palm"]
	for fk in tree_keys:
		for cmmi in chunks.get(fk, []):
			(cmmi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await bench("ab-notreecast", london, 48.0, true)
	for fk in tree_keys:
		for cmmi in chunks.get(fk, []):
			(cmmi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	await bench("ab-treecast-restored", london, 48.0, true)
	print("BENCH_DONE")
	quit(0)

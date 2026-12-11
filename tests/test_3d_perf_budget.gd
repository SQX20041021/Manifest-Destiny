extends SceneTree
## 3D diorama performance-budget regression gate (Phase 3).
## MUST run windowed (dummy/headless rendering reports zeroed counters):
##   .tools\Godot_v4.5.1-stable_win64_console.exe --path . -s tests/test_3d_perf_budget.gd
## Budgets are set from Stage-0/2 measurements at London z48 (tex 770MB, draws ~1037,
## prims ~5.65M static) with headroom; tighten them as optimizations land.

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func _initialize() -> void:
	call_deferred("run")

func frame(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func run() -> void:
	root.size = Vector2i(1600, 1000)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame(3)
	game.start_country("GBR")
	await frame(4)
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-0.1414, 43.3507), 48.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	for i in range(15):
		game.atlas.pan_by(Vector2(14.0, 0.0))
		await process_frame
	await RenderingServer.frame_post_draw

	var dio = game.atlas.diorama
	var vp = dio.get("_vp")
	var env = dio.get("_env")
	var light = dio.get("_light")

	var max_draws := 0
	var max_prims := 0
	for i in range(5):
		game.atlas.pan_by(Vector2(14.0, 0.0))
		await RenderingServer.frame_post_draw
		max_draws = maxi(max_draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		max_prims = maxi(max_prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	var tex_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	print("BUDGET_SAMPLE draws_max=", max_draws, " prims_max=", max_prims, " texMB=", snappedf(tex_mb, 0.1))
	check(max_draws > 0 and max_draws < 1300, "Draw calls under budget (got %d, budget 1300)" % max_draws)
	check(max_prims > 0 and max_prims < 7000000, "Primitives under budget (got %d, budget 7.0M)" % max_prims)
	check(tex_mb > 10.0 and tex_mb < 900.0, "Texture memory under budget (got %.0fMB, budget 900MB)" % tex_mb)

	# Quality tier API: Low must cut render scale + SSAO + shadows; High restores.
	dio.set_quality_tier(0)
	game.atlas.sync_stage()
	await frame(3)
	check(is_equal_approx(float(vp.scaling_3d_scale), 0.70), "Low tier render scale 0.70 (got %.3f)" % float(vp.scaling_3d_scale))
	check(env.ssao_enabled == false, "Low tier disables SSAO")
	check(light.shadow_enabled == false, "Low tier disables shadow casting light")
	dio.set_quality_tier(2)
	game.atlas.sync_stage()
	await frame(3)
	check(is_equal_approx(float(vp.scaling_3d_scale), 1.0), "High tier render scale 1.0 (got %.3f)" % float(vp.scaling_3d_scale))
	check(light.shadow_enabled == true, "High tier restores shadow casting light at z48")

	# Persistence (Phase 5): tier saved to user://settings.cfg and readable back.
	dio.set_quality_tier(1, true)
	var pref_cfg := ConfigFile.new()
	check(pref_cfg.load("user://settings.cfg") == OK and int(pref_cfg.get_value("graphics", "quality_tier", -1)) == 1,
		"Quality tier persists to settings.cfg")
	dio.set_quality_tier(2, true)

	# Menu UI: quality item exists and cycles the tier (Phase 4).
	game.open_modal("menu")
	await frame(6)
	var qbtn: Button = null
	var stack: Array = [game]
	while not stack.is_empty() and qbtn == null:
		var node_v = stack.pop_back()
		for child_v in node_v.get_children():
			stack.append(child_v)
			if child_v is Button and (child_v as Button).text.contains("地图画质"):
				qbtn = child_v
	check(qbtn != null, "Menu modal has quality tier item")
	if qbtn != null:
		qbtn.pressed.emit()
		await frame(4)
		check(int(dio.get("quality_tier")) == 0, "Menu quality item cycles High->Low (got %d)" % int(dio.get("quality_tier")))
	game.close_modal()
	dio.set_quality_tier(2, true)

	print("3D PERF BUDGET TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

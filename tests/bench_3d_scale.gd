extends SceneTree
## Short single-tier pan bench for render-scale experiments (Phase 2 perf hunt).
## Run: .tools\Godot_v4.5.1-stable_win64_console.exe --path . -s tests/bench_3d_scale.gd

var _game = null

func _initialize() -> void:
	call_deferred("run")

func frame(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func run() -> void:
	root.size = Vector2i(1600, 1000)
	_game = load("res://main.tscn").instantiate()
	root.add_child(_game)
	await frame(3)
	_game.start_country("GBR")
	await frame(4)
	_game.atlas._sync_camera()
	_game.atlas.camera.focus_point(Vector2(-0.1414, 43.3507), 48.0)
	_game.atlas.camera.snap_smooth()
	_game.atlas._pull_camera()
	_game.atlas.sync_stage()
	_game.atlas.step(0.25, true)
	for i in range(20):
		_game.atlas.pan_by(Vector2(14.0, 0.0))
		await process_frame
	await RenderingServer.frame_post_draw
	var vp = _game.atlas.diorama.get("_vp")
	var frames := 90
	var t0 := Time.get_ticks_msec()
	for i in range(frames):
		_game.atlas.pan_by(Vector2(14.0, 3.0 if (i / 30) % 2 == 0 else -3.0))
		await process_frame
	var avg_ms := float(Time.get_ticks_msec() - t0) / float(frames)
	print("SCALE_BENCH z48 scale3d=", vp.scaling_3d_scale if vp != null else -1.0,
		" avg_ms=", snappedf(avg_ms, 0.02), " fps=", snappedf(1000.0 / maxf(avg_ms, 0.01), 0.1),
		" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("SCALE_BENCH_DONE")
	quit(0)

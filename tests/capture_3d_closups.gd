extends SceneTree
## Fixed-viewpoint 3D closeup captures (v2) mirroring the test_ui.gd 61/62/63/64/67/68
## framings, for before/after comparison of the pitch/FOV/lighting/shader 3D-depth pass.
## Run (windowed, Forward+): Godot_v4.5.1-stable_win64_console.exe --path . -s tests/capture_3d_closups.gd

const MapCamera = preload("res://scripts/map/map_camera.gd")

func _initialize() -> void:
	call_deferred("run")

func frame(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func shot(game, name: String) -> void:
	await frame(3)
	await RenderingServer.frame_post_draw
	await frame(2)
	root.get_texture().get_image().save_png("res://build/screenshots/" + name + ".png")
	print("saved ", name)

func focus(game, pt: Vector2, zoom: float) -> void:
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(pt, zoom)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)

func run() -> void:
	for z in [5.6, 12.0, 20.0, 48.0, 135.0, 300.0]:
		print("PITCHFOV z=%.1f pitch=%.1f fov=%.1f" % [z, MapCamera.pitch_deg_for_zoom(z), MapCamera.fov_deg_for_zoom(z)])

	root.size = Vector2i(1600, 1000)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame(3)
	game.start_country("GBR")
	await frame(4)

	# London closeup (mirrors 61, zoom 12)
	focus(game, Vector2(-0.1414, 43.3507), 12.0)
	await shot(game, "v2_61-3d-london-closeup")

	# London ultra street-level (mirrors 64, zoom 48, tilt -4)
	game.atlas._sync_camera()
	game.atlas.tilt_offset_deg = -4.0
	focus(game, Vector2(-0.1414, 43.3507), 48.0)
	await shot(game, "v2_64-3d-london-ultra-2200")
	game.atlas.tilt_offset_deg = 0.0

	# Kanto closeup (mirrors 62, zoom 11.5)
	focus(game, Vector2(139.9792, 25.0196), 11.5)
	await shot(game, "v2_62-3d-kanto-closeup")

	# Alps horizon (mirrors 63, zoom 14.5, tilt -8)
	game.atlas._sync_camera()
	game.atlas.tilt_offset_deg = -8.0
	focus(game, Vector2(8.8447, 37.8829), 14.5)
	await shot(game, "v2_63-3d-alps-horizon")
	game.atlas.tilt_offset_deg = 0.0

	# Sahara erg dunes (mirrors 67, zoom 14)
	focus(game, Vector2(22.0, 14.0), 14.0)
	await shot(game, "v2_67-3d-sahara-dunes-closeup")

	# Appalachian forest (mirrors 68, zoom 14)
	focus(game, Vector2(-78.0, 31.0), 14.0)
	await shot(game, "v2_68-3d-appalachian-forest-closeup")

	print("CLOSEUP_V2_CAPTURE_DONE")
	quit(0)

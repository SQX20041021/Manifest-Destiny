extends SceneTree
## Focused close-up capture of RIVERBANKS and COASTLINES at several zoom levels.
## Used as the before/after reference for river & coastal detail-quality work.

func _initialize() -> void:
	call_deferred("run")

func frame(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func shot(game, name: String) -> void:
	await frame(3)
	await RenderingServer.frame_post_draw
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
	root.size = Vector2i(1600, 1000)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame(3)
	game.start_country("USA")
	await frame(3)
	# Terrain lens: natural biomes, no political paint, so water/land detail reads clearly.
	game.set_layer("terrain")
	await frame(2)

	# ── Rivers ────────────────────────────────────────────────────────
	# Nile valley (arid, silt-heavy) at mid and close zoom.
	focus(game, Vector2(31.2, 18.0), 4.6)
	await shot(game, "wip_river_nile_mid")
	focus(game, Vector2(31.2, 18.0), 11.0)
	await shot(game, "wip_river_nile_close")
	focus(game, Vector2(31.2, 18.0), 20.0)
	await shot(game, "wip_river_nile_ultra")

	# Mississippi delta / lower river (humid, wide, meandering).
	focus(game, Vector2(-90.0, 30.5), 9.0)
	await shot(game, "wip_river_mississippi_close")

	# Rhine / central Europe (temperate, mid-width).
	focus(game, Vector2(8.0, 50.0), 12.0)
	await shot(game, "wip_river_rhine_close")

	# ── Coastlines ────────────────────────────────────────────────────
	# Close-up shoreline framing: put open coast in the CENTRE of the frame, clear of the
	# right-hand outliner panel, so shoreline detail is actually visible.
	# Atlas coords: real lat ~35.5N is atlas y=25.5 (35.5 lands on Ottawa, Canada).
	focus(game, Vector2(-75.5, 25.5), 16.0)
	await shot(game, "wip_coast_outer_banks_ultra")
	focus(game, Vector2(-75.5, 25.5), 9.0)
	await shot(game, "wip_coast_outer_banks_close")

	# Hangzhou Bay / Zhoushan (Vic3's signature surf-lace coastline).
	focus(game, Vector2(121.0, 30.5), 10.0)
	await shot(game, "wip_coast_hangzhou_close")

	# Open sandy beach coast, low exposure.
	focus(game, Vector2(-81.0, 31.0), 14.0)
	await shot(game, "wip_coast_georgia_ultra")

	print("WATER_CAPTURE_DONE")
	quit(0)

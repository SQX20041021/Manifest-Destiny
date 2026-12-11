extends SceneTree
## Focused capture of the US EAST COAST at several zoom levels, to diagnose the
## strongly polygonal / stair-stepped land boundary and river fineness.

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
	# Terrain lens so natural land/sea boundary is visible without political paint.
	game.set_layer("terrain")
	await frame(2)

	# Chesapeake Bay / Delmarva — the most indented part of the US east coast.
	focus(game, Vector2(-76.0, 37.5), 6.0)
	await shot(game, "ec_chesapeake_z6")
	focus(game, Vector2(-76.0, 37.5), 12.0)
	await shot(game, "ec_chesapeake_z12")
	focus(game, Vector2(-76.0, 37.5), 20.0)
	await shot(game, "ec_chesapeake_z20")

	# Outer Banks / Cape Hatteras barrier islands.
	focus(game, Vector2(-75.5, 35.3), 12.0)
	await shot(game, "ec_outerbanks_z12")

	# Long Island Sound / Cape Cod.
	focus(game, Vector2(-72.0, 41.0), 10.0)
	await shot(game, "ec_longisland_z10")

	# Maine coast (highly fractal).
	focus(game, Vector2(-69.0, 44.0), 12.0)
	await shot(game, "ec_maine_z12")

	# Hudson / Delaware rivers inland.
	focus(game, Vector2(-74.0, 41.5), 14.0)
	await shot(game, "ec_hudson_z14")

	print("EAST_COAST_CAPTURE_DONE")
	quit(0)

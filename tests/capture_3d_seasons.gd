extends SceneTree
## Seasonal snowline comparison for Phase 2: same fixed cameras in January
## (sim.week=0, season_winter=+1) vs July (sim.week=26, season_winter=-1).
## Run (windowed, Forward+): .tools\Godot_v4.5.1-stable_win64_console.exe --path . -s tests/capture_3d_seasons.gd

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

func shot(name: String, crop: bool = false) -> void:
	await frame(3)
	await RenderingServer.frame_post_draw
	await frame(2)
	var img: Image = root.get_texture().get_image()
	img.save_png("res://build/screenshots/" + name + ".png")
	print("saved ", name)
	if crop and img.get_width() >= 800 and img.get_height() >= 500:
		var c: Image = img.get_region(Rect2i(int((img.get_width() - 800) * 0.5), int((img.get_height() - 500) * 0.5), 800, 500))
		c.save_png("res://build/screenshots/" + name + "_crop800.png")
		print("saved ", name, "_crop800")

func run() -> void:
	root.size = Vector2i(1600, 1000)
	_game = load("res://main.tscn").instantiate()
	root.add_child(_game)
	await frame(3)
	_game.start_country("GBR")
	await frame(4)
	var london := Vector2(-0.1414, 43.3507)
	var alps := Vector2(8.8447, 37.8829)

	_game.sim.week = 0
	await frame(2)
	focus(london, 20.0)
	await shot("s1_london_z20_jan")
	focus(alps, 48.0)
	await shot("s1_alps_z48_jan", true)

	_game.sim.week = 26
	await frame(2)
	focus(london, 20.0)
	await shot("s1_london_z20_jul")
	focus(alps, 48.0)
	await shot("s1_alps_z48_jul", true)
	focus(alps, 96.0)
	await shot("s1_alps_z96_jul", true)

	print("SEASONS_DONE week=", _game.sim.week)
	quit(0)

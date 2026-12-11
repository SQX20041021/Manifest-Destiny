extends SceneTree
## Stage 0 evidence gate for the 3D close-up quality plan (see review 2026-12-09):
## actually captures the previously-unshot zoom tiers (96/135/300), saves center
## crops for pixel-level judgement, and records frame cost + video memory + an
## MSAA/HDR A/B at London z48. Does NOT change any production setting permanently:
## viewport A/B toggles are restored before exit.
## Phase 1 update: MAX_ZOOM is now 96, so this script captures 64/96 as the top
## tiers (the z135/z300 shots from the first run remain on disk as evidence).
## Run (windowed, Forward+): .tools\Godot_v4.5.1-stable_win64_console.exe --path . -s tests/capture_3d_stage0.gd

const MapCamera = preload("res://scripts/map/map_camera.gd")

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

func shot(name: String, crop_center: bool = false, crop_scale2: bool = false) -> void:
	await frame(3)
	await RenderingServer.frame_post_draw
	await frame(2)
	var img: Image = root.get_texture().get_image()
	img.save_png("res://build/screenshots/" + name + ".png")
	print("saved ", name)
	if crop_center and img.get_width() >= 800 and img.get_height() >= 500:
		var c: Image = img.get_region(Rect2i(int((img.get_width() - 800) * 0.5), int((img.get_height() - 500) * 0.5), 800, 500))
		c.save_png("res://build/screenshots/" + name + "_crop800.png")
		print("saved ", name, "_crop800")
		if crop_scale2:
			var up: Image = c.duplicate() as Image
			up.resize(1600, 1000, Image.INTERPOLATE_NEAREST)
			up.save_png("res://build/screenshots/" + name + "_crop800x2.png")
			print("saved ", name, "_crop800x2")

func perf(label: String, pt: Vector2, zoom: float, frames: int = 24) -> void:
	focus(pt, zoom)
	await frame(4)
	await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	for i in range(frames):
		# Micro-pan so every frame really re-renders the 3D viewport.
		_game.atlas.camera.pan.x += 0.6
		_game.atlas._pull_camera()
		_game.atlas.sync_stage()
		_game.atlas.step(0.016, true)
		await RenderingServer.frame_post_draw
	var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var tex_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var buf_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	var vid_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	print("PERF ", label, " zoom=", zoom, " ms_per_synced_frame=", snappedf(dt_ms, 0.01),
		" draw_calls=", draws, " prims=", prims,
		" texMB=", snappedf(tex_mb, 0.1), " bufMB=", snappedf(buf_mb, 0.1), " vidMB=", snappedf(vid_mb, 0.1),
		" pitch=", snappedf(MapCamera.pitch_deg_for_zoom(zoom), 0.1), " fov=", snappedf(MapCamera.fov_deg_for_zoom(zoom), 0.1))
	# Restore the exact framing so an A/B screenshot taken right after matches.
	focus(pt, zoom)
	await frame(3)

func set_vp_ab(msaa: int, hdr: bool) -> void:
	var dio = _game.atlas.diorama
	var vp = dio.get("_vp") if dio != null else null
	if vp == null:
		print("ABORT: diorama _vp not found")
		return
	vp.msaa_3d = msaa
	vp.use_hdr_2d = hdr
	print("AB set msaa=", msaa, " hdr=", hdr)

func run() -> void:
	for z in [5.6, 12.0, 20.0, 48.0, 64.0, 96.0]:
		print("PITCHFOV z=%.1f pitch=%.1f fov=%.1f" % [z, MapCamera.pitch_deg_for_zoom(z), MapCamera.fov_deg_for_zoom(z)])

	root.size = Vector2i(1600, 1000)
	_game = load("res://main.tscn").instantiate()
	root.add_child(_game)
	await frame(3)
	_game.start_country("GBR")
	await frame(4)

	var london := Vector2(-0.1414, 43.3507)
	var alps := Vector2(8.8447, 37.8829)

	# --- London zoom ladder (same focus point as v2_61/v2_64) ---
	focus(london, 20.0)
	await shot("s0_london_z20")
	focus(london, 64.0)
	await shot("s0_london_z64", true)
	focus(london, 96.0)
	await shot("s0_london_z96", true, true)

	# --- Alps mountain close tiers ---
	focus(alps, 48.0)
	await shot("s0_alps_z48", true)
	focus(alps, 96.0)
	await shot("s0_alps_z96", true)

	# --- Outer Banks coast, terrain lens like capture_water.gd ---
	# NOTE: focus coords are atlas coords (real_lat = atlas_y + ~10 via the inverse
	# geo_to_base/shader mapping), so real Outer Banks (~35.5N) is atlas y=25.5.
	# capture_water.gd's (-75.5, 35.5) actually lands on Ottawa (~45.5N).
	_game.set_layer("terrain")
	await frame(2)
	focus(Vector2(-75.5, 25.5), 48.0)
	await shot("s0_coast_z48", true)
	focus(Vector2(-75.5, 25.5), 96.0)
	await shot("s0_coast_z96", true)
	_game.set_layer("political")
	await frame(2)

	# --- Performance at London zoom tiers (baseline settings) ---
	await perf("london-baseline", london, 12.0)
	await perf("london-baseline", london, 48.0)
	await perf("london-baseline", london, 64.0)
	await perf("london-baseline", london, 96.0)

	# --- A/B at London z48 around the production baseline (MSAA off, HDR2D off) ---
	set_vp_ab(Viewport.MSAA_4X, true)
	await perf("london-msaa4x+hdr2d", london, 48.0)
	await shot("s0_london_z48_msaa4x", true)
	set_vp_ab(Viewport.MSAA_DISABLED, false)
	await perf("london-ldr", london, 48.0)
	await shot("s0_london_z48_ldr", true)
	set_vp_ab(Viewport.MSAA_DISABLED, false)
	await perf("london-baseline-restored", london, 48.0)
	focus(london, 48.0)
	await shot("s0_london_z48_baseline", true)

	print("STAGE0_CAPTURE_DONE")
	quit(0)

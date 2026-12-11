extends SceneTree
## Visual comparison of the material grain layers and corner ornaments.
## Left column = plain gradient, right column = same box with grain + ornaments.

const GradientStyleBox = preload("res://scripts/interface/core/gradient_style_box.gd")

func _initialize() -> void:
	call_deferred("run")

func _mk(grain: int, strength: float, scale_f: float, orn: bool, bg: Color, border: Color, radius: int) -> GradientStyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_margins(12, 8)
	sb.sheen = 0.15
	sb.deepen = 0.16
	sb.top_gleam = 0.26
	sb.bottom_shade = 0.26
	sb.grain = grain
	sb.grain_strength = strength
	sb.grain_scale = scale_f
	sb.corner_ornament = orn
	sb.ornament_color = Color(border.r, border.g, border.b, 0.75)
	return sb

func _cell(parent: Control, label: String, sb: StyleBox, min_size: Vector2) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = min_size
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 13)
	p.add_child(l)
	parent.add_child(p)

func run() -> void:
	root.size = Vector2i(1100, 820)
	var bg := ColorRect.new()
	bg.color = Color("#162225")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	grid.position = Vector2(20, 20)
	root.add_child(grid)

	var brass := Color("#9e8453")
	var slate := Color(0.110, 0.169, 0.180, 0.96)
	var burg := Color("#3d1822")
	var rows := [
		["CLOTH  panel", GradientStyleBox.Grain.CLOTH, 0.055, 1.0, false, slate, brass, 4],
		["BRUSHED  button", GradientStyleBox.Grain.BRUSHED, 0.050, 1.0, false, Color("#27564d"), brass, 4],
		["STONE  table row", GradientStyleBox.Grain.STONE, 0.060, 1.0, false, Color(0.102, 0.157, 0.169, 0.90), Color(0.42, 0.48, 0.44, 0.30), 3],
		["PAPER  card", GradientStyleBox.Grain.PAPER, 0.050, 1.0, false, Color("#1c2b2e"), brass, 5],
		["ORNAMENT  header", GradientStyleBox.Grain.CLOTH, 0.045, 1.0, true, burg, brass, 4],
	]
	for r in rows:
		_cell(grid, "PLAIN  " + str(r[0]), _mk(GradientStyleBox.Grain.NONE, 0.0, 1.0, false, r[5], r[6], r[7]), Vector2(500, 78))
		_cell(grid, "GRAIN  " + str(r[0]), _mk(r[1], r[2], r[3], r[4], r[5], r[6], r[7]), Vector2(500, 78))

	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/_grain_compare.png")
	print("GRAIN_COMPARE_SAVED")
	quit(0)

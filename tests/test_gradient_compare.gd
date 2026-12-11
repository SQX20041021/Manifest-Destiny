extends SceneTree
## Side-by-side visual comparison: StyleBoxFlat (old) vs GradientStyleBox (new).
## Renders a labelled grid of both so the gradient read is obvious at a glance.

const GradientStyleBox = preload("res://scripts/interface/core/gradient_style_box.gd")

func _initialize() -> void:
	call_deferred("run")

func _mk_flat(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _mk_grad(bg: Color, border: Color, bw: int, radius: int, sheen: float = 0.16, deepen: float = 0.14) -> GradientStyleBox:
	var sb := GradientStyleBox.new()
	sb.bg_color = bg
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_margins(12, 8)
	sb.sheen = sheen
	sb.deepen = deepen
	return sb

func _cell(parent: Control, label: String, sb: StyleBox) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(210, 56)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 13)
	p.add_child(l)
	parent.add_child(p)

func run() -> void:
	root.size = Vector2i(1000, 760)
	var bg := ColorRect.new()
	bg.color = Color("#162225")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	grid.position = Vector2(24, 24)
	root.add_child(grid)

	var brass := Color("#9e8453")
	var brass_bright := Color("#e6cb8c")
	var cases := [
		["Table row (even)", Color(0.102, 0.157, 0.169, 0.72), Color(0.42, 0.48, 0.44, 0.24), 1, 3],
		["Table row (odd)", Color(0.122, 0.184, 0.196, 0.78), Color(0.42, 0.48, 0.44, 0.24), 1, 3],
		["Selected row", Color(0.212, 0.278, 0.267, 0.95), brass_bright, 1, 3],
		["Compact pill", Color(0.105, 0.165, 0.175, 0.94), Color(0.62, 0.518, 0.325, 0.45), 1, 3],
		["Active pill", Color(0.24, 0.20, 0.12, 0.98), brass_bright, 1, 3],
		["Primary button", Color("#27564d"), brass, 1, 4],
		["Danger button", Color("#5d2424"), brass, 1, 4],
		["Inset panel", Color(0.055, 0.088, 0.098, 0.92), Color(0.62, 0.518, 0.325, 0.45), 1, 4],
	]
	for c in cases:
		_cell(grid, "FLAT  " + str(c[0]), _mk_flat(c[1], c[2], c[3], c[4]))
		_cell(grid, "GRAD  " + str(c[0]), _mk_grad(c[1], c[2], c[3], c[4]))

	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/_gsb_compare.png")
	print("COMPARE_SAVED")
	quit(0)

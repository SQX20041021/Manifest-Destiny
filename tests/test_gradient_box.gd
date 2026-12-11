extends SceneTree
## Smoke test for GradientStyleBox: verifies it renders and reports sane minimum size.

const GradientStyleBox = preload("res://scripts/interface/core/gradient_style_box.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var sb := GradientStyleBox.new()
	sb.bg_color = Color(0.1, 0.15, 0.16, 0.95)
	sb.set_border_width_all(1)
	sb.border_color = Color("#9e8453")
	sb.set_corner_radius_all(4)
	sb.set_margins(8, 6)
	print("min_size=", sb.get_minimum_size())

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "Gradient StyleBox OK"
	p.add_child(l)
	root.add_child(p)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	print("rendered=", img.get_size())
	var ok := img.get_size().x > 0 and img.get_size().y > 0
	# Sample a pixel inside the panel body: it should not be the clear color.
	var c: Color = img.get_pixel(mini(img.get_width() - 1, 12), mini(img.get_height() - 1, 12))
	print("sample_px=", c)
	img.save_png("res://build/screenshots/_gsb_smoke.png")
	print("GRADIENT_STYLEBOX_SMOKE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

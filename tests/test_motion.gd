extends SceneTree
## Verifies the motion layer actually animates:
##  1. Drawer slides in from the right (position changes over frames, ends on target).
##  2. Hover glow swaps the row stylebox on mouse enter.

const Main = preload("res://scripts/main.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const GradientStyleBox = preload("res://scripts/interface/core/gradient_style_box.gd")

var failures: Array[String] = []
var checks: int = 0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)
		print("FAIL: ", msg)
	else:
		print("ok: ", msg)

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
	game.start_country("USA")
	await frame(3)
	var ui = game.ui_v2
	var dh = ui.drawer_host

	# ── 1. Drawer slide-in ────────────────────────────────────────────
	# Open once to learn the true resting position, then close and reopen.
	ui.budget_panel.open(true)
	await frame(3)
	var settled: Vector2 = dh.main_panel.position
	dh.close_all()
	await frame(2)
	ui.budget_panel.open(true)
	# Sample immediately: the panel should NOT yet be at its resting position.
	var first: Vector2 = dh.main_panel.position
	var first_a: float = dh.main_panel.modulate.a
	check(first.x > settled.x + 4.0, "Drawer starts offset to the right (x=%.1f vs settle=%.1f)" % [first.x, settled.x])
	check(first_a < 0.9, "Drawer starts transparent (alpha=%.2f)" % first_a)

	# Let the tween finish.
	for i in range(30):
		await process_frame
	var final: Vector2 = dh.main_panel.position
	var final_a: float = dh.main_panel.modulate.a
	check(absf(final.x - settled.x) < 2.0, "Drawer settles at resting x (%.1f vs %.1f)" % [final.x, settled.x])
	check(final_a > 0.99, "Drawer reaches full opacity (alpha=%.2f)" % final_a)

	# ── 2. Hover glow on a flat row ───────────────────────────────────
	var row = UIComponents.make_flat_row(ui.vtheme, "测试行", "123", Vic3Theme.TEXT_TITLE, false)
	var holder := VBoxContainer.new()
	holder.position = Vector2(200, 200)
	holder.add_child(row)
	root.add_child(holder)
	await frame(3)
	var normal_sb: StyleBox = row.get_theme_stylebox("panel")
	row.mouse_entered.emit()
	for i in range(12):
		await process_frame
	var hover_sb: StyleBox = row.get_theme_stylebox("panel")
	check(normal_sb != hover_sb, "Hover swaps the row stylebox")
	if normal_sb is GradientStyleBox and hover_sb is GradientStyleBox:
		check(hover_sb.border_width_left == 3 and normal_sb.border_width_left == 0, "Hover stylebox gains the brass selection bar")
	row.mouse_exited.emit()
	for i in range(12):
		await process_frame
	var back_sb: StyleBox = row.get_theme_stylebox("panel")
	check(back_sb == normal_sb, "Stylebox returns to normal on mouse exit")

	print("MOTION_CHECKS %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

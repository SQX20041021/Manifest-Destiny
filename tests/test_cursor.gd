extends SceneTree
## Custom Victorian cursor asset, DPI-scaling, state resolution, and shutdown cleanup tests.

const CursorManager = preload("res://scripts/ui/cursor_manager.gd")

var game
var checks := 0
var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)
		print("FAIL: ", msg)


func frame() -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()

	# 1. Custom cursor installation & asset scaling verification
	check(game.cursors != null, "CursorManager initializes on main scene")
	check(game.cursors.registered_shapes.size() == 5, "All 5 Victorian cursor shapes loaded (%d)" % game.cursors.registered_shapes.size())
	check(game.cursors.target_px >= 36 and game.cursors.target_px <= 96, "DPI-scaled cursor pixel size in [36, 96] (%d)" % game.cursors.target_px)
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_DRAG, Input.CURSOR_CROSS, Input.CURSOR_FORBIDDEN]:
		check(game.cursors.registered_shapes.has(shape), "Registered cursor shape %d" % int(shape))
		if game.cursors.registered_shapes.has(shape):
			var info: Dictionary = game.cursors.registered_shapes[shape]
			var tex: Texture2D = info.get("texture", null)
			var hs: Vector2 = info.get("hotspot", Vector2(-1, -1))
			check(tex != null and tex.get_width() == game.cursors.target_px and tex.get_height() == game.cursors.target_px, "Shape %d texture resized to %dx%d" % [int(shape), game.cursors.target_px, game.cursors.target_px])
			check(hs.x >= 0.0 and hs.y >= 0.0 and hs.x < float(game.cursors.target_px) and hs.y < float(game.cursors.target_px), "Shape %d hotspot within bounds (%s)" % [int(shape), str(hs)])

	# 2. Country lobby interactive CTA vs disabled Start button
	var start_btn := {}
	for b in game.buttons:
		if str(b.get("action", "")) == "start_country":
			start_btn = b
			break
	check(not start_btn.is_empty(), "Located interactive start_country CTA button")
	if not start_btn.is_empty():
		var cta_pt: Vector2 = (start_btn.rect as Rect2).get_center()
		var mv := InputEventMouseMotion.new()
		mv.position = cta_pt
		game._input(mv)
		await process_frame
		check(game.cursors.current_shape == Input.CURSOR_POINTING_HAND, "Hovering interactive CTA resolves POINTING_HAND")
		if DisplayServer.get_name() != "headless":
			check(DisplayServer.cursor_get_shape() == DisplayServer.CURSOR_POINTING_HAND, "DisplayServer reflects POINTING_HAND")

	# Clearing preview + sim.player temporarily exercises disabled Start button (action=noop, variant=disabled)
	var saved_player: String = str(game.sim.player)
	game.preview_country = ""
	game.sim.player = ""
	game._queue_ui_redraw()
	await frame()
	check(not game.disabled_rects.is_empty(), "Locked start CTA records disabled_rects entry")
	if not game.disabled_rects.is_empty():
		var dis_pt: Vector2 = (game.disabled_rects[0] as Rect2).get_center()
		game._sync_cursor(dis_pt)
		check(game.cursors.current_shape == Input.CURSOR_FORBIDDEN, "Hovering disabled Start button resolves FORBIDDEN")
	game.sim.player = saved_player
	game.preview_country = saved_player

	# 3. Campaign map surface -> default imperial spear arrow
	game.start_country("USA")
	await frame()
	var map_pt := Vector2(780.0, 500.0)
	var mv_map := InputEventMouseMotion.new()
	mv_map.position = map_pt
	game._input(mv_map)
	await process_frame
	check(game.cursors.current_shape == Input.CURSOR_ARROW, "World map hover resolves ARROW")

	# 4. Info chip (action=noop, NOT disabled) -> stays ARROW (not HAND or FORBIDDEN)
	var chip_pt := Vector2(-1.0, -1.0)
	for b in game.buttons:
		if str(b.get("action", "")) == "noop" and str(b.get("tip", "")) != "":
			chip_pt = (b.rect as Rect2).get_center()
			break
	if chip_pt.x > 0.0:
		game._sync_cursor(chip_pt)
		check(game.cursors.current_shape == Input.CURSOR_ARROW, "Informational chip stays ARROW rather than clickable hand or forbidden")

	# 5. Locked tooltip stack overrides underlying interactive button cleanly
	if not game.buttons.is_empty():
		var interactive_pt := Vector2(-1.0, -1.0)
		for b in game.buttons:
			var act := str(b.get("action", ""))
			if act != "" and act != "noop":
				interactive_pt = (b.rect as Rect2).get_center()
				break
		if interactive_pt.x > 0.0:
			var link_rect := Rect2(interactive_pt - Vector2(6.0, 6.0), Vector2(12.0, 12.0))
			var close_rect := Rect2(interactive_pt + Vector2(24.0, -6.0), Vector2(14.0, 14.0))
			var card_rect := Rect2(interactive_pt - Vector2(30.0, 30.0), Vector2(120.0, 90.0))
			game.tooltips.stack = [{
				"key": "tip:treasury",
				"rect": card_rect,
				"close_rect": close_rect,
				"links": [{"id": "tip:gdp", "rect": link_rect}],
			}]
			game._sync_cursor(link_rect.get_center())
			check(game.cursors.current_shape == Input.CURSOR_POINTING_HAND, "Tooltip link row resolves POINTING_HAND")
			game._sync_cursor(close_rect.get_center())
			check(game.cursors.current_shape == Input.CURSOR_POINTING_HAND, "Tooltip close button resolves POINTING_HAND")
			game._sync_cursor(card_rect.position + Vector2(8.0, 72.0))
			check(game.cursors.current_shape == Input.CURSOR_ARROW, "Non-link locked tooltip body resolves ARROW and blocks button below")
			game.tooltips.clear()

	# 6. Active dragging -> compass-rose DRAG; deploy/colony/box-select -> astrolabe CROSS
	game.dragging = true
	game._sync_cursor(map_pt)
	check(game.cursors.current_shape == Input.CURSOR_DRAG, "Map panning drag resolves DRAG")
	game.dragging = false

	game._awaiting_deploy_target = true
	game._sync_cursor(map_pt)
	check(game.cursors.current_shape == Input.CURSOR_CROSS, "Deploy targeting resolves CROSS")
	game._awaiting_deploy_target = false

	game._awaiting_colony_target = true
	game._sync_cursor(map_pt)
	check(game.cursors.current_shape == Input.CURSOR_CROSS, "Colonization targeting resolves CROSS")
	game._awaiting_colony_target = false

	game._box_selecting = true
	game._sync_cursor(map_pt)
	check(game.cursors.current_shape == Input.CURSOR_CROSS, "Unit marquee box selection resolves CROSS")
	game._box_selecting = false
	game._sync_cursor(map_pt)
	check(game.cursors.current_shape == Input.CURSOR_ARROW, "Cursor returns cleanly to ARROW after cancelling mode")

	# 7. Construction drawer disabled button rects (empty action, variant=disabled)
	game.switch_tab("construction")
	game._drawer_anim = 1.0
	game._drawer_tab_fade = 1.0
	game._queue_ui_redraw()
	await frame()
	check(not game.disabled_rects.is_empty(), "Construction drawer records locked-tech disabled_rects (%d)" % game.disabled_rects.size())
	if not game.disabled_rects.is_empty():
		game._sync_cursor((game.disabled_rects[0] as Rect2).get_center())
		check(game.cursors.current_shape == Input.CURSOR_FORBIDDEN, "Locked tech build button resolves FORBIDDEN")

	# 8. Modal isolation keeps background drawer disabled_rects inactive while modal open
	var saved_dis: int = game.disabled_rects.size()
	game.open_modal("help")
	await frame()
	check(game.disabled_rects.size() < saved_dis, "Help modal isolates background disabled_rects (%d vs %d)" % [game.disabled_rects.size(), saved_dis])
	game.close_modal()

	# 9. Clean uninstall releases cursor slots cleanly
	game.cursors.uninstall(game)
	check(game.cursors.registered_shapes.is_empty(), "Uninstall clears registered custom cursor references")

	game.queue_free()
	await process_frame
	print("CURSOR TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

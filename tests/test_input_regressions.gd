extends SceneTree

var game
var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("run")


func frame() -> void:
	await process_frame
	await process_frame


func press_space() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.physical_keycode = KEY_SPACE
	event.unicode = 32
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	Input.flush_buffered_events()
	await frame()


func press_esc(use_physical_only: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_NONE if use_physical_only else KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event)
	var rel := InputEventKey.new()
	rel.keycode = KEY_NONE if use_physical_only else KEY_ESCAPE
	rel.physical_keycode = KEY_ESCAPE
	rel.pressed = false
	root.push_input(rel)
	Input.flush_buffered_events()
	await frame()


func run() -> void:
	root.title = "Manifest Destiny - Input Regression Verification"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()
	game.start_country("USA")
	await frame()

	game.paused = true
	game.speed = 0
	game.set_speed(3)
	check(game.paused and game.speed == 0 and game.sim_speed == 3, "Selecting a speed preset while paused keeps the game paused")
	game.toggle_pause()
	game.set_speed(4)
	check(not game.paused and game.speed == 4 and game.sim_speed == 4, "Selecting a speed preset while running keeps the selected speed")
	game.set_speed(0)
	check(game.paused and game.speed == 0, "Zero speed pauses without changing the selected preset")

	var pause_button: Button = game.ui_v2.top_hud.pause_btn
	pause_button.grab_focus()
	await frame()
	game.open_modal("menu")
	await frame()
	check(root.gui_get_focus_owner() != pause_button, "Opening a modal releases background HUD focus")
	await press_space()
	check(game.paused and game.modal == "menu", "Space cannot activate a background HUD button while a modal is open")

	# ── ESC Navigation & Return Regressions ──
	var ui = game.ui_v2
	var dh = ui.drawer_host
	# 1. ESC closes modals cleanly (including menu/help/load/play_goals/battle_details/strait_detail)
	await press_esc()
	check(game.modal == "" and ui.modal_manager.active_modal == "", "ESC closes menu modal cleanly")
	for mid in ["help", "about", "load", "new", "play_goals", "battle_details", "strait_detail"]:
		game.open_modal(mid)
		await frame()
		await press_esc()
		check(game.modal == "" and ui.modal_manager.active_modal == "", "ESC closes %s modal cleanly" % mid)

	# 2. Unlocked hover preview tooltip MUST NOT block ESC from closing a drawer
	game.switch_tab("market")
	await frame()
	check(dh.is_drawer_open() and dh.current_view_id == "market", "Market drawer opened")
	ui.tooltip_overlay.begin_hover("tip:good:steel", Rect2(300, 300, 40, 24), null, {}, true)
	await frame()
	check(ui.tooltip_overlay.is_active() and not ui.tooltip_overlay.has_locked(), "Unlocked hover preview is active")
	await press_esc()
	check(not dh.is_drawer_open() and not ui.tooltip_overlay.is_active(), "ESC closes drawer directly even when an unlocked hover tooltip preview is visible")

	# 3. Explicitly locked tooltip card IS dismissed first by ESC without closing drawer
	game.switch_tab("budget")
	await frame()
	ui.tooltip_overlay.begin_hover("tip:good:steel", Rect2(300, 300, 40, 24), null, {}, true)
	ui.tooltip_overlay.lock_current()
	await frame()
	check(ui.tooltip_overlay.has_locked(), "Tooltip locked")
	await press_esc()
	check(not ui.tooltip_overlay.has_locked() and dh.is_drawer_open(), "First ESC dismisses locked tooltip while keeping drawer open")
	await press_esc()
	check(not dh.is_drawer_open(), "Second ESC closes budget drawer")

	# 4. State Inspector -> '+ 新建建筑' picker -> ESC returns to state buildings grid, then closes state inspector
	ui.open_state_panel("STATE_NEW_YORK", true)
	await frame()
	ui.state_panel.new_bld_picker_open = true
	ui.state_panel.open("STATE_NEW_YORK", false)
	await frame()
	check(dh.current_view_id == "state_inspector" and ui.state_panel.new_bld_picker_open, "State new building picker opened")
	await press_esc()
	check(dh.is_drawer_open() and dh.current_view_id == "state_inspector" and not ui.state_panel.new_bld_picker_open, "First ESC returns from new building picker to state buildings grid")
	await press_esc(true)
	check(not dh.is_drawer_open(), "ESC with physical_keycode only (IME fallback) closes state inspector")

	# 5. Diplomacy -> Treaty Workbench -> ESC returns to Diplomacy (and syncs dip_view) -> ESC closes cleanly
	game.switch_tab("diplomacy")
	await frame()
	ui.diplomacy_panel.active_tab = "treaty_desk"
	ui.diplomacy_panel.open(true)
	await frame()
	check(dh.current_view_id == "treaty_workbench", "Treaty workbench opened from diplomacy")
	await press_esc()
	check(dh.is_drawer_open() and dh.current_view_id == "diplomacy" and game.dip_view == "countries", "ESC returns from treaty workbench to diplomacy and syncs dip_view")
	await press_esc()
	check(not dh.is_drawer_open() and game.tab == "overview", "Second ESC closes diplomacy cleanly without history loop")

	# 6. MapModeHub Location Finder (auto-focused LineEdit) closes in ONE ESC press
	ui.map_mode_hub.toggle_finder()
	await frame()
	check(ui.map_mode_hub._finder_open, "Location finder popover opened")
	await press_esc()
	check(not ui.map_mode_hub._finder_open and not ui.is_text_input_focused(), "Single ESC blurs and closes location finder popover")

	print("Input regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

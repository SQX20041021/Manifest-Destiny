extends SceneTree

var game
var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func find_tip(node: Node, tip: String) -> Control:
	if node is Control and node.has_meta("_v3_tip_key") and str(node.get_meta("_v3_tip_key", "")) == tip:
		return node as Control
	for child in node.get_children():
		var found := find_tip(child, tip)
		if found != null:
			return found
	return null

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.start_country("USA")
	await process_frame
	await process_frame

	var background_calls: Array = []
	game.modal = "country_select"
	game.buttons = [{"enabled": true, "callback": func(): background_calls.append(1)}]
	game.focused_button = 0
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	game._handle_key(enter)
	check(background_calls.is_empty(), "Modal keyboard focus cannot activate background actions")
	game.modal = ""
	game.buttons = []

	game._dispatch_action("open_goods_leaderboard", [])
	await process_frame
	check(game.tab == "market" and game.ui_v2.market_panel.active_tab == "goods", "Goods leaderboard route opens market goods view with producer pie chart")
	game.ui_v2.statistics_ledger.active_tab = "states"
	game.ui_v2.statistics_ledger.open(false)
	await process_frame
	check(game.rank_mode == "states", "Statistics tab selection synchronizes main rank_mode")
	game.switch_tab("overview")
	await process_frame

	var gdp_chip := find_tip(game.ui_v2.top_hud, "tip:gdp")
	check(gdp_chip != null, "GDP metric chip is discoverable in native HUD")
	if gdp_chip != null:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		gdp_chip.gui_input.emit(click)
		await process_frame
		check(game.tab == "market" and game.market_view == "budget", "GDP chip opens the budget through the market tab route")
	game.switch_tab("construction")
	await process_frame
	game.ui_v2.refresh_chrome()
	var drawer_day: Variant = game.ui_v2.get("_drawer_day")
	check(drawer_day != null and int(drawer_day) == int(game.sim.day), "Native chrome tracks the current simulation day for drawer refresh")
	game.sim.day += 1
	game.ui_v2.refresh_chrome()
	drawer_day = game.ui_v2.get("_drawer_day")
	check(drawer_day != null and int(drawer_day) == int(game.sim.day), "Native chrome refreshes day-sensitive drawer state daily")

	game.free()
	print("UI LOGIC AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

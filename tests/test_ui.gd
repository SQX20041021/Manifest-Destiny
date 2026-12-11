extends SceneTree

const HUDScript = preload("res://scripts/ui/hud.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const TabHelpersScript = preload("res://scripts/ui/tabs/tab_helpers.gd")

var game
var failures: Array[String] = []
var checks := 0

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
	await RenderingServer.frame_post_draw

func screenshot(name: String) -> void:
	if game != null:
		game.queue_redraw()
	await frame()
	await frame()
	root.get_texture().get_image().save_png("res://build/screenshots/" + name + ".png")

func _walk_controls(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control:
			out.append(child as Control)
		_walk_controls(child, out)

func _scope_node(scope: Variant = null) -> Node:
	if scope == null:
		return game.ui_v2 as Node
	if scope is Node:
		return scope as Node
	if scope is Object and "ui_root" in scope:
		var panel_root: Object = scope.ui_root
		if panel_root != null and panel_root.drawer_host != null:
			return panel_root.drawer_host.content_slot as Node
	return null

func _native_controls(scope: Variant = null) -> Array[Control]:
	var out: Array[Control] = []
	var root_scope := _scope_node(scope)
	if root_scope != null:
		_walk_controls(root_scope, out)
	return out

func _find_button_text(needle: String, scope: Variant = null, exact: bool = false) -> Button:
	var controls := _native_controls(scope)
	for i in range(controls.size() - 1, -1, -1):
		var c := controls[i]
		if c is Button and c.is_visible_in_tree():
			var text := (c as Button).text
			if (exact and text == needle) or (not exact and needle in text):
				return c as Button
	return null

func _find_named_control(needle: String, scope: Variant = null) -> Control:
	for c in _native_controls(scope):
		if c.is_visible_in_tree() and needle in str(c.name):
			return c
	return null

func _find_button_with_context(button_text: String, context_text: String, scope: Variant) -> Button:
	var root_scope := _scope_node(scope)
	var best_btn: Button = null
	var best_depth := 999
	for c in _native_controls(root_scope):
		if not (c is Button and c.is_visible_in_tree() and (c as Button).text == button_text):
			continue
		var ancestor: Node = c.get_parent()
		var depth := 1
		while ancestor != null and depth < best_depth:
			var matched := false
			for desc in _native_controls(ancestor):
				if (desc is Label and context_text in (desc as Label).text) or (desc is Button and context_text in (desc as Button).text):
					matched = true
					break
			if matched:
				best_btn = c as Button
				best_depth = depth
				break
			if ancestor == root_scope or ancestor is PanelContainer or ancestor is ScrollContainer:
				break
			ancestor = ancestor.get_parent()
			depth += 1
	return best_btn

func _find_tech_button(tid: String) -> Button:
	for c in _native_controls():
		if c is Button and c.is_visible_in_tree() and c.has_meta("_v3_tip_key") and str(c.get_meta("_v3_tip_key")) == "tip:tech:" + tid:
			return c as Button
	return null

func _find_action_button(action: String, args: Array = []) -> Button:
	var exported: Array = game.ui_v2.export_visible_action_buttons()
	var controls := _native_controls()
	for item_v in exported:
		var item: Dictionary = item_v
		if str(item.get("action", "")) != action or Array(item.get("args", [])) != args:
			continue
		var target: Vector2 = (item.get("rect", Rect2()) as Rect2).get_center()
		for c in controls:
			if c is Button and c.is_visible_in_tree() and c.has_meta("_v3_action") and str(c.get_meta("_v3_action")) == action and Array(c.get_meta("_v3_args", [])) == args:
				if (c as Control).get_global_rect().get_center().distance_to(target) < 0.5:
					return c as Button
	return null

func _click_control(ctrl: Control, desc: String, shift: bool = false) -> bool:
	if ctrl == null or not ctrl.is_visible_in_tree() or (ctrl is BaseButton and (ctrl as BaseButton).disabled):
		check(false, "Native control visible and enabled for click: " + desc)
		return false
	check(true, "Native control visible and enabled for click: " + desc)
	if shift:
		var sh_down := InputEventKey.new()
		sh_down.keycode = KEY_SHIFT
		sh_down.physical_keycode = KEY_SHIFT
		sh_down.pressed = true
		Input.parse_input_event(sh_down)
		Input.flush_buffered_events()
		await process_frame
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = true
		mb.shift_pressed = true
		mb.position = ctrl.get_global_rect().get_center()
		ctrl.gui_input.emit(mb)
		(ctrl as BaseButton).pressed.emit()
		var sh_up := InputEventKey.new()
		sh_up.keycode = KEY_SHIFT
		sh_up.physical_keycode = KEY_SHIFT
		sh_up.pressed = false
		Input.parse_input_event(sh_up)
		Input.flush_buffered_events()
	else:
		(ctrl as BaseButton).pressed.emit()
	await frame()
	return true

func _click_action(action: String, args: Array, desc: String) -> bool:
	return await _click_control(_find_action_button(action, args), desc)

func _click_text(needle: String, desc: String, scope: Variant = null, exact: bool = false) -> bool:
	return await _click_control(_find_button_text(needle, scope, exact), desc)

func _click_tech(tid: String, desc: String, shift: bool = false) -> bool:
	return await _click_control(_find_tech_button(tid), desc, shift)

func _click_tile_action(building_name: String, action: String, desc: String) -> bool:
	var name_btn := _find_button_text(building_name, game.ui_v2.state_panel, true)
	if name_btn == null:
		check(false, "Native building tile found: " + building_name)
		return false
	var tile: Node = name_btn.get_parent()
	while tile != null and not (tile is PanelContainer):
		tile = tile.get_parent()
	return await _click_control(_find_button_text(action, tile, true), desc)

func _exported_oob_count() -> int:
	var view := Rect2(Vector2.ZERO, game.size)
	var count := 0
	for item_v in game.ui_v2.export_visible_action_buttons():
		var r: Rect2 = item_v.get("rect", Rect2())
		# Scrollable native content may be entirely outside the viewport; only visible centers are bounds-tested.
		if view.has_point(r.get_center()) and not view.encloses(r):
			count += 1
	return count

func _is_scroll_clipped(c: Control, bounds: Rect2) -> bool:
	var r: Rect2 = c.get_global_rect()
	var p: Node = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			var sc := p as ScrollContainer
			var sr: Rect2 = sc.get_global_rect()
			var h_ok: bool = (sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED) or (r.position.x >= sr.position.x - 1.0 and r.end.x <= sr.end.x + 1.0 and r.position.x >= bounds.position.x - 1.0 and r.end.x <= bounds.end.x + 1.0)
			var v_ok: bool = (sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED) or (r.position.y >= sr.position.y - 1.0 and r.end.y <= sr.end.y + 1.0 and r.position.y >= bounds.position.y - 1.0 and r.end.y <= bounds.end.y + 1.0)
			if h_ok and v_ok and bounds.encloses(sr.grow(1.0)):
				return true
		p = p.get_parent()
	return false

func _native_button_oob_count() -> int:
	var view := Rect2(Vector2.ZERO, game.size)
	var count := 0
	for c in _native_controls():
		if c is Button and c.is_visible_in_tree():
			if _is_scroll_clipped(c, view):
				continue
			var r: Rect2 = c.get_global_rect()
			if view.has_point(r.get_center()) and not view.encloses(r):
				count += 1
	return count

func _drawer_control_oob_count() -> int:
	var dh = game.ui_v2.drawer_host
	if dh == null or not dh.is_drawer_open():
		return 0
	var drawer_rect: Rect2 = dh.main_panel.get_global_rect()
	var count := 0
	for c in _native_controls(dh.content_slot):
		if c is Button and c.is_visible_in_tree():
			if _is_scroll_clipped(c, drawer_rect):
				continue
			var r: Rect2 = c.get_global_rect()
			if drawer_rect.has_point(r.get_center()) and not drawer_rect.encloses(r):
				count += 1
	return count

func _map_click(logical_pt: Vector2) -> void:
	var ev_dn := InputEventMouseButton.new()
	ev_dn.button_index = MOUSE_BUTTON_LEFT
	ev_dn.pressed = true
	ev_dn.position = logical_pt
	game._handle_mouse_button(ev_dn)
	var ev_up := InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_LEFT
	ev_up.pressed = false
	ev_up.position = logical_pt
	game._handle_mouse_button(ev_up)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game._input(event)

func run() -> void:
	root.title = "Manifest Destiny - UI Verification"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()
	# 本批 UI 修订的回归断言：五档倍速仪表盘、右键进军、全屏启动守卫
	check(game.SPEED_MULTIPLIERS.size() == 5, "Speed gauge exposes exactly five presets (%d)" % game.SPEED_MULTIPLIERS.size())
	check(game.has_method("_deploy_to_target"), "Right-click march command handler is wired")
	check(not OS.get_cmdline_args().has("-s") or game.get_window().mode != Window.MODE_FULLSCREEN, "Fullscreen startup is skipped under -s test guard")
	check(game.modal == "country_select" and not game.campaign_started, "Launches cleanly into 1836 country selection lobby")
	check(game.paused and game.speed == 0, "Game enters paused prior to starting campaign")
	game.close_modal()
	check(game.modal == "country_select", "Cannot bypass initial country selection before starting")
	await screenshot("00-country-lobby")
	game.start_country("USA")
	await frame()
	check(game.campaign_started and game.modal == "" and game.tab == "overview" and game.sim.week == 0, "Starts campaign on overview cleanly")
	check(game.paused and game.speed == 0, "Enters game paused by default")
	await screenshot("01b-opening-brief")
	game.set_speed(4)
	check(game.paused and game.speed == 0 and game.sim_speed == 4, "Changing speed preset while paused never unpauses")
	game.toggle_pause()
	check(not game.paused and game.speed == 4, "Play/Space toggles unpause using selected preset")
	game.toggle_pause()
	game.set_speed(1)
	check(game.paused and game.speed == 0 and game.sim_speed == 1, "Pause stops flow while keeping speed preset")
	check(game.atlas.regions.size() > 400, "Global map has hundreds of regions")
	check(game.sim.countries.has("CHI") and game.sim.countries.has("PRU"), "Historical powers present")
	var dc_ctr: Array = game.sim.countries.USA.get("center", [-76.88, 27.55])
	check(game.atlas.hit_region(game.atlas.project(Vector2(float(dc_ctr[0]), float(dc_ctr[1])))) != "", "Map hit testing works near Washington")
	await screenshot("01-overview")
	key(KEY_3)
	await frame()
	check(game.sim_speed == 3 and game.tab == "overview", "Number key 3 changes speed to 3× without leaving map")
	key(KEY_1)
	await frame()
	var pan_x0: float = game.atlas.pan.x
	key(KEY_RIGHT)
	await frame()
	check(game.atlas.pan.x < pan_x0 - 10.0, "Arrow key RIGHT pans map camera")
	game.reset_camera()
	game.switch_tab("construction")
	await frame()
	check(game.tab == "construction", "Opens construction tab")
	game.atlas.selected_id = game.sim.capital_region()
	game.build("textile")
	check(game.sim.queue.size() >= 1, "UI build queues a project")
	await screenshot("02-construction")
	game.switch_tab("market")
	await frame()
	game.set_tariff("copper", 3)
	check(game.sim.tariffs.copper == 3, "UI sets a tariff")
	await screenshot("03-market")
	game.switch_tab("population")
	await screenshot("04-population")
	game.switch_tab("politics")
	await frame()
	game.enact("schools")
	check(game.sim.reform == "schools", "UI proposes a law")
	game.amend_law("compromise")
	check(game.sim.reform_amendment == "compromise", "UI negotiates an amendment")
	await screenshot("05-politics")
	game.switch_tab("technology")
	await frame()
	game.research_tech("sericulture")
	check(game.sim.research == "sericulture", "UI starts research on a root technology")
	await screenshot("06-technology")
	game.switch_tab("diplomacy")
	await frame()
	var rel_gbr_before: int = int(game.sim.relations.GBR)
	game.diplomatic_action("GBR")
	check(game.sim.ongoing_diplomacy.has("GBR"), "UI starts ongoing diplomatic improvement mission")
	var relf_gbr_before: float = float(game.sim.ongoing_diplomacy.get("GBR", {}).get("rel_float", float(rel_gbr_before)))
	for _di in range(10):
		game._step_day()
	var relf_gbr_after: float = float(game.sim.ongoing_diplomacy.get("GBR", {}).get("rel_float", 0.0))
	# 现实节奏下 10 天只推进浮点互信值，不会让整数关系立刻跳涨。
	check(relf_gbr_after > relf_gbr_before and int(game.sim.relations.GBR) < 50, "UI daily steps advance ongoing diplomatic relations (%.3f -> %.3f)" % [relf_gbr_before, relf_gbr_after])
	await screenshot("07-diplomacy")
	game.switch_tab("military")
	await frame()
	game.begin_play("MEX", game.sim.countries.MEX.default_region)
	check(not game.sim.conflict.state.is_empty(), "UI starts a diplomatic play")
	game.mobilize()
	check(game.sim.conflict.state.mobilized, "UI mobilizes")
	await screenshot("08-military")
	for i in range(8):
		game.advance_week()
		if game.modal == "event":
			game.choose_event(0)
	check(game.sim.week >= 8, "Time advances through UI")
	game.switch_tab("journal")
	await screenshot("09-journal")
	game.open_modal("country_select")
	await screenshot("10-country-select")
	game.start_country("CHI")
	check(game.sim.player == "CHI" and game.sim.population > 200, "Country switch loads Qing")
	await screenshot("11-qing")
	game.open_modal("help")
	await screenshot("12-help")
	game.close_modal()
	game.open_modal("about")
	await screenshot("13-about")
	game.close_modal()
	check(game.sim.save_game("user://ui-save.json"), "UI scenario saves")
	var old_week: int = game.sim.week
	game.sim.tick()
	game.load_campaign("user://ui-save.json")
	check(game.sim.week == old_week and game.speed == 0, "UI load restores week paused")
	game.switch_tab("overview")
	game.toast_time = 0
	await screenshot("14-overview-played")
	game.start_country("FRA")
	game.atlas.focus_country("FRA")
	game.toast_time = 0
	await screenshot("16-europe-medium")
	game.atlas.zoom_at(2.0, Vector2(800, 500))
	await screenshot("17-europe-zoom")
	game.atlas.zoom = 1.45
	game.atlas.pan = Vector2.ZERO
	game.atlas.sync_stage()
	var probe = Vector2(800, 400)
	var r1 = game.atlas.hit_region(probe)
	game.atlas.pan.x = game.atlas.world_width()
	game.atlas.sync_stage()
	var r2 = game.atlas.hit_region(probe)
	check(r1 == r2 and r1 != "", "Horizontal wrap is seamless")
	game.atlas.pan = Vector2(120, 60)
	game.atlas.sync_stage()
	check(game.atlas.hit_region(probe + Vector2(120, 60)) == r1, "Hit testing consistent after pan")
	game.atlas.pan = Vector2.ZERO
	game.atlas.focus_region(game.sim.capital_region())
	game.atlas.zoom_at(6.0, Vector2(800, 500))
	await screenshot("18-3d-zoom")
	game.atlas.zoom = 1.0
	game.atlas.pan = Vector2.ZERO
	game.set_layer("trade")
	game.atlas.focus_country("USA")
	await screenshot("19-trade-routes")
	game.set_layer("political")
	root.size = Vector2i(1120, 700)
	await screenshot("15-small-window")
	check(HUDScript.bridge_rect(1280.0).size.x >= 192.0, "Top-center alert/research bridge remains visible at 1280px")
	check(HUDScript.lens_dock_rect(1600.0, 1000.0, true, true).position.x >= 720.0, "Bottom lens dock clears open left drawer")
	check(HUDScript.outliner_toggle_rect(1120.0).size.x == 304.0, "Outliner toggle matches compact outliner width at 1120px")

	# Step 4: Exercise UI v2 through exported actions and native Control signals.
	root.size = Vector2i(1600, 1000)
	await frame()
	var ui = game.ui_v2

	# Country select is now map-click + confirm panel (list/pagination removed)
	game.open_modal("country_select")
	await frame()
	var chi_ctr: Array = game.sim.countries.CHI.get("center", [116.4, 39.9])
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(float(chi_ctr[0]), float(chi_ctr[1])), 1.25)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	var chi_base: Vector2 = game.atlas.camera.geo_to_base(Vector2(float(chi_ctr[0]), float(chi_ctr[1])))
	var chi_scr: Vector2 = game.atlas.world_to_screen(chi_base)
	_map_click(chi_scr)
	await frame()
	check(game.preview_country == "CHI", "Clicking Qing on the map previews CHI (got %s)" % game.preview_country)
	await screenshot("20-country-map-select")
	await _click_action("start_country", [game.preview_country], "Start campaign from map-selected country")
	check(game.sim.player == "CHI" and game.modal == "", "Map-selected country starts campaign")

	# Market: native partners tab and treaty-port control.
	game.start_country("GBR")
	game.sim.treasury = 500000.0
	game.sim.influence = 100.0
	game.sim.authority = 100.0
	await frame()
	game.switch_tab("market")
	await frame()
	await _click_text("贸易与海峡", "Market partners subtab", ui.market_panel)
	check(ui.market_panel.active_tab == "partners" and game.market_view == "partners", "Native click activates market:partners subview")
	await screenshot("21-market-partners")
	if not game.sim.trade_partners.is_empty():
		var treaty_btn: Button = null
		for c in _native_controls(ui.market_panel):
			if c is Button and c.is_visible_in_tree() and (c as Button).text == "口岸":
				treaty_btn = c as Button
				break
		var ports_before: int = game.sim.treaty_ports.size()
		await _click_control(treaty_btn, "Treaty port button on first partner")
		check(game.sim.treaty_ports.size() > ports_before, "Native click opens a treaty port with a trade partner")

	# Population: native agitators tab; IG bolstering lives in the native politics coalition.
	game.switch_tab("population")
	await frame()
	await _click_text("煽动者", "Society agitators subtab", ui.population_panel)
	check(ui.population_panel.right_tab == "agitators" and game.society_view == "agitators", "Native click activates population:agitators subview")
	await screenshot("22-society-agitators")
	game.switch_tab("politics")
	await frame()
	await _click_text("内阁、党派与政府", "Politics coalition subtab", ui.politics_panel)
	var bolster_btn := _find_button_with_context("扶持", "工业家", ui.politics_panel)
	await _click_control(bolster_btn, "Bolster Industrialists IG button")
	check(game.sim.ig_stance.get("工业家", 0) == 1, "Native click bolsters Industrialists IG")

	# Technology: native branch tabs, scrollable DAG, research clicks, Shift+click queue and tooltip binder.
	check(game.ui_theme.tech_atlas_tex != null and game.ui_theme.tech_atlas_index.size() == game.Data.TECHS.size(), "Every technology (%d/%d) has a dedicated illustration in tech_atlas" % [game.ui_theme.tech_atlas_index.size(), game.Data.TECHS.size()])
	game.switch_tab("technology")
	await frame()
	await _click_text("生产工业", "Tech tree Production branch tab", ui.progress_panel)
	check(ui.progress_panel.tech_branch == "生产" and game.tech_filter == "生产", "Native Production tab active")
	var tree_scroll: ScrollContainer = null
	for c in _native_controls(ui.progress_panel):
		if c is ScrollContainer:
			tree_scroll = c as ScrollContainer
			break
	check(tree_scroll != null, "Native technology DAG has a ScrollContainer")
	if tree_scroll != null:
		tree_scroll.scroll_vertical = 162
		await frame()
		check(tree_scroll.scroll_vertical > 10.0, "Native Tech Tree scrolls vertically across eras (sy=%.1f)" % tree_scroll.scroll_vertical)
		tree_scroll.scroll_vertical = 0

	var prod_root := ""
	var prod_queued := ""
	for tid_v in game.Data.TECHS.keys():
		var tid := str(tid_v)
		if str(game.Data.TECHS[tid].get("branch", game.Data.TECHS[tid].get("field", ""))) != "生产":
			continue
		if not (tid in game.sim.completed_tech) and game.sim.tech_prereqs_met(tid) and tid != game.sim.research and _find_tech_button(tid) != null:
			if prod_root == "":
				prod_root = tid
			elif prod_queued == "":
				prod_queued = tid
				break
	if prod_root != "":
		await _click_tech(prod_root, "Click Production node " + prod_root + " to immediately research")
		check(game.sim.research == prod_root, "Native left-click immediately starts researching " + prod_root)
		var root_node := _find_tech_button(prod_root)
		if root_node != null:
			root_node.mouse_entered.emit()
			check(ui.tooltip_overlay.hover_key == "tip:tech:" + prod_root, "Native tech hover binds full detail tooltip")
			root_node.mouse_exited.emit()
	if prod_queued != "":
		await _click_tech(prod_queued, "Shift+click Production node " + prod_queued, true)
		check(game.sim.research == prod_root and prod_queued in game.sim.research_queue, "Shift+click appends %s to research queue while keeping %s active (queue=%s)" % [prod_queued, prod_root, game.sim.research_queue])
		await screenshot("22a-tech-production")
		var remove_btn := _find_button_with_context("×", str(game.Data.TECHS[prod_queued].get("name", prod_queued)), ui.progress_panel)
		await _click_control(remove_btn, "Remove queued tech via native queue chip")
		check(not (prod_queued in game.sim.research_queue), "Native queue strip remove button drops queued tech")

	await _click_text("社会人文", "Tech tree Society branch tab", ui.progress_panel)
	check(ui.progress_panel.tech_branch == "社会" and game.tech_filter == "社会", "Native click switches Tech Tree branch to Society")
	var society_target := ""
	for tid_v in game.Data.TECHS.keys():
		var tid := str(tid_v)
		if str(game.Data.TECHS[tid].get("branch", game.Data.TECHS[tid].get("field", ""))) == "社会" and not (tid in game.sim.completed_tech) and game.sim.tech_prereqs_met(tid) and tid != game.sim.research and _find_tech_button(tid) != null:
			society_target = tid
			break
	if society_target != "":
		await _click_tech(society_target, "Click Society node " + society_target)
		check(game.sim.research == society_target, "Native left-click immediately starts Society research " + society_target)
	# Also verify Shift+click on a deep locked tech automatically queues prereqs in topological order
	if game.sim.enqueue_research("central_banking"):
		check(not game.sim.research_queue.is_empty() and "central_banking" in game.sim.research_queue, "Queueing downstream tech appends missing prereqs topologically (queue=%s)" % [game.sim.research_queue])
	await screenshot("22b-tech-society")

	# Verify research queue auto-advances on completion & persists across SaveCodec roundtrip
	var rq_sim = load("res://scripts/simulation.gd").new()
	rq_sim.reset("USA")
	rq_sim.click_research("intensive_agriculture")
	rq_sim.enqueue_research("improved_fertilizer")
	check(rq_sim.research == "intensive_agriculture" and "improved_fertilizer" in rq_sim.research_queue, "Downstream Shift+click queues missing prereqs cleanly")
	check(rq_sim.save_game("user://ui-tech-queue.json"), "SaveCodec serializes campaign with active research_queue")
	rq_sim.research_progress = rq_sim.tech_effective_cost("intensive_agriculture") + 5.0
	rq_sim._tick_research_daily(1.0)
	check("intensive_agriculture" in rq_sim.completed_tech and rq_sim.research != "intensive_agriculture" and rq_sim.research != "", "Completing active research automatically advances next queued item (now=%s)" % rq_sim.research)

	await _click_text("军事海军", "Tech tree Military branch tab", ui.progress_panel)
	check(ui.progress_panel.tech_branch == "军事" and game.tech_filter == "军事", "Native click switches Tech Tree branch to Military")
	await screenshot("22c-tech-military")
	await _click_action("open_companies", [], "Native companies navigation item")
	check(ui.drawer_host.current_view_id == "companies", "Native companies navigation opens companies drawer")
	await screenshot("23-progress-companies")
	var mining_spec: Dictionary = game.Data.COMPANIES.mining
	var mining_name := str(mining_spec.get("name", "mining"))
	var mining_bid := str(mining_spec.get("building", "coal"))
	var mining_rid: String = game.sim.capital_region()
	if not game.sim.buildings.has(mining_rid):
		game.sim.buildings[mining_rid] = {}
	game.sim.buildings[mining_rid][mining_bid] = maxi(3, int(game.sim.buildings[mining_rid].get(mining_bid, 0)))
	game.sim.treasury = maxf(500000.0, game.sim.treasury)
	ui.progress_panel.open_companies(false)
	await frame()
	var found_btn := _find_button_with_context("成立 £30K", mining_name, ui.progress_panel)
	await _click_control(found_btn, "Found mining company button")
	check("mining" in game.sim.companies, "Native click founds company mining")
	await _click_action("switch_tab", ["journal"], "Native journal navigation item")
	await _click_text("国家大政决议", "Native decisions subtab", ui.progress_panel)
	check(ui.progress_panel.journal_tab == "decisions", "Native click activates decisions subtab")
	await screenshot("24-progress-decisions")

	# Diplomacy: native bloc/subject/FDI tab and colonies tab.
	game.sim.power_bloc = {}
	game.sim.influence = maxf(game.sim.influence, 100.0)
	game.switch_tab("diplomacy")
	await frame()
	await _click_text("势力集团/附庸", "Diplomacy bloc/subjects subtab", ui.diplomacy_panel)
	check(ui.diplomacy_panel.active_tab == "blocs" and game.dip_view == "blocs", "Native click activates diplomacy bloc/subjects view")
	await screenshot("25-dip-bloc")
	var create_btn := _find_button_with_context("创立 (-25影响力)", "关税贸易同盟", ui.diplomacy_panel)
	await _click_control(create_btn, "Create Trade League Power Bloc button")
	check(not game.sim.power_bloc.is_empty(), "Native click creates Power Bloc")
	var has_subject_ui := false
	for c in _native_controls(ui.diplomacy_panel):
		if c is Label and ("属国" in (c as Label).text or "附庸" in (c as Label).text):
			has_subject_ui = true
			break
	check(has_subject_ui, "Native bloc view exposes subject status controls")
	await screenshot("26-dip-subjects")

	game.sim.enact_law_immediate("colonization")
	if not game.sim.colonizable_regions().is_empty():
		var col_demo_id: String = str(game.sim.colonizable_regions()[0].id)
		game.start_colony(col_demo_id)
		game.sim.colonial_tension[col_demo_id] = 48.0
	await _click_text("海外殖民", "Diplomacy colonies subtab", ui.diplomacy_panel)
	check(ui.diplomacy_panel.active_tab == "colonies" and game.dip_view == "colonies", "Native click activates diplomacy:colonies subview")
	await screenshot("27-dip-colonies")
	if not game.sim.colonies.is_empty():
		var ab_id: String = str(game.sim.colonies.keys()[0])
		await _click_text("放弃", "Abandon colony button", ui.diplomacy_panel, true)
		check(not game.sim.colonies.has(ab_id), "Native click abandons active colony cleanly")

	# Journal: native chronicle tab.
	game.switch_tab("journal")
	await frame()
	await _click_text("帝国编年史", "Journal chronicle subtab", ui.progress_panel)
	check(ui.progress_panel.journal_tab == "chronicle", "Native click activates journal chronicle subview")
	var je_tz_ui: Dictionary = game.sim.journal_entry_status("je_tanzimat")
	check(not bool(je_tz_ui.get("eligible", true)) and is_equal_approx(float(je_tz_ui.get("ratio", -1.0)), 0.0), "Ineligible GBR journal entry je_tanzimat stays at ratio 0.0 in UI")
	await screenshot("28-journal-chronicle")

	# Native UI v2 interactive click checks (politics, budget, forex, military wargoals).
	game.start_country("GBR")
	game.sim.authority = 100.0
	game.sim.enact_law_immediate("schools")
	game.sim.institution_built["schools"] = true
	game.sim.institution_levels["schools"] = 1
	await frame()
	game.switch_tab("politics")
	await frame()
	await _click_text("内阁、党派与政府", "Politics coalition subtab", ui.politics_panel, true)
	check(game.politics_view == "coalition", "Native click switches politics view to coalition")
	var had_ind: bool = "工业家" in game.sim.government_igs
	var cabinet_text: String = "移出内阁" if had_ind else "邀请入阁"
	await _click_control(_find_button_with_context(cabinet_text, "工业家", ui.politics_panel), "Toggle Industrialists coalition seat")
	check(("工业家" in game.sim.government_igs) != had_ind, "Native click toggles Industrialists in government cabinet")
	await _click_text("行政机构筹建与评级", "Politics institutions subtab", ui.politics_panel, true)
	await _click_control(_find_button_with_context("+", "国民教育署", ui.politics_panel), "Upgrade schools institution +1")
	check(int(game.sim.institution_levels.get("schools", 0)) == 2, "Native click upgrades schools institution to Lv.2")
	await screenshot("35-politics-coalition")
	await _click_text("国家法典 (21 槽矩阵)", "Politics return to laws subtab", ui.politics_panel, true)

	await _click_action("open_budget", [], "Open native budget drawer")
	check(ui.drawer_host.current_view_id == "budget" and ui.budget_panel.active_tab == "overview", "Native budget action opens overview with embedded consumption taxes")
	var tea_name: String = str(game.Data.GOODS.get("tea", {}).get("name", "茶叶"))
	await _click_control(_find_button_with_context("开征·10权", tea_name, ui.budget_panel), "Enact tea consumption tax")
	check("tea" in game.sim.consumption_taxes and game.sim.consumption_tax_revenue > 0.0, "Native click levies tea consumption tax")
	await screenshot("36-market-budget")
	await _click_text("债务与货币", "Budget monetary policy subtab", ui.budget_panel, true)
	check(ui.budget_panel.active_tab == "monetary", "Native click switches budget view to monetary policy")
	await _click_text("温和贬值 +1", "Set Central Bank stance +1 mild devaluation", ui.budget_panel, true)
	check(game.sim.monetary_stance == 1, "Native click sets Monetary Stance to +1")
	await screenshot("36b-market-monetary")
	await _click_text("平价均衡 0", "Reset Central Bank stance to 0 equilibrium", ui.budget_panel, true)

	game.market_view = "goods"
	game.switch_tab("market")
	await frame()
	await _click_text("外汇·货币区", "Market Forex & Currency Zones subtab", ui.market_panel, true)
	check(game.market_view == "forex" and ui.market_panel.active_tab == "forex", "Native click switches market view to forex")
	check(game.sim.total_forex_value() > 0.0 and game.sim.currency_zones.size() >= 6, "Forex reserves & multi-country currency zones initialized")
	var frf_before: float = float(game.sim.forex_reserves.get("FRF", 0.0))
	await _click_control(_find_button_with_context("购汇£25K", "FRF", ui.market_panel), "Buy £25K FRF forex reserve")
	check(float(game.sim.forex_reserves.get("FRF", 0.0)) > frf_before, "Native click buys FRF foreign exchange reserve")
	await screenshot("36c-market-forex")
	await _click_text("商品行情", "Market return to goods subtab", ui.market_panel, true)

	game.switch_tab("military")
	await frame()
	var treaty_port_goal: String = str(game.Data.WARGOALS.get("take_treaty_port", {}).get("name", "割让通商口岸"))
	await _click_text(treaty_port_goal, "Select treaty-port war goal", ui.military_panel, true)
	check(game.sim.play_wargoal == "take_treaty_port", "Native click selects treaty-port play wargoal")
	await screenshot("37-military-wargoals")

	# Small-window 1120x700 bounds checks use native exported actions and Controls.
	root.size = Vector2i(1120, 700)
	await frame()
	await frame()
	game.switch_tab("diplomacy")
	await frame()
	await _click_text("势力集团/附庸", "Small-window bloc/subjects subtab", ui.diplomacy_panel, true)
	check(game.dip_view == "blocs" and ui.diplomacy_panel.active_tab == "blocs", "Small-window native click activates diplomacy bloc/subjects view")
	var out_of_bounds := _exported_oob_count()
	check(out_of_bounds == 0, "All exported native actions inside 1120x700 bounds on diplomacy:blocs (oob=%d)" % out_of_bounds)
	await screenshot("29-small-subjects")

	game.switch_tab("politics")
	await frame()
	await _click_text("内阁、党派与政府", "Small-window politics:coalition subtab", ui.politics_panel, true)
	var oob_coal := _exported_oob_count()
	check(oob_coal == 0, "All exported native actions inside 1120x700 bounds on politics:coalition (oob=%d)" % oob_coal)

	await _click_action("open_budget", [], "Open small-window native budget drawer")
	var oob_budg := _exported_oob_count()
	check(oob_budg == 0, "All exported native actions inside 1120x700 bounds on budget:overview (oob=%d)" % oob_budg)
	await _click_text("债务与货币", "Small-window budget monetary subtab", ui.budget_panel, true)
	var oob_mon := _exported_oob_count()
	check(oob_mon == 0, "All exported native actions inside 1120x700 bounds on budget:monetary (oob=%d)" % oob_mon)

	game.progress_view = "tech"
	game.switch_tab("technology")
	await frame()
	var oob_tech := _exported_oob_count()
	check(oob_tech == 0, "All exported native actions inside 1120x700 bounds on technology:tech DAG (oob=%d)" % oob_tech)
	await _click_action("open_companies", [], "Small-window companies subtab")
	check(game.progress_view == "companies", "Small-window native click activates technology:companies")
	await screenshot("30-small-companies")

	root.size = Vector2i(1600, 1000)
	await frame()
	# Additional regional Miller projection visual captures (Africa interior & East Asia / Manchuria)
	game.set_layer("political")
	game.switch_tab("overview")
	for _ai in range(12):
		game._process(0.03)
	game.toast_time = 0.0
	game.atlas.focus_country("LBA")
	game.atlas.zoom_at(1.2, Vector2(800, 500))
	await screenshot("31-africa-miller")
	game.atlas.focus_region("STATE_OUTER_MANCHURIA")
	game.atlas.zoom_at(0.85, Vector2(800, 500))
	await screenshot("32-eastasia-miller")
	game.atlas.focus_country("LKT")
	game.atlas.zoom_at(1.25, Vector2(800, 500))
	await screenshot("33-na-decentralized")
	game.atlas.focus_region("STATE_SAKHALIN__south__AIN")
	game.atlas.zoom_at(1.35, Vector2(800, 500))
	await screenshot("34-hokkaido-ainu")

	# Antimeridian (-180/+180) drag wrap, label coverage, and parchment decentralized color verification
	game.start_country("USA")
	game.switch_tab("overview")
	for _ai in range(12):
		game._process(0.03)
	game.toast_time = 0.0
	game.atlas.reset_camera()
	game.atlas.zoom_at(1.9, Vector2(800, 500))
	# Drag continuously via synthetic mouse events right across the 180-degree antimeridian
	var drag_start := Vector2(700.0, 420.0)
	var xf: Transform2D = root.get_final_transform() * game.get_global_transform_with_canvas()
	# 地图平移现在只由右键/中键驱动；左键专用于点击选地块。
	var d_down := InputEventMouseButton.new()
	d_down.button_index = MOUSE_BUTTON_RIGHT
	d_down.pressed = true
	d_down.position = xf * drag_start
	root.push_input(d_down)
	for step_i in range(1, 13):
		var d_mov := InputEventMouseMotion.new()
		var p_cur := drag_start + Vector2(float(step_i) * 48.0, 0.0)
		d_mov.position = xf * p_cur
		d_mov.relative = Vector2(48.0, 0.0)
		root.push_input(d_mov)
	var d_up := InputEventMouseButton.new()
	d_up.button_index = MOUSE_BUTTON_RIGHT
	d_up.pressed = false
	d_up.position = xf * (drag_start + Vector2(12.0 * 48.0, 0.0))
	root.push_input(d_up)
	await frame()
	var w_drag: float = game.atlas.world_width()
	check(is_finite(game.atlas.pan.x) and game.atlas.pan.x >= -w_drag * 0.5 and game.atlas.pan.x < w_drag * 0.5, "Mouse drag wraps pan.x cleanly inside [-world_width*0.5, world_width*0.5) (pan=%.1f, w=%.1f)" % [game.atlas.pan.x, w_drag])

	# Multi-frame wrap across BOTH +w*0.5 and -w*0.5 antimeridian seams + mid-drag wheel + flick inertia
	game.atlas.zoom = 1.6
	game.atlas.pan = Vector2(game.atlas.world_width() * 0.5 - 60.0, 0.0)
	game.atlas.snap_camera()
	var before_wrap_pt: Vector2 = game.atlas.world_to_screen(game.atlas.project(Vector2(179.0, 20.0)))
	var wf_start := Vector2(760.0, 460.0)
	var w_down := InputEventMouseButton.new()
	w_down.button_index = MOUSE_BUTTON_RIGHT
	w_down.pressed = true
	w_down.position = xf * wf_start
	root.push_input(w_down)
	for step_i in range(1, 5):
		var wm := InputEventMouseMotion.new()
		wm.position = xf * (wf_start + Vector2(float(step_i) * 45.0, 0.0))
		wm.relative = Vector2(45.0, 0.0)
		root.push_input(wm)
		await process_frame
	# Mid-drag mouse wheel zoom while crossing +/-180 seam
	var w_wheel := InputEventMouseButton.new()
	w_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	w_wheel.pressed = true
	w_wheel.position = xf * (wf_start + Vector2(180.0, 0.0))
	root.push_input(w_wheel)
	var wm2 := InputEventMouseMotion.new()
	wm2.position = xf * (wf_start + Vector2(260.0, 0.0))
	wm2.relative = Vector2(80.0, 0.0)
	root.push_input(wm2)
	var w_up := InputEventMouseButton.new()
	w_up.button_index = MOUSE_BUTTON_RIGHT
	w_up.pressed = false
	w_up.position = xf * (wf_start + Vector2(260.0, 0.0))
	root.push_input(w_up)
	await frame()
	var w_after: float = game.atlas.world_width()
	check(is_finite(game.atlas.pan.x) and game.atlas.pan.x >= -w_after * 0.5 and game.atlas.pan.x < w_after * 0.5, "Drag + mid-drag wheel across +180 seam keeps pan.x inside [-w*0.5, w*0.5) (pan=%.1f)" % game.atlas.pan.x)
	check(game.atlas.pan.x < 0.0, "Crossing +w*0.5 wraps pan.x smoothly into negative half-period (pan=%.1f)" % game.atlas.pan.x)
	var after_wrap_pt: Vector2 = game.atlas.world_to_screen(game.atlas.project(Vector2(179.0, 20.0)))
	check(after_wrap_pt.x > before_wrap_pt.x - 10.0, "Antimeridian feature tracks smoothly eastward without wrapping backward jump")

	# Reverse wrap across -w*0.5 seam with inertia glide
	game.atlas.zoom = 1.6
	game.atlas.pan = Vector2(-game.atlas.world_width() * 0.5 + 40.0, 0.0)
	game.atlas.snap_camera()
	game.atlas.smooth_glide(Vector2(-1600.0, 0.0))
	for _gi in range(8):
		game.atlas.step(0.03, false)
	var w_rev: float = game.atlas.world_width()
	check(game.atlas.pan.x >= -w_rev * 0.5 and game.atlas.pan.x < w_rev * 0.5 and game.atlas.pan.x > 0.0, "Flick inertia across -w*0.5 wraps smoothly into positive half-period (pan=%.1f)" % game.atlas.pan.x)
	game.atlas.snap_camera()

	# Ultrawide 2560x1080 & resized 1280x720 zoom-out (world_width < viewport_w) wrapping & HUD bounds
	root.size = Vector2i(2560, 1080)
	await frame()
	await frame()
	game.atlas.zoom = 0.85
	game.atlas.pan = Vector2.ZERO
	game.atlas.clamp_pan()
	game.atlas.sync_stage()
	await frame()
	check(game.atlas.world_width() < 2560.0 and game.atlas._tile_rects.size() > 0, "Ultrawide zoom-out where world_width < viewport_w renders cleanly")
	var uw_offsets: Array = game.atlas.camera.tile_offsets()
	check(uw_offsets.size() >= 2, "Ultrawide zoom-out generates multi-tile wrap coverage (tiles=%d)" % uw_offsets.size())
	var uw_hit: String = game.atlas.hit_region(game.atlas.world_to_screen(game.atlas.project(Vector2(-77.0, 38.9))))
	check(uw_hit != "", "Ultrawide world_to_screen and hit_region align accurately (hit=%s)" % uw_hit)
	var uw_oob := maxi(_exported_oob_count(), _native_button_oob_count())
	check(uw_oob == 0, "All native UI controls remain strictly inside 2560x1080 ultrawide viewport (oob=%d)" % uw_oob)
	await screenshot("39-ultrawide-wrap")

	root.size = Vector2i(1280, 720)
	await frame()
	await frame()
	var hd_oob := maxi(_exported_oob_count(), _native_button_oob_count())
	check(hd_oob == 0, "All native UI controls remain strictly inside resized 1280x720 viewport (oob=%d)" % hd_oob)
	root.size = Vector2i(1600, 1000)
	await frame()
	await frame()

	# Focus directly on the 180-degree Pacific antimeridian (Chukotka + Bering Strait + Alaska)
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(179.5, 64.0), 2.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await screenshot("38-pacific-wrap")
	var west_180: String = game.atlas.hit_region(game.atlas.world_to_screen(game.atlas.project(Vector2(174.0, 66.5))))
	var east_180: String = game.atlas.hit_region(game.atlas.world_to_screen(game.atlas.project(Vector2(-163.0, 65.0))))
	check(west_180 != "" and east_180 != "", "Antimeridian hit testing active on both Asia & America sides of 180-degree line (w=%s e=%s)" % [west_180, east_180])
	check(not game.atlas._cached_labels.is_empty(), "Wrapped Pacific view places country/region labels across antimeridian (count=%d)" % game.atlas._cached_labels.size())

	# Verify decentralized Lakota interior renders as warm flatmap parchment distinct from cool sage ocean
	var lkt_meta: Dictionary = game.sim.countries.get("LKT", {})
	if not lkt_meta.is_empty() and game.atlas._atlas_tex != null:
		var aimg: Image = game.atlas._atlas_tex.get_image()
		if aimg != null:
			var lkt_lon := float(lkt_meta.center[0])
			var lkt_lat := float(lkt_meta.center[1])
			var ext: Array = game.atlas.camera.EXTENT
			var u := (lkt_lon - float(ext[0])) / (float(ext[2]) - float(ext[0]))
			var v := (float(ext[3]) - lkt_lat) / (float(ext[3]) - float(ext[1]))
			var px_x := clampi(int(round(u * float(aimg.get_width()))), 0, aimg.get_width() - 1)
			var px_y := clampi(int(round(v * float(aimg.get_height()))), 0, aimg.get_height() - 1)
			var pcol: Color = aimg.get_pixel(px_x, px_y)
			check(pcol.r > 0.68 and pcol.g > 0.62 and pcol.b > 0.48 and (pcol.r - pcol.b) > 0.07, "Decentralized LKT uses warm parchment fill distinct from cool sea (got r=%.2f g=%.2f b=%.2f)" % [pcol.r, pcol.g, pcol.b])
			# Check Sakhalin (AIN) and West/Central Africa decentralized interior also remain bright warm parchment
			for dec_tag in ["AIN", "KRU"]:
				var dmeta: Dictionary = game.sim.countries.get(dec_tag, {})
				if not dmeta.is_empty():
					var du_x := (float(dmeta.center[0]) - float(ext[0])) / (float(ext[2]) - float(ext[0]))
					var dv_y := (float(ext[3]) - float(dmeta.center[1])) / (float(ext[3]) - float(ext[1]))
					var dpcol: Color = aimg.get_pixel(clampi(int(round(du_x * float(aimg.get_width()))), 0, aimg.get_width() - 1), clampi(int(round(dv_y * float(aimg.get_height()))), 0, aimg.get_height() - 1))
					check(dpcol.r > 0.72 and dpcol.g > 0.65 and dpcol.b > 0.50, "Small decentralized territory %s interior keeps bright buff fill (got r=%.2f g=%.2f b=%.2f)" % [dec_tag, dpcol.r, dpcol.g, dpcol.b])
			# Sample mid-Pacific ocean (-145 lon, +10 lat) to confirm cool sage-teal parchment sea
			var su := (-145.0 - float(ext[0])) / (float(ext[2]) - float(ext[0]))
			var sv := (float(ext[3]) - 10.0) / (float(ext[3]) - float(ext[1]))
			var sx_px := clampi(int(round(su * float(aimg.get_width()))), 0, aimg.get_width() - 1)
			var sy_px := clampi(int(round(sv * float(aimg.get_height()))), 0, aimg.get_height() - 1)
			var scol: Color = aimg.get_pixel(sx_px, sy_px)
			var col_dist := Vector3(pcol.r, pcol.g, pcol.b).distance_to(Vector3(scol.r, scol.g, scol.b))
			check(scol.g >= scol.r and scol.b >= scol.r and col_dist > 0.12, "Pacific Ocean uses cool sage parchment clearly separated from tribal buff (sea=%.2f,%.2f,%.2f)" % [scol.r, scol.g, scol.b])

	# Verify map-embedded world-space label lockstep transforms across drag/zoom & territory-aligned Bezier spines
	var lock_offsets: Array = game.atlas.camera.tile_offsets(game.size.x)
	var lt_lock_err := 0.0
	for li in range(mini(lock_offsets.size(), game.atlas._label_tiles.size())):
		var lt = game.atlas._label_tiles[li]
		var tr = game.atlas._tile_rects[li]
		var exp_origin: Vector2 = game.atlas.camera.base_origin(float(lock_offsets[li]))
		lt_lock_err = maxf(lt_lock_err, lt.position.distance_to(exp_origin))
		lt_lock_err = maxf(lt_lock_err, lt.scale.distance_to(Vector2(game.atlas.zoom, game.atlas.zoom)))
		var exp_tr_pos: Vector2 = game.atlas.camera.atlas_rect().position + game.atlas.camera.screen_pan(float(lock_offsets[li]))
		lt_lock_err = maxf(lt_lock_err, tr.position.distance_to(exp_tr_pos))
	check(not game.atlas._label_tiles.is_empty() and lt_lock_err < 0.002, "Embedded LabelTiles and AtlasTiles share exact float base_origin transform (err=%.5fpx)" % lt_lock_err)

	var sample_world_pt := Vector2(800.0, 500.0)
	var s_pre: Vector2 = game.atlas._label_tiles[0].position + sample_world_pt * game.atlas._label_tiles[0].scale
	var drag_d := Vector2(17.35, -9.65)
	game.atlas.pan_by(drag_d)
	var s_post: Vector2 = game.atlas._label_tiles[0].position + sample_world_pt * game.atlas._label_tiles[0].scale
	var pan_lock_err := absf(wrapf((s_post.x - s_pre.x) - drag_d.x, -game.atlas.world_width() * 0.5, game.atlas.world_width() * 0.5)) + absf((s_post.y - s_pre.y) - drag_d.y)
	check(pan_lock_err < 0.002, "Fractional drag moves embedded world label transform identically to terrain (err=%.5fpx)" % pan_lock_err)

	var z_cursor := Vector2(640.0, 420.0)
	var world_under: Vector2 = (z_cursor - game.atlas._label_tiles[0].position) / game.atlas._label_tiles[0].scale.x
	game.atlas.zoom_at(1.37, z_cursor)
	var screen_after_z: Vector2 = game.atlas._label_tiles[0].position + world_under * game.atlas._label_tiles[0].scale.x
	var z_drift := z_cursor.distance_to(screen_after_z)
	check(z_drift < 0.05, "Zoom scales embedded LabelTiles smoothly around cursor with zero drift/snapping (drift=%.4fpx)" % z_drift)

	var home_dict: Dictionary = game.atlas.layers.country_home
	var chl_ang := absf(float(home_dict.get("CHL", {}).get("angle", 0.0)))
	var gbr_ang := absf(float(home_dict.get("GBR", {}).get("angle", 0.0)))
	var nor_ang := float(home_dict.get("NOR", {}).get("angle", 0.0))
	var swe_ang := float(home_dict.get("SWE", {}).get("angle", 0.0))
	var jap_ang := float(home_dict.get("JAP", {}).get("angle", 0.0))
	var dai_ang := absf(float(home_dict.get("DAI", {}).get("angle", 0.0)))
	check(chl_ang > 0.85, "Elongated Chile follows vertical/mountain spine (|angle|=%.2f rad)" % chl_ang)
	check(gbr_ang > 0.45, "Great Britain follows mainland spine separate from Ireland (|angle|=%.2f rad)" % gbr_ang)
	check(nor_ang < -0.35 and swe_ang < -0.35 and jap_ang < -0.35, "Norway/Sweden/Japan tilt SW->NE along coastlines (nor=%.2f swe=%.2f jap=%.2f)" % [nor_ang, swe_ang, jap_ang])
	check(dai_ang > 0.45, "Elongated Dai Nam tilts along peninsula spine (|angle|=%.2f rad)" % dai_ang)
	var pap_sp: Dictionary = home_dict.get("PAP", home_dict.get("SIC", {}))
	check(pap_sp.has("p0") and pap_sp.has("p1") and pap_sp.has("p2"), "Country spines provide Quadratic Bezier control points p0/p1/p2")

	# Verify world_to_screen center-nearest wrapping at zoom=2.0
	game.atlas.zoom = 2.0
	game.atlas.pan = Vector2.ZERO
	var off_left: Vector2 = game.atlas.world_to_screen(game.atlas.project(Vector2(-175.0, 10.0)))
	check(absf(off_left.x - 800.0) <= game.atlas.world_width() * 0.5 + 1.0, "world_to_screen wraps relative to viewport center (x=%.1f)" % off_left.x)

	# Verify smooth_focus_point cross-antimeridian zoom+pan interpolates shortest eastward arc
	game.atlas.zoom = 1.0
	game.atlas.pan = Vector2(730.0, 0.0)
	game.atlas.camera.snap_smooth()
	game.atlas._sync_camera()
	game.atlas.camera.smooth_focus_point(Vector2(175.0, 10.0), 3.0)
	var u0 := wrapf(game.atlas.camera.pan.x / game.atlas.camera.world_width(), -0.5, 0.5)
	game.atlas.step(0.03, false)
	var u1 := wrapf(game.atlas.camera.pan.x / game.atlas.camera.world_width(), -0.5, 0.5)
	var step_du := wrapf(u1 - u0, -0.5, 0.5)
	check(step_du > 0.0 and step_du < 0.08, "Cross-seam smooth_focus_point takes shortest wrap arc (du=%.4f)" % step_du)
	game.atlas.snap_camera()

	# Smooth camera zoom/focus interpolation & direct-assign cancellation check
	game.atlas.reset_camera()
	game.atlas.smooth_zoom_at(1.8, Vector2(800.0, 500.0))
	check(game.atlas.is_camera_smoothing(), "smooth_zoom_at engages camera interpolation")
	game.atlas.step(0.05, false)
	check(game.atlas.zoom > 1.05 and game.atlas.zoom < 1.78, "smooth_zoom_at interpolates smoothly over partial dt (zoom=%.3f)" % game.atlas.zoom)
	for _si in range(16):
		game.atlas.step(0.05, false)
	check(is_equal_approx(game.atlas.zoom, 1.8) and not game.atlas.is_camera_smoothing(), "smooth_zoom_at settles accurately to target zoom (zoom=%.3f)" % game.atlas.zoom)
	game.atlas.smooth_zoom_at(1.5, Vector2(800.0, 500.0))
	game.atlas.zoom = 1.25
	game.atlas.step(0.05, false)
	check(is_equal_approx(game.atlas.zoom, 1.25) and not game.atlas.is_camera_smoothing(), "Direct atlas.zoom assignment cancels stale smoothing safely")

	# Native HUD geometry and UI v2 drawer/modal lifecycle (legacy animation internals removed).
	game.atlas.reset_camera()
	game.atlas.selected_id = game.sim.capital_region()
	await frame()
	var lens_rect: Rect2 = ui.bottom_lens.get_dock_global_rect()
	var outliner_rect: Rect2 = ui.right_outliner.panel.get_global_rect()
	check(not lens_rect.intersects(outliner_rect), "Native bottom lens dock clears the right Outliner")

	game.switch_tab("overview")
	await frame()
	await _click_action("switch_tab", ["market"], "Open native market drawer from navigation action")
	check(ui.drawer_host.is_drawer_open() and ui.drawer_host.current_view_id == "market", "Native market action opens DrawerHost market view")
	game.switch_tab("overview")
	await frame()

	var outliner_was_visible: bool = ui.right_outliner.panel.visible
	game.toggle_right_panel()
	await frame()
	check(ui.right_outliner.panel.visible != outliner_was_visible, "Native Outliner toggle changes panel visibility")
	game.toggle_right_panel()
	await frame()
	check(ui.right_outliner.panel.visible == outliner_was_visible, "Native Outliner toggle restores panel visibility")

	game.open_modal("help")
	await frame()
	check(ui.modal_manager.active_modal == "help", "Native ModalManager opens help modal")
	game.close_modal()
	await frame()
	check(ui.modal_manager.active_modal == "", "Native ModalManager closes help modal cleanly")

	# Verify localized war play message in Simulation chronicle never leaks raw STATE_ or tag ID.
	game.start_country("USA")
	game.sim.treasury = 100000.0
	game.sim.influence = 100.0
	game.sim.start_play("MEX", "STATE_MEXICO")
	var last_msg: String = str(game.sim.conflict.state.get("last_message", ""))
	check(last_msg != "" and not ("STATE_" in last_msg) and not ("MEX" in last_msg), "Live Simulation conflict message localizes state & country IDs: %s" % last_msg)

	# Verify diplomacy & decisions UI contain zero raw STATE_ or raw country code leaks
	game.switch_tab("diplomacy")
	game._dispatch_action("set_dip_view", ["countries"])
	game._dispatch_action("set_dip_filter", ["all"])
	await frame()
	var raw_state_tips := 0
	for item_v in game.ui_v2.export_visible_action_buttons():
		var item: Dictionary = item_v
		if str(item.get("action", "")) == "begin_play" and ("STATE_" in str(item.get("tip", ""))):
			raw_state_tips += 1
	check(raw_state_tips == 0, "Diplomacy war-play tooltips contain zero raw STATE_ IDs (count=%d)" % raw_state_tips)
	var ProgressTab = preload("res://scripts/ui/tabs/tab_progress.gd")
	var DataRes = preload("res://scripts/game_data.gd")
	var raw_dec_tags := 0
	for d in DataRes.DECISIONS:
		if not ("ALL" in d.countries) and not ("UNRECOGNIZED" in d.countries):
			for sc in d.countries:
				if game.sim.country_name(str(sc)) == str(sc):
					raw_dec_tags += 1
	check(raw_dec_tags == 0 and ProgressTab != null, "Decision scope countries all resolve to localized display names (raw=%d)" % raw_dec_tags)

	# Verify zoom_at cursor anchor preservation & continuous multi-step interactive drag wrap across seam
	game.switch_tab("overview")
	for _ai in range(12):
		game._process(0.03)
	game.atlas.reset_camera()
	game.atlas.snap_camera()
	var dc_coord := Vector2(-77.0, 38.9)
	var scr_before: Vector2 = game.atlas.world_to_screen(game.atlas.project(dc_coord))
	game.atlas.zoom_at(1.85, scr_before)
	var scr_after: Vector2 = game.atlas.world_to_screen(game.atlas.project(dc_coord))
	check(scr_before.distance_to(scr_after) < 0.6, "zoom_at preserves world point directly under cursor (drift=%.3fpx)" % scr_before.distance_to(scr_after))

	game.atlas.zoom = 1.4
	game.atlas.pan = Vector2(game.atlas.world_width() * 0.5 - 240.0, 0.0)
	game.atlas.snap_camera()
	var fiji_world: Vector2 = game.atlas.project(Vector2(178.0, -17.8))
	var max_seam_step_err := 0.0
	for _di in range(6):
		var prev_sx: float = game.atlas.world_to_screen(fiji_world).x
		game.atlas.pan_by(Vector2(110.0, 0.0))
		game.atlas.step(0.016, false)
		var next_sx: float = game.atlas.world_to_screen(fiji_world).x
		max_seam_step_err = maxf(max_seam_step_err, absf((next_sx - prev_sx) - 110.0))
	check(max_seam_step_err < 1.5, "Multi-step drag wrap across +180 seam keeps continuous world_to_screen tracking (err=%.2fpx)" % max_seam_step_err)
	game.atlas.reset_camera()
	game.atlas.snap_camera()

	# Verify native HUD and all current drawer views fit under unscaled compact resolutions.
	var compact_sizes := [Vector2i(1120, 700), Vector2i(1280, 720), Vector2i(1120, 768)]
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	game.start_country("GBR")
	for vsz in compact_sizes:
		root.size = vsz
		ui.drawer_host.close_all()
		await frame()
		await frame()
		var view_rect := Rect2(Vector2.ZERO, game.size)
		var hud_oob := _native_button_oob_count()
		check(hud_oob == 0, "Unscaled %dx%d native HUD controls stay inside viewport (oob=%d)" % [vsz.x, vsz.y, hud_oob])

		var native_views := [
			["construction", "queue"], ["construction", "industry"], ["construction", "rural"], ["construction", "civic"],
			["market", "goods"], ["market", "partners"], ["market", "forex"],
			["budget", "overview"], ["budget", "monetary"],
			["population", "culture"], ["population", "migration"], ["population", "agitators"],
			["politics", "laws"], ["politics", "coalition"], ["politics", "institutions"], ["politics", "movements"],
			["technology", "tech"], ["technology", "companies"],
			["diplomacy", "countries"], ["diplomacy", "treaty_desk"], ["diplomacy", "blocs"], ["diplomacy", "colonies"],
			["statistics", "countries"], ["statistics", "states"],
			["military", "front"], ["military", "armies"], ["military", "fleets"], ["military", "commanders"],
			["journal", "entries"], ["journal", "decisions"], ["journal", "chronicle"],
		]
		var drawer_oob := 0
		for vp in native_views:
			var tname: String = vp[0]
			var sname: String = vp[1]
			match tname:
				"construction":
					ui.construction_panel.active_tab = sname
					ui.construction_panel.open(false)
				"market":
					ui.market_panel.active_tab = sname
					ui.market_panel.open(false)
				"budget":
					ui.budget_panel.active_tab = sname
					ui.budget_panel.open(false)
				"population":
					ui.population_panel.right_tab = sname
					ui.population_panel.open(false)
				"politics":
					ui.politics_panel.open(false, sname)
				"technology":
					if sname == "companies":
						ui.progress_panel.open_companies(false)
					else:
						ui.progress_panel.open_tech_tree(false)
				"diplomacy":
					ui.diplomacy_panel.open(false, sname)
				"statistics":
					ui.statistics_ledger.active_tab = sname
					ui.statistics_ledger.open(false)
				"military":
					ui.military_panel.open(false, sname)
				"journal":
					ui.progress_panel.journal_tab = sname
					ui.progress_panel.open_journal(false)
			await frame()
			if not ui.drawer_host.is_drawer_open() or not view_rect.encloses(ui.drawer_host.main_panel.get_global_rect()):
				drawer_oob += 1
			drawer_oob += _drawer_control_oob_count()
		check(drawer_oob == 0, "All %d native drawer views fit inside %dx%d viewport (oob=%d)" % [native_views.size(), vsz.x, vsz.y, drawer_oob])
	game.start_country("USA")

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(1600, 1000)
	game._sync_viewport_layout()
	await frame()

	# Native population overview, statistics ledger sorting/scrolling, and nested tooltip stack.
	ui.tooltip_overlay.clear_all()
	ui.population_panel.right_tab = "culture"
	game.switch_tab("population")
	await frame()
	await screenshot("41-society-strata")

	game.switch_tab("overview")
	await frame()
	await screenshot("41c-overview-bottom-dock")
	game.rank_mode = "countries"
	ui.statistics_ledger.active_tab = "countries"
	await _click_action("switch_tab", ["statistics"], "Open native Statistics Ledger")
	check(game.tab == "statistics" and ui.drawer_host.current_view_id == "statistics", "Native statistics navigation opens Statistics Ledger")
	await _click_text("威望", "Sort statistics by prestige", ui.statistics_ledger)
	check(ui.statistics_ledger.sort_col == "prestige" and ui.statistics_ledger.sort_desc, "Native prestige column click sorts descending")
	await _click_text("威望", "Toggle prestige sort direction", ui.statistics_ledger)
	check(ui.statistics_ledger.sort_col == "prestige" and not ui.statistics_ledger.sort_desc, "Native active prestige column click toggles ascending")
	await _click_text("GDP", "Sort statistics by GDP", ui.statistics_ledger, false)
	var ledger_scroll: ScrollContainer = null
	for c in _native_controls(ui.statistics_ledger):
		if c is ScrollContainer and c.is_visible_in_tree():
			ledger_scroll = c as ScrollContainer
			break
	check(ledger_scroll != null, "Native Statistics Ledger exposes a ScrollContainer")
	if ledger_scroll != null:
		ledger_scroll.scroll_vertical = 420
		await frame()
		check(ledger_scroll.scroll_vertical > 0.0, "Native Statistics Ledger scrolls through all-country rows")
		await screenshot("41d-statistics-ledger-scrolled")
		ledger_scroll.scroll_vertical = 0
	await screenshot("41b-statistics-ledger")
	await _click_text("全球核心州府榜", "Open native states GDP statistics ledger", ui.statistics_ledger, true)
	check(ui.statistics_ledger.active_tab == "states" and game.rank_mode == "states", "Native click opens states GDP statistics view")
	await screenshot("41e-statistics-states-gdp")

	game.switch_tab("overview")
	await frame()
	ui.tooltip_overlay.preview_now("tip:gdp", Rect2(440.0, 40.0, 100.0, 28.0))
	ui.tooltip_overlay.lock_current()
	ui.tooltip_overlay.open_nested("concept:building_va", 0)
	await frame()
	var tip_rects: Array[Rect2] = ui.tooltip_overlay.get_card_rects()
	var tip_oob := 0
	for sr in tip_rects:
		if sr.size.x < 100.0 or sr.position.x < 0.0 or sr.position.y < 72.0 or sr.end.x > game.size.x or sr.end.y > game.size.y:
			tip_oob += 1
	check(tip_rects.size() == 2 and tip_oob == 0, "Native nested tooltip cards render below top HUD and clamp inside viewport (oob=%d)" % tip_oob)
	await screenshot("42-nested-tooltip")
	ui.tooltip_overlay.clear_all()

	# Capture current native subviews (Migration, Movements, Armies, Fleets, Commanders).
	ui.population_panel.right_tab = "migration"
	game.switch_tab("population")
	await frame()
	await screenshot("43-society-migration")

	ui.politics_panel.open(false, "movements")
	await frame()
	await screenshot("44-politics-movements")

	ui.military_panel.open(false, "armies")
	await frame()
	await screenshot("45-military-armies")
	ui.military_panel.open(false, "fleets")
	await frame()
	await screenshot("46-military-fleets")
	ui.military_panel.open(false, "commanders")
	await frame()
	await screenshot("47-military-commanders")
	game.switch_tab("overview")

	# Dynamic modern border split & transfer live screenshot over Central Europe
	var rev_before: int = game.atlas.layers.labels_revision
	game.start_country("PRU")
	var dyn_child: String = str(game.sim.split_region("STATE_BRANDENBURG", "FRA", "南勃兰登堡托管区", "ns", 0.42))
	game.sim.transfer_region("STATE_POMERANIA", "RUS")
	game.atlas.focus_region("STATE_BRANDENBURG")
	game.atlas.zoom_at(1.8, Vector2(800, 500))
	game.atlas.sync_stage()
	await frame()
	check(game.atlas.layers.region_index.has(dyn_child) and game.atlas.layers._changed_owner_regions.has(dyn_child), "Live MapPainter reflects runtime split_region")
	check(game.atlas.layers.labels_revision > rev_before, "Runtime border split/transfer updates map-embedded label revision (%d > %d)" % [game.atlas.layers.labels_revision, rev_before])
	await screenshot("40-dynamic-split")

	# Regional screenshots inspecting curved/angled map-embedded country & state typography
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-65.0, -33.0), 1.45)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("48-south-america-chile")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(11.0, 52.0), 1.65)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("49-europe-nordics-med")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(118.0, 34.0), 1.45)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("50-east-asia-japan")

	# Subject map color rules & live autonomy flip verification in Atlas + Renderer
	game.start_country("GBR")
	game.switch_tab("overview")
	var layers = game.atlas.layers
	check(str(layers._baked_color_owners.get("STATE_AGRA__BIC", "")) == "GBR", "Baked Agra (BIC colony) uses GBR color")
	check(str(layers._baked_color_owners.get("STATE_CENTRAL_PROVINCES__HYD", "")) == "GBR", "Baked Hyderabad (vassal->BIC->GBR) uses GBR color")
	check(str(layers._baked_color_owners.get("STATE_PUNJAB__BHW", "")) == "BHW", "Baked Bahawalpur (protectorate) keeps own color")
	check(str(layers._baked_color_owners.get("STATE_ALAND", "")) == "RUS", "Baked Finland (RUS dominion) uses RUS color")
	check(str(layers._baked_color_owners.get("STATE_WALLACHIA", "")) == "WAL", "Baked Wallachia (TUR protectorate) keeps own color")
	check(str(layers._baked_color_owners.get("STATE_BUSAN", "")) == "KOR", "Baked Joseon (CHI protectorate) keeps own color")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(77.5, 13.5), 1.55)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("51-india-subjects")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(30.0, 26.5), 1.45)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("52-med-protectorates")

	game.sim.authority = 80.0
	check(game.sim.change_subject_autonomy("ION", 1), "UI test toggles Ionian Islands protectorate -> dominion")
	layers.sync_dynamic_world(game.sim)
	check("STATE_IONIAN_ISLANDS" in layers._changed_owner_regions, "Dynamic subject flip marks ION for live overlord recoloring")

	var label_all: Array = game.atlas._world_labels.get("all", [])
	check(label_all.size() >= 100, "World atlas built at least 100 embedded map labels (got %d)" % label_all.size())
	var opaque_labels := 0
	for litem in label_all:
		if float(litem.get("ink", Color.BLACK).a) >= 0.80:
			opaque_labels += 1
	check(opaque_labels == 0, "All map-embedded country and region labels use semi-transparent ink (< 0.80 alpha)")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-46.0, -18.0), 1.1)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("53-americas-brazil")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-2.0, 35.0), 1.45)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await screenshot("54-iberia-france")

	# --- Zoom-aware native Country/State inspectors, Daily HUD, Construction Queue & True 3D Diorama ---
	root.size = Vector2i(1600, 1000)
	game._sync_viewport_layout()
	game.start_country("GBR")
	if game.right_panel_open:
		game.toggle_right_panel()
	var fra_rgn: Dictionary = game.atlas.find_region("STATE_ILE_DE_FRANCE")
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(float(fra_rgn.center[0]), float(fra_rgn.center[1])), 2.2)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	var probe_pt := Vector2(800.0, 500.0)
	var hit_zout: String = game.atlas.hit_region(probe_pt)
	check(hit_zout != "" and game._sovereign_owner_for_region(hit_zout) != "", "Zoomed-out sovereign probe hits valid sovereign region (%s)" % hit_zout)
	game.paused = false
	game.sim_speed = 2
	game.speed = 2
	_map_click(probe_pt)
	for _mi in range(12):
		game._process(0.03)
	await frame()
	check(ui.drawer_host.current_view_id == "country_inspector" and game.modal == "", "Zoomed-out left-click opens native Country Inspector drawer")
	check(not game.paused and game.speed == 2 and game.sim_speed == 2, "Opening native Country Inspector preserves active game speed")
	await screenshot("55-country-inspector")
	ui.drawer_host.close_all()
	await frame()
	game.paused = true
	game.speed = 0
	game.sim_speed = 1

	# Zoom in (> MACRO_COUNTRY_SELECT_ZOOM) -> native State Inspector + 3D Diorama active.
	var hc_rgn: Dictionary = game.atlas.find_region("STATE_HOME_COUNTIES")
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(hc_rgn.center[0], hc_rgn.center[1]), 3.6)
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	await frame()
	var hit_zin: String = game.atlas.hit_region(probe_pt)
	check(hit_zin == "STATE_HOME_COUNTIES", "Zoomed-in map center hits target region cleanly (got %s)" % hit_zin)
	_map_click(probe_pt)
	for _mi in range(12):
		game._process(0.03)
	await frame()
	check(ui.drawer_host.current_view_id == "state_inspector" and game.inspected_region == "STATE_HOME_COUNTIES" and game.modal == "", "Zoomed-in left-click opens native State Inspector drawer")
	await screenshot("56-state-inspector")
	# Native State Buildings tile actions: build (+), queue cancel/minus (−), demolish (−), filter pills.
	var st_orig_tag: String = str(game.sim.player)
	var st_test_rid: String = str(game.inspected_region)
	if str(game.sim.owners.get(st_test_rid, "")) != st_orig_tag:
		for rk in game.sim.owners.keys():
			if str(game.sim.owners.get(str(rk), "")) == st_orig_tag:
				st_test_rid = str(rk)
				break
		game.open_state_modal(st_test_rid)
		await frame()
	var ui_bid: String = ""
	for bk in DataRes.BUILDINGS.keys():
		var bks := str(bk)
		var bsp: Dictionary = DataRes.BUILDINGS[bk]
		if bool(bsp.get("monument", false)) or bool(bsp.get("unique_state", false)):
			continue
		var bt := str(bsp.get("tech", ""))
		if bt == "" or (bt in game.sim.completed_tech):
			if int(game.sim.buildings.get(st_test_rid, {}).get(bks, 0)) == 0 and not (bks in DataRes.ARABLE_BUILDINGS) and game.sim.deposit_key_for_building(bks) == "":
				ui_bid = bks
				break
	if ui_bid != "":
		if not game.sim.buildings.has(st_test_rid):
			game.sim.buildings[st_test_rid] = {}
		var ui_saved_tr: float = game.sim.treasury
		var ui_saved_lv: int = int(game.sim.buildings[st_test_rid].get(ui_bid, 0))
		var ui_saved_priv: int = int(game.sim.private_levels.get(st_test_rid, {}).get(ui_bid, 0))
		game.sim.treasury = maxf(game.sim.treasury, 50000.0)
		var q_pre: int = game.sim.queued_building_count(st_test_rid, ui_bid)
		var ui_bname: String = str(DataRes.BUILDINGS[ui_bid].get("name", ui_bid))
		# Unbuilt (Lv.0) buildings are hidden inside the equal-sized "+" placeholder tile; clicking "+" opens the New Building Picker!
		var add_tile_btn := ui.drawer_host.find_child("AddNewBuildingBtn", true, false) as Button
		check(add_tile_btn != null, "Equal-sized '+' New Building placeholder tile is visible in centered State Inspector")
		if add_tile_btn != null:
			add_tile_btn.emit_signal("pressed")
			await frame()
		check(ui.state_panel.new_bld_picker_open, "Clicking '+' placeholder tile opens New Building Picker")
		var pick_btn := ui.drawer_host.find_child("PickBuildBtn_" + ui_bid, true, false) as Button
		check(pick_btn != null, "New Building Picker lists unbuilt %s (%s)" % [ui_bname, ui_bid])
		if pick_btn != null:
			pick_btn.emit_signal("pressed")
			await frame()
		check(game.sim.queued_building_count(st_test_rid, ui_bid) == q_pre + 1, "New Building Picker queues project for %s and closes picker" % ui_bid)
		await _click_tile_action(ui_bname, "−", "Cancel queued project from native State Buildings tile")
		check(game.sim.queued_building_count(st_test_rid, ui_bid) == q_pre, "Native State Buildings tile minus cancels latest queued project")
		game.sim.buildings[st_test_rid][ui_bid] = maxi(2, ui_saved_lv + 1)
		ui.state_panel.open(st_test_rid, false)
		await frame()
		var dem_pre: int = int(game.sim.buildings[st_test_rid][ui_bid])
		await _click_tile_action(ui_bname, "−", "Demolish from native State Buildings tile")
		check(int(game.sim.buildings[st_test_rid].get(ui_bid, 0)) == dem_pre - 1, "Native State Buildings tile minus demolishes one building level")
		await _click_text("工业", "State Buildings industry filter", ui.state_panel, true)
		check(ui.state_panel.bld_filter == "工业", "Native State Buildings filter pill switches to '工业'")
		await _click_text("全部已建", "State Buildings all built filter", ui.state_panel, true)
		check(ui.state_panel.bld_filter == "all", "Native State Buildings filter pill resets to 'all'")
		if ui_saved_lv > 0:
			game.sim.buildings[st_test_rid][ui_bid] = ui_saved_lv
		else:
			game.sim.buildings[st_test_rid].erase(ui_bid)
		if ui_saved_priv > 0:
			game.sim.private_levels[st_test_rid][ui_bid] = ui_saved_priv
		elif game.sim.private_levels.has(st_test_rid):
			game.sim.private_levels[st_test_rid].erase(ui_bid)
		game.sim.treasury = ui_saved_tr
		game.sim.recalculate()
	ui.drawer_host.close_all()
	await frame()

	# Verify clicking open ocean resets selected_id cleanly to no selection.
	game.atlas.selected_id = "STATE_HOME_COUNTIES"
	check(game.atlas.selected_id != "", "A region remains selected prior to clicking ocean")
	game.atlas.camera.focus_point(Vector2(-35.0, 25.0), 2.5)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	var ocean_pt := Vector2(700.0, 500.0)
	var ocean_hit: String = game.atlas.hit_region(ocean_pt)
	check(ocean_hit == "", "Atlantic probe point hits open ocean cleanly (hit='%s')" % ocean_hit)
	_map_click(ocean_pt)
	await frame()
	check(game.atlas.selected_id == "", "Clicking open ocean resets selected_id cleanly to empty ('%s')" % game.atlas.selected_id)

	# Verify True 3D Diorama meshes, relief heightmap & animations across Europe, East Asia & Andes
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(3.2, 41.2), 14.5)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.18, true)
	await frame()
	var dio = game.atlas.diorama
	check(dio._active, "True 3D Diorama SubViewport activates past the delayed 10.50 threshold")
	check(dio._relief_ready, "3D land mask & mountain relief texture baked from vector polygons")
	check(dio.mm_total_count("city_west") > 50, "3D Western cultural urban hubs instanced (%d)" % dio.mm_total_count("city_west"))
	check(dio.mm_total_count("city_block_west") > 80, "3D data-driven Western urban street blocks instanced (%d)" % dio.mm_total_count("city_block_west"))
	check(dio.mm_total_count("city_asian") > 20, "3D East Asian pagoda hubs instanced (%d)" % dio.mm_total_count("city_asian"))
	check(dio._mm_nodes["bldg_factory"].multimesh.instance_count > 10, "3D industrial factories instanced (%d)" % dio._mm_nodes["bldg_factory"].multimesh.instance_count)
	check(dio.mm_total_count("infra_rail") > 0, "3D inter-state railways instanced (%d)" % dio.mm_total_count("infra_rail"))
	check(dio._mm_nodes["fx_smoke"].multimesh.instance_count > 0, "Animated 3D smoke plumes active (%d)" % dio._mm_nodes["fx_smoke"].multimesh.instance_count)
	check(dio._mm_nodes["fx_ship"].multimesh.instance_count > 0, "Animated 3D oceanic steamships active (%d)" % dio._mm_nodes["fx_ship"].multimesh.instance_count)
	check(dio._cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "3D Diorama uses true perspective camera projection")
	check(dio._border_state == null or not dio._border_state.visible, "3D internal state borders hidden cleanly in 3D view")
	check(dio._river_chunks.size() >= 8, "3D fine vector river chunks built (%d)" % dio._river_chunks.size())
	check(dio._water_tex != null, "3D water/lake/wetland mask texture active")

	# Verify strict 1:1 State Building -> 3D Diorama Building sync & zero-building single-center fallback
	var zero_rid := "STATE_ALBERTA__BLF"
	check(dio.state_3d_building_count(zero_rid) == 0 and dio.state_3d_total_building_count(zero_rid) == 1, "Zero-building state retains strictly 1 central 3D building (bldg=%d, total=%d)" % [dio.state_3d_building_count(zero_rid), dio.state_3d_total_building_count(zero_rid)])
	var hc_rid := "STATE_HOME_COUNTIES"
	var hc_b0: Dictionary = (game.sim.buildings.get(hc_rid, {}) as Dictionary).duplicate(true)
	var before_3d_hc: int = dio.state_3d_building_count(hc_rid)
	var before_sky_n: int = dio._mm_nodes["bldg_skyscraper"].multimesh.instance_count
	var before_oil_n: int = dio._mm_nodes["bldg_oil"].multimesh.instance_count
	var before_saw_n: int = dio._mm_nodes["bldg_sawmill"].multimesh.instance_count
	game.sim.buildings[hc_rid]["skyscraper"] = int(game.sim.buildings[hc_rid].get("skyscraper", 0)) + 1
	game.sim.buildings[hc_rid]["oil_well"] = int(game.sim.buildings[hc_rid].get("oil_well", 0)) + 1
	game.sim.buildings[hc_rid]["logging"] = int(game.sim.buildings[hc_rid].get("logging", 0)) + 1
	game.sim.topology_rev += 1
	game.atlas.sync_stage()
	await frame()
	var after_3d_hc: int = dio.state_3d_building_count(hc_rid)
	check(after_3d_hc == before_3d_hc + 3 and dio.state_3d_total_building_count(hc_rid) == after_3d_hc, "Adding 3 state buildings spawns strictly +3 3D buildings (%d -> %d)" % [before_3d_hc, after_3d_hc])
	check(dio._mm_nodes["bldg_skyscraper"].multimesh.instance_count > before_sky_n, "Building skyscraper spawns 3D Art Deco skyscraper mesh (%d -> %d)" % [before_sky_n, dio._mm_nodes["bldg_skyscraper"].multimesh.instance_count])
	check(dio._mm_nodes["bldg_oil"].multimesh.instance_count > before_oil_n, "Building oil_well spawns 3D oil derrick mesh (%d -> %d)" % [before_oil_n, dio._mm_nodes["bldg_oil"].multimesh.instance_count])
	check(dio._mm_nodes["bldg_sawmill"].multimesh.instance_count > before_saw_n, "Building logging spawns 3D sawmill mesh (%d -> %d)" % [before_saw_n, dio._mm_nodes["bldg_sawmill"].multimesh.instance_count])
	game.sim.buildings[hc_rid] = {}
	game.sim.topology_rev += 1
	game.atlas.sync_stage()
	await frame()
	check(dio.state_3d_building_count(hc_rid) == 0 and dio.state_3d_total_building_count(hc_rid) == 1, "Demolishing all buildings in a state retains strictly 1 central 3D building (bldg=%d, total=%d)" % [dio.state_3d_building_count(hc_rid), dio.state_3d_total_building_count(hc_rid)])
	game.sim.buildings[hc_rid] = hc_b0
	game.sim.topology_rev += 1
	game.atlas.sync_stage()
	await frame()
	check(dio.state_3d_building_count(hc_rid) == before_3d_hc, "Removing state buildings cleanly reverts 3D building count (%d == %d)" % [dio.state_3d_building_count(hc_rid), before_3d_hc])

	await screenshot("57-3d-london-ruhr")

	# Deep Closeup Oblique Vista over London & Home Counties (1200% zoom)
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-0.1414, 43.3507), 12.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	var center_hit: String = game.atlas.hit_region(Vector2(800, 500))
	check(center_hit == "STATE_HOME_COUNTIES", "3D perspective raycast hits London/Home Counties accurately at 1200%% zoom (%s)" % center_hit)
	await screenshot("61-3d-london-closeup")

	# Ultra-deep 4800% Street-level Diorama Closeup over London
	game.atlas._sync_camera()
	game.atlas.tilt_offset_deg = -4.0
	game.atlas.camera.focus_point(Vector2(-0.1414, 43.3507), 48.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	var ultra_hit: String = game.atlas.hit_region(Vector2(800, 500))
	check(ultra_hit == "STATE_HOME_COUNTIES", "3D perspective raycast hits London accurately at 4800%% street-level diorama zoom (%s)" % ultra_hit)
	await screenshot("64-3d-london-ultra-2200")
	game.atlas.tilt_offset_deg = 0.0

	# Deep Closeup + Max Zoom Reachability Check over Kanto / Tokyo Bay (1150% zoom & 5600% test)
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(139.9792, 25.0196), 56.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	check(game.atlas.zoom >= 54.0, "Deep 5600%% closeup zoom reachable without 600%% restriction (%.1f)" % game.atlas.zoom)
	game.atlas.camera.focus_point(Vector2(139.9792, 25.0196), 11.5)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	var kanto_hit: String = game.atlas.hit_region(Vector2(800, 500))
	check(kanto_hit == "STATE_KANTO", "3D perspective raycast hits Kanto accurately at 1150%% zoom (%s)" % kanto_hit)
	await screenshot("62-3d-kanto-closeup")

	# Oblique Horizon Alpine Vista with manual tilt offset (-8 deg) over Switzerland / Lombardy
	game.atlas._sync_camera()
	game.atlas.tilt_offset_deg = -8.0
	game.atlas.camera.focus_point(Vector2(8.8447, 37.8829), 14.5)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("63-3d-alps-horizon")
	game.atlas.tilt_offset_deg = 0.0

	# Verify 3D Drag Stability: exact PlaneMesh lattice lock + flat datum + skirt quad-snap + zero pitch wobble
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(9.0, 38.0), 12.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()
	var drag_dio = game.atlas.diorama
	var core_verts: PackedVector3Array = drag_dio._core_plane.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var actual_step_x: float = absf(core_verts[1].x - core_verts[0].x)
	var expected_step_x: float = drag_dio._core_plane.size.x / float(drag_dio.CORE_SUB_W + 1)
	check(absf(actual_step_x - expected_step_x) < 1e-4, "PlaneMesh actual X quad spacing matches (subdivide + 1) (%.5f vs %.5f)" % [actual_step_x, expected_step_x])
	var world_step_x: float = actual_step_x * drag_dio._terrain_core.scale.x
	var wx0: float = drag_dio._terrain_core.position.x
	var wz0: float = drag_dio._terrain_core.position.z
	var step_z: float = drag_dio._core_plane.size.y / float(drag_dio.CORE_SUB_D + 1)
	var world_step_z: float = step_z * drag_dio._terrain_core.scale.z
	var center_v: Vector3 = core_verts[(drag_dio._core_plane.subdivide_depth + 2) / 2 * (drag_dio._core_plane.subdivide_width + 2) + (drag_dio._core_plane.subdivide_width + 2) / 2]
	check(absf(center_v.x) < 0.002 * actual_step_x and absf(center_v.z) < 0.002 * step_z, "Odd PlaneMesh subdivision places center vertex on origin within float32 tolerance (%.5f, %.5f)" % [center_v.x, center_v.z])
	var skirt_wx0: float = drag_dio._terrain_skirt.position.x
	var skirt_step_x: float = drag_dio._terrain_skirt.mesh.size.x / float(drag_dio.SKIRT_SUB_W + 1)
	var min_ty: float = drag_dio._last_target.y
	var max_ty: float = drag_dio._last_target.y
	var min_py: float = drag_dio._cam.global_transform.basis.z.y
	var max_py: float = min_py
	var max_lat_err := 0.0
	var max_skirt_err := 0.0
	game.dragging = true
	game.atlas.pan_dragging = true
	for _si in range(48):
		game.atlas.pan_by(Vector2(17.5, -7.25))
		var dx_steps: float = (drag_dio._terrain_core.position.x - wx0) / world_step_x
		var dz_steps: float = (drag_dio._terrain_core.position.z - wz0) / world_step_z
		var sx_steps: float = (drag_dio._terrain_skirt.position.x - skirt_wx0) / skirt_step_x
		max_lat_err = maxf(max_lat_err, maxf(absf(dx_steps - roundf(dx_steps)), absf(dz_steps - roundf(dz_steps))))
		max_skirt_err = maxf(max_skirt_err, absf(sx_steps - roundf(sx_steps)))
		min_ty = minf(min_ty, drag_dio._last_target.y)
		max_ty = maxf(max_ty, drag_dio._last_target.y)
		var fz_y: float = drag_dio._cam.global_transform.basis.z.y
		min_py = minf(min_py, fz_y)
		max_py = maxf(max_py, fz_y)
	game.atlas.finish_pan()
	game.dragging = false
	check(max_lat_err < 0.002, "3D terrain core vertices stay locked on exact world lattice across pan snaps (err=%.5f quads)" % max_lat_err)
	check(max_skirt_err < 0.002, "3D terrain skirt snaps to its own quad lattice during pan (err=%.5f quads)" % max_skirt_err)
	check(max_ty - min_ty < 0.01 and max_py - min_py < 0.0005, "Alps 12x pan drag maintains flat datum & pitch stability (dy=%.4f, dpitch=%.5f)" % [max_ty - min_ty, max_py - min_py])

	# Also verify ultra-closeup street drag across steep Alps (38x) smoothly clears peaks without pitch wobble
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(7.0, 37.9), 38.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	var prev_st_y: float = drag_dio._last_target.y
	var max_step_dy := 0.0
	var min_clear := 999.0
	game.dragging = true
	game.atlas.pan_dragging = true
	for _ui in range(28):
		game.atlas.pan_by(Vector2(14.0, 4.0))
		max_step_dy = maxf(max_step_dy, absf(drag_dio._last_target.y - prev_st_y))
		prev_st_y = drag_dio._last_target.y
		min_clear = minf(min_clear, drag_dio._cam.position.y - drag_dio._ground_y(drag_dio._cam.position.x, drag_dio._cam.position.z))
	game.atlas.finish_pan()
	game.dragging = false
	check(max_step_dy < 0.45 and min_clear >= 2.5, "Alpine 38x street pan drag stays smooth & clears mountain peaks (step_dy=%.3f, clear=%.2f)" % [max_step_dy, min_clear])

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(138.0, 26.5), 3.15)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("58-3d-east-asia-kanto")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-68.5, -28.0), 2.75)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("59-3d-andes-mountains")

	# Desert + Fine Nile River Valley & Riverbanks (Terrain lens view so natural biomes/rivers shine)
	var prev_layer_mode: String = game.atlas.layer
	game.set_layer("terrain")
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(31.2, 18.0), 4.6)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("65-3d-nile-sahara-rivers")

	# Great Lakes, Forests & Wetlands Vista
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-84.0, 34.0), 3.6)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("66-3d-greatlakes-wetland")

	# Close-up Material Verification: Sahara Erg Dunes / Sandstone Cliffs & Appalachian Canopy Forests
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(22.0, 14.0), 14.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("67-3d-sahara-dunes-closeup")

	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(-78.0, 31.0), 14.0)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	game.atlas.step(0.25, true)
	await frame()
	await screenshot("68-3d-appalachian-forest-closeup")

	var pine_n: int = drag_dio.mm_total_count("prop_pine")
	var leaf_n: int = drag_dio.mm_total_count("prop_broadleaf")
	var palm_n: int = drag_dio.mm_total_count("prop_palm")
	check(pine_n >= 2000 and leaf_n >= 1500 and palm_n >= 400, "Global 3D woodland groves densely populated (pine=%d, broadleaf=%d, palm=%d)" % [pine_n, leaf_n, palm_n])
	var rock_n: int = drag_dio.mm_total_count("prop_coastal_rock")
	var wave_vis: int = drag_dio._mm_nodes["fx_surf_wave"].multimesh.visible_instance_count
	var spray_vis: int = drag_dio._mm_nodes["fx_sea_spray"].multimesh.visible_instance_count
	var spark_vis: int = drag_dio._mm_nodes["fx_water_sparkle"].multimesh.visible_instance_count
	var gull_vis: int = drag_dio._mm_nodes["fx_seagull"].multimesh.visible_instance_count
	check(rock_n >= 400 and wave_vis > 0 and spray_vis > 0 and spark_vis > 0 and gull_vis > 0, "3D coastal sea-stacks & particle layers active along shoreline (rocks=%d, waves=%d, spray=%d, sparkles=%d, gulls=%d)" % [rock_n, wave_vis, spray_vis, spark_vis, gull_vis])
	var has_v3_post: bool = drag_dio._mat_post != null and drag_dio._border_front != null and drag_dio._mm_nodes.has("infra_bridge") and drag_dio._mm_nodes.has("fx_train_car") and drag_dio._mm_nodes.has("prop_war_camp")
	var bridge_n: int = drag_dio._mm_nodes["infra_bridge"].multimesh.instance_count
	check(has_v3_post and bridge_n >= 0, "Victoria 3 3D upgrade stack initialized (tilt-shift postFX, burning war front, articulated trains, bridges=%d)" % bridge_n)

	game.set_layer(prev_layer_mode)
	game.atlas._sync_camera()
	game.atlas.camera.focus_point(Vector2(10.0, 38.0), 2.2)
	game.atlas.camera.snap_smooth()
	game.atlas._pull_camera()
	game.atlas.sync_stage()
	await frame()

	# Verify Daily Advance + Construction Queue Overhaul UI
	var prev_day: int = game.sim.day
	game.advance_day()
	check(game.sim.day == prev_day + 1 and game.paused, "Daily step advances calendar by 1 day cleanly without unpausing")
	game.switch_tab("construction")
	game.atlas.selected_id = game.sim.capital_region()
	game.sim.treasury = 500000.0
	for _bi in range(7):
		game.build("farm")
	check(game.sim.queue.size() >= 7, "Construction queue accepts >6 projects seamlessly (%d)" % game.sim.queue.size())
	game.toggle_gov_construction()
	check(game.sim.gov_construction_paused, "Construction queue toggles gov pause state cleanly")
	game.toggle_gov_construction()
	await frame()
	await screenshot("60-construction-queue-daily-hud")

	# Verify native State Inspector deposits and reserve UI (Potosi under Bolivia).
	game.start_country("BOL")
	await frame()
	game.open_state_modal("STATE_POTOSI")
	await frame()
	check(ui.drawer_host.current_view_id == "state_inspector" and game.inspected_region == "STATE_POTOSI" and game.modal == "", "Native State Inspector opens on STATE_POTOSI")
	check(game.sim.used_deposit_levels("STATE_POTOSI", "silver") >= 1 and int(game.sim.regions_meta["STATE_POTOSI"].resources.get("silver", 0)) >= 8, "STATE_POTOSI inspector displays active silver mine usage vs reserve capacity")
	var oob_pot := _drawer_control_oob_count()
	check(oob_pot == 0, "All native controls inside 1600x1000 bounds on STATE_POTOSI inspector (oob=%d)" % oob_pot)
	await screenshot("38-state-deposits")
	ui.drawer_host.close_all()
	await frame()

	# Native construction sector navigation replaces legacy macro/national views.
	game.start_country("GBR")
	game.sim.treasury = 500000.0
	game.switch_tab("construction")
	await frame()
	await _click_text("城市工业", "Native construction industry sector", ui.construction_panel, true)
	check(ui.construction_panel.active_tab == "industry" and ui.drawer_host.current_view_id == "construction", "Native click opens construction industry sector")
	await screenshot("02b-construction-industry")
	await _click_text("农林矿牧", "Native construction rural sector", ui.construction_panel, true)
	check(ui.construction_panel.active_tab == "rural", "Native click opens construction rural sector")
	await screenshot("02c-construction-rural")

	# Verify Observer Mode default-on and AI auto-interaction.
	check(game.observer_mode and game.sim.observer_mode, "Observer Mode defaults to ON at startup and syncs across start_country")
	game._dispatch_action("toggle_observer_mode", [])
	check(not game.observer_mode and not game.sim.observer_mode, "toggle_observer_mode switches Observer Mode OFF cleanly")
	game._dispatch_action("toggle_observer_mode", [])
	check(game.observer_mode and game.sim.observer_mode, "toggle_observer_mode switches Observer Mode back ON cleanly")
	game.sim.active_event = {"id": "test_obs_ev", "title": "内阁议案", "body": "测试自动处理", "tag": "内政", "a": "批准", "a_effect": "稳定+1", "b": "搁置", "b_effect": "权威+1"}
	game.sim.research = ""
	game.sim.gov_construction_paused = true
	game.sim.queue.clear()
	game.sim.treasury = 120000.0
	game.sim.tick_observer_ai()
	check(game.sim.active_event.is_empty() and game.sim.research != "" and not game.sim.gov_construction_paused and not game.sim.queue.is_empty(), "Observer AI auto-resolves pending events, picks research, unpauses & queues construction")

	game.switch_tab("market")
	await frame()
	check(ui.drawer_host.current_view_id == "market", "Native market drawer remains available after Observer AI actions")

	# Verify native 3-option Event Modal and Mass Migration view routing.
	game.switch_tab("overview")
	var CommonEventsRef = preload("res://scripts/data/common_events.gd")
	var ev3_spec: Dictionary = CommonEventsRef.get_by_id("railroad_boom")
	game.sim.active_event = CommonEventsRef.build_payload(game.sim, ev3_spec)
	game.open_modal("event")
	await frame()
	check(ui.modal_manager.active_modal == "event", "Native 3-option event modal opens cleanly")
	var opt2_label: String = str(ev3_spec.get("c", ""))
	await _click_text(opt2_label, "Choose third native event option", ui.modal_manager.card_holder)
	await frame()
	check(game.sim.active_event.is_empty() and ui.modal_manager.active_modal == "", "Native third event option resolves and closes modal cleanly")

	var test_wave := {
		"id": "ui_mm_test", "target_region": "STATE_NEW_YORK", "target_name": "纽约",
		"origin_cid": "GBR", "origin_name": "不列颠", "culture": "irish", "culture_zh": "爱尔兰",
		"remaining_weeks": 16, "total_weeks": 20, "weekly_m": 0.005, "absorbed_k": 12.0, "acceptance": 62,
	}
	game.sim.mass_migrations = [test_wave]
	game.migration_banner = {
		"id": "ui_mm_test", "target_region": "STATE_NEW_YORK", "target_name": "纽约",
		"origin_cid": "GBR", "origin_name": "不列颠", "culture_zh": "爱尔兰", "weekly_k": 5.0, "weeks": 20,
		"text": "爱尔兰移民正在迁入纽约",
	}
	game.migration_banner_time = 8.0
	await frame()
	check(ui.top_hud._banner_pill.visible, "Native HUD displays the Mass Migration notification banner")
	game._dispatch_action("open_migration_view", [])
	await frame()
	check(game.tab == "population" and ui.population_panel.right_tab == "migration", "open_migration_view switches to native population migration panel")
	game._dispatch_action("dismiss_migration_banner", [])
	check(game.migration_banner.is_empty() and is_zero_approx(game.migration_banner_time), "dismiss_migration_banner clears migration notification banner cleanly")
	game.sim.mass_migrations.clear()

	game.switch_tab("overview")
	await frame()

	# Measure real sustained OpenGL3 frame rate across 36 frames of active map rendering
	game.atlas.focus_country("GBR")
	game.atlas.zoom_at(1.2, Vector2(800, 500))
	await frame()
	var fps_t0 := Time.get_ticks_usec()
	for _fi in range(36):
		await process_frame
	var fps_dt := maxf(0.001, float(Time.get_ticks_usec() - fps_t0) / 1000000.0)
	var measured_fps := 36.0 / fps_dt
	print("LIVE_OPENGL3_FPS: %.1f (engine=%.1f)" % [measured_fps, Engine.get_frames_per_second()])
	check(measured_fps >= 30.0, "OpenGL3 map viewport sustains responsive real-time frame rate (%.1f FPS)" % measured_fps)

	# Measure active pan-drag frame rate and unpaused simulation tick frame rate
	game.dragging = true
	game.atlas.pan_dragging = true
	var drag_t0 := Time.get_ticks_usec()
	for _di in range(30):
		game.atlas.pan_by(Vector2(14.0, -6.0))
		await process_frame
	var drag_dt := maxf(0.001, float(Time.get_ticks_usec() - drag_t0) / 1000000.0)
	var drag_fps := 30.0 / drag_dt
	game.atlas.finish_pan()
	game.dragging = false
	print("LIVE_DRAG_FPS: %.1f" % drag_fps)
	check(drag_fps >= 30.0, "Active continuous map pan-drag sustains responsive frame rate (%.1f FPS)" % drag_fps)

	game.paused = false
	game.sim_speed = 3
	var tick_t0 := Time.get_ticks_usec()
	for _ti in range(30):
		await process_frame
	var tick_dt := maxf(0.001, float(Time.get_ticks_usec() - tick_t0) / 1000000.0)
	var tick_fps := 30.0 / tick_dt
	game.paused = true
	print("LIVE_TICK_FPS: %.1f" % tick_fps)
	check(tick_fps >= 25.0, "Unpaused active daily/weekly tick loop sustains smooth frame rate (%.1f FPS)" % tick_fps)

	print("UI TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Native Victoria 3 UI v2 Verification Suite (grows incrementally across Phases 1–5).

const TooltipFormatters = preload("res://scripts/interface/core/tooltip_formatters.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const Data = preload("res://scripts/game_data.gd")

var game
var failures: Array[String] = []
var checks: int = 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)
		print("FAIL: ", msg)


func _initialize() -> void:
	call_deferred("run")


func frame() -> void:
	await process_frame
	await process_frame


func _collect_visible_medallions(node: Node, out: Array[Button]) -> void:
	if node is Button:
		var b := node as Button
		if b.is_visible_in_tree():
			var tv: String = str(b.theme_type_variation)
			if tv in ["RoundNavButton", "CloseMedallionButton"] or b.name.begins_with("Lens_") or b.name in ["LocationFinderBtn", "AlertMedallion"]:
				out.append(b)
	for ch in node.get_children():
		_collect_visible_medallions(ch, out)


func _assert_square_medallions(ui, label: String) -> void:
	var btns: Array[Button] = []
	_collect_visible_medallions(ui, btns)
	var bad := 0
	var bad_info := ""
	for b in btns:
		var r: Rect2 = b.get_global_rect()
		if absf(r.size.x - r.size.y) > 2.0:
			bad += 1
			bad_info += "%s(%.0fx%.0f) " % [b.name, r.size.x, r.size.y]
	check(bad == 0, "[%s] All circular medallions maintain 1:1 aspect ratio (%s)" % [label, bad_info.strip_edges()])


func _assert_no_ui_overlaps(ui, label: String) -> void:
	var named_rects: Array = []
	var th = ui.top_hud
	var ln = ui.left_nav
	var bl = ui.bottom_lens
	var mh = ui.map_mode_hub
	var ro = ui.right_outliner
	var dh: DrawerHost = ui.drawer_host
	if th != null and th.is_visible_in_tree():
		for pr in [
			["TopLeftBar", th.left_bar],
			["AlertMedallion", th.alert_btn],
			["TopRightBar", th.right_bar],
			["ConstructionCapsule", th.construction_capsule],
		]:
			var c: Control = pr[1]
			if c != null and c.is_visible_in_tree():
				named_rects.append([pr[0], c.get_global_rect()])
	if ln != null and ln.is_visible_in_tree() and ln.rail_panel.is_visible_in_tree():
		named_rects.append(["LeftRailPanel", ln.rail_panel.get_global_rect()])
	if ro != null and ro.is_visible_in_tree():
		for pr2 in [
			["OutlinerHeaderBar", ro.toggle_bar],
			["OutlinerPanel", ro.panel],
			["ChronicleTicker", ro.ticker_panel],
		]:
			var c2: Control = pr2[1]
			if c2 != null and c2.is_visible_in_tree():
				named_rects.append([pr2[0], c2.get_global_rect()])
	if bl != null and bl.is_visible_in_tree():
		for pr3 in [
			["LensDockPanel", bl.dock_panel],
			["LensActionTray", bl.tray_panel],
		]:
			var c3: Control = pr3[1]
			if c3 != null and c3.is_visible_in_tree():
				named_rects.append([pr3[0], c3.get_global_rect()])
	if mh != null and mh.is_visible_in_tree():
		for pr4 in [
			["LocationFinderBtn", mh.finder_btn],
			["MapModeBar", mh.mode_bar],
			["MapModesPopover", mh.mode_popover],
		]:
			var c4: Control = pr4[1]
			if c4 != null and c4.is_visible_in_tree():
				named_rects.append([pr4[0], c4.get_global_rect()])
	if dh != null and dh.is_drawer_open():
		if dh.main_panel.is_visible_in_tree():
			named_rects.append(["MainDrawerPanel", dh.main_panel.get_global_rect()])
		if dh.sub_open and dh.sub_panel.is_visible_in_tree():
			named_rects.append(["SubInspectorPanel", dh.sub_panel.get_global_rect()])

	var hits: Array[String] = []
	for i in range(named_rects.size()):
		var n1: String = str(named_rects[i][0])
		var r1: Rect2 = named_rects[i][1]
		for j in range(i + 1, named_rects.size()):
			var n2: String = str(named_rects[j][0])
			var r2: Rect2 = named_rects[j][1]
			# Skip intentional flush seams between coupled bar+subpanel containers
			if (n1 == "TopRightBar" and n2 == "ConstructionCapsule") or (n1 == "OutlinerHeaderBar" and n2 == "OutlinerPanel") or (n1 == "LensDockPanel" and n2 == "LensActionTray"):
				continue
			if r1.grow(-1.5).intersects(r2.grow(-1.5)):
				hits.append("%s x %s" % [n1, n2])
	check(hits.is_empty(), "[%s] Zero overlap across active UI panels (%s)" % [label, ", ".join(hits)])


func run() -> void:
	root.title = "Manifest Destiny - UI v2 Verification"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()

	check(game.atlas.selected_id == "" and game.atlas.selected_country == game.preview_country, "Launch starts in country_select highlighting whole preview country (%s) with no single state (%s)" % [game.atlas.selected_country, game.atlas.selected_id])

	game.start_country("USA")
	await frame()

	var ui = game.ui_v2
	check(game.atlas.selected_id == "" and game.atlas.selected_country == "" and not ui.drawer_host.is_drawer_open(), "Game start begins with NO selected province or country and no open drawer")
	check(ui != null, "UIRootV2 mounted cleanly on ManifestDestiny")
	check(ui.vtheme != null and ui.vtheme.godot_theme != null, "Vic3Theme builds native Godot Theme")
	check(ui.tooltip_overlay != null and ui.drawer_host != null, "TooltipOverlay and DrawerHost initialized")

	# ── 1. Phase 1 Priority: TooltipFormatters & Concept/Entity Link Bus ──
	var required_tips := [
		"tip:gdp", "tip:treasury", "tip:bureaucracy", "tip:authority", "tip:influence",
		"tip:convoys", "tip:construction", "tip:innovation", "tip:legitimacy", "tip:sol",
		"tip:lit", "tip:radicals", "tip:loyalists", "tip:prestige", "tip:infamy",
		"tip:good:steel", "tip:good:coal", "tip:law_group:economic_system", "tip:ig:工业家",
		"tip:country:GBR", "tip:decree:road_maintenance", "tip:lens:production", "tip:map_mode:political",
		"concept:legitimacy", "concept:clout", "concept:approval", "concept:law_enactment",
		"concept:tariffs", "concept:colonization", "concept:convoys", "concept:innovation",
		"concept:decrees", "concept:lenses", "concept:map_modes", "concept:treaties",
	]
	for tk in required_tips:
		var d: Dictionary = TooltipFormatters.resolve(tk, game)
		check(not d.is_empty() and str(d.get("title", "")) != "", "TooltipFormatters resolves '%s'" % tk)

	# Rich inline markup conversion
	var rtl: RichTextLabel = TooltipBinder.make_linked_text("[c=concept:legitimacy]合法性[/c] 与 [e=country:GBR]大英帝国[/e]", ui.tooltip_overlay)
	check(rtl.text.contains("#e8c474") and rtl.text.contains("url=concept:legitimacy"), "TooltipBinder renders amber-gold concept link")
	check(rtl.text.contains("#7ec6e0") and rtl.text.contains("url=entity:country:GBR"), "TooltipBinder renders cyan entity jump link")
	rtl.queue_free()

	# 4-layer nested tooltip stacking & zero-OOB verification across resolutions
	var res_list: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 1000), Vector2i(1920, 1080), Vector2i(2560, 1080)]
	for sz in res_list:
		root.size = sz
		await frame()
		ui.tooltip_overlay.preview_now("tip:gdp", Rect2(180.0, 42.0, 90.0, 26.0))
		ui.tooltip_overlay.lock_current()
		ui.tooltip_overlay.open_nested("concept:building_va", 0)
		ui.tooltip_overlay.open_nested("concept:professions", 1)
		ui.tooltip_overlay.open_nested("concept:strata_sol", 2)
		await frame()
		var rects: Array[Rect2] = ui.tooltip_overlay.get_card_rects()
		check(rects.size() == 4, "4-layer nested tooltip stack renders at %dx%d (got %d)" % [sz.x, sz.y, rects.size()])
		var oob := 0
		var vp_r := Rect2(Vector2.ZERO, ui.get_viewport_rect().size)
		for cr in rects:
			if cr.position.x < -1.0 or cr.position.y < -1.0 or cr.end.x > vp_r.end.x + 1.0 or cr.end.y > vp_r.end.y + 1.0:
				oob += 1
		check(oob == 0, "All 4 nested tooltip cards remain inside viewport at %dx%d (oob=%d)" % [sz.x, sz.y, oob])
		ui.tooltip_overlay.clear_all()
		await frame()

	# Entity activation routing from tooltip
	root.size = Vector2i(1600, 1000)
	await frame()
	ui.tooltip_overlay.entity_activated.emit("country", "GBR")
	await frame()
	check(ui.drawer_host.current_view_id == "country_inspector" and game.inspected_country == "GBR", "Entity link country:GBR navigates cleanly to Tier S Great Britain inspector")
	ui.drawer_host.close_all()
	await frame()

	# ── 2. Multi-Tier Drawer Width System & Navigation History Stack ──
	for sz2 in res_list:
		var vs := Vector2(float(sz2.x), float(sz2.y))
		var r_s: Rect2 = DrawerHost.compute_tier_rect(DrawerHost.WidthTier.TIER_S, vs)
		var r_m: Rect2 = DrawerHost.compute_tier_rect(DrawerHost.WidthTier.TIER_M, vs)
		var r_l: Rect2 = DrawerHost.compute_tier_rect(DrawerHost.WidthTier.TIER_L, vs)
		var r_t: Rect2 = DrawerHost.compute_tier_rect(DrawerHost.WidthTier.TIER_TREATY, vs)
		check(r_s.size.x >= 440.0 and r_s.size.x <= 560.0, "Tier S width bounded 440..560 at %dx%d (%.0f)" % [sz2.x, sz2.y, r_s.size.x])
		if sz2.x >= 1600:
			var free_s: float = (vs.x - r_s.end.x) / vs.x
			check(free_s >= 0.60, "Tier S leaves >=60%% live map at %dx%d (%.1f%%)" % [sz2.x, sz2.y, free_s * 100.0])
			var free_m: float = (vs.x - r_m.end.x) / vs.x
			check(free_m >= 0.40, "Tier M leaves >=40%% live map at %dx%d (%.1f%%)" % [sz2.x, sz2.y, free_m * 100.0])
		check(r_m.size.x > r_s.size.x + 150.0, "Tier M clearly wider than Tier S at %dx%d" % [sz2.x, sz2.y])
		check(r_l.size.x >= vs.x * 0.90, "Tier L spans >=90%% width at %dx%d (%.1f%%)" % [sz2.x, sz2.y, (r_l.size.x / vs.x) * 100.0])
		check(r_t.position.x >= 56.0 and r_t.end.x <= vs.x, "Treaty workbench fits cleanly at %dx%d" % [sz2.x, sz2.y])

	# Drawer open, SubInspector, Back stack, Block check, Esc unwind, and LineEdit focus protection
	var dh: DrawerHost = ui.drawer_host
	var body1 := VBoxContainer.new()
	var search_bar := UIComponents.make_search_filter_bar("搜索测试...", "", Callable())
	body1.add_child(search_bar)
	dh.open_view("test_market", DrawerHost.WidthTier.TIER_S, "市场总表", "Tier S 测试", body1, {"k": 1})
	await frame()
	check(dh.is_drawer_open() and dh.current_view_id == "test_market", "DrawerHost opens Tier S view")
	check(ui.is_point_blocked(Vector2(200.0, 300.0)), "Point inside open Tier S drawer is blocked from hitting map")
	check(not ui.is_point_blocked(Vector2(1150.0, 500.0)), "Point over live right 65% map is NOT blocked by Tier S drawer")

	# LineEdit focus guard protects Space from unpausing
	var le: LineEdit = search_bar.get_node("SearchInput")
	le.grab_focus()
	await frame()
	check(ui.is_text_input_focused(), "LineEdit focus detected")
	var sp_ev := InputEventKey.new()
	sp_ev.keycode = KEY_SPACE
	sp_ev.pressed = true
	game._input(sp_ev)
	check(game.paused, "Space key does NOT unpause game while LineEdit search has focus")
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	game._input(esc_ev)
	check(not ui.is_text_input_focused() and dh.is_drawer_open(), "First Esc releases LineEdit focus without closing drawer")

	# Push second view + SubInspector + Esc unwind + Back history
	dh.open_view("test_state", DrawerHost.WidthTier.TIER_S, "纽约州", "美利坚合众国", VBoxContainer.new(), {"rid": "ny"})
	await frame()
	check(dh.history_stack.size() == 1, "Navigation history stack recorded previous view")
	dh.open_sub_inspector("sub_good", "钢铁详情", "关税与主产州", VBoxContainer.new())
	await frame()
	check(dh.sub_open, "SubInspector slides out beside Tier S drawer")
	game._input(esc_ev)
	await frame()
	check(not dh.sub_open and dh.is_drawer_open(), "Esc closes SubInspector first while keeping main drawer open")
	var back_received := []
	dh.back_requested.connect(func(entry: Dictionary): back_received.append(entry))
	check(dh.go_back() and back_received.size() == 1 and str(back_received[0].get("view_id", "")) == "test_market", "← Back button pops history stack cleanly")
	game._input(esc_ev)
	await frame()
	check(not dh.is_drawer_open(), "Final Esc closes main drawer cleanly")

	# ── 3. Phase 2 Chrome: Pure-Governance LeftNavRail vs Independent MapModeHub vs Bottom 5 Action Lenses ──
	root.size = Vector2i(1600, 1000)
	game.enact("schools")
	await frame()
	ui.refresh_chrome(true)
	await frame()
	_assert_no_ui_overlaps(ui, "overview_1600")
	_assert_square_medallions(ui, "overview_1600")
	var menu_btn := ui.find_child("SettingsMenuBtn", true, false) as Control
	var gear_ic := ui.find_child("SettingsGearIcon", true, false) as Control
	check(menu_btn != null and gear_ic != null, "SettingsMenuBtn and SettingsGearIcon exist in TopHud")
	if menu_btn != null and gear_ic != null:
		var bc: Vector2 = menu_btn.get_global_rect().get_center()
		var gc: Vector2 = gear_ic.get_global_rect().get_center()
		check(absf(bc.x - gc.x) <= 1.5 and absf(bc.y - gc.y) <= 1.5, "SettingsGearIcon centered inside SettingsMenuBtn (dx=%.2f, dy=%.2f)" % [absf(bc.x - gc.x), absf(bc.y - gc.y)])
	root.size = Vector2i(1280, 720)
	await frame()
	_assert_no_ui_overlaps(ui, "overview_1280")
	root.size = Vector2i(1600, 1000)
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_01_overview_chrome.png")

	# Assert strict separation: LeftNavRail contains ZERO map modes
	var nav_ids: Array[String] = ui.left_nav.get_registered_nav_ids()
	check(nav_ids.size() == 11, "LeftNavRail has exactly 11 pure empire management buttons (got %d)" % nav_ids.size())
	var forbidden_map_modes := ["political", "gdp", "sol", "culture", "religion", "state_value", "state_infamy", "migration", "2d", "3d"]
	var leaked_map_modes := 0
	for fid in forbidden_map_modes:
		if fid in nav_ids:
			leaked_map_modes += 1
	check(leaked_map_modes == 0, "LeftNavRail has ZERO map mode buttons (leaked=%d)" % leaked_map_modes)

	# Assert Independent MapModeHub switches all new V3 map modes, lock-pin & 2D/3D
	ui.map_mode_hub.select_map_mode("gdp")
	check(game.atlas.layer == "gdp", "MapModeHub activates GDP map mode")
	ui.map_mode_hub.select_map_mode("diplomacy")
	check(game.atlas.layer == "diplomacy", "MapModeHub activates Diplomacy Attitude map mode")
	ui.map_mode_hub.select_map_mode("sol")
	check(game.atlas.layer == "sol", "MapModeHub activates SoL map mode")
	ui.map_mode_hub.toggle_lock()
	check(ui.map_mode_hub.mode_locked, "MapModeHub Pin-Lock engages")
	ui.map_mode_hub.select_map_mode("political", false)
	check(game.atlas.layer == "sol", "Locked MapModeHub blocks automatic map mode override")
	ui.map_mode_hub.toggle_lock()
	ui.map_mode_hub.select_map_mode("political", true)
	check(game.atlas.layer == "political", "Unlocked MapModeHub restores political map mode")

	# Screenshot Map Modes Popover
	ui.map_mode_hub.mode_toggle_btn.pressed.emit()
	await frame()
	_assert_no_ui_overlaps(ui, "map_modes_popover")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_03_map_modes_popover.png")
	ui.map_mode_hub.handle_escape()

	# Assert Bottom 5 Action Lenses + Direct 3D Map Build Aiming
	var q_before: int = game.sim.queue.size()
	ui.bottom_lens.arm_build_tool("textile")
	await frame()
	check(ui.bottom_lens.is_lens_open() and ui.bottom_lens.is_tool_armed(), "Production Action Lens arms textile build tool")
	check(not game.lens_overlay.is_empty(), "Armed Production Lens populates live map lens_overlay highlights")
	var cap_rid: String = game.sim.capital_region()
	check(ui.handle_map_left_click(cap_rid, false), "Direct left-click on map executes Production Lens build")
	check(game.sim.queue.size() == q_before + 1, "Direct map build click queued 1 textile factory")
	ui.bottom_lens.toggle_lens("political")
	await frame()
	check(ui.bottom_lens.tray_panel.visible, "Political Action Lens unfolds horizontal decrees tray")
	_assert_no_ui_overlaps(ui, "political_lens_tray")
	_assert_square_medallions(ui, "political_lens_tray")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_02_political_lens_tray.png")
	ui.bottom_lens.close_lens()
	check(game.lens_overlay.is_empty(), "Closing Action Lens clears map lens_overlay")

	# Assert Right-Click Context Menu
	ui.context_menu.open_for_region(cap_rid, Vector2(720.0, 420.0))
	await frame()
	check(ui.context_menu.is_open, "MapContextMenu opens on right-clicked state")
	ui.context_menu.handle_escape()
	check(not ui.context_menu.is_open, "Esc closes MapContextMenu cleanly")

	# Screenshot Nested Tooltip over live Chrome
	ui.tooltip_overlay.preview_now("tip:gdp", Rect2(140.0, 56.0, 80.0, 22.0))
	ui.tooltip_overlay.lock_current()
	ui.tooltip_overlay.open_nested("concept:building_va", 0)
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_04_nested_tooltip.png")
	ui.tooltip_overlay.clear_all()

	# ── 4. Phase 3 Domestic Panels (Tier S / Tier M / Tier L) & Visual Screenshots ──
	# 4a. State Inspector (Tier S, ~30% vw, 4-col oil-painting building grid, >=60% live map open!)
	game.open_state_modal(cap_rid)
	await frame()
	check(dh.current_view_id == "state_inspector" and dh.current_tier == DrawerHost.WidthTier.TIER_S, "State Inspector opens in Tier S narrow drawer")
	check(game.modal == "", "State Inspector does NOT block map with legacy fullscreen modal")
	var sub_corner_btns: Array = dh.find_children("SubCornerBtn_*", "Button", true, false)
	check(sub_corner_btns.size() > 0, "State Inspector building tiles expose '£' subsidy corner badges (%d)" % sub_corner_btns.size())
	var toggled_sub := false
	for sb_v in sub_corner_btns:
		var sb: Button = sb_v as Button
		if sb != null and not sb.disabled:
			var sbid: String = sb.name.substr("SubCornerBtn_".length())
			var was_sub: bool = game.sim.is_building_subsidized(cap_rid, sbid)
			sb.emit_signal("pressed")
			await frame()
			check(game.sim.is_building_subsidized(cap_rid, sbid) != was_sub, "Clicking SubCornerBtn_%s directly toggles state subsidy" % sbid)
			toggled_sub = true
			break
	check(toggled_sub, "At least one building subsidy corner badge is interactive in capital state")
	_assert_no_ui_overlaps(ui, "state_inspector")
	_assert_square_medallions(ui, "state_inspector")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_05_state_buildings_tier_s.png")

	# 4b. Budget Panel (Tier L Full-Screen)
	ui.budget_panel.open(true)
	await frame()
	check(dh.current_view_id == "budget" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Budget opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "budget_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_06_budget_tier_s.png")

	# 4c. Market Panel (Tier S Drawer + Slide-Out Good Detail Sub-Inspector)
	ui.market_panel.open(true, "steel")
	await frame()
	check(dh.current_view_id == "market" and dh.current_tier == DrawerHost.WidthTier.TIER_S and dh.sub_open, "Market opens in Tier S drawer with Good Detail sub-inspector")
	_assert_no_ui_overlaps(ui, "market_tier_s")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_07_market_tier_m.png")

	# 4d. Politics -> 3-Column 21-Slot Constitutional Law Matrix (Tier L Full-Width!) + Candidate Drawer
	ui.politics_panel.open(true, "laws", "economic_system")
	await frame()
	check(dh.current_view_id == "politics" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Politics Laws opens in Tier L full-width view")
	check(not ui.right_outliner.visible, "Tier L full-width view cleanly hides RightOutliner")
	_assert_no_ui_overlaps(ui, "politics_laws_tier_l")
	_assert_square_medallions(ui, "politics_laws_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_08_politics_laws_tier_l.png")

	# 4e. Politics -> Government 2-Column Cabinet (Tier L Full-Width!)
	ui.politics_panel.open(false, "coalition")
	await frame()
	_assert_no_ui_overlaps(ui, "politics_gov_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_09_politics_gov_tier_l.png")

	# 4f. Population -> Two-Column 3-Strata Pyramid (Tier L Full-Width)
	ui.population_panel.open(true)
	await frame()
	check(dh.current_view_id == "population" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Population opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "population_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_10_population_tier_m.png")

	# ── 5. Phase 4 Panels (Diplomacy Master-Detail, Treaty Workbench, Military, Tech Tree, Statistics Ledger) ──
	# 5a. Diplomacy Master-Detail (Tier L Full-Width with Embedded Country Inspector)
	ui.diplomacy_panel.open(true, "countries", "GBR")
	await frame()
	check(dh.current_view_id == "diplomacy" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Diplomacy opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "diplomacy_master_detail")
	_assert_square_medallions(ui, "diplomacy_master_detail")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_11_diplomacy_master_detail.png")

	# 5b. Centered 3-Panel Parchment Treaty Workbench (TIER_TREATY)
	ui.diplomacy_panel.treaty_partner = "GBR"
	ui.diplomacy_panel.open(true, "treaty_desk")
	await frame()
	check(dh.current_view_id == "treaty_workbench" and dh.current_tier == DrawerHost.WidthTier.TIER_TREATY, "Treaty Workbench opens in centered 3-panel layout")
	_assert_no_ui_overlaps(ui, "treaty_workbench")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_12_treaty_workbench.png")

	# 5c. Military Panel (Tier L Full-Width)
	game.switch_tab("military")
	await frame()
	check(dh.current_view_id == "military" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Military opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "military_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_13_military_tier_s.png")

	# 5d. Technology Tree (Tier L Full-Width with Bezier DAG & 3-Box Strip)
	game.switch_tab("technology")
	await frame()
	check(dh.current_view_id == "technology" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Technology Tree opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "tech_tree_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_14_tech_tree_tier_l.png")

	# 5e. Statistics Ledger (Tier L Full-Width sortable all-country table)
	game.switch_tab("statistics")
	await frame()
	check(dh.current_view_id == "statistics" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Statistics Ledger opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "statistics_ledger_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_15_statistics_ledger_tier_l.png")

	# 5e2. Extended Tab, Localization & Data-Wiring Verification
	var data_cls: GDScript = preload("res://scripts/game_data.gd")
	check(data_cls.culture_name("cajun") == "卡津人" and data_cls.culture_name("yemenite") == "也门阿拉伯人", "Localized culture overrides (cajun / yemenite) resolve in Chinese")

	ui.statistics_ledger.active_tab = "states"
	ui.statistics_ledger.open(false)
	await frame()
	var prod_lb: Dictionary = game.sim.world_goods_producers_leaderboard()
	check(prod_lb.get("rows", []).size() >= 40, "Goods producers leaderboard provides >= 40 goods rows")
	_assert_no_ui_overlaps(ui, "statistics_states_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_19_statistics_states_tier_l.png")

	game.switch_tab("construction")
	await frame()
	check(dh.current_view_id == "construction" and dh.current_tier == DrawerHost.WidthTier.TIER_S, "Construction Queue opens in Tier S Victoria 3 queue drawer")
	_assert_no_ui_overlaps(ui, "construction_tier_s")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_18_construction_tier_m.png")

	ui.market_panel.cat_filter = "basic"
	ui.market_panel.active_tab = "shortages"
	ui.market_panel.open(false)
	await frame()
	check(dh.current_view_id == "market", "Market Shortages tab opens cleanly")
	_assert_no_ui_overlaps(ui, "market_shortages_tier_m")
	ui.market_panel.active_tab = "forex"
	ui.market_panel.open(false)
	await frame()
	_assert_no_ui_overlaps(ui, "market_forex_tier_m")

	ui.politics_panel.open(false, "institutions")
	await frame()
	check(dh.current_view_id == "politics", "Politics Institutions tab opens cleanly")
	_assert_no_ui_overlaps(ui, "politics_institutions")
	ui.politics_panel.open(false, "movements")
	await frame()
	_assert_no_ui_overlaps(ui, "politics_movements")

	ui.population_panel.right_tab = "agitators"
	ui.population_panel.open(false)
	await frame()
	check(dh.current_view_id == "population", "Population Agitators tab opens cleanly")
	_assert_no_ui_overlaps(ui, "population_agitators")
	ui.population_panel.right_tab = "migration"
	ui.population_panel.open(false)
	await frame()
	_assert_no_ui_overlaps(ui, "population_migration")

	var td_eval: Dictionary = game.sim.evaluate_treaty_draft("GBR", ["trade_pact", "guarantee_independence"])
	check(td_eval.get("valid_clauses", []).size() == 2 and td_eval.has("net_acceptance"), "Treaty workbench evaluator scores multi-article draft cleanly")
	ui.diplomacy_panel.open(false, "blocs")
	await frame()
	check(dh.current_view_id == "diplomacy", "Diplomacy Blocs tab opens cleanly")
	_assert_no_ui_overlaps(ui, "diplomacy_blocs")
	ui.diplomacy_panel.open(false, "colonies")
	await frame()
	_assert_no_ui_overlaps(ui, "diplomacy_colonies")

	ui.progress_panel.open_companies(true)
	await frame()
	check(dh.current_view_id == "companies" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Companies panel opens in Tier L full-width view")
	check(ui.left_nav._item_buttons.get("companies", {}).get("accent") != null and ui.left_nav._item_buttons["companies"].accent.visible, "LeftNavRail highlights active Companies drawer icon")
	_assert_no_ui_overlaps(ui, "companies_tier_l")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_20_companies_tier_m.png")

	ui.progress_panel.open_journal(true)
	await frame()
	check(dh.current_view_id == "journal" and dh.current_tier == DrawerHost.WidthTier.TIER_L, "Journal panel opens in Tier L full-width view")
	_assert_no_ui_overlaps(ui, "journal_tier_l")

	# 5f. Minimum Supported Resolution Layout Check (1280x720)
	dh.close_all()
	await frame()
	var orig_win_size: Vector2i = DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frame()
	await frame()
	_assert_no_ui_overlaps(ui, "hud_1280x720")
	game.switch_tab("market")
	await frame()
	_assert_no_ui_overlaps(ui, "market_1280x720")
	dh.close_all()
	DisplayServer.window_set_size(orig_win_size)
	await frame()
	await frame()
	dh.close_all()
	await frame()

	# ── 6. Phase 5 Native Victoria 3 Modals (Event Modal + Country Select) ──
	game.sim.active_event = {
		"title": "密西西比工业博览会",
		"subtitle": "美利坚合众国 · 1836年1月",
		"body": "东部工业家提议举办全国性的蒸汽机与棉纺博览会，以向欧洲列强展示新大陆的制造业潜力。",
		"quote": "先生们，钢铁与蒸汽将比任何雄辩都更能证明合众国的未来。",
		"choices": [
			{"label": "国库拨款全力主办", "effect_text": "工业家好感 +3 · 威望 +12 · 支出 £15,000"},
			{"label": "交由民间商会自行筹办", "effect_text": "私人投资池效率 +5% · 不增加财政负担"},
		],
	}
	game.open_modal("event")
	await frame()
	check(ui.modal_manager.active_modal == "event", "Native V3 Event Modal opens cleanly")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_16_event_modal.png")
	game.sim.active_event = {}
	game.close_modal()
	await frame()

	# Also verify real CommonEvents 3-option schema (a/b/c + a_effect/b_effect/c_effect)
	var CommonEventsRef = preload("res://scripts/data/common_events.gd")
	var ev3_spec: Dictionary = CommonEventsRef.get_by_id("railroad_boom")
	game.sim.active_event = CommonEventsRef.build_payload(game.sim, ev3_spec)
	game.open_modal("event")
	await frame()
	var found_opt2 := false
	for eb in ui.export_visible_action_buttons():
		if str(eb.get("action", "")) == "choose_event" and Array(eb.get("args", [])) == [2]:
			found_opt2 = true
			break
	check(found_opt2, "Real CommonEvents 3-option modal renders all 3 choices (a/b/c)")
	game.choose_event(2)
	await frame()
	check(game.sim.active_event.is_empty() and game.modal == "", "Real CommonEvents 3-option modal resolves choice 2 cleanly")

	game.preview_country = "USA"
	game.atlas.focus_country("USA")
	game.open_modal("country_select")
	await frame()
	check(ui.modal_manager.active_modal == "country_select", "Native Country Select opens cleanly leaving map clickable")
	check(game.atlas.selected_id == "" and game.atlas.selected_country == "USA", "Country Select highlights full USA nation without single state box")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_17_country_select.png")
	game.close_modal()
	await frame()

	# ── 6b. Middle-Mouse Drag Over Country / Active Region Tooltip Regression ──
	game.atlas.focus_country("USA")
	game.atlas.zoom = 2.0
	await frame()
	var drag_pt := Vector2(800.0, 500.0)
	var hit_rid := ""
	for cand_pt in [Vector2(800.0, 500.0), Vector2(720.0, 480.0), Vector2(880.0, 500.0), Vector2(640.0, 460.0), Vector2(940.0, 480.0)]:
		var r_hit: String = game.atlas.hit_region(cand_pt)
		if r_hit != "" and game._map_surface(cand_pt):
			drag_pt = cand_pt
			hit_rid = r_hit
			break
	if hit_rid == "":
		var dc_c: Array = game.sim.regions_meta.get(game.sim.capital_region(), {}).get("center", [-77.0, 38.9])
		var scr_c: Vector2 = game.atlas.world_to_screen(game.atlas.camera.geo_to_base(Vector2(float(dc_c[0]), float(dc_c[1]))))
		drag_pt = scr_c
		hit_rid = game.atlas.hit_region(drag_pt)
	check(hit_rid != "", "Middle-drag probe locates a live country region on map (%s)" % hit_rid)
	ui.update_map_hover(hit_rid, drag_pt)
	check(ui.tooltip_overlay.hover_key == "tip:region:" + hit_rid, "Hovering country registers active region tooltip prior to middle-drag")
	var pan_before: Vector2 = game.atlas.pan
	var mm_down := InputEventMouseButton.new()
	mm_down.button_index = MOUSE_BUTTON_MIDDLE
	mm_down.pressed = true
	mm_down.position = drag_pt
	game._input(mm_down)
	check(game.dragging and not ui.tooltip_overlay.has_locked(), "Middle-mouse press over country initiates camera drag instead of locking tooltip")
	var mm_move := InputEventMouseMotion.new()
	mm_move.position = drag_pt + Vector2(90.0, 45.0)
	mm_move.relative = Vector2(90.0, 45.0)
	mm_move.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	game._input(mm_move)
	var mm_up := InputEventMouseButton.new()
	mm_up.button_index = MOUSE_BUTTON_MIDDLE
	mm_up.pressed = false
	mm_up.position = drag_pt + Vector2(90.0, 45.0)
	game._input(mm_up)
	await frame()
	check(game.atlas.pan.distance_to(pan_before) > 20.0, "Middle-mouse drag over country pans map camera smoothly (delta=%.1f)" % game.atlas.pan.distance_to(pan_before))
	# Quick middle-click tap without drag locks region hover tooltip immediately
	ui.tooltip_overlay.clear_all()
	await frame()
	var tap_rid: String = game.atlas.hit_region(drag_pt)
	if tap_rid != "":
		var tap_down := InputEventMouseButton.new()
		tap_down.button_index = MOUSE_BUTTON_MIDDLE
		tap_down.pressed = true
		tap_down.position = drag_pt
		game._input(tap_down)
		var tap_up := InputEventMouseButton.new()
		tap_up.button_index = MOUSE_BUTTON_MIDDLE
		tap_up.pressed = false
		tap_up.position = drag_pt
		game._input(tap_up)
		await frame()
		check(ui.tooltip_overlay.has_locked() and ui.tooltip_overlay.hover_key == "tip:region:" + tap_rid, "Middle-click tap over region quick-locks hover tooltip (%s)" % tap_rid)
		ui.tooltip_overlay.clear_all()
		await frame()
	game.atlas.pan = Vector2.ZERO
	game.atlas.zoom = 1.0
	await frame()

	# ── 7. Frame Rate Benchmark + Culture Colors + Layer Screenshots + Zoom & 3D Coastal Ports ──
	var t0: int = Time.get_ticks_usec()
	for _fi in range(60):
		await process_frame
	var dt_s: float = float(Time.get_ticks_usec() - t0) * 1e-6
	var fps: float = 60.0 / maxf(dt_s, 0.001)
	print("Live UI v2 60-frame benchmark: %.1f FPS" % fps)
	check(fps >= 45.0, "Live UI v2 maintains smooth FPS (>=45, got %.1f)" % fps)

	# 7a. Victoria 3 Culture & Religion Palette Checks
	var c_han: Color = data_cls.culture_color("han")
	var c_yan: Color = data_cls.culture_color("yankee")
	var c_bri: Color = data_cls.culture_color("british")
	var c_fre: Color = data_cls.culture_color("french")
	check(c_han.is_equal_approx(Color("#d4a238")) and c_yan.is_equal_approx(Color("#4b73b8")) and c_bri.is_equal_approx(Color("#c9404b")) and c_fre.is_equal_approx(Color("#3a68b0")), "Vic3 culture color palette resolves distinct expected heritage hues")

	# 7b. Refreshed Map Layer Backgrounds (Culture, GDP, Population)
	dh.close_all()
	game.atlas.pan = Vector2.ZERO
	game.atlas.zoom = 1.05
	game.atlas.camera.target_zoom = 1.05
	game.atlas.selected_id = ""
	game.atlas.selected_country = ""
	ui.map_mode_hub.select_map_mode("culture", true)
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_21_map_culture.png")

	ui.map_mode_hub.select_map_mode("gdp", true)
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_22_map_gdp.png")

	ui.map_mode_hub.select_map_mode("population", true)
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_23_map_population.png")
	ui.map_mode_hub.select_map_mode("political", true)
	await frame()

	# 7c. Continuous Zoom Frame-Rate Benchmark (2D <-> 3D transition without stutter)
	game.atlas.focus_country("USA")
	await frame()
	var frame_ms_arr: Array[float] = []
	var zt0: int = Time.get_ticks_usec()
	for zf in range(30):
		var ft0: int = Time.get_ticks_usec()
		var frac_z: float = float(zf) / 29.0
		var target_z: float = lerpf(1.0, 19.0, frac_z * 2.0) if frac_z < 0.5 else lerpf(19.0, 1.2, (frac_z - 0.5) * 2.0)
		game.atlas.zoom = target_z
		game.atlas.camera.target_zoom = target_z
		await process_frame
		frame_ms_arr.append(float(Time.get_ticks_usec() - ft0) * 0.001)
	var zdt_s: float = float(Time.get_ticks_usec() - zt0) * 1e-6
	var zfps: float = 30.0 / maxf(zdt_s, 0.001)
	var max_zms := 0.0
	for ms_v in frame_ms_arr:
		max_zms = maxf(max_zms, ms_v)
	print("Continuous zoom 30-frame benchmark: %.1f FPS (max=%.1fms, frames=%s)" % [zfps, max_zms, str(frame_ms_arr.slice(0, 12))])
	check(zfps >= 45.0, "Continuous map zoom maintains smooth FPS (>=45, got %.1f)" % zfps)

	# 7d. 3D Coastal Ports Shoreline Attachment Validation & Closeup Capture
	var coast_pt := Vector2(-1.0, -1.0)
	for cand_c in game.atlas.diorama._placed_port_anchors:
		var crid_c: String = str(cand_c.get("rid", ""))
		if crid_c == "us_new_york" or (coast_pt.x < 0.0 and str(game.sim.owners.get(crid_c, "")) == "USA"):
			coast_pt = Vector2(float(cand_c.get("x", 460.0)), float(cand_c.get("z", 320.0)))
			if crid_c == "us_new_york":
				break
	if coast_pt.x >= 0.0:
		game.atlas.pan = -(coast_pt - game.atlas.camera.CENTER) * 18.5
		game.atlas.camera.target_pan = game.atlas.pan
	game.atlas.zoom = 18.5
	game.atlas.camera.target_zoom = 18.5
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	var port_anchors: Array = game.atlas.diorama._placed_port_anchors
	check(port_anchors.size() > 0, "3D diorama placed coastal harbor anchors (%d)" % port_anchors.size())
	var bad_ports := 0
	var checked_ports: int = mini(30, port_anchors.size())
	for pi_chk in range(checked_ports):
		var pa: Dictionary = port_anchors[pi_chk]
		var px: float = float(pa.get("x", 0.0))
		var pz: float = float(pa.get("z", 0.0))
		var paz: float = float(pa.get("az", 0.0))
		var prid: String = str(pa.get("rid", ""))
		var fdir := Vector2(sin(paz), cos(paz))
		var land_hit: String = game.atlas.diorama._hit_land_poly(game.atlas.layers, px - fdir.x * 0.08, pz - fdir.y * 0.08)
		var sea_hit: String = game.atlas.diorama._hit_land_poly(game.atlas.layers, px + fdir.x * 0.30, pz + fdir.y * 0.30)
		if land_hit != prid or sea_hit != "":
			bad_ports += 1
	check(bad_ports == 0, "All %d sampled 3D coastal ports sit on dry land facing open ocean (bad=%d)" % [checked_ports, bad_ports])
	root.get_texture().get_image().save_png("res://build/screenshots/ui_24_3d_coastal_ports.png")

	# ── 8. Building Subsidy Corner Badges + Incremental Sub-Province Colonization & Strategic Interests ──
	# 8a. National Construction subsidy corner badges & per-state pills
	dh.close_all()
	ui.tooltip_overlay.clear_all()
	ui.construction_panel.active_tab = "industry"
	ui.construction_panel.open(true)
	await frame()
	var nat_sub_btns: Array = dh.find_children("NatSubCornerBtn_*", "Button", true, false)
	var state_sub_btns: Array = dh.find_children("StateSubBtn_*", "Button", true, false)
	check(nat_sub_btns.size() > 0, "Construction panel exposes national '£' corner badge buttons (%d)" % nat_sub_btns.size())
	check(state_sub_btns.size() > 0, "Construction panel detail view exposes per-state '£' subsidy buttons (%d)" % state_sub_btns.size())
	for nsb_v in nat_sub_btns:
		var nsb: Button = nsb_v as Button
		if nsb != null and not nsb.disabled:
			var nbid: String = nsb.name.substr("NatSubCornerBtn_".length())
			var prev_any := false
			for r_k in game.sim.owners:
				if str(game.sim.owners[r_k]) == game.sim.player and game.sim.is_building_subsidized(str(r_k), nbid):
					prev_any = true
					break
			nsb.emit_signal("pressed")
			await frame()
			var post_any := false
			for r_k in game.sim.owners:
				if str(game.sim.owners[r_k]) == game.sim.player and game.sim.is_building_subsidized(str(r_k), nbid):
					post_any = true
					break
			check(post_any != prev_any, "Clicking NatSubCornerBtn_%s toggles subsidies across eligible owned states" % nbid)
			break
	_assert_no_ui_overlaps(ui, "construction_subsidies")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_18_construction_tier_m.png")

	# 8b. Declared Interests gate, unlocked simultaneous colonies (>4), and incremental sub-province advance
	dh.close_all()
	game.sim.enact_law_immediate("colonization")
	game.sim.convoys = maxf(game.sim.convoys, 100.0)
	if not ("colonization" in game.sim.completed_tech):
		game.sim.completed_tech.append("colonization")
	var need_int: Array = game.sim.colonizable_regions_needing_interest()
	check(need_int.size() > 0, "Distant colonizable regions are gated behind Declared Interests (%d)" % need_int.size())
	var overseas_rid: String = str(need_int[0].id)
	var overseas_sr: String = str(need_int[0].sr)
	check(not game.sim.start_colonization(overseas_rid), "Cannot colonize outside native/active strategic region before declaring interest")
	check(game.sim.declare_interest(overseas_sr, false), "Player can declare interest in %s" % overseas_sr)
	check(game.sim.interest_status(overseas_sr) == "activating", "Freshly declared interest enters 4-week activation queue")
	check(not game.sim.start_colonization(overseas_rid), "Colonization remains locked until interest finishes activating")
	for _iw in range(4):
		DiplomacyEngine.tick_colonies(game.sim, 1.0)
	check(game.sim.interest_status(overseas_sr) == "active", "Declared interest activates after 4 weeks")

	# Unlock additional overseas interests immediately so >4 colonies can be started concurrently
	for extra_sr in ["west_africa", "congo", "southern_africa", "oceania"]:
		if game.sim.interest_status(extra_sr) == "none" and game.sim.declared_interests.size() < game.sim.max_declared_interests():
			game.sim.declare_interest(extra_sr, true)
	var avail_cols: Array = game.sim.colonizable_regions()
	check(avail_cols.size() >= 5, "Enough colonizable states unlocked across declared interests (%d)" % avail_cols.size())
	check(game.sim.start_colonization(overseas_rid), "Colonization succeeds once strategic interest is active")
	var started_cids: Array[String] = [overseas_rid]
	for ci in range(avail_cols.size()):
		if started_cids.size() >= 5:
			break
		var cand_r: String = str(avail_cols[ci].id)
		if cand_r == overseas_rid or game.sim.colonies.has(cand_r):
			continue
		if game.sim.start_colonization(cand_r):
			started_cids.append(cand_r)
	check(game.sim.colonies.size() >= 5, "Old 4-colony hard cap is lifted (active=%d)" % game.sim.colonies.size())

	var cs0: Dictionary = game.sim.colony_states.get(overseas_rid, {})
	var tot_p0: int = int(cs0.get("total_provinces", 0))
	check(int(cs0.get("claimed_provinces", 0)) == 1 and tot_p0 >= 4, "Founding colony starts with 1/%d Voronoi sub-province foothold" % tot_p0)
	var sub_polys: Array = game.atlas.layers.ordered_colony_subprovinces(overseas_rid, tot_p0, cs0.get("origin", []))
	check(sub_polys.size() >= 2, "MapLayers generates %d Voronoi sub-province cells for %s" % [sub_polys.size(), overseas_rid])

	var gpool: Dictionary = game.sim.colonial_growth_pool()
	check(int(gpool.get("active", 0)) >= 5 and float(gpool.get("per_colony", 0.0)) < float(gpool.get("pool", 0.0)) * 0.35, "Colonial growth pool divides fairly among active colonies")

	# Pause test: revoking interest pauses colonial progress without forfeiting claimed provinces
	var pre_pause_pct: float = float(game.sim.colonies.get(overseas_rid, 0.0))
	var pre_pause_clm: int = int(game.sim.colony_states.get(overseas_rid, {}).get("claimed_provinces", 1))
	check(game.sim.remove_interest(overseas_sr), "Declared interest can be revoked cleanly")
	DiplomacyEngine.tick_colonies(game.sim, 1.0)
	check(game.sim.colonies.has(overseas_rid) and int(game.sim.colony_states.get(overseas_rid, {}).get("claimed_provinces", 0)) >= pre_pause_clm, "Revoking interest preserves already-claimed sub-provinces")
	check(bool(game.sim.colony_states.get(overseas_rid, {}).get("paused_interest", false)), "Colony without active interest marks paused_interest")
	check(is_equal_approx(float(game.sim.colonies.get(overseas_rid, 0.0)), pre_pause_pct), "Paused colony progress does not advance")
	game.sim.declare_interest(overseas_sr, true)

	# Keep 2 active colonies and tick until claimed_provinces visibly advances (>= 2 cells)
	for keep_idx in range(2, started_cids.size()):
		game.sim.abandon_colony(started_cids[keep_idx])
	for _tw in range(12):
		if not game.sim.colonies.has(overseas_rid):
			break
		if int(game.sim.colony_states.get(overseas_rid, {}).get("claimed_provinces", 1)) >= 2:
			break
		DiplomacyEngine.tick_colonies(game.sim, 1.0)
	if game.sim.colonies.has(overseas_rid):
		check(int(game.sim.colony_states.get(overseas_rid, {}).get("claimed_provinces", 1)) >= 2, "Colony incrementally expands to >=2 claimed Voronoi sub-provinces (%d/%d)" % [int(game.sim.colony_states[overseas_rid].get("claimed_provinces", 0)), tot_p0])

	# Capture 2D incremental sub-province colonization screenshot
	var ov_meta: Dictionary = game.sim.regions_meta.get(overseas_rid, {})
	var ov_ctr: Array = ov_meta.get("center", [12.0, 2.0])
	var ov_base: Vector2 = game.atlas.layers._geo_to_base(float(ov_ctr[0]), float(ov_ctr[1]))
	game.atlas.zoom = 2.8
	game.atlas.camera.target_zoom = 2.8
	game.atlas.pan = -(ov_base - game.atlas.camera.CENTER) * 2.8
	game.atlas.camera.target_pan = game.atlas.pan
	await frame()
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_25_incremental_colony_map.png")

	# Capture Diplomacy Colonies & Strategic Interests tab screenshot
	game.dip_view = "colonies"
	ui.diplomacy_panel.open(true)
	await frame()
	_assert_no_ui_overlaps(ui, "diplomacy_colonies_interests")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_26_diplomacy_colonies_interests.png")

	# ── Visual checks & screenshots for Acceptance Wages, Vic3 Companies, Stock Exchanges & Portfolio ──
	ui.population_panel.right_tab = "culture"
	ui.population_panel.open(true)
	await frame()
	_assert_no_ui_overlaps(ui, "acceptance_wages")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_27_acceptance_wages.png")

	game.sim.treasury = 1200000.0
	game.sim.authority = 120.0
	if not ("banking_law" in game.sim.passed_laws):
		game.sim.passed_laws.append("banking_law")
	if not ("stock_exchange" in game.sim.completed_tech):
		game.sim.completed_tech.append("stock_exchange")
	game.sim.establish_company("east_india_co")
	if game.sim.company_holdings.has("east_india_co"):
		game.sim.company_holdings["east_india_co"]["owned_levels"] = 4
	game.sim.company_prosperity["east_india_co"] = 68.0
	ui.progress_panel.selected_company = "east_india_co"
	ui.progress_panel.open_companies(true, "companies")
	await frame()
	_assert_no_ui_overlaps(ui, "companies_vic3")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_28_companies.png")

	game.ipo_company("east_india_co", "nyse")
	check(game.sim.stock_listings.has("ipo_east_india_co"), "IPO listed east_india_co ticker on NYSE in UI verification")
	ui.progress_panel.selected_exchange = "nyse"
	ui.progress_panel.open_companies(false, "exchanges")
	await frame()
	_assert_no_ui_overlaps(ui, "stock_exchanges")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_29_stock_exchanges.png")

	game.buy_stock("lst_lse_gwr", 200)
	game.buy_stock("ipo_east_india_co", 200)
	for _sd in range(14):
		game.sim.tick()
	check(float(game.sim.stock_dividend_income) > 0.0, "UI portfolio shows positive weekly stock dividend income")
	ui.progress_panel.open_companies(false, "portfolio")
	await frame()
	_assert_no_ui_overlaps(ui, "equity_portfolio")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_30_equity_portfolio.png")

	# ── 9. Far-Zoom Country Hover & Selection (matches opening country_select) ──
	dh.close_all()
	ui.tooltip_overlay.clear_all()
	game.modal = ""
	game.atlas.selected_id = ""
	game.atlas.selected_country = ""
	game.atlas.hover_id = ""
	game.atlas.hover_country = ""
	game.atlas.pan = Vector2.ZERO
	game.atlas.zoom = 1.05
	game.atlas.camera.target_zoom = 1.05
	game.atlas.camera.target_pan = Vector2.ZERO
	await frame()
	await frame()
	var far_pt := Vector2(-1.0, -1.0)
	var far_own := ""
	for cand_cid in ["FRA", "GBR", "USA", "PRU", "AUS"]:
		var cmeta: Dictionary = game.sim.countries.get(cand_cid, {})
		var cctr: Array = cmeta.get("center", [])
		if cctr.size() < 2:
			continue
		var sp_c: Vector2 = game.atlas.world_to_screen(game.atlas.camera.geo_to_base(Vector2(float(cctr[0]), float(cctr[1]))))
		if game._map_surface(sp_c):
			var r_far: String = game.atlas.hit_region(sp_c)
			var o_far: String = game._sovereign_owner_for_region(r_far)
			if o_far != "":
				far_pt = sp_c
				far_own = o_far
				break
	check(far_own != "", "Far-zoom probe locates a sovereign nation on world map (%s)" % far_own)
	game._hover_last_usec = 0
	var far_mv := InputEventMouseMotion.new()
	far_mv.position = far_pt
	game._handle_mouse_motion(far_mv)
	await frame()
	check(game.atlas.hover_country == far_own and game.atlas.hover_id == "", "Far-zoom hover highlights full country (%s) rather than single state (hover_country=%s, hover_id=%s)" % [far_own, game.atlas.hover_country, game.atlas.hover_id])
	check(ui.tooltip_overlay.hover_key == "tip:country:" + far_own, "Far-zoom hover displays country tooltip (got %s)" % ui.tooltip_overlay.hover_key)
	var far_down := InputEventMouseButton.new()
	far_down.button_index = MOUSE_BUTTON_LEFT
	far_down.pressed = true
	far_down.position = far_pt
	game._handle_mouse_button(far_down)
	var far_up := InputEventMouseButton.new()
	far_up.button_index = MOUSE_BUTTON_LEFT
	far_up.pressed = false
	far_up.position = far_pt
	game._handle_mouse_button(far_up)
	await frame()
	await frame()
	check(game.atlas.selected_country == far_own and game.atlas.selected_id == "", "Far-zoom click selects full country (%s) with zero single-state selection" % far_own)
	check(game.inspected_country == far_own, "Far-zoom click opens country overview for %s (got %s)" % [far_own, game.inspected_country])
	check(game.tooltips == null or (game.tooltips.hover_key == "" and game.tooltips.stack.is_empty()), "Legacy TooltipManager stays suppressed while UI v2 native tooltips are active (no double hover window)")
	check(game.atlas._badge_canvas != null and is_instance_valid(game.atlas._badge_canvas), "Dedicated MapBadges canvas decouples army/fleet rendering from throttled label shifts")
	# Mid-zoom (2.4x) still selects whole country & keeps 2D map (no premature state selection or 3D entry)
	game.atlas.zoom = 2.4
	game.atlas.camera.target_zoom = 2.4
	await frame()
	check(game._is_macro_country_mode() and not game.atlas.is_diorama_active(), "Zoom 2.4x remains in macro country selection & pure 2D map")
	game.atlas.zoom = 6.2
	game.atlas.camera.target_zoom = 6.2
	await frame()
	check((not game._is_macro_country_mode()) and game.atlas.is_diorama_active(), "Zoom 6.2x enters state selection & mid-zoom 3D terrain (> 5.60 full threshold)")
	game.atlas.zoom = 1.05
	game.atlas.camera.target_zoom = 1.05
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_31_far_zoom_country_select.png")

	# ── 10. UI Feedback, Toast Stack & Hotkey Ergonomics ──
	dh.close_all()
	ui.tooltip_overlay.clear_all()
	game.modal = ""
	check(ui.feedback != null, "UIFeedback subsystem mounted cleanly on UIRootV2")
	if ui.feedback != null:
		check(ui.feedback.classify_severity("已建成织布机工坊") == "success", "Toast severity classifies '建成' as success")
		check(ui.feedback.classify_severity("国库资金不足") == "error", "Toast severity classifies '不足' as error")
		check(ui.feedback.classify_severity("国内革命危机") == "warning", "Toast severity classifies '危机' as warning")
		ui.push_toast("界面优化验证通知：施工建成")
		await frame()
		check(ui.feedback.toast_vbox.get_child_count() >= 1, "push_toast spawns visible card in ToastStack")
		ui.feedback.set_muted(true)
		check(ui.feedback.is_muted(), "Audio mute toggle enables mute state")
		ui.feedback.set_muted(false)
		check(not ui.feedback.is_muted(), "Audio mute toggle restores unmuted state")

	var f2_ev := InputEventKey.new()
	f2_ev.keycode = KEY_F2
	f2_ev.pressed = true
	game._input(f2_ev)
	await frame()
	check(dh.is_drawer_open() and dh.current_view_id == "politics", "KEY_F2 opens Politics drawer (view=%s)" % dh.current_view_id)
	game._input(f2_ev)
	await frame()
	check(not dh.is_drawer_open(), "Second KEY_F2 toggles Politics drawer closed")

	var z_ev := InputEventKey.new()
	z_ev.keycode = KEY_Z
	z_ev.pressed = true
	game._input(z_ev)
	await frame()
	check(ui.bottom_lens.active_lens == "production", "KEY_Z opens bottom production lens")
	game._input(z_ev)
	await frame()
	check(ui.bottom_lens.active_lens == "", "Second KEY_Z toggles bottom production lens closed")

	var was_right_open: bool = game.right_panel_open
	var o_ev := InputEventKey.new()
	o_ev.keycode = KEY_O
	o_ev.pressed = true
	game._input(o_ev)
	await frame()
	check(game.right_panel_open != was_right_open, "KEY_O toggles Right Outliner open/collapsed state")
	game._input(o_ev)
	await frame()
	check(game.right_panel_open == was_right_open, "Second KEY_O restores Right Outliner state")

	var p_rid: String = game.sim.capital_region()
	ui.context_menu.open_for_region(p_rid, Vector2(400.0, 300.0))
	await frame()
	check(ui.context_menu.is_open and ui.context_menu.menu_panel.visible, "MapContextMenu opens cleanly for capital region %s" % p_rid)
	ui.context_menu.close_menu()
	check(not ui.context_menu.is_open, "MapContextMenu closes cleanly")

	# ── 11. Construction Queue Reorder Arrows & Shift-to-Front/Back ──
	dh.close_all()
	ui.tooltip_overlay.clear_all()
	game.modal = ""
	game.sim.treasury = maxf(game.sim.treasury, 200000.0)
	var cand_bids: Array[String] = ["logging_camp", "textile_mill", "furniture_manufactory", "paper_mill", "glassworks", "tooling_workshop"]
	var gov_cnt_pre := 0
	for qv in game.sim.queue:
		if not bool((qv as Dictionary).get("private", false)):
			gov_cnt_pre += 1
	var cbi := 0
	while gov_cnt_pre < 3 and cbi < cand_bids.size():
		for r_v in game.sim.owners.keys():
			if str(game.sim.owners[r_v]) == game.sim.player:
				if game.sim.enqueue(str(r_v), cand_bids[cbi]):
					gov_cnt_pre += 1
					break
		cbi += 1
	var gov_indices: Array[int] = []
	for qi in range(game.sim.queue.size()):
		if not bool(game.sim.queue[qi].get("private", false)):
			gov_indices.append(qi)
	check(gov_indices.size() >= 3, "At least 3 gov construction queue entries ready for reorder checks (%d)" % gov_indices.size())
	if gov_indices.size() >= 3:
		var i0: int = gov_indices[0]
		var i1: int = gov_indices[1]
		var i_last: int = gov_indices[gov_indices.size() - 1]
		var tag0 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
		var tag1 := "%s:%s" % [str(game.sim.queue[i1].get("region", "")), str(game.sim.queue[i1].get("building", ""))]
		var tag_last := "%s:%s" % [str(game.sim.queue[i_last].get("region", "")), str(game.sim.queue[i_last].get("building", ""))]

		ui.construction_panel.queue_filter = "all"
		ui.construction_panel.active_tab = "queue"
		ui.construction_panel.open(true)
		game.right_panel_open = true
		ui.right_outliner.active_cat = "all"
		ui.right_outliner.collapsed_sections["queue"] = false
		ui.right_outliner.refresh(true)
		await frame()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/screenshots/ui_32_queue_reorder_arrows.png")

		var u0 := dh.find_child("QueueUpBtn_%d" % i0, true, false) as Button
		var d0 := dh.find_child("QueueDownBtn_%d" % i0, true, false) as Button
		var u1 := dh.find_child("QueueUpBtn_%d" % i1, true, false) as Button
		var d_last := dh.find_child("QueueDownBtn_%d" % i_last, true, false) as Button
		var u_last := dh.find_child("QueueUpBtn_%d" % i_last, true, false) as Button
		check(u0 != null and u0.disabled and u0.get_child_count() > 0 and u0.get_child(0) is UIComponents.QueueArrowIcon, "First gov queue item Up button is disabled vector arrow icon")
		check(d0 != null and not d0.disabled and u1 != null and not u1.disabled, "Middle/top gov queue arrow buttons enabled")
		check(d_last != null and d_last.disabled and u_last != null and not u_last.disabled, "Last gov queue item Down button is disabled vector arrow icon")

		if u1 != null:
			u1.pressed.emit()
			await frame()
			var after_up0 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
			var after_up1 := "%s:%s" % [str(game.sim.queue[i1].get("region", "")), str(game.sim.queue[i1].get("building", ""))]
			check(after_up0 == tag1 and after_up1 == tag0, "Normal click on QueueUpBtn moves project up by 1 slot")

		var u_last2 := dh.find_child("QueueUpBtn_%d" % i_last, true, false) as Button
		check(u_last2 != null and not u_last2.disabled, "Last gov QueueUpBtn remains enabled after adjacent swap")
		if u_last2 != null:
			var prev_front_after_step1 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
			var sh_ev := InputEventMouseButton.new()
			sh_ev.button_index = MOUSE_BUTTON_LEFT
			sh_ev.pressed = true
			sh_ev.shift_pressed = true
			u_last2.gui_input.emit(sh_ev)
			u_last2.pressed.emit()
			await frame()
			var now_i0 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
			var now_i1 := "%s:%s" % [str(game.sim.queue[i1].get("region", "")), str(game.sim.queue[i1].get("building", ""))]
			check(now_i0 == tag_last and now_i1 == prev_front_after_step1, "Shift+click Up arrow jumps project directly to front while keeping relative order")

		var d0_2 := dh.find_child("QueueDownBtn_%d" % i0, true, false) as Button
		if d0_2 != null:
			var sh_ev2 := InputEventMouseButton.new()
			sh_ev2.button_index = MOUSE_BUTTON_LEFT
			sh_ev2.pressed = true
			sh_ev2.shift_pressed = true
			d0_2.gui_input.emit(sh_ev2)
			d0_2.pressed.emit()
			await frame()
			var now_last := "%s:%s" % [str(game.sim.queue[i_last].get("region", "")), str(game.sim.queue[i_last].get("building", ""))]
			check(now_last == tag_last, "Shift+click Down arrow jumps front project directly to end of gov queue")

		var ou1 := ui.right_outliner.panel.find_child("OutlinerQueueUpBtn_%d" % i1, true, false) as Button
		var od0 := ui.right_outliner.panel.find_child("OutlinerQueueDownBtn_%d" % i0, true, false) as Button
		check(ou1 != null and not ou1.disabled and od0 != null and not od0.disabled, "RightOutliner renders compact queue reorder arrow buttons")
		if ou1 != null:
			var pre_o0 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
			var pre_o1 := "%s:%s" % [str(game.sim.queue[i1].get("region", "")), str(game.sim.queue[i1].get("building", ""))]
			ou1.pressed.emit()
			await frame()
			var post_o0 := "%s:%s" % [str(game.sim.queue[i0].get("region", "")), str(game.sim.queue[i0].get("building", ""))]
			var post_o1 := "%s:%s" % [str(game.sim.queue[i1].get("region", "")), str(game.sim.queue[i1].get("building", ""))]
			check(post_o0 == pre_o1 and post_o1 == pre_o0, "Clicking RightOutliner queue Up arrow reorders queue and refreshes")

	# ── 12. Character Portraits & Historical Companies Verification ──
	dh.close_all()
	ui.tooltip_overlay.clear_all()
	game.modal = ""
	check(Data.COMPANIES.size() >= 34, "Historical company roster expanded cleanly (%d firms)" % Data.COMPANIES.size())
	check(game.sim.is_company_historical_for("standard_oil") and game.sim.is_company_historical_for("general_electric") and game.sim.is_company_historical_for("singer_sewing"), "USA historical firms identified accurately")
	check(not game.sim.is_company_available_for("hanyeping_iron") and not game.sim.establish_company("hanyeping_iron"), "Foreign-exclusive historical company blocked for USA")

	ui.politics_panel.active_tab = "coalition"
	ui.politics_panel.open(true)
	await frame()
	await RenderingServer.frame_post_draw
	var pol_portraits: Array = dh.find_children("CharPortrait_*", "PanelContainer", true, false)
	check(pol_portraits.size() >= 2, "Politics coalition tab mounts ruler & IG leader portraits (%d)" % pol_portraits.size())
	root.get_texture().get_image().save_png("res://build/screenshots/ui_09_politics_gov_tier_l.png")

	ui.military_panel.active_tab = "commanders"
	ui.military_panel.open(true)
	await frame()
	await RenderingServer.frame_post_draw
	var cmd_portraits: Array = dh.find_children("CharPortrait_*", "PanelContainer", true, false)
	check(cmd_portraits.size() >= 3, "Military commanders tab mounts historical commander portraits (%d)" % cmd_portraits.size())
	root.get_texture().get_image().save_png("res://build/screenshots/ui_33_commanders_portraits.png")

	ui.population_panel.right_tab = "agitators"
	ui.population_panel.open(true)
	await frame()
	await RenderingServer.frame_post_draw
	var ag_portraits: Array = dh.find_children("CharPortrait_*", "PanelContainer", true, false)
	check(ag_portraits.size() >= 3, "Population agitators tab mounts historical agitator portraits (%d)" % ag_portraits.size())
	root.get_texture().get_image().save_png("res://build/screenshots/ui_34_agitators_portraits.png")

	ui.diplomacy_panel.active_tab = "countries"
	ui.diplomacy_panel.selected_cid = "GBR"
	ui.diplomacy_panel.open(true)
	await frame()
	var dip_portraits: Array = dh.find_children("CharPortrait_*", "PanelContainer", true, false)
	check(dip_portraits.size() >= 1, "Diplomacy country inspector mounts foreign ruler portrait (%d)" % dip_portraits.size())

	ui.progress_panel.companies_tab = "companies"
	ui.progress_panel.comp_filter = "all"
	ui.progress_panel.open_companies(true)
	await frame()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/screenshots/ui_28_companies.png")

	print("UI v2 Verification complete: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

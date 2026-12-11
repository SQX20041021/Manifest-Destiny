extends RefCounted
## Imperial HUD: floating top-left flag & capacities capsule, top-center alert medallion, top-right clockwork date/speed capsule, left 54px medallion rail, and bottom-center lens dock.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")

const NAV_TABS := [
	{"id": "overview", "label": "总览", "icon": "crown", "key": "1"},
	{"id": "construction", "label": "建造", "icon": "factory", "key": "2"},
	{"id": "market", "label": "市场", "icon": "market", "key": "3"},
	{"id": "population", "label": "人口", "icon": "population", "key": "4"},
	{"id": "politics", "label": "政治", "icon": "politics", "key": "5"},
	{"id": "technology", "label": "科技", "icon": "book", "key": "6"},
	{"id": "diplomacy", "label": "外交", "icon": "diplomacy", "key": "7"},
	{"id": "military", "label": "军事", "icon": "military", "key": "8"},
	{"id": "journal", "label": "日志", "icon": "journal", "key": "9"},
]

const LENS_MODES := [
	{"id": "political", "label": "政治疆域", "short": "政治", "icon": "crown"},
	{"id": "population", "label": "人口密度", "short": "人口", "icon": "population"},
	{"id": "culture", "label": "文化分布", "short": "文化", "icon": "book"},
	{"id": "religion", "label": "宗教信仰", "short": "宗教", "icon": "book"},
	{"id": "industry", "label": "工业分布", "short": "工业", "icon": "factory"},
	{"id": "trade", "label": "全球航线", "short": "航线", "icon": "ship"},
	{"id": "state_value", "label": "州域战略价值", "short": "价值", "icon": "scales"},
	{"id": "state_infamy", "label": "吞并恶名预期", "short": "恶名", "icon": "military"},
]


var _rail_y: float = -1.0
var _last_anim_time: float = -1.0


static func _view_size(prim: UIPrimitives) -> Vector2:
	if prim.host is Control and (prim.host as Control).size.x > 0.0:
		return (prim.host as Control).size
	return Vector2(1600.0, 1000.0)


static func clock_rect(vw: float) -> Rect2:
	var w := 376.0 if vw >= 1380.0 else 348.0
	return Rect2(vw - w, 0.0, w, 68.0)


static func top_left_rect(vw: float) -> Rect2:
	var min_bridge := 196.0 if vw >= 1180.0 else 0.0
	var max_w := clock_rect(vw).position.x - 10.0 - min_bridge
	var min_w := 566.0 if vw < 1420.0 else 740.0
	return Rect2(0.0, 0.0, clampf(max_w, min_w, 904.0), 72.0)


static func bridge_rect(vw: float) -> Rect2:
	var lx := top_left_rect(vw).end.x + 6.0
	var rx := clock_rect(vw).position.x - 6.0
	var avail := rx - lx
	if avail < 168.0:
		return Rect2()
	var bw := clampf(avail, 168.0, 390.0)
	return Rect2(lx + (avail - bw) * 0.5, 0.0, bw, 56.0)


static func outliner_toggle_rect(vw: float) -> Rect2:
	var ow: float = 304.0 if vw < 1260.0 else 320.0
	return Rect2(vw - ow - 10.0, 76.0, ow, 26.0)


static func _dock_width(vw: float, drawer_open: bool = false) -> float:
	if vw < 1320.0:
		return 506.0
	return 524.0 if drawer_open else 624.0


static func lens_dock_rect(vw: float, vh: float, outliner_open: bool = true, drawer_open: bool = false) -> Rect2:
	var w := _dock_width(vw, drawer_open)
	var outliner_w: float = 314.0 if vw < 1260.0 else 330.0
	var right_edge := (vw - outliner_w - 10.0) if (outliner_open and (drawer_open or vw < 1540.0)) else (vw - 16.0)
	var stat := status_rect(vw, vh, outliner_open, drawer_open)
	var min_x := stat.end.x + 10.0 if vw < 1460.0 else 564.0
	var target_x := (vw - w) * 0.5
	if drawer_open:
		var drawer_w := clampf(vw - 80.0, 520.0, 650.0)
		var open_left := 64.0 + drawer_w + 12.0
		if right_edge - open_left >= w:
			min_x = open_left
			target_x = open_left + (right_edge - open_left - w) * 0.5
	var max_x := maxf(min_x, right_edge - w)
	var x := clampf(target_x, min_x, max_x)
	return Rect2(x, vh - 62.0, w, 62.0)


static func status_rect(vw: float, vh: float, outliner_open: bool = true, drawer_open: bool = false) -> Rect2:
	var w := _dock_width(vw, drawer_open)
	var outliner_w: float = 314.0 if vw < 1260.0 else 330.0
	var right_edge := (vw - outliner_w - 10.0) if (outliner_open and (drawer_open or vw < 1540.0)) else (vw - 16.0)
	var max_before_dock := maxf(210.0, right_edge - w - 76.0)
	var centered_dock_x := (vw - w) * 0.5
	var sw := clampf(minf(max_before_dock, centered_dock_x - 82.0), 210.0, 480.0)
	return Rect2(62.0, vh - 42.0, sw, 34.0)


func draw(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var atlas = main.atlas
	if sim == null:
		return

	var view := _view_size(prim)
	_draw_left_rail(main, prim, theme, sim, view)
	_draw_top_left_capsule(main, prim, theme, sim, view)
	_draw_top_center_bridge(main, prim, theme, sim, view)
	_draw_top_right_clock(main, prim, theme, sim, view)
	_draw_migration_banner(main, prim, theme, view)
	_draw_bottom_lens_dock(main, prim, theme, atlas, view)
	_draw_colony_aim_banner(main, prim, theme, view)
	_draw_bottom_left_status(main, prim, theme, sim, atlas, view)
	_draw_opening_briefing(main, prim, theme, sim, view)


func _draw_shaped_slab(prim: UIPrimitives, rect: Rect2, cut_bl: float = 0.0, cut_br: float = 0.0, cut_tl: float = 0.0, cut_tr: float = 0.0) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var poly := PackedVector2Array([
		Vector2(x0 + cut_tl, y0),
		Vector2(x1 - cut_tr, y0),
		Vector2(x1, y0 + cut_tr),
		Vector2(x1, y1 - cut_br),
		Vector2(x1 - cut_br, y1),
		Vector2(x0 + cut_bl, y1),
		Vector2(x0, y1 - cut_bl),
		Vector2(x0, y0 + cut_tl),
	])
	var shadow := PackedVector2Array()
	for p in poly:
		shadow.append(p + Vector2(0.0, 4.0))
	prim.host.draw_colored_polygon(shadow, Color(0.02, 0.02, 0.025, 0.58))
	prim.host.draw_colored_polygon(poly, Color(0.155, 0.184, 0.192, 0.965))
	var pat_tex: Texture2D = prim.theme.ui_textures.get("header_pattern", null) if prim.theme != null else null
	if pat_tex != null:
		var pat_r := Rect2(x0 + maxf(cut_tl, cut_bl) * 0.6 + 2.0, y0 + 2.0, maxf(16.0, rect.size.x - maxf(cut_tl, cut_bl) - maxf(cut_tr, cut_br) - 4.0), maxf(8.0, rect.size.y - 6.0))
		prim.host.draw_texture_rect(pat_tex, pat_r, true, Color(1.0, 0.94, 0.80, 0.075))
	# Top highlight sheen + sculpted double aged-gold molding
	prim.host.draw_line(Vector2(x0 + cut_tl + 2.0, y0 + 2.0), Vector2(x1 - cut_tr - 2.0, y0 + 2.0), Color(0.95, 0.88, 0.72, 0.16), 1.0)
	var closed := PackedVector2Array(poly)
	closed.append(poly[0])
	prim.host.draw_polyline(closed, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.82), 1.6, true)
	var inner := PackedVector2Array([
		Vector2(x0 + cut_tl + 1.0, y0 + 3.0),
		Vector2(x1 - cut_tr - 1.0, y0 + 3.0),
		Vector2(x1 - 3.0, y0 + cut_tr + 1.0),
		Vector2(x1 - 3.0, y1 - cut_br - 1.0),
		Vector2(x1 - cut_br - 1.0, y1 - 3.0),
		Vector2(x0 + cut_bl + 1.0, y1 - 3.0),
		Vector2(x0 + 3.0, y1 - cut_bl - 1.0),
		Vector2(x0 + 3.0, y0 + cut_tl + 1.0),
	])
	inner.append(inner[0])
	prim.host.draw_polyline(inner, Color(UITheme.BRASS_DARK.r, UITheme.BRASS_DARK.g, UITheme.BRASS_DARK.b, 0.55), 0.9, true)


func _draw_left_rail(main, prim: UIPrimitives, _theme: UITheme, sim, view: Vector2) -> void:
	var vh: float = view.y
	var rail := Rect2(0.0, 72.0, 54.0, maxf(400.0, vh - 72.0))
	prim.host.draw_rect(Rect2(rail.position + Vector2(2.0, 0.0), rail.size), Color(0.012, 0.018, 0.02, 0.56))
	prim.host.draw_rect(rail, Color(0.118, 0.146, 0.154, 0.965))
	var pat_tex: Texture2D = prim.theme.ui_textures.get("header_pattern", null) if prim.theme != null else null
	if pat_tex != null:
		prim.host.draw_texture_rect(pat_tex, Rect2(2.0, 76.0, 48.0, maxf(100.0, vh - 82.0)), true, Color(1.0, 0.94, 0.80, 0.09))
	# Art Nouveau double brass molding down right edge of rail
	prim.host.draw_line(Vector2(54.0, 72.0), Vector2(54.0, vh), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.78), 1.6)
	prim.host.draw_line(Vector2(51.0, 72.0), Vector2(51.0, vh), Color(UITheme.BRASS_DARK.r, UITheme.BRASS_DARK.g, UITheme.BRASS_DARK.b, 0.48), 0.9)

	var util_top := vh - 180.0
	var start_y := 108.0 if vh >= 780.0 else 98.0
	var step := clampf((util_top - 28.0 - start_y) / float(NAV_TABS.size()), 41.0, 52.0)
	var radius := 18.5 if step >= 47.0 else 16.0

	var active_idx := 0
	for ti in range(NAV_TABS.size()):
		if NAV_TABS[ti].id == main.tab:
			active_idx = ti
			break
	var target_y := start_y + float(active_idx) * step
	var dt := 0.016
	if _last_anim_time >= 0.0:
		dt = clampf(prim.anim_time - _last_anim_time, 0.0, 0.1)
	_last_anim_time = prim.anim_time
	if _rail_y < 0.0:
		_rail_y = target_y
	else:
		_rail_y = lerpf(_rail_y, target_y, 1.0 - exp(-24.0 * dt))
		if absf(_rail_y - target_y) > 0.35:
			prim.request_anim_frame()
		else:
			_rail_y = target_y

	# Victoria 3 gilded active crescent & bracket carriage
	prim.host.draw_circle(Vector2(27.0, _rail_y), radius + 5.5, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.16))
	prim.host.draw_rect(Rect2(0.0, _rail_y - 16.0, 4.0, 32.0), UITheme.BRASS_BRIGHT)
	prim.host.draw_colored_polygon(PackedVector2Array([
		Vector2(54.0, _rail_y - 7.0),
		Vector2(48.0, _rail_y),
		Vector2(54.0, _rail_y + 7.0),
	]), UITheme.BRASS_BRIGHT)

	var y := start_y
	for item in NAV_TABS:
		var badge := ""
		var badge_col := UITheme.RED
		if item.id == "construction" and not sim.queue.is_empty():
			badge = str(sim.queue.size())
			badge_col = UITheme.GREEN.darkened(0.25)
		elif item.id == "technology" and sim.research == "":
			badge = "!"
			badge_col = Color("8c6823")
		elif item.id == "military" and not sim.conflict.state.is_empty():
			badge = "战"
			badge_col = Color("8e2922")
		elif item.id == "journal" and not sim.active_event.is_empty():
			badge = "!"
			badge_col = Color("8e2922")

		prim.circle_medallion(
			Vector2(27.0, y),
			radius,
			item.icon,
			main.tab == item.id,
			"switch_tab",
			[item.id],
			item.label,
			badge,
			badge_col
		)
		y += step

	# Bottom utility buttons anchored to viewport height
	prim.divider(Vector2(7.0, vh - 180.0), 40.0, 0.42)
	prim.circle_medallion(Vector2(27.0, vh - 146.0), 14.5, "save", false, "save_campaign", [], "快速存档 (S)")
	prim.circle_medallion(Vector2(27.0, vh - 104.0), 14.5, "map", main.modal == "help", "open_modal", ["help"], "操作指南 (F1)")
	prim.circle_medallion(Vector2(27.0, vh - 62.0), 14.5, "gear", main.modal == "menu", "open_modal", ["menu"], "系统菜单 (Esc)")


func _draw_top_left_capsule(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var cap := top_left_rect(view.x)
	var upper_h := 42.0
	var lower_h := 28.0
	var upper_r := Rect2(cap.position.x, cap.position.y, cap.size.x, upper_h)
	var lower_r := Rect2(cap.position.x + 54.0, cap.position.y + upper_h - 1.0, cap.size.x - 68.0, lower_h + 1.0)

	# Victoria 3 iconic stepped 2-tier Art Nouveau top-left ribbon:
	# Lower recessed macro strip drawn first, then upper gilded capacities bar overlapping seamlessly
	_draw_shaped_slab(prim, lower_r, 0.0, 14.0, 0.0, 0.0)
	prim.host.draw_rect(Rect2(lower_r.position.x + 2.0, lower_r.position.y + 1.0, lower_r.size.x - 16.0, lower_r.size.y - 4.0), Color(0.082, 0.104, 0.112, 0.72))
	_draw_shaped_slab(prim, upper_r, 0.0, 12.0, 0.0, 0.0)

	# Left Flag Escutcheon housing (spans across top-left corner just like V3)
	var esc_r := Rect2(0.0, 0.0, 86.0, 72.0)
	prim.host.draw_rect(esc_r, Color(0.125, 0.152, 0.160, 0.98))
	prim.host.draw_line(Vector2(86.0, 0.0), Vector2(86.0, 72.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.65), 1.3)
	prim.host.draw_line(Vector2(0.0, 72.0), Vector2(86.0, 72.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.75), 1.5)

	var flag_rect := Rect2(8.0, 6.0, 70.0, 44.0)
	prim.register_button(flag_rect, "open_modal", ["country_select"], "切换扮演国家")
	var meta: Dictionary = sim.countries.get(sim.player, {})
	prim.host.draw_rect(flag_rect.grow(2.5), Color(0.06, 0.05, 0.035, 0.94))
	var flag_meta: Dictionary = meta.duplicate()
	flag_meta["laws"] = sim.passed_laws
	main.set_meta("_flag_slot_hud", {"cid": sim.player, "rect": flag_rect, "meta": flag_meta})
	if Flags.is_waving_supported():
		Flags.draw_waving_socket(prim.host, flag_rect)
	else:
		Flags.draw_flag(prim.host, sim.player, flag_rect, flag_meta)
	prim.host.draw_rect(flag_rect.grow(1.5), UITheme.BRASS_BRIGHT, false, 1.4)
	prim.host.draw_rect(flag_rect.grow(-0.5), Color(0.04, 0.04, 0.04, 0.45), false, 0.8)

	# Victoria 3 Great Power Rank Laurel Medallion overlapping bottom of Flag Escutcheon
	var rank_info: Dictionary = sim.country_rank_info()
	var rank_val := int(rank_info.get("rank", 1))
	var is_rec: bool = sim.is_recognized()
	var rpill := Rect2(8.0, 53.0, 70.0, 16.0)
	var rrim := UITheme.BRASS_BRIGHT if is_rec else UITheme.AMBER
	prim.host.draw_rect(rpill, Color(0.18, 0.145, 0.08, 0.96) if is_rec else Color(0.18, 0.13, 0.10, 0.94))
	prim.host.draw_rect(rpill, rrim, false, 1.1)
	var rtxt := ("#%d %s" % [rank_val, str(rank_info.get("short", "列强")).left(2)]) if is_rec else "未受承认"
	prim.center_text(rtxt, rpill, 10, rrim, "numbers" if is_rec else "body", true)
	prim.register_button(rpill, "open_rankings", [], "tip:prestige")

	# Country Title in Upper Tier (x=94..204)
	var cname: String = str(meta.get("name", sim.player))
	var title_w := 112.0 if cap.size.x >= 720.0 else 96.0
	var title_size: int = 16
	while title_size > 11 and theme.measure(cname, title_size, "display") > title_w:
		title_size -= 1
	var obs_on: bool = bool(main.get("observer_mode"))
	var cname_shown: String = _ellipsis(theme, cname, title_w, title_size, "display")
	prim.text(cname_shown, Vector2(93.0, 21.0), title_size, UITheme.BRIGHT, "display", true)
	var cname_w: float = theme.measure(cname_shown, title_size, "display")
	if obs_on and cname_w + 26.0 <= title_w:
		var ai_r := Rect2(93.0 + cname_w + 5.0, 7.0, 22.0, 15.0)
		prim.host.draw_rect(ai_r, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.28))
		prim.host.draw_rect(ai_r, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.78), false, 1.0)
		prim.center_text("AI", ai_r, 9, UITheme.BRIGHT, "body", true)
	var gov_sub := _ellipsis(theme, "%s · %s" % [str(meta.get("government", "宪政")), str(rank_info.get("label", ""))], title_w, 10, "body")
	prim.text(gov_sub, Vector2(93.0, 35.0), 10, UITheme.MUTED)

	var div1_x := 93.0 + title_w + 6.0
	prim.host.draw_line(Vector2(div1_x, 5.0), Vector2(div1_x, upper_h - 5.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45), 1.0)

	# ── UPPER TIER: 4 Victoria 3 Capacities + Gold Reserve / Debt Bar ──
	var avail_top := cap.end.x - (div1_x + 8.0) - 16.0
	var cap_w := clampf(avail_top * 0.145, 64.0, 96.0)
	var cap_gap := 4.0
	var cx := div1_x + 8.0

	var bur_net: int = int(sim.bureaucracy - sim.bureaucracy_upkeep)
	var bur_ratio := clampf(float(sim.bureaucracy) / maxf(float(sim.bureaucracy_upkeep) * 1.4, 20.0), 0.08, 1.0)
	_v3_capacity_cell(prim, theme, Rect2(cx, 5.0, cap_w, 32.0), "scroll", "%+d" % bur_net, bur_ratio, UITheme.GREEN if bur_net >= 0 else UITheme.RED, Color("5a92a8"), "tip:bureaucracy")
	cx += cap_w + cap_gap

	var auth_ratio := clampf(float(sim.authority) / 100.0, 0.08, 1.0)
	_v3_capacity_cell(prim, theme, Rect2(cx, 5.0, cap_w, 32.0), "crown", "%d" % int(sim.authority), auth_ratio, UITheme.BLUE if sim.authority >= 0 else UITheme.RED, Color("8a6eb5"), "tip:authority")
	cx += cap_w + cap_gap

	# 引擎上限≈100（refresh_influence 钳制），此前 ÷250 让条最长只到 40%。
	var inf_cap: float = maxf(1.0, float(sim.get("influence_capacity", 100.0)))
	var inf_ratio := clampf(float(sim.influence) / inf_cap, 0.08, 1.0)
	_v3_capacity_cell(prim, theme, Rect2(cx, 5.0, cap_w, 32.0), "diplomacy", "%d" % int(sim.influence), inf_ratio, UITheme.RED if sim.influence_net < 0.0 else UITheme.BRIGHT, Color("c8a454"), "tip:influence")
	cx += cap_w + cap_gap

	var conv_free := int(round(float(sim.convoys) - float(sim.convoys_used)))
	var conv_ratio := clampf(1.0 - float(sim.convoys_used) / maxf(float(sim.convoys), 1.0), 0.06, 1.0)
	_v3_capacity_cell(prim, theme, Rect2(cx, 5.0, cap_w, 32.0), "ship", "%+d" % conv_free, conv_ratio, UITheme.RED if conv_free < 0 else UITheme.GREEN, Color("5ca68c"), "tip:convoys")
	cx += cap_w + 8.0

	# Victoria 3 Signature Horizontal Gold Reserve / Debt Bar
	var tres_w := maxf(124.0, cap.end.x - cx - 18.0)
	var tres_r := Rect2(cx, 6.0, tres_w, 30.0)
	var in_debt: bool = float(sim.treasury) < 0.0
	var max_res: float = maxf(float(sim.credit_limit) * 0.65, 250000.0)
	var bar_frac := clampf(absf(float(sim.treasury)) / maxf(float(sim.credit_limit) if in_debt else max_res, 1.0), 0.05, 1.0)
	prim.register_button(tres_r, "switch_tab", ["market"], "tip:treasury")
	prim.host.draw_rect(tres_r, Color(0.08, 0.10, 0.11, 0.92))
	var fill_col := Color("a83228") if in_debt else Color("b48c36")
	var fill_w := tres_r.size.x * bar_frac
	prim.host.draw_rect(Rect2(tres_r.position.x, tres_r.position.y, fill_w, tres_r.size.y), Color(fill_col.r, fill_col.g, fill_col.b, 0.38))
	prim.host.draw_rect(Rect2(tres_r.position.x, tres_r.end.y - 4.0, fill_w, 4.0), fill_col.lightened(0.18))
	prim.host.draw_rect(tres_r, UITheme.RED if in_debt else Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.72), false, 1.15)
	theme.icon(prim.host, "coin", Vector2(tres_r.position.x + 14.0, tres_r.get_center().y), 0.44, UITheme.RED if in_debt else UITheme.BRASS_BRIGHT)
	var bal_col := UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED
	var bal_str := UITheme.money(sim.balance, true)
	var tr_str := UITheme.money(sim.treasury)
	var tr_full := "%s (%s)" % [tr_str, bal_str]
	var tr_fs := 13 if tres_w >= 170.0 else 11
	while tr_fs > 10 and theme.measure(tr_full, tr_fs, "numbers") > tres_w - 30.0:
		tr_fs -= 1
	prim.text(tr_str, Vector2(tres_r.position.x + 26.0, tres_r.position.y + 19.0), tr_fs, UITheme.BRIGHT if not in_debt else UITheme.RED, "numbers", true)
	var tr_w_px := theme.measure(tr_str, tr_fs, "numbers")
	if tres_r.position.x + 30.0 + tr_w_px + theme.measure(bal_str, tr_fs - 1, "numbers") < tres_r.end.x - 4.0:
		prim.text(bal_str, Vector2(tres_r.position.x + 32.0 + tr_w_px, tres_r.position.y + 19.0), tr_fs - 1, bal_col, "numbers", true)

	# ── LOWER STEPPED TIER: 5-Step Tax Coin Rack + National Macro Strip ──
	var ly := upper_h + 3.0
	var lh := lower_h - 6.0
	# Compact Victoria 3 5-Step Tax Coin Pips (no verbose words)
	var hud_tier_cols := [Color("78b88a"), Color("a5c787"), UITheme.BRASS_BRIGHT, Color("e39a54"), UITheme.RED]
	var tax_x0 := 92.0
	var tax_bw := 20.0 if title_w >= 110.0 else 17.5
	for t_i in range(5):
		var tx_r := Rect2(tax_x0 + float(t_i) * (tax_bw + 2.0), ly + 1.0, tax_bw, lh - 2.0)
		var tier: Dictionary = Data.TAX_TIERS[t_i] if t_i < Data.TAX_TIERS.size() else {}
		var is_sel: bool = int(sim.tax_level) == t_i
		var is_lit: bool = t_i <= int(sim.tax_level)
		var tcol: Color = hud_tier_cols[t_i]
		var ttip := "第 %d 档税率 (%.0f%% · %s) — %s" % [t_i + 1, float(tier.get("rate", 0.13)) * 100.0, str(tier.get("name", "")), str(tier.get("desc", "调整国民税率档位"))]
		prim.button(tx_r, "", is_sel, "tax", [t_i], ttip, "", 9, "default" if is_sel else "secondary")
		var bh := 4.0 + float(t_i) * 2.0
		var bar_r := Rect2(tx_r.position.x + 4.0, tx_r.end.y - 3.0 - bh, tx_r.size.x - 8.0, bh)
		if is_lit:
			prim.host.draw_rect(bar_r, tcol if is_sel else Color(tcol.r, tcol.g, tcol.b, 0.72))
		else:
			prim.host.draw_rect(bar_r, Color(0.22, 0.26, 0.27, 0.55))
		if is_sel:
			prim.host.draw_rect(tx_r, tcol, false, 1.1)

	prim.host.draw_line(Vector2(div1_x, upper_h + 3.0), Vector2(div1_x, cap.end.y - 4.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.35), 1.0)

	# Inline Macro Strip: GDP | 人口 | 生活 | 识字 | 合法 | 恶名 | 忠/激 | 陆/海
	var leg_v: int = sim.legitimacy()
	var leg_col := UITheme.GREEN if leg_v >= 75 else (UITheme.RED if leg_v < 25 else UITheme.AMBER)
	var inf_col := UITheme.RED if sim.infamy >= 50.0 else (UITheme.AMBER if sim.infamy >= 25.0 else UITheme.TEXT)
	var rad_ratio: float = sim.radicals / maxf(sim.population * 1000000.0, 1.0)
	var rad_col := UITheme.RED if rad_ratio > 0.06 else (UITheme.AMBER if rad_ratio > 0.03 else UITheme.TEXT)
	var macro_items := [
		{"icon": "factory", "val": UITheme.money(sim.gdp), "col": UITheme.BRIGHT, "tip": "tip:gdp", "w": 1.25},
		{"icon": "population", "val": "%.1fM" % sim.population, "col": UITheme.BRIGHT, "tip": "tip:pop", "w": 0.95},
		{"icon": "farm", "val": "%.1f" % sim.sol, "col": UITheme.GREEN if sim.sol >= 11.0 else UITheme.TEXT, "tip": "tip:sol", "w": 0.80},
		{"icon": "book", "val": "%d%%" % int(round(sim.literacy)), "col": UITheme.BLUE, "tip": "tip:lit", "w": 0.80},
		{"icon": "politics", "val": "%d%%" % leg_v, "col": leg_col, "tip": "tip:legitimacy", "w": 0.80},
		{"icon": "flag", "val": "%.0f" % sim.infamy, "col": inf_col, "tip": "tip:infamy", "w": 0.72},
		{"icon": "swords", "val": "%.0f/%.0f万" % [sim.loyalists / 10000.0, sim.radicals / 10000.0], "col": rad_col, "tip": "tip:radicals", "w": 1.25},
		{"icon": "military", "val": "%d/%d" % [sim.army, sim.navy], "col": UITheme.BRIGHT, "tip": "tip:military", "w": 0.90},
	]
	var total_wt := 0.0
	for mi in macro_items:
		total_wt += float(mi.w)
	var mx := div1_x + 8.0
	var m_avail := lower_r.end.x - 16.0 - mx
	for idx_m in range(macro_items.size()):
		var mi: Dictionary = macro_items[idx_m]
		var mw := m_avail * (float(mi.w) / total_wt)
		var mr := Rect2(mx, ly, mw, lh)
		prim.register_button(mr, "noop", [], str(mi.tip))
		theme.icon(prim.host, str(mi.icon), Vector2(mr.position.x + 8.0, mr.get_center().y), 0.35, UITheme.BRASS_BRIGHT)
		var vtxt := str(mi.val)
		var mfs := 12 if mw >= 64.0 else 10
		while mfs > 9 and theme.measure(vtxt, mfs, "numbers") > mw - 18.0:
			mfs -= 1
		theme.text(prim.host, _ellipsis(theme, vtxt, maxf(16.0, mw - 18.0), mfs, "numbers"), Vector2(mr.position.x + 17.0, mr.get_center().y + 4.5), mfs, mi.col, "numbers", true)
		if idx_m < macro_items.size() - 1:
			prim.host.draw_line(Vector2(mr.end.x - 1.0, ly + 4.0), Vector2(mr.end.x - 1.0, ly + lh - 4.0), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.35), 1.0)
		mx += mw


func _v3_capacity_cell(prim: UIPrimitives, theme: UITheme, rect: Rect2, kind: String, value: String, bar_ratio: float, vcol: Color, bar_col: Color, tip: String) -> void:
	prim.register_button(rect, "noop", [], tip)
	var ic_c := Vector2(rect.position.x + 13.0, rect.get_center().y)
	prim.host.draw_circle(ic_c, 11.0, Color(0.09, 0.12, 0.13, 0.94))
	prim.host.draw_arc(ic_c, 11.0, 0.0, TAU, 18, Color(bar_col.r, bar_col.g, bar_col.b, 0.72), 1.2, true)
	theme.icon(prim.host, kind, ic_c, 0.44, UITheme.BRASS_BRIGHT)
	var tx := rect.position.x + 28.0
	var avail_w := maxf(24.0, rect.size.x - 30.0)
	var vsz := 14
	while vsz > 10 and theme.measure(value, vsz, "numbers") > avail_w:
		vsz -= 1
	theme.text(prim.host, _ellipsis(theme, value, avail_w, vsz, "numbers"), Vector2(tx, rect.position.y + 17.5), vsz, vcol, "numbers", true)
	# Signature Victoria 3 horizontal capacity fill meter right beneath the number
	var br := Rect2(tx, rect.position.y + 23.0, avail_w - 2.0, 4.5)
	prim.host.draw_rect(br, Color(0.07, 0.09, 0.10, 0.88))
	prim.host.draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(bar_ratio, 0.04, 1.0), br.size.y)), bar_col)
	prim.host.draw_rect(br, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.32), false, 0.8)


func _kpi_cell(prim: UIPrimitives, theme: UITheme, rect: Rect2, kind: String, label: String, value: String, vcol: Color, tip: String) -> void:
	prim.register_button(rect, "noop", [], tip)
	var ic_c := Vector2(rect.position.x + 11.0, rect.position.y + rect.size.y * 0.5)
	prim.host.draw_circle(ic_c, 9.5, Color(0.11, 0.13, 0.14, 0.85))
	prim.host.draw_arc(ic_c, 9.5, 0.0, TAU, 16, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.34), 0.9, true)
	theme.icon(prim.host, kind, ic_c, 0.42, UITheme.BRASS_BRIGHT)
	var avail_w := maxf(24.0, rect.size.x - 25.0)
	var lbl_sz := 12 if rect.size.x >= 76.0 else 11
	theme.text(prim.host, _ellipsis(theme, label, avail_w, lbl_sz, "body"), Vector2(rect.position.x + 24.0, rect.position.y + 11.5), lbl_sz, UITheme.MUTED)
	var vsize := 15
	while vsize > 11 and theme.measure(value, vsize, "numbers") > avail_w:
		vsize -= 1
	theme.text(prim.host, _ellipsis(theme, value, avail_w, vsize, "numbers"), Vector2(rect.position.x + 24.0, rect.position.y + 26.0), vsize, vcol, "numbers", true)


func _ellipsis(theme: UITheme, content: String, max_w: float, fsize: int, kind: String) -> String:
	if theme.measure(content, fsize, kind) <= max_w:
		return content
	var trimmed := content
	while trimmed.length() > 1 and theme.measure(trimmed + "…", fsize, kind) > max_w:
		trimmed = trimmed.substr(0, trimmed.length() - 1)
	return trimmed + "…"


var _cached_rank_key := ""
var _cached_rank_val: int = 1


func _draw_top_center_bridge(_main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	# Victoria 3 Top-Center Hanging Circular Alert Medallions (leaves map sky open!)
	var bridge := bridge_rect(view.x)
	if bridge.size.x < 168.0:
		return
	var alerts := _gather_alerts(sim)
	var center_x := bridge.position.x + bridge.size.x * 0.5
	if not alerts.is_empty():
		var max_show := mini(alerts.size(), maxi(3, int((bridge.size.x - 16.0) / 46.0)))
		var step := 44.0
		var rail_w := float(max_show) * step + 18.0
		var rail_r := Rect2(center_x - rail_w * 0.5, 0.0, rail_w, 8.0)
		prim.host.draw_rect(rail_r, Color(0.14, 0.16, 0.17, 0.94))
		prim.host.draw_line(Vector2(rail_r.position.x, rail_r.end.y), Vector2(rail_r.end.x, rail_r.end.y), UITheme.BRASS, 1.4)
		var x0 := center_x - float(max_show - 1) * step * 0.5
		for ai in range(max_show):
			var al: Dictionary = alerts[ai]
			var cx := x0 + float(ai) * step
			var cy := 28.0
			var is_crit: bool = bool(al.get("crit", false))
			var is_pos: bool = bool(al.get("positive", false))
			# Hanging brass ribbon strap from top edge
			var strap_col: Color = Color("7a241e") if is_crit else (Color("1e5938") if is_pos else Color("5e4b26"))
			prim.host.draw_rect(Rect2(cx - 4.0, 5.0, 8.0, 10.0), strap_col)
			prim.host.draw_rect(Rect2(cx - 4.0, 5.0, 8.0, 10.0), UITheme.BRASS, false, 0.9)
			var badge := str(al.get("badge", ""))
			if ai == max_show - 1 and alerts.size() > max_show:
				badge = "+%d" % (alerts.size() - max_show + 1)
			elif is_crit and badge == "":
				badge = "!"
			var tip_txt := "政令提醒 · %s\n点击立即前往" % str(al.get("msg", ""))
			if ai == max_show - 1 and alerts.size() > max_show:
				var extra_msgs: Array[String] = []
				for aj in range(ai, alerts.size()):
					extra_msgs.append("• " + str(alerts[aj].get("msg", "")))
				tip_txt = "多项待办提醒：\n" + "\n".join(extra_msgs)
			var rim_c := Color("b6362a") if is_crit else (Color("3ca86a") if is_pos else Color("b48630"))
			if is_crit:
				var pulse := 0.25 + 0.15 * sin(prim.anim_time * 4.2)
				prim.host.draw_circle(Vector2(cx, cy), 20.5, Color(UITheme.RED.r, UITheme.RED.g, UITheme.RED.b, pulse))
			elif is_pos:
				var gp := 0.22 + 0.12 * sin(prim.anim_time * 3.2)
				prim.host.draw_circle(Vector2(cx, cy), 20.5, Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, gp))
			var al_act: String = str(al.get("action", "switch_tab"))
			var al_args: Array = al.get("args", [str(al.get("tab", "journal"))])
			prim.circle_medallion(Vector2(cx, cy), 16.5, str(al.get("icon", "journal")), is_crit, al_act, al_args, tip_txt, badge, rim_c)
	else:
		# Calm Victoria 3 compact research/construction crown capsule (slim 34px, never bulky)
		var cw := minf(bridge.size.x - 12.0, 296.0)
		var cap_r := Rect2(center_x - cw * 0.5, 0.0, cw, 34.0)
		_draw_shaped_slab(prim, cap_r, 10.0, 10.0, 0.0, 0.0)
		prim.register_button(cap_r, "switch_tab", ["technology"], "查看当前科研与国家建设进程")
		if sim.research != "" and Data.TECHS.has(sim.research):
			var tspec: Dictionary = Data.TECHS[sim.research]
			var eff_c: float = sim.tech_effective_cost(sim.research)
			var pct := clampf(float(sim.research_progress) / maxf(eff_c, 1.0), 0.0, 1.0)
			prim.progress_row(Rect2(cap_r.position.x + 14.0, 4.0, cap_r.size.x - 28.0, 24.0), "科研: " + str(tspec.name), pct, UITheme.BLUE, "%d%%" % int(round(pct * 100.0)))
		else:
			prim.center_text("国泰政安 · 枢机运转如常", cap_r, 11, UITheme.BRASS_BRIGHT, "display")


func _gather_alerts(sim) -> Array:
	var list: Array = []
	if not sim.active_event.is_empty():
		list.append({"tab": "journal", "icon": "journal", "crit": true, "msg": "待抉择重大事件"})
	# 革命/分离危机：progress 0-85 期间唯一可见入口（85 后强制弹窗）。
	var cr_v = sim.get("civil_war_crisis")
	if cr_v is Dictionary and not cr_v.is_empty() and bool(cr_v.get("active", false)):
		var cr_lbl: String = str(cr_v.get("label", "国内危机"))
		var cr_prog: float = clampf(float(cr_v.get("progress", 0.0)), 0.0, 100.0)
		var cr_crit: bool = bool(cr_v.get("pending_choice", false)) or cr_prog >= 60.0
		list.append({"tab": "society", "action": "set_politics_view", "args": ["parties"], "icon": "politics", "crit": cr_crit, "msg": "内战危机：『%s』（酝酿 %d%%）" % [cr_lbl, int(cr_prog)]})
	if not sim.mass_migrations.is_empty():
		var w0: Dictionary = sim.mass_migrations[0]
		var dest_id: String = str(w0.get("target_region", ""))
		var dest_nm: String = str(sim.regions_meta.get(dest_id, {}).get("name", w0.get("target_name", dest_id)))
		var cul_nm: String = str(w0.get("culture_zh", ""))
		if cul_nm == "":
			cul_nm = Data.culture_name(str(w0.get("culture", "")))
		var src_nm: String = str(w0.get("origin_name", sim.country_name(str(w0.get("origin_cid", "")))))
		var rem_w: int = int(w0.get("remaining_weeks", w0.get("weeks_left", 0)))
		var mm_msg: String = "大规模移民目标：%s的%s正迁入【%s】(余%d周)" % [src_nm, cul_nm, dest_nm, rem_w]
		if sim.mass_migrations.size() > 1:
			mm_msg += " · 共 %d 股移民潮" % sim.mass_migrations.size()
		list.append({"tab": "population", "action": "open_migration_view", "args": [], "icon": "people", "crit": false, "positive": true, "badge": str(sim.mass_migrations.size()), "msg": mm_msg})
	if sim.treasury < 0.0:
		list.append({"tab": "market", "icon": "coin", "crit": true, "msg": "国库赤字警示"})
	if sim.research == "":
		list.append({"tab": "technology", "icon": "book", "crit": false, "msg": "未指定研发科技"})
	if sim.queue.is_empty():
		list.append({"tab": "construction", "icon": "factory", "crit": false, "msg": "国家建造队列空闲"})
	if sim.radicals / maxf(sim.population * 1000000.0, 1.0) > 0.06:
		list.append({"tab": "politics", "icon": "swords", "crit": true, "msg": "激进派思潮高涨"})
	if sim.legitimacy() < 25:
		list.append({"tab": "politics", "icon": "politics", "crit": true, "msg": "非法内阁：改革受阻"})
	if sim.tax_waste_ratio > 0.01:
		list.append({"tab": "market", "icon": "scroll", "crit": false, "msg": "官僚赤字：征税损耗 %d%%" % int(round(sim.tax_waste_ratio * 100.0))})
	if sim.infamy >= 50.0:
		list.append({"tab": "diplomacy", "icon": "flag", "crit": true, "msg": "恶名昭彰：列强警戒"})
	return list


func _draw_migration_banner(main, prim: UIPrimitives, theme: UITheme, view: Vector2) -> void:
	if str(main.get("modal")) != "" or not bool(main.get("campaign_started")):
		return
	var mb_time: float = float(main.get("migration_banner_time")) if main.get("migration_banner_time") != null else 0.0
	var mb: Dictionary = main.get("migration_banner") if main.get("migration_banner") is Dictionary else {}
	if mb_time <= 0.0 or mb.is_empty():
		return
	var fade: float = clampf(mb_time / 0.45, 0.0, 1.0) if mb_time < 0.45 else 1.0
	var w: float = minf(496.0, view.x - 160.0)
	var rect := Rect2((view.x - w) * 0.5, 58.0, w, 64.0)
	prim.host.draw_rect(Rect2(rect.position + Vector2(0.0, 3.0), rect.size), Color(0.01, 0.02, 0.02, 0.55 * fade))
	prim.host.draw_rect(rect, Color(0.09, 0.16, 0.13, 0.95 * fade))
	prim.host.draw_rect(rect, Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, 0.85 * fade), false, 1.4)
	prim.host.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 2.0, 4.0, rect.size.y - 4.0), Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, fade))
	var ic_c := Vector2(rect.position.x + 26.0, rect.get_center().y)
	prim.host.draw_circle(ic_c, 15.0, Color(0.11, 0.25, 0.18, fade))
	prim.host.draw_arc(ic_c, 15.0, 0.0, TAU, 20, Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, fade), 1.3, true)
	theme.icon(prim.host, "people", ic_c, 0.50, Color(0.62, 0.94, 0.72, fade))

	var dest_id: String = str(mb.get("target_region", ""))
	var dest_nm: String = str(mb.get("target_name", dest_id))
	var orig_nm: String = str(mb.get("origin_name", ""))
	var cul_nm: String = str(mb.get("culture_zh", "移民"))
	var wk_k: float = float(mb.get("weekly_k", 0.0))
	var wks: int = int(mb.get("weeks", 12))
	var title_txt := "大规模移民目标 · %s" % dest_nm
	var sub_txt := "源自%s的%s民众涌入 · +%.1f千/周 · 预计%d周" % [orig_nm, cul_nm, wk_k, wks]
	prim.text(theme.ellipsis(title_txt, rect.size.x - 190.0, 13, "display"), rect.position + Vector2(50.0, 24.0), 13, Color(UITheme.BRIGHT.r, UITheme.BRIGHT.g, UITheme.BRIGHT.b, fade), "display", true)
	prim.text(theme.ellipsis(sub_txt, rect.size.x - 190.0, 11, "body"), rect.position + Vector2(50.0, 45.0), 11, Color(0.64, 0.92, 0.72, fade))

	prim.button(Rect2(rect.end.x - 134.0, rect.position.y + 19.0, 48.0, 26.0), "定位", false, "focus_selected_region", [dest_id], "聚焦移民目的州", "", 11, "primary")
	prim.button(Rect2(rect.end.x - 82.0, rect.position.y + 19.0, 48.0, 26.0), "详情", false, "open_migration_view", [], "查看全国移民潮面板", "", 11, "secondary")
	prim.button(Rect2(rect.end.x - 30.0, rect.position.y + 19.0, 22.0, 26.0), "×", false, "dismiss_migration_banner", [], "关闭此移民快讯", "", 11, "secondary")


func _draw_top_right_clock(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var cap := clock_rect(view.x)
	var cx := cap.position.x
	var right_x := cap.end.x
	_draw_shaped_slab(prim, cap, 14.0, 0.0, 0.0, 0.0)

	var play_center := Vector2(right_x - 160.0, 34.0)
	var season_name: String = sim.season_name(sim.capital_region()) if sim.has_method("season_name") else "春耕"
	var cold: float = sim.cold_level()
	var date_str := "%s · 第%d周" % [sim.date_text(), sim.week]
	var max_dw := maxf(100.0, play_center.x - 28.0 - (cx + 16.0))
	prim.text(theme.ellipsis(date_str, max_dw, 15, "display"), Vector2(cx + 16.0, 23.0), 15, UITheme.BRIGHT, "display", true)
	var cur_preset: int = int(main.get("sim_speed")) if main.get("sim_speed") != null else 1
	var is_paused: bool = bool(main.get("paused")) if main.get("paused") != null else (main.speed == 0)
	var cur_mult: float = main.speed_multiplier() if main.has_method("speed_multiplier") else float(cur_preset)
	var speed_txt := ("暂停 · %.0f×" % cur_mult) if is_paused else ("流速 %.0f×" % cur_mult)
	var s_col := UITheme.AMBER if is_paused else UITheme.BRASS_BRIGHT
	prim.host.draw_circle(Vector2(cx + 20.0, 38.0), 3.6, Color("7eb3c4") if cold >= 0.25 else Color(0.86, 0.68, 0.32))
	var sub_txt := "%s · %s" % [season_name, speed_txt]
	prim.text(sub_txt, Vector2(cx + 28.0, 42.0), 11, s_col)
	# Weekly settlement 7-day pips (ticks every day, settles market/pop/treasury every 7th day)
	var diw: int = int(sim.day_in_week()) if sim.has_method("day_in_week") else 0
	var pip_x0 := cx + 16.0
	for pi in range(7):
		var pr := Rect2(pip_x0 + float(pi) * 14.0, 50.0, 11.0, 4.0)
		var lit := pi < diw
		prim.host.draw_rect(pr, UITheme.BRASS_BRIGHT if lit else Color(0.24, 0.27, 0.30, 0.65))
	var settle_lbl := "周结算 %d/7日" % [diw]
	prim.text(settle_lbl, Vector2(pip_x0 + 102.0, 56.0), 9, UITheme.MUTED)

	# Clockwork Play / Pause dial medallion with wood-grain texture & animated escapement ticks
	var active_play: bool = (not is_paused) and cur_preset > 0
	var play_rect := Rect2(play_center - Vector2(21.0, 21.0), Vector2(42.0, 42.0))
	var pidx := prim.register_button(play_rect, "toggle_pause", [], "tip:pause")
	var phov := prim.is_hovered(play_rect, pidx)
	prim.host.draw_circle(play_center + Vector2(0.0, 2.0), 22.0, Color(0.02, 0.025, 0.03, 0.62))
	var orb_tex: Texture2D = prim.theme.ui_textures.get("round_button_wood_hover" if (phov or active_play) else "round_button_wood", null) if prim.theme != null else null
	if orb_tex != null:
		var ocol := Color(1.16, 1.04, 0.84, 1.0) if active_play else Color.WHITE
		prim.host.draw_texture_rect(orb_tex, Rect2(play_center - Vector2(21.5, 21.5), Vector2(43.0, 43.0)), false, ocol)
	else:
		prim.host.draw_circle(play_center, 20.5, Color("3c331e") if active_play else Color("1d2b2e"))
	if active_play:
		var rot := prim.anim_time * (0.9 + float(cur_preset) * 0.65)
		for ti in range(8):
			var ang := rot + TAU * float(ti) / 8.0
			var p0 := play_center + Vector2(cos(ang), sin(ang)) * 14.5
			var p1 := play_center + Vector2(cos(ang), sin(ang)) * 18.0
			prim.host.draw_line(p0, p1, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.68), 1.4, true)
	prim.host.draw_arc(play_center, 20.5, 0.0, TAU, 28, UITheme.BRASS_BRIGHT if (active_play or phov) else UITheme.BRASS, 1.8, true)
	if active_play:
		prim.host.draw_rect(Rect2(play_center + Vector2(-5.5, -6.5), Vector2(4.0, 13.0)), UITheme.BRIGHT)
		prim.host.draw_rect(Rect2(play_center + Vector2(1.5, -6.5), Vector2(4.0, 13.0)), UITheme.BRIGHT)
	else:
		prim.host.draw_colored_polygon(PackedVector2Array([
			play_center + Vector2(-4.5, -7.5),
			play_center + Vector2(8.0, 0.0),
			play_center + Vector2(-4.5, 7.5),
		]), UITheme.BRASS_BRIGHT)

	# 维多利亚3同款五档黄铜变速槽（1×/2×/3×/4×/5×）+ 下方紧凑单步推进钮
	var mults: Array = main.SPEED_MULTIPLIERS
	var gauge_rect := Rect2(right_x - 134.0, 9.0, 126.0, 28.0)
	prim.speed_gauge(gauge_rect, mults, clampi(cur_preset, 1, mults.size()) - 1, is_paused)
	prim.button(Rect2(right_x - 134.0, 41.0, 61.0, 18.0), "+1日", false, "advance_day", [], "推进 1 日（每日进度变化，满 7 日进行周结算）· N", "", 9, "secondary")
	prim.button(Rect2(right_x - 69.0, 41.0, 61.0, 18.0), "+1周", false, "advance_week", [], "手动向后推进 1 周（Shift+N）并执行周结算", "", 9, "secondary")

	# Outliner & Queue + Observer AI toggle strip directly beneath clock capsule
	var pill := outliner_toggle_rect(view.x)
	var gap := 6.0
	var pbtn_w := (pill.size.x - gap * 2.0) / 3.0
	var is_obs: bool = bool(main.get("observer_mode"))
	var obs_lbl := "观察AI ✓" if is_obs else "观察模式"
	prim.button(Rect2(pill.position.x, pill.position.y, pbtn_w, 26.0), obs_lbl, is_obs, "toggle_observer_mode", [], "切换观察者模式（开启后由AI自动接管研发、建设、立法与事件；开局默认开启）", "", 11, "primary" if is_obs else "secondary")
	prim.button(Rect2(pill.position.x + pbtn_w + gap, pill.position.y, pbtn_w, 26.0), "施工(%d)" % sim.queue.size(), main.tab == "construction", "switch_tab", ["construction"], "打开建造队列", "", 11, "default" if main.tab == "construction" else "secondary")
	var out_lbl := "大纲 ▴" if main.right_panel_open else "大纲 ▾"
	prim.button(Rect2(pill.position.x + (pbtn_w + gap) * 2.0, pill.position.y, pbtn_w, 26.0), out_lbl, main.right_panel_open, "toggle_right_panel", [], "展开/收起右侧国家大纲", "", 11, "default" if main.right_panel_open else "secondary")


func _draw_bottom_lens_dock(main, prim: UIPrimitives, theme: UITheme, atlas, view: Vector2) -> void:
	# Victoria 3 Bottom-Center Arched Art Nouveau Lens Pedestal (flush to bottom edge, protruding circular lens medallions!)
	var drawer_open: bool = str(main.tab) != "overview" and str(main.modal) == ""
	var dock := lens_dock_rect(view.x, view.y, main.right_panel_open, drawer_open)
	var ped := Rect2(dock.position.x, dock.position.y + 16.0, dock.size.x, dock.size.y - 16.0)
	_draw_shaped_slab(prim, ped, 0.0, 0.0, 16.0, 16.0)
	# Ornate brass arch cornice crowning the lens bay
	var arch_x0 := ped.position.x + 18.0
	var arch_x1 := ped.end.x - 18.0
	prim.host.draw_line(Vector2(arch_x0, ped.position.y + 1.5), Vector2(arch_x1, ped.position.y + 1.5), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.65), 1.4)

	var dx := dock.position.x
	var dy := dock.position.y
	var compact := dock.size.x < 540.0
	var step := 30.0 if compact else 40.0
	var x := dx + (18.0 if compact else 24.0)
	var lsz := 9 if compact else 10
	for m in LENS_MODES:
		var m_r := 13.5 if compact else 16.5
		var is_act: bool = (str(atlas.layer) == str(m.id))
		var m_cy := dy + (20.0 if not is_act else 17.5)
		prim.circle_medallion(Vector2(x, m_cy), m_r, str(m.icon), is_act, "set_layer", [m.id], "地图模式: " + str(m.label))
		var short_lbl := str(m.short)
		var lw := theme.measure(short_lbl, lsz)
		theme.text(prim.host, short_lbl, Vector2(x - lw * 0.5, dy + 54.0), lsz, UITheme.BRASS_BRIGHT if is_act else UITheme.TEXT, "body", true)
		x += step

	var div_x := dx + (18.0 if compact else 24.0) + step * float(LENS_MODES.size() - 1) + (20.0 if compact else 24.0)
	if str(atlas.layer) in ["culture", "religion"]:
		_draw_lens_legend(prim, theme, main.sim, str(atlas.layer), dock)
	prim.host.draw_line(Vector2(div_x, dy + 22.0), Vector2(div_x, dy + 56.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.48), 1.1)

	# Camera zoom controls integrated cleanly on center-right wing of pedestal
	var zx := div_x + (6.0 if compact else 10.0)
	var bw := 24.0 if compact else 28.0
	var pct_w := 46.0 if compact else 54.0
	prim.button(Rect2(zx, dy + 25.0, bw, 26.0), "-", false, "change_zoom", [1.0 / 1.36], "缩小地图 (-)", "", 14)
	var pitch_deg: int = int(round(MapCamera.pitch_deg_for_zoom(atlas.zoom, atlas.tilt_offset_deg if "tilt_offset_deg" in atlas else 0.0)))
	prim.button(Rect2(zx + bw + 4.0, dy + 25.0, pct_w, 26.0), "%d%%" % int(round(atlas.zoom * 100.0)), false, "reset_camera", [], "重置全球视角 (R) · 视角俯仰 %d° · Shift+滚轮或 Q/E 调视角" % pitch_deg, "", 11, "secondary")
	prim.button(Rect2(zx + bw + pct_w + 8.0, dy + 25.0, bw, 26.0), "+", false, "change_zoom", [1.36], "放大地图 (+)", "", 14)

	# Bottom "统计数据" Victoria 3 Global Ledger Button on right wing of pedestal
	var stat_div_x := zx + bw * 2.0 + pct_w + (14.0 if compact else 16.0)
	prim.host.draw_line(Vector2(stat_div_x, dy + 22.0), Vector2(stat_div_x, dy + 56.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.48), 1.1)
	var stat_btn_x := stat_div_x + (6.0 if compact else 8.0)
	var stat_btn_w := maxf(88.0, dock.end.x - stat_btn_x - (10.0 if compact else 14.0))
	var stat_act: bool = (str(main.tab) == "statistics")
	prim.button(
		Rect2(stat_btn_x, dy + 22.0, stat_btn_w, 31.0),
		"统计数据",
		stat_act,
		"toggle_statistics",
		[],
		"全球国家统计数据账本 — 查看所有国家的威望、GDP、人均GDP、人口、生活水平、识字率与兵力，支持鼠标滚轮浏览与列排序",
		"scales",
		11 if compact else 12,
		"default" if stat_act else "primary"
	)


func _draw_lens_legend(prim: UIPrimitives, theme: UITheme, sim, layer_mode: String, dock: Rect2) -> void:
	var key := "cultures" if layer_mode == "culture" else "religions"
	var acc: Dictionary = {}
	for rid in sim.region_pops.keys():
		var rp: Dictionary = sim.region_pops[rid]
		var arr = rp.get(key, [])
		if arr is Dictionary:
			for k in arr.keys():
				acc[str(k)] = float(acc.get(str(k), 0.0)) + float(arr[k])
		elif arr is Array:
			for e in arr:
				if e is Array and e.size() >= 2:
					acc[str(e[0])] = float(acc.get(str(e[0]), 0.0)) + float(e[1])
	var items: Array = []
	for k in acc.keys():
		items.append({"k": str(k), "v": float(acc[k])})
	items.sort_custom(func(a, b): return float(a.v) > float(b.v))
	var salt: float = 0.0 if layer_mode == "culture" else 0.37
	var lx: float = dock.position.x + 8.0
	var ly: float = dock.position.y - 14.0
	var shown: int = mini(5, items.size())
	for i in range(shown):
		var tag: String = str(items[i].k)
		var disp: String = Data.culture_name(tag) if layer_mode == "culture" else Data.religion_name(tag)
		var tw: float = theme.measure(disp, 9)
		prim.host.draw_rect(Rect2(lx, ly - 8.0, 9.0, 9.0), Data.tag_color(tag, salt))
		theme.text(prim.host, disp, Vector2(lx + 12.0, ly), 9, UITheme.BRIGHT, "body", true)
		lx += tw + 26.0


func _draw_colony_aim_banner(main, prim: UIPrimitives, theme: UITheme, view: Vector2) -> void:
	if main.get("_awaiting_colony_target") != true:
		return
	var w: float = 468.0
	var rect := Rect2((view.x - w) * 0.5, view.y - 138.0, w, 30.0)
	prim.panel(rect, UITheme.INSET, UITheme.BRASS_BRIGHT)
	prim.center_text("殖民瞄准中 · 点击地图上的未建制领地派遣拓殖队 · 右键取消", rect, 11, UITheme.BRASS_BRIGHT)


func _draw_bottom_left_status(main, prim: UIPrimitives, theme: UITheme, sim, atlas, view: Vector2) -> void:
	# Contextual hovered region strip + ragged parchment dispatch toast
	var drawer_open: bool = str(main.tab) != "overview" and str(main.modal) == ""
	var box := status_rect(view.x, view.y, main.right_panel_open, drawer_open)
	var status_txt := ""
	if main.toast_time > 0.0 and main.toast != "":
		var fade := clampf(main.toast_time / 0.35, 0.0, 1.0) if main.toast_time < 0.35 else 1.0
		var slide_t := clampf((4.5 - main.toast_time) / 0.14, 0.0, 1.0)
		var ease := 1.0 - pow(1.0 - slide_t, 3.0)
		var toast_rect := Rect2(box.position.x, box.position.y - 38.0 + (1.0 - ease) * 8.0, box.size.x, 32.0)
		prim.host.draw_rect(Rect2(toast_rect.position + Vector2(0.0, 2.0), toast_rect.size), Color(0.015, 0.02, 0.02, 0.56 * fade))
		if not prim.draw_nine_patch(toast_rect, "entry_bg", 10.0, 8.0, Color(1.0, 0.96, 0.88, 0.97 * fade), true):
			prim.host.draw_rect(toast_rect, Color(0.18, 0.21, 0.21, 0.95 * fade))
		prim.host.draw_rect(Rect2(toast_rect.position.x + 2.0, toast_rect.position.y + 3.0, 3.0, toast_rect.size.y - 6.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, fade))
		prim.host.draw_circle(Vector2(toast_rect.position.x + 17.0, toast_rect.get_center().y), 4.2, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, fade))
		prim.text(theme.ellipsis(main.toast, toast_rect.size.x - 36.0, 12, "body"), Vector2(toast_rect.position.x + 28.0, toast_rect.position.y + 21.0), 12, Color(UITheme.BRIGHT.r, UITheme.BRIGHT.g, UITheme.BRIGHT.b, fade), "body", true)

	var rid: String = atlas.hover_id if atlas.hover_id != "" else atlas.selected_id
	if rid != "":
		var r: Dictionary = atlas.find_region(rid)
		if not r.is_empty():
			var owner_meta: Dictionary = sim.countries.get(r.owner, {})
			var oname: String = owner_meta.get("name", r.owner)
			var status_tag := " [松散部落]" if bool(owner_meta.get("decentralized", false)) else ("" if bool(owner_meta.get("recognized", true)) else " [未获承认]")
			var r_gdp := float(sim.region_gdp.get(rid, 0.0))
			var gdp_part := (" · 产值 %s" % UITheme.money(r_gdp)) if r_gdp > 0.0 else ""
			status_txt = "%s · %s%s · 人口 %.2fM%s · %s · 通达 %d%%" % [
				r.name, oname, status_tag, float(r.population), gdp_part, r.resource, int(round(float(sim.market_access.get(rid, 1.0)) * 100.0))
			]
	if status_txt == "":
		status_txt = "点击州域选中 · 滚轮缩放 · 方向键/拖拽平移地图 · 数字键 1-5 变速"

	prim.host.draw_rect(Rect2(box.position + Vector2(0.0, 2.0), box.size), Color(0.02, 0.025, 0.03, 0.52))
	if not prim.draw_nine_patch(box, "entry_bg_dark", 10.0, 8.0, Color(1.0, 0.99, 0.96, 0.96), true):
		prim.host.draw_rect(box, UITheme.PANEL_GLASS)
		prim.host.draw_rect(box, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.40), false, 1.0)
	if rid != "":
		prim.register_button(box, "focus_selected_region", [rid, false], "tip:region:" + rid)
	theme.icon(prim.host, "compass", Vector2(box.position.x + 17.0, box.get_center().y), 0.45, UITheme.BRASS_BRIGHT)
	prim.text(theme.ellipsis(status_txt, box.size.x - 46.0, 12, "body"), Vector2(box.position.x + 32.0, box.position.y + 22.5), 12, UITheme.TEXT)


func _draw_opening_briefing(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	if not bool(main.get("campaign_started")) or bool(main.get("opening_brief_dismissed")):
		return
	if main.modal != "" or main.tab != "overview" or sim.week > 0:
		return
	if not (bool(main.get("paused")) if main.get("paused") != null else main.speed == 0):
		return
	var right_margin := 346.0 if main.right_panel_open else 24.0
	var bw := clampf(view.x - 76.0 - right_margin, 290.0, 442.0)
	var bh := 172.0 if view.y >= 740.0 else 156.0
	var bx := 68.0
	var by := 86.0
	var rect := Rect2(bx, by, bw, bh)
	prim.register_button(rect, "noop", [], "")
	prim.glass_card(rect, UITheme.BRASS_BRIGHT, true)

	prim.text(theme.ellipsis("1836年 · %s 执政简报 (已暂停)" % sim.country_name(), bw - 74.0, 14, "display"), Vector2(bx + 14.0, by + 23.0), 14, UITheme.BRASS_BRIGHT, "display", true)
	prim.button(Rect2(bx + bw - 60.0, by + 7.0, 50.0, 20.0), "收起", false, "dismiss_opening_brief", [], "暂存简报；随时点击上方时钟开始", "", 10, "secondary")
	prim.divider(Vector2(bx + 12.0, by + 32.0), bw - 24.0, 0.40)

	var gb: Dictionary = sim.gdp_breakdown
	var bld_m := UITheme.money(float(gb.get("building", 0.0)))
	var sub_m := UITheme.money(float(gb.get("subsistence", 0.0)))
	prim.text(theme.ellipsis("GDP %s [建筑增加值 %s · 自给 %s] · 周收支 %s" % [UITheme.money(sim.gdp), bld_m, sub_m, UITheme.money(sim.balance, true)], bw - 24.0, 11, "body"), Vector2(bx + 14.0, by + 51.0), 11, UITheme.BRIGHT)
	prim.text(theme.ellipsis("人口 %.1fM (劳力 %.1fM · 资质 %d%%) · 生活 低%.1f / 中%.1f / 高%.1f" % [sim.population, sim.workforce_pop, int(round(sim.qualifications_avg * 100.0)), sim.sol_lower, sim.sol_middle, sim.sol_upper], bw - 24.0, 11, "body"), Vector2(bx + 14.0, by + 70.0), 11, UITheme.TEXT)
	var ig_str := "、".join(sim.government_igs.slice(0, 3)) if not sim.government_igs.is_empty() else "待组阁"
	prim.text(theme.ellipsis("执政集团: %s · 合法性 %d%% · 按 Shift 或悬停查看百科" % [ig_str, sim.legitimacy()], bw - 24.0, 10, "body"), Vector2(bx + 14.0, by + 89.0), 10, UITheme.MUTED)
	var rec_tech := "建议开局指定科研项目与首期产业建设后再解除暂停。"
	if sim.research != "":
		rec_tech = "调整倍速不会解除暂停；准备妥当后按 Space 或点下方开始推进。"
	prim.text(theme.ellipsis(rec_tech, bw - 24.0, 10, "body"), Vector2(bx + 14.0, by + 107.0), 10, UITheme.GREEN)

	var btn_y := rect.end.y - 34.0
	var half_w := (bw - 34.0) * 0.5
	prim.button(Rect2(bx + 14.0, btn_y, half_w, 25.0), "开始时间流动 (Space)", false, "toggle_pause", [], "tip:pause", "compass", 11, "primary")
	prim.button(Rect2(bx + 20.0 + half_w, btn_y, half_w, 25.0), "前往工业与建造 (2)", false, "switch_tab", ["construction"], "打开建造队列查看各地增加值产业", "factory", 11, "secondary")

extends Control
## Authentic Victoria 3 Right Outliner & Bottom-Right 2-Line Chronicle Ticker.
## Strictly calibrated to v3_ref_chrome_lens_outliner.jpg:
## - Width 276px anchored cleanly below Top-Right Construction Capsule, collapsible with 1 click
## - Top pinned cards: Active Enacting Law (3-stage Introduction/Consideration/Adoption + 3 Setbacks)
## - 6 Category Icon Tabs (Pinned | Markets | Politics | Diplomacy | Military | All)
## - Clean collapsible accordion rows — ZERO 12-decree button clutter!
## - Independent compact 2-line Chronicle Notification Ticker at Bottom-Right corner.

const Data = preload("res://scripts/game_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")

const CAT_TABS := [
	{"id": "all", "label": "全部"},
	{"id": "econ", "label": "经济"},
	{"id": "pol", "label": "政治"},
	{"id": "dip", "label": "外交"},
	{"id": "mil", "label": "军事"},
]

const ALL_SEC_IDS := ["pins", "queue", "shortages", "research", "igs", "diplomacy", "journal_watch", "military"]

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay

var toggle_bar: V3Ornaments.DamaskBurgundyHeader
var toggle_btn: Button
var collapse_all_btn: Button
var panel: PanelContainer
var pinned_box: VBoxContainer
var tab_row: HBoxContainer
var scroll: ScrollContainer
var list_box: VBoxContainer

var ticker_panel: PanelContainer
var ticker_box: VBoxContainer

var active_cat: String = "all"
var collapsed_sections: Dictionary = {}
var _last_sig: String = ""
var _last_is_open: bool = true
var _last_cat: String = "all"
var _next_outliner_refresh_ms: int = 0
var _was_open: bool = true


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	name = "RightOutliner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme
	_build_ui()


func _build_ui() -> void:
	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	toggle_bar = V3Ornaments.DamaskBurgundyHeader.new(damask, null, true)
	toggle_bar.name = "OutlinerHeaderBar"
	toggle_bar.add_theme_constant_override("margin_left", 6)
	toggle_bar.add_theme_constant_override("margin_right", 6)
	toggle_bar.add_theme_constant_override("margin_top", 2)
	toggle_bar.add_theme_constant_override("margin_bottom", 2)
	add_child(toggle_bar)
	if ui_root != null:
		ui_root.register_blocker(toggle_bar)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 4)
	toggle_bar.add_child(hdr_hb)

	toggle_btn = Button.new()
	toggle_btn.name = "OutlinerToggleBtn"
	toggle_btn.text = "帝国大纲 ▾"
	toggle_btn.theme_type_variation = "GhostButton"
	toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle_btn.custom_minimum_size = Vector2(218.0, 22.0)
	toggle_btn.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	toggle_btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	toggle_btn.add_theme_constant_override("shadow_offset_y", 1)
	if vtheme != null:
		toggle_btn.add_theme_font_override("font", vtheme.font("display"))
	toggle_btn.add_theme_font_size_override("font_size", 12)
	if ui_root != null:
		ui_root.register_action_button(toggle_btn, "toggle_right_panel", [], "")
	TooltipBinder.bind_custom(toggle_btn, overlay, "帝国大纲 [快捷键 O]", "点击折叠或展开右侧帝国总览大纲。", "实时进度与一键跳转")
	hdr_hb.add_child(toggle_btn)
	if ui_root != null:
		ui_root.register_blocker(toggle_btn)

	collapse_all_btn = Button.new()
	collapse_all_btn.name = "OutlinerCollapseAllBtn"
	collapse_all_btn.text = "⊟"
	collapse_all_btn.theme_type_variation = "CompactPillButton"
	collapse_all_btn.custom_minimum_size = Vector2(24.0, 20.0)
	collapse_all_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	collapse_all_btn.add_theme_font_size_override("font_size", 11)
	collapse_all_btn.pressed.connect(_toggle_collapse_all_sections)
	TooltipBinder.bind_custom(collapse_all_btn, overlay, "全部折叠 / 展开", "一键折叠或展开大纲内所有分组。")
	hdr_hb.add_child(collapse_all_btn)

	panel = PanelContainer.new()
	panel.name = "OutlinerPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if vtheme != null:
		panel.add_theme_stylebox_override("panel", vtheme.drawer_shell_style())
	else:
		panel.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.075, 0.114, 0.125, 0.94), Vic3Theme.BRASS_FRAME, 1, 5, 6, 6))
	add_child(panel)
	if ui_root != null:
		ui_root.register_blocker(panel)

	var inner_pad := MarginContainer.new()
	inner_pad.add_theme_constant_override("margin_left", 10)
	inner_pad.add_theme_constant_override("margin_right", 10)
	inner_pad.add_theme_constant_override("margin_top", 8)
	inner_pad.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(inner_pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	inner_pad.add_child(vbox)

	# Pinned top section (Enacting Law 3-stage card / Active Crisis)
	pinned_box = VBoxContainer.new()
	pinned_box.add_theme_constant_override("separation", 4)
	vbox.add_child(pinned_box)

	# Category Filter Tabs (crisp beveled flat pills — never squashes 9-slice buttons at 24px!)
	tab_row = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 3)
	vbox.add_child(tab_row)
	for ct_v in CAT_TABS:
		var ct: Dictionary = ct_v
		var cid: String = str(ct.get("id", ""))
		var tb := Button.new()
		tb.name = "OutTab_" + cid
		tb.text = str(ct.get("label", cid))
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 24.0)
		tb.theme_type_variation = "CompactPillButton"
		tb.add_theme_font_size_override("font_size", 10)
		var cap_c: String = cid
		tb.pressed.connect(func():
			active_cat = cap_c
			_last_sig = ""
			refresh(true)
		)
		tab_row.add_child(tb)

	# Scrollable Accordion Body
	scroll = UIComponents.make_smooth_scroll()
	vbox.add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(list_box)

	# Independent Bottom-Right 2-Line Deckled Parchment Chronicle Ticker
	ticker_panel = PanelContainer.new()
	ticker_panel.name = "ChronicleTicker"
	ticker_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if vtheme != null:
		ticker_panel.add_theme_stylebox_override("panel", vtheme.parchment_style(16.0, 7.0))
	else:
		ticker_panel.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Vic3Theme.PARCHMENT_BG, Vic3Theme.BRASS_FRAME, 1, 4, 14, 7))
	add_child(ticker_panel)
	if ui_root != null:
		ui_root.register_blocker(ticker_panel)

	var ticker_wrap := VBoxContainer.new()
	ticker_wrap.add_theme_constant_override("separation", 2)
	ticker_panel.add_child(ticker_wrap)

	var ticker_hdr := HBoxContainer.new()
	ticker_hdr.add_theme_constant_override("separation", 4)
	ticker_wrap.add_child(ticker_hdr)

	var th_left := Label.new()
	th_left.text = "✦ 帝国电报简讯"
	th_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th_left.add_theme_font_size_override("font_size", 9)
	th_left.add_theme_color_override("font_color", Color("#5a442a"))
	ticker_hdr.add_child(th_left)

	var th_right := Label.new()
	th_right.text = "编年史 ▸"
	th_right.add_theme_font_size_override("font_size", 9)
	th_right.add_theme_color_override("font_color", Color("#7c241b"))
	ticker_hdr.add_child(th_right)

	var th_rule := ColorRect.new()
	th_rule.color = Color(0.45, 0.35, 0.22, 0.35)
	th_rule.custom_minimum_size = Vector2(0.0, 1.0)
	th_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticker_wrap.add_child(th_rule)

	ticker_box = VBoxContainer.new()
	ticker_box.add_theme_constant_override("separation", 1)
	ticker_wrap.add_child(ticker_box)


func refresh(force: bool = false) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var hide_for_tier_l: bool = (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open() and ui_root.drawer_host.current_tier in [2, 3])
	visible = bool(main_ref.campaign_started) and str(main_ref.modal) != "country_select" and not hide_for_tier_l
	if not visible:
		return

	var is_open: bool = bool(main_ref.right_panel_open)
	toggle_btn.text = "帝国大纲 ▾" if is_open else "帝国大纲 ▸"
	if collapse_all_btn != null:
		collapse_all_btn.visible = is_open
		collapse_all_btn.text = "⊞" if _all_sections_collapsed() else "⊟"
	panel.visible = is_open
	if is_open and not _was_open:
		panel.modulate.a = 0.0
		var tw := panel.create_tween()
		tw.tween_property(panel, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_was_open = is_open
	_layout()

	var sim = main_ref.sim
	var now_ms: int = Time.get_ticks_msec()
	var high_spd_running: bool = (not force) and (not main_ref.paused) and int(main_ref.sim_speed) >= 4
	if high_spd_running and _last_sig != "" and is_open == _last_is_open and active_cat == _last_cat:
		if posmod(int(sim.day), 7) == 0 or now_ms < _next_outliner_refresh_ms:
			return
	var pin_n: int = (ui_root.pinned_states.size() + ui_root.pinned_goods.size() + ui_root.pinned_countries.size()) if ui_root != null else 0
	var play_phase: String = str(sim.conflict.state.get("phase", "")) if sim.conflict != null else ""
	var crisis_on: bool = (sim.get("civil_war_crisis") is Dictionary and not (sim.civil_war_crisis as Dictionary).is_empty())
	var q_parts: Array[String] = []
	for dqi in range(mini(5, sim.queue.size())):
		var dq: Dictionary = sim.queue[dqi]
		q_parts.append("%s:%s:%s" % [str(dq.get("region", "")), str(dq.get("building", "")), str(bool(dq.get("private", dq.get("is_private", false))))])
	var q_p0: int = 0
	if not sim.queue.is_empty() and sim.queue[0] is Dictionary:
		var dq0: Dictionary = sim.queue[0]
		q_p0 = int(floor(clampf(float(dq0.get("cp_done", 0.0)) / maxf(1.0, float(dq0.get("cp_cost", 1.0))), 0.0, 1.0) * 5.0))
	var q_sig: String = "%s|%d" % [",".join(q_parts), q_p0]
	var log_n: int = sim.log.size() if (sim.get("log") is Array) else 0
	var res_bucket: int = int(floor(float(sim.research_progress) / 150.0))
	var sig: String = "%s|%d|%s|%.0f|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s|%d|%s|%d" % [
		active_cat, int(sim.world_state_rev), str(sim.reform),
		float(sim.reform_progress), sim.queue.size(), sim.armies.size(),
		sim.fleets.size(), sim.ongoing_diplomacy.size(), sim.colonies.size(), sim.journal.size(),
		res_bucket, pin_n, play_phase, str(crisis_on), sim.shortage_warnings.size(), q_sig, log_n
	]
	if not force and sig == _last_sig:
		return
	_last_sig = sig
	_last_is_open = is_open
	_last_cat = active_cat
	_next_outliner_refresh_ms = now_ms + 950

	_sync_cat_tabs()
	_rebuild_pinned(sim)
	if is_open:
		_rebuild_accordions(sim)
	_rebuild_ticker(sim)


func _sync_cat_tabs() -> void:
	for ch in tab_row.get_children():
		if ch is Button:
			var b := ch as Button
			var cid: String = b.name.replace("OutTab_", "")
			var is_act: bool = (cid == active_cat)
			b.theme_type_variation = "CompactPillActive" if is_act else "CompactPillButton"
			b.remove_theme_stylebox_override("normal")
			b.add_theme_color_override("font_color", Color("#fff4d4") if is_act else Vic3Theme.TEXT_MUTED)


func _rebuild_pinned(sim) -> void:
	for ch in pinned_box.get_children():
		ch.queue_free()

	# Authentic V3 Active Enacting Law Card (with gold icon, 3-stage highlights & 3 setback sockets!)
	var lid: String = str(sim.reform)
	if lid != "" and Data.LAWS.has(lid):
		var card := PanelContainer.new()
		if vtheme != null:
			card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		else:
			card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.11, 0.165, 0.178, 0.95), Vic3Theme.BRASS_FRAME, 1, 4, 8, 6))
		TooltipBinder.bind_metric(card, overlay, "reform_active")
		pinned_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var hdr_r := HBoxContainer.new()
		hdr_r.add_theme_constant_override("separation", 6)
		hdr_r.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_child(hdr_r)
		if vtheme != null and vtheme.icon_texture("law") != null:
			hdr_r.add_child(Vic3Theme.make_tinted_icon(vtheme, "law", 16.0))

		var top_btn := Button.new()
		top_btn.text = "审议：%s" % str(Data.LAWS[lid].get("name", lid))
		top_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		top_btn.theme_type_variation = "GhostButton"
		if vtheme != null:
			top_btn.add_theme_font_override("font", vtheme.font("display"))
		top_btn.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		top_btn.add_theme_font_size_override("font_size", 12)
		top_btn.pressed.connect(func():
			main_ref.politics_view = "laws"
			main_ref.switch_tab("politics")
		)
		hdr_r.add_child(top_btn)

		var ch_d: Dictionary = sim.law_enactment_chances(lid) if sim.has_method("law_enactment_chances") else {}
		var succ_p: int = int(round(float(ch_d.get("success", 25.0))))
		var stall_p: int = int(round(float(ch_d.get("stall", 15.0))))
		var setbacks: int = int(sim.reform_stalls)

		var info_r := HBoxContainer.new()
		info_r.add_theme_constant_override("separation", 6)
		cv.add_child(info_r)
		var odds_lbl := Label.new()
		odds_lbl.text = "通过 %d%%  ·  受阻 %d%%" % [succ_p, stall_p]
		odds_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		odds_lbl.add_theme_font_size_override("font_size", 10)
		odds_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if succ_p >= stall_p else Vic3Theme.RED)
		info_r.add_child(odds_lbl)

		var dots_h := HBoxContainer.new()
		dots_h.add_theme_constant_override("separation", 3)
		info_r.add_child(dots_h)
		for di in range(3):
			var dot := PanelContainer.new()
			dot.custom_minimum_size = Vector2(9.0, 9.0)
			var is_hit: bool = (di < setbacks)
			dot.add_theme_stylebox_override("panel", Vic3Theme.round_button_style(Color("#b8322a") if is_hit else Color("#121a1c"), Vic3Theme.RED if is_hit else Vic3Theme.BRASS_FRAME, 1))
			dots_h.add_child(dot)

		var st_row := HBoxContainer.new()
		st_row.add_theme_constant_override("separation", 3)
		cv.add_child(st_row)
		var stages := ["一读", "审议", "表决"]
		var cur_st: int = clampi(int(sim.reform_stage), 0, 2)
		for si in range(3):
			var st_pill := PanelContainer.new()
			st_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var is_cur_s: bool = (si == cur_st)
			var is_done_s: bool = (si < cur_st)
			st_pill.add_theme_stylebox_override("panel", Vic3Theme.flat_box(
				Color(0.24, 0.19, 0.10, 0.90) if is_cur_s else Color(0.08, 0.12, 0.13, 0.65),
				Vic3Theme.BRASS_BRIGHT if is_cur_s else (Vic3Theme.GREEN if is_done_s else Vic3Theme.HAIRLINE_SOFT),
				1, 3, 2, 1
			))
			st_row.add_child(st_pill)
			var sl := Label.new()
			sl.text = ("✓" if is_done_s else "") + stages[si]
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.add_theme_font_size_override("font_size", 10)
			sl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_cur_s else (Vic3Theme.GREEN if is_done_s else Vic3Theme.TEXT_DIM))
			st_pill.add_child(sl)

		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = 100.0
		pbar.value = clampf(float(sim.reform_progress), 0.0, 100.0)
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0.0, 5.0)
		cv.add_child(pbar)

	# Pinned Active Diplomatic Play / War Banner
	if sim.conflict != null and not sim.conflict.state.is_empty():
		var cst: Dictionary = sim.conflict.state
		var phase_s: String = str(cst.get("phase", ""))
		var tgt_s: String = str(cst.get("target", ""))
		var wcard := PanelContainer.new()
		wcard.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.22, 0.09, 0.10, 0.94), Vic3Theme.RED, 1, 4, 8, 5))
		pinned_box.add_child(wcard)
		var wb := Button.new()
		wb.theme_type_variation = "GhostButton"
		wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		wb.text = "⚔ %s：%s · 支持 %.0f%% / 敌 %.0f%%" % [
			"战火交锋" if phase_s == "war" else "外交博弈",
			sim.country_name(tgt_s),
			float(cst.get("own_support", 100.0)),
			float(cst.get("enemy_support", 100.0))
		]
		wb.add_theme_color_override("font_color", Color("#ffd8cc"))
		wb.add_theme_font_size_override("font_size", 11)
		wb.pressed.connect(func(): main_ref.switch_tab("military"))
		wcard.add_child(wb)

	# Pinned Civil War / Secession Crisis Warning
	if sim.get("civil_war_crisis") is Dictionary and not (sim.civil_war_crisis as Dictionary).is_empty():
		var ccard := PanelContainer.new()
		ccard.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.28, 0.11, 0.09, 0.96), Vic3Theme.RED, 1, 4, 8, 5))
		pinned_box.add_child(ccard)
		var cb := Button.new()
		cb.theme_type_variation = "GhostButton"
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cb.text = "⚠ 国内革命/分离危机！点击立即裁断"
		cb.add_theme_color_override("font_color", Color("#ffb8aa"))
		cb.add_theme_font_size_override("font_size", 11)
		cb.pressed.connect(func(): main_ref.open_modal("civil_war_crisis"))
		ccard.add_child(cb)


func _rebuild_accordions(sim) -> void:
	for ch in list_box.get_children():
		ch.queue_free()

	# 0. Player Star-Pinned Watchlist (if any)
	if ui_root != null and active_cat == "all":
		var pins_cnt: int = ui_root.pinned_states.size() + ui_root.pinned_goods.size() + ui_root.pinned_countries.size()
		if pins_cnt > 0:
			var sec_p: Dictionary = _make_sec("pins", "★ 星标关注", str(pins_cnt))
			var pb: VBoxContainer = sec_p.body
			for rid_p in ui_root.pinned_states:
				var rnm_p: String = str(sim.regions_meta.get(rid_p, {}).get("name", rid_p))
				var cap_rid: String = rid_p
				_add_outliner_row(pb, "州 · " + rnm_p, "GDP " + Vic3Theme.money(float(sim.region_gdp.get(rid_p, 0.0))), Vic3Theme.BRASS_BRIGHT, func():
					if main_ref.atlas != null:
						main_ref.atlas.smooth_focus_region(cap_rid)
					ui_root.open_state_panel(cap_rid, true)
				, "tip:region:" + cap_rid)
			for gid_p in ui_root.pinned_goods:
				var g_d: Dictionary = sim.goods.get(gid_p, {})
				var cap_gid: String = gid_p
				_add_outliner_row(pb, "货 · " + str(Data.GOODS.get(gid_p, {}).get("name", gid_p)), "£%.1f (%+.0f%%)" % [float(g_d.get("price", 20.0)), float(g_d.get("change", 0.0))], Vic3Theme.ENTITY_CYAN, func():
					ui_root.market_panel.active_tab = "goods"
					ui_root.market_panel.open(true, cap_gid)
				, "tip:good:" + cap_gid)
			for cid_p in ui_root.pinned_countries:
				var cap_cid: String = cid_p
				_add_outliner_row(pb, "国 · " + sim.country_name(cid_p), "%+d" % int(sim.relations.get(cid_p, 0)), Vic3Theme.GREEN if int(sim.relations.get(cid_p, 0)) >= 0 else Vic3Theme.RED, func():
					if main_ref.atlas != null and main_ref.atlas.has_method("focus_country"):
						main_ref.atlas.focus_country(cap_cid)
					ui_root.open_country_panel(cap_cid, true)
				, "tip:country:" + cap_cid)

	# 1. Construction Queue (All / Econ)
	if active_cat in ["all", "econ"]:
		var sec_q: Dictionary = _make_sec("queue", "施工队列", str(sim.queue.size()))
		var qb: VBoxContainer = sec_q.body
		if sim.queue.is_empty():
			_add_outliner_row(qb, "+ 前往建造面板排建", "空闲", Vic3Theme.TEXT_MUTED, func(): main_ref.switch_tab("construction"), "tip:construction")
		else:
			var first_gov_idx: int = -1
			var last_gov_idx: int = -1
			for gi in range(sim.queue.size()):
				var gq: Dictionary = sim.queue[gi]
				if not bool(gq.get("private", gq.get("is_private", false))):
					if first_gov_idx == -1:
						first_gov_idx = gi
					last_gov_idx = gi
			var fb = ui_root.feedback if ui_root != null else null
			for qi in range(mini(5, sim.queue.size())):
				var q: Dictionary = sim.queue[qi]
				var qbid: String = str(q.get("building", ""))
				var bname: String = str(Data.BUILDINGS.get(qbid, {}).get("name", qbid))
				var rname: String = str(q.get("region_name", q.get("region", "")))
				var is_priv: bool = bool(q.get("private", q.get("is_private", false)))
				var is_refit: bool = str(q.get("kind", "build")) == "refit"
				var tag_o: String = "改" if is_refit else ("私" if is_priv else "官")
				var tpm_nm: String = str(Data.sector_pm_info(qbid, str(q.get("target_pm", ""))).get("name", q.get("target_pm", ""))) if is_refit else ""
				var row_title: String = ("[改装] %s→%s (%s)" % [bname, tpm_nm, rname]) if is_refit else ("[%s] %s (%s)" % [tag_o, bname, rname])
				var ratio_q: float = clampf(float(q.get("cp_done", 0.0)) / maxf(1.0, float(q.get("cp_cost", 1.0))), 0.0, 1.0)
				var pct: int = int(round(ratio_q * 100.0))
				var cap_q_rid: String = str(q.get("region", ""))
				var bar_c: Color = Vic3Theme.AMBER if is_refit else (Vic3Theme.GREEN if is_priv else Vic3Theme.BRASS_BRIGHT)
				var row_btn := UIComponents.make_inline_progress_row(vtheme, row_title, "%d%%" % pct, ratio_q, bar_c, Vic3Theme.AMBER if is_refit else Vic3Theme.BRASS_BRIGHT, func():
					if ui_root != null:
						ui_root.play_sfx("click")
					if cap_q_rid != "" and main_ref.atlas != null:
						main_ref.atlas.smooth_focus_region(cap_q_rid)
					main_ref.switch_tab("construction")
				, overlay, "tip:construction", 24.0)
				if not is_priv:
					var cap_qi: int = qi
					var row_h := HBoxContainer.new()
					row_h.add_theme_constant_override("separation", 3)
					qb.add_child(row_h)
					row_h.add_child(row_btn)
					var up_b := UIComponents.make_queue_arrow_button(
						-1, cap_qi <= first_gov_idx,
						func(to_ext: bool): main_ref.move_build(cap_qi, -1, to_ext),
						fb, overlay, Vector2(20.0, 20.0), "OutlinerQueueUpBtn_%d" % cap_qi
					)
					row_h.add_child(up_b)
					var dn_b := UIComponents.make_queue_arrow_button(
						1, cap_qi >= last_gov_idx,
						func(to_ext: bool): main_ref.move_build(cap_qi, 1, to_ext),
						fb, overlay, Vector2(20.0, 20.0), "OutlinerQueueDownBtn_%d" % cap_qi
					)
					row_h.add_child(dn_b)
				else:
					qb.add_child(row_btn)
			if sim.queue.size() > 5:
				_add_outliner_row(qb, "查看其余 %d 项队列 →" % (sim.queue.size() - 5), "全部", Vic3Theme.TEXT_MUTED, func(): main_ref.switch_tab("construction"), "tip:construction")

	# 1b. Urgent Market Shortages (All / Econ)
	if active_cat in ["all", "econ"] and not sim.shortage_warnings.is_empty():
		var sec_sh: Dictionary = _make_sec("shortages", "市场紧缺警报", str(sim.shortage_warnings.size()))
		var shb: VBoxContainer = sec_sh.body
		for si in range(mini(4, sim.shortage_warnings.size())):
			var sw: Dictionary = sim.shortage_warnings[si]
			var sgid: String = str(sw.get("good", sw.get("id", "")))
			var sname: String = str(sw.get("name", Data.GOODS.get(sgid, {}).get("name", sgid)))
			var sev_f: float = clampf(float(sw.get("severity", 0.0)), 0.0, 1.0)
			var sev_p: int = int(round(sev_f * 100.0))
			var cap_sg: String = sgid
			var scol: Color = Vic3Theme.RED if sev_p >= 25 else Vic3Theme.AMBER
			_add_progress_outliner_row(shb, "⚠ " + sname, "-%d%%" % sev_p, sev_f, scol, scol, func():
				ui_root.market_panel.active_tab = "goods"
				ui_root.market_panel.open(true, cap_sg)
			, "tip:good:" + cap_sg)

	# 2. Research Progress & Passive Tech Spread (All / Pol)
	if active_cat in ["all", "pol"]:
		var cur_t: String = str(sim.research)
		var tname: String = str(Data.TECHS.get(cur_t, {}).get("name", "未选定")) if cur_t != "" else "未选定"
		var sec_r: Dictionary = _make_sec("research", "科研与技术传播", tname)
		var rb: VBoxContainer = sec_r.body
		if cur_t == "":
			_add_outliner_row(rb, "点击选择科研课题 →", "空闲", Vic3Theme.AMBER, func(): main_ref.switch_tab("technology"), "tip:innovation")
		else:
			var eff_c: float = float(sim.tech_effective_cost(cur_t)) if sim.has_method("tech_effective_cost") else 1800.0
			var ratio_r: float = clampf(float(sim.research_progress) / maxf(eff_c, 1.0), 0.0, 1.0)
			var pct_r: int = int(round(ratio_r * 100.0))
			_add_progress_outliner_row(rb, "主研：" + tname, "%d%%" % pct_r, ratio_r, Vic3Theme.BLUE, Vic3Theme.BLUE, func(): main_ref.switch_tab("technology"), "tip:tech:" + cur_t)
		if sim.has_method("active_tech_spread_targets"):
			var sp_t: Dictionary = sim.active_tech_spread_targets()
			for br_k in sp_t:
				var sp_id: String = str(sp_t[br_k])
				if sp_id == "":
					continue
				var sp_c: float = float(sim.tech_effective_cost(sp_id)) if sim.has_method("tech_effective_cost") else 1800.0
				var sp_ratio: float = clampf(float(sim.tech_spread_progress.get(sp_id, 0.0)) / maxf(sp_c, 1.0), 0.0, 1.0)
				var sp_p: int = int(round(sp_ratio * 100.0))
				_add_progress_outliner_row(rb, "传播(%s)：%s" % [str(br_k), str(Data.TECHS.get(sp_id, {}).get("name", sp_id))], "%d%%" % sp_p, sp_ratio, Vic3Theme.GREEN, Vic3Theme.GREEN, func(): main_ref.switch_tab("technology"), "tip:tech:" + sp_id)
				break

	# 3. Interest Groups (All / Pol)
	if active_cat in ["all", "pol"]:
		var sec_ig: Dictionary = _make_sec("igs", "利益集团", str(sim.government_igs.size()) + " 在朝")
		var ib: VBoxContainer = sec_ig.body
		for g_v in Data.GROUPS:
			var gname: String = str((g_v as Dictionary).get("name", ""))
			var in_gov: bool = gname in sim.government_igs
			if active_cat == "all" and not in_gov:
				continue
			var appr: int = int(sim.effective_ig_approval(gname)) if sim.has_method("effective_ig_approval") else 0
			var cl: int = int(sim.effective_group_clout(gname)) if sim.has_method("effective_group_clout") else 0
			var cap_g: String = gname
			_add_outliner_row(ib, ("★ " if in_gov else "") + "%s (%d%%)" % [gname, cl], "%+d" % appr, Vic3Theme.GREEN if appr >= 5 else (Vic3Theme.RED if appr <= -5 else Vic3Theme.TEXT_BODY), func():
				main_ref.politics_view = "coalition"
				main_ref.switch_tab("politics")
			, "tip:ig:" + cap_g)

	# 4. Ongoing Diplomacy & Colonies (All / Dip)
	if active_cat in ["all", "dip"]:
		var dip_cnt: int = sim.ongoing_diplomacy.size() + sim.colonies.size()
		var sec_d: Dictionary = _make_sec("diplomacy", "外交与殖民", str(dip_cnt))
		var db: VBoxContainer = sec_d.body
		if dip_cnt == 0:
			_add_outliner_row(db, "开启外交磋商或拓殖 →", "空闲", Vic3Theme.TEXT_MUTED, func(): main_ref.switch_tab("diplomacy"), "tip:influence")
		else:
			for cid_v in sim.ongoing_diplomacy.keys():
				var cid: String = str(cid_v)
				var rel: int = int(sim.relations.get(cid, 0))
				var cap_c: String = cid
				var mkind: String = str(sim.ongoing_diplomacy[cid].get("kind", "improve"))
				_add_outliner_row(db, ("交好：" if mkind == "improve" else "交恶：") + sim.country_name(cid), "%+d" % rel, Vic3Theme.GREEN if mkind == "improve" else Vic3Theme.RED, func():
					if main_ref.atlas != null and main_ref.atlas.has_method("focus_country"):
						main_ref.atlas.focus_country(cap_c)
					main_ref.open_country_modal(cap_c)
				, "tip:country:" + cap_c)
			for sum_o in DiplomacyEngine.active_state_colony_summaries(sim):
				var cap_r: String = str(sum_o.get("primary_rid", ""))
				if cap_r == "":
					continue
				var rnm: String = str(sum_o.get("state_name", sim.regions_meta.get(cap_r, {}).get("name", cap_r)))
				var prog: float = float(sum_o.get("progress", 0.0))
				_add_progress_outliner_row(db, "拓殖：%s" % rnm, "%.0f%%" % prog, clampf(prog / 100.0, 0.0, 1.0), Vic3Theme.AMBER, Vic3Theme.BRASS_BRIGHT, func():
					if main_ref.atlas != null:
						main_ref.atlas.smooth_focus_region(cap_r)
					ui_root.open_state_panel(cap_r, true)
				, "tip:colony:" + cap_r)

	# 4b. Active Journal Goals (All / Pol / Dip)
	if active_cat in ["all", "pol", "dip"] and sim.has_method("journal_entry_status"):
		var je_rows: Array = []
		for je_v in Data.JOURNAL_ENTRIES:
			var je: Dictionary = je_v
			var cs: Array = Array(je.get("countries", ["ALL"]))
			if not ("ALL" in cs) and not (sim.player in cs):
				continue
			var jid: String = str(je.get("id", ""))
			var st_j: Dictionary = sim.journal_entry_status(jid)
			if bool(st_j.get("done", jid in sim.completed_journals)):
				continue
			je_rows.append({"je": je, "st": st_j})
		if not je_rows.is_empty():
			var sec_j: Dictionary = _make_sec("journal_watch", "国家日志", str(je_rows.size()))
			var jb: VBoxContainer = sec_j.body
			for ji in range(mini(3, je_rows.size())):
				var jitem: Dictionary = je_rows[ji]
				var j_ratio: float = clampf(float(jitem.st.get("ratio", 0.0)), 0.0, 1.0)
				var pct_j: int = int(round(j_ratio * 100.0))
				_add_progress_outliner_row(jb, "✦ " + str(jitem.je.get("name", jitem.je.get("title", str(jitem.je.get("id", ""))))), "%d%%" % pct_j, j_ratio, Vic3Theme.BRASS_FRAME, Vic3Theme.BRASS_BRIGHT, func(): main_ref.switch_tab("journal"), "tip:journal")

	# 5. Armies & Fleets (All / Mil)
	if active_cat in ["all", "mil"]:
		var sec_m: Dictionary = _make_sec("military", "陆海武装", "%d军 / %d舰" % [sim.armies.size(), sim.fleets.size()])
		var mb: VBoxContainer = sec_m.body
		for a_v in sim.armies:
			var a: Dictionary = a_v
			var aname: String = str(a.get("name", "军团"))
			var au: Dictionary = a.get("units", {}) if a.get("units") is Dictionary else {}
			var bats: int = int(au.get("infantry", 0)) + int(au.get("artillery", 0)) + int(au.get("cavalry", 0))
			var st_rid: String = str(a.get("state", ""))
			_add_outliner_row(mb, "⚔ " + aname, "%d旅" % bats, Vic3Theme.TEXT_TITLE, func():
				if st_rid != "" and main_ref.atlas != null:
					main_ref.atlas.smooth_focus_region(st_rid)
				main_ref.military_view = "armies"
				main_ref.switch_tab("military")
			, "tip:military")
		for f_v in sim.fleets:
			var f: Dictionary = f_v
			var fname: String = str(f.get("name", "舰队"))
			var fu: Dictionary = f.get("units", {}) if f.get("units") is Dictionary else {}
			var ships: int = int(fu.get("frigates", 0)) + int(fu.get("ironclads", 0))
			var f_rid: String = str(f.get("state", sim.capital_region()))
			_add_outliner_row(mb, "⚓ " + fname, "%d舰" % ships, Vic3Theme.BLUE, func():
				if f_rid != "" and main_ref.atlas != null:
					main_ref.atlas.smooth_focus_region(f_rid)
				main_ref.military_view = "fleets"
				main_ref.switch_tab("military")
			, "tip:military")


func _all_sections_collapsed() -> bool:
	for sid in ALL_SEC_IDS:
		if not bool(collapsed_sections.get(sid, false)):
			return false
	return true


func _toggle_collapse_all_sections() -> void:
	var target: bool = not _all_sections_collapsed()
	for sid in ALL_SEC_IDS:
		collapsed_sections[sid] = target
	if ui_root != null:
		ui_root.play_sfx("click")
	_last_sig = ""
	refresh(true)


func _make_sec(sec_id: String, title: String, count_txt: String) -> Dictionary:
	var exp_default: bool = not bool(collapsed_sections.get(sec_id, false))
	var sec: Dictionary = UIComponents.make_collapsible_section(vtheme, title, count_txt, exp_default, func(is_exp: bool):
		collapsed_sections[sec_id] = not is_exp
		if collapse_all_btn != null:
			collapse_all_btn.text = "⊞" if _all_sections_collapsed() else "⊟"
	, true)
	list_box.add_child(sec.root)
	return sec


func _add_progress_outliner_row(parent: VBoxContainer, left_txt: String, right_txt: String, ratio: float, fill_col: Color, right_col: Color, on_click: Callable, tip_key: String) -> void:
	var row_btn := UIComponents.make_inline_progress_row(vtheme, left_txt, right_txt, ratio, fill_col, right_col, func():
		if ui_root != null:
			ui_root.play_sfx("click")
		if on_click.is_valid():
			on_click.call()
	, overlay, tip_key, 24.0)
	parent.add_child(row_btn)


func _add_outliner_row(parent: VBoxContainer, left_txt: String, right_txt: String, right_col: Color, on_click: Callable, tip_key: String) -> void:
	var btn := Button.new()
	btn.theme_type_variation = "GhostButton"
	btn.custom_minimum_size = Vector2(0.0, 24.0)
	btn.pressed.connect(on_click)
	if tip_key != "":
		TooltipBinder.bind(btn, overlay, tip_key)
	parent.add_child(btn)

	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	var l := Label.new()
	l.text = left_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)

	var r := Label.new()
	r.text = right_txt
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_theme_font_size_override("font_size", 11)
	r.add_theme_color_override("font_color", right_col)
	if vtheme != null:
		r.add_theme_font_override("font", vtheme.font("numbers"))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(r)


func _add_dim_note(parent: VBoxContainer, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Vic3Theme.TEXT_DIM)
	parent.add_child(l)


func _rebuild_ticker(sim) -> void:
	for ch in ticker_box.get_children():
		ch.queue_free()
	var entries: Array = sim.journal if sim.journal is Array else []
	var cnt: int = mini(2, entries.size())
	if cnt == 0:
		var empty_l := Label.new()
		empty_l.text = "帝国编年史：静待新局"
		empty_l.add_theme_font_size_override("font_size", 10)
		empty_l.add_theme_color_override("font_color", Color("#594a38"))
		ticker_box.add_child(empty_l)
		return
	for i in range(cnt):
		var raw = entries[entries.size() - 1 - i]
		var txt: String = ""
		if raw is Dictionary:
			var rd: Dictionary = raw
			var t_s: String = str(rd.get("title", ""))
			var b_s: String = str(rd.get("body", rd.get("text", "")))
			var d_s: String = str(rd.get("date", ""))
			txt = (t_s + " · " + b_s) if (t_s != "" and b_s != "") else (t_s if t_s != "" else b_s)
			if d_s != "":
				txt = "[" + d_s + "] " + txt
		else:
			txt = str(raw)
		var b := Button.new()
		b.text = ("♦ " if i == 0 else "• ") + txt
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.theme_type_variation = "GhostButton"
		b.custom_minimum_size = Vector2(236.0, 18.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK if i == 0 else Color("#52412e"))
		b.add_theme_color_override("font_hover_color", Color("#7c241b"))
		TooltipBinder.bind_custom(b, overlay, "帝国电报纪事", txt, "点击前往国家日志查看完整编年史")
		b.pressed.connect(func(): main_ref.switch_tab("journal"))
		ticker_box.add_child(b)


func _layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1600.0, 1000.0)
	var ow: float = 282.0
	var ox: float = vp.x - ow - 8.0
	var oy: float = 102.0
	toggle_bar.position = Vector2(ox, oy)
	toggle_bar.size = Vector2(ow, 28.0)

	var tray_open: bool = (ui_root != null and ui_root.bottom_lens != null and ui_root.bottom_lens.visible and ui_root.bottom_lens.tray_panel.visible)
	var ticker_h: float = 68.0
	ticker_panel.visible = not tray_open
	ticker_panel.position = Vector2(ox, vp.y - ticker_h - 6.0)
	ticker_panel.size = Vector2(ow, ticker_h)

	if panel.visible:
		var bottom_lim: float = (ui_root.bottom_lens.tray_panel.position.y - 8.0) if tray_open else (ticker_panel.position.y - 8.0)
		var ph: float = maxf(140.0, bottom_lim - (oy + 30.0))
		panel.position = Vector2(ox, oy + 30.0)
		panel.size = Vector2(ow, ph)

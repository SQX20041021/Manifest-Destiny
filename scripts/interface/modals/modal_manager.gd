extends Control
## Commercial-Grade Victoria 3 Native Control Modals.
## Handles ALL campaign modals without legacy Canvas canvas fallback:
## - country_select: Left 1836 Imperial Dossier leaving >=72% live 3D map clickable, continent filters, live search, scenario lore & observer toggle
## - event: Burgundy header + Oil-painting frame + Serif narrative & parchment quote + 2/3 choice cards with inline effect preview & hover tooltips
## - play_goals: Full Diplomatic Play Wargoal Manager (add/remove from 12 Data.WARGOALS)
## - battle_details: Frontline Battle Inspector (cycle fronts, terrain/width, attacker vs defender power, casualties, participating armies)
## - war_treaty, civil_war_crisis, menu, load, new, help, about

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")
const CharacterPortrait = preload("res://scripts/interface/core/character_portrait.gd")

const CONTINENT_OVERRIDES := {
	"TUR": "mideast_africa", "PER": "mideast_africa", "EGY": "mideast_africa",
	"KZH": "asia", "OZH": "asia", "UZH": "asia", "KHI": "asia", "KOK": "asia", "HAW": "asia",
}

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay

var backdrop: ColorRect
var card_holder: Control
var active_modal: String = ""
var _last_sig: String = ""

var country_tab: String = "rec"
var country_search: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	name = "ModalManagerV2"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme

	backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.04, 0.05, 0.58)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.visible = false
	add_child(backdrop)

	card_holder = Control.new()
	card_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(card_holder)


func handles_modal(modal_id: String) -> bool:
	return modal_id in [
		"event", "country_select", "menu", "help", "about", "load", "new",
		"war_treaty", "civil_war_crisis", "play_goals", "battle_details"
	]


func sync_modal(modal_id: String, force: bool = false) -> bool:
	if modal_id == "" or not handles_modal(modal_id):
		if active_modal != "":
			_clear_modal()
		return false

	var sim = main_ref.sim if main_ref != null else null
	var sig: String = "%s|%s|%s|%d|%s|%s|%d|%d|%s|%s" % [
		modal_id,
		str(main_ref.preview_country) if main_ref != null else "",
		str(sim.active_event.get("title", "")) if (sim != null and sim.active_event is Dictionary) else "",
		int(sim.week) if sim != null else 0,
		str(bool(main_ref.campaign_started)) if main_ref != null else "false",
		str(bool(main_ref.get("observer_mode"))) if main_ref != null else "false",
		int(main_ref.get("battle_detail_idx")) if (main_ref != null and main_ref.get("battle_detail_idx") != null) else 0,
		(sim.play_wargoals as Array).size() if (sim != null and sim.play_wargoals is Array) else 0,
		country_tab,
		country_search,
	]
	if not force and modal_id == active_modal and sig == _last_sig:
		return true
	_last_sig = sig
	active_modal = modal_id
	_clear_children(card_holder)

	# Country select keeps map 100% interactive on right ~72% of viewport
	if modal_id == "country_select":
		backdrop.visible = false
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_build_country_select()
	else:
		backdrop.visible = true
		backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
		if ui_root != null and ui_root.has_method("play_sfx"):
			ui_root.play_sfx("open")
		match modal_id:
			"event":
				_build_event_modal()
			"menu":
				_build_menu_modal()
			"help":
				_build_info_modal("操作指南与快捷键", _help_text())
			"about":
				_build_info_modal("关于《昭昭天命》", "19 世纪大战略模拟游戏，涵盖 45 种大宗商品生产贸易、三阶层 15 类人口、21 项国家法典、外汇与证券交易所金融体系，以及跨洋外交与军事博弈。")
			"load":
				_build_load_modal()
			"new":
				_build_new_modal()
			"war_treaty":
				_build_war_treaty_modal()
			"civil_war_crisis":
				_build_crisis_modal()
			"play_goals":
				_build_play_goals_modal()
			"battle_details":
				_build_battle_details_modal()
	return true


func _clear_modal() -> void:
	active_modal = ""
	_last_sig = ""
	backdrop.visible = false
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clear_children(card_holder)


func _build_country_select() -> void:
	var sim = main_ref.sim
	var cid: String = str(main_ref.preview_country)
	if not sim.countries.has(cid):
		cid = "USA"
	if main_ref.atlas != null:
		if main_ref.atlas.selected_id != "" or main_ref.atlas.selected_country != cid:
			main_ref.atlas.selected_id = ""
			main_ref.atlas.selected_country = cid
			main_ref.atlas.hover_id = ""
			main_ref.atlas.queue_overlay_redraw(true)
	var c: Dictionary = sim.countries[cid]
	var vp: Vector2 = _vp_size()

	var pnl := PanelContainer.new()
	pnl.mouse_filter = Control.MOUSE_FILTER_STOP
	pnl.add_theme_stylebox_override("panel", vtheme.drawer_shell_style() if vtheme != null else Vic3Theme.drawer_panel_style())
	pnl.position = Vector2(18.0, 18.0)
	pnl.size = Vector2(clampf(vp.x * 0.26, 360.0, 418.0), minf(vp.y - 36.0, 820.0))
	card_holder.add_child(pnl)
	if main_ref != null:
		main_ref.set_meta("_country_pick_panel", {"cid": cid, "rect": Rect2(pnl.position, pnl.size)})

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pnl.add_child(vbox)

	var hdr := UIComponents.make_v3_header(vtheme, "1836 年列强抉择", "直接点击右侧世界地图选择任意国家", false, Callable(), Callable())
	var close_b: Button = hdr.find_child("CloseBtn", true, false)
	if close_b != null:
		close_b.visible = bool(main_ref.campaign_started)
		if bool(main_ref.campaign_started):
			if ui_root != null:
				ui_root.register_action_button(close_b, "close_modal", [], "")
			else:
				close_b.pressed.connect(func(): main_ref.close_modal())
	vbox.add_child(hdr)

	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	vbox.add_child(pad)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	pad.add_child(inner)

	# Selected country flag + name + historical lore
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 10)
	inner.add_child(top_h)
	var fbb := FlagBadge.new(cid, Vector2(69.0, 46.0))
	fbb.set_country(cid, c)
	top_h.add_child(fbb)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_h.add_child(tv)
	var cn := Label.new()
	cn.text = sim.country_name(cid)
	cn.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	cn.add_theme_font_override("font", vtheme.font("display"))
	cn.add_theme_font_size_override("font_size", 19)
	tv.add_child(cn)

	var ruler_nm: String = str(Data.HISTORICAL_RULERS.get(cid, {}).get("name", ""))
	var raw_gov: String = str(c.get("government", "主权国家"))
	var is_rep: bool = ("共和" in raw_gov) or ("联邦" in raw_gov) or (cid in ["USA", "SWI", "UCA", "MEX", "CLM", "VNZ", "ECU", "NPU", "SPU", "BOL", "CHL", "ARG", "URU", "PRG", "HAI", "TEX"])
	var gov_s: String = "总统共和制" if is_rep else ("神权政体" if cid in ["PAP", "TIB"] else raw_gov)
	var scen_laws: Array = Array(Data.COUNTRY_SCENARIOS.get(cid, {}).get("laws", []))
	for lid_v in scen_laws:
		var law_d: Dictionary = Data.LAWS.get(str(lid_v), {})
		if str(law_d.get("law_group", "")) == "governance":
			gov_s = str(law_d.get("name", gov_s))
			break
	var cs := Label.new()
	cs.text = "%s · 首都 %s%s" % [gov_s, str(c.get("capital", "-")), (" · " + ruler_nm) if ruler_nm != "" else ""]
	cs.clip_text = true
	cs.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	cs.add_theme_font_size_override("font_size", 11)
	tv.add_child(cs)
	if Data.HISTORICAL_RULERS.has(cid):
		top_h.add_child(CharacterPortrait.make_framed(vtheme, Data.HISTORICAL_RULERS[cid], Vector2(38.0, 44.0), cid, "ruler"))

	var gdp_v: float = Vic3Theme.country_gdp_pounds(sim, cid)
	var pop_v: float = float(sim.country_pop(cid)) if sim.has_method("country_pop") else float(c.get("population", 0.0))
	var lit_v: float = Vic3Theme.country_lit_pct(sim, cid)
	var prest: int = int(c.get("prestige", 0))
	var kpi_flow := HFlowContainer.new()
	kpi_flow.add_theme_constant_override("h_separation", 4)
	kpi_flow.add_theme_constant_override("v_separation", 4)
	inner.add_child(kpi_flow)
	kpi_flow.add_child(UIComponents.make_badge("GDP " + Vic3Theme.money(gdp_v), Vic3Theme.BRASS_BRIGHT, false, 10))
	kpi_flow.add_child(UIComponents.make_badge("人口 " + Vic3Theme.pop_str(pop_v), Vic3Theme.TEXT_TITLE, false, 10))
	kpi_flow.add_child(UIComponents.make_badge("识字 %.1f%%" % lit_v, Vic3Theme.BLUE, false, 10))
	kpi_flow.add_child(UIComponents.make_badge("威望 %d · 陆%d/海%d" % [prest, int(c.get("army", 0)), int(c.get("navy", 0))], Vic3Theme.TEXT_MUTED, false, 10))

	var scen: Dictionary = Data.COUNTRY_SCENARIOS.get(cid, {})
	var lore_s: String = str(scen.get("desc", ""))
	if lore_s != "":
		var lcard := PanelContainer.new()
		lcard.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Vic3Theme.SLATE_SURFACE, Vic3Theme.HAIRLINE, 1, 4, 8, 6))
		inner.add_child(lcard)
		var ll := Label.new()
		ll.text = lore_s
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		ll.add_theme_font_size_override("font_size", 10)
		lcard.add_child(ll)

	# Continent Filter + Real-Time Country Search + Scrollable Sovereign List
	var sbar := UIComponents.make_search_filter_bar(
		"搜索 1836 年全世界可扮演国家...",
		country_search,
		func(nt: String):
			country_search = nt
			sync_modal("country_select", true),
		[
			{"id": "rec", "label": "列强推荐"},
			{"id": "europe", "label": "欧洲"},
			{"id": "americas", "label": "美洲"},
			{"id": "asia", "label": "亚洲"},
			{"id": "mideast_africa", "label": "亚非中东"},
		],
		country_tab,
		func(fid: String):
			country_tab = fid
			sync_modal("country_select", true)
	)
	inner.add_child(sbar)

	var list_sc := UIComponents.make_smooth_scroll()
	list_sc.custom_minimum_size = Vector2(0.0, 140.0)
	inner.add_child(list_sc)
	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 2)
	list_sc.add_child(list_vb)

	var rec_set := ["USA", "GBR", "FRA", "PRU", "RUS", "AUS", "CHI", "JAP", "TUR", "BRZ", "MEX", "SPA", "NET", "BEL", "SAR", "SWE"]
	var cq: String = country_search.strip_edges().to_lower()
	var cands: Array = []
	for rc_v in sim.countries.keys():
		var rc: String = str(rc_v)
		var cm: Dictionary = sim.countries[rc]
		if bool(cm.get("decentralized", false)):
			continue
		var rnm: String = sim.country_name(rc)
		if cq != "":
			if not rnm.to_lower().contains(cq) and not rc.to_lower().contains(cq):
				continue
		elif country_tab == "rec":
			if not (rc in rec_set):
				continue
		elif _country_continent(rc, cm, sim.regions_meta) != country_tab:
			continue
		cands.append({"cid": rc, "name": rnm, "prestige": int(cm.get("prestige", 0)), "rec_i": rec_set.find(rc)})

	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if country_tab == "rec" and cq == "":
			return int(a.rec_i) < int(b.rec_i)
		return int(a.prestige) > int(b.prestige)
	)

	for it_c in cands.slice(0, 48):
		var rc: String = str(it_c.cid)
		var rb := Button.new()
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.theme_type_variation = "ActiveButton" if rc == cid else "Button"
		rb.custom_minimum_size = Vector2(0.0, 27.0)
		rb.add_theme_font_size_override("font_size", 11)
		rb.text = "  %s (%s · ★%d)" % [str(it_c.name), rc, int(it_c.prestige)]
		var cap_rc: String = rc
		rb.pressed.connect(func():
			main_ref.preview_country = cap_rc
			if main_ref.atlas != null:
				main_ref.atlas.selected_id = ""
				main_ref.atlas.selected_country = cap_rc
				main_ref.atlas.hover_id = ""
				main_ref.atlas.focus_country(cap_rc)
				main_ref.atlas.queue_overlay_redraw(true)
			sync_modal("country_select", true)
		)
		list_vb.add_child(rb)

	inner.add_child(UIComponents.make_ornamental_divider(vtheme))

	var is_obs: bool = bool(main_ref.get("observer_mode"))
	var obs_b := Button.new()
	obs_b.text = "观战模式：开启（AI 自动托管）" if is_obs else "观战模式：关闭（亲自执政）"
	obs_b.theme_type_variation = "TimberButton" if is_obs else ""
	obs_b.custom_minimum_size = Vector2(0.0, 30.0)
	obs_b.add_theme_font_size_override("font_size", 11)
	obs_b.pressed.connect(func():
		main_ref._dispatch_action("toggle_observer_mode", [])
		sync_modal("country_select", true)
	)
	inner.add_child(obs_b)

	var is_decent: bool = bool(c.get("decentralized", false))
	var start_b := Button.new()
	start_b.name = "StartCampaignBtn"
	start_b.text = "未建制势力（不可选）" if is_decent else (("开始游戏 · 观战 %s ▸" if is_obs else "开始游戏 · 执掌 %s ▸") % sim.country_name(cid))
	start_b.theme_type_variation = "PrimaryButton"
	start_b.custom_minimum_size = Vector2(0.0, 42.0)
	start_b.disabled = is_decent
	start_b.add_theme_font_override("font", vtheme.font("display"))
	start_b.add_theme_font_size_override("font_size", 14)
	if not is_decent:
		if ui_root != null:
			ui_root.register_action_button(start_b, "start_country", [cid], "")
		else:
			start_b.pressed.connect(func(): main_ref.start_country(cid))
	inner.add_child(start_b)


func _build_event_modal() -> void:
	var sim = main_ref.sim
	var ev: Dictionary = sim.active_event if sim.active_event is Dictionary else {}
	if ev.is_empty():
		return
	var vp: Vector2 = _vp_size()
	var mw: float = clampf(vp.x * 0.58, 760.0, 960.0)
	var mh: float = clampf(vp.y * 0.62, 500.0, 620.0)

	var pnl := PanelContainer.new()
	pnl.name = "EventModalCard"
	pnl.mouse_filter = Control.MOUSE_FILTER_STOP
	pnl.add_theme_stylebox_override("panel", vtheme.drawer_shell_style() if vtheme != null else Vic3Theme.drawer_panel_style())
	pnl.position = Vector2((vp.x - mw) * 0.5, (vp.y - mh) * 0.5)
	pnl.size = Vector2(mw, mh)
	card_holder.add_child(pnl)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pnl.add_child(vbox)

	var ev_tag: String = str(ev.get("tag", "国政要闻"))
	var hdr := UIComponents.make_v3_header(
		vtheme,
		str(ev.get("title", "帝国事件")),
		str(ev.get("subtitle", "%s · %s · %s" % [sim.country_name(), sim.date_text(), ev_tag])),
		false, Callable(), Callable()
	)
	var cb_hide: Button = hdr.find_child("CloseBtn", true, false)
	if cb_hide != null:
		cb_hide.visible = false
	vbox.add_child(hdr)

	var body_m := MarginContainer.new()
	body_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_m.add_theme_constant_override("margin_left", 16)
	body_m.add_theme_constant_override("margin_right", 16)
	body_m.add_theme_constant_override("margin_top", 14)
	body_m.add_theme_constant_override("margin_bottom", 14)
	vbox.add_child(body_m)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	body_m.add_child(cols)

	# LEFT: Victorian Oil Painting Frame
	var art_frame := Control.new()
	art_frame.custom_minimum_size = Vector2(mw * 0.40, 0.0)
	cols.add_child(art_frame)

	var art_tex: Texture2D = vtheme.legacy_theme.harbor_tex
	if art_tex == null:
		art_tex = vtheme.building_texture("government_admin", "基建")
	if art_tex != null:
		var tr := TextureRect.new()
		tr.texture = art_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_frame.add_child(tr)

	var frame_tex: Texture2D = vtheme.ui_texture("card_frame") if vtheme != null else null
	if frame_tex != null:
		var np := NinePatchRect.new()
		np.texture = frame_tex
		np.patch_margin_left = 14
		np.patch_margin_top = 14
		np.patch_margin_right = 14
		np.patch_margin_bottom = 14
		np.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		np.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_frame.add_child(np)

	# RIGHT: Narrative + Parchment Quote + Choices with Inline Effect Chips
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 8)
	cols.add_child(right_v)

	var desc_l := Label.new()
	desc_l.text = str(ev.get("body", ev.get("desc", "")))
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	desc_l.add_theme_font_override("font", vtheme.font("display"))
	desc_l.add_theme_font_size_override("font_size", 14)
	right_v.add_child(desc_l)

	var flavor: String = str(ev.get("flavor", ev.get("quote", "")))
	if flavor != "":
		var quote_card := PanelContainer.new()
		quote_card.add_theme_stylebox_override("panel", vtheme.parchment_style(22.0, 10.0) if vtheme != null else Vic3Theme.flat_box(Vic3Theme.PARCHMENT_BG, Vic3Theme.BRASS_FRAME, 1, 4, 14, 8))
		right_v.add_child(quote_card)
		var fl := Label.new()
		fl.text = "“%s”" % flavor
		fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fl.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
		fl.add_theme_font_size_override("font_size", 11)
		quote_card.add_child(fl)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(sp)
	right_v.add_child(UIComponents.make_ornamental_divider(vtheme))

	var opts: Array = []
	if ev.has("choices") and ev.choices is Array and not (ev.choices as Array).is_empty():
		opts = Array(ev.choices)
	elif ev.has("options") and ev.options is Array and not (ev.options as Array).is_empty():
		opts = Array(ev.options)
	else:
		for pair in [["a", "a_effect"], ["b", "b_effect"], ["c", "c_effect"]]:
			var lbl_val: String = str(ev.get(pair[0], ""))
			if lbl_val != "":
				opts.append({"label": lbl_val, "effect_text": str(ev.get(pair[1], "执行该历史抉择。"))})

	for oi in range(opts.size()):
		var opt: Dictionary = opts[oi]
		var opt_lbl: String = str(opt.get("label", opt.get("text", "抉择 %d" % (oi + 1))))
		var eff_txt: String = str(opt.get("effect_text", opt.get("hint", "点击执行该历史抉择。")))

		var ob := Button.new()
		ob.text = "%s\n[%s]" % [opt_lbl, eff_txt]
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.custom_minimum_size = Vector2(0.0, 50.0)
		ob.theme_type_variation = "PrimaryButton" if oi == 0 else "TimberButton"
		ob.add_theme_font_size_override("font_size", 12)
		TooltipBinder.bind_custom(ob, overlay, opt_lbl, eff_txt, "事件抉择效果预览")
		var cap_i: int = oi
		if ui_root != null:
			ui_root._action_controls.append({"ctrl": ob, "action": "choose_event", "args": [cap_i], "tip": ""})
		ob.pressed.connect(func():
			overlay.clear_all()
			main_ref.choose_event(cap_i)
		)
		right_v.add_child(ob)


func _build_menu_modal() -> void:
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box("游戏菜单", "%s · %s" % [main_ref.sim.country_name(), main_ref.sim.date_text()], Vector2(390.0, 452.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")
	var sfx_muted: bool = (ui_root != null and ui_root.get("feedback") != null and ui_root.feedback.is_muted())
	var q_tier: int = 2
	var dio_q = main_ref.atlas.diorama if (main_ref != null and main_ref.get("atlas") != null) else null
	if dio_q != null:
		q_tier = int(dio_q.get("quality_tier"))
	var q_name: String = ["低", "中", "高"][clampi(q_tier, 0, 2)]
	for item in [
		["继续游戏", "PrimaryButton", func(): main_ref.close_modal()],
		["快速保存 (F5)", "", func():
			main_ref.save_campaign()
			main_ref.close_modal()],
		["读取存档 (F9)", "", func(): main_ref.open_modal("load")],
		["更换国家", "", func(): main_ref.open_modal("country_select")],
		["重新开始本局", "", func(): main_ref.open_modal("new")],
		["界面音效：%s" % ("已静音" if sfx_muted else "开启"), "", func():
			if ui_root != null and ui_root.get("feedback") != null:
				var nxt: bool = not ui_root.feedback.is_muted()
				ui_root.feedback.set_muted(nxt)
				if not nxt:
					ui_root.feedback.play("confirm")
			sync_modal("menu", true)],
		["地图画质：%s（3D渲染档位）" % q_name, "", func():
			var dio_q2 = main_ref.atlas.diorama if main_ref.get("atlas") != null else null
			if dio_q2 != null:
				dio_q2.set_quality_tier((int(dio_q2.get("quality_tier")) + 1) % 3, true)
			sync_modal("menu", true)],
		["操作指南 (F1)", "", func(): main_ref.open_modal("help")],
		["关于《昭昭天命》", "", func(): main_ref.open_modal("about")],
		["保存并退出", "DangerButton", func(): main_ref.save_and_quit()],
	]:
		var b := Button.new()
		b.text = str(item[0])
		if str(item[1]) != "":
			b.theme_type_variation = str(item[1])
		b.custom_minimum_size = Vector2(0.0, 32.0)
		b.pressed.connect(item[2])
		body.add_child(b)


func _build_info_modal(title: String, content: String) -> void:
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box(title, "", Vector2(580.0, 420.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")
	var sc := UIComponents.make_smooth_scroll()
	body.add_child(sc)
	var lbl := Label.new()
	lbl.text = content
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	sc.add_child(lbl)


func _build_load_modal() -> void:
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box("读取存档", "", Vector2(440.0, 270.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")
	for spath in [["user://campaign.json", "读取手动存档 (campaign.json)"], ["user://autosave.json", "读取季度自动存档 (autosave.json)"]]:
		var p_s: String = str(spath[0])
		var exists: bool = FileAccess.file_exists(p_s)
		var b := Button.new()
		b.text = str(spath[1]) if exists else (str(spath[1]) + "（暂无）")
		b.theme_type_variation = "PrimaryButton" if exists else ""
		b.disabled = not exists
		b.custom_minimum_size = Vector2(0.0, 38.0)
		b.pressed.connect(func(): main_ref.load_campaign(p_s))
		body.add_child(b)


func _build_new_modal() -> void:
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box("重新开始本局？", main_ref.sim.country_name(), Vector2(440.0, 240.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")
	var dl := Label.new()
	dl.text = "当前未保存的游戏进度将被重置，已有手动存档将继续保留。"
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(dl)
	var ok := Button.new()
	ok.text = "确认重新开始"
	ok.theme_type_variation = "PrimaryButton"
	ok.custom_minimum_size = Vector2(0.0, 38.0)
	ok.pressed.connect(func(): main_ref.new_campaign())
	body.add_child(ok)


func _build_war_treaty_modal() -> void:
	var sim = main_ref.sim
	var pt: Dictionary = sim.pending_treaty if sim.pending_treaty is Dictionary else {}
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box("战后停战和约", str(pt.get("title", "停战协议草案")), Vector2(560.0, 420.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")

	var parch := PanelContainer.new()
	parch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parch.add_theme_stylebox_override("panel", vtheme.parchment_style(20.0, 14.0))
	body.add_child(parch)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 5)
	parch.add_child(pv)

	var ws: float = float(pt.get("war_score", 0.0))
	var wsl := Label.new()
	wsl.text = "战场态势评分：%.0f / 100 · 停战期限：%d 周" % [ws, int(pt.get("truce_weeks", 26))]
	wsl.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
	wsl.add_theme_font_override("font", vtheme.font("display"))
	pv.add_child(wsl)

	var goals: Array = Array(pt.get("wargoals", []))
	if not goals.is_empty():
		for gv in goals:
			var gl := Label.new()
			gl.text = "• 战争目标：" + (sim.play_wargoal_label(gv) if sim.has_method("play_wargoal_label") else str(gv))
			gl.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
			gl.add_theme_font_size_override("font_size", 12)
			pv.add_child(gl)
	elif bool(pt.get("cede_goal", false)):
		var gr: String = str(pt.get("goal_region", ""))
		var gl2 := Label.new()
		gl2.text = "• 割让领土：%s 并入我国" % str(sim.regions_meta.get(gr, {}).get("name", gr))
		gl2.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
		pv.add_child(gl2)

	var rep: float = float(pt.get("reparations", 0.0))
	if rep > 0.0:
		var rl := Label.new()
		rl.text = "• 战争赔款：每周 %s（持续 5 年）" % Vic3Theme.money(rep)
		rl.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
		pv.add_child(rl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var ok_b := Button.new()
	ok_b.text = "签章缔结和约"
	ok_b.theme_type_variation = "PrimaryButton"
	ok_b.custom_minimum_size = Vector2(0.0, 36.0)
	ok_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_b.pressed.connect(func(): main_ref.sign_war_treaty())
	row.add_child(ok_b)
	var no_b := Button.new()
	no_b.text = "拒绝·继续作战"
	no_b.theme_type_variation = "DangerButton"
	no_b.custom_minimum_size = Vector2(0.0, 36.0)
	no_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_b.pressed.connect(func(): main_ref.reject_treaty())
	row.add_child(no_b)


func _build_crisis_modal() -> void:
	var sim = main_ref.sim
	var cr: Dictionary = sim.civil_war_crisis if sim.get("civil_war_crisis") is Dictionary else {}
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box("内战与革命危机", str(cr.get("title", "国内革命爆发")), Vector2(540.0, 340.0), vp)
	var body: VBoxContainer = pnl.get_meta("_body")
	var dl := Label.new()
	dl.text = str(cr.get("desc", "国内激进势力已动员起义，请决定中央政府的应对方案。"))
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(dl)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(sp)
	var kind_c: String = str(cr.get("kind", "revolution"))
	var mk_choice := func(label: String, choice: String, style: String) -> Button:
		var b := Button.new()
		b.text = label
		b.theme_type_variation = style
		b.custom_minimum_size = Vector2(0.0, 36.0)
		b.pressed.connect(func():
			main_ref._dispatch_action("resolve_civil_war", [choice])
			main_ref.close_modal()
		)
		return b
	if kind_c == "revolution":
		body.add_child(mk_choice.call("武力镇压叛乱", "suppress", "PrimaryButton"))
		body.add_child(mk_choice.call("屈服颁布法案", "concede", "TimberButton"))
		body.add_child(mk_choice.call("倒向革命阵营", "switch_sides", "TimberButton"))
	else:
		body.add_child(mk_choice.call("出兵镇压分离势力", "suppress", "PrimaryButton"))
		body.add_child(mk_choice.call("妥协授予自治领地位", "concede", "TimberButton"))


func _build_play_goals_modal() -> void:
	var sim = main_ref.sim
	var st: Dictionary = sim.conflict.state if sim.conflict != null else {}
	var target_cid: String = str(st.get("target", ""))
	var esc_phase: String = str(st.get("escalation_phase", "maneuvers"))
	var cur_m: float = float(st.get("maneuvers", 100.0))
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box(
		"外交博弈 · 战争目标规划台",
		"对手：%s · 博弈点 %.0f · 恶名 %.1f · 目标 %d/6" % [sim.country_name(target_cid), cur_m, float(sim.infamy), (sim.play_wargoals as Array).size()],
		Vector2(760.0, 520.0),
		vp
	)
	var body: VBoxContainer = pnl.get_meta("_body")

	body.add_child(UIComponents.make_section_header(vtheme, "已纳入战争目标 (%d / 6)" % (sim.play_wargoals as Array).size()))
	for gi in range(sim.play_wargoals.size()):
		var g: Dictionary = sim.play_wargoals[gi]
		var ghb := HBoxContainer.new()
		ghb.add_theme_constant_override("separation", 6)
		body.add_child(ghb)
		var gl := Label.new()
		gl.text = "%d. %s" % [gi + 1, sim.play_wargoal_label(g) if sim.has_method("play_wargoal_label") else str(g.get("type", ""))]
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if bool(g.get("primary", false)) else Vic3Theme.TEXT_TITLE)
		ghb.add_child(gl)
		if bool(g.get("primary", false)):
			ghb.add_child(UIComponents.make_badge("首要目标 (让步必割)", Vic3Theme.CONCEPT_GOLD, true, 10))
		else:
			var cap_gi: int = gi
			var rb := Button.new()
			rb.text = "撤销"
			rb.theme_type_variation = "DangerButton"
			rb.custom_minimum_size = Vector2(56.0, 24.0)
			rb.add_theme_font_size_override("font_size", 10)
			rb.pressed.connect(func():
				main_ref._dispatch_action("remove_play_wargoal", [cap_gi])
				sync_modal("play_goals", true)
			)
			ghb.add_child(rb)

	body.add_child(UIComponents.make_section_header(vtheme, "追加战争目标", "博弈点数：%.0f" % cur_m))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)

	var can_add: bool = str(st.get("phase", "")) in ["negotiation", "war"] and (sim.play_wargoals as Array).size() < 6 and esc_phase != "countdown"
	var next_rid: String = sim.next_conquer_candidate() if sim.has_method("next_conquer_candidate") else ""
	var listed: Dictionary = {}
	for g2 in sim.play_wargoals:
		listed[str(g2.get("type", ""))] = true

	for wid in ["conquer", "take_treaty_port", "return_state", "annex_country", "make_puppet", "make_dominion", "reparations", "open_market", "ban_slavery", "humiliation", "cut_down_to_size", "liberate_subject"]:
		var wg: Dictionary = Data.WARGOALS.get(wid, {})
		var m_need: float = float(wg.get("maneuvers", 15))
		var is_ter: bool = wid in ["conquer", "return_state", "take_treaty_port"]
		var region_arg: String = next_rid if is_ter else ""
		var req_chk: Dictionary = sim.wargoal_requires_met(wid, target_cid, region_arg) if sim.has_method("wargoal_requires_met") else {"met": true}
		var enabled: bool = can_add and (not listed.has(wid) or is_ter) and cur_m >= m_need and (not is_ter or next_rid != "") and bool(req_chk.get("met", true))
		var wb := Button.new()
		wb.text = "+ %s (%.0f点)" % [str(wg.get("name", wid)), m_need]
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.theme_type_variation = "TimberButton" if enabled else ""
		wb.disabled = not enabled
		wb.custom_minimum_size = Vector2(0.0, 32.0)
		wb.add_theme_font_size_override("font_size", 11)
		TooltipBinder.bind_custom(wb, overlay, str(wg.get("name", wid)), "%s\n所需博弈点：%.0f" % [str(wg.get("desc", "")), m_need])
		var cap_w: String = wid
		var cap_ra: String = region_arg
		wb.pressed.connect(func():
			main_ref._dispatch_action("add_play_wargoal", [cap_w, cap_ra])
			sync_modal("play_goals", true)
		)
		grid.add_child(wb)


func _build_battle_details_modal() -> void:
	var sim = main_ref.sim
	var fsrc: Array = sim.fronts if not (sim.fronts as Array).is_empty() else Array(sim.battles)
	var bt_idx: int = clampi(int(main_ref.get("battle_detail_idx")) if main_ref.get("battle_detail_idx") != null else 0, 0, maxi(0, fsrc.size() - 1))
	var vp: Vector2 = _vp_size()
	var pnl := _make_centered_box(
		"前线会战详报 · 第 %d / %d 战线" % [bt_idx + 1, maxi(1, fsrc.size())],
		"参战军团序列与伤亡评估",
		Vector2(760.0, 520.0),
		vp
	)
	var body: VBoxContainer = pnl.get_meta("_body")

	if fsrc.size() > 1:
		var nav_hb := HBoxContainer.new()
		nav_hb.add_theme_constant_override("separation", 6)
		body.add_child(nav_hb)
		var prev_b := Button.new()
		prev_b.text = "◂ 上一条战线"
		prev_b.pressed.connect(func():
			main_ref._dispatch_action("cycle_battle_detail", [-1])
			sync_modal("battle_details", true)
		)
		nav_hb.add_child(prev_b)
		var next_b := Button.new()
		next_b.text = "下一条战线 ▸"
		next_b.pressed.connect(func():
			main_ref._dispatch_action("cycle_battle_detail", [1])
			sync_modal("battle_details", true)
		)
		nav_hb.add_child(next_b)

	if fsrc.is_empty():
		var emp := Label.new()
		emp.text = "当前前线尚无进行中的野战会战。"
		body.add_child(emp)
		return

	var bt: Dictionary = fsrc[bt_idx]
	var enemy_cid: String = str(bt.get("enemy", ""))
	var hl := Label.new()
	hl.text = "%s（%s地形 · 宽度 %d）· 对阵 %s · 第 %d 周" % [
		str(bt.get("region_name", "未知战区")),
		str(bt.get("terrain", "平原")),
		int(bt.get("width", 24)),
		sim.country_name(enemy_cid),
		int(bt.get("weeks", 0)),
	]
	hl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	hl.add_theme_font_override("font", vtheme.font("display"))
	body.add_child(hl)

	var att_p: float = float(bt.get("att_power", 0.0))
	var def_p: float = float(bt.get("def_power", 0.0))
	body.add_child(UIComponents.make_progress_row(vtheme, "我军战线推进优势", clampf(float(bt.get("att_prog", 50.0)) / 100.0, 0.0, 1.0), Vic3Theme.RED, "攻 %.0f vs 守 %.0f" % [att_p, def_p], 24.0))
	body.add_child(UIComponents.make_flat_row(vtheme, "累计伤亡（我方 / 敌方）", "%d 人 / %d 人" % [int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0))], Vic3Theme.RED, false))

	body.add_child(UIComponents.make_section_header(vtheme, "参战陆军编制列表"))
	var sc_a := UIComponents.make_smooth_scroll()
	body.add_child(sc_a)
	var avb := VBoxContainer.new()
	avb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avb.add_theme_constant_override("separation", 4)
	sc_a.add_child(avb)
	for a_v in sim.armies:
		var a: Dictionary = a_v
		var au: Dictionary = a.get("units", {})
		var batts: int = int(au.get("infantry", 0)) + int(au.get("artillery", 0)) + int(au.get("cavalry", 0))
		var cmd_nm: String = str(sim.commanders.get(str(a.get("commander_id", "")), {}).get("name", "未派主将"))
		var st_nm: String = str(sim.regions_meta.get(str(a.get("state", "")), {}).get("name", "-"))
		avb.add_child(UIComponents.make_flat_row(
			vtheme,
			"%s · 主将 %s · 驻地 %s" % [str(a.get("name", "军团")), cmd_nm, st_nm],
			"%d营 · 战力 %.0f%% · 补给 %.0f%%" % [batts, clampf(float(a.get("strength", 0.0)) / maxf(1.0, float(a.get("max_strength", 1.0))), 0.0, 1.0) * 100.0, float(a.get("supplies", 1.0)) * 100.0],
			Vic3Theme.TEXT_TITLE,
			false
		))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	body.add_child(foot)
	var go_mil := Button.new()
	go_mil.text = "前往军事界面调兵"
	go_mil.custom_minimum_size = Vector2(0.0, 32.0)
	go_mil.pressed.connect(func():
		main_ref.close_modal()
		main_ref.switch_tab("military")
	)
	foot.add_child(go_mil)
	var peace_b := Button.new()
	peace_b.text = "拟定停战和约"
	peace_b.theme_type_variation = "TimberButton"
	peace_b.custom_minimum_size = Vector2(0.0, 32.0)
	peace_b.pressed.connect(func(): main_ref.make_peace())
	foot.add_child(peace_b)


func _make_centered_box(title: String, sub: String, sz: Vector2, vp: Vector2) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.mouse_filter = Control.MOUSE_FILTER_STOP
	pnl.add_theme_stylebox_override("panel", vtheme.drawer_shell_style() if vtheme != null else Vic3Theme.drawer_panel_style())
	var target_pos := Vector2((vp.x - sz.x) * 0.5, (vp.y - sz.y) * 0.5)
	pnl.position = Vector2(target_pos.x, target_pos.y + 10.0)
	pnl.size = sz
	pnl.modulate.a = 0.0
	card_holder.add_child(pnl)
	var tw := pnl.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pnl, "position", target_pos, 0.15)
	tw.tween_property(pnl, "modulate:a", 1.0, 0.13)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pnl.add_child(vbox)
	vbox.add_child(UIComponents.make_v3_header(vtheme, title, sub, false, Callable(), func(): main_ref.close_modal()))

	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(pad)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	pad.add_child(body)
	pnl.set_meta("_body", body)
	return pnl


func _vp_size() -> Vector2:
	var v: Vector2 = get_viewport_rect().size
	return v if (v.x > 100.0 and v.y > 100.0) else Vector2(1600.0, 1000.0)


static func _country_continent(cid: String, m: Dictionary, regions_meta: Dictionary) -> String:
	if CONTINENT_OVERRIDES.has(cid):
		return CONTINENT_OVERRIDES[cid]
	var mc: String = str(m.get("continent", ""))
	if mc in ["europe", "americas", "mideast_africa", "asia"]:
		return mc
	var def_r: String = str(m.get("default_region", ""))
	var rm: Dictionary = regions_meta.get(def_r, {})
	var ctr = rm.get("center", [0.0, 0.0])
	var lon: float = float(ctr[0]) if ctr is Array and ctr.size() >= 2 else 0.0
	var lat: float = float(ctr[1]) if ctr is Array and ctr.size() >= 2 else 0.0
	if lon < -28.0:
		return "americas"
	if lon <= 63.0 and lat < 36.5:
		return "mideast_africa"
	if lon <= 60.0 and lat >= 36.5:
		return "europe"
	return "asia"


static func _help_text() -> String:
	return (
		"【基础操控】\n"
		+ "• 空格键 (Space)：暂停 / 继续时间推进\n"
		+ "• 数字键 1–5：切换 1× ~ 5× 游戏倍速（暂停时不自动解除暂停）\n"
		+ "• 右键 / 中键拖动：平移地图 · 滚轮缩放 · Shift+滚轮/Q/E 调整视角俯仰角\n"
		+ "• 左键点击地图：远景下选取国家概览，近景放大后选取地区详情\n"
		+ "• 右键点击地区：打开右键快捷菜单 · Esc 关闭当前弹窗或透镜\n\n"
		+ "【快捷键总览】\n"
		+ "• F2 政治 · F3 财政 · F4 建造 · F6 市场 · F7 军事 · F8 外交（再按关闭）\n"
		+ "• T 科技 · P 人口 · J 日志 · K 公司 · L 统计 · O 折叠/展开帝国大纲\n"
		+ "• Z 建造透镜 · X 政令透镜 · C 外交透镜 · V 军事透镜 · B 贸易透镜\n"
		+ "• F 地名国家定位器 · M 地图模式菜单 · F5 快速存档 · F9 读取存档\n\n"
		+ "【嵌套百科提示】\n"
		+ "• 悬停任意数字或术语片刻即可查看详细拆解\n"
		+ "• 停留锁定 / 按 Shift 锁定提示卡，可继续浏览最多 4 层嵌套词条\n"
		+ "• 点击天青色词条可直接跳转至对应地区、国家、商品或法律页面（左上 ← 原路返回）\n\n"
		+ "【底部五大透镜与地图模式】\n"
		+ "• 底部中央 5 枚快捷按钮：使用建造、政令、外交、军事与贸易透镜在地图上直接操作（Shift+左键批量建造 5 级）\n"
		+ "• 底部右侧地图模式栏：自由切换 12 种数据地图、锁定图层及 2D/3D 视角；左侧搜索栏可快速定位任意国家与地区"
	)


static func _clear_children(n: Node) -> void:
	for ch in n.get_children():
		n.remove_child(ch)
		ch.queue_free()

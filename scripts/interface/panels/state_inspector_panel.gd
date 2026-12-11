extends RefCounted
## Tier S State Inspector Panel (~30% vw, leaving ~65% live 3D map interactive) + Tier M Building Sub-Inspector.
## - Displays Country Flag, Star Pin, Camera Focus, Geological Prospecting, Colonial/Incorporation Status
## - State Traits Badges, Arable/Mineral Deposit Caps, Labor Market Factor, Ethnic Conciliation
## - 4 Tabs: 产业建筑 (Own 4-col Tiles / Foreign FDI / Unincorporated Colonization) | 概览与政令 | 人口与文化 (15 Professions + I-V Acceptance) | 地方市场
## - Building Sub-Inspector: Real Method Input -> Output Strips, Economy of Scale, PMs, Cancel Queue, Subsidy, Privatize & Nationalize

const Data = preload("res://scripts/game_data.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var region_id: String = ""
var active_tab: String = "buildings"
var search_query: String = ""
var bld_filter: String = "all"
var grid_mode: bool = true
var new_bld_picker_open: bool = false
var picker_filter: String = "all"
var picker_search: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(rid: String, push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null or not main_ref.sim.regions_meta.has(rid):
		return
	if rid != region_id:
		new_bld_picker_open = false
		picker_filter = "all"
		picker_search = ""
	region_id = rid
	main_ref.inspected_region = rid
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta[rid]
	var rname: String = str(rmeta.get("name", rid))
	var owner: String = str(sim.owners.get(rid, ""))
	var is_dec: bool = (owner != "" and sim.is_decentralized(owner))
	var oname: String = (sim.country_name(owner) + (" [部落]" if is_dec else "")) if owner != "" else "未建制领地"
	var sub_title: String = "%s · %s · 特色:%s" % [oname, str(rmeta.get("terrain", "平原")), str(rmeta.get("resource", "-"))]

	var extra_btns: Array = []
	var is_pin: bool = ui_root.is_pinned_state(rid)
	var pin_b := Button.new()
	pin_b.text = "★" if is_pin else "☆"
	pin_b.theme_type_variation = "RoundNavButton"
	pin_b.custom_minimum_size = Vector2(34.0, 34.0)
	pin_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pin_b.pressed.connect(func():
		ui_root.toggle_pin_state(region_id)
		open(region_id, false)
	)
	TooltipBinder.bind_custom(pin_b, ui_root.tooltip_overlay, "关注该州", "加入或移出右侧大纲栏『★ 星标关注』快捷书签。")
	extra_btns.append(pin_b)

	var focus_b := Button.new()
	focus_b.text = "◎"
	focus_b.theme_type_variation = "RoundNavButton"
	focus_b.custom_minimum_size = Vector2(34.0, 34.0)
	focus_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	focus_b.pressed.connect(func():
		if main_ref.atlas != null:
			main_ref.atlas.smooth_focus_region(region_id)
	)
	TooltipBinder.bind_custom(focus_b, ui_root.tooltip_overlay, "聚焦该州", "将镜头平滑飞越至本州中心。")
	extra_btns.append(focus_b)

	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"state_inspector",
		DrawerHost.WidthTier.TIER_S,
		rname,
		sub_title,
		body,
		{"rid": rid},
		push_history,
		extra_btns
	)


func _build_body() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var owner: String = str(sim.owners.get(region_id, ""))
	var is_mine: bool = (owner == sim.player)
	var is_dec: bool = (owner != "" and sim.is_decentralized(owner))
	var rp: Dictionary = sim.region_pops.get(region_id, {})
	var pop_m: float = float(rp.get("pop_m", rmeta.get("population", 0.0)))
	var rgdp: float = float(sim.region_gdp_value(region_id))
	var rprof: float = float(sim.region_profits.get(region_id, 0.0))
	var is_iso_top: bool = is_mine and sim.has_method("is_region_isolated") and sim.is_region_isolated(region_id)
	var mapi: int = 0 if is_iso_top else int(round(clampf(float(sim.market_access.get(region_id, sim.mapi_score)), 0.0, 1.0) * 100.0))
	var lit_p: float = float(rp.get("lit", 0.25))
	if lit_p <= 1.01:
		lit_p *= 100.0

	# Top State Card: Flag + KPIs + Traits
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	root.add_child(top_card)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	top_card.add_child(tvb)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	tvb.add_child(thb)

	if owner != "" and sim.countries.has(owner):
		var fb := FlagBadge.new(owner, Vector2(39.0, 26.0))
		fb.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				ui_root.open_country_panel(owner)
		)
		TooltipBinder.bind_entity(fb, ui_root.tooltip_overlay, "country", owner)
		thb.add_child(fb)

	var metrics_hb := HBoxContainer.new()
	metrics_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metrics_hb.add_theme_constant_override("separation", 10)
	thb.add_child(metrics_hb)
	metrics_hb.add_child(UIComponents.make_kpi_metric(vtheme, "coin", Vic3Theme.money(rgdp), Vic3Theme.BRASS_BRIGHT, ui_root.tooltip_overlay, "tip:region:" + region_id))
	metrics_hb.add_child(UIComponents.make_kpi_metric(vtheme, "people", Vic3Theme.pop_str(pop_m), Vic3Theme.TEXT_TITLE, ui_root.tooltip_overlay, "concept:professions"))
	metrics_hb.add_child(UIComponents.make_kpi_metric(vtheme, "book", "%.0f%%" % lit_p, Vic3Theme.BLUE, ui_root.tooltip_overlay, "tip:lit"))
	metrics_hb.add_child(UIComponents.make_kpi_metric(vtheme, "rail", "接入 %d%%" % mapi, Vic3Theme.RED if is_iso_top else (Vic3Theme.GREEN if mapi >= 90 else Vic3Theme.AMBER), ui_root.tooltip_overlay, "concept:mapi"))

	if is_mine:
		var is_cap: bool = (region_id == sim.capital_region())
		var is_mkt_cap: bool = (sim.has_method("market_capital_region") and region_id == sim.market_capital_region())

		var act_hb := HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 6)
		tvb.add_child(act_hb)

		var pros_btn := Button.new()
		pros_btn.text = "地质勘探"
		pros_btn.theme_type_variation = "CompactPillButton"
		pros_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pros_btn.custom_minimum_size = Vector2(0.0, 24.0)
		pros_btn.pressed.connect(func():
			if sim.prospect_region(region_id):
				main_ref.notify("已完成 %s 地质勘探！" % str(rmeta.get("name", region_id)))
				open(region_id, false)
			else:
				main_ref.notify(sim.last_error)
		)
		TooltipBinder.bind_custom(pros_btn, ui_root.tooltip_overlay, "地质勘探", "在本州探查尚未发掘的煤、铁、金或石油矿脉。")
		act_hb.add_child(pros_btn)

		var cap_chk: Dictionary = sim.can_move_capital(region_id) if sim.has_method("can_move_capital") else {"ok": false, "reason": ""}
		var cap_btn := Button.new()
		cap_btn.name = "MoveCapitalBtn"
		cap_btn.text = "★ 当前首都" if is_cap else "迁都至此"
		cap_btn.theme_type_variation = "CompactPillActive" if is_cap else "CompactPillButton"
		cap_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cap_btn.custom_minimum_size = Vector2(0.0, 24.0)
		cap_btn.disabled = is_cap or not bool(cap_chk.get("ok", false))
		cap_btn.pressed.connect(func():
			main_ref._dispatch_action("move_capital", [region_id])
			open(region_id, false)
		)
		TooltipBinder.bind_custom(cap_btn, ui_root.tooltip_overlay, "迁移国家首都", str(cap_chk.get("reason", "将国家政治首都迁至本州。")))
		act_hb.add_child(cap_btn)

		var mkt_chk: Dictionary = sim.can_move_market_capital(region_id) if sim.has_method("can_move_market_capital") else {"ok": false, "reason": ""}
		var mkt_btn := Button.new()
		mkt_btn.name = "MoveMarketCapitalBtn"
		mkt_btn.text = "⚓ 市场中心" if is_mkt_cap else "迁市场中心"
		mkt_btn.theme_type_variation = "CompactPillActive" if is_mkt_cap else "CompactPillButton"
		mkt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mkt_btn.custom_minimum_size = Vector2(0.0, 24.0)
		mkt_btn.disabled = is_mkt_cap or not bool(mkt_chk.get("ok", false))
		mkt_btn.pressed.connect(func():
			main_ref._dispatch_action("move_market_capital", [region_id])
			open(region_id, false)
		)
		TooltipBinder.bind_custom(mkt_btn, ui_root.tooltip_overlay, "迁移国家市场中心", str(mkt_chk.get("reason", "将国家市场交易所与物流枢纽迁至本州。")))
		act_hb.add_child(mkt_btn)

	# State Traits & Status Row
	var tr_flow := HFlowContainer.new()
	tr_flow.add_theme_constant_override("h_separation", 4)
	tr_flow.add_theme_constant_override("v_separation", 3)
	tvb.add_child(tr_flow)
	if is_mine:
		if region_id == sim.capital_region():
			tr_flow.add_child(UIComponents.make_badge("★ 国家首都", Vic3Theme.BRASS_BRIGHT, true, 10))
		if sim.has_method("market_capital_region") and region_id == sim.market_capital_region():
			tr_flow.add_child(UIComponents.make_badge("⚓ 国家市场中心", Vic3Theme.BLUE, true, 10))
		var conn_mode: String = str(sim.market_connection_mode.get(region_id, "isolated" if is_iso_top else "land")) if sim.get("market_connection_mode") is Dictionary else ("isolated" if is_iso_top else "land")
		var mkt_cap_nm: String = str(sim.regions_meta.get(sim.market_capital_region(), {}).get("name", "")) if sim.has_method("market_capital_region") else ""
		if is_iso_top or conn_mode == "isolated":
			var iso_bdg := UIComponents.make_badge("⚠ 无法到达市场中心 · 接入 0%", Vic3Theme.RED, true, 10)
			TooltipBinder.bind_custom(iso_bdg, ui_root.tooltip_overlay, "孤立地块（接入度 0%）", "本州与当前市场中心【%s】既无陆路连通，也无有效沿海港口/船队航线连接，无法接入全国市场！请修建港口并确保市场中心板块有港口与运输船队，或迁移市场中心。" % mkt_cap_nm)
			tr_flow.add_child(iso_bdg)
		elif conn_mode == "sea":
			var sea_bdg := UIComponents.make_badge("⛵ 海运连通 · %d%%" % mapi, Vic3Theme.BLUE, false, 10)
			TooltipBinder.bind_custom(sea_bdg, ui_root.tooltip_overlay, "海运市场航线", "本州经由沿海港口与远洋船队接驳国家市场中心【%s】。" % mkt_cap_nm)
			tr_flow.add_child(sea_bdg)
		elif conn_mode == "land":
			var land_bdg := UIComponents.make_badge("🛤 陆路直通 · %d%%" % mapi, Vic3Theme.GREEN, false, 10)
			TooltipBinder.bind_custom(land_bdg, ui_root.tooltip_overlay, "陆路市场直通", "本州与国家市场中心【%s】陆路相连。" % mkt_cap_nm)
			tr_flow.add_child(land_bdg)
	if bool(rmeta.get("is_treaty_port", false)):
		var tp_host_s: String = str(rmeta.get("treaty_port_host", ""))
		var tp_tip: String = "独立通商条约港飞地，可绕过 %s 的关税壁垒并免税渗透其市场。" % (sim.country_name(tp_host_s) if tp_host_s != "" else "周边国家")
		var tp_badge := UIComponents.make_badge("⚓ 条约港飞地", Vic3Theme.BRASS_BRIGHT, false, 10)
		TooltipBinder.bind_custom(tp_badge, ui_root.tooltip_overlay, "条约港飞地", tp_tip)
		tr_flow.add_child(tp_badge)
	if is_mine:
		tr_flow.add_child(UIComponents.make_badge("周利 %s" % Vic3Theme.money(rprof, true), Vic3Theme.GREEN if rprof >= 0.0 else Vic3Theme.RED, false, 10))
		if sim.colonial_states.has(region_id):
			var c_prog: float = float(sim.colonial_states.get(region_id, 0.0))
			tr_flow.add_child(UIComponents.make_badge("整合中 %.0f%%" % c_prog, Vic3Theme.AMBER, false, 10))
	for tid in Data.region_state_traits(rmeta, region_id):
		var tr_spec: Dictionary = Data.STATE_TRAITS.get(tid, {})
		if not tr_spec.is_empty():
			var b_pos: bool = bool(tr_spec.get("positive", true))
			var bdg := UIComponents.make_badge(("✦ " if b_pos else "▲ ") + str(tr_spec.get("name", tid)), Vic3Theme.GREEN if b_pos else Vic3Theme.AMBER, false, 10)
			TooltipBinder.bind_custom(bdg, ui_root.tooltip_overlay, str(tr_spec.get("name", tid)), str(tr_spec.get("desc", "")), "州域地理特质")
			tr_flow.add_child(bdg)

	# 4 V3 Tabs
	var bld_tab_lbl := "海外拓殖" if is_dec else ("境外直投" if not is_mine else "产业建筑")
	var tabs := UIComponents.make_tab_strip([
		{"id": "buildings", "label": bld_tab_lbl},
		{"id": "overview", "label": "概览与政令"},
		{"id": "pops", "label": "人口与文化"},
		{"id": "market", "label": "地方市场"},
	], active_tab, func(tid: String):
		active_tab = tid
		if tid != "buildings":
			new_bld_picker_open = false
		open(region_id, false)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"buildings":
			_fill_buildings_tab(root, owner, is_mine, is_dec)
		"overview":
			_fill_overview_tab(root, owner, is_mine)
		"pops":
			_fill_pops_tab(root, owner)
		"market":
			_fill_market_tab(root)
	return root


func _building_capacity_state(sim, rid: String, rmeta: Dictionary, bid: String) -> Dictionary:
	var dep_key: String = sim.deposit_key_for_building(bid) if sim.has_method("deposit_key_for_building") else ""
	if dep_key != "":
		var dep_cap: int = int(sim.effective_deposit_cap(rid, dep_key))
		var dep_used: int = int(sim.used_deposit_levels(rid, dep_key))
		return {"has_cap": true, "used": dep_used, "max": dep_cap, "full": dep_cap <= 0 or dep_used >= dep_cap}
	if bid in Data.ARABLE_BUILDINGS:
		var existing_lv: int = int(sim.buildings.get(rid, {}).get(bid, 0))
		var suit_err: String = Data.crop_suitability_error(rmeta, bid, existing_lv)
		if suit_err != "":
			return {"has_cap": true, "used": 0, "max": 0, "full": true, "unsuitable": true, "reason": suit_err}
		var arable_cap: int = int(rmeta.get("arable_land", 25))
		var arable_used: int = int(sim.used_arable_levels(rid))
		return {"has_cap": true, "used": arable_used, "max": arable_cap, "full": arable_used >= arable_cap}
	return {"has_cap": false, "used": 0, "max": 0, "full": false}


func _fill_buildings_tab(parent: VBoxContainer, owner: String, is_mine: bool, is_dec: bool) -> void:
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})

	# Unincorporated Decentralized Frontier -> Whole-State Colonization Control
	if is_dec:
		var acc: Dictionary = DiplomacyEngine.state_colonization_access(sim, region_id)
		var sum_c: Dictionary = DiplomacyEngine.state_colony_summary(sim, region_id)
		var in_col: bool = not (sum_c.get("active_rids", []) as Array).is_empty()
		var ps_id: String = str(acc.get("parent_state", DiplomacyEngine.state_parent_id(sim, region_id)))
		var st_name: String = str(sum_c.get("state_name", acc.get("state_name", DiplomacyEngine.state_display_name(sim, ps_id, region_id))))
		var scope_parts: Array = Array(sum_c.get("active_rids", [])) if in_col else Array(acc.get("parts", []))
		if scope_parts.is_empty():
			scope_parts = [region_id]
		var parts_cnt: int = scope_parts.size()
		var m_tier: int = DiplomacyEngine.region_malaria_tier(sim, region_id)
		var m_lbl: String = "无疟疾风险" if m_tier == 0 else ("普通疟疾 (需奎宁)" if m_tier == 1 else "严重热带疟疾 (需抗疟预防)")
		var col_prog: float = float(sum_c.get("progress", 0.0)) if in_col else 0.0
		var ten_v: float = float(sum_c.get("max_tension", sim.colonial_tension.get(region_id, 0.0)))
		var sr_id: String = str(acc.get("sr", Data.strategic_region_for(rmeta)))
		var sr_name: String = str(acc.get("sr_name", Data.strategic_region_name(sr_id)))
		var int_st: String = sim.interest_status(sr_id) if sim.has_method("interest_status") else "none"
		var int_lbl := "固有利益（永久激活）" if int_st == "native" else ("已激活利益" if int_st == "active" else (("激活中 (%d周)" % int(sim.declared_interests.get(sr_id, 0))) if int_st == "activating" else "未宣告利益（需前往宣告）"))
		var total_p: int = 0
		var imp_p: int = 0
		if in_col:
			total_p = int(sum_c.get("total_provinces", 0))
			for sp_v in scope_parts:
				var sp_rid: String = str(sp_v)
				imp_p += ProvinceAtlas.get_impassable_count(sp_rid) if ProvinceAtlas.has_region(sp_rid) else 0
		else:
			for sp_v in scope_parts:
				var sp_rid: String = str(sp_v)
				total_p += DiplomacyEngine.colony_province_count(sim.regions_meta.get(sp_rid, {}), sp_rid)
				imp_p += ProvinceAtlas.get_impassable_count(sp_rid) if ProvinceAtlas.has_region(sp_rid) else 0
		var claimed_p: int = int(sum_c.get("claimed_provinces", 0)) if in_col else 0
		var tile_prog: float = float(sum_c.get("tile_progress", 0.0)) if in_col else 0.0
		var paused_int: bool = bool(sum_c.get("paused_interest", false)) if in_col else false

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		parent.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		var scope_txt := "%s（整州 · 含 %d 处部落分域，一次发起全州推进）" % [st_name, parts_cnt] if parts_cnt > 1 else "%s（完整州域）" % st_name
		cv.add_child(UIComponents.make_flat_row(vtheme, "整州殖民范围", scope_txt, Vic3Theme.BRASS_BRIGHT, true))
		cv.add_child(UIComponents.make_flat_row(vtheme, "通达与殖民法案评估", str(acc.get("reason", "待核")) if bool(acc.get("ok", false)) else str(acc.get("reason", "未通达（需相邻/沿海与殖民法）")), Vic3Theme.GREEN if bool(acc.get("ok", false)) else Vic3Theme.RED, false))
		cv.add_child(UIComponents.make_flat_row(vtheme, "战略区域 · 利益状态", "%s · %s" % [sr_name, int_lbl], Vic3Theme.GREEN if (int_st == "native" or int_st == "active") else Vic3Theme.AMBER, true))
		cv.add_child(UIComponents.make_flat_row(vtheme, "热带防疫环境", m_lbl, Vic3Theme.GREEN if m_tier == 0 else Vic3Theme.AMBER, false))
		var imp_note: String = ("（另含 %d 块不可通行无人区）" % imp_p) if imp_p > 0 else ""
		var sub_txt := ("全境不可通行 (%d 无人区块)" % imp_p) if (total_p <= 0 and imp_p > 0) else (("已占 %d/%d 格 · 当前格 %.1f%%%s%s" % [claimed_p, total_p, tile_prog, " (利益未激活暂停)" if paused_int else "", imp_note]) if in_col else ("%d 个真实可通行省份%s" % [total_p, imp_note]))
		cv.add_child(UIComponents.make_flat_row(vtheme, "整州渐进拓殖进度", sub_txt, Vic3Theme.RED if (total_p <= 0 and imp_p > 0) else (Vic3Theme.BRASS_BRIGHT if in_col else Vic3Theme.TEXT_MUTED), true))
		cv.add_child(UIComponents.make_progress_row(vtheme, "全州总控制度", col_prog / 100.0, Vic3Theme.AMBER if paused_int else Vic3Theme.BRASS_BRIGHT, "%.1f%%" % col_prog, 22.0))
		cv.add_child(UIComponents.make_progress_row(vtheme, "本土部族对抗紧张", ten_v / 100.0, Vic3Theme.RED if ten_v >= 70.0 else Vic3Theme.AMBER, "%.1f%%" % ten_v, 22.0))

		if int_st == "none":
			var dec_btn := Button.new()
			dec_btn.name = "StateDeclareIntBtn"
			dec_btn.text = "宣告【%s】战略利益 (%d/%d)" % [sr_name, sim.declared_interests.size(), sim.max_declared_interests()]
			dec_btn.theme_type_variation = "TimberButton"
			dec_btn.custom_minimum_size = Vector2(0.0, 30.0)
			dec_btn.pressed.connect(func():
				main_ref.declare_interest(sr_id)
				open(region_id, false)
			)
			cv.add_child(dec_btn)

		var act_b := Button.new()
		if in_col:
			act_b.text = "撤回全州殖民据点"
			act_b.theme_type_variation = "DangerButton"
			act_b.pressed.connect(func():
				main_ref.abandon_colony(region_id)
				open(region_id, false)
			)
		else:
			if total_p <= 0:
				act_b.text = "全境不可通行（无法殖民）"
				act_b.theme_type_variation = "SecondaryButton"
				act_b.disabled = true
			else:
				act_b.text = ("派遣殖民远征队（整州 · %d处部落地）" % parts_cnt) if parts_cnt > 1 else "派遣殖民远征队（整州）"
				act_b.theme_type_variation = "PrimaryButton"
				act_b.pressed.connect(func():
					main_ref.start_colony(region_id)
					open(region_id, false)
				)
		act_b.custom_minimum_size = Vector2(0.0, 34.0)
		cv.add_child(act_b)
		return

	# Foreign Sovereign State -> Foreign Direct Investment (FDI)
	if not is_mine:
		var fdi_map: Dictionary = sim.foreign_investments.get(region_id, {}) if sim.foreign_investments is Dictionary else {}
		var has_ir: bool = (owner in sim.investment_rights) or (owner in Array(sim.power_bloc.get("members", [])))
		var hdr_c := PanelContainer.new()
		hdr_c.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		parent.add_child(hdr_c)
		var hcv := VBoxContainer.new()
		hcv.add_theme_constant_override("separation", 3)
		hdr_c.add_child(hcv)
		var fsum := 0
		for fk in fdi_map:
			fsum += int(fdi_map[fk])
		hcv.add_child(UIComponents.make_flat_row(vtheme, "外国管辖州 (%s) 权益" % sim.country_name(owner), "有投资权 ✓" if has_ir else "需先签署跨境投资协定", Vic3Theme.GREEN if has_ir else Vic3Theme.AMBER, false))
		hcv.add_child(UIComponents.make_flat_row(vtheme, "我方境外在持股", "×%d 级" % fsum, Vic3Theme.BRASS_BRIGHT, true))

		var sc_f := UIComponents.make_smooth_scroll()
		parent.add_child(sc_f)
		var vb_f := VBoxContainer.new()
		vb_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb_f.add_theme_constant_override("separation", 3)
		sc_f.add_child(vb_f)
		for fbid in ["rail", "textile", "coal", "iron", "tools", "steel", "farm", "cotton", "port"]:
			var fcap: Dictionary = _building_capacity_state(sim, region_id, rmeta, str(fbid))
			var flv: int = int(fdi_map.get(fbid, 0))
			if bool(fcap.has_cap) and int(fcap.max) <= 0 and flv <= 0:
				continue
			var fspec: Dictionary = Data.BUILDINGS.get(fbid, {})
			var frow := PanelContainer.new()
			frow.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, flv > 0))
			vb_f.add_child(frow)
			var fhb := HBoxContainer.new()
			fhb.add_theme_constant_override("separation", 6)
			frow.add_child(fhb)
			var btex_f: Texture2D = vtheme.building_texture(fbid, str(fspec.get("group", "")))
			if btex_f != null:
				var ftr := TextureRect.new()
				ftr.texture = btex_f
				ftr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ftr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				ftr.custom_minimum_size = Vector2(26.0, 26.0)
				fhb.add_child(ftr)
			var flbl := Label.new()
			flbl.text = "%s (我方持股 ×%d)" % [str(fspec.get("name", fbid)), flv]
			flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fhb.add_child(flbl)
			var cap_fb: String = str(fbid)
			var fbtn := Button.new()
			fbtn.text = "+ 直投 (%s)" % Vic3Theme.money(float(fspec.get("cost", 12000)))
			fbtn.theme_type_variation = "CompactPillButton"
			fbtn.custom_minimum_size = Vector2(96.0, 24.0)
			fbtn.pressed.connect(func():
				main_ref.modal_foreign_invest(owner, region_id, cap_fb)
				open(region_id, false)
			)
			fhb.add_child(fbtn)
		return

	# Own State -> Collect Built/Queued vs Unbuilt Eligible Buildings
	var rb: Dictionary = sim.buildings.get(region_id, {})
	var all_built: Array = []
	var all_unbuilt: Array = []
	for bid_v in Data.BUILDINGS.keys():
		var bid: String = str(bid_v)
		var bspec: Dictionary = Data.BUILDINGS[bid]
		var lv: int = int(rb.get(bid, 0))
		var qd: int = int(sim.queued_building_count(region_id, bid))
		var req_t: String = str(bspec.get("tech", ""))
		var unlocked: bool = (req_t == "" or req_t in sim.completed_tech)
		var ustate: String = str(bspec.get("unique_state", ""))
		if ustate != "" and ustate != region_id and lv == 0 and qd == 0:
			continue
		if bool(bspec.get("auto_only", false)) and lv == 0 and qd == 0:
			continue
		if not Data.wonder_eligible(sim, bid, bspec, lv, qd):
			continue
		var cap_st: Dictionary = _building_capacity_state(sim, region_id, rmeta, bid)
		if lv == 0 and qd == 0:
			if unlocked and not bool(cap_st.full):
				all_unbuilt.append({"bid": bid, "spec": bspec, "lv": 0, "qd": 0, "unlocked": true, "cap": cap_st})
		else:
			all_built.append({"bid": bid, "spec": bspec, "lv": lv, "qd": qd, "unlocked": unlocked, "cap": cap_st})

	if new_bld_picker_open:
		_fill_new_building_picker(parent, all_unbuilt)
		return

	# Normal View: Search + View Toggle + Category Filter + Grid/List (Built/Queued ONLY + Equal-sized "+" Tile!)
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 5)
	parent.add_child(ctrl_row)

	var s_input := LineEdit.new()
	s_input.name = "StateBldSearch"
	s_input.placeholder_text = "搜索已建建筑..."
	s_input.text = search_query
	s_input.clear_button_enabled = true
	s_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_input.text_changed.connect(func(nt: String):
		search_query = nt
		open(region_id, false)
	)
	ctrl_row.add_child(s_input)

	var view_btn := Button.new()
	view_btn.text = "列表" if grid_mode else "方砖"
	view_btn.theme_type_variation = "CompactPillButton"
	view_btn.custom_minimum_size = Vector2(52.0, 26.0)
	view_btn.pressed.connect(func():
		grid_mode = not grid_mode
		open(region_id, false)
	)
	TooltipBinder.bind_custom(view_btn, ui_root.tooltip_overlay, "切换网格 / 列表视图", "在维多利亚 3 油画方砖网格与紧凑表格列表间切换。")
	ctrl_row.add_child(view_btn)

	var filt_bar := HBoxContainer.new()
	filt_bar.add_theme_constant_override("separation", 4)
	parent.add_child(filt_bar)
	for f_spec in [["all", "全部已建"], ["工业", "工业"], ["农业", "农业"], ["基建", "基建"]]:
		var fid: String = str(f_spec[0])
		var act: bool = (fid == bld_filter) or (fid == "all" and bld_filter == "built")
		var fb := Button.new()
		fb.text = str(f_spec[1])
		fb.theme_type_variation = "CompactPillActive" if act else "CompactPillButton"
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0.0, 24.0)
		fb.add_theme_font_size_override("font_size", 11)
		var cap_f: String = fid
		fb.pressed.connect(func():
			bld_filter = cap_f
			open(region_id, false)
		)
		filt_bar.add_child(fb)

	var scroll := UIComponents.make_smooth_scroll()
	parent.add_child(scroll)
	var list_root := VBoxContainer.new()
	list_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_root.add_theme_constant_override("separation", 6)
	scroll.add_child(list_root)

	var q_lower: String = search_query.strip_edges().to_lower()
	var items: Array = []
	for it_b in all_built:
		var bid_b: String = str(it_b.bid)
		var bspec_b: Dictionary = it_b.spec
		if bld_filter in ["工业", "农业", "基建"] and str(bspec_b.get("group", "")) != bld_filter:
			continue
		var bname_b: String = str(bspec_b.get("name", bid_b))
		if q_lower != "" and not bname_b.to_lower().contains(q_lower) and not bid_b.to_lower().contains(q_lower):
			continue
		items.append(it_b)

	var unbuilt_filtered_cnt := 0
	for it_u in all_unbuilt:
		var bspec_u: Dictionary = it_u.spec
		if bld_filter in ["工业", "农业", "基建"] and str(bspec_u.get("group", "")) != bld_filter:
			continue
		var bname_u: String = str(bspec_u.get("name", str(it_u.bid)))
		if q_lower != "" and not bname_u.to_lower().contains(q_lower) and not str(it_u.bid).to_lower().contains(q_lower):
			continue
		unbuilt_filtered_cnt += 1

	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.lv) * 10 + int(a.qd)
		var sb: int = int(b.lv) * 10 + int(b.qd)
		if sa != sb:
			return sa > sb
		return str(a.spec.get("name", "")) < str(b.spec.get("name", ""))
	)

	var on_open_picker := func():
		new_bld_picker_open = true
		picker_filter = bld_filter if (bld_filter in ["工业", "农业", "基建"]) else "all"
		picker_search = search_query
		open(region_id, false)

	if grid_mode:
		var vp_w: float = float(ui_root.get_viewport_rect().size.x) if ui_root != null else 1600.0
		var inner_w: float = clampf(vp_w * 0.30, 440.0, 560.0) - 42.0
		var grid := GridContainer.new()
		grid.name = "StateBuildingsGrid"
		grid.columns = 4 if inner_w >= 452.0 else 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		list_root.add_child(grid)
		for it_v in items:
			var it: Dictionary = it_v
			var bid: String = str(it.bid)
			var bspec: Dictionary = it.spec
			var lv: int = int(it.lv)
			var qd: int = int(it.qd)
			var prof: float = float(sim.building_profits.get(region_id, {}).get(bid, 0.0)) if lv > 0 else 0.0
			var eff: float = float(sim.building_efficiencies.get(region_id, {}).get(bid, 1.0)) if lv > 0 else 0.0
			var prof_s: String = Vic3Theme.money(prof, true) if lv > 0 else ""
			var prof_c: Color = Vic3Theme.GREEN if prof >= 0.0 else Vic3Theme.RED
			var cap_bid: String = bid
			var can_b: bool = bool(it.unlocked) and not bool(it.cap.full)
			var is_mon: bool = bool(bspec.get("monument", false))
			var sub_chk: Dictionary = sim.can_subsidize_building(region_id, bid) if (lv > 0 and not is_mon) else {}
			var sub_on: bool = (lv > 0 and not is_mon and sim.is_building_subsidized(region_id, bid))
			var sub_ok: bool = (lv > 0 and not is_mon and bool(sub_chk.get("ok", false)))
			var sub_rsn: String = str(sub_chk.get("reason", "")) if (lv > 0 and not is_mon and not sub_ok) else ""
			var tile := UIComponents.make_building_tile(
				vtheme, bid, str(bspec.get("name", bid)), str(bspec.get("group", "")),
				lv, qd, prof_s, prof_c, eff,
				can_b, lv > 0 or qd > 0,
				func():
					main_ref.build_in_region(region_id, cap_bid)
					open(region_id, false),
				func():
					if lv > 0:
						main_ref.modal_demolish(region_id, cap_bid)
					else:
						main_ref.modal_cancel_queue(region_id, cap_bid)
					open(region_id, false),
				func(): _open_building_sub_inspector(cap_bid),
				ui_root.tooltip_overlay, "tip:bld:%s:%s" % [region_id, bid],
				sub_on, sub_ok, sub_rsn,
				func():
					main_ref.modal_toggle_subsidy(region_id, cap_bid)
					open(region_id, false)
			)
			grid.add_child(tile)
		# Equal-sized "+" placeholder tile hiding all unbuilt (Lv.0) buildings!
		if all_unbuilt.size() > 0:
			var add_sub: String = ("匹配 %d 种未建" % unbuilt_filtered_cnt) if (q_lower != "" and unbuilt_filtered_cnt > 0) else ("%d 种未建可造" % (unbuilt_filtered_cnt if unbuilt_filtered_cnt > 0 else all_unbuilt.size()))
			var add_tile := UIComponents.make_add_building_tile(
				vtheme,
				unbuilt_filtered_cnt if unbuilt_filtered_cnt > 0 else all_unbuilt.size(),
				on_open_picker,
				ui_root.tooltip_overlay,
				add_sub
			)
			grid.add_child(add_tile)
		if items.is_empty() and all_unbuilt.is_empty():
			list_root.add_child(UIComponents.make_empty_state(
				vtheme, "construction", "当前筛选条件下无建筑",
				"请清空搜索框或切换「全部已建 / 工业 / 农业 / 基建」查看产业。",
				"显示全部建筑",
				func():
					bld_filter = "all"
					search_query = ""
					open(region_id, false)
			))
	else:
		var idx := 0
		for it_v in items:
			var it: Dictionary = it_v
			var bid: String = str(it.bid)
			var bspec: Dictionary = it.spec
			var lv: int = int(it.lv)
			var qd: int = int(it.qd)
			var prof: float = float(sim.building_profits.get(region_id, {}).get(bid, 0.0)) if lv > 0 else 0.0
			var row_pnl := PanelContainer.new()
			row_pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(idx % 2 == 1, false))
			TooltipBinder.bind(row_pnl, ui_root.tooltip_overlay, "tip:bld:%s:%s" % [region_id, bid])
			list_root.add_child(row_pnl)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			row_pnl.add_child(hb)

			var cap_bid: String = bid
			var nm_btn := Button.new()
			nm_btn.text = str(bspec.get("name", bid))
			nm_btn.theme_type_variation = "GhostButton"
			nm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			nm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm_btn.pressed.connect(func(): _open_building_sub_inspector(cap_bid))
			hb.add_child(nm_btn)

			var pr_lbl := Label.new()
			var loss_wk: int = sim.building_loss_streak(region_id, bid) if (lv > 0 and sim.has_method("building_loss_streak")) else 0
			pr_lbl.text = ("%s · 亏%d/%d周" % [Vic3Theme.money(prof, true), loss_wk, sim.BUILDING_BANKRUPT_LOSS_WEEKS]) if loss_wk > 0 else (Vic3Theme.money(prof, true) if lv > 0 else "-")
			pr_lbl.add_theme_color_override("font_color", Vic3Theme.RED if loss_wk > 0 else (Vic3Theme.GREEN if prof >= 0.0 else Vic3Theme.RED))
			pr_lbl.add_theme_font_size_override("font_size", 11)
			pr_lbl.custom_minimum_size = Vector2(104.0 if loss_wk > 0 else 60.0, 0.0)
			pr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hb.add_child(pr_lbl)

			var lv_lbl := Label.new()
			lv_lbl.text = "Lv.%d%s" % [lv, (" +%d" % qd) if qd > 0 else ""]
			lv_lbl.custom_minimum_size = Vector2(52.0, 0.0)
			lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lv_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if lv > 0 else Vic3Theme.TEXT_MUTED)
			hb.add_child(lv_lbl)

			if lv > 0 and not bool(bspec.get("monument", false)):
				var schk_l: Dictionary = sim.can_subsidize_building(region_id, bid)
				var son_l: bool = sim.is_building_subsidized(region_id, bid)
				var sok_l: bool = bool(schk_l.get("ok", false))
				var sb_l := Button.new()
				sb_l.name = "SubListBtn_" + bid
				sb_l.text = "£"
				sb_l.theme_type_variation = "CompactPillActive" if son_l else "CompactPillButton"
				sb_l.custom_minimum_size = Vector2(24.0, 24.0)
				sb_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sb_l.disabled = not (sok_l or son_l)
				TooltipBinder.bind_custom(sb_l, ui_root.tooltip_overlay, "财政补贴中" if son_l else "开启财政补贴", "由国库兜底亏损维持开工率。" if (sok_l or son_l) else str(schk_l.get("reason", "")))
				sb_l.pressed.connect(func():
					main_ref.modal_toggle_subsidy(region_id, cap_bid)
					open(region_id, false)
				)
				hb.add_child(sb_l)

			if lv > 0 or qd > 0:
				var mb := Button.new()
				mb.text = "−"
				mb.theme_type_variation = "RoundNavButton"
				mb.custom_minimum_size = Vector2(26.0, 26.0)
				mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				mb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				mb.pressed.connect(func():
					if lv > 0:
						main_ref.modal_demolish(region_id, cap_bid)
					else:
						main_ref.modal_cancel_queue(region_id, cap_bid)
					open(region_id, false)
				)
				hb.add_child(mb)
			if bool(it.unlocked) and not bool(it.cap.full):
				var pb := Button.new()
				pb.text = "+"
				pb.theme_type_variation = "RoundNavButton"
				pb.modulate = Color(0.92, 1.12, 0.94, 1.0)
				pb.custom_minimum_size = Vector2(26.0, 26.0)
				pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				pb.pressed.connect(func():
					main_ref.build_in_region(region_id, cap_bid)
					open(region_id, false)
				)
				hb.add_child(pb)
			idx += 1
		if all_unbuilt.size() > 0:
			var add_list_b := Button.new()
			add_list_b.name = "AddNewBuildingListBtn"
			add_list_b.text = "＋ 建造新的无等级产业（当前 %d 种可新建）" % all_unbuilt.size()
			add_list_b.theme_type_variation = "TimberButton"
			add_list_b.custom_minimum_size = Vector2(0.0, 34.0)
			add_list_b.pressed.connect(on_open_picker)
			list_root.add_child(add_list_b)


func _estimate_new_building_margin(sim, bspec: Dictionary) -> float:
	var out_d: Dictionary = bspec.get("out", {})
	var in_d: Dictionary = bspec.get("input", {})
	if out_d.is_empty():
		return float(bspec.get("minting", 0.0))
	var rev := 0.0
	for gk in out_d:
		var gm: Dictionary = sim.goods.get(gk, {}) if sim.goods is Dictionary else {}
		rev += float(out_d[gk]) * float(gm.get("price", float(Data.GOODS.get(gk, {}).get("base", 20.0))))
	var cost := 0.0
	for gk_i in in_d:
		var gm_i: Dictionary = sim.goods.get(gk_i, {}) if sim.goods is Dictionary else {}
		cost += float(in_d[gk_i]) * float(gm_i.get("price", float(Data.GOODS.get(gk_i, {}).get("base", 20.0))))
	var wage_est: float = float(bspec.get("jobs", 3000)) * 0.015 * float(sim.region_labor_factor.get(region_id, 1.0))
	return rev - cost - wage_est


func _fill_new_building_picker(parent: VBoxContainer, all_unbuilt: Array) -> void:
	var sim = main_ref.sim
	var hdr_bar := HBoxContainer.new()
	hdr_bar.add_theme_constant_override("separation", 6)
	parent.add_child(hdr_bar)

	var back_btn := Button.new()
	back_btn.name = "BackToBuiltBtn"
	back_btn.text = "← 返回已建"
	back_btn.theme_type_variation = "TimberButton"
	back_btn.custom_minimum_size = Vector2(96.0, 26.0)
	back_btn.pressed.connect(func():
		new_bld_picker_open = false
		open(region_id, false)
	)
	hdr_bar.add_child(back_btn)

	var title_l := Label.new()
	title_l.text = "新建无等级产业（%d 种可造）" % all_unbuilt.size()
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.clip_text = true
	title_l.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	title_l.add_theme_font_override("font", vtheme.font("display"))
	title_l.add_theme_font_size_override("font_size", 13)
	hdr_bar.add_child(title_l)

	var p_search := LineEdit.new()
	p_search.name = "NewBldPickerSearch"
	p_search.placeholder_text = "搜索未建产业..."
	p_search.text = picker_search
	p_search.clear_button_enabled = true
	p_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_search.custom_minimum_size = Vector2(0.0, 26.0)
	p_search.text_changed.connect(func(nt: String):
		picker_search = nt
		open(region_id, false)
	)
	parent.add_child(p_search)

	var filt_row := HBoxContainer.new()
	filt_row.add_theme_constant_override("separation", 4)
	parent.add_child(filt_row)
	for f_spec in [["all", "全部未建"], ["工业", "工业"], ["农业", "农业"], ["基建", "基建"], ["奇观", "奇观"]]:
		var fid: String = str(f_spec[0])
		var act: bool = (fid == picker_filter)
		var fb := Button.new()
		fb.text = str(f_spec[1])
		fb.theme_type_variation = "CompactPillActive" if act else "CompactPillButton"
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0.0, 24.0)
		fb.add_theme_font_size_override("font_size", 11)
		var cap_pf: String = fid
		fb.pressed.connect(func():
			picker_filter = cap_pf
			open(region_id, false)
		)
		filt_row.add_child(fb)

	var q_p: String = picker_search.strip_edges().to_lower()
	var filtered: Array = []
	for it_u in all_unbuilt:
		var bid_u: String = str(it_u.bid)
		var sp_u: Dictionary = it_u.spec
		if picker_filter != "all" and str(sp_u.get("group", "")) != picker_filter:
			continue
		var bnm_u: String = str(sp_u.get("name", bid_u))
		if q_p != "" and not bnm_u.to_lower().contains(q_p) and not bid_u.to_lower().contains(q_p):
			continue
		var item_copy: Dictionary = it_u.duplicate()
		item_copy["est_prof"] = _estimate_new_building_margin(sim, sp_u)
		filtered.append(item_copy)

	var grp_rank := {"工业": 0, "农业": 1, "基建": 2, "奇观": 3}
	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga: int = int(grp_rank.get(str(a.spec.get("group", "")), 9))
		var gb: int = int(grp_rank.get(str(b.spec.get("group", "")), 9))
		if ga != gb:
			return ga < gb
		return float(a.get("est_prof", 0.0)) > float(b.get("est_prof", 0.0))
	)

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	if filtered.is_empty():
		sc.add_child(UIComponents.make_empty_state(
			vtheme, "construction", "当前分类下无可新建产业",
			"该分类下的产业可能均已建造、或受耕地/矿脉上限及前置科技限制。",
			"查看全部未建",
			func():
				picker_filter = "all"
				picker_search = ""
				open(region_id, false)
		))
		return

	var grid := GridContainer.new()
	grid.name = "NewBuildingCatalogGrid"
	grid.columns = 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(grid)

	for it_f in filtered:
		var bid: String = str(it_f.bid)
		var bspec: Dictionary = it_f.spec
		var cap_st: Dictionary = it_f.cap
		var est_p: float = float(it_f.get("est_prof", 0.0))
		var is_pub: bool = (bspec.get("out", {}) as Dictionary).is_empty() and float(bspec.get("minting", 0.0)) <= 0.0

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
		TooltipBinder.bind(card, ui_root.tooltip_overlay, "tip:bld:%s:%s" % [region_id, bid])
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top_h := HBoxContainer.new()
		top_h.add_theme_constant_override("separation", 8)
		cv.add_child(top_h)

		var tex: Texture2D = vtheme.building_texture(bid, str(bspec.get("group", "")))
		if tex != null:
			var icon_r := TextureRect.new()
			icon_r.texture = tex
			icon_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon_r.custom_minimum_size = Vector2(44.0, 44.0)
			top_h.add_child(icon_r)

		var meta_v := VBoxContainer.new()
		meta_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_v.add_theme_constant_override("separation", 2)
		top_h.add_child(meta_v)

		var nm_row := HBoxContainer.new()
		nm_row.add_theme_constant_override("separation", 4)
		meta_v.add_child(nm_row)
		var nm_l := Label.new()
		nm_l.text = str(bspec.get("name", bid))
		nm_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_l.clip_text = true
		nm_l.add_theme_font_override("font", vtheme.font("display"))
		nm_l.add_theme_font_size_override("font_size", 12)
		nm_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		nm_row.add_child(nm_l)
		nm_row.add_child(UIComponents.make_badge(str(bspec.get("group", "")), Vic3Theme.CONCEPT_GOLD, false, 9))

		var sub_l := Label.new()
		var cap_txt: String = (" · 额 %d/%d" % [int(cap_st.used), int(cap_st.max)]) if bool(cap_st.has_cap) else ""
		sub_l.text = "%s · %d周 · %d岗%s" % [Vic3Theme.money(float(bspec.get("cost", 4000))), int(bspec.get("weeks", 16)), int(bspec.get("jobs", 3000)), cap_txt]
		sub_l.add_theme_font_size_override("font_size", 10)
		sub_l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		meta_v.add_child(sub_l)

		var io_parts: Array[String] = []
		var in_m: Dictionary = bspec.get("input", {})
		var out_m: Dictionary = bspec.get("out", {})
		if not in_m.is_empty():
			var ins: Array[String] = []
			for ik in in_m:
				ins.append("%s%.0f" % [str(Data.GOODS.get(ik, {}).get("name", ik)), float(in_m[ik])])
			io_parts.append("耗:" + "/".join(ins))
		if not out_m.is_empty():
			var outs: Array[String] = []
			for ok in out_m:
				outs.append("%s%.0f" % [str(Data.GOODS.get(ok, {}).get("name", ok)), float(out_m[ok])])
			io_parts.append("产:" + "/".join(outs))
		elif float(bspec.get("minting", 0.0)) > 0.0:
			io_parts.append("铸币 +£%.0f/周" % float(bspec.get("minting", 0.0)))
		else:
			io_parts.append(str(bspec.get("desc", "")).left(24))
		var io_l := Label.new()
		io_l.text = " → ".join(io_parts)
		io_l.clip_text = true
		io_l.add_theme_font_size_override("font_size", 10)
		io_l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		cv.add_child(io_l)

		var foot_h := HBoxContainer.new()
		foot_h.add_theme_constant_override("separation", 6)
		cv.add_child(foot_h)

		var prof_lbl := Label.new()
		if is_pub:
			prof_lbl.text = "公共/战略设施"
			prof_lbl.add_theme_color_override("font_color", Vic3Theme.BLUE)
		else:
			prof_lbl.text = "预计周利 %s" % Vic3Theme.money(est_p, true)
			prof_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if est_p >= 0.0 else Vic3Theme.RED)
		prof_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prof_lbl.add_theme_font_size_override("font_size", 10)
		foot_h.add_child(prof_lbl)

		var cap_bid: String = bid
		var build_b := Button.new()
		build_b.name = "PickBuildBtn_" + bid
		build_b.text = "＋ 建造"
		build_b.theme_type_variation = "PrimaryButton"
		build_b.custom_minimum_size = Vector2(74.0, 24.0)
		build_b.add_theme_font_size_override("font_size", 11)
		build_b.pressed.connect(func():
			main_ref.build_in_region(region_id, cap_bid)
			new_bld_picker_open = false
			open(region_id, false)
		)
		foot_h.add_child(build_b)


func _open_building_sub_inspector(bid: String) -> void:
	var sim = main_ref.sim
	var bspec: Dictionary = Data.BUILDINGS.get(bid, {})
	if bspec.is_empty():
		return
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var lv: int = int(sim.buildings.get(region_id, {}).get(bid, 0))
	var plv: int = int(sim.private_levels.get(region_id, {}).get(bid, 0))
	var qd: int = int(sim.queued_building_count(region_id, bid))
	var is_mine: bool = (str(sim.owners.get(region_id, "")) == sim.player)
	var cur_pm: String = str(sim.production_methods.get(region_id, {}).get(bid, "basic"))
	var pm_info: Dictionary = Data.sector_pm_info(bid, cur_pm)
	var in_mult: float = float(pm_info.get("in_mult", 1.0))
	var out_mult: float = float(pm_info.get("out_mult", 1.0))
	var eos_b: float = (float(sim.economy_of_scale_mult(maxi(1, lv))) - 1.0) * 100.0 if sim.has_method("economy_of_scale_mult") else 0.0

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	var sc := UIComponents.make_smooth_scroll()
	body.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	var desc_l := Label.new()
	desc_l.text = str(bspec.get("desc", ""))
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	desc_l.add_theme_font_size_override("font_size", 11)
	vb.add_child(desc_l)

	# Ownership Breakdown (State vs Private vs Foreign Capital)
	var f_tot := 0
	var fc_map: Dictionary = sim.foreign_capital.get(region_id, {}).get(bid, {}) if sim.foreign_capital is Dictionary else {}
	for fk in fc_map:
		f_tot += int(fc_map[fk])
	var st_own: int = maxi(0, lv - plv - f_tot)
	var non_st: int = maxi(0, lv - st_own)

	vb.add_child(UIComponents.make_flat_row(vtheme, "规模与产权", "Lv.%d (官%d / 私%d / 外%d)" % [lv, st_own, plv, f_tot], Vic3Theme.BRASS_BRIGHT, false))
	var eff: float = float(sim.building_efficiencies.get(region_id, {}).get(bid, 1.0)) if lv > 0 else 0.0
	var prof: float = float(sim.building_profits.get(region_id, {}).get(bid, 0.0)) if lv > 0 else 0.0
	vb.add_child(UIComponents.make_flat_row(vtheme, "产能 / 周利润 / 规模", "%d%% · %s · 吞吐+%.0f%%" % [int(round(eff * 100.0)), Vic3Theme.money(prof, true), eos_b], Vic3Theme.GREEN if prof >= 0.0 else Vic3Theme.RED, true, ui_root.tooltip_overlay, "concept:building_va"))

	# Goods I/O Strip (including PM extras; _method_inputs/_method_output already apply in_mult/out_mult!)
	var in_d: Dictionary = sim._method_inputs(region_id, bid) if sim.has_method("_method_inputs") else Dictionary(bspec.get("input", {}))
	var out_d: Dictionary = sim._method_output(region_id, bid) if sim.has_method("_method_output") else Dictionary(bspec.get("out", {}))
	if not in_d.is_empty() or not out_d.is_empty():
		vb.add_child(UIComponents.make_section_header(vtheme, "每级投入与产出 (按现行工艺)"))
		vb.add_child(UIComponents.make_good_io_strip(vtheme, in_d, out_d, 1.0, 1.0, ui_root.tooltip_overlay))

	if is_mine:
		if qd > 0:
			var cq_b := Button.new()
			cq_b.text = "撤回 1 项排队施工 (在建 +%d · 退还80%%)" % qd
			cq_b.custom_minimum_size = Vector2(0.0, 28.0)
			cq_b.pressed.connect(func():
				main_ref.modal_cancel_queue(region_id, bid)
				_open_building_sub_inspector(bid)
				open(region_id, false)
			)
			vb.add_child(cq_b)

		var refit_q: Dictionary = sim.queued_refit_project(region_id, bid) if sim.has_method("queued_refit_project") else {}
		var refit_target: String = str(refit_q.get("target_pm", ""))
		vb.add_child(UIComponents.make_section_header(vtheme, "生产方式与产线改装（仅显示已解锁）"))
		if not refit_q.is_empty():
			var r_pct: int = int(round(clampf(float(refit_q.get("cp_done", 0.0)) / maxf(1.0, float(refit_q.get("cp_cost", 1.0))), 0.0, 1.0) * 100.0))
			var r_tname: String = str(Data.sector_pm_info(bid, refit_target).get("name", refit_target))
			var r_row := HBoxContainer.new()
			r_row.add_theme_constant_override("separation", 6)
			vb.add_child(r_row)
			var r_lbl := Label.new()
			r_lbl.text = "⚙ 改装队列中 → %s (%d%% · 约%d周)" % [r_tname, r_pct, int(refit_q.get("weeks", 1))]
			r_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_lbl.add_theme_font_size_override("font_size", 11)
			r_lbl.add_theme_color_override("font_color", Vic3Theme.AMBER)
			r_row.add_child(r_lbl)
			var r_cancel := Button.new()
			r_cancel.text = "取消改装"
			r_cancel.theme_type_variation = "CompactPillButton"
			r_cancel.custom_minimum_size = Vector2(68.0, 22.0)
			r_cancel.pressed.connect(func():
				main_ref.modal_set_method(region_id, bid, cur_pm)
				_open_building_sub_inspector(bid)
				open(region_id, false)
			)
			r_row.add_child(r_cancel)
		for pm_id_v in ["basic", "steam", "electric", "assembly"]:
			var pm_id: String = str(pm_id_v)
			var sec_pm: Dictionary = Data.sector_pm_info(bid, pm_id)
			var pm_meta: Dictionary = Data.PRODUCTION_METHODS.get(pm_id, {})
			var req_t: String = str(sec_pm.get("tech", pm_meta.get("tech", "")))
			var is_cur: bool = (pm_id == cur_pm)
			var is_refit_t: bool = (pm_id == refit_target and not refit_q.is_empty())
			if not is_cur and not is_refit_t and req_t != "" and not (req_t in sim.completed_tech):
				continue
			var btn := Button.new()
			var pm_nm: String = str(sec_pm.get("name", pm_meta.get("name", pm_id)))
			if is_cur:
				btn.text = "✓ %s (现行 · 产出×%.2f · 投入×%.2f)" % [pm_nm, float(sec_pm.get("out_mult", 1.0)), float(sec_pm.get("in_mult", 1.0))]
			elif is_refit_t:
				var r_p2: int = int(round(clampf(float(refit_q.get("cp_done", 0.0)) / maxf(1.0, float(refit_q.get("cp_cost", 1.0))), 0.0, 1.0) * 100.0))
				btn.text = "⚙ 改装中 → %s (%d%% · 产出×%.2f · 投入×%.2f)" % [pm_nm, r_p2, float(sec_pm.get("out_mult", 1.0)), float(sec_pm.get("in_mult", 1.0))]
			elif lv > 0:
				var rw: int = sim.building_refit_weeks(region_id, bid, pm_id)
				var rc: float = Data.building_refit_cost(bid, lv, cur_pm, pm_id)
				var rc_s: String = (" · %s" % Vic3Theme.money(rc)) if rc > 0.0 else ""
				btn.text = "⚙ 改装 %s (~%d周%s · 产×%.2f/投×%.2f)" % [pm_nm, rw, rc_s, float(sec_pm.get("out_mult", 1.0)), float(sec_pm.get("in_mult", 1.0))]
			else:
				btn.text = "%s (产出×%.2f · 投入×%.2f)" % [pm_nm, float(sec_pm.get("out_mult", 1.0)), float(sec_pm.get("in_mult", 1.0))]
			btn.theme_type_variation = "ActiveButton" if (is_cur or is_refit_t) else ""
			btn.custom_minimum_size = Vector2(0.0, 28.0)
			TooltipBinder.bind_custom(btn, ui_root.tooltip_overlay, pm_nm, str(sec_pm.get("desc", "")) + ("\n进入建造队列执行「改装」，完工后自动切换生产方式。" if (lv > 0 and not is_cur) else ""))
			var cap_pm: String = pm_id
			btn.pressed.connect(func():
				main_ref.modal_set_method(region_id, bid, cap_pm)
				_open_building_sub_inspector(bid)
				open(region_id, false)
			)
			vb.add_child(btn)

		vb.add_child(UIComponents.make_section_header(vtheme, "补贴与产权变更"))
		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 5)
		vb.add_child(act_row)

		var sub_ok: bool = lv > 0 and bool(sim.can_subsidize_building(region_id, bid).get("ok", false))
		var sub_on: bool = sim.is_building_subsidized(region_id, bid)
		var sub_btn := Button.new()
		sub_btn.text = "取消补贴" if sub_on else "财政补贴"
		sub_btn.theme_type_variation = "ActiveButton" if sub_on else ""
		sub_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_btn.disabled = not sub_ok
		sub_btn.pressed.connect(func():
			main_ref.modal_toggle_subsidy(region_id, bid)
			_open_building_sub_inspector(bid)
		)
		act_row.add_child(sub_btn)

		if st_own > 0:
			var priv_btn := Button.new()
			priv_btn.text = "民营化售出"
			priv_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			priv_btn.pressed.connect(func():
				main_ref.modal_privatize(region_id, bid)
				_open_building_sub_inspector(bid)
			)
			act_row.add_child(priv_btn)

		if non_st > 0 and sim.active_law_in_group("economic_system") != "investment":
			var nat_row := HBoxContainer.new()
			nat_row.add_theme_constant_override("separation", 5)
			vb.add_child(nat_row)
			var nb1 := Button.new()
			nb1.text = "国有化赎买 (%s)" % Vic3Theme.money(float(bspec.get("cost", 0)) * 0.65)
			nb1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nb1.pressed.connect(func():
				main_ref.modal_nationalize(region_id, bid, true)
				_open_building_sub_inspector(bid)
			)
			nat_row.add_child(nb1)
			var nb2 := Button.new()
			nb2.text = "强制没收"
			nb2.theme_type_variation = "DangerButton"
			nb2.pressed.connect(func():
				main_ref.modal_nationalize(region_id, bid, false)
				_open_building_sub_inspector(bid)
			)
			nat_row.add_child(nb2)

	ui_root.drawer_host.open_sub_inspector("state_bld_" + bid, str(bspec.get("name", bid)), "投入产出 · 工艺与产权", body)


func _fill_overview_tab(parent: VBoxContainer, owner: String, is_mine: bool) -> void:
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	var l_sc := UIComponents.make_smooth_scroll()
	l_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(l_sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	l_sc.add_child(vb)

	var r_sc := UIComponents.make_smooth_scroll()
	r_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(r_sc)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 5)
	r_sc.add_child(rvb)

	# 1. Resource Deposits & Arable Land Caps (Left Column)
	vb.add_child(UIComponents.make_section_header(vtheme, "耕地与矿产资源上限"))
	var a_cap: int = int(rmeta.get("arable_land", 25))
	var a_used: int = int(sim.used_arable_levels(region_id))
	vb.add_child(UIComponents.make_progress_row(vtheme, "可耕地占用", clampf(float(a_used) / maxf(1.0, float(a_cap)), 0.0, 1.0), Vic3Theme.GREEN, "%d / %d" % [a_used, a_cap], 20.0))
	for dk in ["coal", "iron", "copper", "gold", "silver", "oil", "logging", "fishing"]:
		var dcap: int = int(sim.effective_deposit_cap(region_id, dk))
		if dcap > 0:
			var dused: int = int(sim.used_deposit_levels(region_id, dk))
			vb.add_child(UIComponents.make_progress_row(vtheme, sim.deposit_display_name(dk), clampf(float(dused) / float(dcap), 0.0, 1.0), Vic3Theme.BRASS_BRIGHT, "%d / %d" % [dused, dcap], 20.0))

	# 2. Core State Stats (Left Column)
	vb.add_child(UIComponents.make_section_header(vtheme, "社情、劳工与战损"))
	var home_s: String = sim.region_homelands_text(region_id, 4) if sim.has_method("region_homelands_text") else "-"
	vb.add_child(UIComponents.make_flat_row(vtheme, "文化本土 (Homeland)", home_s, Vic3Theme.BRASS_BRIGHT, false))
	var mig_sc: int = int(round(float(sim.region_migration_info(region_id).get("score", 0.0))))
	vb.add_child(UIComponents.make_flat_row(vtheme, "移民吸引力", "%+d" % mig_sc, Vic3Theme.GREEN if mig_sc >= 20 else Vic3Theme.TEXT_BODY, true))
	var lab_f: float = float(sim.region_labor_factor.get(region_id, 1.0))
	var lab_lbl: String = "紧缺涨薪" if lab_f > 1.12 else ("过剩压薪" if lab_f < 0.90 else "均衡")
	vb.add_child(UIComponents.make_flat_row(vtheme, "劳动力供需", "%s ×%.2f" % [lab_lbl, lab_f], Vic3Theme.AMBER if lab_f > 1.12 else Vic3Theme.TEXT_BODY, false))
	var dev: int = int(round(float(sim.region_devastation.get(region_id, 0.0))))
	vb.add_child(UIComponents.make_flat_row(vtheme, "战火损毁度", "%d%%" % dev, Vic3Theme.RED if dev > 0 else Vic3Theme.GREEN, true))

	if is_mine:
		var cap_nm_o: String = str(sim.regions_meta.get(sim.capital_region(), {}).get("name", ""))
		var mkt_nm_o: String = str(sim.regions_meta.get(sim.market_capital_region(), {}).get("name", "")) if sim.has_method("market_capital_region") else cap_nm_o
		var conn_lbl_o: String = sim.market_connection_label(region_id) if sim.has_method("market_connection_label") else "连通"
		vb.add_child(UIComponents.make_flat_row(vtheme, "国家首都 / 市场中心", "%s / %s" % [cap_nm_o, mkt_nm_o], Vic3Theme.CONCEPT_GOLD, false))
		vb.add_child(UIComponents.make_flat_row(vtheme, "市场路由状态", conn_lbl_o, Vic3Theme.RED if sim.is_region_isolated(region_id) else Vic3Theme.GREEN, true))

	var et: float = float(sim.ethnic_tension.get(region_id, 0.0)) if sim.ethnic_tension is Dictionary else 0.0
	if is_mine and et > 1.0:
		var ehb := HBoxContainer.new()
		ehb.add_theme_constant_override("separation", 6)
		vb.add_child(ehb)
		ehb.add_child(UIComponents.make_progress_row(vtheme, "民族矛盾张力", clampf(et / 100.0, 0.0, 1.0), Vic3Theme.RED if et >= 50.0 else Vic3Theme.AMBER, "%.0f%%" % et, 22.0))
		var cb := Button.new()
		cb.text = "安抚少数族裔"
		cb.theme_type_variation = "CompactPillButton"
		cb.custom_minimum_size = Vector2(90.0, 22.0)
		cb.pressed.connect(func():
			main_ref._dispatch_action("conciliate_region", [region_id])
			open(region_id, false)
		)
		ehb.add_child(cb)

	# 3. Decrees (Own) or Diplomacy Shortcut (Foreign) (Right Column)
	if is_mine:
		rvb.add_child(UIComponents.make_section_header(vtheme, "本州行政政令", "余权 %d" % int(round(float(sim.authority)))))
		var active_list: Array = Array(sim.region_decrees.get(region_id, []))
		var idx := 0
		for did_v in Data.DECREES.keys():
			var did: String = str(did_v)
			var dspec: Dictionary = Data.DECREES[did]
			var is_on: bool = did in active_list
			var rpnl := PanelContainer.new()
			rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(idx % 2 == 1, is_on))
			TooltipBinder.bind(rpnl, ui_root.tooltip_overlay, "tip:decree:" + did)
			rvb.add_child(rpnl)

			var hb := HBoxContainer.new()
			rpnl.add_child(hb)
			var dl := Label.new()
			dl.text = "%s (%d权)" % [str(dspec.get("name", did)), int(dspec.get("auth", 15))]
			dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_on else Vic3Theme.TEXT_BODY)
			dl.add_theme_font_size_override("font_size", 11)
			hb.add_child(dl)

			var cap_d: String = did
			var tb := Button.new()
			tb.text = "已颁 ✓" if is_on else "颁布"
			tb.theme_type_variation = "CompactPillActive" if is_on else "CompactPillButton"
			tb.custom_minimum_size = Vector2(64.0, 24.0)
			tb.pressed.connect(func():
				if sim.toggle_decree(region_id, cap_d):
					open(region_id, false)
				else:
					main_ref.notify(sim.last_error)
			)
			hb.add_child(tb)
			idx += 1
	elif owner != "" and not sim.is_decentralized(owner):
		rvb.add_child(UIComponents.make_section_header(vtheme, "涉外行动"))
		var dhb := HBoxContainer.new()
		dhb.add_theme_constant_override("separation", 6)
		rvb.add_child(dhb)
		var cb1 := Button.new()
		cb1.text = "检视所属国 (%s)" % sim.country_name(owner)
		cb1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb1.pressed.connect(func(): ui_root.open_country_panel(owner, true))
		dhb.add_child(cb1)
		var cb2 := Button.new()
		cb2.text = "发起领土外交博弈"
		cb2.theme_type_variation = "DangerButton"
		cb2.pressed.connect(func(): main_ref.begin_play(owner, region_id))
		dhb.add_child(cb2)


func _fill_pops_tab(parent: VBoxContainer, owner: String) -> void:
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var rp: Dictionary = sim.region_pops.get(region_id, {})
	var pop_m: float = maxf(0.01, float(rp.get("pop_m", rmeta.get("population", 0.1))))
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	var l_sc := UIComponents.make_smooth_scroll()
	l_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(l_sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	l_sc.add_child(vb)

	var r_scroll := UIComponents.make_smooth_scroll()
	r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(r_scroll)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 4)
	r_scroll.add_child(rvb)

	# 1. Professions (Left Column)
	var strata: Array = rp.get("strata", [])
	if strata.size() == Data.PROF_ORDER.size():
		vb.add_child(UIComponents.make_section_header(vtheme, "本州职业分布"))
		var prof_rows: Array = []
		for pi in range(Data.PROF_ORDER.size()):
			var cnt: float = float(strata[pi])
			if cnt > 0.0005:
				prof_rows.append({"id": Data.PROF_ORDER[pi], "val": cnt})
		prof_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.val) > float(b.val))
		for pr_v in prof_rows.slice(0, 12):
			var pid: String = str(pr_v.id)
			var ps: Dictionary = Data.POP_TYPES.get(pid, {})
			var sh: float = float(pr_v.val) / pop_m * 100.0
			vb.add_child(UIComponents.make_progress_row(vtheme, "%s (%s)" % [str(ps.get("name", pid)), str(ps.get("tier", ""))], clampf(sh / 70.0, 0.03, 1.0), Color(str(ps.get("color", "8fa898"))), "%.1f万 (%.0f%%)" % [float(pr_v.val) * 100.0, sh], 20.0))

	# 2. Cultures with Acceptance Tier Badges (Right Column)
	rvb.add_child(UIComponents.make_section_header(vtheme, "文化构成与接纳度"))
	if owner != "":
		var r_prof: Dictionary = NationalitiesEngine.region_acceptance_profile(sim, region_id, owner)
		var rp_w_pct: int = int(round(float(r_prof.get("wage_mult", 1.0)) * 100.0))
		var rp_q_pct: int = int(round(float(r_prof.get("qual_mult", 1.0)) * 100.0))
		rvb.add_child(UIComponents.make_flat_row(
			vtheme,
			"本州加权接纳待遇",
			"薪资 %d%% · 晋升 %d%% · 均分 %d" % [rp_w_pct, rp_q_pct, int(r_prof.get("avg_score", 80))],
			Vic3Theme.GREEN if rp_w_pct >= 90 else (Vic3Theme.AMBER if rp_w_pct >= 75 else Vic3Theme.RED),
			true
		))
	var cultures = rp.get("cultures", [])
	if cultures == null or (cultures is Array and (cultures as Array).is_empty()) or (cultures is Dictionary and (cultures as Dictionary).is_empty()):
		cultures = rmeta.get("cultures", [])
	var cul_items: Array = []
	if cultures is Array:
		cul_items = cultures
	elif cultures is Dictionary:
		for ck in (cultures as Dictionary).keys():
			cul_items.append([str(ck), float(cultures[ck])])
	var owner_prims: Array[String] = sim.primary_cultures(owner) if owner != "" else []
	for item in cul_items:
		var cid_raw: String = str(item[0]) if (item is Array and item.size() >= 1) else str(item)
		var share_w: float = float(item[1]) * 100.0 if (item is Array and item.size() >= 2) else 100.0
		var c_sc: int = NationalitiesEngine.culture_acceptance_score(sim, cid_raw, owner, region_id) if owner != "" else 80
		var t_info: Dictionary = NationalitiesEngine.acceptance_tier_info(c_sc)
		var is_prim: bool = cid_raw in owner_prims
		var is_home: bool = sim.is_homeland_of(region_id, cid_raw) if sim.has_method("is_homeland_of") else false
		var cw_pct: int = int(round(float(t_info.get("wage_mult", 1.0)) * 100.0))
		var tag_t: String = "主流·" if is_prim else (str(t_info.get("name", "")) + "·")
		var cname_d: String = Data.culture_name(cid_raw) + (" ★本土" if is_home else "")
		rvb.add_child(UIComponents.make_progress_row(vtheme, cname_d, clampf(share_w / 100.0, 0.03, 1.0), Color(str(t_info.get("color", "dfc07a"))), "%s薪%d%% · %.1f%%" % [tag_t, cw_pct, share_w], 21.0))

	# 3. Religions with State Religion / Tolerance (Right Column)
	rvb.add_child(UIComponents.make_section_header(vtheme, "宗教信仰"))
	var rels = rp.get("religions", [])
	if rels == null or (rels is Array and (rels as Array).is_empty()) or (rels is Dictionary and (rels as Dictionary).is_empty()):
		rels = rmeta.get("religions", [])
	var rel_items: Array = []
	if rels is Array:
		rel_items = rels
	elif rels is Dictionary:
		for rk in (rels as Dictionary).keys():
			rel_items.append([str(rk), float(rels[rk])])
	var srel: String = sim.state_religion(owner) if owner != "" else ""
	for item2 in rel_items:
		var rid_raw: String = str(item2[0]) if (item2 is Array and item2.size() >= 1) else str(item2)
		var r_w: float = float(item2[1]) * 100.0 if (item2 is Array and item2.size() >= 2) else 100.0
		var r_sc: int = NationalitiesEngine.religion_acceptance_score(sim, rid_raw, owner) if owner != "" else 80
		var r_lbl: String = "国教" if rid_raw == srel else ("宽容" if r_sc >= 60 else "受限")
		rvb.add_child(UIComponents.make_progress_row(vtheme, Data.religion_name(rid_raw), clampf(r_w / 100.0, 0.03, 1.0), Vic3Theme.BLUE if rid_raw == srel else (Vic3Theme.GREEN if r_sc >= 60 else Vic3Theme.AMBER), "%s %.1f%%" % [r_lbl, r_w], 20.0))


func _fill_market_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(region_id, {})
	var is_iso: bool = sim.has_method("is_region_isolated") and sim.is_region_isolated(region_id)
	var mapi: float = 0.0 if is_iso else clampf(float(sim.market_access.get(region_id, sim.mapi_score)), 0.0, 1.0)
	var blds: Dictionary = sim.buildings.get(region_id, {})
	var res_name: String = str(rmeta.get("resource", ""))
	var mkt_cap_rid: String = sim.market_capital_region() if sim.has_method("market_capital_region") else sim.capital_region()
	var mkt_cap_nm: String = str(sim.regions_meta.get(mkt_cap_rid, {}).get("name", mkt_cap_rid))
	var conn_lbl: String = sim.market_connection_label(region_id) if sim.has_method("market_connection_label") else "连通"

	var hdr_n := Label.new()
	hdr_n.text = "⚠ 孤立地块 · 市场接入度 0%%（无法陆路或经海港航线抵达市场中心【%s】，本地商品无法参与全国市场流通）" % mkt_cap_nm if is_iso else ("本州市场接入 %d%%（%s · 市场中心：%s）· 地方物价折溢价" % [int(round(mapi * 100.0)), conn_lbl, mkt_cap_nm])
	hdr_n.add_theme_color_override("font_color", Vic3Theme.RED if is_iso else Vic3Theme.BRASS_BRIGHT)
	hdr_n.add_theme_font_size_override("font_size", 11)
	parent.add_child(hdr_n)

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var grid_m := GridContainer.new()
	grid_m.columns = 2
	grid_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_m.add_theme_constant_override("h_separation", 10)
	grid_m.add_theme_constant_override("v_separation", 2)
	sc.add_child(grid_m)

	var idx := 0
	for gid_v in Data.GOODS.keys():
		var gid: String = str(gid_v)
		var gstate: Dictionary = sim.goods.get(gid, {}) if sim.goods is Dictionary else {}
		if float(gstate.get("supply", 0.0)) < 0.5 and float(gstate.get("demand", 0.0)) < 0.5:
			continue
		var nat_p: float = float(gstate.get("price", float(Data.GOODS[gid].get("base", 20.0))))
		var local_out := 0.0
		for bk in blds:
			var blv := int(blds[bk])
			if blv > 0:
				var od: Dictionary = Data.BUILDINGS.get(str(bk), {}).get("out", {})
				if od.has(gid):
					local_out += float(od[gid]) * float(blv) * (1.25 if Data.has_resource_affinity(res_name, str(bk)) else 1.0)
		var bias: float = -0.14 if local_out > 0.0 else 0.12
		var local_p: float = nat_p * mapi + nat_p * (1.0 + bias) * (1.0 - mapi)
		var pct: float = float(gstate.get("change", 0.0))
		var col: Color = Vic3Theme.GREEN if local_p < nat_p else (Vic3Theme.RED if pct >= 20.0 else Vic3Theme.TEXT_TITLE)
		var rp_row := UIComponents.make_flat_row(vtheme, str(Data.GOODS[gid].get("name", gid)) + (" (产%.0f)" % local_out if local_out > 0.0 else ""), "地£%.1f / 全£%.1f" % [local_p, nat_p], col, (idx / 2) % 2 == 1, ui_root.tooltip_overlay, "tip:good:" + gid)
		rp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_m.add_child(rp_row)
		idx += 1

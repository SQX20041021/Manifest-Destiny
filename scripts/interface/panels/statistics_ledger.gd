extends RefCounted
## Commercial-Grade Victoria 3 Tier L Full-Width Global Statistics Ledger (~95% vw right of LeftNavRail).
## - Tab 'countries': Calls real sim.world_country_statistics(sort_col, include_subjects, sort_desc)
##   * Player Global Rank Summary Banner (GDP, GDP/cap, Prestige, Pop, SoL, Literacy, Military)
##   * Sticky Damask Burgundy Sortable Headers (including Rank Tier, GDP, GDP/cap, Pop, SoL, Lit, Prestige, Mil)
##   * "Locate Player ★" jump button + Subject inclusion toggle + Real-time LineEdit search
## - Tab 'states': World / Player States ledger (Pop, SoL, State GDP, Market Access)

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "countries"
var sort_col: String = "gdp"
var state_sort_col: String = "gdp"
var sort_desc: bool = true
var include_subjects: bool = true
var only_player_states: bool = false
var search_query: String = ""

var _last_scroll: ScrollContainer = null
var _player_row_ctrl: Control = null


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	if not (active_tab in ["countries", "states"]):
		active_tab = "countries"
	if main_ref != null:
		main_ref.rank_mode = active_tab
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"statistics",
		DrawerHost.WidthTier.TIER_L,
		"全球统计数据总表",
		"全国家综合排名 · 世界名州 GDP 总表（大宗商品产冠请见市场商品详情页）",
		body,
		{"tab": active_tab},
		push_history
	)


func _build_body() -> Control:
	_last_scroll = null
	_player_row_ctrl = null
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)

	var tabs := UIComponents.make_tab_strip([
		{"id": "countries", "label": "列国综合实力榜"},
		{"id": "states", "label": "全球核心州府榜"},
	], active_tab, func(tid: String):
		active_tab = tid
		if main_ref != null:
			main_ref.rank_mode = tid
		open(false)
	, vtheme)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tabs)

	if active_tab == "countries":
		var sub_b := Button.new()
		sub_b.text = "含附庸 ✓" if include_subjects else "仅独立国"
		sub_b.theme_type_variation = "ActiveButton" if include_subjects else ""
		sub_b.custom_minimum_size = Vector2(84.0, 28.0)
		sub_b.add_theme_font_size_override("font_size", 11)
		sub_b.pressed.connect(func():
			include_subjects = not include_subjects
			open(false)
		)
		top.add_child(sub_b)

		var loc_b := Button.new()
		loc_b.text = "★ 定位本国"
		loc_b.theme_type_variation = "TimberButton"
		loc_b.custom_minimum_size = Vector2(88.0, 28.0)
		loc_b.add_theme_font_size_override("font_size", 11)
		loc_b.pressed.connect(func():
			if _last_scroll != null and _player_row_ctrl != null and is_instance_valid(_player_row_ctrl):
				_last_scroll.ensure_control_visible(_player_row_ctrl)
		)
		top.add_child(loc_b)
	elif active_tab == "states":
		var own_b := Button.new()
		own_b.text = "仅本国直辖州 ✓" if only_player_states else "全部世界州"
		own_b.theme_type_variation = "ActiveButton" if only_player_states else ""
		own_b.custom_minimum_size = Vector2(114.0, 28.0)
		own_b.add_theme_font_size_override("font_size", 11)
		own_b.pressed.connect(func():
			only_player_states = not only_player_states
			open(false)
		)
		top.add_child(own_b)

	var s_le := LineEdit.new()
	s_le.name = "LedgerSearch"
	s_le.placeholder_text = "搜索国家、州名或商品..."
	s_le.text = search_query
	s_le.clear_button_enabled = true
	s_le.custom_minimum_size = Vector2(220.0, 28.0)
	s_le.text_changed.connect(func(nt: String):
		search_query = nt
		open(false)
	)
	top.add_child(s_le)

	match active_tab:
		"countries":
			_fill_countries_ledger(root)
		"states":
			_fill_states_ledger(root)
		_:
			_fill_goods_crowns(root)
	return root


func _fill_countries_ledger(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var stats: Dictionary = sim.world_country_statistics(sort_col, include_subjects, sort_desc) if sim.has_method("world_country_statistics") else {}
	var p_ranks: Dictionary = stats.get("player_ranks", {}) if stats.get("player_ranks") is Dictionary else {}
	var p_row: Dictionary = stats.get("player_row", {}) if stats.get("player_row") is Dictionary else {}
	var w_gdp: float = float(stats.get("world_gdp", 1.0))
	var w_pop: float = float(stats.get("world_pop", 1.0))
	var total_c: int = int(stats.get("total_countries", 0))

	# Player Global Position Summary Strip
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	parent.add_child(strip)
	strip.add_child(UIComponents.make_badge("入榜国家：%d" % total_c, Vic3Theme.TEXT_TITLE, false, 10))
	strip.add_child(UIComponents.make_badge("威望 #%d" % int(p_ranks.get("prestige", 1)), Vic3Theme.BRASS_BRIGHT, true, 10))
	strip.add_child(UIComponents.make_badge("GDP #%d (%.1f%%)" % [int(p_ranks.get("gdp", 1)), float(p_row.get("gdp_share", 0.0)) * 100.0], Vic3Theme.BRASS_BRIGHT, false, 10))
	strip.add_child(UIComponents.make_badge("人均GDP #%d" % int(p_ranks.get("gdp_pc", 1)), Vic3Theme.GREEN, false, 10))
	strip.add_child(UIComponents.make_badge("人口 #%d" % int(p_ranks.get("population", 1)), Vic3Theme.TEXT_TITLE, false, 10))
	strip.add_child(UIComponents.make_badge("生活水平 #%d" % int(p_ranks.get("sol", 1)), Vic3Theme.GREEN, false, 10))
	strip.add_child(UIComponents.make_badge("识字率 #%d" % int(p_ranks.get("literacy", 1)), Vic3Theme.BLUE, false, 10))
	strip.add_child(UIComponents.make_badge("世界GDP %s · 总人口 %s" % [Vic3Theme.money(w_gdp), Vic3Theme.pop_str(w_pop)], Vic3Theme.TEXT_MUTED, false, 10))

	# Sticky Damask Burgundy Sortable Header Row
	var hdr := V3Ornaments.DamaskBurgundyHeader.new(vtheme.ui_texture("header_pattern"), null, true)
	parent.add_child(hdr)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hdr.add_child(hb)

	var rk_h := Label.new()
	rk_h.text = "#"
	rk_h.custom_minimum_size = Vector2(38.0, 0.0)
	hb.add_child(rk_h)

	_add_col_btn(hb, "国家 / 地位", "name", 0.0, true)
	_add_col_btn(hb, "威望", "prestige", 72.0)
	_add_col_btn(hb, "GDP", "gdp", 110.0)
	_add_col_btn(hb, "人均GDP", "gdp_pc", 78.0)
	_add_col_btn(hb, "人口", "population", 88.0)
	_add_col_btn(hb, "生活水平", "sol", 78.0)
	_add_col_btn(hb, "识字率", "literacy", 74.0)
	_add_col_btn(hb, "陆海兵力", "military", 84.0)

	var sc := UIComponents.make_smooth_scroll()
	_last_scroll = sc
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	sc.add_child(vb)

	var rows: Array = Array(stats.get("rows", []))
	var q_l: String = search_query.strip_edges().to_lower()

	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var cid: String = str(r.get("cid", ""))
		var cname: String = str(r.get("name", cid))
		if q_l != "" and not cname.to_lower().contains(q_l) and not cid.to_lower().contains(q_l):
			continue
		var is_pl: bool = bool(r.get("is_player", cid == sim.player))
		var is_dec: bool = bool(r.get("decentralized", false))
		var m_rank: int = int(r.get("metric_rank", i + 1))

		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, is_pl))
		TooltipBinder.bind_entity(rpnl, ui_root.tooltip_overlay, "country", cid)
		vb.add_child(rpnl)
		if is_pl:
			_player_row_ctrl = rpnl

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		rh.alignment = BoxContainer.ALIGNMENT_CENTER
		rpnl.add_child(rh)

		_add_cell(rh, "#%d" % m_rank, 38.0, HORIZONTAL_ALIGNMENT_LEFT, Vic3Theme.BRASS_BRIGHT if (is_pl or m_rank <= 3) else Vic3Theme.TEXT_MUTED)
		var fbb := FlagBadge.new(cid, Vector2(30.0, 20.0))
		fbb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fbb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fbb.set_country(cid, sim.countries.get(cid, {}))
		rh.add_child(fbb)

		var cap_c: String = cid
		var nbtn := Button.new()
		nbtn.text = cname + (" 【本国】" if is_pl else "")
		nbtn.theme_type_variation = "GhostButton"
		nbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nbtn.clip_text = true
		nbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nbtn.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_pl else (Vic3Theme.TEXT_MUTED if is_dec else Vic3Theme.TEXT_TITLE))
		nbtn.pressed.connect(func(): ui_root.open_country_panel(cap_c))
		rh.add_child(nbtn)

		var rk_short: String = "部落" if is_dec else str((r.get("rank_info", {}) as Dictionary).get("short", "主权"))
		rh.add_child(UIComponents.make_badge(rk_short, Vic3Theme.BRASS_BRIGHT if is_pl else (Vic3Theme.TEXT_DIM if is_dec else Vic3Theme.TEXT_MUTED), is_pl, 9))

		_add_cell(rh, "%d" % int(round(float(r.get("prestige", 0)))), 72.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.BRASS_BRIGHT if sort_col == "prestige" else Vic3Theme.TEXT_TITLE)
		_add_cell(rh, Vic3Theme.money(float(r.get("gdp", 0.0))), 110.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.BRASS_BRIGHT)
		_add_cell(rh, "£%.1f" % float(r.get("gdp_pc", 0.0)), 78.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.GREEN if sort_col == "gdp_pc" else Vic3Theme.TEXT_BODY)
		_add_cell(rh, Vic3Theme.pop_str(float(r.get("population", 0.0))), 88.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_TITLE)
		_add_cell(rh, "%.1f" % float(r.get("sol", 8.0)), 78.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.GREEN if float(r.get("sol", 8.0)) >= 11.0 else Vic3Theme.TEXT_BODY)
		_add_cell(rh, "%.1f%%" % float(r.get("literacy", 20.0)), 74.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.BLUE)
		_add_cell(rh, "%d (%d/%d)" % [int(r.get("military", 0)), int(r.get("army", 0)), int(r.get("navy", 0))], 84.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_MUTED)


func _fill_states_ledger(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var hdr := V3Ornaments.DamaskBurgundyHeader.new(vtheme.ui_texture("header_pattern"), null, true)
	parent.add_child(hdr)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hdr.add_child(hb)

	_add_state_col_btn(hb, "#", "", 36.0)
	_add_state_col_btn(hb, "州域名称", "name", 0.0, true)
	_add_state_col_btn(hb, "归属国", "owner", 136.0)
	_add_state_col_btn(hb, "人口", "pop", 92.0)
	_add_state_col_btn(hb, "生活水平", "sol", 84.0)
	_add_state_col_btn(hb, "州域 GDP", "gdp", 98.0)
	_add_state_col_btn(hb, "市场通达", "mapi", 84.0)

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	sc.add_child(vb)

	var c_pop_tot: Dictionary = {}
	var c_bld_tot: Dictionary = {}
	for rid_p in sim.regions_meta.keys():
		var rid_ps: String = str(rid_p)
		var ow_ps: String = str(sim.owners.get(rid_ps, ""))
		if ow_ps == "":
			continue
		var rmp: Dictionary = sim.regions_meta[rid_ps]
		var rpp: Dictionary = sim.region_pops.get(rid_ps, {}) if sim.region_pops is Dictionary else {}
		var p_m: float = maxf(0.02, float(rpp.get("pop_m", rmp.get("population", 0.1))))
		c_pop_tot[ow_ps] = float(c_pop_tot.get(ow_ps, 0.0)) + p_m
		var bmp: Dictionary = sim.buildings.get(rid_ps, rmp.get("starting_buildings", {}))
		var bs_v: float = 0.0
		if bmp is Dictionary:
			for bv in bmp.values():
				bs_v += float(bv)
		c_bld_tot[ow_ps] = float(c_bld_tot.get(ow_ps, 0.0)) + bs_v

	var q_l: String = search_query.strip_edges().to_lower()
	var srows: Array = []
	for rid_v in sim.regions_meta.keys():
		var rid: String = str(rid_v)
		var owner_c: String = str(sim.owners.get(rid, ""))
		if only_player_states and owner_c != sim.player:
			continue
		var rmeta: Dictionary = sim.regions_meta[rid]
		var rname: String = str(rmeta.get("name", rid))
		var oname: String = sim.country_name(owner_c) if owner_c != "" else "-"
		if q_l != "" and not rname.to_lower().contains(q_l) and not oname.to_lower().contains(q_l):
			continue
		var rp: Dictionary = sim.region_pops.get(rid, {}) if sim.region_pops is Dictionary else {}
		var pop_v: float = float(rp.get("pop_m", rmeta.get("population", 0.1)))
		var sol_v: float = float(rp.get("sol", sim.sol if owner_c == sim.player else sim.countries.get(owner_c, {}).get("sol", 8.0)))
		var bm: Dictionary = sim.buildings.get(rid, rmeta.get("starting_buildings", {}))
		var b_tot := 0
		if bm is Dictionary:
			for bv in bm.values():
				b_tot += int(bv)
		var state_gdp: float = 0.0
		if owner_c == sim.player and sim.region_va is Dictionary and sim.region_va.has(rid):
			state_gdp = maxf(0.0, float(sim.region_va.get(rid, 0.0))) * 52.0
		elif owner_c != "":
			var c_gdp_tot: float = Vic3Theme.country_gdp_pounds(sim, owner_c)
			var w_pop: float = pop_v / maxf(0.02, float(c_pop_tot.get(owner_c, pop_v)))
			var tot_cb: float = float(c_bld_tot.get(owner_c, 0.0))
			var w_bld: float = (float(b_tot) / tot_cb) if tot_cb > 0.0 else w_pop
			state_gdp = c_gdp_tot * (w_pop * 0.45 + w_bld * 0.55)
		if state_gdp <= 1.0:
			state_gdp = maxf(10000.0, pop_v * sol_v * 18000.0)
		var mapi_v: float = float(sim.market_access.get(rid, 1.0 if owner_c == sim.player else 0.85)) * 100.0
		srows.append({
			"rid": rid,
			"name": rname,
			"owner": owner_c,
			"owner_name": oname,
			"pop": pop_v,
			"sol": sol_v,
			"gdp": state_gdp,
			"mapi": mapi_v,
		})

	srows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if state_sort_col == "name":
			return (str(a.name) > str(b.name)) if sort_desc else (str(a.name) < str(b.name))
		elif state_sort_col == "owner":
			return (str(a.owner_name) > str(b.owner_name)) if sort_desc else (str(a.owner_name) < str(b.owner_name))
		var va: float = float(a.get(state_sort_col, 0.0))
		var vb_f: float = float(b.get(state_sort_col, 0.0))
		return (va > vb_f) if sort_desc else (va < vb_f)
	)
	if srows.size() > 140:
		srows = srows.slice(0, 140)

	if srows.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "globe", "无匹配的州/地区",
			"请清空搜索关键字或取消「仅本国」筛选。",
			"重置筛选",
			func():
				search_query = ""
				only_player_states = false
				open(false)
		))
		return

	for i in range(srows.size()):
		var sr: Dictionary = srows[i]
		var rid: String = str(sr.rid)
		var is_pl: bool = (str(sr.owner) == sim.player)
		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, is_pl))
		TooltipBinder.bind(rpnl, ui_root.tooltip_overlay, "tip:region:" + rid)
		vb.add_child(rpnl)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		rpnl.add_child(rh)

		_add_cell(rh, "#%d" % (i + 1), 36.0, HORIZONTAL_ALIGNMENT_LEFT, Vic3Theme.BRASS_BRIGHT if is_pl else Vic3Theme.TEXT_MUTED)
		var cap_r: String = rid
		var sb := Button.new()
		sb.text = str(sr.name)
		sb.theme_type_variation = "GhostButton"
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_pl else Vic3Theme.TEXT_TITLE)
		sb.pressed.connect(func(): ui_root.open_state_panel(cap_r))
		rh.add_child(sb)

		var own_c: String = str(sr.owner)
		var ohb := HBoxContainer.new()
		ohb.custom_minimum_size = Vector2(136.0, 0.0)
		ohb.add_theme_constant_override("separation", 4)
		rh.add_child(ohb)
		if own_c != "":
			var fbo := FlagBadge.new(own_c, Vector2(21.0, 14.0))
			fbo.set_country(own_c, sim.countries.get(own_c, {}))
			ohb.add_child(fbo)
		var ol := Label.new()
		ol.text = str(sr.owner_name)
		ol.clip_text = true
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ol.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		ol.add_theme_font_size_override("font_size", 11)
		ohb.add_child(ol)

		_add_cell(rh, Vic3Theme.pop_str(float(sr.pop)), 92.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_TITLE)
		_add_cell(rh, "%.1f" % float(sr.sol), 84.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.GREEN if float(sr.sol) >= 11.0 else Vic3Theme.TEXT_BODY)
		_add_cell(rh, Vic3Theme.money(float(sr.gdp)), 98.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.BRASS_BRIGHT)
		_add_cell(rh, "%.0f%%" % float(sr.mapi), 84.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.GREEN if float(sr.mapi) >= 85.0 else Vic3Theme.AMBER)


func _fill_goods_crowns(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var lb: Dictionary = sim.world_goods_producers_leaderboard() if sim.has_method("world_goods_producers_leaderboard") else {}
	var rows: Array = Array(lb.get("rows", []))

	# Top Player Production Crowns Banner
	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 8)
	parent.add_child(chb)
	chb.add_child(UIComponents.make_badge("世界第一产冠：%d 项" % int(lb.get("player_top1_count", 0)), Vic3Theme.BRASS_BRIGHT, true, 11))
	chb.add_child(UIComponents.make_badge("世界前三强产区：%d 项" % int(lb.get("player_top3_count", 0)), Vic3Theme.GREEN, false, 11))
	chb.add_child(UIComponents.make_badge("产冠威望净加成：+%d" % int(lb.get("player_prod_prestige", 0)), Vic3Theme.CONCEPT_GOLD, false, 11))

	var hdr := V3Ornaments.DamaskBurgundyHeader.new(vtheme.ui_texture("header_pattern"), null, true)
	parent.add_child(hdr)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hdr.add_child(hb)
	_add_cell(hb, "商品", 148.0, HORIZONTAL_ALIGNMENT_LEFT, Vic3Theme.TEXT_TITLE)
	_add_cell(hb, "世界总产", 76.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_TITLE)
	_add_cell(hb, "本国市价", 92.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_TITLE)
	var t3_h := Label.new()
	t3_h.text = "世界前三大主产国 (Top 1 / Top 2 / Top 3)"
	t3_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t3_h.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	t3_h.add_theme_font_size_override("font_size", 11)
	hb.add_child(t3_h)
	_add_cell(hb, "我国排名/份额", 116.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_TITLE)

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)

	var q_l: String = search_query.strip_edges().to_lower()
	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var gid: String = str(r.get("good", ""))
		var gname: String = str(r.get("name", gid))
		if q_l != "" and not gname.to_lower().contains(q_l) and not gid.to_lower().contains(q_l):
			continue
		var p_rk: int = int(r.get("player_rank", 0))
		var is_top3: bool = (p_rk > 0 and p_rk <= 3)

		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, is_top3))
		TooltipBinder.bind_entity(rpnl, ui_root.tooltip_overlay, "good", gid)
		vb.add_child(rpnl)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		rh.alignment = BoxContainer.ALIGNMENT_CENTER
		rpnl.add_child(rh)

		var gbox := HBoxContainer.new()
		gbox.custom_minimum_size = Vector2(148.0, 0.0)
		gbox.add_theme_constant_override("separation", 4)
		rh.add_child(gbox)
		var gtex: Texture2D = vtheme.good_texture(gid)
		if gtex != null:
			var tr := TextureRect.new()
			tr.texture = gtex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(18.0, 18.0)
			gbox.add_child(tr)
		var cap_g: String = gid
		var gbtn := Button.new()
		gbtn.text = gname + (" ★" if bool(r.get("is_prestige_good", false)) else "")
		gbtn.theme_type_variation = "GhostButton"
		gbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gbtn.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_top3 else Vic3Theme.TEXT_TITLE)
		gbtn.pressed.connect(func():
			ui_root.market_panel.active_tab = "goods"
			ui_root.market_panel.open(true, cap_g)
		)
		gbox.add_child(gbtn)

		_add_cell(rh, "%.0f" % float(r.get("world_output", 0.0)), 76.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.TEXT_BODY)
		var chg_p: float = float(r.get("price_change_pct", 0.0))
		_add_cell(rh, "£%.1f (%+.0f%%)" % [float(r.get("player_price", 20.0)), chg_p], 92.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.RED if chg_p >= 25.0 else (Vic3Theme.GREEN if chg_p <= -15.0 else Vic3Theme.TEXT_TITLE))

		var top_box := HBoxContainer.new()
		top_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_box.add_theme_constant_override("separation", 6)
		rh.add_child(top_box)
		for tp_v in Array(r.get("top_producers", [])):
			var tp: Dictionary = tp_v
			var tcid: String = str(tp.get("cid", ""))
			var tp_is_pl: bool = bool(tp.get("is_player", false))
			var pill := HBoxContainer.new()
			pill.add_theme_constant_override("separation", 4)
			var tfb := FlagBadge.new(tcid, Vector2(21.0, 14.0))
			tfb.set_country(tcid, sim.countries.get(tcid, {}))
			pill.add_child(tfb)
			pill.add_child(UIComponents.make_badge("#%d %s %.0f%%" % [int(tp.get("rank", 1)), str(tp.get("name", tcid)).left(5), float(tp.get("share", 0.0))], Vic3Theme.BRASS_BRIGHT if tp_is_pl else Vic3Theme.TEXT_BODY, tp_is_pl, 10))
			top_box.add_child(pill)

		var rk_txt := ("#%d · %.1f%%" % [p_rk, float(r.get("player_share", 0.0))]) if p_rk > 0 else "未生产"
		_add_cell(rh, rk_txt, 116.0, HORIZONTAL_ALIGNMENT_RIGHT, Vic3Theme.BRASS_BRIGHT if p_rk == 1 else (Vic3Theme.GREEN if is_top3 else Vic3Theme.TEXT_MUTED))


func _add_col_btn(parent: HBoxContainer, label: String, key: String, w: float, expand: bool = false) -> void:
	var b := Button.new()
	var arr: String = (" ▾" if sort_desc else " ▴") if sort_col == key else ""
	b.text = label + arr
	b.theme_type_variation = "GhostButton"
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		b.custom_minimum_size = Vector2(w, 24.0)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if sort_col == key else Vic3Theme.TEXT_TITLE)
	var cap_k: String = key
	b.pressed.connect(func():
		if sort_col == cap_k:
			sort_desc = not sort_desc
		else:
			sort_col = cap_k
			sort_desc = (cap_k != "name")
		open(false)
	)
	parent.add_child(b)


func _add_state_col_btn(parent: HBoxContainer, label: String, key: String, w: float, expand: bool = false) -> void:
	var b := Button.new()
	var arr: String = (" ▾" if sort_desc else " ▴") if (key != "" and state_sort_col == key) else ""
	b.text = label + arr
	b.theme_type_variation = "GhostButton"
	b.disabled = (key == "")
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		b.custom_minimum_size = Vector2(w, 24.0)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if (key != "" and state_sort_col == key) else Vic3Theme.TEXT_TITLE)
	var cap_k: String = key
	b.pressed.connect(func():
		if cap_k == "":
			return
		if state_sort_col == cap_k:
			sort_desc = not sort_desc
		else:
			state_sort_col = cap_k
			sort_desc = not (cap_k in ["name", "owner"])
		open(false)
	)
	parent.add_child(b)


func _add_cell(parent: HBoxContainer, txt: String, w: float, align: HorizontalAlignment, col: Color) -> void:
	var l := Label.new()
	l.text = txt
	l.custom_minimum_size = Vector2(w, 0.0)
	l.horizontal_alignment = align
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_font_override("font", vtheme.font("numbers"))
	parent.add_child(l)

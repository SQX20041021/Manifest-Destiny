extends RefCounted
## Commercial-Grade Victoria 3 Tier M Two-Column Population & Society Panel.
## - Left Column: Demographic KPIs, Loyalists/Radicals Diverging Bar, 52W GDP Sparkline, Household Needs Basket & 3-Strata 15-Profession Pyramid
## - Right Column:
##   * 'culture': Primary Cultures, State Religion, Separatist Movements, Culture/Religion I-V Acceptance Badges
##   * 'migration': Migration Law, Mass Migration Waves, Searchable Per-State Migration Attraction + 1-Click Greener Grass Decree
##   * 'agitators': Fixed schema ({active, exiled, leaders}) with Invite / Grant Leadership / Exile actions!

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const CharacterPortrait = preload("res://scripts/interface/core/character_portrait.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var right_tab: String = "culture"
var mig_search: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"population",
		DrawerHost.WidthTier.TIER_L,
		"人口、社会阶层与民族思潮",
		"总人口 %s · 生活水平 %.1f · 识字率 %.1f%% · 资质 %.0f%%" % [
			Vic3Theme.pop_str(float(sim.population)),
			float(sim.sol),
			float(sim.literacy),
			float(sim.qualifications_avg) * 100.0,
		],
		body,
		{"tab": right_tab},
		push_history
	)


func _build_body() -> Control:
	var sim = main_ref.sim
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)

	# LEFT COLUMN: Demographic Summary + Sparkline + Consumption + 3-Strata 15-Profession Pyramid
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	cols.add_child(left_v)

	var sc_l := UIComponents.make_smooth_scroll()
	left_v.add_child(sc_l)
	var py_v := VBoxContainer.new()
	py_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	py_v.add_theme_constant_override("separation", 7)
	sc_l.add_child(py_v)

	# 1. Demographic KPIs & Loyalists/Radicals Card
	var demo_card := PanelContainer.new()
	demo_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	py_v.add_child(demo_card)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	demo_card.add_child(dv)

	var wf_m: float = float(sim.workforce_pop)
	var dp_m: float = float(sim.dependents_pop)
	var dhb := HBoxContainer.new()
	dhb.add_theme_constant_override("separation", 6)
	dv.add_child(dhb)
	dhb.add_child(UIComponents.make_stat_card(
		vtheme, "劳动力", Vic3Theme.pop_str(wf_m),
		"占比 %.0f%%" % (100.0 * wf_m / maxf(0.01, float(sim.population))),
		Vic3Theme.GREEN, "population"
	))
	dhb.add_child(UIComponents.make_stat_card(
		vtheme, "受抚养人口", Vic3Theme.pop_str(dp_m),
		"非直接从业", Vic3Theme.TEXT_MUTED, ""
	))
	dhb.add_child(UIComponents.make_stat_card(
		vtheme, "平均资质", "%.0f%%" % (float(sim.qualifications_avg) * 100.0),
		"识字 %.1f%%" % float(sim.literacy), Vic3Theme.BLUE, "tech"
	))

	var loy_v: float = float(sim.loyalists)
	var rad_v: float = float(sim.radicals)
	var mood_tot: float = maxf(1.0, loy_v + rad_v)
	var mood_ratio: float = clampf((loy_v - rad_v) / mood_tot, -1.0, 1.0)
	var mhb := HBoxContainer.new()
	mhb.add_theme_constant_override("separation", 8)
	dv.add_child(mhb)
	var ll_l := Label.new()
	ll_l.text = "效忠 %s" % Vic3Theme.pop_str(loy_v / 1000000.0)
	ll_l.add_theme_color_override("font_color", Vic3Theme.GREEN)
	ll_l.add_theme_font_size_override("font_size", 11)
	mhb.add_child(ll_l)
	mhb.add_child(UIComponents.make_diverging_bar(mood_ratio, Vic3Theme.RED, Vic3Theme.GREEN, Vector2(96.0, 10.0)))
	var rl_l := Label.new()
	rl_l.text = "激进 %s" % Vic3Theme.pop_str(rad_v / 1000000.0)
	rl_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rl_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rl_l.add_theme_color_override("font_color", Vic3Theme.RED)
	rl_l.add_theme_font_size_override("font_size", 11)
	mhb.add_child(rl_l)

	# 52W GDP Sparkline
	if sim.history is Array and (sim.history as Array).size() >= 2:
		var pts: Array = []
		var raw_h: Array = Array(sim.history)
		var start_i: int = maxi(0, raw_h.size() - 52)
		for hi in range(start_i, raw_h.size()):
			var entry = raw_h[hi]
			if entry is Dictionary:
				pts.append(float(entry.get("gdp", 0.0)) / 1000000.0)
			else:
				pts.append(float(entry) / 1000000.0)
		if pts.size() >= 2:
			var sp_lbl := Label.new()
			sp_lbl.text = "近 %d 周国民经济走势 (£M)" % pts.size()
			sp_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
			sp_lbl.add_theme_font_size_override("font_size", 10)
			dv.add_child(sp_lbl)
			dv.add_child(UIComponents.make_sparkline(pts, Vic3Theme.BRASS_BRIGHT, 44.0, "£", vtheme))

	# 2. Household Consumption Basket
	var needs_card := PanelContainer.new()
	needs_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Vic3Theme.SLATE_SURFACE, Vic3Theme.HAIRLINE, 1, 4, 8, 6))
	py_v.add_child(needs_card)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 4)
	needs_card.add_child(nv)
	var nh := Label.new()
	nh.text = "当前民生消费篮子 (SoL %.1f 主力居民需求)" % float(sim.sol)
	nh.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	nh.add_theme_font_size_override("font_size", 11)
	nv.add_child(nh)
	var n_flow := HFlowContainer.new()
	n_flow.add_theme_constant_override("h_separation", 4)
	n_flow.add_theme_constant_override("v_separation", 3)
	nv.add_child(n_flow)
	var dem_rows: Array = []
	var src_dem: Dictionary = sim.pop_needs_demand if (sim.pop_needs_demand is Dictionary and not (sim.pop_needs_demand as Dictionary).is_empty()) else Dictionary(Data.sol_needs_profile(float(sim.sol)).get("basket", {}))
	for gk_v in src_dem.keys():
		dem_rows.append({"gid": str(gk_v), "qty": float(src_dem[gk_v])})
	dem_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.qty) > float(b.qty))
	for di in range(mini(8, dem_rows.size())):
		var gid: String = str(dem_rows[di].gid)
		var b_need := Button.new()
		b_need.text = "%s %.0f" % [str(Data.GOODS.get(gid, {}).get("name", gid)), float(dem_rows[di].qty)]
		b_need.add_theme_font_size_override("font_size", 10)
		b_need.custom_minimum_size = Vector2(0.0, 22.0)
		var cap_g: String = gid
		b_need.pressed.connect(func():
			ui_root.market_panel.active_tab = "goods"
			ui_root.market_panel.open(true, cap_g)
		)
		TooltipBinder.bind_entity(b_need, ui_root.tooltip_overlay, "good", gid)
		n_flow.add_child(b_need)

	# 3. Authentic 3-Strata 15-Profession Pyramid
	py_v.add_child(UIComponents.make_section_header(vtheme, "三阶层 15 类职业金字塔", "悬停看职业明细"))
	var tiers := [
		{"idx": 2, "title": "上层精英", "sol": float(sim.sol_upper), "col": Vic3Theme.BRASS_BRIGHT},
		{"idx": 1, "title": "中产专业", "sol": float(sim.sol_middle), "col": Vic3Theme.BLUE},
		{"idx": 0, "title": "基层劳工", "sol": float(sim.sol_lower), "col": Vic3Theme.GREEN},
	]
	var tot_p: float = maxf(0.01, float(sim.population))
	for t_v in tiers:
		var t: Dictionary = t_v
		var tidx: int = int(t.idx)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(tidx == 2, false))
		TooltipBinder.bind_concept(card, ui_root.tooltip_overlay, "strata_sol")
		py_v.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var th := HBoxContainer.new()
		cv.add_child(th)
		var tl := Label.new()
		tl.text = str(t.title)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_color_override("font_color", t.col)
		tl.add_theme_font_override("font", vtheme.font("display"))
		th.add_child(tl)
		var sl := Label.new()
		sl.text = "阶层 SoL %.1f" % float(t.sol)
		sl.add_theme_color_override("font_color", t.col)
		sl.add_theme_font_override("font", vtheme.font("numbers"))
		th.add_child(sl)

		for pk_v in Data.PROF_ORDER:
			var pk: String = str(pk_v)
			var pspec: Dictionary = Data.POP_TYPES.get(pk, {})
			if int(pspec.get("tier_idx", 0)) != tidx:
				continue
			var cnt_m: float = float(sim.pop_strata_totals.get(pk, 0.0))
			var pct: float = (cnt_m / tot_p) * 100.0
			var pr_row := UIComponents.make_progress_row(
				vtheme,
				str(pspec.get("name", pk)),
				clampf(pct / 45.0, 0.02, 1.0) if cnt_m > 0.001 else 0.0,
				t.col,
				"%s (%.1f%%)" % [Vic3Theme.pop_str(cnt_m), pct],
				20.0,
				ui_root.tooltip_overlay,
				"tip:pop_prof:" + pk
			)
			cv.add_child(pr_row)

	# RIGHT COLUMN: Culture / Migration / Agitators
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	cols.add_child(right_v)

	var ag_cnt: int = (sim.agitators.get("active", []) as Array).size() if sim.agitators is Dictionary else 0
	var tabs := UIComponents.make_tab_strip([
		{"id": "culture", "label": "文化接纳与信仰"},
		{"id": "migration", "label": "移民引力与迁徙"},
		{"id": "agitators", "label": "煽动者 (%d/3)" % ag_cnt},
	], right_tab, func(tid: String):
		right_tab = tid
		main_ref.society_view = tid
		open(false)
	, vtheme)
	right_v.add_child(tabs)

	match right_tab:
		"culture":
			_fill_culture_tab(right_v)
		"migration":
			_fill_migration_tab(right_v)
		"agitators":
			_fill_agitators_tab(right_v)

	return cols


func _fill_culture_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)

	# Primary Cultures & State Religion Banner
	var id_card := PanelContainer.new()
	id_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	vb.add_child(id_card)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 4)
	id_card.add_child(iv)
	var prim_txt: String = NationalitiesEngine.primary_cultures_text(sim, sim.player)
	var rel_txt: String = NationalitiesEngine.state_religion_text(sim, sim.player)
	var cit_law: String = sim.active_law_in_group("citizenship") if sim.has_method("active_law_in_group") else ""
	var ch_law: String = sim.active_law_in_group("church_and_state") if sim.has_method("active_law_in_group") else ""
	iv.add_child(UIComponents.make_flat_row(vtheme, "主流核心文化", prim_txt, Vic3Theme.BRASS_BRIGHT, false))
	iv.add_child(UIComponents.make_flat_row(vtheme, "官方国教信仰", rel_txt, Vic3Theme.BLUE, true))
	var law_hb := HBoxContainer.new()
	law_hb.add_theme_constant_override("separation", 4)
	iv.add_child(law_hb)
	law_hb.add_child(UIComponents.make_badge("公民法：%s" % str(Data.LAWS.get(cit_law, {}).get("name", "未定")), Vic3Theme.CONCEPT_GOLD, false, 10))
	law_hb.add_child(UIComponents.make_badge("政教法：%s" % str(Data.LAWS.get(ch_law, {}).get("name", "未定")), Vic3Theme.CONCEPT_GOLD, false, 10))
	law_hb.add_child(UIComponents.make_badge("同化速率 %+.1f%%" % (float(sim.ethnic_assimilation) * 100.0), Vic3Theme.GREEN, false, 10))

	if sim.separatist_movements is Array and not (sim.separatist_movements as Array).is_empty():
		vb.add_child(UIComponents.make_section_header(vtheme, "民族分离紧张监测", "%d 起" % sim.separatist_movements.size()))
		for sm_v in sim.separatist_movements:
			var sm: Dictionary = sm_v
			vb.add_child(UIComponents.make_flat_row(
				vtheme,
				"%s · %s" % [str(sm.get("culture_name", sm.get("culture", ""))), str(sm.get("region_name", ""))],
				"活跃度 %.0f%%" % float(sm.get("activism", 0.0)),
				Vic3Theme.RED,
				false
			))

	var bd: Dictionary = sim.national_culture_religion_breakdown() if sim.has_method("national_culture_religion_breakdown") else {}
	# ── 2b. I–V Cultural Acceptance Stratification & Differentiated Wages ──
	var strat_rows: Array[Dictionary] = NationalitiesEngine.national_acceptance_stratification(sim, sim.player)
	vb.add_child(UIComponents.make_section_header(vtheme, "I–V 文化接纳分层与阶层薪酬", "工资·晋升·权势梯度"))
	for st_row in strat_rows:
		var st_col: Color = Color.from_string("#" + str(st_row.get("color", "dfc07a")), Vic3Theme.TEXT_TITLE)
		var st_tier: int = int(st_row.get("tier", 1))
		var st_card := PanelContainer.new()
		st_card.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(st_tier % 2 == 0, st_tier >= 4))
		vb.add_child(st_card)
		var st_hb := HBoxContainer.new()
		st_hb.add_theme_constant_override("separation", 6)
		st_card.add_child(st_hb)
		st_hb.add_child(UIComponents.make_badge(str(st_row.get("short", "")), st_col, st_tier >= 4, 10))
		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 1)
		st_hb.add_child(info_v)
		var top_st := Label.new()
		top_st.text = "%s · 占比 %.1f%% (%.2fM)" % [str(st_row.get("job_access", "")), float(st_row.get("share", 0.0)) * 100.0, float(st_row.get("pop_m", 0.0))]
		top_st.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		top_st.add_theme_font_size_override("font_size", 11)
		info_v.add_child(top_st)
		var c_names_str: String = "、".join(Array(st_row.get("cultures", [])))
		var bot_st := Label.new()
		bot_st.text = "晋升上限 %.0f%% · 政治权 %.0f%% · 激进 %.2fx · 预估SoL %.1f%s" % [
			float(st_row.get("qual_mult", 1.0)) * 100.0,
			float(st_row.get("pol_mult", 1.0)) * 100.0,
			float(st_row.get("rad_mult", 1.0)),
			float(st_row.get("est_sol", 10.0)),
			(" · " + c_names_str) if c_names_str != "" else "",
		]
		bot_st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bot_st.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		bot_st.add_theme_font_size_override("font_size", 10)
		info_v.add_child(bot_st)
		var wg_pct: int = int(round(float(st_row.get("wage_mult", 1.0)) * 100.0))
		st_hb.add_child(UIComponents.make_badge("薪资 %d%%" % wg_pct, Vic3Theme.GREEN if wg_pct >= 90 else (Vic3Theme.AMBER if wg_pct >= 75 else Vic3Theme.RED), false, 10))

	vb.add_child(UIComponents.make_section_header(vtheme, "全国文化构成与 I–V 接纳等级"))
	for item in Array(bd.get("cultures", [])).slice(0, 14):
		var cid_k: String = ""
		var share_v: float = 0.0
		if item is Dictionary:
			cid_k = str(item.get("id", ""))
			share_v = float(item.get("share", 0.0)) * 100.0
		elif item is Array and (item as Array).size() >= 2:
			cid_k = str(item[0])
			share_v = float(item[1]) * 100.0
		if cid_k == "":
			continue
		var score_c: int = NationalitiesEngine.culture_acceptance_score(sim, cid_k, sim.player)
		var tier_c: Dictionary = NationalitiesEngine.acceptance_tier_info(score_c)
		var t_col: Color = Color.from_string("#" + str(tier_c.get("color", "dfc07a")), Vic3Theme.TEXT_TITLE)

		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, score_c >= 80))
		vb.add_child(row)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		row.add_child(rh)
		var sw_c := ColorRect.new()
		sw_c.color = Data.culture_color(cid_k)
		sw_c.custom_minimum_size = Vector2(10.0, 14.0)
		sw_c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rh.add_child(sw_c)
		var cn_l := Label.new()
		cn_l.text = Data.culture_name(cid_k)
		cn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cn_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		cn_l.add_theme_font_size_override("font_size", 11)
		rh.add_child(cn_l)
		rh.add_child(UIComponents.make_badge(str(tier_c.get("short", "")), t_col, score_c >= 80, 10))
		var cw_pct: int = int(round(float(tier_c.get("wage_mult", 1.0)) * 100.0))
		rh.add_child(UIComponents.make_badge("薪%d%%" % cw_pct, Vic3Theme.GREEN if cw_pct >= 90 else (Vic3Theme.AMBER if cw_pct >= 75 else Vic3Theme.RED), false, 10))
		var sh_l := Label.new()
		sh_l.text = "%.1f%%" % share_v
		sh_l.custom_minimum_size = Vector2(46.0, 0.0)
		sh_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sh_l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		sh_l.add_theme_font_override("font", vtheme.font("numbers"))
		sh_l.add_theme_font_size_override("font_size", 11)
		rh.add_child(sh_l)

	vb.add_child(UIComponents.make_section_header(vtheme, "全国信仰构成与接纳度"))
	for item2 in Array(bd.get("religions", [])).slice(0, 10):
		var rid_k: String = ""
		var r_share: float = 0.0
		if item2 is Dictionary:
			rid_k = str(item2.get("id", ""))
			r_share = float(item2.get("share", 0.0)) * 100.0
		elif item2 is Array and (item2 as Array).size() >= 2:
			rid_k = str(item2[0])
			r_share = float(item2[1]) * 100.0
		if rid_k == "":
			continue
		var score_r: int = NationalitiesEngine.religion_acceptance_score(sim, rid_k, sim.player)
		var tier_r: Dictionary = NationalitiesEngine.acceptance_tier_info(score_r)
		var tr_col: Color = Color.from_string("#" + str(tier_r.get("color", "7bb0c4")), Vic3Theme.BLUE)

		var row2 := PanelContainer.new()
		row2.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(true, false))
		vb.add_child(row2)
		var rh2 := HBoxContainer.new()
		rh2.add_theme_constant_override("separation", 6)
		row2.add_child(rh2)
		var sw_r := ColorRect.new()
		sw_r.color = Data.religion_color(rid_k)
		sw_r.custom_minimum_size = Vector2(10.0, 14.0)
		sw_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rh2.add_child(sw_r)
		var rn_l := Label.new()
		rn_l.text = Data.religion_name(rid_k)
		rn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rn_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		rn_l.add_theme_font_size_override("font_size", 11)
		rh2.add_child(rn_l)
		rh2.add_child(UIComponents.make_badge(str(tier_r.get("short", "")), tr_col, false, 10))
		var rsh_l := Label.new()
		rsh_l.text = "%.1f%%" % r_share
		rsh_l.custom_minimum_size = Vector2(46.0, 0.0)
		rsh_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rsh_l.add_theme_color_override("font_color", Vic3Theme.BLUE)
		rsh_l.add_theme_font_override("font", vtheme.font("numbers"))
		rsh_l.add_theme_font_size_override("font_size", 11)
		rh2.add_child(rsh_l)


func _fill_migration_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var mig_law: String = sim.active_law_in_group("migration") if sim.has_method("active_law_in_group") else ""
	var law_hb := HBoxContainer.new()
	law_hb.add_theme_constant_override("separation", 6)
	parent.add_child(law_hb)
	law_hb.add_child(UIComponents.make_badge("现行移民法：%s" % str(Data.LAWS.get(mig_law, {}).get("name", "未定")), Vic3Theme.BRASS_BRIGHT, false, 10))
	var waves_n: int = (sim.mass_migrations as Array).size() if sim.mass_migrations is Array else 0
	law_hb.add_child(UIComponents.make_badge("活跃大型移民潮：%d 起" % waves_n, Vic3Theme.GREEN if waves_n > 0 else Vic3Theme.TEXT_MUTED, waves_n > 0, 10))

	if waves_n > 0:
		for mw_v in sim.mass_migrations:
			var mw: Dictionary = mw_v
			var tr_rid: String = str(mw.get("target_region", mw.get("region", "")))
			var tr_nm: String = str(sim.regions_meta.get(tr_rid, {}).get("name", tr_rid))
			parent.add_child(UIComponents.make_flat_row(vtheme, "跨洋移民潮：%s ➔ %s" % [Data.culture_name(str(mw.get("culture", ""))), tr_nm], "剩 %d 周" % int(mw.get("weeks_left", 0)), Vic3Theme.GREEN, false))

	var sbar := UIComponents.make_search_filter_bar("搜索本国州移民引力...", mig_search, func(nt: String):
		mig_search = nt
		open(false)
	)
	parent.add_child(sbar)

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	sc.add_child(vb)

	var rows: Array = []
	var q_l: String = mig_search.strip_edges().to_lower()
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
		if q_l != "" and not rname.to_lower().contains(q_l):
			continue
		var m_rec: Dictionary = sim.region_migration.get(rid, {}) if sim.region_migration is Dictionary else {}
		var score: float = float(m_rec.get("score", 0.0))
		var net_m: float = float(m_rec.get("net_m", m_rec.get("weekly_m", 0.0)))
		var decs: Array = Array(sim.region_decrees.get(rid, [])) if sim.region_decrees is Dictionary else []
		rows.append({"rid": rid, "name": rname, "score": score, "net_m": net_m, "has_greener": "greener_grass" in decs})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score))

	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var sc_v: float = float(r.score)
		var cap_r: String = str(r.rid)
		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, bool(r.has_greener)))
		TooltipBinder.bind(rpnl, ui_root.tooltip_overlay, "tip:region:" + cap_r)
		vb.add_child(rpnl)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		rpnl.add_child(rh)

		var s_btn := Button.new()
		s_btn.text = str(r.name)
		s_btn.theme_type_variation = "GhostButton"
		s_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		s_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_btn.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		s_btn.pressed.connect(func(): ui_root.open_state_panel(cap_r))
		rh.add_child(s_btn)

		var val_l := Label.new()
		val_l.text = "引力 %+.0f" % sc_v
		val_l.add_theme_color_override("font_color", Vic3Theme.GREEN if sc_v >= 25.0 else (Vic3Theme.RED if sc_v < 0.0 else Vic3Theme.TEXT_BODY))
		val_l.add_theme_font_override("font", vtheme.font("numbers"))
		val_l.add_theme_font_size_override("font_size", 11)
		rh.add_child(val_l)

		var gg_b := Button.new()
		gg_b.text = "移民补助 ✓" if bool(r.has_greener) else "+ 移民补助"
		gg_b.theme_type_variation = "ActiveButton" if bool(r.has_greener) else "TimberButton"
		gg_b.custom_minimum_size = Vector2(88.0, 24.0)
		gg_b.add_theme_font_size_override("font_size", 10)
		gg_b.pressed.connect(func():
			main_ref.toggle_decree(cap_r, "greener_grass")
			open(false)
		)
		rh.add_child(gg_b)


func _fill_agitators_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	var ag_dict: Dictionary = sim.agitators if sim.agitators is Dictionary else {}
	var active_ids: Array = Array(ag_dict.get("active", []))
	var exiled_ids: Array = Array(ag_dict.get("exiled", []))
	var leaders_map: Dictionary = ag_dict.get("leaders", {}) if ag_dict.get("leaders") is Dictionary else {}

	vb.add_child(UIComponents.make_section_header(vtheme, "国内活跃煽动者 (%d / 3)" % active_ids.size(), "可用权威 %.0f" % float(sim.authority), "quill"))
	if active_ids.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "quill", "暂无活跃煽动者",
			"当前尚无入境活跃的历史煽动者，可从下方候选池延揽入境推进特定变革法案。"
		))
	else:
		for ag_v in active_ids:
			var ag_id: String = str(ag_v)
			var spec: Dictionary = _find_agitator(ag_id)
			if spec.is_empty():
				continue
			var is_ld: bool = bool(leaders_map.get(ag_id, false))
			vb.add_child(_make_agitator_card(spec, "active", is_ld))

	var avail: Array = PoliticsEngine.available_agitators(sim)
	vb.add_child(UIComponents.make_section_header(vtheme, "可延揽历史煽动者候选 (%d)" % avail.size()))
	if avail.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "population", "候选池暂无待召人物",
			"当前时代暂无尚未登场的历史煽动者。"
		))
	else:
		for ag2_v in avail:
			vb.add_child(_make_agitator_card(ag2_v, "available", false))

	if not exiled_ids.is_empty():
		var ex_sec: Dictionary = UIComponents.make_collapsible_section(vtheme, "已遭驱逐流亡人物", "%d 名" % exiled_ids.size(), false)
		vb.add_child(ex_sec.root)
		for ex_v in exiled_ids:
			var ex_spec: Dictionary = _find_agitator(str(ex_v))
			if not ex_spec.is_empty():
				(ex_sec.body as VBoxContainer).add_child(_make_agitator_card(ex_spec, "exiled", false))


func _make_agitator_card(spec: Dictionary, state_mode: String, is_leader: bool) -> PanelContainer:
	var sim = main_ref.sim
	var ag_id: String = str(spec.get("id", ""))
	var law_id: String = str(spec.get("law", ""))
	var law_nm: String = str(Data.LAWS.get(law_id, {}).get("name", law_id))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", vtheme.card_style(state_mode == "active", is_leader))

	var outer_h := HBoxContainer.new()
	outer_h.add_theme_constant_override("separation", 10)
	card.add_child(outer_h)

	var ag_countries: Array = Array(spec.get("countries", []))
	var ag_cid: String = str(ag_countries[0]) if not ag_countries.is_empty() else str(sim.player)
	outer_h.add_child(CharacterPortrait.make_framed(vtheme, spec, Vector2(52.0, 60.0), ag_cid, "agitator", ui_root.tooltip_overlay))

	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 4)
	outer_h.add_child(cv)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	cv.add_child(hb)

	var nm := Label.new()
	nm.text = str(spec.get("name", ag_id))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if state_mode == "active" else Vic3Theme.TEXT_TITLE)
	nm.add_theme_font_override("font", vtheme.font("display"))
	nm.add_theme_font_size_override("font_size", 13)
	hb.add_child(nm)

	hb.add_child(UIComponents.make_badge(str(spec.get("ig", "-")), Vic3Theme.CONCEPT_GOLD, false, 10))
	hb.add_child(UIComponents.make_badge("主张《%s》" % law_nm, Vic3Theme.ENTITY_CYAN, false, 10))
	if is_leader:
		hb.add_child(UIComponents.make_badge("★ 集团领袖", Vic3Theme.GREEN, true, 10))

	var meta_l := Label.new()
	meta_l.text = "意识形态：%s  ·  民望 %.0f  ·  %s" % [str(spec.get("ideology", "")), float(spec.get("pop", 30)), str(spec.get("bio", spec.get("desc", "")))]
	meta_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	meta_l.add_theme_font_size_override("font_size", 10)
	cv.add_child(meta_l)

	var cap_id: String = ag_id
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	cv.add_child(act_row)

	if state_mode == "active":
		var ld_b := Button.new()
		ld_b.text = "已是集团领袖 ✓" if is_leader else "授予集团领袖 (-15权威)"
		ld_b.theme_type_variation = "TimberButton" if not is_leader else ""
		ld_b.disabled = is_leader or float(sim.authority) < 15.0
		ld_b.custom_minimum_size = Vector2(0.0, 26.0)
		ld_b.add_theme_font_size_override("font_size", 11)
		ld_b.pressed.connect(func():
			main_ref.grant_agitator_leadership(cap_id)
			open(false)
		)
		act_row.add_child(ld_b)

		var ex_b := Button.new()
		ex_b.text = "驱逐出境 (威望+2)"
		ex_b.theme_type_variation = "DangerButton"
		ex_b.custom_minimum_size = Vector2(0.0, 26.0)
		ex_b.add_theme_font_size_override("font_size", 11)
		ex_b.pressed.connect(func():
			main_ref.exile_agitator(cap_id)
			open(false)
		)
		act_row.add_child(ex_b)
	elif state_mode == "available":
		var inv_cost: float = 10.0 if "censorship" in sim.passed_laws else 15.0
		var inv_b := Button.new()
		inv_b.text = "延揽入境 (-%.0f权威)" % inv_cost
		inv_b.theme_type_variation = "PrimaryButton"
		inv_b.disabled = float(sim.authority) < inv_cost or (sim.agitators.get("active", []) as Array).size() >= 3
		inv_b.custom_minimum_size = Vector2(0.0, 26.0)
		inv_b.add_theme_font_size_override("font_size", 11)
		inv_b.pressed.connect(func():
			main_ref.invite_agitator(cap_id)
			open(false)
		)
		act_row.add_child(inv_b)

	return card


static func _find_agitator(ag_id: String) -> Dictionary:
	for ag_v in Data.AGITATORS:
		var ag: Dictionary = ag_v
		if str(ag.get("id", "")) == ag_id:
			return ag
	return {}

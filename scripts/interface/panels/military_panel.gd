extends RefCounted
## Commercial-Grade Victoria 3 Tier S Military, War Fronts, Armies, Fleets & Commanders Panel.
## Leaves ~65% live 3D warfront map visible!
## - Top Manpower, Recruitment & 5 Military Munitions Readiness Strip
## - Tab 'front': Peacetime Wargoal Doctrine + Recruitment OR Active War Front Card (with Play Wargoals, Battle Details, Back Down, Peace, Stances & Front Cards)
## - Tab 'armies': Full Combat Stats (MilitaryEngine), Supply Breakdown, Postures, Unit Tiers (+1 Expand & Upgrade), 4 Mobilization Supply Groups & 3D Map March Lens
## - Tab 'fleets': Naval Combat Stats, Ship Tiers (+1 Expand & Upgrade), 5 Naval Missions & Sea Nodes Deployment
## - Tab 'commanders': Active Generals/Admirals Assignment + Reserve Officer Recruitment

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")
const CharacterPortrait = preload("res://scripts/interface/core/character_portrait.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")

const SEA_NODE_NAMES := {
	"nyc": "纽约外海", "carib": "加勒比海", "mid_atl": "中大西洋", "channel": "英吉利海峡",
	"north_sea": "北海海域", "baltic": "波罗的海", "gibraltar": "直布罗陀", "med_mid": "中部地中海",
	"suez": "苏伊士湾", "aden": "亚丁湾红海", "pernambuco": "南大西洋西", "rio": "里约热内卢",
	"cape_town": "好望角航道", "horn": "合恩角海峡", "valparaiso": "瓦尔帕莱索", "san_fran": "旧金山东太",
	"hawaii": "夏威夷中太", "madagascar": "马达加斯加", "bombay": "阿拉伯海", "malacca": "马六甲海峡",
	"canton": "南中国海", "yokohama": "日本太平洋", "panama": "巴拿马运河", "finisterre": "比斯开湾",
	"ceylon": "锡兰印度洋", "singapore": "新加坡锚地", "indochina_offshore": "印支外海",
}

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "front"


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true, tab_override: String = "") -> void:
	if main_ref == null or main_ref.sim == null:
		return
	if tab_override != "" and tab_override in ["front", "armies", "fleets", "commanders"]:
		active_tab = tab_override
	var sim = main_ref.sim
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"military",
		DrawerHost.WidthTier.TIER_L,
		"海陆军事与战区前线",
		"陆军 %d 旅 · 海军 %d 舰 · 兵源池 %s" % [int(sim.army), int(sim.navy), Vic3Theme.pop_str(float(sim.manpower_pool) / 1000000.0)],
		body,
		{"tab": active_tab},
		push_history
	)


func _build_body() -> Control:
	var sim = main_ref.sim
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	# Pinned Top Manpower & Munitions Readiness Bar
	var rd_card := PanelContainer.new()
	rd_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	root.add_child(rd_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	rd_card.add_child(rv)

	var rhb := HBoxContainer.new()
	rhb.add_theme_constant_override("separation", 8)
	rv.add_child(rhb)
	var rec_cnt: int = (sim.recruitment as Array).size() if sim.recruitment is Array else 0
	var mw_spec: Dictionary = sim.mil_wage_spec() if sim.has_method("mil_wage_spec") else {}
	var mp_val: float = float(sim.manpower_pool)
	rhb.add_child(UIComponents.make_stat_card(
		vtheme, "可用兵源", "%.1f万" % (mp_val / 10000.0),
		"军饷：%s" % str(mw_spec.get("short", "适中")),
		Vic3Theme.GREEN if mp_val >= 4000.0 else Vic3Theme.RED, "military"
	))
	rhb.add_child(UIComponents.make_stat_card(
		vtheme, "陆海军总建制", "%d 旅 / %d 舰" % [int(sim.army), int(sim.navy)],
		"%d 个军团 · %d 支舰队" % [sim.armies.size(), sim.fleets.size()],
		Vic3Theme.BRASS_BRIGHT, "flag"
	))
	rhb.add_child(UIComponents.make_stat_card(
		vtheme, "征募与造船", "%d 项在建" % rec_cnt,
		"装备短缺 %d 项" % ((sim.good_shortages as Dictionary).size() if sim.good_shortages is Dictionary else 0),
		Vic3Theme.BLUE if rec_cnt > 0 else Vic3Theme.TEXT_MUTED, "construction"
	))

	var mun_flow := HFlowContainer.new()
	mun_flow.add_theme_constant_override("h_separation", 4)
	mun_flow.add_theme_constant_override("v_separation", 3)
	rv.add_child(mun_flow)
	for mgid in ["arms", "ammunition", "artillery", "ships", "steamers"]:
		var gsp: Dictionary = Data.GOODS.get(mgid, {})
		var gm: Dictionary = sim.goods.get(mgid, {})
		var base_p: float = maxf(1.0, float(gsp.get("base", 30.0)))
		var cur_p: float = float(gm.get("price", base_p))
		var chg: int = int(round((cur_p / base_p - 1.0) * 100.0))
		var is_sh: bool = sim.good_shortages.has(mgid) if sim.good_shortages is Dictionary else false
		var mb := Button.new()
		mb.text = "%s %+d%%" % [str(gsp.get("name", mgid)), chg] + ("!" if is_sh else "")
		mb.add_theme_font_size_override("font_size", 10)
		mb.add_theme_color_override("font_color", Vic3Theme.RED if (is_sh or chg >= 35) else (Vic3Theme.GREEN if chg <= -10 else Vic3Theme.TEXT_BODY))
		mb.custom_minimum_size = Vector2(0.0, 22.0)
		var cap_g: String = mgid
		mb.pressed.connect(func():
			ui_root.market_panel.active_tab = "goods"
			ui_root.market_panel.open(true, cap_g)
		)
		TooltipBinder.bind_entity(mb, ui_root.tooltip_overlay, "good", mgid)
		mun_flow.add_child(mb)

	var tabs := UIComponents.make_tab_strip([
		{"id": "front", "label": "战区前线"},
		{"id": "armies", "label": "陆军 (%d)" % sim.armies.size()},
		{"id": "fleets", "label": "海军 (%d)" % sim.fleets.size()},
		{"id": "commanders", "label": "名将录"},
	], active_tab, func(tid: String):
		active_tab = tid
		main_ref.military_view = tid
		open(false)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"front":
			_fill_front_tab(root)
		"armies":
			_fill_armies_tab(root)
		"fleets":
			_fill_fleets_tab(root)
		"commanders":
			_fill_commanders_tab(root)
	return root


func _fill_front_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var st: Dictionary = sim.conflict.state
	if st.is_empty():
		var cols := HBoxContainer.new()
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_theme_constant_override("separation", 14)
		parent.add_child(cols)

		var l_sc := UIComponents.make_smooth_scroll()
		l_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(l_sc)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 8)
		l_sc.add_child(vb)

		var r_sc := UIComponents.make_smooth_scroll()
		r_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(r_sc)
		var rvb := VBoxContainer.new()
		rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rvb.add_theme_constant_override("separation", 6)
		r_sc.add_child(rvb)

		var peace := PanelContainer.new()
		peace.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		vb.add_child(peace)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 6)
		peace.add_child(pv)
		var pl := Label.new()
		pl.text = "当前全国处于和平状态。可预设战时首要战争目标，并持续扩编常备与现代装备。"
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		pl.add_theme_font_size_override("font_size", 11)
		pv.add_child(pl)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		pv.add_child(row)
		var ea := Button.new()
		ea.text = "+ 征募陆军师团"
		ea.theme_type_variation = "TimberButton"
		ea.custom_minimum_size = Vector2(0.0, 30.0)
		ea.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ea.pressed.connect(func():
			main_ref.expand_army()
			open(false)
		)
		row.add_child(ea)
		var en := Button.new()
		en.text = "+ 增建远洋舰队"
		en.custom_minimum_size = Vector2(0.0, 30.0)
		en.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		en.pressed.connect(func():
			main_ref.expand_navy()
			open(false)
		)
		row.add_child(en)

		# Peacetime Primary Wargoal Doctrine
		vb.add_child(UIComponents.make_section_header(vtheme, "预设外交博弈首要诉求"))
		var wg_flow := HFlowContainer.new()
		wg_flow.add_theme_constant_override("h_separation", 4)
		wg_flow.add_theme_constant_override("v_separation", 4)
		vb.add_child(wg_flow)
		var cur_wg: String = str(sim.play_wargoal)
		for wid in ["conquer", "recognize", "subjugate", "take_treaty_port", "annex_country", "make_puppet", "make_dominion", "liberate_country"]:
			if not Data.WARGOALS.has(wid):
				continue
			var wspec: Dictionary = Data.WARGOALS[wid]
			var wb := Button.new()
			wb.text = str(wspec.get("name", wid))
			wb.theme_type_variation = "ActiveButton" if cur_wg == wid else ""
			wb.custom_minimum_size = Vector2(0.0, 26.0)
			wb.add_theme_font_size_override("font_size", 10)
			TooltipBinder.bind_custom(wb, ui_root.tooltip_overlay, str(wspec.get("name", wid)), "%s\n博弈点：%d · 基础恶名：%.1f" % [str(wspec.get("desc", "")), int(wspec.get("maneuvers", 20)), float(wspec.get("infamy", 10.0))], "和平时期默认博弈诉求")
			var cap_w: String = wid
			wb.pressed.connect(func():
				main_ref.set_play_wargoal(cap_w)
				open(false)
			)
			wg_flow.add_child(wb)

		rvb.add_child(UIComponents.make_section_header(vtheme, "兵员征募与造船队列"))
		if sim.recruitment is Array and not (sim.recruitment as Array).is_empty():
			for rq_v in sim.recruitment:
				var rq: Dictionary = rq_v
				var rk_nm := "陆军新兵旅" if str(rq.get("kind", "army")) == "army" else "远洋军舰下水"
				rvb.add_child(UIComponents.make_flat_row(vtheme, rk_nm, "尚需 %d 周" % int(rq.get("weeks_left", 1)), Vic3Theme.BLUE, false))
		else:
			rvb.add_child(UIComponents.make_empty_state(
				vtheme, "military", "暂无征募或造船工程",
				"可在下方或「陆军 / 海军」分页增编旅团、建造军舰。"
			))
		rvb.add_child(UIComponents.make_section_header(vtheme, "常备陆海军建制总览", "%d军 / %d舰队" % [sim.armies.size(), sim.fleets.size()]))
		for a_s in sim.armies:
			var ad: Dictionary = a_s
			var ast: Dictionary = MilitaryEngine.army_combat_stats(sim, ad)
			rvb.add_child(UIComponents.make_flat_row(vtheme, "⚔ " + str(ad.get("name", "军团")), "%d 旅 · 攻%.0f/防%.0f" % [int(ast.get("battalions", 0)), float(ast.get("offense", 0.0)), float(ast.get("defense", 0.0))], Vic3Theme.BRASS_BRIGHT, false))
		for f_s in sim.fleets:
			var fd: Dictionary = f_s
			var fst: Dictionary = MilitaryEngine.fleet_combat_stats(sim, fd)
			rvb.add_child(UIComponents.make_flat_row(vtheme, "⚓ " + str(fd.get("name", "舰队")), "%d 舰 · %s" % [int(fst.get("ships", 0)), str(SEA_NODE_NAMES.get(str(fd.get("node", "")), ""))], Vic3Theme.BLUE, true))
		return

	var wcols := HBoxContainer.new()
	wcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wcols.add_theme_constant_override("separation", 14)
	parent.add_child(wcols)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wcols.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	var wr_sc := UIComponents.make_smooth_scroll()
	wr_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wcols.add_child(wr_sc)
	var wr_vb := VBoxContainer.new()
	wr_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wr_vb.add_theme_constant_override("separation", 8)
	wr_sc.add_child(wr_vb)

	# Active Diplomatic Play / War Front Card
	var target: String = str(st.get("target", ""))
	var phase: String = str(st.get("phase", "negotiation"))
	var esc_p: String = str(st.get("escalation_phase", phase))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.14, 0.11, 0.12, 0.96), Vic3Theme.RED, 1, 5, 10, 8))
	vb.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	var vs_row := HBoxContainer.new()
	vs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_row.add_theme_constant_override("separation", 12)
	cv.add_child(vs_row)
	var fb_self := FlagBadge.new(sim.player, Vector2(45.0, 30.0))
	fb_self.set_country(sim.player, sim.countries.get(sim.player, {}))
	vs_row.add_child(fb_self)
	var vsl := Label.new()
	vsl.text = "%s  VS  %s" % [sim.country_name(), sim.country_name(target)]
	vsl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	vsl.add_theme_font_override("font", vtheme.font("display"))
	vsl.add_theme_font_size_override("font_size", 14)
	vs_row.add_child(vsl)
	var fb_tar := FlagBadge.new(target, Vector2(45.0, 30.0))
	fb_tar.set_country(target, sim.countries.get(target, {}))
	vs_row.add_child(fb_tar)

	var esc_lbls := {"opening": "危机制备", "maneuvers": "穿梭交涉期", "countdown": "开战倒计时!", "negotiation": "外交博弈谈判期", "war": "全面战争", "settlement": "停战和谈"}
	var st_label := str(esc_lbls.get(esc_p, esc_lbls.get(phase, "外交博弈")))
	cv.add_child(UIComponents.make_flat_row(vtheme, "局势阶段", st_label, Vic3Theme.RED if (phase == "war" or esc_p == "countdown") else Vic3Theme.AMBER, false))
	cv.add_child(UIComponents.make_flat_row(vtheme, "我方 / 敌方战争支持", "%.0f vs %.0f" % [float(st.get("own_support", 100.0)), float(st.get("enemy_support", 100.0))], Vic3Theme.BRASS_BRIGHT, true))
	cv.add_child(UIComponents.make_flat_row(vtheme, "占领进度 / 战争分数", "%.0f%%  ·  %+.0f" % [float(st.get("occupation", 0.0)), float(st.get("warscore", 0.0))], Vic3Theme.GREEN, false))

	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 5)
	cv.add_child(acts)
	if not bool(st.get("mobilized", false)):
		var mb := Button.new()
		mb.text = "全国总动员"
		mb.theme_type_variation = "TimberButton"
		mb.custom_minimum_size = Vector2(0.0, 28.0)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.pressed.connect(func():
			main_ref.mobilize()
			open(false)
		)
		acts.add_child(mb)

	var wg_btn := Button.new()
	wg_btn.text = "战争目标 (%d/6)" % (sim.play_wargoals as Array).size()
	wg_btn.theme_type_variation = "ActiveButton"
	wg_btn.custom_minimum_size = Vector2(0.0, 28.0)
	wg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wg_btn.pressed.connect(func(): main_ref.open_modal("play_goals"))
	acts.add_child(wg_btn)

	var peace_ok: bool = bool(st.get("goal_enforced", false)) or (phase == "war" and int(st.get("week", 0)) >= 12)
	var peace_b := Button.new()
	peace_b.text = "签订和约"
	peace_b.disabled = not peace_ok
	peace_b.custom_minimum_size = Vector2(0.0, 28.0)
	peace_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	peace_b.pressed.connect(func():
		main_ref.make_peace()
		open(false)
	)
	acts.add_child(peace_b)

	var acts2 := HBoxContainer.new()
	acts2.add_theme_constant_override("separation", 5)
	cv.add_child(acts2)
	if phase == "negotiation":
		var bd_b := Button.new()
		bd_b.text = "撤回我方诉求"
		bd_b.theme_type_variation = "DangerButton"
		bd_b.custom_minimum_size = Vector2(0.0, 26.0)
		bd_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TooltipBinder.bind_custom(bd_b, ui_root.tooltip_overlay, "撤回我方诉求", "放弃本轮外交争端并签署一年停战协定（威望 -10），不割让任何领土。")
		bd_b.pressed.connect(func():
			main_ref._dispatch_action("back_down", [])
			open(false)
		)
		acts2.add_child(bd_b)
	elif sim.conflict != null and sim.conflict.can_enforce():
		var enf_b := Button.new()
		enf_b.text = "强制执行核心目标 ✓"
		enf_b.theme_type_variation = "PrimaryButton"
		enf_b.custom_minimum_size = Vector2(0.0, 26.0)
		enf_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		enf_b.pressed.connect(func():
			main_ref._dispatch_action("enforce_goal", [])
			open(false)
		)
		acts2.add_child(enf_b)

	var ops_ok: bool = phase in ["negotiation", "war"]
	var stance_row := HBoxContainer.new()
	stance_row.add_theme_constant_override("separation", 5)
	cv.add_child(stance_row)
	for sb in [{"id": "offensive", "lbl": "全力进攻"}, {"id": "balanced", "lbl": "稳健推进"}, {"id": "defensive", "lbl": "固守消耗"}]:
		var sb_b := Button.new()
		sb_b.text = str(sb.lbl)
		sb_b.theme_type_variation = "TimberButton" if str(st.get("stance", "")) == str(sb.id) else "GhostButton"
		sb_b.disabled = not ops_ok
		sb_b.custom_minimum_size = Vector2(0.0, 26.0)
		sb_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_st: String = str(sb.id)
		sb_b.pressed.connect(func():
			main_ref._dispatch_action("set_stance", [cap_st])
			open(false)
		)
		stance_row.add_child(sb_b)

	var bl_b := Button.new()
	bl_b.text = "海上封锁 ✓" if bool(st.get("blockade", false)) else "实施海军封锁"
	bl_b.theme_type_variation = "GhostButton"
	bl_b.disabled = not ops_ok
	bl_b.custom_minimum_size = Vector2(0.0, 26.0)
	bl_b.pressed.connect(func():
		main_ref._dispatch_action("set_blockade", [not bool(st.get("blockade", false))])
		open(false)
	)
	cv.add_child(bl_b)

	# Active Land Fronts & Battles (Right Column)
	var front_list: Array = sim.fronts if not (sim.fronts as Array).is_empty() else Array(sim.battles)
	wr_vb.add_child(UIComponents.make_section_header(vtheme, "前线交战战线 (%d)" % front_list.size()))
	if front_list.is_empty():
		var f_emp := Label.new()
		f_emp.text = "外交博弈尚在酝酿阶段，开战后各接壤战线战况与兵力对比将在此实时呈现。"
		f_emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		f_emp.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		f_emp.add_theme_font_size_override("font_size", 11)
		wr_vb.add_child(f_emp)
	else:
		for fi in range(front_list.size()):
			var bt: Dictionary = front_list[fi]
			var fcard := PanelContainer.new()
			fcard.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
			wr_vb.add_child(fcard)
			var fv := VBoxContainer.new()
			fv.add_theme_constant_override("separation", 4)
			fcard.add_child(fv)
			fv.add_child(UIComponents.make_progress_row(
				vtheme,
				"战线%d · %s (%s)" % [fi + 1, str(bt.get("region_name", "")), str(bt.get("terrain", ""))],
				float(bt.get("att_prog", 50.0)) / 100.0,
				Vic3Theme.RED,
				"攻%.0f/守%.0f" % [float(bt.get("att_power", 0.0)), float(bt.get("def_power", 0.0))],
				22.0
			))
			var fhb := HBoxContainer.new()
			fv.add_child(fhb)
			var fl := Label.new()
			fl.text = "伤亡 我%d / 敌%d · 主将：%s" % [int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0)), str(bt.get("commander", "未派"))]
			fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			fl.add_theme_font_size_override("font_size", 10)
			fhb.add_child(fl)
			var cap_fi: int = fi
			var det_b := Button.new()
			det_b.text = "战况详情"
			det_b.custom_minimum_size = Vector2(68.0, 22.0)
			det_b.add_theme_font_size_override("font_size", 10)
			det_b.pressed.connect(func(): main_ref._dispatch_action("open_battle_details", [cap_fi]))
			fhb.add_child(det_b)


func _fill_armies_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	if sim.armies.is_empty():
		parent.add_child(UIComponents.make_empty_state(
			vtheme, "military", "当前尚无现役陆军",
			"可通过总览或新建军事编组招募常备步炮骑旅。"
		))
		return

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := GridContainer.new()
	vb.columns = 2
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("h_separation", 12)
	vb.add_theme_constant_override("v_separation", 10)
	sc.add_child(vb)

	for a_v in sim.armies:
		var a: Dictionary = a_v
		var aid: String = str(a.get("id", ""))
		var au: Dictionary = a.get("units", {}) if a.get("units") is Dictionary else {}
		var st_rid: String = str(a.get("state", ""))
		var st_nm: String = str(sim.regions_meta.get(st_rid, {}).get("name", st_rid))
		var stats: Dictionary = MilitaryEngine.army_combat_stats(sim, a)
		var sup_bd: Dictionary = sim.army_supply_breakdown(a) if sim.has_method("army_supply_breakdown") else {}
		var cmd_id: String = str(a.get("commander_id", ""))
		var cmd_nm: String = str(sim.commanders.get(cmd_id, {}).get("name", "未派主将")) if (sim.commanders is Dictionary and cmd_id != "") else "未派主将"

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		vb.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var hb := HBoxContainer.new()
		cv.add_child(hb)
		var nm := Label.new()
		nm.text = "%s（%d 旅 · 驻 %s）" % [str(a.get("name", aid)), int(stats.get("battalions", 0)), st_nm]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		nm.add_theme_font_override("font", vtheme.font("display"))
		nm.add_theme_font_size_override("font_size", 13)
		hb.add_child(nm)
		if cmd_id != "" and sim.commanders is Dictionary and sim.commanders.has(cmd_id):
			hb.add_child(CharacterPortrait.make_framed(vtheme, sim.commanders[cmd_id], Vector2(26.0, 30.0), sim.player, "general", ui_root.tooltip_overlay))
		hb.add_child(UIComponents.make_badge(cmd_nm, Vic3Theme.BLUE if cmd_id != "" else Vic3Theme.TEXT_MUTED, false, 10))

		var st_row := Label.new()
		st_row.text = "攻 %.0f · 防 %.0f · 士气 %.0f%% · 组织 %.0f%% · %s" % [
			float(stats.get("offense", 0.0)),
			float(stats.get("defense", 0.0)),
			float(a.get("morale", 1.0)) * 100.0,
			float(a.get("organization", 1.0)) * 100.0,
			str(sup_bd.get("status_label", "补给 100%")),
		]
		st_row.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		st_row.add_theme_font_size_override("font_size", 10)
		cv.add_child(st_row)

		var mor_v: float = float(a.get("morale", 1.0))
		var org_v: float = float(a.get("organization", 1.0))
		var rdy_hb := HBoxContainer.new()
		rdy_hb.add_theme_constant_override("separation", 6)
		cv.add_child(rdy_hb)
		rdy_hb.add_child(UIComponents.make_progress_row(vtheme, "士气", mor_v, Vic3Theme.GREEN if mor_v >= 0.70 else Vic3Theme.AMBER, "%.0f%%" % (mor_v * 100.0), 20.0))
		rdy_hb.add_child(UIComponents.make_progress_row(vtheme, "组织", org_v, Vic3Theme.BLUE if org_v >= 0.70 else Vic3Theme.RED, "%.0f%%" % (org_v * 100.0), 20.0))

		var a_path: Array = Array(a.get("path", []))
		if not a_path.is_empty():
			var dst_nm: String = str(sim.regions_meta.get(str(a.get("target_state", a_path[-1])), {}).get("name", ""))
			var m_lbl := Label.new()
			var kind_s: String = "⛴ 撤军回国" if bool(a.get("evacuating", false)) else ("⚓ 两栖跨海登陆" if str(a.get("amphibious_target", "")) != "" else ("跨海航渡" if bool(a.get("by_sea", false)) else "陆路行军"))
			m_lbl.text = "%s → %s · 剩余 %.0f 天 (约第 %.0f 周抵达)" % [kind_s, dst_nm, float(a.get("march_days_left", 0.0)), ceilf(float(a.get("eta_day", 0.0)) / 7.0)]
			m_lbl.add_theme_color_override("font_color", Vic3Theme.BLUE if bool(a.get("by_sea", false)) else Vic3Theme.GREEN)
			m_lbl.add_theme_font_size_override("font_size", 10)
			cv.add_child(m_lbl)
		var ns_wk: int = int(a.get("naval_support_weeks", 0))
		var lp_wk: int = int(a.get("landing_penalty_weeks", 0))
		if ns_wk > 0 or lp_wk > 0:
			var bh_row := HBoxContainer.new()
			bh_row.add_theme_constant_override("separation", 6)
			cv.add_child(bh_row)
			if ns_wk > 0:
				bh_row.add_child(UIComponents.make_badge("⚓ 舰炮滩头支援 (+15%攻 · 余%d周)" % ns_wk, Vic3Theme.GREEN, true, 10))
			if lp_wk > 0:
				bh_row.add_child(UIComponents.make_badge("⚠ 强行抢滩受阻 (-28%攻 · 余%d周)" % lp_wk, Vic3Theme.RED, true, 10))

		# Posture Selector
		var cur_pos: String = str(a.get("posture", "advance"))
		var pos_hb := HBoxContainer.new()
		pos_hb.add_theme_constant_override("separation", 4)
		cv.add_child(pos_hb)
		for p_def in [["advance", "主动进攻"], ["defend", "依托固守"], ["garrison", "二线守备"]]:
			var pid_s: String = str(p_def[0])
			var pb := Button.new()
			pb.text = str(p_def[1])
			pb.theme_type_variation = "ActiveButton" if cur_pos == pid_s else ""
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.custom_minimum_size = Vector2(0.0, 24.0)
			pb.add_theme_font_size_override("font_size", 10)
			pb.pressed.connect(func():
				main_ref.set_army_posture(aid, pid_s)
				open(false)
			)
			pos_hb.add_child(pb)

		# Unit Tier Composition + Expand & Upgrade
		for ut in ["infantry", "artillery", "cavalry"]:
			var ucnt: int = int(au.get(ut, 0))
			var tinfo: Dictionary = sim.formation_unit_tier_info(a, ut) if sim.has_method("formation_unit_tier_info") else {}
			var uhb := HBoxContainer.new()
			uhb.add_theme_constant_override("separation", 4)
			cv.add_child(uhb)
			var ul := Label.new()
			ul.text = "%s (%d营)" % [str(tinfo.get("name", ut)), ucnt]
			ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ul.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
			ul.add_theme_font_size_override("font_size", 11)
			uhb.add_child(ul)

			var cap_u: String = ut
			var eb := Button.new()
			eb.text = "+1 扩编"
			eb.custom_minimum_size = Vector2(62.0, 22.0)
			eb.add_theme_font_size_override("font_size", 10)
			eb.pressed.connect(func():
				main_ref.expand_formation_unit(aid, cap_u)
				open(false)
			)
			uhb.add_child(eb)

			var up_b := Button.new()
			if bool(tinfo.get("at_max_tier", false)):
				up_b.text = "满代★"
				up_b.disabled = true
			elif bool(tinfo.get("can_upgrade", false)):
				up_b.text = "换装↑"
				up_b.theme_type_variation = "TimberButton"
				TooltipBinder.bind_custom(up_b, ui_root.tooltip_overlay, "兵种代际换装", "换装升级为【%s】（费用 £%d）" % [str(tinfo.get("next_name", "")), int(tinfo.get("upgrade_cost", 1200))])
			else:
				up_b.text = "T%d" % (int(tinfo.get("tier", 0)) + 1)
				up_b.disabled = true
			up_b.custom_minimum_size = Vector2(54.0, 22.0)
			up_b.add_theme_font_size_override("font_size", 10)
			up_b.pressed.connect(func():
				main_ref._dispatch_action("upgrade_formation_unit_tier", [aid, cap_u])
				open(false)
			)
			uhb.add_child(up_b)

		# 4 Mobilization Supply Groups
		var mob_flow := HFlowContainer.new()
		mob_flow.add_theme_constant_override("h_separation", 4)
		mob_flow.add_theme_constant_override("v_separation", 3)
		cv.add_child(mob_flow)
		var m_opts: Dictionary = a.get("mobilization_options", {}) if a.get("mobilization_options") is Dictionary else {}
		for grp_def in [
			["supplies", "口粮", ["supplies_basic", "supplies_extra", "supplies_luxurious"]],
			["supplements", "补剂", ["supplements_tobacco", "supplements_liquor", "supplements_opium"]],
			["transport", "机动", ["transport_forced_march", "transport_rail"]],
			["medical", "医护", ["medical_first_aid", "medical_field_hospitals"]],
		]:
			var gid_m: String = str(grp_def[0])
			var act_nm: String = "无"
			for oid in Array(grp_def[2]):
				if bool(m_opts.get(oid, false)):
					act_nm = str(Data.MOBILIZATION_OPTIONS.get(oid, {}).get("name", oid)).left(4)
					break
			var mb := Button.new()
			mb.text = "%s:%s" % [str(grp_def[1]), act_nm]
			mb.custom_minimum_size = Vector2(0.0, 22.0)
			mb.add_theme_font_size_override("font_size", 9)
			mb.pressed.connect(func():
				main_ref._dispatch_action("cycle_mobilization_group", [aid, gid_m])
				open(false)
			)
			mob_flow.add_child(mb)

		var b_row := HBoxContainer.new()
		b_row.add_theme_constant_override("separation", 6)
		cv.add_child(b_row)
		var cap_a: String = aid
		var march_b := Button.new()
		march_b.text = "◎ 地图指派进军"
		march_b.theme_type_variation = "PrimaryButton"
		march_b.custom_minimum_size = Vector2(0.0, 28.0)
		march_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		march_b.pressed.connect(func():
			if ui_root.bottom_lens != null:
				ui_root.bottom_lens.active_lens = "military"
				ui_root.bottom_lens._select_tool("march", cap_a)
		)
		b_row.add_child(march_b)

		var inv_tgt: String = MilitaryEngine.pick_enemy_coastal_target(sim)
		if inv_tgt != "" and not sim.fleets.is_empty():
			var sea_cap_a: int = 6 + int(sim.navy) * 2
			var batt_a: int = int(stats.get("battalions", 0))
			var inv_b := Button.new()
			var tnm_inv: String = str(sim.regions_meta.get(inv_tgt, {}).get("name", inv_tgt))
			inv_b.text = "⚓ 跨海登陆"
			inv_b.theme_type_variation = "TimberButton"
			inv_b.custom_minimum_size = Vector2(88.0, 28.0)
			inv_b.disabled = batt_a > sea_cap_a
			TooltipBinder.bind_custom(inv_b, ui_root.tooltip_overlay, "联合两栖登陆 → " + tnm_inv, "协同主力舰队执行舰炮护航并投送本军团跨海抢滩 %s（当前海运上限 %d 营，本军团 %d 营）。" % [tnm_inv, sea_cap_a, batt_a])
			var cap_fid: String = str(sim.fleets[0].get("id", ""))
			var cap_inv: String = inv_tgt
			inv_b.pressed.connect(func():
				main_ref._dispatch_action("launch_naval_invasion", [cap_a, cap_fid, cap_inv])
				open(false)
			)
			b_row.add_child(inv_b)

		var foc_b := Button.new()
		foc_b.text = "定位"
		foc_b.custom_minimum_size = Vector2(54.0, 28.0)
		foc_b.pressed.connect(func():
			if st_rid != "" and main_ref.atlas != null:
				main_ref.atlas.smooth_focus_region(st_rid)
		)
		b_row.add_child(foc_b)

	if sim.armies.size() == 1:
		_build_military_summary_card(vb, false)


func _fill_fleets_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	if sim.fleets.is_empty():
		parent.add_child(UIComponents.make_empty_state(
			vtheme, "ship", "当前尚无现役舰队",
			"可在沿海州船坞建造护卫舰或铁甲舰编成远洋舰队。"
		))
		return
	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := GridContainer.new()
	vb.columns = 2
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("h_separation", 12)
	vb.add_theme_constant_override("v_separation", 10)
	sc.add_child(vb)

	for f_v in sim.fleets:
		var f: Dictionary = f_v
		var fid: String = str(f.get("id", "fleet_1"))
		var fu: Dictionary = f.get("units", {}) if f.get("units") is Dictionary else {}
		var cur_node: String = str(f.get("node", "channel"))
		var cur_mis: String = str(f.get("mission", "patrol"))
		var fstats: Dictionary = MilitaryEngine.fleet_combat_stats(sim, f)
		var cmd_id: String = str(f.get("commander_id", ""))
		var cmd_nm: String = str(sim.commanders.get(cmd_id, {}).get("name", "未派提督")) if (sim.commanders is Dictionary and cmd_id != "") else "未派提督"

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		vb.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var hb := HBoxContainer.new()
		cv.add_child(hb)
		var nm := Label.new()
		nm.text = "%s（%d 舰 · %s）" % [str(f.get("name", "舰队")), int(fstats.get("ships", 0)), str(SEA_NODE_NAMES.get(cur_node, cur_node))]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_color_override("font_color", Vic3Theme.BLUE)
		nm.add_theme_font_override("font", vtheme.font("display"))
		nm.add_theme_font_size_override("font_size", 13)
		hb.add_child(nm)
		if cmd_id != "" and sim.commanders is Dictionary and sim.commanders.has(cmd_id):
			hb.add_child(CharacterPortrait.make_framed(vtheme, sim.commanders[cmd_id], Vector2(26.0, 30.0), sim.player, "admiral", ui_root.tooltip_overlay))
		hb.add_child(UIComponents.make_badge(cmd_nm, Vic3Theme.BRASS_BRIGHT, false, 10))

		var st_lbl := Label.new()
		st_lbl.text = "攻 %.0f · 防 %.0f · 破交 %.1f · 士气 %.0f%%" % [float(fstats.get("offense", 0.0)), float(fstats.get("defense", 0.0)), float(fstats.get("raid", 1.0)), float(f.get("morale", 1.0)) * 100.0]
		st_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		st_lbl.add_theme_font_size_override("font_size", 10)
		cv.add_child(st_lbl)

		var fmor_v: float = float(f.get("morale", 1.0))
		cv.add_child(UIComponents.make_progress_row(vtheme, "舰队士气", fmor_v, Vic3Theme.BLUE if fmor_v >= 0.70 else Vic3Theme.AMBER, "%.0f%%" % (fmor_v * 100.0), 20.0))

		# Ship Tiers
		for st_t in ["frigates", "ironclads"]:
			var scnt: int = int(fu.get(st_t, 0))
			var sinfo: Dictionary = sim.formation_unit_tier_info(f, st_t) if sim.has_method("formation_unit_tier_info") else {}
			var shb := HBoxContainer.new()
			shb.add_theme_constant_override("separation", 4)
			cv.add_child(shb)
			var sl := Label.new()
			sl.text = "%s (%d艘)" % [str(sinfo.get("name", st_t)), scnt]
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.add_theme_font_size_override("font_size", 11)
			shb.add_child(sl)

			var cap_st: String = st_t
			var seb := Button.new()
			seb.text = "+1 建造"
			seb.custom_minimum_size = Vector2(62.0, 22.0)
			seb.add_theme_font_size_override("font_size", 10)
			seb.pressed.connect(func():
				main_ref.expand_formation_unit(fid, cap_st)
				open(false)
			)
			shb.add_child(seb)

			var sup_b := Button.new()
			sup_b.text = "满代★" if bool(sinfo.get("at_max_tier", false)) else ("换装↑" if bool(sinfo.get("can_upgrade", false)) else ("T%d" % (int(sinfo.get("tier", 0)) + 1)))
			sup_b.disabled = not bool(sinfo.get("can_upgrade", false))
			sup_b.theme_type_variation = "TimberButton" if bool(sinfo.get("can_upgrade", false)) else ""
			sup_b.custom_minimum_size = Vector2(54.0, 22.0)
			sup_b.add_theme_font_size_override("font_size", 10)
			sup_b.pressed.connect(func():
				main_ref._dispatch_action("upgrade_formation_unit_tier", [fid, cap_st])
				open(false)
			)
			shb.add_child(sup_b)

		# 5 Naval Missions
		var mis_flow := HFlowContainer.new()
		mis_flow.add_theme_constant_override("h_separation", 4)
		mis_flow.add_theme_constant_override("v_separation", 3)
		cv.add_child(mis_flow)
		var inv_rid: String = str(f.get("inv_target_region", ""))
		if inv_rid == "" or not bool(sim.regions_meta.get(inv_rid, {}).get("coastal", false)):
			inv_rid = MilitaryEngine.pick_enemy_coastal_target(sim)
		for m_id in ["patrol", "escort_convoys", "raid_convoys", "blockade", "naval_invasion"]:
			var mspec: Dictionary = MilitaryEngine.FLEET_MISSIONS.get(m_id, {})
			var mb := Button.new()
			mb.text = str(mspec.get("short", m_id))
			mb.theme_type_variation = "ActiveButton" if cur_mis == m_id else ""
			mb.custom_minimum_size = Vector2(0.0, 24.0)
			mb.add_theme_font_size_override("font_size", 10)
			TooltipBinder.bind_custom(mb, ui_root.tooltip_overlay, str(mspec.get("name", m_id)), str(mspec.get("desc", "")))
			var cap_m: String = m_id
			mb.pressed.connect(func():
				main_ref.order_fleet(fid, cur_node, cap_m, inv_rid)
				open(false)
			)
			mis_flow.add_child(mb)

		# Sea Nodes Quick Relocation
		var sec_nodes: Dictionary = UIComponents.make_collapsible_section(vtheme, "海区部署调度", str(SEA_NODE_NAMES.get(cur_node, cur_node)), false)
		cv.add_child(sec_nodes.root)
		var nf := HFlowContainer.new()
		nf.add_theme_constant_override("h_separation", 3)
		nf.add_theme_constant_override("v_separation", 3)
		(sec_nodes.body as VBoxContainer).add_child(nf)
		for nid_v in MilitaryEngine.SEA_NODES.keys():
			var nid: String = str(nid_v)
			var nb := Button.new()
			nb.text = str(SEA_NODE_NAMES.get(nid, nid))
			nb.theme_type_variation = "ActiveButton" if nid == cur_node else ""
			nb.custom_minimum_size = Vector2(0.0, 22.0)
			nb.add_theme_font_size_override("font_size", 9)
			var cap_n: String = nid
			nb.pressed.connect(func():
				main_ref.order_fleet(fid, cap_n, cur_mis, inv_rid)
				open(false)
			)
			nf.add_child(nb)

	if sim.fleets.size() == 1:
		_build_military_summary_card(vb, true)


func _build_military_summary_card(parent_grid: GridContainer, is_navy: bool) -> void:
	## Balances single-formation wide Tier-L layouts with an actionable Staff/Admiralty readiness card.
	var sim = main_ref.sim
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
	parent_grid.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	cv.add_child(hdr)
	hdr.add_child(Vic3Theme.make_tinted_icon(vtheme, "ship" if is_navy else "military", 16.0))
	var title_l := Label.new()
	title_l.text = "海军部舰队部署与造舰摘要" if is_navy else "总参谋部战备与扩编摘要"
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.add_theme_font_override("font", vtheme.font("display"))
	title_l.add_theme_font_size_override("font_size", 13)
	title_l.add_theme_color_override("font_color", Vic3Theme.BLUE if is_navy else Vic3Theme.BRASS_BRIGHT)
	hdr.add_child(title_l)

	cv.add_child(UIComponents.make_ornamental_divider(vtheme))

	var mp_pool: float = float(sim.manpower_pool)
	var rec_cnt: int = (sim.recruitment as Array).size() if sim.recruitment is Array else 0
	var short_cnt: int = (sim.good_shortages as Dictionary).size() if sim.good_shortages is Dictionary else 0
	var tot_off: float = 0.0
	var tot_def: float = 0.0
	if is_navy:
		for f_v in sim.fleets:
			var fs: Dictionary = MilitaryEngine.fleet_combat_stats(sim, f_v)
			tot_off += float(fs.get("offense", 0.0))
			tot_def += float(fs.get("defense", 0.0))
	else:
		for a_v in sim.armies:
			var as_: Dictionary = MilitaryEngine.army_combat_stats(sim, a_v)
			tot_off += float(as_.get("offense", 0.0))
			tot_def += float(as_.get("defense", 0.0))

	cv.add_child(UIComponents.make_flat_row(vtheme, "现役总攻 / 总防战力", "%.0f / %.0f" % [tot_off, tot_def], Vic3Theme.BRASS_BRIGHT, false))
	cv.add_child(UIComponents.make_flat_row(vtheme, "可用预备兵源池", "%.1f 万" % (mp_pool / 10000.0), Vic3Theme.GREEN if mp_pool >= 4000.0 else Vic3Theme.RED, true))
	cv.add_child(UIComponents.make_flat_row(vtheme, "在建征募与造舰", "%d 项 · 装备短缺 %d 项" % [rec_cnt, short_cnt], Vic3Theme.RED if short_cnt > 0 else Vic3Theme.BLUE, false))

	var exp_btn := Button.new()
	exp_btn.text = "+ 增建远洋舰队" if is_navy else "+ 征募陆军师团"
	exp_btn.theme_type_variation = "TimberButton"
	exp_btn.custom_minimum_size = Vector2(0.0, 28.0)
	exp_btn.pressed.connect(func():
		if is_navy:
			main_ref.expand_navy()
		else:
			main_ref.expand_army()
		open(false)
	)
	cv.add_child(exp_btn)


func _fill_commanders_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := GridContainer.new()
	vb.columns = 2
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("h_separation", 10)
	vb.add_theme_constant_override("v_separation", 8)
	sc.add_child(vb)

	var list: Array = []
	if sim.commanders is Dictionary:
		for cid_v in sim.commanders.keys():
			list.append(sim.commanders[cid_v])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = 1 if bool(a.get("recruited", false)) else 0
		var rb: int = 1 if bool(b.get("recruited", false)) else 0
		if ra != rb:
			return ra > rb
		return int(a.get("rank", 1)) > int(b.get("rank", 1))
	)

	if list.is_empty():
		sc.visible = false
		parent.add_child(UIComponents.make_empty_state(
			vtheme, "military", "暂无可征召将领",
			"随时代推进与军事学院建设将涌现更多历史名将。"
		))
		return

	var def_army: String = str(sim.armies[0].get("id", "army_1")) if not (sim.armies as Array).is_empty() else "army_1"
	var def_fleet: String = str(sim.fleets[0].get("id", "fleet_1")) if not (sim.fleets as Array).is_empty() else "fleet_1"

	for c_v in list:
		var cmd: Dictionary = c_v
		var cmd_id: String = str(cmd.get("id", ""))
		var is_rec: bool = bool(cmd.get("recruited", false))
		var is_gen: bool = str(cmd.get("role", "general")) == "general"
		var asg: String = str(cmd.get("assigned_to", ""))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", vtheme.card_style(is_rec, asg != ""))
		vb.add_child(card)
		var outer_h := HBoxContainer.new()
		outer_h.add_theme_constant_override("separation", 10)
		card.add_child(outer_h)
		outer_h.add_child(CharacterPortrait.make_framed(vtheme, cmd, Vector2(52.0, 60.0), sim.player, "general" if is_gen else "admiral", ui_root.tooltip_overlay))
		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 4)
		outer_h.add_child(cv)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		cv.add_child(hb)
		var nm := Label.new()
		nm.text = "%s · %d岁" % [str(cmd.get("name", cmd_id)), int(cmd.get("age", 40))]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_rec else Vic3Theme.TEXT_TITLE)
		nm.add_theme_font_override("font", vtheme.font("display"))
		hb.add_child(nm)
		hb.add_child(UIComponents.make_badge("陆军" if is_gen else "海军", Vic3Theme.RED if is_gen else Vic3Theme.BLUE, false, 10))
		if asg != "":
			hb.add_child(UIComponents.make_badge("统率中", Vic3Theme.GREEN, true, 10))

		var bl := Label.new()
		bl.text = "%s · 攻+%d%% 防+%d%% · %s" % [str(cmd.get("trait", "")), int(round(float(cmd.get("offense", 0.0)) * 100.0)), int(round(float(cmd.get("defense", 0.0)) * 100.0)), str(cmd.get("bio", ""))]
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		bl.add_theme_font_size_override("font_size", 10)
		cv.add_child(bl)

		var act_hb := HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 5)
		cv.add_child(act_hb)
		if not is_rec:
			var rec_b := Button.new()
			rec_b.text = "授衔招募 (£15,000)"
			rec_b.theme_type_variation = "PrimaryButton"
			rec_b.custom_minimum_size = Vector2(0.0, 26.0)
			rec_b.disabled = float(sim.treasury) < 15000.0
			if rec_b.disabled:
				TooltipBinder.bind_custom(rec_b, ui_root.tooltip_overlay, "国库储备不足", "授衔招募新将领需要 £15,000，当前国库 %s。" % Vic3Theme.money(float(sim.treasury)))
			rec_b.add_theme_font_size_override("font_size", 10)
			rec_b.pressed.connect(func():
				main_ref.recruit_commander(cmd_id)
				open(false)
			)
			act_hb.add_child(rec_b)
		else:
			var forms: Array = sim.armies if is_gen else sim.fleets
			for fm_v in forms:
				var fm: Dictionary = fm_v
				var fid_t: String = str(fm.get("id", def_army if is_gen else def_fleet))
				var ab := Button.new()
				ab.text = ("统率：%s ✓" % str(fm.get("name", fid_t))) if asg == fid_t else ("派任：%s" % str(fm.get("name", fid_t)))
				ab.theme_type_variation = "ActiveButton" if asg == fid_t else "TimberButton"
				ab.custom_minimum_size = Vector2(0.0, 24.0)
				ab.add_theme_font_size_override("font_size", 10)
				ab.pressed.connect(func():
					main_ref.assign_commander(fid_t, cmd_id)
					open(false)
				)
				act_hb.add_child(ab)

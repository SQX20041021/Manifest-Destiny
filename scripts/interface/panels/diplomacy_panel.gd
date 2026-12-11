extends RefCounted
## Commercial-Grade Victoria 3 Diplomacy Master-Detail Panel (TIER_S / Sub-Inspector)
## & Centered 3-Panel Parchment Joint Treaty Workbench (TIER_TREATY).
## - Tab 'countries': Searchable sovereign list with Flag, Rank Tier badge, Attitude, active pacts & Leverage
##   + Rich Country Inspector (Ruler, GDP, Pop, Prestige, Forces, Star Pin + Camera Focus, 4 Action Sections)
## - Tab 'treaty_desk': Live 14-Article Joint Treaty Workbench wired to sim.evaluate_treaty_draft & sim.ratify_treaty_draft!
## - Tab 'colonies': Fixed float-vs-dict bug on sim.colonies, Colonization progress bars, Claim & Colonial Congress actions
## - Tab 'blocs': Full Power Blocs (Identity creation, I->III Principle Tiers & Upgrade, Invite), Subjects Autonomy & Annex, FDI

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")
const CharacterPortrait = preload("res://scripts/interface/core/character_portrait.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "countries"
var search_query: String = ""
var dip_filter: String = "majors"
var selected_cid: String = ""
var treaty_partner: String = ""
var partner_search: String = ""
var treaty_clauses: Array[String] = ["trade_pact"]
var treaty_weekly_payment: float = 1000.0
var _wp_refresh_pending: bool = false


## 滑块拖动时只刷新金额标签，重算接受度做 0.16s 防抖，避免每帧重建面板导致滑块被销毁。
func _schedule_treaty_refresh() -> void:
	if _wp_refresh_pending or ui_root == null or not is_instance_valid(ui_root):
		return
	var tree: SceneTree = ui_root.get_tree()
	if tree == null:
		return
	_wp_refresh_pending = true
	var t: SceneTreeTimer = tree.create_timer(0.16)
	t.timeout.connect(func():
		_wp_refresh_pending = false
		if main_ref == null or not is_instance_valid(main_ref):
			return
		if active_tab == "treaty_desk" and ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open() and ui_root.drawer_host.current_view_id == "treaty_workbench":
			_open_treaty_workbench(false)
	)


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true, tab_override: String = "", inspect_cid: String = "") -> void:
	if main_ref == null or main_ref.sim == null:
		return
	if tab_override != "" and tab_override in ["countries", "treaty_desk", "colonies", "blocs"]:
		active_tab = tab_override
	main_ref.dip_view = active_tab
	if inspect_cid != "":
		selected_cid = inspect_cid
	var sim = main_ref.sim
	if active_tab == "treaty_desk":
		_open_treaty_workbench(push_history)
		return
	var inf_net_v: int = int(round(float(sim.influence_net))) if sim.get("influence_net") != null else int(round(float(sim.influence)))
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"diplomacy",
		DrawerHost.WidthTier.TIER_L,
		"外交总署与万国关系",
		"影响力净额 %+d (可用 %.0f) · 恶名 %.1f · 使团 %d" % [inf_net_v, float(sim.influence), float(sim.infamy), sim.ongoing_diplomacy.size()],
		body,
		{"tab": active_tab, "cid": selected_cid},
		push_history
	)


func open_country_direct(cid: String, push_history: bool = true) -> void:
	## Standalone Tier S Country Inspector.
	if main_ref == null or main_ref.sim == null or not main_ref.sim.countries.has(cid):
		return
	selected_cid = cid
	main_ref.inspected_country = cid
	var sim = main_ref.sim
	var body: Control = _build_country_inspector_body(cid)
	var rel: int = int(sim.relations.get(cid, 0))
	var att_s: String = str(sim.ai_attitude(cid).get("label", "中立")) if sim.has_method("ai_attitude") else "中立"
	var rk_name: String = str(sim.country_rank_info(cid).get("name", "")) if sim.has_method("country_rank_info") else ""
	var sub_txt: String = ("本国概况 · %s" % rk_name) if cid == sim.player else ("%s · 双边关系 %+d · 态度【%s】" % [rk_name, rel, att_s])

	var extra: Array = []
	if cid != sim.player:
		var pinned: bool = ui_root.is_pinned_country(cid)
		var pbtn := Button.new()
		pbtn.name = "PinCountryBtn"
		pbtn.text = "★" if pinned else "☆"
		pbtn.theme_type_variation = "RoundNavButton"
		pbtn.modulate = Color(1.18, 1.02, 0.72, 1.0) if pinned else Color(0.88, 0.90, 0.92, 1.0)
		pbtn.custom_minimum_size = Vector2(34.0, 34.0)
		pbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbtn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pbtn.pressed.connect(func():
			ui_root.toggle_pin_country(cid)
			open_country_direct(cid, false)
		)
		TooltipBinder.bind_custom(pbtn, ui_root.tooltip_overlay, "关注该国", "加入右侧边栏「★ 星标关注」清单并持久跟踪其双边关系与动态。")
		extra.append(pbtn)

	var fbtn := Button.new()
	fbtn.text = "◎"
	fbtn.theme_type_variation = "RoundNavButton"
	fbtn.custom_minimum_size = Vector2(34.0, 34.0)
	fbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fbtn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fbtn.pressed.connect(func():
		if main_ref.atlas != null:
			main_ref.atlas.focus_country(cid)
	)
	TooltipBinder.bind_custom(fbtn, ui_root.tooltip_overlay, "聚焦该国", "将镜头平移至该国疆域中心。")
	extra.append(fbtn)
	ui_root.drawer_host.open_view(
		"country_inspector",
		DrawerHost.WidthTier.TIER_CENTER,
		sim.country_name(cid),
		sub_txt,
		body,
		{"cid": cid},
		push_history,
		extra
	)


func open_country_sub_inspector(cid: String) -> void:
	if main_ref == null or main_ref.sim == null or not main_ref.sim.countries.has(cid):
		return
	selected_cid = cid
	var sim = main_ref.sim
	var rel: int = int(sim.relations.get(cid, 0))
	var att_s: String = str(sim.ai_attitude(cid).get("label", "中立")) if sim.has_method("ai_attitude") else "中立"
	var body: Control = _build_country_inspector_body(cid)
	ui_root.drawer_host.open_sub_inspector(
		"country_" + cid,
		sim.country_name(cid),
		"双边关系 %+d · 态度【%s】" % [rel, att_s],
		body
	)


func _build_body() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	var tabs := UIComponents.make_tab_strip([
		{"id": "countries", "label": "万国关系"},
		{"id": "treaty_desk", "label": "条约拟定"},
		{"id": "colonies", "label": "海外殖民"},
		{"id": "blocs", "label": "势力集团/附庸"},
	], active_tab, func(tid: String):
		var to_treaty: bool = (tid == "treaty_desk" and active_tab != "treaty_desk")
		active_tab = tid
		main_ref.dip_view = tid
		open(to_treaty)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"countries":
			_fill_countries_tab(root)
		"colonies":
			_fill_colonies_tab(root)
		"blocs":
			_fill_blocs_tab(root)
	return root


func _fill_countries_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(470.0, 0.0)
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 0.95
	left_v.add_theme_constant_override("separation", 5)
	cols.add_child(left_v)

	var sbar := UIComponents.make_search_filter_bar(
		"搜索国家名或代码（如 大英 / 大清 / FRA）...",
		search_query,
		func(nt: String):
			search_query = nt
			open(false),
		[
			{"id": "majors", "label": "列强"},
			{"id": "allies", "label": "友好"},
			{"id": "rivals", "label": "宿敌"},
			{"id": "subjects", "label": "属国"},
			{"id": "all", "label": "全部"},
		],
		dip_filter,
		func(fid: String):
			dip_filter = fid
			open(false)
	)
	left_v.add_child(sbar)

	var sc := UIComponents.make_smooth_scroll()
	left_v.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)

	var q_l: String = search_query.strip_edges().to_lower()
	var list: Array = []
	for cid_v in sim.countries.keys():
		var cid: String = str(cid_v)
		if cid == sim.player:
			continue
		var c: Dictionary = sim.countries[cid]
		if bool(c.get("decentralized", false)) or sim.is_country_extinct(cid):
			continue
		var cname: String = sim.country_name(cid)
		if q_l != "" and not cname.to_lower().contains(q_l) and not cid.to_lower().contains(q_l):
			continue
		var rel: int = int(sim.relations.get(cid, 0))
		var prest: int = int(sim.country_prestige(cid)) if sim.has_method("country_prestige") else int(c.get("prestige", 0))
		var is_sub: bool = str(c.get("subject_of", "")) == sim.player
		if q_l == "":
			if dip_filter == "rivals" and not (cid in sim.rivals):
				continue
			elif dip_filter == "allies" and rel < 20 and not (cid in sim.alliances) and not (cid in sim.defensive_pacts):
				continue
			elif dip_filter == "subjects" and not is_sub:
				continue
		list.append({"cid": cid, "name": cname, "rel": rel, "prestige": prest})

	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.prestige) > int(b.prestige))
	if q_l == "" and dip_filter == "majors" and list.size() > 28:
		list = list.slice(0, 28)

	if selected_cid == "" or selected_cid == sim.player or not sim.countries.has(selected_cid):
		selected_cid = str(list[0].cid) if not list.is_empty() else ("GBR" if sim.player != "GBR" and sim.countries.has("GBR") else "")

	# Embedded Right Column: Country Dossier & Diplomatic Actions
	var right_p := PanelContainer.new()
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_p.size_flags_stretch_ratio = 1.15
	right_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_p.add_theme_stylebox_override("panel", vtheme.drawer_shell_style())
	cols.add_child(right_p)
	var rp_pad := MarginContainer.new()
	rp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp_pad.add_theme_constant_override("margin_left", 12)
	rp_pad.add_theme_constant_override("margin_right", 12)
	rp_pad.add_theme_constant_override("margin_top", 10)
	rp_pad.add_theme_constant_override("margin_bottom", 10)
	right_p.add_child(rp_pad)
	var rp_v := VBoxContainer.new()
	rp_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp_v.add_theme_constant_override("separation", 6)
	rp_pad.add_child(rp_v)

	if selected_cid != "" and sim.countries.has(selected_cid):
		var rel_s: int = int(sim.relations.get(selected_cid, 0))
		var att_s2: String = str(sim.ai_attitude(selected_cid).get("label", "中立")) if sim.has_method("ai_attitude") else "中立"
		var rh_row := HBoxContainer.new()
		rh_row.add_theme_constant_override("separation", 6)
		rp_v.add_child(rh_row)
		var r_title := Label.new()
		r_title.text = "%s · 双边关系 %+d · 态度【%s】" % [sim.country_name(selected_cid), rel_s, att_s2]
		r_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_title.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
		r_title.add_theme_font_override("font", vtheme.font("display"))
		r_title.add_theme_font_size_override("font_size", 14)
		rh_row.add_child(r_title)
		var cap_sel: String = selected_cid
		var pinned_c: bool = ui_root.is_pinned_country(cap_sel)
		var pbtn_c := Button.new()
		pbtn_c.text = "★ 关注" if pinned_c else "☆ 关注"
		pbtn_c.theme_type_variation = "CompactPillActive" if pinned_c else "CompactPillButton"
		pbtn_c.custom_minimum_size = Vector2(68.0, 24.0)
		pbtn_c.pressed.connect(func():
			ui_root.toggle_pin_country(cap_sel)
			open(false)
		)
		rh_row.add_child(pbtn_c)
		var fbtn_c := Button.new()
		fbtn_c.text = "◎ 定位"
		fbtn_c.theme_type_variation = "CompactPillButton"
		fbtn_c.custom_minimum_size = Vector2(64.0, 24.0)
		fbtn_c.pressed.connect(func():
			if main_ref.atlas != null:
				main_ref.atlas.focus_country(cap_sel)
		)
		rh_row.add_child(fbtn_c)
		var insp_body := _build_country_inspector_body(selected_cid)
		insp_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rp_v.add_child(insp_body)

	if list.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "diplomacy", "无匹配的外交国家",
			"当前搜索或分组条件下没有国家，可清除搜索词查看列强与邻国。"
		))
		return

	for i in range(list.size()):
		var it: Dictionary = list[i]
		var cid: String = str(it.cid)
		var cmeta: Dictionary = sim.countries.get(cid, {})
		var rel: int = int(it.rel)
		var is_sel: bool = (cid == selected_cid)
		var rk_info: Dictionary = sim.country_rank_info(cid) if sim.has_method("country_rank_info") else {}
		var rk_short: String = str(rk_info.get("short", ""))

		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, is_sel))
		TooltipBinder.bind_entity(rpnl, ui_root.tooltip_overlay, "country", cid)
		vb.add_child(rpnl)

		var btn := Button.new()
		btn.theme_type_variation = "GhostButton"
		btn.custom_minimum_size = Vector2(0.0, 29.0)
		var cap_c: String = cid
		btn.pressed.connect(func():
			selected_cid = cap_c
			open(false)
		)
		rpnl.add_child(btn)

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.add_theme_constant_override("separation", 5)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hb)

		var fb := FlagBadge.new(cid, Vector2(27.0, 18.0))
		fb.set_country(cid, cmeta)
		fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(fb)

		var nm := Label.new()
		nm.text = str(it.name)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_sel else Vic3Theme.TEXT_TITLE)
		nm.add_theme_font_size_override("font_size", 12)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(nm)

		# Compact Treaty Tag Symbols
		var pact_s: String = ""
		if cid in sim.alliances:
			pact_s += "盟"
		elif cid in sim.defensive_pacts:
			pact_s += "防"
		if cid in sim.trade_pacts:
			pact_s += "商"
		if cid in sim.treaty_ports:
			pact_s += "港"
		if cid in sim.investment_rights:
			pact_s += "资"
		if cid in sim.embargoes:
			pact_s += "禁"
		if pact_s != "":
			hb.add_child(UIComponents.make_badge(pact_s, Vic3Theme.RED if "禁" in pact_s else Vic3Theme.ENTITY_CYAN, false, 9))

		if rk_short != "":
			hb.add_child(UIComponents.make_badge(rk_short, Vic3Theme.BRASS_BRIGHT if rk_short == "列强" else Vic3Theme.TEXT_MUTED, false, 9))

		var rl := Label.new()
		rl.text = "%+d" % rel
		rl.custom_minimum_size = Vector2(36.0, 0.0)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rl.add_theme_color_override("font_color", Vic3Theme.GREEN if rel >= 20 else (Vic3Theme.RED if rel <= -20 else Vic3Theme.TEXT_BODY))
		rl.add_theme_font_size_override("font_size", 11)
		rl.add_theme_font_override("font", vtheme.font("numbers"))
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(rl)


func _build_country_inspector_body(cid: String) -> Control:
	var sim = main_ref.sim
	var c: Dictionary = sim.countries.get(cid, {})
	var is_self: bool = (cid == sim.player)

	var sc := UIComponents.make_smooth_scroll()
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	# Flag + Top KPI Strip
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)
	var fb_big := FlagBadge.new(cid, Vector2(60.0, 40.0), true)
	fb_big.set_country(cid, c)
	hdr.add_child(fb_big)

	var stat_v := VBoxContainer.new()
	stat_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_v.add_theme_constant_override("separation", 2)
	hdr.add_child(stat_v)
	var gdp_v: float = Vic3Theme.country_gdp_pounds(sim, cid)
	var pop_v: float = float(sim.country_pop(cid)) if sim.has_method("country_pop") else float(c.get("population", 0.0))
	var prest: int = int(sim.country_prestige(cid)) if sim.has_method("country_prestige") else int(c.get("prestige", 0))
	var l1 := Label.new()
	l1.text = "GDP %s · 人口 %s · 威望 %d" % [Vic3Theme.money(gdp_v), Vic3Theme.pop_str(pop_v), prest]
	l1.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	l1.add_theme_font_size_override("font_size", 12)
	stat_v.add_child(l1)

	var rk_info: Dictionary = sim.country_rank_info(cid) if sim.has_method("country_rank_info") else {}
	var ruler_d: Dictionary = DiplomacyEngine.effective_ruler(sim, cid)
	var suz: String = str(c.get("subject_of", ""))
	var l2 := Label.new()
	var suz_s: String = ("宗主：%s" % sim.country_name(suz)) if suz != "" else ("已受承认" if sim.is_recognized(cid) else "未受承认政权")
	var rul_s: String = ("元首：%s" % str(ruler_d.get("name", ""))) if not ruler_d.is_empty() else ""
	l2.text = "%s · %s %s" % [str(rk_info.get("name", str(c.get("government", "主权国")))), suz_s, ("· " + rul_s) if rul_s != "" else ""]
	l2.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	l2.add_theme_font_size_override("font_size", 10)
	stat_v.add_child(l2)
	if not ruler_d.is_empty():
		hdr.add_child(CharacterPortrait.make_framed(vtheme, ruler_d, Vector2(42.0, 48.0), cid, "ruler", ui_root.tooltip_overlay))

	var lev_v: float = float(sim.country_leverage.get(cid, 0.0))
	var ob_v: int = int(sim.obligations.get(cid, 0))
	var truce_v: int = int(sim.truces.get(cid, 0))
	var army_n: int = int(sim.army) if is_self else int(c.get("army", 0))
	var navy_n: int = int(sim.navy) if is_self else int(c.get("navy", 0))

	var badge_flow := HFlowContainer.new()
	badge_flow.add_theme_constant_override("h_separation", 4)
	badge_flow.add_theme_constant_override("v_separation", 4)
	vb.add_child(badge_flow)
	badge_flow.add_child(UIComponents.make_badge("陆军 %d 旅 / 海军 %d 舰" % [army_n, navy_n], Vic3Theme.TEXT_TITLE, false, 10))
	if sim.has_method("active_wars_for_country"):
		for w_v in sim.active_wars_for_country(cid):
			if w_v is Dictionary:
				var foe_c: String = str(w_v.get("enemy", ""))
				badge_flow.add_child(UIComponents.make_badge("⚔ 交战中：vs %s" % sim.country_name(foe_c), Vic3Theme.RED, true, 10))
	if not is_self:
		badge_flow.add_child(UIComponents.make_badge("我方杠杆 %.0f%%" % lev_v, Vic3Theme.BRASS_BRIGHT, lev_v >= 50.0, 10))
		if ob_v > 0:
			badge_flow.add_child(UIComponents.make_badge("欠我 %d 份人情" % ob_v, Vic3Theme.GREEN, true, 10))
		if truce_v > 0:
			badge_flow.add_child(UIComponents.make_badge("停战期剩 %d 周" % truce_v, Vic3Theme.AMBER, true, 10))

	if is_self:
		vb.add_child(UIComponents.make_flat_row(vtheme, "内阁合法性", "%d%%" % int(sim.legitimacy()), Vic3Theme.GREEN, false, ui_root.tooltip_overlay, "tip:legitimacy"))
		vb.add_child(UIComponents.make_flat_row(vtheme, "国库现款 / 周净额", "%s (%s)" % [Vic3Theme.money(float(sim.treasury)), Vic3Theme.money(float(sim.balance), true)], Vic3Theme.BRASS_BRIGHT, true, ui_root.tooltip_overlay, "tip:treasury"))
		vb.add_child(UIComponents.make_flat_row(vtheme, "生活水平 / 识字率", "%.1f / %.1f%%" % [float(sim.sol), float(sim.literacy)], Vic3Theme.BLUE, false))
		return sc

	# 4 Clean Collapsible Diplomatic Action Groups
	var rel: int = int(sim.relations.get(cid, 0))
	var ongoing: bool = sim.ongoing_diplomacy.has(cid)
	var is_rival: bool = cid in sim.rivals
	var cap_c: String = cid

	var sec_rel: Dictionary = UIComponents.make_collapsible_section(vtheme, "外交渗透与关系", "%+d" % rel, true)
	vb.add_child(sec_rel.root)
	_add_dip_action(sec_rel.body, "撤回改善关系使团" if ongoing else "派遣使团：改善双边关系", not ongoing, func():
		main_ref.diplomatic_action(cap_c)
		_refresh_after_country_action(cap_c)
	, "quill")
	_add_dip_action(sec_rel.body, "恶化双边外交关系", false, func():
		main_ref.damage_relations_action(cap_c)
		_refresh_after_country_action(cap_c)
	, "warning")
	_add_dip_action(sec_rel.body, "解除外交宿敌" if is_rival else "宣称宿敌 (+15 影响力容量)", false, func():
		main_ref.toggle_rival_action(cap_c)
		_refresh_after_country_action(cap_c)
	, "swords")

	var sec_tr: Dictionary = UIComponents.make_collapsible_section(vtheme, "双边条约与制裁", "", true)
	vb.add_child(sec_tr.root)
	_add_dip_action(sec_tr.body, "起草外交条约（多条款条约工作台）", true, func():
		treaty_partner = cap_c
		active_tab = "treaty_desk"
		_open_treaty_workbench(true)
	, "diploma")
	_add_dip_action(sec_tr.body, ("解除贸易禁运 ✓") if (cid in sim.embargoes) else "全面贸易禁运制裁", cid in sim.embargoes, func():
		main_ref.sign_treaty(cap_c, "embargo")
		_refresh_after_country_action(cap_c)
	, "lock")
	var active_pacts: Array = []
	for pd in [
		["trade_pact", "互惠商业协定", cid in sim.trade_pacts, "trade"],
		["investment_rights", "对方向我方开放投资权", cid in sim.investment_rights, "factory"],
		["grant_investment_rights", "已授予对方投资权", cid in sim.granted_investment_rights, "factory"],
		["treaty_port", "通商口岸特权", cid in sim.treaty_ports, "anchor"],
		["defensive_pact", "共同防御协定", cid in sim.defensive_pacts, "shield"],
		["alliance", "全面军事攻守同盟", cid in sim.alliances, "crown"],
		["guarantee_independence", "独立主权保障", cid in sim.guarantees, "laurel"],
		["bankroll", "每周财政资助", cid in sim.bankrolls, "banknote"],
		["weekly_payment", "条约每周拨款 (£%d/周 · 余%d周)" % [int(round(float(sim.treaty_payments.get(cid, {}).get("weekly", 0.0)))), int(sim.treaty_payments.get(cid, {}).get("weeks_left", 0))], sim.treaty_payments.has(cid), "coin"],
	]:
		if bool(pd[2]):
			active_pacts.append(pd)
	if not active_pacts.is_empty():
		sec_tr.body.add_child(UIComponents.make_badge("当前已生效双边条约 (%d)" % active_pacts.size(), Vic3Theme.CONCEPT_GOLD, false, 10))
		for ap in active_pacts:
			var ap_id: String = str(ap[0])
			var ap_nm: String = str(ap[1])
			var ap_ic: String = str(ap[3])
			_add_dip_action(sec_tr.body, "解除：%s ✓" % ap_nm, true, func():
				main_ref.sign_treaty(cap_c, ap_id)
				_refresh_after_country_action(cap_c)
			, ap_ic)

	var sec_bloc: Dictionary = UIComponents.make_collapsible_section(vtheme, "外交杠杆与势力集团", "%.0f%%" % lev_v, true)
	vb.add_child(sec_bloc.root)
	_add_dip_action(sec_bloc.body, "外交渗透构筑杠杆（当前 %.0f%%）" % lev_v, false, func():
		main_ref.build_leverage(cap_c)
		_refresh_after_country_action(cap_c)
	, "spyglass")
	if sim.power_bloc is Dictionary and not (sim.power_bloc as Dictionary).is_empty():
		var in_bloc: bool = cap_c in Array(sim.power_bloc.get("members", []))
		_add_dip_action(sec_bloc.body, "已在本国势力集团成员中 ✓" if in_bloc else ("邀请加入《%s》" % str(sim.power_bloc.get("name", "势力集团"))), not in_bloc, func():
			if not in_bloc:
				main_ref.invite_to_bloc(cap_c)
				_refresh_after_country_action(cap_c)
		, "globe")

	var sec_war: Dictionary = UIComponents.make_collapsible_section(vtheme, "领土争端与外交博弈", "", true)
	vb.add_child(sec_war.root)
	var def_r: String = str(c.get("default_region", ""))
	if def_r == "":
		for rid_v in sim.owners.keys():
			if str(sim.owners[rid_v]) == cid:
				def_r = str(rid_v)
				break
	if def_r != "":
		var play_b := Button.new()
		play_b.text = "发起领土外交博弈（首要目标：%s）" % str(sim.regions_meta.get(def_r, {}).get("name", def_r))
		play_b.theme_type_variation = "DangerButton"
		play_b.pressed.connect(func():
			main_ref.begin_play(cap_c, def_r)
			ui_root.switch_to_military()
		)
		TooltipBinder.bind_concept(play_b, ui_root.tooltip_overlay, "diplomatic_play")
		(sec_war.body as VBoxContainer).add_child(play_b)

	return sc


func _refresh_after_country_action(cid: String) -> void:
	if ui_root.drawer_host.current_view_id == "country_inspector":
		open_country_direct(cid, false)
	else:
		selected_cid = cid
		open(false)


func _add_dip_action(parent: VBoxContainer, label: String, primary: bool, cb: Callable, icon_key: String = "") -> void:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(0.0, 26.0)
	if primary:
		b.theme_type_variation = "TimberButton"
	b.add_theme_font_size_override("font_size", 11)
	if icon_key != "" and vtheme != null:
		var itex: Texture2D = vtheme.icon_texture(icon_key)
		if itex != null:
			b.icon = itex
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 14)
			b.add_theme_constant_override("h_separation", 8)
			b.add_theme_color_override("icon_normal_color", Vic3Theme.tint_for_icon(icon_key))
			b.add_theme_color_override("icon_hover_color", Color("#fff4d4"))
	b.pressed.connect(cb)
	parent.add_child(b)


func _open_treaty_workbench(push_history: bool) -> void:
	## Authentic Victoria 3 Centered 3-Panel Parchment Treaty Workbench (14 Real Articles!).
	var sim = main_ref.sim
	if treaty_partner == "" or treaty_partner == sim.player or not sim.countries.has(treaty_partner) or bool(sim.countries[treaty_partner].get("decentralized", false)):
		var mt: String = str(main_ref.treaty_target_cid) if main_ref.get("treaty_target_cid") != null else ""
		if mt != "" and mt != sim.player and sim.countries.has(mt):
			treaty_partner = mt
		else:
			for cid_v in ["GBR", "FRA", "PRU", "MEX", "RUS", "USA"]:
				if str(cid_v) != sim.player and sim.countries.has(cid_v):
					treaty_partner = str(cid_v)
					break
	main_ref.treaty_target_cid = treaty_partner
	# 与旧版条约台/签署流程共用 main 上的金额，避免滑块选完仍按默认 £1000 结算。
	if main_ref.get("treaty_weekly_payment") != null:
		treaty_weekly_payment = clampf(float(main_ref.treaty_weekly_payment), 500.0, 20000.0)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)

	var back_tabs := UIComponents.make_tab_strip([
		{"id": "countries", "label": "← 返回万国关系"},
		{"id": "treaty_desk", "label": "多条款联合条约起草台（支持双向筹码互换）"},
	], "treaty_desk", func(tid: String):
		if tid == "countries":
			active_tab = "countries"
			main_ref.dip_view = "countries"
			if ui_root != null and ui_root.drawer_host != null and not ui_root.drawer_host.history_stack.is_empty() and str(ui_root.drawer_host.history_stack[ui_root.drawer_host.history_stack.size() - 1].get("view_id", "")) == "diplomacy":
				ui_root.drawer_host.go_back()
			else:
				open(false)
	, vtheme)
	root.add_child(back_tabs)

	var draft_opts := {"weekly_payment": treaty_weekly_payment}
	var articles: Array = DiplomacyEngine.treaty_workbench_articles()
	var ev: Dictionary = sim.evaluate_treaty_draft(treaty_partner, treaty_clauses, draft_opts)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	root.add_child(cols)

	# Helper to add clause chips cleanly with dynamic per-country acceptance weights
	var add_clause_group := func(target_vb: VBoxContainer, cats: Array):
		for cat_def in cats:
			target_vb.add_child(UIComponents.make_badge(str(cat_def.title), Vic3Theme.CONCEPT_GOLD, false, 10))
			for cl_v in articles:
				var cl: Dictionary = cl_v
				if str(cl.get("cat", "")) != str(cat_def.cat):
					continue
				var cl_id: String = str(cl.get("id", ""))
				var avail: Dictionary = DiplomacyEngine.is_treaty_clause_available(sim, treaty_partner, cl_id)
				var ok_avail: bool = bool(avail.get("ok", true))
				var picked: bool = cl_id in treaty_clauses
				var acc_i: int = DiplomacyEngine.treaty_clause_acceptance(sim, treaty_partner, cl_id, draft_opts)
				var cb := Button.new()
				var cl_title_s: String = ("每周支付 £%d" % int(round(treaty_weekly_payment))) if cl_id == "weekly_payment" else str(cl.get("name", cl_id))
				cb.text = "%s %s (%+d)" % ["✓" if picked else ("+" if ok_avail else "—"), cl_title_s, acc_i]
				cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				cb.clip_text = true
				cb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				cb.theme_type_variation = "ActiveButton" if picked else "Button"
				cb.disabled = not ok_avail
				cb.custom_minimum_size = Vector2(0.0, 26.0)
				cb.add_theme_font_size_override("font_size", 11)
				var tip_desc: String = str(cl.get("desc", "")) + ("\n[%s]" % str(avail.get("reason", "")) if not ok_avail else "")
				TooltipBinder.bind_custom(cb, ui_root.tooltip_overlay, cl_title_s, tip_desc, "对%s接受度影响 %+d · 耗影响力 %.0f" % [sim.country_name(treaty_partner), acc_i, float(cl.get("inf", 0.0))])
				var cap_id: String = cl_id
				cb.pressed.connect(func():
					if cap_id in treaty_clauses:
						treaty_clauses.erase(cap_id)
					else:
						if cap_id == "alliance" and ("defensive_pact" in treaty_clauses):
							treaty_clauses.erase("defensive_pact")
						elif cap_id == "defensive_pact" and ("alliance" in treaty_clauses):
							treaty_clauses.erase("alliance")
						treaty_clauses.append(cap_id)
					main_ref.treaty_draft_clauses = treaty_clauses.duplicate()
					_open_treaty_workbench(false)
				)
				target_vb.add_child(cb)
				if cl_id == "weekly_payment" and ok_avail:
					# 支付金额改为滑块（范围与后端 clamp 一致：£500 ~ £20000，步长 £500）。
					var wp_row := HBoxContainer.new()
					wp_row.add_theme_constant_override("separation", 6)
					var amt_lbl := Label.new()
					amt_lbl.text = "£%d / 周" % int(round(treaty_weekly_payment))
					amt_lbl.custom_minimum_size = Vector2(82.0, 0.0)
					amt_lbl.add_theme_font_size_override("font_size", 10)
					amt_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
					wp_row.add_child(amt_lbl)

					var amt_slider := HSlider.new()
					amt_slider.min_value = 500.0
					amt_slider.max_value = 20000.0
					amt_slider.step = 500.0
					amt_slider.value = clampf(treaty_weekly_payment, 500.0, 20000.0)
					amt_slider.scrollable = true
					amt_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					amt_slider.custom_minimum_size = Vector2(120.0, 22.0)
					amt_slider.add_theme_stylebox_override("slider", Vic3Theme.flat_box(Color(0.10, 0.16, 0.17, 0.95), Vic3Theme.BRASS_DIM, 1, 4, 6, 2))
					amt_slider.add_theme_stylebox_override("grabber_area", Vic3Theme.flat_box(Color(0.42, 0.33, 0.16, 0.98), Vic3Theme.BRASS_BRIGHT, 1, 4, 6, 2))
					amt_slider.value_changed.connect(func(v: float):
						treaty_weekly_payment = clampf(v, 500.0, 20000.0)
						main_ref.treaty_weekly_payment = treaty_weekly_payment
						amt_lbl.text = "£%d / 周" % int(round(treaty_weekly_payment))
						cl_title_s = "每周支付 £%d" % int(round(treaty_weekly_payment))
						cb.text = "%s %s (%+d)" % ["✓" if picked else "+", cl_title_s, acc_i]
						if not ("weekly_payment" in treaty_clauses):
							treaty_clauses.append("weekly_payment")
							main_ref.treaty_draft_clauses = treaty_clauses.duplicate()
						_schedule_treaty_refresh()
					)
					wp_row.add_child(amt_slider)
					target_vb.add_child(wp_row)

	# LEFT COLUMN: Our Concessions / Offers & Mutual Agreements
	var left_col := PanelContainer.new()
	left_col.custom_minimum_size = Vector2(246.0, 0.0)
	left_col.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
	cols.add_child(left_col)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left_col.add_child(lv)
	var lh := Label.new()
	lh.text = "我方筹码与互惠 (%s)" % sim.country_name()
	lh.add_theme_color_override("font_color", Vic3Theme.GREEN)
	lh.add_theme_font_override("font", vtheme.font("display"))
	lv.add_child(lh)
	lv.add_child(UIComponents.make_ornamental_divider(vtheme))

	var art_sc := UIComponents.make_smooth_scroll()
	lv.add_child(art_sc)
	var art_vb := VBoxContainer.new()
	art_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_vb.add_theme_constant_override("separation", 4)
	art_sc.add_child(art_vb)
	add_clause_group.call(art_vb, [
		{"cat": "offer", "title": "我方提供利益筹码"},
		{"cat": "mutual", "title": "双边互惠共缔条款"},
	])

	# CENTER COLUMN: Deckled Vellum Parchment Treaty Document + Live Acceptance Breakdown
	var parchment := PanelContainer.new()
	parchment.custom_minimum_size = Vector2(360.0, 0.0)
	parchment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parchment.add_theme_stylebox_override("panel", vtheme.parchment_style(22.0, 16.0))
	cols.add_child(parchment)

	var pv := VBoxContainer.new()
	pv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_theme_constant_override("separation", 8)
	parchment.add_child(pv)

	var flags_row := HBoxContainer.new()
	flags_row.alignment = BoxContainer.ALIGNMENT_CENTER
	flags_row.add_theme_constant_override("separation", 14)
	pv.add_child(flags_row)
	var fb_self := FlagBadge.new(sim.player, Vector2(54.0, 36.0), true)
	fb_self.set_country(sim.player, sim.countries.get(sim.player, {}))
	flags_row.add_child(fb_self)
	var title_doc := Label.new()
	title_doc.text = "《%s—%s 联合条约草案》" % [sim.country_name(), sim.country_name(treaty_partner)]
	title_doc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_doc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_doc.clip_text = true
	title_doc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_doc.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
	title_doc.add_theme_font_override("font", vtheme.font("display"))
	title_doc.add_theme_font_size_override("font_size", 15)
	flags_row.add_child(title_doc)
	var fb_part := FlagBadge.new(treaty_partner, Vector2(54.0, 36.0), true)
	fb_part.set_country(treaty_partner, sim.countries.get(treaty_partner, {}))
	flags_row.add_child(fb_part)

	pv.add_child(UIComponents.make_ornamental_divider(vtheme))

	var cl_scroll := UIComponents.make_smooth_scroll()
	pv.add_child(cl_scroll)
	var cl_box := VBoxContainer.new()
	cl_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl_box.add_theme_constant_override("separation", 6)
	cl_scroll.add_child(cl_box)

	var valid_clauses: Array = Array(ev.get("valid_clauses", []))
	if valid_clauses.is_empty():
		var empty_l := Label.new()
		empty_l.text = "请从左侧加入我方筹码/互惠条款，或从右侧勾选向对方索取的利益特权。"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_color_override("font_color", Color("#5e4d3a"))
		cl_box.add_child(empty_l)
	else:
		for aid_v in valid_clauses:
			var aid_s: String = str(aid_v)
			var spec_c: Dictionary = DiplomacyEngine.get_treaty_article_spec(aid_s)
			var dyn_acc: int = DiplomacyEngine.treaty_clause_acceptance(sim, treaty_partner, aid_s, draft_opts)
			var c_label_s: String = ("每周支付 £%d（52 周）" % int(round(treaty_weekly_payment))) if aid_s == "weekly_payment" else str(spec_c.get("name", aid_s))
			var cl_row := Label.new()
			cl_row.text = "• %s (%+d 意愿 · %.0f 影响力) — %s" % [
				c_label_s,
				dyn_acc,
				float(spec_c.get("inf", 0.0)),
				str(spec_c.get("desc", "")),
			]
			cl_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cl_row.add_theme_color_override("font_color", Vic3Theme.PARCHMENT_INK)
			cl_row.add_theme_font_size_override("font_size", 12)
			cl_box.add_child(cl_row)

	# Evaluation Breakdown Box on Parchment
	var net_acc: int = int(ev.get("net_acceptance", 0))
	var accept_prob: float = float(ev.get("accept_prob", 0.0))
	var prob_pct: int = int(round(accept_prob * 100.0))
	var guaranteed: bool = bool(ev.get("guaranteed", false))
	var inf_cost: float = float(ev.get("inf_cost", 0.0))
	var disc_pct: int = int(ev.get("discount_pct", 0))
	var cash_c: float = float(ev.get("cash_cost", 0.0))
	var wp_c: float = float(ev.get("weekly_payment_cost", 0.0))
	var can_rat: bool = bool(ev.get("can_ratify", false))

	var eval_card := PanelContainer.new()
	eval_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.84, 0.78, 0.65, 0.55), Color("#8c7350"), 1, 4, 10, 6))
	pv.add_child(eval_card)
	var ev_v := VBoxContainer.new()
	ev_v.add_theme_constant_override("separation", 4)
	eval_card.add_child(ev_v)

	var sum_l := Label.new()
	var cash_txt: String = (" · 现金变动 %s" % Vic3Theme.money(-cash_c, true)) if absf(cash_c) > 0.1 else ""
	var wp_txt: String = (" · 周付 -£%d" % int(round(wp_c))) if wp_c > 0.1 else ""
	var disc_txt: String = (" (含联签 -%d%% 折扣)" % disc_pct) if disc_pct > 0 else ""
	var prob_txt: String = "必定通过 (100%)" if guaranteed else ("通过率 %d%% (≥+30 必过)" % prob_pct)
	sum_l.text = "净接受度：%s%d · %s · 影响力：%.0f%s%s%s" % ["+" if net_acc >= 0 else "", net_acc, prob_txt, inf_cost, disc_txt, cash_txt, wp_txt]
	sum_l.clip_text = true
	sum_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sum_l.add_theme_color_override("font_color", Color("#225c2b") if guaranteed else (Color("#8f5f16") if net_acc >= 0 else Color("#8f241e")))
	sum_l.add_theme_font_override("font", vtheme.font("display"))
	sum_l.add_theme_font_size_override("font_size", 13)
	ev_v.add_child(sum_l)

	var f_flow := HFlowContainer.new()
	f_flow.add_theme_constant_override("h_separation", 4)
	f_flow.add_theme_constant_override("v_separation", 3)
	ev_v.add_child(f_flow)
	for fac_v in Array(ev.get("factors", [])):
		var fac: Dictionary = fac_v
		var fv: int = int(fac.get("val", 0))
		f_flow.add_child(UIComponents.make_badge("%s %+d" % [str(fac.get("label", "")), fv], Vic3Theme.GREEN if fv >= 0 else Vic3Theme.RED, true, 10))

	if not can_rat and str(ev.get("error", "")) != "":
		var err_l := Label.new()
		err_l.text = "阻塞原因：" + str(ev.get("error", ""))
		err_l.clip_text = true
		err_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		err_l.add_theme_color_override("font_color", Color("#8f241e"))
		err_l.add_theme_font_size_override("font_size", 11)
		ev_v.add_child(err_l)
	elif can_rat and str(ev.get("warning", "")) != "":
		var warn_l := Label.new()
		warn_l.text = str(ev.get("warning", ""))
		warn_l.clip_text = true
		warn_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		warn_l.add_theme_color_override("font_color", Color("#8a5812"))
		warn_l.add_theme_font_size_override("font_size", 11)
		ev_v.add_child(warn_l)

	var send_row := HBoxContainer.new()
	send_row.add_theme_constant_override("separation", 10)
	send_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_child(send_row)

	if vtheme.icon_texture("wax_seal") != null:
		send_row.add_child(Vic3Theme.make_tinted_icon(vtheme, "wax_seal", 26.0, Color("#a32e24")))

	var send_b := Button.new()
	if not can_rat:
		send_b.text = "草案未满足发送条件"
	elif guaranteed:
		send_b.text = "正式递交条约草案（必定通过 · 耗 %.0f 影响力）" % inf_cost
	else:
		send_b.text = "尝试递交条约草案（通过率 %d%% · 耗 %.0f 影响力）" % [prob_pct, inf_cost]
	send_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_b.clip_text = true
	send_b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	send_b.theme_type_variation = "PrimaryButton"
	send_b.custom_minimum_size = Vector2(0.0, 38.0)
	send_b.disabled = not can_rat
	send_b.pressed.connect(func():
		main_ref.treaty_target_cid = treaty_partner
		main_ref.treaty_draft_clauses = treaty_clauses.duplicate()
		var res: Dictionary = sim.ratify_treaty_draft(treaty_partner, treaty_clauses, draft_opts)
		if bool(res.get("ok", false)):
			treaty_clauses.clear()
			main_ref.treaty_draft_clauses = []
			main_ref.notify("已正式签署 %s！" % str(res.get("treaty_title", "联合条约")))
		elif sim.last_error != "":
			main_ref.notify(sim.last_error)
		_open_treaty_workbench(false)
	)
	send_row.add_child(send_b)

	var clr_b := Button.new()
	clr_b.text = "清空"
	clr_b.custom_minimum_size = Vector2(60.0, 38.0)
	clr_b.pressed.connect(func():
		treaty_clauses.clear()
		main_ref.treaty_draft_clauses = []
		_open_treaty_workbench(false)
	)
	send_row.add_child(clr_b)

	# RIGHT COLUMN: Demands & Concessions Extracted FROM Partner Country
	var right_col := PanelContainer.new()
	right_col.custom_minimum_size = Vector2(246.0, 0.0)
	right_col.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
	cols.add_child(right_col)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right_col.add_child(rv)
	var rlh := Label.new()
	rlh.text = "向%s索取利益" % sim.country_name(treaty_partner)
	rlh.add_theme_color_override("font_color", Vic3Theme.AMBER)
	rlh.add_theme_font_override("font", vtheme.font("display"))
	rv.add_child(rlh)
	rv.add_child(UIComponents.make_ornamental_divider(vtheme))

	var dem_sc := UIComponents.make_smooth_scroll()
	rv.add_child(dem_sc)
	var dem_vb := VBoxContainer.new()
	dem_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dem_vb.add_theme_constant_override("separation", 4)
	dem_sc.add_child(dem_vb)
	add_clause_group.call(dem_vb, [
		{"cat": "demand", "title": "向对方索取特权与利益"},
	])

	ui_root.drawer_host.open_view(
		"treaty_workbench",
		DrawerHost.WidthTier.TIER_TREATY,
		"外交条约起草台",
		"%s ↔ %s" % [sim.country_name(), sim.country_name(treaty_partner)],
		root,
		{"partner": treaty_partner},
		push_history
	)


func _fill_colonies_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	parent.add_child(split)

	var l_sc := UIComponents.make_smooth_scroll()
	l_sc.custom_minimum_size = Vector2(460.0, 0.0)
	split.add_child(l_sc)
	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 6)
	l_sc.add_child(lvb)

	var col_law: String = sim.active_law_in_group("colonization") if sim.has_method("active_law_in_group") else ""
	var gpool: Dictionary = sim.colonial_growth_pool() if sim.has_method("colonial_growth_pool") else {"pool": 0.0, "active": 0, "per_colony": 0.0}
	var used_int: int = sim.declared_interests.size()
	var max_int: int = sim.max_declared_interests() if sim.has_method("max_declared_interests") else 4
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 6)
	lvb.add_child(hdr_hb)
	hdr_hb.add_child(UIComponents.make_badge("现行殖民法：%s" % str(Data.LAWS.get(col_law, {}).get("name", "未定")), Vic3Theme.CONCEPT_GOLD, false, 10))
	hdr_hb.add_child(UIComponents.make_badge("战略利益 %d/%d" % [used_int, max_int], Vic3Theme.BLUE if used_int < max_int else Vic3Theme.AMBER, false, 10))
	var cong_b := Button.new()
	cong_b.text = "召开殖民会议"
	cong_b.theme_type_variation = "TimberButton"
	cong_b.custom_minimum_size = Vector2(0.0, 26.0)
	cong_b.add_theme_font_size_override("font_size", 10)
	cong_b.pressed.connect(func():
		main_ref._dispatch_action("hold_colonial_congress", [])
		open(false)
	)
	hdr_hb.add_child(cong_b)

	lvb.add_child(UIComponents.make_flat_row(
		vtheme,
		"殖民成长总池 · 无据点上限",
		"%.0f%%/周 ÷ %d 活跃据点 ≈ %.1f%%/格/周" % [float(gpool.get("pool", 0.0)), int(gpool.get("active", 0)), float(gpool.get("per_colony", 0.0))],
		Vic3Theme.GREEN if float(gpool.get("pool", 0.0)) > 0.0 else Vic3Theme.RED,
		false
	))

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 6)
	lvb.add_child(cta_row)
	var cta := Button.new()
	cta.text = "◎ 启动「殖民透镜」在地图点选殖民"
	cta.theme_type_variation = "PrimaryButton"
	cta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cta.custom_minimum_size = Vector2(0.0, 32.0)
	cta.pressed.connect(func():
		if ui_root.bottom_lens != null:
			ui_root.bottom_lens.arm_colonize_tool()
	)
	TooltipBinder.bind_concept(cta, ui_root.tooltip_overlay, "colonization")
	cta_row.add_child(cta)
	var cta_int := Button.new()
	cta_int.text = "★ 地图战略利益"
	cta_int.theme_type_variation = "TimberButton"
	cta_int.custom_minimum_size = Vector2(118.0, 32.0)
	cta_int.pressed.connect(func():
		if ui_root.bottom_lens != null and ui_root.bottom_lens.has_method("arm_interest_tool"):
			ui_root.bottom_lens.arm_interest_tool()
	)
	cta_row.add_child(cta_int)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	sc.add_child(vb)

	var active_state_summaries: Array[Dictionary] = DiplomacyEngine.active_state_colony_summaries(sim)
	lvb.add_child(UIComponents.make_section_header(vtheme, "正在拓殖中的海外州域 (%d 州 · 不限数量)" % active_state_summaries.size()))
	for sum_v in active_state_summaries:
		var sum_c: Dictionary = sum_v
		var crid: String = str(sum_c.get("primary_rid", ""))
		if crid == "":
			continue
		var crnm: String = str(sum_c.get("state_name", sim.regions_meta.get(crid, {}).get("name", crid)))
		var total_p: int = int(sum_c.get("total_provinces", 4))
		var claimed_p: int = int(sum_c.get("claimed_provinces", 1))
		var prog_s: float = float(sum_c.get("progress", 0.0))
		var paused_int: bool = bool(sum_c.get("paused_interest", false))
		var parts_n: int = int(sum_c.get("parts_count", 1))
		var sr_id_c: String = Data.strategic_region_for(sim.regions_meta.get(crid, {}))
		var row_c := PanelContainer.new()
		row_c.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, not paused_int))
		lvb.add_child(row_c)
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 6)
		row_c.add_child(chb)
		var parts_tag: String = ("·%d部落" % parts_n) if parts_n > 1 else ""
		var lbl_txt := "%s (%d/%d格%s%s)" % [crnm, claimed_p, total_p, parts_tag, " · 暂停" if paused_int else ""]
		var bar_col := Vic3Theme.AMBER if paused_int else Vic3Theme.GREEN
		var prog_row := UIComponents.make_progress_row(vtheme, lbl_txt, clampf(prog_s / 100.0, 0.0, 1.0), bar_col, "%.0f%%" % prog_s, 22.0)
		chb.add_child(prog_row)
		var cap_cr: String = crid
		if paused_int and sim.interest_status(sr_id_c) == "none":
			var cap_sr_c: String = sr_id_c
			var int_fix := Button.new()
			int_fix.text = "恢复利益"
			int_fix.theme_type_variation = "TimberButton"
			int_fix.custom_minimum_size = Vector2(64.0, 24.0)
			int_fix.add_theme_font_size_override("font_size", 10)
			int_fix.pressed.connect(func():
				main_ref.declare_interest(cap_sr_c)
				open(false)
			)
			chb.add_child(int_fix)
		var clm_b := Button.new()
		clm_b.text = "施压"
		clm_b.custom_minimum_size = Vector2(46.0, 24.0)
		clm_b.add_theme_font_size_override("font_size", 10)
		clm_b.pressed.connect(func():
			main_ref._dispatch_action("press_colonial_claim", [cap_cr])
			open(false)
		)
		chb.add_child(clm_b)
		var ab_b := Button.new()
		ab_b.text = "放弃"
		ab_b.theme_type_variation = "DangerButton"
		ab_b.custom_minimum_size = Vector2(44.0, 24.0)
		ab_b.add_theme_font_size_override("font_size", 10)
		ab_b.pressed.connect(func():
			main_ref.abandon_colony(cap_cr)
			open(false)
		)
		chb.add_child(ab_b)

	lvb.add_child(UIComponents.make_section_header(vtheme, "国家战略利益区 (%d / %d 已占名额)" % [used_int, max_int]))
	for sri in range(Data.STRATEGIC_REGION_ORDER.size()):
		var sr_id: String = Data.STRATEGIC_REGION_ORDER[sri]
		var sr_nm: String = Data.strategic_region_name(sr_id)
		var st: String = sim.interest_status(sr_id) if sim.has_method("interest_status") else "none"
		var sr_row := PanelContainer.new()
		sr_row.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(sri % 2 == 1, st == "native" or st == "active"))
		lvb.add_child(sr_row)
		var shb := HBoxContainer.new()
		shb.add_theme_constant_override("separation", 6)
		sr_row.add_child(shb)
		var s_lbl := Label.new()
		s_lbl.text = sr_nm
		s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_lbl.add_theme_font_size_override("font_size", 11)
		shb.add_child(s_lbl)
		var cap_sr: String = sr_id
		if st == "native":
			shb.add_child(UIComponents.make_badge("固有利益", Vic3Theme.GREEN, false, 10))
		elif st == "active":
			shb.add_child(UIComponents.make_badge("已激活", Vic3Theme.CONCEPT_GOLD, false, 10))
			var rm_b := Button.new()
			rm_b.text = "撤回"
			rm_b.theme_type_variation = "DangerButton"
			rm_b.custom_minimum_size = Vector2(46.0, 22.0)
			rm_b.add_theme_font_size_override("font_size", 10)
			rm_b.pressed.connect(func():
				main_ref.remove_interest(cap_sr)
				open(false)
			)
			shb.add_child(rm_b)
		elif st == "activating":
			var w_left: int = int(sim.declared_interests.get(sr_id, 1))
			shb.add_child(UIComponents.make_badge("激活中 %d周" % w_left, Vic3Theme.AMBER, false, 10))
			var rm_b2 := Button.new()
			rm_b2.text = "撤回"
			rm_b2.theme_type_variation = "DangerButton"
			rm_b2.custom_minimum_size = Vector2(46.0, 22.0)
			rm_b2.add_theme_font_size_override("font_size", 10)
			rm_b2.pressed.connect(func():
				main_ref.remove_interest(cap_sr)
				open(false)
			)
			shb.add_child(rm_b2)
		else:
			var dec_b := Button.new()
			dec_b.name = "DeclareIntBtn_%s" % sr_id
			dec_b.text = "+ 宣告利益"
			dec_b.theme_type_variation = "TimberButton"
			dec_b.custom_minimum_size = Vector2(74.0, 22.0)
			dec_b.add_theme_font_size_override("font_size", 10)
			dec_b.disabled = used_int >= max_int
			dec_b.pressed.connect(func():
				main_ref.declare_interest(cap_sr)
				open(false)
			)
			shb.add_child(dec_b)

	var targets: Array = sim.colonizable_regions() if sim.has_method("colonizable_regions") else []
	vb.add_child(UIComponents.make_section_header(vtheme, "可立即派遣远征的完整州域 (%d 州 · 已有激活利益)" % targets.size()))
	for i in range(mini(25, targets.size())):
		var item_c: Dictionary = targets[i] if (targets[i] is Dictionary) else {}
		var rid: String = str(item_c.get("id", targets[i]))
		var sr_tag: String = str(item_c.get("sr_name", ""))
		var tp: int = int(item_c.get("total_provinces", 4))
		var p_cnt: int = int(item_c.get("parts_count", 1))
		var p_tag: String = ("（%d部落地）" % p_cnt) if p_cnt > 1 else ""
		var rname: String = "%s%s · %s (%d格)" % [str(item_c.get("name", sim.regions_meta.get(rid, {}).get("name", rid))), p_tag, sr_tag, tp]
		var sum_i: Dictionary = DiplomacyEngine.state_colony_summary(sim, rid)
		var in_prog: bool = not (sum_i.get("active_rids", []) as Array).is_empty()
		var prog_i: float = float(sum_i.get("progress", 0.0)) if in_prog else 0.0
		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, in_prog))
		TooltipBinder.bind(rpnl, ui_root.tooltip_overlay, "tip:colony:" + rid)
		vb.add_child(rpnl)
		var hb := HBoxContainer.new()
		rpnl.add_child(hb)
		var nm := Label.new()
		nm.text = rname
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nm)
		var cap_r: String = rid
		var cb := Button.new()
		cb.text = ("拓殖 %.0f%%" % prog_i) if in_prog else "整州拓殖"
		cb.theme_type_variation = "TimberButton" if not in_prog else ""
		cb.custom_minimum_size = Vector2(78.0, 26.0)
		cb.disabled = in_prog
		cb.pressed.connect(func():
			main_ref.start_colony(cap_r)
			open(false)
		)
		hb.add_child(cb)

	var need_int: Array = sim.colonizable_regions_needing_interest() if sim.has_method("colonizable_regions_needing_interest") else []
	vb.add_child(UIComponents.make_section_header(vtheme, "需先宣告战略利益的可达州域 (%d 州)" % need_int.size()))
	for j in range(mini(18, need_int.size())):
		var item_n: Dictionary = need_int[j]
		var nrid: String = str(item_n.get("id", ""))
		var n_sr: String = str(item_n.get("sr", ""))
		var n_sr_nm: String = str(item_n.get("sr_name", n_sr))
		var n_nm: String = str(item_n.get("name", nrid))
		var n_parts: int = int(item_n.get("parts_count", 1))
		var n_st: String = sim.interest_status(n_sr) if sim.has_method("interest_status") else "none"
		var npnl := PanelContainer.new()
		npnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(j % 2 == 1, false))
		vb.add_child(npnl)
		var nhb := HBoxContainer.new()
		nhb.add_theme_constant_override("separation", 6)
		npnl.add_child(nhb)
		var nl := Label.new()
		nl.text = "%s%s · 需【%s】" % [n_nm, ("（%d部落地）" % n_parts) if n_parts > 1 else "", n_sr_nm]
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nhb.add_child(nl)
		var cap_nsr: String = n_sr
		var nb_b := Button.new()
		if n_st == "activating":
			nb_b.text = "激活中 %d周" % int(sim.declared_interests.get(n_sr, 1))
			nb_b.disabled = true
			TooltipBinder.bind_custom(nb_b, ui_root.tooltip_overlay, "战略利益正在生效中", "宣告后需等待剩余周数完成海军投送建立。当前剩余 %d 周。" % int(sim.declared_interests.get(n_sr, 1)))
		else:
			nb_b.text = "宣告利益"
			nb_b.theme_type_variation = "TimberButton"
			nb_b.disabled = used_int >= max_int
			if nb_b.disabled:
				TooltipBinder.bind_custom(nb_b, ui_root.tooltip_overlay, "无法宣告利益", "战略利益槽位已满（%d / %d）。请先撤回其他无关战略区利益或提升列强地位与海军规模。" % [used_int, max_int])
			nb_b.pressed.connect(func():
				main_ref.declare_interest(cap_nsr)
				open(false)
			)
		nb_b.custom_minimum_size = Vector2(78.0, 26.0)
		nhb.add_child(nb_b)


func _fill_blocs_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	parent.add_child(split)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	var r_sc := UIComponents.make_smooth_scroll()
	r_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(r_sc)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 6)
	r_sc.add_child(rvb)

	# 1. Power Bloc Creation or Management
	var pb: Dictionary = sim.power_bloc if sim.power_bloc is Dictionary else {}
	if pb.is_empty():
		vb.add_child(UIComponents.make_section_header(vtheme, "组建国际势力集团 (需 25 影响力)"))
		for bid_v in Data.BLOC_IDENTITIES.keys():
			var bid: String = str(bid_v)
			var bspec: Dictionary = Data.BLOC_IDENTITIES[bid]
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
			vb.add_child(card)
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 4)
			card.add_child(cv)
			var hb := HBoxContainer.new()
			cv.add_child(hb)
			var nm := Label.new()
			nm.text = str(bspec.get("name", bid))
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
			nm.add_theme_font_override("font", vtheme.font("display"))
			hb.add_child(nm)
			var cap_b: String = bid
			var cr_b := Button.new()
			cr_b.text = "创立 (-25影响力)"
			cr_b.theme_type_variation = "TimberButton"
			cr_b.custom_minimum_size = Vector2(114.0, 26.0)
			cr_b.disabled = float(sim.influence) < 25.0
			cr_b.add_theme_font_size_override("font_size", 10)
			cr_b.pressed.connect(func():
				main_ref.create_bloc(cap_b)
				open(false)
			)
			hb.add_child(cr_b)
			var ds := Label.new()
			ds.text = str(bspec.get("desc", ""))
			ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			ds.add_theme_font_size_override("font_size", 10)
			cv.add_child(ds)
	else:
		var b_name: String = str(pb.get("name", "势力集团"))
		var b_id_s: String = str(pb.get("identity", ""))
		var id_name: String = str(Data.BLOC_IDENTITIES.get(b_id_s, {}).get("name", b_id_s))
		var coh: float = float(pb.get("cohesion", 70.0))
		var mems: Array = Array(pb.get("members", []))

		var b_card := PanelContainer.new()
		b_card.add_theme_stylebox_override("panel", vtheme.card_style(true, true))
		vb.add_child(b_card)
		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", 5)
		b_card.add_child(bv)
		var bl1 := Label.new()
		bl1.text = "%s（%s）· 成员国 %d 个" % [b_name, id_name, mems.size() + 1]
		bl1.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		bl1.add_theme_font_override("font", vtheme.font("display"))
		bv.add_child(bl1)
		bv.add_child(UIComponents.make_progress_row(vtheme, "集团凝聚力", coh / 100.0, Vic3Theme.GREEN if coh >= 60.0 else Vic3Theme.AMBER, "%.0f%%" % coh, 20.0))

		if not mems.is_empty():
			var mf := HFlowContainer.new()
			mf.add_theme_constant_override("h_separation", 4)
			mf.add_theme_constant_override("v_separation", 3)
			for mc_v in mems:
				var mcid: String = str(mc_v)
				mf.add_child(UIComponents.make_badge(sim.country_name(mcid), Vic3Theme.TEXT_TITLE, false, 10))
			bv.add_child(mf)

		vb.add_child(UIComponents.make_section_header(vtheme, "集团核心信条 (至多 3 项 · I→III 级)"))
		var prins: Array = Array(pb.get("principles", []))
		for pid_v in Data.BLOC_PRINCIPLES.keys():
			var pid: String = str(pid_v)
			var pspec: Dictionary = Data.BLOC_PRINCIPLES[pid]
			var lv_p: int = int(sim.bloc_principle_level(pid)) if sim.has_method("bloc_principle_level") else (1 if pid in prins else 0)
			var pcard := PanelContainer.new()
			pcard.add_theme_stylebox_override("panel", vtheme.card_style(lv_p > 0, false))
			vb.add_child(pcard)
			var pv2 := VBoxContainer.new()
			pv2.add_theme_constant_override("separation", 3)
			pcard.add_child(pv2)
			var phb := HBoxContainer.new()
			phb.add_theme_constant_override("separation", 6)
			pv2.add_child(phb)
			var pnm := Label.new()
			pnm.text = str(pspec.get("name", pid)) + ((" [%s级]" % ["", "I", "II", "III"][clampi(lv_p, 0, 3)]) if lv_p > 0 else "")
			pnm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pnm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if lv_p > 0 else Vic3Theme.TEXT_TITLE)
			pnm.add_theme_font_override("font", vtheme.font("display"))
			pnm.add_theme_font_size_override("font_size", 12)
			phb.add_child(pnm)

			var cap_p: String = pid
			if lv_p > 0 and lv_p < 3:
				var upg_b := Button.new()
				upg_b.text = "晋升等级"
				upg_b.theme_type_variation = "TimberButton"
				upg_b.custom_minimum_size = Vector2(70.0, 24.0)
				upg_b.add_theme_font_size_override("font_size", 10)
				upg_b.pressed.connect(func():
					main_ref._dispatch_action("upgrade_bloc_principle", [cap_p])
					open(false)
				)
				phb.add_child(upg_b)

			var tog_b := Button.new()
			tog_b.text = "停用" if lv_p > 0 else "启用 (-15权)"
			tog_b.custom_minimum_size = Vector2(74.0, 24.0)
			tog_b.add_theme_font_size_override("font_size", 10)
			tog_b.pressed.connect(func():
				main_ref.set_bloc_principle(cap_p)
				open(false)
			)
			phb.add_child(tog_b)

			var pds := Label.new()
			var tiers_arr: Array = Array(Data.BLOC_PRINCIPLE_TIERS.get(pid, []))
			pds.text = str((tiers_arr[maxi(0, lv_p - 1)] as Dictionary).get("desc", pspec.get("desc", ""))) if not tiers_arr.is_empty() else str(pspec.get("desc", ""))
			pds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			pds.add_theme_font_size_override("font_size", 10)
			pv2.add_child(pds)

	# 2. Suzerain & Subjects Management
	var my_suz: String = sim.suzerain_id() if sim.has_method("suzerain_id") else ""
	if my_suz != "":
		rvb.add_child(UIComponents.make_flat_row(vtheme, "我方当前宗主国", sim.country_name(my_suz), Vic3Theme.AMBER, false))

	var subs: Array = Array(sim.subject_ids()) if sim.has_method("subject_ids") else []
	rvb.add_child(UIComponents.make_section_header(vtheme, "本国附庸与殖民领 (%d)" % subs.size(), "岁贡净入 %s/周" % Vic3Theme.money(float(sim.subject_tribute_income)), "flag"))
	if subs.is_empty():
		rvb.add_child(UIComponents.make_empty_state(
			vtheme, "diplomacy", "尚无附庸与自治领",
			"可通过外交博弈设置「附属国 / 保护国」战争目标，或在外交页面提出附庸条款。"
		))
	else:
		for sc_v in subs:
			var scid: String = str(sc_v)
			var ld: float = float(sim.subject_liberty_desire.get(scid, 20.0)) if sim.subject_liberty_desire is Dictionary else 20.0
			var stype_nm: String = sim.subject_type_name(scid) if sim.has_method("subject_type_name") else "附属国"
			var scard := PanelContainer.new()
			scard.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
			rvb.add_child(scard)
			var sv := VBoxContainer.new()
			sv.add_theme_constant_override("separation", 4)
			scard.add_child(sv)
			var shb := HBoxContainer.new()
			shb.add_theme_constant_override("separation", 6)
			sv.add_child(shb)
			var sfb := FlagBadge.new(scid, Vector2(27.0, 18.0))
			sfb.set_country(scid, sim.countries.get(scid, {}))
			shb.add_child(sfb)
			var snm := Button.new()
			snm.text = "%s 【%s】" % [sim.country_name(scid), stype_nm]
			snm.theme_type_variation = "GhostButton"
			snm.alignment = HORIZONTAL_ALIGNMENT_LEFT
			snm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var cap_sc: String = scid
			snm.pressed.connect(func(): open_country_direct(cap_sc))
			shb.add_child(snm)
			shb.add_child(UIComponents.make_badge("独立倾向 %.0f%%" % ld, Vic3Theme.RED if ld >= 60.0 else Vic3Theme.GREEN, ld >= 60.0, 10))

			var sact := HBoxContainer.new()
			sact.add_theme_constant_override("separation", 4)
			sv.add_child(sact)
			var b_tight := Button.new()
			b_tight.text = "收紧自治"
			b_tight.custom_minimum_size = Vector2(0.0, 24.0)
			b_tight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_tight.add_theme_font_size_override("font_size", 10)
			b_tight.pressed.connect(func():
				main_ref.change_autonomy(cap_sc, -1)
				open(false)
			)
			sact.add_child(b_tight)

			var b_ease := Button.new()
			b_ease.text = "放宽自治"
			b_ease.custom_minimum_size = Vector2(0.0, 24.0)
			b_ease.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_ease.add_theme_font_size_override("font_size", 10)
			b_ease.pressed.connect(func():
				main_ref.change_autonomy(cap_sc, 1)
				open(false)
			)
			sact.add_child(b_ease)

			var b_anx := Button.new()
			b_anx.text = "和平兼并"
			b_anx.theme_type_variation = "DangerButton"
			b_anx.custom_minimum_size = Vector2(0.0, 24.0)
			b_anx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_anx.add_theme_font_size_override("font_size", 10)
			b_anx.pressed.connect(func():
				main_ref.annex_subject(cap_sc)
				open(false)
			)
			sact.add_child(b_anx)

	# 3. Overseas Investment Rights Summary
	if sim.investment_rights is Array and not (sim.investment_rights as Array).is_empty():
		rvb.add_child(UIComponents.make_section_header(vtheme, "境外直接投资协定国 (%d)" % sim.investment_rights.size(), "周红利 %s" % Vic3Theme.money(float(sim.foreign_investment_income))))
		var fdi_flow := HFlowContainer.new()
		fdi_flow.add_theme_constant_override("h_separation", 4)
		fdi_flow.add_theme_constant_override("v_separation", 4)
		for fcid_v in sim.investment_rights:
			var fcid: String = str(fcid_v)
			var fb := Button.new()
			fb.text = sim.country_name(fcid)
			fb.custom_minimum_size = Vector2(0.0, 24.0)
			fb.add_theme_font_size_override("font_size", 10)
			var cap_f: String = fcid
			fb.pressed.connect(func(): open_country_direct(cap_f))
			fdi_flow.add_child(fb)
		rvb.add_child(fdi_flow)

extends RefCounted
## Foreign & Journal drawer tabs: Diplomacy with Flags, Military & War Fronts, and Historical Chronicle Journal.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")


static func draw_diplomacy(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var sov_other := 0
	for cid_cnt in sim.countries:
		if cid_cnt != sim.player and not bool(sim.countries[cid_cnt].get("decentralized", false)):
			sov_other += 1
	var my_subs: Array[String] = sim.subject_ids()
	var my_suz: String = sim.suzerain_id()

	var draft_cnt: int = main.treaty_draft_clauses.size() if main.get("treaty_draft_clauses") is Array else 0
	var views := [
		{"id": "countries", "lbl": "万国列强", "action": "set_dip_view", "args": ["countries"], "icon": "globe", "badge": str(sov_other), "tip": "检视万国列强态度、外交杠杆并缔结双边条约"},
		{"id": "treaty_desk", "lbl": "多款条约台", "action": "set_dip_view", "args": ["treaty_desk"], "icon": "diploma", "badge": str(draft_cnt) if draft_cnt > 0 else "", "tip": "多条款联合条约工作台：自由组合互惠协定、特权索取与外交筹码，实时核算 AI 接受度并一揽子签署"},
		{"id": "bloc", "lbl": "势力集团", "action": "set_dip_view", "args": ["bloc"], "icon": "crown", "tip": "创立与管理跨国势力集团、信条及拉拢成员"},
		{"id": "subjects", "lbl": "属国与外投", "action": "set_dip_view", "args": ["subjects"], "icon": "flag", "badge": str(my_subs.size()), "tip": "管理附庸自治体制与海外直接投资股息"},
		{"id": "colonies", "lbl": "海外拓殖", "action": "set_dip_view", "args": ["colonies"], "icon": "compass", "badge": "%d/4" % sim.colonies.size(), "tip": "派遣远征队开拓未建制边疆领地"},
	]
	var r_acts: Array = []
	if main.dip_view == "countries":
		r_acts.append({"lbl": "主要列强", "action": "set_dip_filter", "args": ["majors"], "active": main.dip_filter == "majors", "tip": "优先显示主要大国", "w": 84.0})
		r_acts.append({"lbl": "全部(%d)" % sov_other, "action": "set_dip_filter", "args": ["all"], "active": main.dip_filter == "all", "tip": "显示全部主权国家", "w": 88.0})
	var tie_str := "独立主权"
	if my_suz != "":
		tie_str = "宗主: %s" % sim.country_name(my_suz)
	elif not my_subs.is_empty():
		tie_str = "下辖 %d 附庸国" % my_subs.size()
	var kpis := [
		{"label": "可用影响力", "value": "%.0f (净%+.0f)" % [sim.influence, sim.influence_net], "color": UITheme.BLUE, "icon": "diploma", "bar": clampf(float(sim.influence_upkeep) / maxf(1.0, float(sim.influence_capacity)), 0.0, 1.0), "tip": "外交协议与关系维护消耗的外交影响力"},
		{"label": "国家威望", "value": "%d" % sim.prestige, "color": UITheme.BRASS_BRIGHT, "icon": "laurel", "tip": "决定大国位次、外交主动权与势力集团门槛"},
		{"label": "国际恶名", "value": "%.1f" % sim.infamy, "color": UITheme.RED if sim.infamy >= 50.0 else (UITheme.AMBER if sim.infamy >= 25.0 else UITheme.GREEN), "icon": "warning", "bar": clampf(float(sim.infamy) / 100.0, 0.0, 1.0), "tip": "侵略扩张累积的恶名值，过高将招致列强干涉"},
		{"label": "主权与属国地位", "value": tie_str, "color": UITheme.BRIGHT, "icon": "crown", "tip": "当前宗主/附庸外交地位"},
	]
	var cur_dip: String = "countries" if main.dip_view == "rankings" else main.dip_view
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "外交总署、万国关系与条约工作台", "diplomacy", views, cur_dip, kpis, r_acts, true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	if cur_dip == "treaty_desk":
		_draw_treaty_workbench_view(main, prim, theme, sim, body, sr)
		return
	if cur_dip == "bloc":
		_draw_bloc_view(main, prim, theme, sim, body, sr)
		return
	if cur_dip == "subjects":
		_draw_subjects_view(main, prim, theme, sim, body, sr)
		return
	if cur_dip == "colonies":
		_draw_colonies_view(main, prim, theme, sim, body, sr)
		return

	# ── Right Column (Countries View): My Diplomatic Standing & Active Pacts ──
	var sy := TabHelpers.section_header(prim, sr, "本国外交关系网")
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "影响上限/占用", "%.0f / %.0f" % [sim.influence_capacity, sim.influence_upkeep], UITheme.BRIGHT)
	sy += 32.0

	var pgroups := [
		["同盟国", sim.alliances, UITheme.GREEN],
		["防御协定", sim.defensive_pacts, UITheme.BLUE],
		["互惠商约", sim.trade_pacts, UITheme.BRASS_BRIGHT],
		["条约口岸", sim.treaty_ports, UITheme.BRASS],
		["战略宿敌", sim.rivals, UITheme.RED],
		["贸易禁运", sim.embargoes, UITheme.AMBER],
	]
	for pg in pgroups:
		if sy + 44.0 > sr.end.y:
			break
		var arr: Array = pg[1]
		var names: Array[String] = []
		for ac in arr:
			names.append(sim.country_name(str(ac)))
		var pcard := Rect2(sr.position.x, sy, sr.size.x, 38.0)
		prim.panel(pcard, UITheme.INSET, Color((pg[2] as Color).r, (pg[2] as Color).g, (pg[2] as Color).b, 0.45))
		prim.text("%s (%d)" % [str(pg[0]), arr.size()], pcard.position + Vector2(10.0, 16.0), 12, pg[2], "display")
		var ntxt := "、".join(names) if not names.is_empty() else "无"
		prim.text(theme.ellipsis(ntxt, pcard.size.x - 20.0, 11, "body"), pcard.position + Vector2(10.0, 32.0), 11, UITheme.TEXT if not names.is_empty() else UITheme.MUTED)
		sy += 42.0

	# ── Center Workspace (Countries View) ──
	var list: Array = []
	for cid in sim.countries:
		if cid == sim.player or sim.is_country_extinct(cid):
			continue
		var meta: Dictionary = sim.countries[cid]
		if bool(meta.get("decentralized", false)):
			continue
		if main.dip_filter == "majors" and not meta.get("playable", false) and float(meta.get("prestige", 0)) < 25.0:
			continue
		list.append({"id": cid, "prestige": float(meta.get("prestige", 0)), "meta": meta})
	list.sort_custom(func(a, b): return a.prestige > b.prestige)

	var ry := TabHelpers.section_header(prim, body, "万国列强外交名录 (%d 国 · %s)" % [list.size(), "主要列强" if main.dip_filter == "majors" else "全部主权国"])
	var list_top_y := ry
	var card_h := 134.0
	var stride := 140.0
	var per_page := clampi(int((body.end.y - 34.0 - ry + 6.0) / stride), 2, 6)
	var total_rows := list.size()
	var page := clampi(main.dip_page, 0, maxi(0, total_rows - per_page))
	var bloc_members: Array = sim.power_bloc.get("members", [])

	for i in range(page, mini(page + per_page, list.size())):
		if ry + card_h > body.end.y - 32.0:
			break
		var item: Dictionary = list[i]
		var cid: String = item.id
		var meta: Dictionary = item.meta
		var rel := int(sim.relations.get(cid, 0))
		var lev := float(sim.country_leverage.get(cid, 0.0))
		var card := Rect2(body.position.x, ry, body.size.x, card_h)
		var their_suz: String = str(meta.get("subject_of", ""))
		var their_type: String = sim.subject_type_name(cid)
		var rinfo: Dictionary = sim.country_rank_info(cid)
		var m_kind: String = str(sim.ongoing_diplomacy.get(cid, {}).get("kind", ""))
		var exp_w: int = int(sim.expulsions.get(cid, 0))
		var is_riv: bool = cid in sim.rivals
		var ob := int(sim.obligations.get(cid, 0))
		var att_d: Dictionary = sim.ai_attitude(cid)
		var att_tier: int = clampi(int(att_d.get("tier", 2)), 0, 5)
		var att_pal: Array = [UITheme.RED, UITheme.AMBER, UITheme.BRIGHT, UITheme.GREEN, UITheme.BRASS_BRIGHT, UITheme.BLUE]
		var r_col: Color = att_pal[att_tier]

		var tip_parts: Array[String] = [
			"%s (%s · 首都 %s)" % [str(meta.get("name", cid)), str(meta.get("government", "政体")), str(meta.get("capital", "-"))],
			"态度: %s · 关系: %+d · 杠杆: %.0f%%" % [str(att_d.get("label", "中立")), rel, lev],
			"威望 %d · 陆军 %d旅 · 海军 %d舰 · 人口 %.1fM" % [int(meta.get("prestige", 0)), int(meta.get("army", 0)), int(meta.get("navy", 0)), float(meta.get("population", 0.0))],
		]
		if ob > 0:
			tip_parts.append("欠我方人情 ×%d" % ob)
		if sim.truces.has(cid):
			tip_parts.append("停战协定剩余 %d 周" % int(sim.truces[cid]))

		prim.glass_card(card, UITheme.GREEN if rel >= 20 else (UITheme.RED if rel <= -20 else UITheme.LINE), true)
		prim.register_button(card, "noop", [], "\n".join(tip_parts))

		Flags.draw_flag(prim.host, cid, Rect2(card.position.x + 12.0, card.position.y + 10.0, 48.0, 32.0), meta)
		var cname := str(meta.get("name", cid))
		var act_panel_w := 238.0
		var hdr_max_x := card.end.x - act_panel_w - 8.0
		var cnw := theme.measure(cname, 15, "display")
		prim.text(theme.ellipsis(cname, hdr_max_x - card.position.x - 74.0, 15, "display"), card.position + Vector2(68.0, 23.0), 15, UITheme.BRIGHT, "display", true)

		# Inline Status Badge Pills (Rank, Subject/Overlord, Rival, Mission, Truce)
		var bx_tag := card.position.x + 68.0 + minf(cnw, hdr_max_x - card.position.x - 74.0) + 8.0
		var badge_list: Array = []
		var rlabel := str(rinfo.get("label", ""))
		if rlabel != "":
			badge_list.append([rlabel, UITheme.BRASS_BRIGHT, false])
		if their_suz == sim.player:
			badge_list.append(["我方" + their_type, UITheme.GREEN, true])
		elif cid == my_suz:
			badge_list.append(["我方宗主", UITheme.BLUE, true])
		elif their_suz != "":
			badge_list.append([sim.country_name(their_suz).left(3) + their_type, UITheme.MUTED, false])
		if is_riv:
			badge_list.append(["宿敌", UITheme.RED, true])
		if cid in bloc_members:
			badge_list.append(["集团", UITheme.BLUE, false])
		if m_kind == "improve":
			badge_list.append(["改善中", UITheme.GREEN, false])
		elif m_kind == "damage":
			badge_list.append(["恶化中", UITheme.RED, false])
		if exp_w > 0:
			badge_list.append(["逐使%d周" % exp_w, UITheme.RED, false])
		if sim.truces.has(cid):
			badge_list.append(["休战%d周" % int(sim.truces[cid]), UITheme.AMBER, false])
		if ob > 0:
			badge_list.append(["人情×%d" % ob, UITheme.BRASS_BRIGHT, true])
		for bd in badge_list:
			var blbl := str(bd[0])
			var bw := theme.measure(blbl, 10, "body") + 16.0
			if bx_tag + bw > hdr_max_x:
				break
			bx_tag += TabHelpers.draw_badge(prim, Vector2(bx_tag, card.position.y + 10.0), blbl, bd[1], bool(bd[2]), 10)

		# Subheader Row: Icon + Big Number Stats + Diverging Relations & Leverage Gauges
		var sy_stat := card.position.y + 39.0
		var sx_stat := card.position.x + 68.0
		sx_stat += TabHelpers.draw_icon_stat(prim, Vector2(sx_stat, sy_stat), "crown", "%d" % int(meta.get("prestige", 0)), UITheme.BRASS_BRIGHT, "国际威望")
		sx_stat += TabHelpers.draw_icon_stat(prim, Vector2(sx_stat, sy_stat), "sword", "%d" % int(meta.get("army", 0)), UITheme.TEXT, "常备陆军旅数")
		sx_stat += TabHelpers.draw_icon_stat(prim, Vector2(sx_stat, sy_stat), "ship", "%d" % int(meta.get("navy", 0)), UITheme.BLUE, "现役海军舰数")
		if sx_stat + 68.0 <= hdr_max_x:
			sx_stat += TabHelpers.draw_icon_stat(prim, Vector2(sx_stat, sy_stat), "people", "%.1fM" % float(meta.get("population", 0.0)), UITheme.MUTED, "总人口")

		# Attitude + Relations & Leverage Gauges placed right after icon stats (or cleanly aligned)
		var gauge_x := maxf(sx_stat + 4.0, card.position.x + 286.0)
		if gauge_x + 110.0 <= hdr_max_x:
			var rel_str := "%+d" % rel
			var rw_num := theme.measure(rel_str, 11, "numbers")
			prim.text(rel_str, Vector2(gauge_x, sy_stat + 13.0), 11, r_col, "numbers", true)
			TabHelpers.draw_badge(prim, Vector2(gauge_x + rw_num + 5.0, sy_stat), str(att_d.get("label", "中立")), r_col, false, 10, "双边关系与AI态度")
			TabHelpers.draw_diverging_bar(prim, Rect2(gauge_x, sy_stat + 21.0, 96.0, 5.0), clampf(float(rel) / 100.0, -1.0, 1.0), UITheme.RED, UITheme.GREEN)
			var lev_x := gauge_x + 106.0
			if lev_x + 76.0 <= hdr_max_x:
				prim.text("杠杆 %.0f%%" % lev, Vector2(lev_x, sy_stat + 13.0), 10, UITheme.BLUE, "numbers")
				prim.bar(Rect2(lev_x, sy_stat + 21.0, 70.0, 5.0), clampf(lev / 100.0, 0.0, 1.0), UITheme.BLUE)

		# Top-Right Quick Actions (Prominent Diplomatic Play CTA + concise toggles)
		var imp_lbl := "改善中✓" if m_kind == "improve" else ("禁改善" if exp_w > 0 else "改善关系")
		var dmg_lbl := "恶化中✓" if m_kind == "damage" else "恶化关系"
		prim.button(Rect2(card.end.x - 244.0, card.position.y + 8.0, 74.0, 24.0), imp_lbl, m_kind == "improve", "diplomatic_action", [cid], "持续外交使命(15影)：缓慢推进关系（约每半年 +1，上限+50）", "", 10, "primary" if m_kind == "improve" else "secondary")
		prim.button(Rect2(card.end.x - 166.0, card.position.y + 8.0, 68.0, 24.0), dmg_lbl, m_kind == "damage", "damage_relations", [cid], "持续降低关系(10影)：缓慢恶化关系（约每半年 -1，下限-50）", "", 10, "danger" if m_kind == "damage" else "secondary")
		var target_reg: String = meta.get("default_region", "")
		var target_reg_name: String = str(sim.regions_meta.get(target_reg, {}).get("name", target_reg))
		var cap_reg: String = str(Data.CAPITAL_REGIONS.get(cid, target_reg))
		if not sim.regions_meta.has(cap_reg):
			cap_reg = target_reg
		prim.button(Rect2(card.end.x - 94.0, card.position.y + 8.0, 84.0, 24.0), "外交博弈", false, "begin_play", [cid, target_reg], "消耗30影响力围绕%s发动外交博弈" % target_reg_name, "sword", 10, "primary")
		if cap_reg != "":
			prim.button(Rect2(card.end.x - 244.0, card.position.y + 36.0, 78.0, 22.0), "聚焦首都", false, "focus_selected_region", [cap_reg], "镜头飞越至 %s" % str(meta.get("capital", cap_reg)), "map", 10, "secondary")
		prim.button(Rect2(card.end.x - 162.0, card.position.y + 36.0, 74.0, 22.0), "驱逐使节", exp_w > 0, "expel_diplomats", [cid], "耗15影驱逐外使，关系-20并禁止其5年改善关系（恶名+1.5）", "", 10, "danger")
		prim.button(Rect2(card.end.x - 84.0, card.position.y + 36.0, 74.0, 22.0), "✓ 宿敌" if is_riv else "宿敌 +15", is_riv, "toggle_rival", [cid], "最多同时确立3个宿敌，每个提供+15影响力容量（确立时关系-25）", "", 10, "primary" if is_riv else "secondary")

		prim.host.draw_line(Vector2(card.position.x + 10.0, card.position.y + 68.0), Vector2(card.end.x - 10.0, card.position.y + 68.0), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55), 1.0)
		var bx := card.position.x + 12.0
		var lbl_w := 38.0
		var tx := bx + lbl_w + 6.0
		var has_bloc_c: bool = not sim.power_bloc.is_empty()
		var r1_cnt: int = 5 if has_bloc_c else 4
		var bw5 := (card.size.x - lbl_w - 30.0 - float(r1_cnt - 1) * 4.0) / float(r1_cnt)
		var bw5_2 := (card.size.x - lbl_w - 46.0) / 5.0
		var by1 := card.position.y + 76.0
		var by2 := card.position.y + 102.0
		prim.panel(Rect2(bx, by1, lbl_w, 22.0), UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.35))
		prim.center_text("经贸", Rect2(bx, by1, lbl_w, 22.0), 10, UITheme.BRASS_BRIGHT)
		prim.panel(Rect2(bx, by2, lbl_w, 22.0), UITheme.INSET, Color(UITheme.BLUE.r, UITheme.BLUE.g, UITheme.BLUE.b, 0.35))
		prim.center_text("同盟", Rect2(bx, by2, lbl_w, 22.0), 10, UITheme.BLUE)
		var has_pact: bool = cid in sim.trade_pacts
		var has_inv: bool = cid in sim.investment_rights
		var has_port: bool = cid in sim.treaty_ports
		var has_emb: bool = cid in sim.embargoes
		var has_def: bool = cid in sim.defensive_pacts
		var has_ally: bool = cid in sim.alliances
		var has_guar: bool = cid in sim.guarantees
		var has_bank: bool = cid in sim.bankrolls
		var in_bloc: bool = cid in bloc_members

		prim.button(Rect2(tx, by1, bw5, 22.0), "✓ 商约" if has_pact else "商约", has_pact, "sign_treaty", [cid, "trade_pact"], Data.DIPLO_PACTS.trade_pact.desc, "", 10, "default" if has_pact else "secondary")
		prim.button(Rect2(tx + (bw5 + 4.0), by1, bw5, 22.0), "✓ 投权" if has_inv else "投资权", has_inv, "sign_treaty", [cid, "investment_rights"], Data.DIPLO_PACTS.investment_rights.desc, "", 10, "default" if has_inv else "secondary")
		prim.button(Rect2(tx + (bw5 + 4.0) * 2.0, by1, bw5, 22.0), "✓ 口岸" if has_port else "条约港", has_port, "sign_treaty", [cid, "treaty_port"], Data.DIPLO_PACTS.treaty_port.desc, "", 10, "default" if has_port else "secondary")
		prim.button(Rect2(tx + (bw5 + 4.0) * 3.0, by1, bw5, 22.0), "+杠杆", false, "build_leverage", [cid], "投入15影扩增外交杠杆 (+25%+)", "", 10, "secondary")
		if has_bloc_c:
			prim.button(Rect2(tx + (bw5 + 4.0) * 4.0, by1, bw5, 22.0), "✓ 集团" if in_bloc else "纳集团", in_bloc, "invite_to_bloc", [cid], "需20影且杠杆>=50或关系>=40（我方属国豁免门槛）", "", 10, "default" if in_bloc else "secondary")

		prim.button(Rect2(tx, by2, bw5_2, 22.0), "✓ 防约" if has_def else "防约", has_def, "sign_treaty", [cid, "defensive_pact"], Data.DIPLO_PACTS.defensive_pact.desc, "", 10, "default" if has_def else "secondary")
		prim.button(Rect2(tx + (bw5_2 + 4.0), by2, bw5_2, 22.0), "✓ 同盟" if has_ally else "结盟", has_ally, "sign_treaty", [cid, "alliance"], Data.DIPLO_PACTS.alliance.desc, "", 10, "default" if has_ally else "secondary")
		prim.button(Rect2(tx + (bw5_2 + 4.0) * 2.0, by2, bw5_2, 22.0), "✓ 保独" if has_guar else "保独", has_guar, "sign_treaty", [cid, "guarantee_independence"], Data.DIPLO_PACTS.guarantee_independence.desc, "", 10, "default" if has_guar else "secondary")
		prim.button(Rect2(tx + (bw5_2 + 4.0) * 3.0, by2, bw5_2, 22.0), "✓ 资助" if has_bank else "资助", has_bank, "sign_treaty", [cid, "bankroll"], Data.DIPLO_PACTS.bankroll.desc, "", 10, "default" if has_bank else "secondary")
		prim.button(Rect2(tx + (bw5_2 + 4.0) * 4.0, by2, bw5_2, 22.0), "解禁" if has_emb else "禁运", has_emb, "sign_treaty", [cid, "embargo"], Data.DIPLO_PACTS.embargo.desc, "", 10, "danger" if has_emb else "secondary")

		ry += stride

	var footer := Rect2(body.position.x, body.end.y - 24.0, body.size.x, 22.0)
	main.dip_page = TabHelpers.draw_scroll_footer(prim, footer, page, per_page, total_rows, "set_dip_page", list_top_y, list.size(), 1)


static func draw_statistics(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var cur_mode: String = "goods_crowns" if (str(main.get("rank_mode")) == "goods_crowns" or str(main.get("rank_sort_by")) == "goods_crowns") else "countries"
	var cur_sort: String = str(main.get("rank_sort_by")) if (str(main.get("rank_sort_by")) != "" and str(main.get("rank_sort_by")) != "goods_crowns") else "gdp"
	var sort_desc: bool = bool(main.get("rank_sort_desc")) if main.get("rank_sort_desc") != null else true
	var stats_d: Dictionary = sim.world_country_statistics(cur_sort, true, sort_desc)
	var rows: Array = stats_d.get("rows", [])
	var p_row: Dictionary = stats_d.get("player_row", {})
	var p_ranks: Dictionary = stats_d.get("player_ranks", {})
	var total_c: int = maxi(1, int(stats_d.get("total_countries", rows.size())))
	var w_gdp: float = float(stats_d.get("world_gdp", 1.0))
	var w_pop: float = float(stats_d.get("world_pop", 0.01))

	var p_gdp_rk: int = int(p_ranks.get("gdp", 1))
	var p_pre_rk: int = int(p_ranks.get("prestige", 1))
	var p_pop_rk: int = int(p_ranks.get("population", 1))
	var p_sol_rk: int = int(p_ranks.get("sol", 1))
	var p_lit_rk: int = int(p_ranks.get("literacy", 1))
	var p_mil_rk: int = int(p_ranks.get("military", 1))
	var p_gdppc_rk: int = int(p_ranks.get("gdp_pc", 1))

	var mode_tabs := [
		{"id": "countries", "lbl": "列国统计总表", "action": "set_rank_mode", "args": ["countries"], "icon": "globe", "badge": "%d国" % total_c, "tip": "全球所有建制国家、附庸属国与松散部落总账本，一行一国，支持列排序与鼠标滚轮浏览"},
		{"id": "goods_crowns", "lbl": "大宗商品产冠榜", "action": "set_rank_mode", "args": ["goods_crowns"], "icon": "factory", "badge": "43项", "tip": "全球 43 种大宗商品前三主产国排行榜与产冠威望加成"},
	]

	var r_acts: Array = []
	if cur_mode == "countries":
		var est_vis := 16
		var est_max := maxi(0, rows.size() - est_vis)
		if main.has_meta("_stats_max_row"):
			est_max = maxi(0, int(main.get_meta("_stats_max_row")))
		r_acts.append({"lbl": "▲ 榜首 (#1)", "action": "set_rank_page", "args": [0], "tip": "滚动至排行榜第 1 行", "w": 84.0})
		r_acts.append({"lbl": "★ 定位本国", "action": "jump_rank_player", "args": [], "style": "primary", "tip": "快速跳转至我国当前所在排名行", "w": 92.0})
		r_acts.append({"lbl": "▼ 榜尾 (#%d)" % total_c, "action": "set_rank_page", "args": [est_max], "tip": "滚动至全部 %d 个国家的末尾" % total_c, "w": 92.0})

	var p_gdp_sh := float(p_row.get("gdp", sim.gdp)) / maxf(w_gdp, 1.0) * 100.0
	var p_pop_sh := float(p_row.get("population", sim.population)) / maxf(w_pop, 0.01) * 100.0
	var kpis := [
		{"label": "威望排名", "value": "#%d · %d 点" % [p_pre_rk, int(p_row.get("prestige", sim.prestige))], "color": UITheme.BRASS_BRIGHT, "icon": "laurel", "tip": "我国国家威望及在全部 %d 个国家中的位次" % total_c},
		{"label": "GDP 排名", "value": "#%d · %s (%.1f%%)" % [p_gdp_rk, UITheme.money(float(p_row.get("gdp", sim.gdp))), p_gdp_sh], "color": UITheme.BRASS_BRIGHT, "icon": "gdp", "tip": "全球年化总 GDP: %s" % UITheme.money(w_gdp)},
		{"label": "人均 GDP", "value": "#%d · £%.1f" % [p_gdppc_rk, float(p_row.get("gdp_pc", 10.0))], "color": UITheme.GREEN, "icon": "coin", "tip": "全球人均加权均值: £%.1f" % float(stats_d.get("avg_gdp_pc", 10.0))},
		{"label": "人口与生活水平", "value": "#%d (%.1fM · %.1f%%) · SoL #%d (%.1f)" % [p_pop_rk, float(p_row.get("population", sim.population)), p_pop_sh, p_sol_rk, float(p_row.get("sol", sim.sol))], "color": UITheme.BRIGHT, "icon": "population", "tip": "全球总人口 %.1fM · 全球加权平均 SoL %.1f" % [w_pop, float(stats_d.get("avg_sol", 6.0))]},
		{"label": "识字率与兵力", "value": "#%d (%.1f%%) · #军%d (%d营/%d舰)" % [p_lit_rk, float(p_row.get("literacy", sim.literacy)), p_mil_rk, int(p_row.get("army", sim.army)), int(p_row.get("navy", sim.navy))], "color": UITheme.BLUE, "icon": "sword", "tip": "全球平均识字率 %.1f%%" % float(stats_d.get("avg_literacy", 20.0))},
	]

	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "全球国家统计数据账本 (GLOBAL STATISTICS LEDGER)", "scales", mode_tabs, cur_mode, kpis, r_acts, false)
	var area: Rect2 = shell.main

	if cur_mode == "goods_crowns":
		_draw_goods_crowns_leaderboard(main, prim, theme, sim, area)
		return

	# ── Victoria 3 Full-Width Scrollable All-Country Ledger Table ──
	var scroll_bar_w := 16.0
	var foot_h := 24.0
	var tbl := Rect2(area.position.x, area.position.y, area.size.x - scroll_bar_w - 4.0, area.size.y - foot_h - 4.0)
	var hdr_h := 30.0
	var tw := tbl.size.x

	# Proportional Column Schema spanning 100% of tbl.size.x cleanly
	var c0_w := 56.0
	var c1_w := clampf(tw * 0.255, 195.0, 320.0)
	var rem_w := tw - c0_w - c1_w
	var c2_w := floorf(rem_w * 0.125)
	var c3_w := floorf(rem_w * 0.180)
	var c4_w := floorf(rem_w * 0.135)
	var c5_w := floorf(rem_w * 0.160)
	var c6_w := floorf(rem_w * 0.130)
	var c7_w := floorf(rem_w * 0.125)
	var c8_w := rem_w - (c2_w + c3_w + c4_w + c5_w + c6_w + c7_w)

	var cols := [
		{"key": "", "lbl": "位次", "w": c0_w, "align": "center", "tip": "当前按所选排序列在全世界的排名"},
		{"key": "name", "lbl": "国家 / 政权地位", "w": c1_w, "align": "left", "tip": "点击按国家名称排序；点击列表行打开国家详情弹窗"},
		{"key": "prestige", "lbl": "威望", "w": c2_w, "align": "right", "tip": "点击按国家威望排序（决定国际地位与势力集团）"},
		{"key": "gdp", "lbl": "国内生产总值", "w": c3_w, "align": "right", "tip": "点击按年化总 GDP 排序"},
		{"key": "gdp_pc", "lbl": "人均GDP", "w": c4_w, "align": "right", "tip": "点击按人均年产值 (£/人) 排序"},
		{"key": "population", "lbl": "总人口", "w": c5_w, "align": "right", "tip": "点击按国内总人口及世界占比排序"},
		{"key": "sol", "lbl": "生活水平", "w": c6_w, "align": "right", "tip": "点击按国民平均生活水平 (SoL) 排序"},
		{"key": "literacy", "lbl": "识字率", "w": c7_w, "align": "right", "tip": "点击按成年识字率百分比排序"},
		{"key": "military", "lbl": "陆海兵力", "w": c8_w, "align": "right", "tip": "点击按常备陆军营+海军舰队总兵力排序"},
	]

	# Column Header Bar (clickable sorting + active ascending/descending chevron)
	var hdr_rect := Rect2(tbl.position.x, tbl.position.y, tbl.size.x, hdr_h)
	prim.host.draw_rect(hdr_rect, Color(0.11, 0.135, 0.145, 0.96))
	prim.host.draw_rect(hdr_rect, UITheme.BRASS, false, 1.1)
	var hx := hdr_rect.position.x
	for ci in range(cols.size()):
		var col: Dictionary = cols[ci]
		var cw: float = float(col.w)
		var ckey: String = str(col.key)
		var cr := Rect2(hx, hdr_rect.position.y, cw, hdr_h)
		var is_act: bool = (ckey != "" and cur_sort == ckey)
		if is_act:
			prim.host.draw_rect(Rect2(cr.position.x + 1.0, cr.position.y + 1.0, cr.size.x - 2.0, cr.size.y - 2.0), Color(0.24, 0.20, 0.12, 0.95))
			prim.host.draw_rect(Rect2(cr.position.x + 1.0, cr.end.y - 3.0, cr.size.x - 2.0, 2.5), UITheme.BRASS_BRIGHT)
		if ci > 0:
			prim.host.draw_line(Vector2(hx, cr.position.y + 4.0), Vector2(hx, cr.end.y - 4.0), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55), 1.0)
		var arrow_s: String = (" ▼" if sort_desc else " ▲") if is_act else ""
		var lbl_s: String = str(col.lbl) + arrow_s
		var lbl_col: Color = UITheme.BRASS_BRIGHT if is_act else UITheme.BRIGHT
		if str(col.align) == "center":
			prim.center_text(lbl_s, cr, 11, lbl_col, "display", is_act)
		elif str(col.align) == "right":
			var lw_h := theme.measure(lbl_s, 11, "display")
			prim.text(lbl_s, Vector2(cr.end.x - lw_h - 8.0, cr.position.y + 19.0), 11, lbl_col, "display", is_act)
		else:
			prim.text(lbl_s, Vector2(cr.position.x + 8.0, cr.position.y + 19.0), 11, lbl_col, "display", is_act)
		if ckey != "":
			prim.register_button(cr, "set_rank_sort", [ckey], "")
		hx += cw

	# Scrollable Country Rows (1 country per row, continuous scroll via main.rank_page)
	var rows_top := hdr_rect.end.y + 4.0
	var rows_bot := tbl.end.y
	var row_h := 30.0
	var stride := 32.0
	var vis_rows := maxi(6, int(floor((rows_bot - rows_top + 2.0) / stride)))
	var max_start := maxi(0, rows.size() - vis_rows)
	main.set_meta("_stats_max_row", max_start)
	var start_idx := clampi(int(main.get("rank_page")), 0, max_start)
	main.rank_page = start_idx
	var end_idx := mini(start_idx + vis_rows, rows.size())

	var ry := rows_top
	for i in range(start_idx, end_idx):
		var r_d: Dictionary = rows[i]
		var cid: String = str(r_d.cid)
		var is_p: bool = bool(r_d.is_player)
		var is_dec: bool = bool(r_d.get("decentralized", false))
		var m_rank: int = int(r_d.metric_rank)
		var row_r := Rect2(tbl.position.x, ry, tbl.size.x, row_h)

		var row_bg: Color
		var row_bd: Color
		if is_p:
			row_bg = Color(0.18, 0.22, 0.15, 0.96)
			row_bd = UITheme.BRASS_BRIGHT
		elif i % 2 == 0:
			row_bg = Color(0.088, 0.106, 0.114, 0.92)
			row_bd = Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.36)
		else:
			row_bg = Color(0.072, 0.090, 0.098, 0.92)
			row_bd = Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.28)
		prim.host.draw_rect(row_r, row_bg)
		prim.host.draw_rect(row_r, row_bd, false, 1.2 if is_p else 0.7)

		# Subtle column vertical guides + highlight active sorted column band
		var cx := row_r.position.x
		for ci in range(cols.size()):
			var cw: float = float(cols[ci].w)
			var ckey: String = str(cols[ci].key)
			if ckey != "" and cur_sort == ckey and not is_p:
				prim.host.draw_rect(Rect2(cx + 1.0, row_r.position.y + 1.0, cw - 2.0, row_r.size.y - 2.0), Color(0.90, 0.75, 0.40, 0.05))
			if ci > 0:
				prim.host.draw_line(Vector2(cx, row_r.position.y + 3.0), Vector2(cx, row_r.end.y - 3.0), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.25), 1.0)
			cx += cw

		# Col 0: Global Rank Badge (#metric_rank)
		var rk_r := Rect2(row_r.position.x, row_r.position.y, c0_w, row_h)
		var rk_col := UITheme.BRASS_BRIGHT if m_rank == 1 else (Color("#d2dce6") if m_rank == 2 else (Color("#cd8c52") if m_rank == 3 else (UITheme.BLUE if is_p else UITheme.MUTED)))
		prim.center_text("#%d" % m_rank, rk_r, 11, rk_col, "numbers", m_rank <= 3 or is_p)

		# Col 1: Flag + Country Name + Power Rank Tier Tag
		var col1_x := row_r.position.x + c0_w
		Flags.draw_flag(prim.host, cid, Rect2(col1_x + 6.0, row_r.position.y + 6.0, 26.0, 18.0), sim.countries.get(cid, {}))
		var rshort: String = "本国" if is_p else ("部落" if is_dec else str(r_d.get("rank_info", {}).get("short", "主权")))
		var tier_col := UITheme.BRASS_BRIGHT if is_p else (Color(0.58, 0.56, 0.50) if is_dec else (UITheme.GREEN if bool(r_d.get("recognized", false)) else UITheme.AMBER))
		var tag_w := theme.measure(rshort, 9, "body") + 10.0
		var tag_r := Rect2(col1_x + c1_w - tag_w - 6.0, row_r.position.y + 6.0, tag_w, 18.0)
		prim.host.draw_rect(tag_r, Color(0.06, 0.075, 0.08, 0.86))
		prim.host.draw_rect(tag_r, Color(tier_col.r, tier_col.g, tier_col.b, 0.55), false, 0.8)
		prim.center_text(rshort, tag_r, 9, tier_col, "body")
		var nm_x := col1_x + 38.0
		var nm_w := maxf(48.0, tag_r.position.x - nm_x - 6.0)
		var nm_col := UITheme.BRASS_BRIGHT if is_p else (UITheme.MUTED if is_dec else UITheme.BRIGHT)
		prim.text(theme.ellipsis(str(r_d.name), nm_w, 12, "display"), Vector2(nm_x, row_r.position.y + 19.0), 12, nm_col, "display", is_p or m_rank <= 8)

		# Cols 2..8: Prestige, GDP, GDP/cap, Population, SoL, Literacy, Army/Navy
		var c2_x := col1_x + c1_w
		var c3_x := c2_x + c2_w
		var c4_x := c3_x + c3_w
		var c5_x := c4_x + c4_w
		var c6_x := c5_x + c5_w
		var c7_x := c6_x + c6_w
		var c8_x := c7_x + c7_w

		var cell_vals := [
			[c2_x, c2_w, "%d" % int(r_d.prestige), UITheme.BRASS_BRIGHT if cur_sort == "prestige" else UITheme.TEXT],
			[c3_x, c3_w, "%s (%.1f%%)" % [UITheme.money(float(r_d.gdp)), float(r_d.gdp_share) * 100.0] if float(r_d.gdp_share) >= 0.01 else UITheme.money(float(r_d.gdp)), UITheme.BRASS_BRIGHT if cur_sort == "gdp" else UITheme.BRIGHT],
			[c4_x, c4_w, "£%.1f" % float(r_d.gdp_pc), UITheme.GREEN if cur_sort == "gdp_pc" else UITheme.TEXT],
			[c5_x, c5_w, ("%.2fM" % float(r_d.population)) if float(r_d.population) >= 0.05 else ("%.1f万" % (float(r_d.population) * 100.0)), UITheme.BLUE if cur_sort == "population" else UITheme.TEXT],
			[c6_x, c6_w, "%.1f" % float(r_d.sol), UITheme.GREEN if float(r_d.sol) >= 12.0 else (UITheme.AMBER if float(r_d.sol) >= 6.0 else UITheme.MUTED)],
			[c7_x, c7_w, "%.1f%%" % float(r_d.literacy), UITheme.BLUE if cur_sort == "literacy" else UITheme.TEXT],
			[c8_x, c8_w, "%d (%d/%d)" % [int(r_d.military), int(r_d.army), int(r_d.navy)], UITheme.RED if cur_sort == "military" else UITheme.MUTED],
		]
		for cv in cell_vals:
			var vx: float = float(cv[0])
			var vw: float = float(cv[1])
			var vs: String = str(cv[2])
			var vcol: Color = cv[3]
			var s_fit := theme.ellipsis(vs, vw - 10.0, 11, "numbers")
			var ms_w := theme.measure(s_fit, 11, "numbers")
			prim.text(s_fit, Vector2(vx + vw - ms_w - 8.0, row_r.position.y + 19.0), 11, vcol, "numbers")

		prim.register_button(row_r, "inspect_country", [cid], "")
		ry += stride

	# Vertical Scrollbar Track & Proportional Thumb on Right
	var sb_x := tbl.end.x + 5.0
	var sb_top_y := hdr_rect.position.y
	var sb_btn_h := 20.0
	if start_idx > 0:
		prim.button(Rect2(sb_x, sb_top_y, scroll_bar_w - 2.0, sb_btn_h), "▴", false, "set_rank_page", [maxi(0, start_idx - vis_rows)], "向上滚动", "", 10, "secondary")
	var track_y := sb_top_y + (sb_btn_h + 3.0 if start_idx > 0 else 0.0)
	var track_end_y := rows_bot - (sb_btn_h + 3.0 if start_idx < max_start else 0.0)
	var track_h := maxf(40.0, track_end_y - track_y)
	var track_r := Rect2(sb_x + 2.0, track_y, scroll_bar_w - 6.0, track_h)
	prim.host.draw_rect(track_r, Color(0.055, 0.07, 0.078, 0.85))
	prim.host.draw_rect(track_r, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.40), false, 1.0)
	if rows.size() > 0:
		var thumb_ratio := clampf(float(vis_rows) / float(rows.size()), 0.06, 1.0)
		var thumb_h := maxf(20.0, track_h * thumb_ratio)
		var scroll_frac := float(start_idx) / float(maxi(1, max_start))
		var thumb_y := track_y + (track_h - thumb_h) * scroll_frac
		var thumb_r := Rect2(track_r.position.x + 1.0, thumb_y, track_r.size.x - 2.0, thumb_h)
		prim.host.draw_rect(thumb_r, UITheme.BRASS_BRIGHT)
	if start_idx < max_start:
		prim.button(Rect2(sb_x, rows_bot - sb_btn_h, scroll_bar_w - 2.0, sb_btn_h), "▾", false, "set_rank_page", [mini(max_start, start_idx + vis_rows)], "向下滚动", "", 10, "secondary")

	# Ledger Footer Status Strip
	var foot_r := Rect2(area.position.x, area.end.y - foot_h, area.size.x, foot_h)
	prim.panel(foot_r, UITheme.INSET, UITheme.LINE)
	var p_pos_txt := ("第 %d–%d 行 / 共 %d 国 · 滚轮滚动 · 点击表头排序" % [
		start_idx + 1 if not rows.is_empty() else 0,
		end_idx,
		total_c
	])
	prim.text(theme.ellipsis(p_pos_txt, foot_r.size.x - 16.0, 11, "body"), Vector2(foot_r.position.x + 10.0, foot_r.position.y + 16.0), 11, UITheme.MUTED)


static func _draw_goods_crowns_leaderboard(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var lb_d: Dictionary = sim.world_goods_producers_leaderboard()
	var rows: Array = lb_d.get("rows", [])
	var top1_cnt: int = int(lb_d.get("player_top1_count", 0))
	var top3_cnt: int = int(lb_d.get("player_top3_count", 0))
	var tot_goods: int = int(lb_d.get("total_goods", rows.size()))
	var prod_prest: int = int(lb_d.get("player_prod_prestige", 0))

	var sum_r := Rect2(area.position.x, area.position.y, area.size.x, 30.0)
	prim.panel(sum_r, UITheme.INSET, UITheme.BRASS)
	var sum_txt := "本国大宗商品产冠总览: 全球 #1 产冠 %d 项 · 全球前三 %d / %d 项 · 累计产冠威望 +%d 点" % [top1_cnt, top3_cnt, tot_goods, prod_prest]
	prim.text(theme.ellipsis(sum_txt, sum_r.size.x - 20.0, 12, "display"), sum_r.position + Vector2(10.0, 19.0), 12, UITheme.BRASS_BRIGHT, "display")

	var hdr_r := Rect2(area.position.x, sum_r.end.y + 6.0, area.size.x, 24.0)
	prim.panel(hdr_r, UITheme.INSET, UITheme.LINE)
	prim.text("大宗商品 · 本地市价 / 全球总产", hdr_r.position + Vector2(10.0, 16.0), 10, UITheme.MUTED)
	var podium_x := area.position.x + clampf(area.size.x * 0.25, 195.0, 270.0)
	var podium_w := clampf(area.size.x * 0.50, 320.0, 560.0)
	prim.text("全球前三主产国 (#1 冠 · #2 亚 · #3 季 · 份额 & 威望)", Vector2(podium_x, hdr_r.position.y + 16.0), 10, UITheme.BRASS_BRIGHT)
	prim.text("我国位次 & 全球份额", Vector2(podium_x + podium_w + 12.0, hdr_r.position.y + 16.0), 10, UITheme.MUTED)

	var ry := hdr_r.end.y + 5.0
	var list_top_y := ry
	var row_h := 44.0
	var stride := 48.0
	var per_page := clampi(int((area.end.y - 34.0 - ry + 4.0) / stride), 4, 12)
	var total_rows := rows.size()
	var page := clampi(int(main.get("rank_page")), 0, maxi(0, total_rows - per_page))
	main.rank_page = page
	main.set_meta("_goods_max_page", maxi(0, total_rows - per_page))

	for i in range(page, mini(page + per_page, rows.size())):
		if ry + row_h > area.end.y - 32.0:
			break
		var g_d: Dictionary = rows[i]
		var gk: String = str(g_d.get("good", ""))
		var gname: String = str(g_d.get("name", gk))
		var p_rk: int = int(g_d.get("player_rank", 0))
		var p_sh: float = float(g_d.get("player_share", 0.0))
		var card := Rect2(area.position.x, ry, area.size.x, row_h)
		var is_top1: bool = (p_rk == 1)
		var is_top3: bool = (p_rk > 0 and p_rk <= 3)
		var border_col := UITheme.BRASS_BRIGHT if is_top1 else (UITheme.GREEN if is_top3 else UITheme.LINE)
		var fill_col := Color(0.18, 0.21, 0.16, 0.95) if is_top3 else UITheme.CARD
		prim.panel(card, fill_col, border_col)

		var g_ic_r := Rect2(card.position.x + 8.0, card.position.y + 8.0, 28.0, 28.0)
		prim.host.draw_rect(g_ic_r, Color(0.06, 0.08, 0.09, 0.92))
		prim.host.draw_rect(g_ic_r, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.50), false, 0.9)
		var gtex: Texture2D = theme.good_texture(gk)
		if gtex != null:
			prim.host.draw_texture_rect(gtex, g_ic_r.grow(-2.0), false, Color.WHITE)
		else:
			theme.icon(prim.host, "factory", g_ic_r.get_center(), 0.55, UITheme.BRASS_BRIGHT)
		var gx_txt := card.position.x + 42.0
		var g_max_w := maxf(80.0, podium_x - gx_txt - 8.0)
		var pg_mark: String = " ★名牌" if bool(g_d.get("is_prestige_good", false)) else ""
		prim.text(theme.ellipsis(gname + pg_mark, g_max_w, 13, "display"), Vector2(gx_txt, card.position.y + 18.0), 13, UITheme.BRASS_BRIGHT if is_top1 else UITheme.BRIGHT, "display", true)
		var chg_pct: float = float(g_d.get("price_change_pct", 0.0))
		var sub_g := "£%.1f (%+d%%) · 全球 %.0f" % [float(g_d.get("player_price", 20.0)), int(roundf(chg_pct)), float(g_d.get("world_output", 0.0))]
		prim.text(theme.ellipsis(sub_g, g_max_w, 10, "numbers"), Vector2(gx_txt, card.position.y + 35.0), 10, UITheme.MUTED, "numbers")

		var top_p: Array = g_d.get("top_producers", [])
		var slot_w := (podium_w - 12.0) / 3.0
		for ti in range(mini(3, top_p.size())):
			var tp: Dictionary = top_p[ti]
			var tcid: String = str(tp.get("cid", ""))
			var is_tp: bool = bool(tp.get("is_player", false))
			var s_rect := Rect2(podium_x + float(ti) * (slot_w + 6.0), card.position.y + 5.0, slot_w, row_h - 10.0)
			var s_col := UITheme.BRASS_BRIGHT if ti == 0 else (UITheme.GREEN if is_tp else UITheme.LINE)
			prim.panel(s_rect, UITheme.INSET, s_col)
			Flags.draw_flag(prim.host, tcid, Rect2(s_rect.position.x + 4.0, s_rect.position.y + 8.0, 24.0, 16.0), sim.countries.get(tcid, {}))
			var tx_p := s_rect.position.x + 31.0
			var tw_p := maxf(32.0, s_rect.size.x - 34.0)
			prim.text(theme.ellipsis("#%d %s" % [ti + 1, str(tp.get("name", tcid))], tw_p, 10, "display"), Vector2(tx_p, s_rect.position.y + 14.0), 10, UITheme.BRASS_BRIGHT if is_tp else UITheme.BRIGHT, "display", is_tp)
			prim.text(theme.ellipsis("%.0f%% (+%d威)" % [float(tp.get("share", 0.0)), int(tp.get("prestige", 0))], tw_p, 9, "numbers"), Vector2(tx_p, s_rect.position.y + 28.0), 9, UITheme.GREEN if ti == 0 else UITheme.MUTED, "numbers")

		var pr_x := podium_x + podium_w + 12.0
		var pr_w := maxf(70.0, card.end.x - pr_x - 8.0)
		var pr_str := ("我国 #%d (+%d威)" % [p_rk, int(g_d.get("player_prestige", 0))]) if is_top3 else (("我国 #%d" % p_rk) if p_rk > 0 else "我国未产出")
		var pr_col := UITheme.BRASS_BRIGHT if is_top1 else (UITheme.GREEN if is_top3 else (UITheme.BLUE if p_rk > 0 else UITheme.MUTED))
		prim.text(theme.ellipsis("%s · %.1f%%" % [pr_str, p_sh], pr_w, 11, "numbers"), Vector2(pr_x, card.position.y + 18.0), 11, pr_col, "numbers", is_top3)
		prim.bar(Rect2(pr_x, card.position.y + 25.0, pr_w, 10.0), clampf(p_sh / 50.0, 0.0, 1.0), pr_col)
		ry += stride

	main.rank_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 30.0, area.size.x, 28.0), page, per_page, total_rows, "set_rank_page", list_top_y, rows.size(), 1)


static func _draw_treaty_workbench_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	# 1. Build candidate treaty partners list
	var cands: Array[Dictionary] = []
	for cid_v in sim.countries:
		var cid: String = str(cid_v)
		if cid == sim.player or sim.is_country_extinct(cid):
			continue
		var cm: Dictionary = sim.countries[cid]
		if bool(cm.get("decentralized", false)):
			continue
		var score: float = float(cm.get("prestige", 0)) * 0.45 + float(sim.country_leverage.get(cid, 0.0)) * 1.5 + float(sim.relations.get(cid, 0)) + (80.0 if bool(cm.get("playable", false)) else 0.0)
		cands.append({"cid": cid, "name": str(cm.get("name", cid)), "meta": cm, "score": score})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score))

	var target_cid: String = str(main.get("treaty_target_cid"))
	var valid_target := false
	for c_it in cands:
		if str(c_it.cid) == target_cid:
			valid_target = true
			break
	if not valid_target and not cands.is_empty():
		target_cid = str(cands[0].cid)
		main.treaty_target_cid = target_cid

	var tmeta: Dictionary = sim.countries.get(target_cid, {})
	var tname: String = str(tmeta.get("name", target_cid))
	var draft_clauses: Array = main.treaty_draft_clauses if main.get("treaty_draft_clauses") is Array else []
	var draft_opts: Dictionary = {"weekly_payment": float(main.get("treaty_weekly_payment")) if main.get("treaty_weekly_payment") != null else 1000.0}
	var ev: Dictionary = sim.evaluate_treaty_draft(target_cid, draft_clauses, draft_opts)

	# ── Right Column: Treaty Draft Summary & Live AI Acceptance Evaluation ──
	var sy := TabHelpers.section_header(prim, sr, "条约草案与AI意愿核算")
	var acc_box := Rect2(sr.position.x, sy, sr.size.x, 66.0)
	var net_acc: int = int(ev.get("net_acceptance", 0))
	var can_rat: bool = bool(ev.get("can_ratify", false))
	var acc_col := UITheme.GREEN if net_acc >= 0 else UITheme.RED
	prim.panel(acc_box, UITheme.INSET, acc_col)
	var verdict_s := "对方同意签署 ✓" if net_acc >= 0 else "对方拒绝草案 ✗"
	prim.text("对 %s 净接受度: %+d" % [theme.ellipsis(tname, 88.0, 12, "display"), net_acc], acc_box.position + Vector2(10.0, 19.0), 12, UITheme.BRIGHT, "display")
	var vw_v := theme.measure(verdict_s, 11, "body")
	prim.text(verdict_s, Vector2(acc_box.end.x - vw_v - 10.0, acc_box.position.y + 19.0), 11, acc_col)
	TabHelpers.draw_diverging_bar(prim, Rect2(acc_box.position.x + 10.0, acc_box.position.y + 28.0, acc_box.size.x - 20.0, 8.0), clampf(float(net_acc) / 60.0, -1.0, 1.0), UITheme.RED, UITheme.GREEN)
	prim.text("基础意愿 %+d  +  条款权重 %+d  =  %+d" % [int(ev.get("base_score", 0)), int(ev.get("clause_score", 0)), net_acc], acc_box.position + Vector2(10.0, 54.0), 11, UITheme.BRASS_BRIGHT, "numbers")
	sy += 72.0

	var inf_cost: float = float(ev.get("inf_cost", 0.0))
	var disc_pct: int = int(ev.get("discount_pct", 0))
	var inf_str := "%.0f 影 (含联合-%d%%)" % [inf_cost, disc_pct] if disc_pct > 0 else "%.0f 影响力" % inf_cost
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "总影响力消耗", inf_str, UITheme.BLUE if sim.influence >= inf_cost else UITheme.RED)
	sy += 27.0
	var cash_cost: float = float(ev.get("cash_cost", 0.0))
	var cash_str := "获对方贡金 +%s" % UITheme.money(absf(cash_cost)) if cash_cost < -0.5 else ("我方拨付 -%s" % UITheme.money(cash_cost) if cash_cost > 0.5 else "£0 (无现金交割)")
	var cash_col := UITheme.GREEN if cash_cost < -0.5 else (UITheme.AMBER if cash_cost > 0.5 else UITheme.TEXT)
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "国库资金交割", cash_str, cash_col)
	sy += 28.0

	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "AI 接受度权重明细")
	var factors: Array = ev.get("factors", [])
	for fi in range(factors.size()):
		if sy + 20.0 > sr.end.y - 88.0:
			break
		var f_it: Dictionary = factors[fi]
		var fv: int = int(f_it.get("val", 0))
		var f_col := UITheme.GREEN if fv > 0 else (UITheme.RED if fv < 0 else UITheme.MUTED)
		var f_val_s := "%+d" % fv
		var f_vw := theme.measure(f_val_s, 11, "numbers")
		prim.text(theme.ellipsis(str(f_it.get("label", "")), sr.size.x - f_vw - 14.0, 11, "body"), Vector2(sr.position.x + 4.0, sy + 14.0), 11, UITheme.TEXT)
		prim.text(f_val_s, Vector2(sr.end.x - f_vw - 4.0, sy + 14.0), 11, f_col, "numbers")
		sy += 20.0

	var valid_clauses: Array = ev.get("valid_clauses", [])
	var status_msg: String = "已拟妥 %d 款联合条约，点击下方正式换文签署。" % valid_clauses.size() if can_rat else str(ev.get("error", "请勾选条约条款"))
	var msg_y := sr.end.y - (82.0 if can_rat or not draft_clauses.is_empty() else 52.0)
	prim.text(theme.ellipsis(status_msg, sr.size.x - 4.0, 10, "body"), Vector2(sr.position.x + 2.0, msg_y), 10, UITheme.GREEN if can_rat else UITheme.AMBER)
	if not draft_clauses.is_empty():
		prim.button(Rect2(sr.position.x, sr.end.y - 62.0 if can_rat else sr.end.y - 32.0, sr.size.x, 26.0), "清空条约草案 (%d)" % draft_clauses.size(), false, "clear_treaty_draft", [], "清空当前勾选的所有条约条款", "", 11, "secondary")
	if can_rat:
		prim.button(Rect2(sr.position.x, sr.end.y - 32.0, sr.size.x, 30.0), "正式签署联合条约 (%d款) ▸" % valid_clauses.size(), false, "ratify_treaty_draft", [], status_msg, "wax_seal", 12, "primary")

	# ── Center Workspace: Top Partner Selector Bar + 3-Column Categorized Clause Grid ──
	var top_bar := Rect2(area.position.x, area.position.y, area.size.x, 54.0)
	prim.glass_card(top_bar, UITheme.BRASS_BRIGHT, true)
	Flags.draw_flag(prim.host, target_cid, Rect2(top_bar.position.x + 10.0, top_bar.position.y + 13.0, 42.0, 28.0), tmeta)
	var att_d: Dictionary = sim.ai_attitude(target_cid)
	var rel: int = int(sim.relations.get(target_cid, 0))
	var lev: float = float(sim.country_leverage.get(target_cid, 0.0))
	var ob_cnt: int = int(sim.obligations.get(target_cid, 0))
	var left_info_w := clampf(area.size.x * 0.36, 220.0, 310.0)
	prim.text(theme.ellipsis("缔约对象: %s (%s)" % [tname, str(sim.country_rank_info(target_cid).get("short", "主权"))], left_info_w - 60.0, 14, "display"), top_bar.position + Vector2(60.0, 22.0), 14, UITheme.BRIGHT, "display", true)
	prim.text(theme.ellipsis("态度 %s · 关系 %+d · 杠杆 %.0f%% · 欠我人情 %d" % [str(att_d.get("label", "中立")), rel, lev, ob_cnt], left_info_w - 60.0, 11, "body"), top_bar.position + Vector2(60.0, 42.0), 11, UITheme.BRASS_BRIGHT)

	# Smooth sliding Partner Switcher Pills on right half of top_bar (wheel or active arrows)
	var p_per := 4
	var max_p_off := maxi(0, cands.size() - p_per)
	var p_off := clampi(int(main.get("treaty_partner_page")), 0, max_p_off)
	main.treaty_partner_page = p_off
	var show_prev := p_off > 0
	var show_next := p_off < max_p_off
	var px0 := top_bar.position.x + left_info_w + 6.0
	var nav_w := (30.0 if show_prev else 0.0) + (30.0 if show_next else 0.0) + (4.0 if (show_prev or show_next) else 0.0)
	var avail_pw := maxf(160.0, top_bar.end.x - px0 - nav_w - 8.0)
	var pill_w := (avail_pw - float(p_per - 1) * 4.0) / float(p_per)
	for pi in range(p_off, mini(p_off + p_per, cands.size())):
		var loc_i := pi - p_off
		var pc: Dictionary = cands[pi]
		var pcid: String = str(pc.cid)
		var is_t: bool = (pcid == target_cid)
		var prect := Rect2(px0 + float(loc_i) * (pill_w + 4.0), top_bar.position.y + 13.0, pill_w, 28.0)
		prim.button(prect, str(pc.name), is_t, "select_treaty_partner", [pcid], "切换缔约谈判对象为 %s" % str(pc.name), "", 11, "default" if is_t else "secondary")
	if show_prev:
		var prev_x := top_bar.end.x - (62.0 if show_next else 32.0)
		prim.button(Rect2(prev_x, top_bar.position.y + 13.0, 26.0, 28.0), "◂", false, "cycle_treaty_partner_page", [-1], "向左滚动缔约对象（支持鼠标滚轮）", "", 11, "secondary")
	if show_next:
		prim.button(Rect2(top_bar.end.x - 32.0, top_bar.position.y + 13.0, 26.0, 28.0), "▸", false, "cycle_treaty_partner_page", [1], "向右滚动缔约对象（支持鼠标滚轮）", "", 11, "secondary")

	# 3-Column Categorized Clause Selection Workbench (hides inapplicable clauses)
	var cols_y := top_bar.end.y + 6.0
	var col_gap := 8.0
	var col_w := (area.size.x - col_gap * 2.0) / 3.0
	var cat_defs := [
		{"id": "mutual", "title": "一、互惠共缔条款", "col": UITheme.BLUE},
		{"id": "demand", "title": "二、向对方索取特权", "col": UITheme.BRASS_BRIGHT},
		{"id": "offer", "title": "三、我方提供筹码补偿", "col": UITheme.GREEN},
	]
	var all_articles: Array = sim.treaty_workbench_articles()
	var cards_top := cols_y + 24.0
	var avail_cards_h := maxf(220.0, area.end.y - cards_top - 2.0)
	var card_gap := 5.0
	var card_h := clampf((avail_cards_h - card_gap * 4.0) / 5.0, 44.0, 68.0)

	for ci in range(cat_defs.size()):
		var cdef: Dictionary = cat_defs[ci]
		var cat_id: String = str(cdef.id)
		var cx := area.position.x + float(ci) * (col_w + col_gap)
		var hdr_box := Rect2(cx, cols_y, col_w, 20.0)
		prim.panel(hdr_box, UITheme.INSET, cdef.col)
		prim.text(str(cdef.title), hdr_box.position + Vector2(8.0, 14.5), 11, cdef.col, "display")

		var row_idx := 0
		for art in all_articles:
			if str(art.get("cat", "")) != cat_id:
				continue
			var aid: String = str(art.get("id", ""))
			var aname: String = str(art.get("name", aid))
			var chk: Dictionary = DiplomacyEngine.is_treaty_clause_available(sim, target_cid, aid)
			var is_avail: bool = bool(chk.get("ok", false))
			var is_sel: bool = aid in draft_clauses
			if not is_avail and not is_sel:
				continue
			var cy := cards_top + float(row_idx) * (card_h + card_gap)
			if cy + card_h > area.end.y:
				break
			var crect := Rect2(cx, cy, col_w, card_h)
			var acc_delta: int = int(art.get("accept", 0))
			var inf_v: float = float(art.get("inf", 0.0))
			var cash_v: float = float(art.get("cash", 0.0))
			var cost_parts: Array[String] = []
			if inf_v > 0.0:
				cost_parts.append("%.0f影" % inf_v)
			if cash_v > 0.0:
				cost_parts.append("付%s" % UITheme.money(cash_v))
			elif cash_v < 0.0:
				cost_parts.append("收%s" % UITheme.money(absf(cash_v)))
			if cost_parts.is_empty():
				cost_parts.append("免影响力")
			var tip_a := "【%s】%s\n接受度权重: %+d · 成本: %s · 关系 %+d · 杠杆 +%.0f" % [
				aname, str(art.get("desc", "")), acc_delta, " / ".join(cost_parts),
				int(art.get("rel", 0)), float(art.get("lev", 0.0))
			]
			prim.button(crect, "", is_sel, "toggle_treaty_clause", [aid], tip_a, "", 11, "default" if is_sel else "secondary")
			if is_sel:
				prim.host.draw_rect(crect, UITheme.BRASS_BRIGHT, false, 1.5)

			var prefix_s := "☑ " if is_sel else "☐ "
			var badge_s := "%+d" % acc_delta
			var b_col := UITheme.GREEN if acc_delta > 0 else (UITheme.RED if acc_delta < 0 else UITheme.BRASS_BRIGHT)
			var bw_b := theme.measure(badge_s, 11, "numbers") + 12.0
			var b_rect := Rect2(crect.end.x - bw_b - 6.0, crect.position.y + 6.0, bw_b, 18.0)
			prim.panel(b_rect, UITheme.INSET, b_col)
			prim.center_text(badge_s, b_rect, 10, b_col, "numbers")

			prim.text(theme.ellipsis(prefix_s + aname, crect.size.x - bw_b - 18.0, 12, "display"), crect.position + Vector2(8.0, 19.0), 12, UITheme.BRIGHT, "display", is_sel)
			if card_h >= 46.0:
				var sub_line := "%s · 关系%+d 杠杆+%.0f" % ["·".join(cost_parts), int(art.get("rel", 0)), float(art.get("lev", 0.0))]
				prim.text(theme.ellipsis(sub_line, crect.size.x - 16.0, 10, "body"), crect.position + Vector2(8.0, card_h - 8.0), 10, UITheme.BRASS_BRIGHT if is_sel else UITheme.MUTED)
			row_idx += 1
		if row_idx == 0:
			var emp_c := Rect2(cx, cards_top, col_w, 48.0)
			prim.panel(emp_c, UITheme.INSET, UITheme.LINE)
			prim.center_text("暂无可拟此类条款", emp_c, 11, UITheme.MUTED)


static func _draw_bloc_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	# ── Right Column: High-Leverage Outreach Candidates ──
	var sy := TabHelpers.section_header(prim, sr, "外交拉拢对象 (≥50%杠杆/≥40关系)")
	var cands: Array = []
	var cur_m: Array = sim.power_bloc.get("members", [])
	for cid in sim.countries:
		if cid == sim.player or cid in cur_m or sim.is_country_extinct(cid):
			continue
		var meta: Dictionary = sim.countries[cid]
		if bool(meta.get("decentralized", false)):
			continue
		var score := float(sim.country_leverage.get(cid, 0.0)) * 2.0 + float(sim.relations.get(cid, 0)) + float(meta.get("prestige", 0)) * 0.25
		cands.append({"id": cid, "score": score, "meta": meta})
	cands.sort_custom(func(a, b): return a.score > b.score)
	var cand_h := 72.0
	var cand_stride := 76.0
	var cand_per := clampi(int((sr.end.y - 30.0 - sy + 4.0) / cand_stride), 2, 10)
	var cand_cap := mini(12, cands.size())
	var cand_total := cand_cap
	var cpage := clampi(main.bloc_cand_page, 0, maxi(0, cand_total - cand_per))
	for ci in range(cpage, mini(cpage + cand_per, cand_cap)):
		if sy + cand_h > sr.end.y - 30.0:
			break
		var item: Dictionary = cands[ci]
		var ccard := Rect2(sr.position.x, sy, sr.size.x, cand_h)
		prim.panel(ccard, UITheme.CARD, UITheme.LINE)
		Flags.draw_flag(prim.host, item.id, Rect2(ccard.position.x + 10.0, ccard.position.y + 8.0, 32.0, 21.0), item.meta)
		prim.text(theme.ellipsis(str(item.meta.get("name", item.id)), sr.size.x - 58.0, 13, "display"), ccard.position + Vector2(48.0, 20.0), 13, UITheme.BRIGHT, "display", true)
		var lev: float = float(sim.country_leverage.get(item.id, 0.0))
		prim.text("杠杆 %.0f%% · 态度 %s" % [lev, str(sim.ai_attitude(str(item.id)).get("label", "中立"))], ccard.position + Vector2(48.0, 37.0), 11, UITheme.BLUE if lev >= 50.0 else UITheme.MUTED)
		var bw := (sr.size.x - 26.0) * 0.5
		prim.button(Rect2(ccard.position.x + 10.0, ccard.end.y - 28.0, bw, 22.0), "杠杆+ (-15影)", false, "build_leverage", [item.id], "扩增外交杠杆", "", 10, "secondary")
		prim.button(Rect2(ccard.position.x + 16.0 + bw, ccard.end.y - 28.0, bw, 22.0), "纳入集团 (-20)", false, "invite_to_bloc", [item.id], "邀请加入势力集团", "", 10, "primary")
		sy += cand_stride
	main.bloc_cand_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - 24.0, sr.size.x, 22.0), cpage, cand_per, cand_total, "set_bloc_cand_page", sr.position.y + 34.0, cand_cap, 1)

	# ── Center Workspace: Bloc Identity Header + 6 Core Principles Grid ──
	var has_bloc: bool = not sim.power_bloc.is_empty()
	var compact := area.size.y < 600.0
	var top_h := 124.0 if compact else 144.0
	var top_card := Rect2(area.position.x, area.position.y, area.size.x, top_h)
	prim.glass_card(top_card, UITheme.BRASS_BRIGHT if has_bloc else UITheme.LINE, true)
	var id_keys := Data.BLOC_IDENTITIES.keys()

	if not has_bloc:
		prim.text("势力集团 — 尚未组建", top_card.position + Vector2(14.0, 24.0), 16, UITheme.BRIGHT, "display")
		prim.text("选择一种核心纲领创立跨国势力集团（需 25 影响力，且 25 威望或拥有属国）：", top_card.position + Vector2(14.0, 44.0), 12, UITheme.MUTED)
		var bw3 := (top_card.size.x - 40.0) / 3.0
		var b_y0 := top_card.position.y + 56.0
		var b_step := 33.0 if compact else 38.0
		var b_h := 27.0 if compact else 32.0
		for ii in range(id_keys.size()):
			var ik: String = id_keys[ii]
			var ispec: Dictionary = Data.BLOC_IDENTITIES[ik]
			var r := int(ii / 3)
			var c := ii % 3
			prim.button(Rect2(top_card.position.x + 14.0 + float(c) * (bw3 + 6.0), b_y0 + float(r) * b_step, bw3, b_h), ispec.name, false, "create_bloc", [ik], ispec.desc, "", 11, "primary")
	else:
		var ident: String = str(sim.power_bloc.get("identity", "trade_league"))
		var b_name: String = str(sim.power_bloc.get("name", "势力集团"))
		var coh: float = float(sim.power_bloc.get("cohesion", 70.0))
		var members: Array = sim.power_bloc.get("members", [])
		var prins: Array = sim.power_bloc.get("principles", [])
		prim.text("%s  [%s]" % [b_name, Data.BLOC_IDENTITIES.get(ident, {}).get("name", ident)], top_card.position + Vector2(14.0, 24.0), 16, UITheme.BRASS_BRIGHT, "display", true)
		prim.progress_row(Rect2(top_card.position.x + 14.0, top_card.position.y + 34.0, top_card.size.x - 28.0, 28.0), "集团内部凝聚力 (成员: %d 国 · 信条: %d/3)" % [members.size(), prins.size()], coh / 100.0, UITheme.GREEN if coh >= 60.0 else UITheme.AMBER, "%d%%" % int(round(coh)))
		var fx := top_card.position.x + 14.0
		var m_ty := top_card.position.y + 82.0
		if members.is_empty():
			prim.text("当前尚无外部成员国 — 可从右侧外交拉拢高杠杆国家入会。", Vector2(fx, m_ty), 11, UITheme.MUTED)
		else:
			prim.text("成员:", Vector2(fx, m_ty), 12, UITheme.TEXT)
			fx += 40.0
			for mi in range(mini(10, members.size())):
				var mcid: String = str(members[mi])
				Flags.draw_flag(prim.host, mcid, Rect2(fx, m_ty - 14.0, 28.0, 18.0), sim.countries.get(mcid, {}))
				fx += 34.0
		var sw := (top_card.size.x - 48.0) / 5.0
		for si in range(id_keys.size()):
			var sk: String = id_keys[si]
			var snm: String = str(Data.BLOC_IDENTITIES[sk].name)
			prim.button(Rect2(top_card.position.x + 14.0 + float(si) * (sw + 5.0), top_card.end.y - 34.0, sw, 26.0), snm.left(4), ident == sk, "create_bloc", [sk], "切换集团纲领 (-25影): " + Data.BLOC_IDENTITIES[sk].desc, "", 11, "default" if ident == sk else "secondary")

	var py := TabHelpers.section_header(prim, Rect2(area.position.x, top_card.end.y + 12.0, area.size.x, area.end.y - top_card.end.y - 12.0), "集团核心信条 (最多启用 3 项，启用每项耗 15 影响力)")
	var pkeys := Data.BLOC_PRINCIPLES.keys()
	var cw := (area.size.x - 10.0) * 0.5
	var prin_h := 112.0 if not compact else 98.0
	var prin_stride := prin_h + 8.0
	var rows_prin := clampi(int((area.end.y - 32.0 - py + 8.0) / prin_stride), 1, 3)
	var prin_total_rows := maxi(1, ceili(float(pkeys.size()) / 2.0))
	var ppage := clampi(main.bloc_prin_page, 0, maxi(0, prin_total_rows - rows_prin))
	var active_prins: Array = sim.power_bloc.get("principles", [])
	for pi in range(ppage * 2, mini((ppage + rows_prin) * 2, pkeys.size())):
		var local_pi := pi - ppage * 2
		var pk: String = pkeys[pi]
		var ps: Dictionary = Data.BLOC_PRINCIPLES[pk]
		var col := local_pi % 2
		var row := int(local_pi / 2)
		var card := Rect2(area.position.x + float(col) * (cw + 10.0), py + float(row) * prin_stride, cw, prin_h)
		if card.end.y > area.end.y - 30.0:
			break
		var is_on: bool = pk in active_prins
		var p_lv: int = sim.bloc_principle_level(pk) if is_on else 1
		var tier_arr: Array = Data.BLOC_PRINCIPLE_TIERS.get(pk, [])
		var tier_spec: Dictionary = tier_arr[clampi(p_lv - 1, 0, tier_arr.size() - 1)] if not tier_arr.is_empty() else {}
		var cur_desc: String = str(tier_spec.get("desc", ps.desc)) if is_on else str(ps.desc)
		var roman_lv: String = "III级" if p_lv >= 3 else ("II级" if p_lv == 2 else "I级")
		prim.glass_card(card, (UITheme.BRASS_BRIGHT if p_lv >= 3 else UITheme.GREEN) if is_on else UITheme.LINE, true)
		var title_s: String = "%s [%s]" % [str(ps.name), roman_lv] if is_on else str(ps.name)
		prim.text(title_s, card.position + Vector2(12.0, 22.0), 14, UITheme.BRASS_BRIGHT if (is_on and p_lv >= 2) else UITheme.BRIGHT, "display", true)
		var plines := theme.wrap(cur_desc, card.size.x - 24.0, 11)
		for li in range(mini(2, plines.size())):
			prim.text(plines[li], card.position + Vector2(12.0, 42.0 + float(li) * 16.0), 11, UITheme.TEXT)
		if is_on:
			var up_w: float = maxf(96.0, card.size.x - 144.0)
			if p_lv < 3:
				var nxt_lv: int = p_lv + 1
				var nxt_rom: String = "II" if nxt_lv == 2 else "III"
				var nxt_cost: int = 20 if nxt_lv == 2 else 30
				var nxt_spec: Dictionary = tier_arr[clampi(nxt_lv - 1, 0, tier_arr.size() - 1)] if not tier_arr.is_empty() else {}
				var nxt_desc: String = str(nxt_spec.get("desc", ""))
				prim.button(Rect2(card.position.x + 12.0, card.end.y - 32.0, up_w, 25.0), "晋升 %s级 (-%d影)" % [nxt_rom, nxt_cost], false, "upgrade_bloc_principle", [pk], "晋升至 %s 级效果：%s（另需集团凝聚力≥%d，晋升消耗5点凝聚力）" % [nxt_rom, nxt_desc, 55 if nxt_lv == 2 else 70], "", 10, "primary")
			else:
				var max_b := Rect2(card.position.x + 12.0, card.end.y - 32.0, up_w, 25.0)
				prim.panel(max_b, UITheme.INSET, UITheme.BRASS)
				prim.center_text("最高 III 级 ★", max_b, 10, UITheme.BRASS_BRIGHT)
			prim.button(Rect2(card.end.x - 122.0, card.end.y - 32.0, 110.0, 25.0), "取消此信条 ✓", true, "set_bloc_principle", [pk], ps.desc, "", 10, "default")
		else:
			prim.button(Rect2(card.end.x - 122.0, card.end.y - 32.0, 110.0, 25.0), "颁布 (-15影)", false, "set_bloc_principle", [pk], ps.desc, "", 11, "primary")
	main.bloc_prin_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), ppage, rows_prin, prin_total_rows, "set_bloc_prin_page", py, pkeys.size(), 2)


static func _draw_subjects_view(main, prim: UIPrimitives, _theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	# ── Right Column: Foreign Direct Investments (FDI) ──
	var sy := TabHelpers.section_header(prim, sr, "境外直接投资 (周股息 %s)" % UITheme.money(sim.foreign_investment_income))
	var bloc_fdi: bool = "foreign_investment" in sim.power_bloc.get("principles", [])
	var targets: Array = []
	for cid in sim.countries:
		if cid == sim.player or (cid in sim.embargoes):
			continue
		if (cid in sim.investment_rights) or (cid in sim.power_bloc.get("members", [])) or (sim.suzerain_id(cid) == sim.player) or (bloc_fdi and not bool(sim.is_colonizable_owner(cid))):
			targets.append({"id": cid, "meta": sim.countries[cid], "prestige": float(sim.countries[cid].get("prestige", 0))})
	targets.sort_custom(func(a, b): return a.prestige > b.prestige)

	var fdi_card_h := 70.0
	var fdi_stride := 74.0
	var fdi_per_page := clampi(int((sr.end.y - 30.0 - sy + 4.0) / fdi_stride), 2, 4)
	var fdi_total := targets.size()
	var fpage := clampi(main.fdi_page, 0, maxi(0, fdi_total - fdi_per_page))
	if targets.is_empty():
		var e2 := Rect2(sr.position.x, sy, sr.size.x, 96.0)
		prim.panel(e2, UITheme.CARD, UITheme.LINE)
		prim.center_text("暂无获准境外建厂国\n请签『投资权』或启用集团宪章", e2, 12, UITheme.MUTED)
	else:
		for ti in range(fpage, mini(fpage + fdi_per_page, targets.size())):
			if sy + fdi_card_h > sr.end.y - 30.0:
				break
			var t: Dictionary = targets[ti]
			var tcid: String = t.id
			var card := Rect2(sr.position.x, sy, sr.size.x, fdi_card_h)
			prim.panel(card, UITheme.CARD, UITheme.LINE)
			Flags.draw_flag(prim.host, tcid, Rect2(card.position.x + 8.0, card.position.y + 8.0, 32.0, 21.0), t.meta)
			var cnt := 0
			for rid in sim.foreign_investments:
				if sim.owners.get(rid, "") == tcid:
					for bk in sim.foreign_investments[rid]:
						cnt += int(sim.foreign_investments[rid][bk])
			prim.text(_theme.ellipsis(str(t.meta.get("name", tcid)), sr.size.x - 98.0, 13, "display"), card.position + Vector2(46.0, 20.0), 13, UITheme.BRIGHT, "display", true)
			var cnt_s := "%d级" % cnt
			var cw_m := _theme.measure(cnt_s, 11, "numbers")
			prim.text(cnt_s, Vector2(card.end.x - cw_m - 8.0, card.position.y + 20.0), 11, UITheme.GREEN if cnt > 0 else UITheme.MUTED, "numbers")
			var bw := (card.size.x - 24.0) / 3.0
			var fb_y := card.end.y - 30.0
			prim.button(Rect2(card.position.x + 8.0, fb_y, bw, 24.0), "投建铁路", false, "foreign_invest_action", [tcid, "rail"], "向目标国直投铁路并回收周股息", "", 10, "secondary")
			prim.button(Rect2(card.position.x + 12.0 + bw, fb_y, bw, 24.0), "投建纺织", false, "foreign_invest_action", [tcid, "textile"], "向目标国直投纺织厂并回收周股息", "", 10, "secondary")
			prim.button(Rect2(card.position.x + 16.0 + bw * 2.0, fb_y, bw, 24.0), "投建煤矿", false, "foreign_invest_action", [tcid, "coal"], "向目标国直投煤矿并回收周股息", "", 10, "secondary")
			sy += fdi_stride
	main.fdi_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - 24.0, sr.size.x, 22.0), fpage, fdi_per_page, fdi_total, "set_fdi_page", sr.position.y + 34.0, targets.size(), 1)

	# ── Center Workspace: Direct Subjects & Autonomy Control ──
	var subs: Array[String] = sim.subject_ids()
	var ay := TabHelpers.section_header(prim, area, "直辖附庸与属国体制 (每周岁贡: %s · 共 %d 国)" % [UITheme.money(sim.subject_tribute_income), subs.size()])
	var tier_names := ["保护国 (独立涂色·轻贡)", "自治领 (随宗主·岁贡)", "殖民领 (随宗主·殖民)", "附属国 (随宗主·重贡)"]
	if subs.is_empty():
		var ebox := Rect2(area.position.x, ay, area.size.x, 88.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前无直辖附庸（如大英、东印度、大清或奥斯曼等国开局拥有附庸体系）", ebox, 12, UITheme.MUTED)
		main.sub_page = 0
		return

	var sub_card_h := 66.0
	var sub_stride := 72.0
	var sub_per_page := clampi(int((area.end.y - 34.0 - ay + 6.0) / sub_stride), 2, 4)
	var sub_total := subs.size()
	var spage := clampi(main.sub_page, 0, maxi(0, sub_total - sub_per_page))
	var sub_top_y := ay
	for si in range(spage, mini(spage + sub_per_page, subs.size())):
		if ay + sub_card_h > area.end.y - 26.0:
			break
		var scid: String = subs[si]
		var smeta: Dictionary = sim.countries.get(scid, {})
		var card := Rect2(area.position.x, ay, area.size.x, sub_card_h)
		var tier := DiplomacyEngine.subject_tier(sim, scid)
		prim.glass_card(card, UITheme.BRASS if tier >= 3 else UITheme.LINE, true)
		var ld: float = float(sim.subject_liberty_desire.get(scid, 35.0))
		var can_annex: bool = tier >= 3 and ld <= 25.0
		Flags.draw_flag(prim.host, scid, Rect2(card.position.x + 12.0, card.position.y + 17.0, 46.0, 31.0), smeta)
		prim.text(smeta.get("name", scid), card.position + Vector2(68.0, 26.0), 14, UITheme.BRIGHT, "display", true)
		var sub_txt_reserve := 368.0 if can_annex else 264.0
		prim.text(_theme.ellipsis("%s · 独立倾向 %.0f · 态度 %s" % [tier_names[tier], ld, str(sim.ai_attitude(str(scid)).get("label", "中立"))], card.size.x - sub_txt_reserve, 11, "body"), card.position + Vector2(68.0, 47.0), 11, UITheme.RED if ld > 50.0 else (UITheme.GREEN if ld <= 25.0 else UITheme.BRASS_BRIGHT))
		var b_y := card.position.y + 19.0
		if can_annex:
			prim.button(Rect2(card.end.x - 292.0, b_y, 86.0, 28.0), "- 放宽", false, "change_autonomy", [scid, -1], "放宽自治等级 (-15权威，+8关系)", "", 11, "secondary")
			prim.button(Rect2(card.end.x - 200.0, b_y, 86.0, 28.0), "+ 集权", false, "change_autonomy", [scid, 1], "加强宗主控制 (-15权威，-10关系)", "", 11, "secondary")
			prim.button(Rect2(card.end.x - 108.0, b_y, 98.0, 28.0), "和平兼并", false, "annex_subject", [scid], "附属国独立倾向<=25且关系>=40时耗40影兼并（恶名+8）", "", 11, "primary")
		else:
			prim.button(Rect2(card.end.x - 190.0, b_y, 86.0, 28.0), "- 放宽", false, "change_autonomy", [scid, -1], "放宽自治等级 (-15权威，+8关系)", "", 11, "secondary")
			prim.button(Rect2(card.end.x - 98.0, b_y, 86.0, 28.0), "+ 集权", false, "change_autonomy", [scid, 1], "加强宗主控制 (-15权威，-10关系)", "", 11, "secondary")
		ay += sub_stride
	main.sub_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), spage, sub_per_page, sub_total, "set_sub_page", sub_top_y, subs.size(), 1)


static func _draw_colonies_view(main, prim: UIPrimitives, _theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	var col_law_id: String = sim.active_colonial_law()
	var col_law_lbl: String = str(Data.LAWS.get(col_law_id, {}).get("name", "未立拓殖法案"))
	var has_col_law: bool = col_law_id != ""
	var contested_n := 0
	for crid in sim.colonies.keys():
		if not DiplomacyEngine.colonial_competitors(sim, str(crid)).is_empty():
			contested_n += 1

	# ── Right Column: Colonial Controls & Active Expeditions (max 4) ──
	var sy := TabHelpers.section_header(prim, sr, "海外殖民远征 (%d/4)" % sim.colonies.size())
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "殖民法案", col_law_lbl, UITheme.BRASS_BRIGHT if has_col_law else UITheme.AMBER)
	sy += 30.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "角逐 / 未整合", "%d 处 / %d 州" % [contested_n, sim.colonial_states.size()], UITheme.AMBER if contested_n > 0 else UITheme.TEXT)
	sy += 32.0
	if has_col_law:
		if contested_n > 0:
			var bw2 := (sr.size.x - 6.0) * 0.5
			prim.button(Rect2(sr.position.x, sy, bw2, 26.0), "地图点选目标", false, "arm_colony_target", [], "进入地图瞄准：直接点击未建制领地派遣拓殖队", "globe", 10, "primary")
			prim.button(Rect2(sr.position.x + bw2 + 6.0, sy, bw2, 26.0), "殖民会议(-35)", false, "hold_colonial_congress", [], "外交仲裁压制争端地区的列强竞争", "", 10, "secondary")
		else:
			prim.button(Rect2(sr.position.x, sy, sr.size.x, 26.0), "地图点选目标", false, "arm_colony_target", [], "进入地图瞄准：直接点击未建制领地派遣拓殖队", "globe", 10, "primary")
	else:
		prim.button(Rect2(sr.position.x, sy, sr.size.x, 26.0), "前往议会颁布殖民法案 ▸", false, "open_drawer_tab", ["politics", "laws"], "需先颁布《边疆拓殖》或《殖民移民》法案方可开展殖民远征", "", 10, "primary")
	sy += 34.0

	var active_sums: Array[Dictionary] = DiplomacyEngine.active_state_colony_summaries(sim)
	if active_sums.is_empty():
		var ebox := Rect2(sr.position.x, sy, sr.size.x, 84.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前无进行中殖民远征\n需《边疆拓殖》或《殖民移民》法案", ebox, 11, UITheme.MUTED)
	else:
		var ac_h := 72.0
		for ai in range(mini(4, active_sums.size())):
			if sy + ac_h > sr.end.y:
				break
			var sum_f: Dictionary = active_sums[ai]
			var rid: String = str(sum_f.get("primary_rid", ""))
			var pct: float = float(sum_f.get("progress", 0.0))
			var rmeta: Dictionary = sim.regions_meta.get(rid, {})
			var ten: float = float(sum_f.get("max_tension", 0.0))
			var ten_col := UITheme.RED if ten >= 70.0 else (UITheme.AMBER if ten >= 40.0 else UITheme.MUTED)
			var acard := Rect2(sr.position.x, sy, sr.size.x, ac_h)
			prim.glass_card(acard, UITheme.GREEN, true)
			var st_nm_f: String = str(sum_f.get("state_name", rmeta.get("name", rid)))
			prim.text(_theme.ellipsis("%s (%s)" % [st_nm_f, str(rmeta.get("resource", "-"))], sr.size.x - 120.0, 12, "display"), acard.position + Vector2(10.0, 19.0), 12, UITheme.BRIGHT, "display", true)
			var rivals_n: int = DiplomacyEngine.colonial_competitors(sim, rid).size()
			prim.button(Rect2(acard.end.x - 52.0, acard.position.y + 6.0, 44.0, 20.0), "放弃", false, "abandon_colony", [rid], "撤出该整州殖民定居点并归零紧张度", "", 10, "danger")
			if rivals_n > 0:
				prim.button(Rect2(acard.end.x - 116.0, acard.position.y + 6.0, 60.0, 20.0), "施压", false, "press_colonial_claim", [rid], "花费15影压制列强推进", "", 10, "secondary")
			prim.text("紧张 %d%% · 对手 %d" % [int(round(ten)), rivals_n], acard.position + Vector2(10.0, 36.0), 10, ten_col, "numbers")
			prim.progress_row(Rect2(acard.position.x + 10.0, acard.end.y - 26.0, sr.size.x - 20.0, 22.0), "并入帝国", pct / 100.0, UITheme.GREEN, "%.1f%%" % pct)
			sy += ac_h + 6.0

	# ── Center Workspace: Colonizable Frontier List ──
	var flist: Array = sim.colonizable_regions()
	var fy := TabHelpers.section_header(prim, area, "可开拓未建制边疆与部落领地 (%d 处可选)" % flist.size())
	var cols := 2 if area.size.x >= 740.0 else 1
	var cw := (area.size.x - float(cols - 1) * 10.0) / float(cols)
	var card_h := 92.0
	var stride := 98.0
	var rows_p := clampi(int((area.end.y - 34.0 - fy + 6.0) / stride), 2, 7)
	var total_rows := maxi(1, ceili(float(flist.size()) / float(cols)))
	var page := clampi(main.colony_page, 0, maxi(0, total_rows - rows_p))
	for idx in range(page * cols, mini((page + rows_p) * cols, flist.size())):
		var li := idx - page * cols
		var item: Dictionary = flist[idx]
		var card := Rect2(area.position.x + float(li % cols) * (cw + 10.0), fy + float(int(li / cols)) * stride, cw, card_h)
		if card.end.y > area.end.y - 32.0:
			break
		var m_tier: int = sim.region_malaria_tier(str(item.id))
		var m_tag := ""
		if m_tier == 1:
			m_tag = " · [已防疫✓]" if ("quinine" in sim.completed_tech or "malaria_prevention" in sim.completed_tech) else " · [疟疾-70%]"
		elif m_tier == 2:
			m_tag = " · [已防疫✓]" if ("malaria_prevention" in sim.completed_tech) else " · [恶性疟疾-88%]"
		prim.glass_card(card, UITheme.LINE, true)
		var ctitle := "[%s] %s%s" % [str(item.get("reach", "边疆")), item.name, m_tag]
		var claim_s: String = str(item.get("claim", ""))
		var csub := "部族: %s · %s · %.2fM%s" % [item.owner_name, item.resource, float(item.pop), (" · 宣称: " + claim_s) if claim_s != "" else ""]
		prim.text(_theme.ellipsis(ctitle, card.size.x - 24.0, 14, "display"), card.position + Vector2(12.0, 22.0), 14, UITheme.BRIGHT, "display", true)
		prim.text(_theme.ellipsis(csub, card.size.x - 24.0, 11, "body"), card.position + Vector2(12.0, 44.0), 11, UITheme.MUTED)
		var cb_y := card.end.y - 32.0
		if has_col_law:
			prim.button(Rect2(card.end.x - 252.0, cb_y, 84.0, 25.0), "聚焦查看", false, "focus_selected_region", [item.id], "在地图上定位该边疆地区", "", 11, "secondary")
			prim.button(Rect2(card.end.x - 162.0, cb_y, 152.0, 25.0), "建立殖民 (£12K·15影)", false, "start_colony", [item.id], "派出拓殖远征队逐步整合入版图", "globe", 10, "primary")
		else:
			prim.button(Rect2(card.end.x - 94.0, cb_y, 84.0, 25.0), "聚焦查看", false, "focus_selected_region", [item.id], "在地图上定位该边疆地区", "", 11, "secondary")

	var footer := Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0)
	main.colony_page = TabHelpers.draw_scroll_footer(prim, footer, page, rows_p, total_rows, "set_colony_page", fy, flist.size(), cols)


static func draw_military(main, prim: UIPrimitives, _theme: UITheme) -> void:
	var sim = main.sim
	var has_steam: bool = sim.completed_tech.has("steam_navy")
	var has_war: bool = not sim.conflict.state.is_empty()
	var m_views := [
		{"id": "front", "lbl": "战区前线", "action": "set_military_view", "args": ["front"], "icon": "cannon", "badge": str(maxi(sim.fronts.size(), sim.battles.size())), "tip": "检视当前战线态势、战争目标或潜在博弈列强"},
		{"id": "armies", "lbl": "陆军调遣", "action": "set_military_view", "args": ["armies"], "icon": "sword", "badge": str(sim.armies.size()), "tip": "编成、扩编及调遣各野战军团进军"},
		{"id": "fleets", "lbl": "海军舰队", "action": "set_military_view", "args": ["fleets"], "icon": "ship", "badge": str(sim.fleets.size()), "tip": "编成远洋舰队、扩建铁甲舰并指派战略海域任务"},
		{"id": "commanders", "lbl": "历史名将录", "action": "set_military_view", "args": ["commanders"], "icon": "medal", "badge": str(sim.commanders.size()), "tip": "授衔招募历史名将并指派统率编队"},
	]
	var r_acts := [
		{"lbl": "扩编陆军 +4旅", "action": "expand_army", "args": [], "icon": "military", "style": "primary", "tip": "拨款 £20K 征募4个常备旅，训练需4周", "w": 116.0},
		{"lbl": "建造舰队 +4艘", "action": "expand_navy", "args": [], "icon": "ship", "style": "primary" if has_steam else "secondary", "tip": "拨款 £30K 订造4艘主力舰（需蒸汽舰队科技）" if not has_steam else "拨款 £30K 订造4艘主力舰，交付需6周", "w": 116.0},
	]
	var kpis := [
		{"label": "常备陆军", "value": "%d 旅" % sim.army, "color": UITheme.BRASS_BRIGHT, "icon": "sword", "tip": "全国各州兵营维持的常备陆军旅规模"},
		{"label": "远洋海军", "value": "%d 舰" % sim.navy, "color": UITheme.BLUE, "icon": "ship", "tip": "全国海军基地维持的现役主力舰队规模"},
		{"label": "战备态势", "value": "全面战事" if has_war else "和平战备", "color": UITheme.RED if has_war else UITheme.GREEN, "icon": "shield", "tip": "当前外交博弈与战区激活状态"},
		{"label": "将领与编队", "value": "%d军 · %d舰 · %d将" % [sim.armies.size(), sim.fleets.size(), sim.commanders.size()], "color": UITheme.BRIGHT, "icon": "medal", "tip": "现役陆军军团、海军舰队与授衔名将数"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "总参谋部、海陆编成与前线战区", "military", m_views, main.military_view, kpis, r_acts, true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	if main.military_view == "armies":
		_draw_armies_sidebar(prim, _theme, sim, sr)
		_draw_armies_view(main, prim, _theme, sim, body)
		return
	if main.military_view == "fleets":
		_draw_fleets_sidebar(prim, _theme, sim, sr)
		_draw_fleets_view(main, prim, _theme, sim, body)
		return
	if main.military_view == "commanders":
		_draw_commanders_sidebar(main, prim, _theme, sim, sr)
		_draw_commanders_view(main, prim, _theme, sim, body)
		return

	var compact := body.size.y < 520.0

	if not has_war:
		# ── Right Column (Peace): Staff Readiness, Munitions & Defense Doctrine ──
		var sy := TabHelpers.section_header(prim, sr, "参谋部军工后勤与国防")
		var barracks_lvl := 0
		var naval_base_lvl := 0
		var arms_fac_lvl := 0
		var shipyard_lvl := 0
		for rid in sim.buildings:
			if sim.owners.get(rid, "") != sim.player:
				continue
			var bmap: Dictionary = sim.buildings[rid]
			barracks_lvl += int(bmap.get("barracks", 0))
			naval_base_lvl += int(bmap.get("naval_base", 0))
			arms_fac_lvl += int(bmap.get("arms", 0)) + int(bmap.get("ammunition_factory", 0)) + int(bmap.get("artillery_factory", 0))
			shipyard_lvl += int(bmap.get("shipyard", 0)) + int(bmap.get("steamer_shipyard", 0))
		var mil_tech_total := 0
		var mil_tech_done := 0
		var active_doctrines: Array[String] = []
		for tid in Data.TECHS:
			var tspec: Dictionary = Data.TECHS[tid]
			if str(tspec.get("field", "")) == "军事":
				mil_tech_total += 1
				if tid in sim.completed_tech:
					mil_tech_done += 1
					active_doctrines.append(str(tspec.get("name", tid)))
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "兵营 / 军工厂", "%d 营 / %d 厂" % [barracks_lvl, arms_fac_lvl], UITheme.BRIGHT)
		sy += 30.0
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "海港 / 船坞", "%d 港 / %d 坞" % [naval_base_lvl, shipyard_lvl], UITheme.BLUE)
		sy += 30.0
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "军事科技掌握", "%d / %d 项" % [mil_tech_done, mil_tech_total], UITheme.BRASS_BRIGHT)
		sy += 34.0

		var arms_m: Dictionary = sim.goods.get("arms", {})
		var ammo_m: Dictionary = sim.goods.get("ammunition", {})
		var art_m: Dictionary = sim.goods.get("artillery", {})
		var ship_m: Dictionary = sim.goods.get("ships", {})
		var inf_ratio := clampf((float(arms_m.get("supply", 10.0)) + float(ammo_m.get("supply", 6.0))) / (maxf(1.0, float(arms_m.get("demand", 8.0)) + float(ammo_m.get("demand", 5.0))) * 1.35), 0.12, 1.0)
		var hvy_ratio := clampf((float(art_m.get("supply", 4.0)) + float(ship_m.get("supply", 8.0))) / (maxf(1.0, float(art_m.get("demand", 4.0)) + float(ship_m.get("demand", 6.0))) * 1.35), 0.12, 1.0)
		prim.progress_row(Rect2(sr.position.x, sy, sr.size.x, 26.0), "轻武器弹药保障", inf_ratio, UITheme.GREEN if inf_ratio >= 0.65 else UITheme.AMBER, "%d%%" % int(round(inf_ratio * 100.0)))
		sy += 32.0
		prim.progress_row(Rect2(sr.position.x, sy, sr.size.x, 26.0), "重炮与舰船保障", hvy_ratio, UITheme.BLUE if hvy_ratio >= 0.60 else UITheme.AMBER, "%d%%" % int(round(hvy_ratio * 100.0)))
		sy += 36.0

		if sy + 88.0 <= sr.end.y:
			var dbox := Rect2(sr.position.x, sy, sr.size.x, 76.0)
			prim.panel(dbox, UITheme.INSET, UITheme.LINE)
			prim.text("现役军事学说", dbox.position + Vector2(10.0, 18.0), 12, UITheme.BRASS_BRIGHT, "display")
			var doc_str := "、".join(active_doctrines.slice(0, 4)) if not active_doctrines.is_empty() else "传统线列步兵与风帆战列舰编制"
			var dlines := _theme.wrap(doc_str, dbox.size.x - 20.0, 11)
			for dli in range(mini(2, dlines.size())):
				prim.text(dlines[dli], dbox.position + Vector2(10.0, 38.0 + float(dli) * 16.0), 11, UITheme.TEXT)
			sy = dbox.end.y + 10.0

		if sy + 96.0 <= sr.end.y:
			prim.button(Rect2(sr.position.x, sy, sr.size.x, 26.0), "扩建军工与兵营 ▸", false, "switch_tab", ["construction"], "前往建造面板规划兵营与军工厂", "factory", 11, "secondary")
			prim.button(Rect2(sr.position.x, sy + 32.0, sr.size.x, 26.0), "检视军火市场 ▸", false, "switch_tab", ["market"], "查看轻武器、弹药、火炮与蒸汽船供需价格", "market", 11, "secondary")
			prim.button(Rect2(sr.position.x, sy + 64.0, sr.size.x, 26.0), "研发军事科技 ▸", false, "switch_tab", ["technology"], "打开科技树研发线膛枪与铁甲舰", "book", 11, "secondary")

		# ── Center Workspace (Peace): Wargoals + Flashpoints ──
		var war_card := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.panel(war_card, UITheme.INSET, UITheme.LINE)
		prim.text("国际局势和平 — 当前无激活的外交博弈或战事", war_card.position + Vector2(16.0, 26.0), 16, UITheme.BRIGHT, "display")
		prim.text("预设首要战争目标（发起博弈后可在谈判期或战争期间追加其它目标）：", war_card.position + Vector2(16.0, 48.0), 12, UITheme.MUTED)
		var wg_keys := ["conquer", "recognize", "subjugate", "open_market", "reparations"]
		var wgw := (war_card.size.x - 32.0 - 24.0) / float(wg_keys.size())
		for wi in range(wg_keys.size()):
			var wid: String = wg_keys[wi]
			var wg: Dictionary = Data.WARGOALS.get(wid, {})
			prim.button(Rect2(war_card.position.x + 16.0 + float(wi) * (wgw + 6.0), war_card.position.y + 58.0, wgw, 28.0), str(wg.get("name", wid)), sim.play_wargoal == wid, "set_play_wargoal", [wid], "%s（基础恶名 %.0f · 消耗 %.0f 博弈点）" % [str(wg.get("desc", "")), float(wg.get("infamy", 10.0)), float(wg.get("maneuvers", 15))], "", 11, "default" if sim.play_wargoal == wid else "secondary")
		var cur_wg: Dictionary = Data.WARGOALS.get(sim.play_wargoal, {})
		prim.text("当前诉求: %s（基础恶名 %.0f）— %s" % [str(cur_wg.get("name", "")), float(cur_wg.get("infamy", 10.0)), str(cur_wg.get("desc", ""))], war_card.position + Vector2(16.0, 106.0), 12, UITheme.BRASS_BRIGHT, "ui", true)
		var ry := war_card.position.y + 122.0
		var spots_all := ["MEX", "GBR", "CHI", "PRU", "SPA", "RUS"]
		var spots: Array[String] = []
		for cid in spots_all:
			if cid != sim.player and sim.countries.has(cid):
				spots.append(cid)
		var spot_row_h := 48.0 if not compact else 42.0
		var spot_stride := spot_row_h + 6.0
		var spots_top_y := ry
		var spots_per := clampi(int((war_card.end.y - 34.0 - ry + 6.0) / spot_stride), 2, 6)
		var sp_total := spots.size()
		var sp_page := clampi(main.hotspot_page, 0, maxi(0, sp_total - spots_per))
		for si in range(sp_page, mini(sp_page + spots_per, spots.size())):
			if ry + spot_row_h > war_card.end.y - 32.0:
				break
			var cid: String = spots[si]
			var meta: Dictionary = sim.countries[cid]
			var row := Rect2(war_card.position.x + 14.0, ry, war_card.size.x - 28.0, spot_row_h)
			prim.panel(row, UITheme.CARD, UITheme.LINE)
			Flags.draw_flag(prim.host, cid, Rect2(row.position.x + 10.0, row.position.y + (spot_row_h - 24.0) * 0.5, 36.0, 24.0), meta)
			prim.text("%s · 态度 %s · 陆军 %d" % [meta.name, str(sim.ai_attitude(cid).get("label", "中立")), int(meta.army)], row.position + Vector2(56.0, spot_row_h * 0.5 + 5.0), 13, UITheme.TEXT)
			var target_reg_name: String = str(sim.regions_meta.get(meta.default_region, {}).get("name", meta.default_region))
			prim.button(Rect2(row.end.x - 146.0, row.position.y + (spot_row_h - 28.0) * 0.5, 136.0, 28.0), "发起边界博弈 (-30)", false, "begin_play", [cid, meta.default_region], "索取目标关键州: " + target_reg_name, "military", 11, "primary")
			ry += spot_stride
		main.hotspot_page = TabHelpers.draw_scroll_footer(prim, Rect2(war_card.position.x + 14.0, war_card.end.y - 32.0, war_card.size.x - 28.0, 30.0), sp_page, spots_per, sp_total, "set_hotspot_page", spots_top_y, spots.size(), 1)
	else:
		var st: Dictionary = sim.conflict.state
		var tmeta: Dictionary = sim.countries.get(st.target, {})
		# ── Right Column (War): Diplomatic Coalition & Sway Allies ──
		var sy := TabHelpers.section_header(prim, sr, "博弈联军与外交支持 (%d/2)" % sim.play_allies.size())
		var acands: Array = []
		var bloc_m: Array = sim.power_bloc.get("members", [])
		for cid in sim.countries:
			if cid == sim.player or cid == st.target or sim.is_decentralized(cid) or sim.is_country_extinct(cid):
				continue
			var meta: Dictionary = sim.countries[cid]
			var rel: int = int(sim.relations.get(cid, 0))
			var in_b: bool = cid in bloc_m
			var is_sub: bool = str(meta.get("subject_of", "")) == sim.player
			var joined: bool = cid in sim.play_allies
			if not joined and not in_b and not is_sub and rel < 25:
				continue
			var score: float = (1000.0 if joined else 0.0) + float(meta.get("army", 0) + meta.get("navy", 0)) * 2.0 + float(rel)
			acands.append({"cid": cid, "meta": meta, "rel": rel, "joined": joined, "score": score})
		acands.sort_custom(func(a, b): return a.score > b.score)
		if acands.is_empty():
			var ebox := Rect2(sr.position.x, sy, sr.size.x, 82.0)
			prim.panel(ebox, UITheme.INSET, UITheme.LINE)
			prim.center_text("暂无满足条件的可游说外援\n（需关系≥25、属国或集团成员）", ebox, 11, UITheme.MUTED)
		else:
			var arow_h := 54.0
			var ally_top_y := sy
			var ap_per := clampi(int((sr.end.y - 30.0 - sy + 4.0) / (arow_h + 4.0)), 2, 8)
			var ap_total := acands.size()
			var ap_page := clampi(main.ally_page, 0, maxi(0, ap_total - ap_per))
			for ai in range(ap_page, mini(ap_page + ap_per, acands.size())):
				if sy + arow_h > sr.end.y - 30.0:
					break
				var ac: Dictionary = acands[ai]
				var arow := Rect2(sr.position.x, sy, sr.size.x, arow_h)
				prim.panel(arow, UITheme.CARD, UITheme.GREEN if ac.joined else UITheme.LINE)
				Flags.draw_flag(prim.host, ac.cid, Rect2(arow.position.x + 8.0, arow.position.y + 8.0, 30.0, 20.0), ac.meta)
				prim.text(_theme.ellipsis(str(ac.meta.get("name", ac.cid)), sr.size.x - 50.0, 12, "display"), arow.position + Vector2(44.0, 21.0), 12, UITheme.BRIGHT)
				prim.text("陆%d/海%d · %s" % [int(ac.meta.get("army", 0)), int(ac.meta.get("navy", 0)), str(sim.ai_attitude(str(ac.cid)).get("label", "中立"))], arow.position + Vector2(8.0, 44.0), 10, UITheme.MUTED)
				var sway_ok: bool = str(st.get("phase", "")) == "negotiation" and str(st.get("escalation_phase", "")) != "countdown"
				prim.button(Rect2(arow.end.x - 104.0, arow.end.y - 26.0, 96.0, 22.0), "已参战 ✓" if ac.joined else "拉拢盟友", ac.joined or not sway_ok, "sway_ally", [ac.cid], "拉拢该国加入我方博弈联军（耗20博弈点；无盟约/义务时另耗15影）" if sway_ok else "仅在谈判期（倒计时前）可拉拢盟友", "", 10, "default" if ac.joined else ("primary" if sway_ok else "disabled"))
				sy += arow_h + 4.0
			main.ally_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - 28.0, sr.size.x, 26.0), ap_page, ap_per, ap_total, "set_ally_page", ally_top_y, acands.size(), 1)

		# ── Center Workspace (War): Conflict Theatre Command ──
		var war_card := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(war_card, UITheme.RED, true)
		Flags.draw_flag(prim.host, sim.player, Rect2(war_card.position.x + 16.0, war_card.position.y + 14.0, 48.0, 32.0), sim.countries.get(sim.player, {}))
		Flags.draw_flag(prim.host, st.target, Rect2(war_card.end.x - 64.0, war_card.position.y + 14.0, 48.0, 32.0), tmeta)
		prim.center_text("%s  VS  %s" % [sim.country_name(), tmeta.get("name", st.target)], Rect2(war_card.position.x + 70.0, war_card.position.y + 10.0, war_card.size.x - 140.0, 26.0), 17, UITheme.BRIGHT, "display")
		var goal_name: String = sim.regions_meta.get(st.goal_region, {}).get("name", st.goal_region)
		var wg_name: String = str(Data.WARGOALS.get(sim.play_wargoal, {}).get("name", "吞并目标州"))
		var esc_phase: String = str(st.get("escalation_phase", "opening"))
		var esc_labels := {
			"opening": "博弈初期",
			"maneuvering": "穿梭博弈",
			"countdown": "终局倒计时",
			"war": "全面交战",
			"settlement": "停战和谈"
		}
		var phase_lbl: String = str(esc_labels.get(esc_phase, "全面交战" if str(st.get("phase", "")) == "war" else "谈判期"))
		var maneuvers_left: float = float(st.get("maneuvers", 100.0))
		var wpills := [
			["%s · 第%d周" % [phase_lbl, int(st.get("week", 0))], UITheme.RED if st.phase != "negotiation" else UITheme.AMBER, true],
			["博弈点 %.0f" % maneuvers_left, UITheme.BLUE, false],
			["%s · %s" % [wg_name, goal_name], UITheme.BRASS_BRIGHT, false],
			["目标 %d 项" % sim.play_wargoals.size(), UITheme.MUTED, false],
		]
		var total_pw := 0.0
		for wp in wpills:
			total_pw += prim.theme.measure(str(wp[0]), 10, "body") + 16.0
		var wx := war_card.position.x + maxf(70.0, (war_card.size.x - total_pw) * 0.5)
		for wp in wpills:
			if wx + 40.0 > war_card.end.x - 68.0:
				break
			wx += TabHelpers.draw_badge(prim, Vector2(wx, war_card.position.y + 40.0), str(wp[0]), wp[1], bool(wp[2]), 10)

		var own_sup := float(st.get("own_support", 100.0))
		var enemy_sup := float(st.get("enemy_support", 100.0))
		var occ_y := war_card.position.y + 72.0
		var sup_y := war_card.position.y + 110.0
		prim.progress_row(Rect2(war_card.position.x + 16.0, occ_y, war_card.size.x - 32.0, 30.0), "战线占领与目标控制 (已占 %d 周)" % int(st.get("held_weeks", 0)), float(st.occupation) / 100.0, UITheme.GREEN, "%d%%" % int(round(st.occupation)))
		prim.progress_row(Rect2(war_card.position.x + 16.0, sup_y, (war_card.size.x - 44.0) * 0.5, 30.0), "我方意志 · 伤 %.1f千" % (float(st.get("casualties", 0.0)) / 1000.0), own_sup / 100.0, UITheme.BLUE, "%d%%" % int(round(own_sup)))
		prim.progress_row(Rect2(war_card.position.x + 28.0 + (war_card.size.x - 44.0) * 0.5, sup_y, (war_card.size.x - 44.0) * 0.5, 30.0), "敌方意志 · 伤 %.1f千" % (float(st.get("enemy_casualties", 0.0)) / 1000.0), enemy_sup / 100.0, UITheme.RED, "%d%%" % int(round(enemy_sup)))

		var mc_y := war_card.position.y + 158.0
		var mcw := (war_card.size.x - 48.0) / 3.0
		var ops_ok: bool = str(st.get("phase", "")) in ["negotiation", "war"]
		prim.button(Rect2(war_card.position.x + 16.0, mc_y, mcw, 32.0), "部队已动员 ✓" if st.mobilized else "立即总动员", st.mobilized or not ops_ok, "mobilize", [], "提升战线兵力并强化威胁度" if ops_ok else "停战和谈阶段无法部署", "military", 12, "default" if st.mobilized else ("primary" if ops_ok else "disabled"))
		prim.button(Rect2(war_card.position.x + 24.0 + mcw, mc_y, mcw, 32.0), "海上封锁 ✓" if st.blockade else "实施海军封锁", st.blockade or not ops_ok, "set_blockade", [not st.blockade], "以舰队窒息敌方海外贸易" if ops_ok else "停战和谈阶段无法部署", "ship", 12, "default" if st.blockade else ("secondary" if ops_ok else "disabled"))
		prim.button(Rect2(war_card.position.x + 32.0 + mcw * 2.0, mc_y, mcw, 32.0), "聚焦战区", false, "focus_selected_region", [st.goal_region], "在地图上聚焦争端州域", "map", 12, "secondary")

		var stances := [{"id": "offensive", "lbl": "全力进攻"}, {"id": "balanced", "lbl": "稳健推进"}, {"id": "defensive", "lbl": "固守消耗"}]
		var st_y := war_card.position.y + 202.0
		for si in range(stances.size()):
			var sb: Dictionary = stances[si]
			prim.button(Rect2(war_card.position.x + 16.0 + float(si) * (mcw + 8.0), st_y, mcw, 30.0), sb.lbl, st.stance == sb.id, "set_stance", [sb.id], "调整前线作战姿态：" + sb.lbl, "", 11, "default" if st.stance == sb.id else "secondary")

		var bat_txt: String = str(st.get("last_message", ""))
		if not sim.battles.is_empty():
			var bt: Dictionary = sim.battles[0]
			bat_txt = "激战 %s(%s·宽%d): 攻%.0f vs 守%.0f · 伤亡 %d/%d · %s" % [str(bt.get("region_name", "")), str(bt.get("terrain", "平原")), int(bt.get("width", 24)), float(bt.get("att_power", 0.0)), float(bt.get("def_power", 0.0)), int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0)), bat_txt]
		var bat_box := Rect2(war_card.position.x + 16.0, war_card.position.y + 242.0, war_card.size.x - 32.0, 48.0)
		prim.panel(bat_box, UITheme.INSET, UITheme.LINE)
		TabHelpers.draw_badge(prim, Vector2(bat_box.position.x + 10.0, bat_box.position.y + 15.0), "战况简报", UITheme.AMBER if sim.battles.is_empty() else UITheme.RED)
		prim.text(prim.theme.ellipsis(bat_txt, bat_box.size.x - 210.0, 12, "body"), bat_box.position + Vector2(82.0, 29.0), 12, UITheme.TEXT)
		if not sim.battles.is_empty():
			prim.button(Rect2(bat_box.end.x - 118.0, bat_box.position.y + 11.0, 108.0, 26.0), "战况详情 ▸", false, "open_battle_details", [0], "查看该战线的详细战况", "", 11, "secondary")

		# Victoria 3 Theatre Force Balance & Active War Goals Dossier
		var pb_y := war_card.end.y - 46.0
		var dossier_y := bat_box.end.y + 10.0
		var dossier_h := pb_y - 10.0 - dossier_y
		if dossier_h >= 90.0:
			var half_w := (war_card.size.x - 42.0) * 0.5
			# Left half: Force Balance Comparison
			var fbox := Rect2(war_card.position.x + 16.0, dossier_y, half_w, dossier_h)
			prim.panel(fbox, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.38))
			var fy := TabHelpers.section_header(prim, Rect2(fbox.position.x + 10.0, fbox.position.y + 6.0, fbox.size.x - 20.0, fbox.size.y - 12.0), "战区兵力对比")
			var my_army := int(sim.army)
			var my_navy := int(sim.navy)
			var en_army := int(tmeta.get("army", 8))
			var en_navy := int(tmeta.get("navy", 4))
			var my_pow := float(my_army * 2 + my_navy) * (1.25 if bool(st.get("mobilized", false)) else 1.0)
			var en_pow := maxf(1.0, float(en_army * 2 + en_navy))
			var bal_norm := clampf((my_pow - en_pow) / (my_pow + en_pow), -1.0, 1.0)
			var fx_s := fbox.position.x + 12.0
			fx_s += TabHelpers.draw_icon_stat(prim, Vector2(fx_s, fy), "sword", "%d vs %d" % [my_army, en_army], UITheme.BRIGHT, "陆军旅数对比")
			fx_s += TabHelpers.draw_icon_stat(prim, Vector2(fx_s, fy), "ship", "%d vs %d" % [my_navy, en_navy], UITheme.BLUE, "海军舰只对比")
			var adv_lbl := "我优 %.2f×" % (my_pow / en_pow) if my_pow >= en_pow else "敌优 %.2f×" % (en_pow / maxf(1.0, my_pow))
			TabHelpers.draw_badge(prim, Vector2(fbox.end.x - prim.theme.measure(adv_lbl, 10, "body") - 24.0, fy), adv_lbl, UITheme.GREEN if my_pow >= en_pow else UITheme.RED, true)
			TabHelpers.draw_diverging_bar(prim, Rect2(fbox.position.x + 12.0, fy + 24.0, fbox.size.x - 24.0, 10.0), bal_norm, UITheme.RED, UITheme.BLUE)
			if fy + 64.0 <= fbox.end.y:
				var st_zh := {"offensive": "全力进攻", "balanced": "稳健推进", "defensive": "固守消耗"}
				var cx_f := fbox.position.x + 12.0
				cx_f += TabHelpers.draw_badge(prim, Vector2(cx_f, fy + 44.0), "联军 %d vs %d" % [sim.play_allies.size(), sim.play_def_allies.size()], UITheme.BLUE)
				cx_f += TabHelpers.draw_badge(prim, Vector2(cx_f, fy + 44.0), str(st_zh.get(str(st.stance), str(st.stance))), UITheme.BRASS_BRIGHT)
				if st.blockade:
					TabHelpers.draw_badge(prim, Vector2(cx_f, fy + 44.0), "封锁生效", UITheme.AMBER)

			# Right half: Active War Goals Dossier
			var gbox := Rect2(fbox.end.x + 10.0, dossier_y, half_w, dossier_h)
			prim.panel(gbox, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.38))
			var gy := TabHelpers.section_header(prim, Rect2(gbox.position.x + 10.0, gbox.position.y + 6.0, gbox.size.x - 20.0, gbox.size.y - 12.0), "已立战争目标 (%d)" % sim.play_wargoals.size())
			for wgi in range(mini(4, sim.play_wargoals.size())):
				if gy + 24.0 > gbox.end.y - 4.0:
					break
				var wgd = sim.play_wargoals[wgi]
				var wgid: String = str(wgd.get("type", wgd.get("id", "")) if wgd is Dictionary else wgd)
				var wg_nm: String = str(Data.WARGOALS.get(wgid, {}).get("name", wgid))
				var wg_reg: String = str(wgd.get("region", st.goal_region) if wgd is Dictionary else st.goal_region)
				var wg_rnm: String = str(sim.regions_meta.get(wg_reg, {}).get("name", wg_reg))
				var is_prim: bool = (wgd is Dictionary and bool(wgd.get("primary", false)))
				var row_r := Rect2(gbox.position.x + 10.0, gy, gbox.size.x - 20.0, 22.0)
				prim.panel(row_r, Color(0.11, 0.135, 0.14, 0.85), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55))
				var gx := row_r.position.x + 6.0
				gx += TabHelpers.draw_badge(prim, Vector2(gx, row_r.position.y + 2.0), "首要" if is_prim else "追加", UITheme.BRASS_BRIGHT if is_prim else UITheme.BLUE, is_prim)
				var rw_g := prim.theme.measure(wg_rnm, 11, "body")
				prim.text(prim.theme.ellipsis(wg_nm, maxf(40.0, row_r.end.x - gx - rw_g - 14.0), 12, "body"), Vector2(gx + 2.0, row_r.get_center().y + 4.0), 12, UITheme.BRIGHT)
				prim.text(wg_rnm, Vector2(row_r.end.x - rw_g - 8.0, row_r.get_center().y + 4.0), 11, UITheme.BRASS_BRIGHT)
				gy += 26.0

		var pbw := (war_card.size.x - 56.0) / 4.0
		prim.button(Rect2(war_card.position.x + 16.0, pb_y, pbw, 34.0), "强制执行 ✓", false, "enforce_goal", [], "当敌疲惫或占领足够时迫敌割让目标；另需战争分数≥55（占领×0.7+支持差×0.3）", "", 11, "primary")
		var peace_ok: bool = bool(st.get("goal_enforced", false)) or (str(st.get("phase", "")) == "war" and int(st.get("week", 0)) >= 12)
		var peace_tip: String = "按战场态势拟定条款，签订和约结束战争" if peace_ok else ("需执行领土要求，或战争满12周后方可议和（剩 %d 周）" % maxi(0, 12 - int(st.get("week", 0))))
		prim.button(Rect2(war_card.position.x + 24.0 + pbw, pb_y, pbw, 34.0), "签订和约", false, "make_peace", [], peace_tip, "quill", 11, "secondary" if peace_ok else "disabled")
		prim.button(Rect2(war_card.position.x + 32.0 + pbw * 2.0, pb_y, pbw, 34.0), "撤回诉求" if st.phase == "negotiation" else "白和撤诉", false, "back_down" if st.phase == "negotiation" else "concede", [], "谈判期主动撤回我方要求避免战争；开战后白和撤诉", "", 11, "danger")
		prim.button(Rect2(war_card.position.x + 40.0 + pbw * 3.0, pb_y, pbw, 34.0), "增减目标 (%d)" % sim.play_wargoals.size(), false, "open_play_goals", [], "追加或撤销战争目标", "military", 11, "primary")


static func _draw_armies_sidebar(prim: UIPrimitives, _theme: UITheme, sim, sr: Rect2) -> void:
	var sy := TabHelpers.section_header(prim, sr, "现役战线详报 (%d)" % maxi(sim.fronts.size(), sim.battles.size()))
	var front_list: Array = sim.fronts if not sim.fronts.is_empty() else sim.battles
	if front_list.is_empty():
		var ebox := Rect2(sr.position.x, sy, sr.size.x, 62.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前无交战战线", ebox, 12, UITheme.MUTED)
		sy = ebox.end.y + 10.0
	else:
		for fi in range(mini(3, front_list.size())):
			if sy + 64.0 > sr.end.y - 120.0:
				break
			var bt: Dictionary = front_list[fi]
			var br := Rect2(sr.position.x, sy, sr.size.x, 58.0)
			prim.panel(br, UITheme.INSET, UITheme.RED)
			prim.progress_row(Rect2(br.position.x + 8.0, br.position.y + 4.0, br.size.x - 16.0, 22.0), "战线%d · %s" % [fi + 1, str(bt.get("region_name", ""))], float(bt.get("att_prog", 50.0)) / 100.0, UITheme.RED, "攻%.0f/守%.0f" % [float(bt.get("att_power", 0.0)), float(bt.get("def_power", 0.0))])
			prim.text("主将 %s · 伤 %d/%d" % [str(bt.get("commander", "未指派")), int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0))], br.position + Vector2(8.0, 48.0), 10, UITheme.TEXT)
			prim.register_button(br, "open_battle_details", [fi], "展开该战线的详细战况")
			sy += 64.0

	if not sim.armies.is_empty() and sy + 88.0 <= sr.end.y:
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "跨海补给与破交态势")
		var a0: Dictionary = sim.armies[0]
		var sbd: Dictionary = sim.army_supply_breakdown(a0)
		var is_ov: bool = bool(sbd.get("is_overseas", false))
		var live_s: float = float(sbd.get("live_supply", 1.0))
		var s_col := UITheme.RED if live_s < 0.60 else (UITheme.AMBER if live_s < 0.85 else UITheme.GREEN)
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "主力补给状态", str(sbd.get("status_label", "陆路补给 100%")), s_col)
		sy += 26.0
		if sy + 24.0 <= sr.end.y:
			var conv_s := "需 %.0f 船 · 覆盖 %.0f%%" % [float(sbd.get("convoy_need", 0.0)), float(sbd.get("convoy_ratio", 1.0)) * 100.0] if is_ov else "本土陆路直通 (免海运)"
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "跨洋海运补给线", conv_s, UITheme.BLUE if not is_ov else (UITheme.GREEN if float(sbd.get("convoy_ratio", 1.0)) >= 0.85 else UITheme.AMBER))
			sy += 26.0
		if sy + 24.0 <= sr.end.y:
			var raid_v: float = float(sbd.get("raid_loss", 0.0))
			var pen_v: int = int(sbd.get("penalty_pct", 0))
			var raid_s := "敌舰破交 -%.0f%% · 战力 -%d%%" % [raid_v * 100.0, pen_v] if (raid_v > 0.01 or pen_v > 0) else "航线畅通 · 战力无折损"
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "破交与断补惩罚", raid_s, UITheme.RED if pen_v >= 10 else UITheme.GREEN)


static func _draw_fleets_sidebar(prim: UIPrimitives, _theme: UITheme, sim, sr: Rect2) -> void:
	var sy := TabHelpers.section_header(prim, sr, "制海权与运河通航")
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "商船运力", "%d / %d" % [int(round(sim.convoys_used)), int(round(sim.convoys))], UITheme.BLUE)
	sy += 30.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "苏伊士运河", "已通航 ✓" if "build_suez" in sim.completed_decisions else "未通航", UITheme.GREEN if "build_suez" in sim.completed_decisions else UITheme.MUTED)
	sy += 30.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "巴拿马运河", "已通航 ✓" if "build_panama" in sim.completed_decisions else "未通航", UITheme.GREEN if "build_panama" in sim.completed_decisions else UITheme.MUTED)
	sy += 36.0
	if not sim.naval_battles.is_empty():
		var nb: Dictionary = sim.naval_battles[0]
		var nr := Rect2(sr.position.x, sy, sr.size.x, 62.0)
		prim.panel(nr, UITheme.INSET, UITheme.BLUE)
		prim.text("两栖登陆进行中", nr.position + Vector2(10.0, 18.0), 12, UITheme.BLUE, "display")
		prim.progress_row(Rect2(nr.position.x + 10.0, nr.position.y + 26.0, nr.size.x - 20.0, 26.0), str(sim.regions_meta.get(str(nb.get("target_region", "")), {}).get("name", "")), float(nb.get("progress", 0.3)), UITheme.BLUE, "攻%.0f/守%.0f" % [float(nb.get("attacker_power", 0.0)), float(nb.get("defender_power", 0.0))])


static func _draw_commanders_sidebar(main, prim: UIPrimitives, _theme: UITheme, sim, sr: Rect2) -> void:
	var sy := TabHelpers.section_header(prim, sr, "待命指派编队")
	if not sim.armies.is_empty():
		var aidx := clampi(int(main.selected_army_idx), 0, sim.armies.size() - 1)
		var army: Dictionary = sim.armies[aidx]
		var st: Dictionary = MilitaryEngine.army_combat_stats(sim, army)
		var card := Rect2(sr.position.x, sy, sr.size.x, 70.0)
		prim.panel(card, UITheme.INSET, UITheme.BRASS)
		prim.text(str(army.name), card.position + Vector2(10.0, 21.0), 13, UITheme.BRIGHT, "display")
		TabHelpers.draw_badge(prim, Vector2(card.end.x - 54.0, card.position.y + 8.0), "%d 旅" % int(st.battalions), UITheme.BRASS_BRIGHT)
		var sx := card.position.x + 10.0
		sx += TabHelpers.draw_icon_stat(prim, Vector2(sx, card.position.y + 38.0), "sword", "攻%.0f" % float(st.offense), UITheme.RED)
		TabHelpers.draw_icon_stat(prim, Vector2(sx, card.position.y + 38.0), "shield", "防%.0f" % float(st.defense), UITheme.BLUE)
		sy += 78.0
	if not sim.fleets.is_empty() and sy + 72.0 <= sr.end.y:
		var fidx := clampi(int(main.selected_fleet_idx), 0, sim.fleets.size() - 1)
		var fleet: Dictionary = sim.fleets[fidx]
		var fst: Dictionary = MilitaryEngine.fleet_combat_stats(sim, fleet)
		var card2 := Rect2(sr.position.x, sy, sr.size.x, 70.0)
		prim.panel(card2, UITheme.INSET, UITheme.BLUE)
		prim.text(str(fleet.name), card2.position + Vector2(10.0, 21.0), 13, UITheme.BRIGHT, "display")
		TabHelpers.draw_badge(prim, Vector2(card2.end.x - 54.0, card2.position.y + 8.0), "%d 舰" % int(fst.ships), UITheme.BLUE)
		var sx2 := card2.position.x + 10.0
		sx2 += TabHelpers.draw_icon_stat(prim, Vector2(sx2, card2.position.y + 38.0), "cannon", "攻%.0f" % float(fst.offense), UITheme.BLUE)
		TabHelpers.draw_icon_stat(prim, Vector2(sx2, card2.position.y + 38.0), "sail_ship", "破交%.1f" % float(fst.raid), UITheme.BRASS_BRIGHT)


static func draw_journal(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var done_m := 0
	for m in Data.ERA_MILESTONES:
		if bool(sim.milestone_status(m.id).get("done", false)):
			done_m += 1
	var elig_je_total := 0
	for je_cnt_i in Data.JOURNAL_ENTRIES:
		if ("ALL" in je_cnt_i.countries) or (sim.player in je_cnt_i.countries) or (je_cnt_i.id in sim.completed_journals):
			elig_je_total += 1
	var j_views := [
		{"id": "chronicle", "lbl": "里程碑与编年史", "action": "set_journal_view", "args": ["chronicle"], "icon": "quill", "tip": "查看四大时代里程碑、紧急事件及国家日志记录"},
		{"id": "chronicle_je", "lbl": "历史纪略日志", "action": "set_journal_view", "args": ["chronicle_je"], "icon": "scroll", "badge": "%d/%d" % [sim.completed_journals.size(), maxi(1, elig_je_total)], "tip": "查看本国专属及全球重大历史日志追踪进度"},
	]
	var kpis := [
		{"label": "时代宿命里程碑", "value": "%d / %d" % [done_m, Data.ERA_MILESTONES.size()], "color": UITheme.BRASS_BRIGHT, "icon": "trophy", "bar": float(done_m) / float(maxi(1, Data.ERA_MILESTONES.size())), "tip": "维多利亚时代四大国家转型里程碑完成度"},
		{"label": "历史纪略完成", "value": "%d / %d" % [sim.completed_journals.size(), maxi(1, elig_je_total)], "color": UITheme.GREEN, "icon": "scroll", "bar": float(sim.completed_journals.size()) / float(maxi(1, elig_je_total)), "tip": "已达成的本国与全球历史纪略条目"},
		{"label": "当前待决政务", "value": "1 项紧急事件" if not sim.active_event.is_empty() else "暂无待决事件", "color": UITheme.AMBER if not sim.active_event.is_empty() else UITheme.MUTED, "icon": "wax_seal", "tip": "需要内阁裁断的突发历史事件"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "帝国日志、时代宿命与事件", "journal", j_views, main.journal_view, kpis, [], true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	# ── Right Column: Four Era Milestones ──
	var sy := TabHelpers.section_header(prim, sr, "四大时代宿命里程碑")
	var mh := clampf((sr.end.y - sy - 18.0) / float(maxi(1, Data.ERA_MILESTONES.size())) - 6.0, 64.0, 108.0)
	for m in Data.ERA_MILESTONES:
		if sy + mh > sr.end.y:
			break
		var st: Dictionary = sim.milestone_status(m.id)
		var done: bool = bool(st.get("done", false))
		var mcol := UITheme.GREEN if done else UITheme.BRASS_BRIGHT
		var mrect := Rect2(sr.position.x, sy, sr.size.x, mh)
		prim.glass_card(mrect, mcol, true)
		prim.register_button(mrect, "noop", [], "%s — %s" % [m.desc, m.reward_desc])
		prim.text(m.title, mrect.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display", true)
		var ptxt := str(st.get("progress_text", ""))
		var pw := theme.measure(ptxt, 11)
		prim.text(ptxt, Vector2(mrect.end.x - pw - 10.0, mrect.position.y + 20.0), 11, mcol, "numbers")
		prim.text(theme.ellipsis(str(m.get("short", m.desc)), mrect.size.x - 20.0, 11, "body"), mrect.position + Vector2(10.0, 40.0), 11, UITheme.MUTED)
		prim.bar(Rect2(mrect.position.x + 10.0, mrect.end.y - 14.0, mrect.size.x - 20.0, 6.0), float(st.get("ratio", 0.0)), mcol)
		sy += mh + 6.0

	if main.journal_view == "chronicle_je":
		_draw_chronicle_journals(main, prim, theme, sim, body)
		return

	var top_y := TabHelpers.section_header(prim, body, "帝国编年史实录")
	if not sim.active_event.is_empty():
		var ev_h := 52.0
		var ev := Rect2(body.position.x, top_y, body.size.x, ev_h)
		prim.glass_card(ev, UITheme.RED, true)
		prim.text("待处理紧急事件: " + sim.active_event.get("title", "国家危机"), ev.position + Vector2(14.0, 31.0), 15, UITheme.BRIGHT, "display")
		prim.button(Rect2(ev.end.x - 134.0, ev.position.y + 11.0, 120.0, 30.0), "处理事件 ▸", false, "open_modal", ["event"], "打开事件决策框", "journal", 11, "primary")
		top_y += ev_h + 8.0

	var footer_y := body.end.y - 32.0
	var per_page := clampi(int((footer_y - 4.0 - top_y + 6.0) / 80.0), 2, 9)
	var total_rows: int = int(sim.journal.size())
	var page := clampi(main.journal_page, 0, maxi(0, total_rows - per_page))
	var ry := top_y
	var list_top_y := top_y

	for i in range(page, mini(page + per_page, sim.journal.size())):
		if ry + 74.0 > footer_y - 2.0:
			break
		var entry = sim.journal[i]
		var card := Rect2(body.position.x, ry, body.size.x, 74.0)
		prim.paper_card(card)
		prim.host.draw_circle(card.position + Vector2(18.0, 18.0), 3.0, UITheme.WAX_CRIMSON)
		if entry is Dictionary:
			prim.text("%s  ·  %s" % [entry.get("date", ""), entry.get("title", "记录")], card.position + Vector2(28.0, 22.0), 14, UITheme.INK, "display")
			var lines := theme.wrap(entry.get("body", ""), card.size.x - 42.0, 12)
			for li in range(mini(2, lines.size())):
				prim.text(lines[li], card.position + Vector2(20.0, 42.0 + float(li) * 16.0), 12, UITheme.INK_MUTED)
		else:
			prim.text(str(entry), card.position + Vector2(28.0, 28.0), 12, UITheme.INK)
		ry += 80.0

	main.journal_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, footer_y, body.size.x, 22.0), page, per_page, total_rows, "set_journal_page", list_top_y, sim.journal.size(), 1)


static func _draw_chronicle_journals(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var list: Array = []
	for je in Data.JOURNAL_ENTRIES:
		if ("ALL" in je.countries) or (sim.player in je.countries) or (je.id in sim.completed_journals):
			list.append({"je": je, "active_scope": true})

	var jy := TabHelpers.section_header(prim, area, "本国与全球历史纪略 (%d 项)" % list.size())
	var cols := 2 if area.size.x >= 760.0 else 1
	var cw := (area.size.x - float(cols - 1) * 10.0) / float(cols)
	var card_h := 162.0
	var stride := 168.0
	var rows_p := clampi(int((area.end.y - 26.0 - jy + 6.0) / stride), 2, 4)
	var total_rows := maxi(1, ceili(float(list.size()) / float(cols)))
	var page := clampi(main.journal_page, 0, maxi(0, total_rows - rows_p))

	for idx in range(page * cols, mini((page + rows_p) * cols, list.size())):
		var li := idx - page * cols
		var item: Dictionary = list[idx]
		var je: Dictionary = item.je
		var st: Dictionary = sim.journal_entry_status(je.id)
		var done: bool = bool(st.get("done", false))
		var card := Rect2(area.position.x + float(li % cols) * (cw + 10.0), jy + float(int(li / cols)) * stride, cw, card_h)
		if card.end.y > area.end.y - 24.0:
			break
		prim.glass_card(card, UITheme.GREEN if done else UITheme.BRASS_BRIGHT, true)

		prim.text(theme.ellipsis(je.name, cw - 116.0, 15, "display"), card.position + Vector2(12.0, 23.0), 15, UITheme.BRIGHT, "display", true)
		var badge := Rect2(card.end.x - 92.0, card.position.y + 10.0, 82.0, 22.0)
		TabHelpers.draw_badge(prim, badge.position, "已达成 ✓" if done else "追踪中", UITheme.GREEN if done else UITheme.BLUE, done, 10, "该历史纪略已达成" if done else "正在追踪本国达成条件", 22.0)

		prim.text(je.chapter, card.position + Vector2(12.0, 44.0), 11, UITheme.BLUE)
		var row_col: Color = UITheme.GREEN if done else UITheme.BRASS_BRIGHT
		var row_ratio: float = float(st.get("ratio", 0.0))
		prim.progress_row(Rect2(card.position.x + 12.0, card.position.y + 52.0, card.size.x - 24.0, 26.0), "达成追踪", row_ratio, row_col, str(st.get("progress_text", "")))
		var dlines := theme.wrap(je.desc, card.size.x - 24.0, 11)
		for l_i in range(mini(2, dlines.size())):
			prim.text(dlines[l_i], card.position + Vector2(12.0, 96.0 + float(l_i) * 15.0), 11, UITheme.TEXT)
		prim.text(theme.ellipsis("历史转折: " + je.reward, cw - 24.0, 11, "body"), card.position + Vector2(12.0, 142.0), 11, row_col)

	main.journal_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), page, rows_p, total_rows, "set_journal_page", jy, list.size(), cols)


const _SEA_NODE_NAMES := {
	"nyc": "纽约外海", "carib": "加勒比海", "mid_atl": "中大西洋", "channel": "英吉利海峡",
	"north_sea": "北海海域", "baltic": "波罗的海", "gibraltar": "直布罗陀", "med_mid": "中部地中海",
	"suez": "苏伊士湾", "aden": "亚丁湾红海", "pernambuco": "南大西洋西", "rio": "里约热内卢",
	"cape_town": "好望角航道", "horn": "合恩角海峡", "valparaiso": "瓦尔帕莱索", "san_fran": "旧金山东太",
	"hawaii": "夏威夷中太", "madagascar": "马达加斯加", "bombay": "阿拉伯海", "malacca": "马六甲海峡",
	"canton": "南中国海", "yokohama": "日本太平洋", "panama": "巴拿马运河", "finisterre": "比斯开湾",
	"ceylon": "锡兰印度洋", "singapore": "新加坡锚地", "indochina_offshore": "印支外海",
}


static func _draw_armies_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var compact := area.size.y < 520.0
	if sim.armies.is_empty():
		prim.text("当前尚无野战军团编制。", area.position + Vector2(12.0, 28.0), 12, UITheme.MUTED)
		return
	var sel_idx := clampi(int(main.selected_army_idx), 0, sim.armies.size() - 1)
	var shown_armies := mini(4, sim.armies.size())
	var tab_w := (area.size.x - float(shown_armies - 1) * 6.0) / float(shown_armies)
	for ai in range(shown_armies):
		var ar: Dictionary = sim.armies[ai]
		prim.button(Rect2(area.position.x + float(ai) * (tab_w + 6.0), area.position.y, tab_w, 24.0), "%s (%d旅)" % [str(ar.name).left(7), MilitaryEngine.army_combat_stats(sim, ar).battalions], ai == sel_idx, "select_army", [ai], "检视并部署该野战军团", "", 10, "default" if ai == sel_idx else "secondary")

	var army: Dictionary = sim.armies[sel_idx]
	var stats: Dictionary = MilitaryEngine.army_combat_stats(sim, army)
	var units: Dictionary = army.get("units", {})
	var cur_rid: String = str(army.get("state", ""))
	var cur_rname: String = str(sim.regions_meta.get(cur_rid, {}).get("name", cur_rid))
	var cmd_id: String = str(army.get("commander_id", ""))
	var cmd_meta: Dictionary = sim.commanders.get(cmd_id, {})
	var cmd_lbl: String = "%s (%s)" % [str(cmd_meta.get("name", "未派将领")), str(cmd_meta.get("trait", "无特性"))] if not cmd_meta.is_empty() else "待指派陆军将领（请往名将录授衔）"

	var card_h := 148.0 if compact else 166.0
	var acard := Rect2(area.position.x, area.position.y + 30.0, area.size.x, card_h)
	prim.glass_card(acard, UITheme.BRASS, true)
	prim.text(str(army.name), acard.position + Vector2(12.0, 21.0), 15, UITheme.BRIGHT, "display")
	var an_w := theme.measure(str(army.name), 15, "display")
	TabHelpers.draw_badge(prim, Vector2(acard.position.x + 12.0 + an_w + 8.0, acard.position.y + 8.0), "驻·" + cur_rname, UITheme.BRASS_BRIGHT)
	prim.button(Rect2(acard.end.x - 90.0, acard.position.y + 6.0, 80.0, 22.0), "聚焦驻地", false, "focus_selected_region", [cur_rid], "镜头飞越至该军团当前所在州", "map", 10, "secondary")

	var org: float = float(army.get("organization", 1.0))
	var ax_s := acard.position.x + 12.0
	var ay_s := acard.position.y + 31.0
	ax_s += TabHelpers.draw_badge(prim, Vector2(ax_s, ay_s), str(cmd_meta.get("name", "无将领")), UITheme.BLUE if not cmd_meta.is_empty() else UITheme.MUTED, false, 10, "现任统帅：" + cmd_lbl)
	ax_s += TabHelpers.draw_icon_stat(prim, Vector2(ax_s, ay_s), "sword", "攻%.0f" % float(stats.offense), UITheme.RED, "综合进攻火力")
	ax_s += TabHelpers.draw_icon_stat(prim, Vector2(ax_s, ay_s), "shield", "防%.0f" % float(stats.defense), UITheme.BLUE, "综合防御坚韧")
	ax_s += TabHelpers.draw_icon_stat(prim, Vector2(ax_s, ay_s), "clockwork", "%.1f×" % float(stats.speed), UITheme.BRASS_BRIGHT, "行军机动倍率")
	ax_s += TabHelpers.draw_icon_stat(prim, Vector2(ax_s, ay_s), "people", "%.0f/%.0f" % [float(army.get("strength", 0.0)), float(army.get("max_strength", 1000.0))], UITheme.TEXT, "兵员现额与满编上限")
	var org_col := UITheme.GREEN if org >= 0.75 else (UITheme.AMBER if org >= 0.4 else UITheme.RED)
	var org_x := acard.end.x - 134.0
	if ax_s < org_x - 4.0:
		prim.text("组织 %d%%" % int(round(org * 100.0)), Vector2(org_x, ay_s + 12.0), 10, org_col, "numbers")
		prim.bar(Rect2(org_x + 56.0, ay_s + 6.0, 68.0, 6.0), clampf(org, 0.0, 1.0), org_col)

	var sup_bd: Dictionary = sim.army_supply_breakdown(army)
	var sup_lbl_b: String = str(sup_bd.get("status_label", "陆路补给 100%"))
	var live_sup_v: float = float(sup_bd.get("live_supply", 1.0))
	var sup_col_b: Color = UITheme.RED if live_sup_v < 0.60 else (UITheme.AMBER if live_sup_v < 0.85 else UITheme.GREEN)
	var sup_bw: float = theme.measure(sup_lbl_b, 10, "body") + 16.0
	var sup_tip: String = "后勤补给率 %.0f%%（%s；战力折损 -%d%%）" % [
		live_sup_v * 100.0,
		"跨海海运线" if bool(sup_bd.get("is_overseas", false)) else "本土陆路线",
		int(sup_bd.get("penalty_pct", 0)),
	]
	TabHelpers.draw_badge(prim, Vector2(acard.end.x - sup_bw - 10.0, acard.position.y + 53.0), sup_lbl_b, sup_col_b, live_sup_v < 0.85, 10, sup_tip)

	var path: Array = army.get("path", [])
	var my_m := acard.position.y + 53.0
	if not path.is_empty():
		var dst_nm := str(sim.regions_meta.get(str(army.get("target_state", path[-1])), {}).get("name", ""))
		var days_left: float = maxf(0.0, float(army.get("march_days_left", 0.0)))
		var mode_lbl: String = "跨洋航渡" if bool(army.get("by_sea", false)) else "陆路行军"
		var eta_week: int = int(ceil(float(army.get("eta_day", 0.0)) / 7.0))
		var mb_w := TabHelpers.draw_badge(prim, Vector2(acard.position.x + 12.0, my_m), mode_lbl, UITheme.GREEN, true)
		var march_str := "→ %s · 余%d州 · 约%d天 (第%d周抵)" % [dst_nm, path.size(), int(ceil(days_left)), eta_week]
		prim.text(theme.ellipsis(march_str, acard.size.x - mb_w - sup_bw - 36.0, 10, "body"), Vector2(acard.position.x + 12.0 + mb_w, my_m + 13.0), 10, UITheme.GREEN)
	else:
		var mb_w := TabHelpers.draw_badge(prim, Vector2(acard.position.x + 12.0, my_m), "驻防待命", UITheme.MUTED)
		prim.text("选下方州域下达进军指令", Vector2(acard.position.x + 12.0 + mb_w, my_m + 13.0), 10, UITheme.MUTED)

	# Row of 3 Unit Expansions + Unit Tier Upgrades (infantry / artillery / cavalry)
	var ubw := (acard.size.x - 36.0) / 3.0
	var uy := acard.position.y + (72.0 if compact else 78.0)
	var uh := 20.0 if compact else 24.0
	var unit_cols := [
		["infantry", "步", "£3.5K"],
		["artillery", "炮", "£5.5K"],
		["cavalry", "骑", "£4.5K"],
	]
	for uci in range(unit_cols.size()):
		var u_type: String = str(unit_cols[uci][0])
		var u_short: String = str(unit_cols[uci][1])
		var u_cost_s: String = str(unit_cols[uci][2])
		var u_cnt: int = int(units.get(u_type, 0))
		var t_info: Dictionary = sim.formation_unit_tier_info(army, u_type)
		var t_short: String = str(t_info.get("short", u_short))
		var can_upg: bool = bool(t_info.get("can_upgrade", false))
		var at_max_t: bool = bool(t_info.get("at_max_tier", false))
		var col_x: float = acard.position.x + 12.0 + float(uci) * (ubw + 6.0)
		var upg_w: float = 52.0
		var exp_w: float = ubw - upg_w - 4.0
		prim.button(Rect2(col_x, uy, exp_w, uh), "+1%s(%d) %s" % [t_short, u_cnt, u_cost_s], false, "expand_formation_unit", [army.id, u_type], "扩编 1 个【%s】营（当前代际 T%d · 攻%.0f/防%.0f）" % [str(t_info.get("name", "")), int(t_info.get("tier", 0)) + 1, float(t_info.get("off", 18.0)), float(t_info.get("def", 18.0))], "", 9, "secondary")
		var upg_r := Rect2(col_x + exp_w + 4.0, uy, upg_w, uh)
		if can_upg:
			var upg_tip: String = "换装升级至【%s】（需 £%d，组织度-20%%）" % [str(t_info.get("next_name", "")), int(t_info.get("upgrade_cost", 1200))]
			prim.button(upg_r, "换装↑", false, "upgrade_formation_unit_tier", [army.id, u_type], upg_tip, "", 9, "primary")
		else:
			prim.panel(upg_r, UITheme.INSET, UITheme.BRASS if at_max_t else UITheme.LINE)
			prim.center_text("满代★" if at_max_t else ("T%d" % (int(t_info.get("tier", 0)) + 1)), upg_r, 9, UITheme.BRASS_BRIGHT if at_max_t else UITheme.MUTED)

	# Row of 3 Postures
	var py := uy + uh + 4.0
	var cur_pos: String = str(army.get("posture", "advance"))
	var postures := [["advance", "主动进攻"], ["defend", "依托固守"], ["garrison", "二线守备"]]
	for pi in range(postures.size()):
		var pid: String = postures[pi][0]
		var plbl: String = postures[pi][1]
		prim.button(Rect2(acard.position.x + 12.0 + float(pi) * (ubw + 6.0), py, ubw, uh), plbl, cur_pos == pid, "set_army_posture", [army.id, pid], "调整该军团在前线中的参战姿态", "", 9, "default" if cur_pos == pid else "secondary")

	# Row of 4 Mobilization Options (口粮 / 补剂 / 机动 / 医护 — 支持全部 10 项轮换)
	var my := py + uh + 4.0
	var mbw := (acard.size.x - 42.0) / 4.0
	var m_opts: Dictionary = army.get("mobilization_options", {})
	var is_sup_extra: bool = bool(m_opts.get("supplies_extra", false))
	var is_sup_lux: bool = bool(m_opts.get("supplies_luxurious", false))
	var sup_lbl: String = "口粮:奢华" if is_sup_lux else ("口粮:精锐" if is_sup_extra else "口粮:基础")
	prim.button(Rect2(acard.position.x + 12.0, my, mbw, uh), sup_lbl, is_sup_extra or is_sup_lux, "cycle_mobilization_group", [army.id, "supplies"], "点击轮换军粮等级：基础口粮 → 精锐军粮 → 奢华军粮", "", 9, "default" if (is_sup_extra or is_sup_lux) else "secondary")

	var supp_lbl: String = "补剂:未配"
	var has_supp: bool = false
	for sid_pair in [["supplements_tobacco", "补剂:烟草"], ["supplements_liquor", "补剂:军酒"], ["supplements_opium", "补剂:鸦片"]]:
		if bool(m_opts.get(sid_pair[0], false)):
			supp_lbl = str(sid_pair[1])
			has_supp = true
			break
	prim.button(Rect2(acard.position.x + 18.0 + mbw, my, mbw, uh), supp_lbl, has_supp, "cycle_mobilization_group", [army.id, "supplements"], "点击轮换战地补剂：军用烟草 → 战前烈酒 → 药用阿片 → 停用", "", 9, "default" if has_supp else "secondary")

	var tr_lbl: String = "机动:铁道" if bool(m_opts.get("transport_rail", false)) else ("机动:强行" if bool(m_opts.get("transport_forced_march", false)) else "机动:常规")
	var has_tr: bool = bool(m_opts.get("transport_rail", false)) or bool(m_opts.get("transport_forced_march", false))
	prim.button(Rect2(acard.position.x + 24.0 + mbw * 2.0, my, mbw, uh), tr_lbl, has_tr, "cycle_mobilization_group", [army.id, "transport"], "点击轮换机动方式：昼夜强行军 → 铁道军列投送 → 常规行军", "", 9, "default" if has_tr else "secondary")

	var med_lbl: String = "医护:医院" if bool(m_opts.get("medical_field_hospitals", false)) else ("医护:急救" if bool(m_opts.get("medical_first_aid", false)) else "医护:未配")
	var has_med: bool = bool(m_opts.get("medical_field_hospitals", false)) or bool(m_opts.get("medical_first_aid", false))
	prim.button(Rect2(acard.position.x + 30.0 + mbw * 3.0, my, mbw, uh), med_lbl, has_med, "cycle_mobilization_group", [army.id, "medical"], "点击轮换战地医护：战地急救包 → 现代野战医院 → 停用", "", 9, "default" if has_med else "secondary")

	var next_y := acard.end.y + 8.0
	var front_list: Array = sim.fronts if not sim.fronts.is_empty() else sim.battles
	for fi in range(mini(front_list.size(), 3)):
		var bt: Dictionary = front_list[fi]
		var br := Rect2(area.position.x, next_y, area.size.x, 48.0)
		prim.panel(br, UITheme.INSET, UITheme.RED)
		var bt_title := "战线 %d · %s (%s · 宽度 %d)" % [fi + 1, str(bt.get("region_name", "")), str(bt.get("terrain", "")), int(bt.get("width", 24))]
		prim.progress_row(Rect2(br.position.x + 10.0, br.position.y + 4.0, br.size.x - 20.0, 22.0), bt_title, float(bt.get("att_prog", 50.0)) / 100.0, UITheme.RED, "攻 %.0f vs 守 %.0f" % [float(bt.get("att_power", 0.0)), float(bt.get("def_power", 0.0))])
		prim.text(prim.theme.ellipsis("伤亡: 我方 %d / 敌方 %d · 第 %d 周 · 主将 %s" % [int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0)), int(bt.get("weeks", 0)), str(bt.get("commander", "未指派"))], br.size.x - 130.0, 10, "body"), br.position + Vector2(10.0, 41.0), 10, UITheme.TEXT)
		prim.register_button(br, "open_battle_details", [fi], "展开该战线的详细战况")
		prim.button(Rect2(br.end.x - 108.0, br.position.y + 32.0, 98.0, 18.0), "查看战况 ▸", false, "open_battle_details", [fi], "查看双方兵力、参战军团与将领", "", 9, "secondary")
		next_y = br.end.y + 8.0

	# 目标候选：交战国领土 -> 直接邻州与海峡 -> 我方核心区
	prim.text("陆路与跨海峡进军目的地调度（优先战区与相邻咽喉）", Vector2(area.position.x, next_y + 10.0), 11, UITheme.BRASS_BRIGHT)
	next_y += 16.0
	var targets: Array[String] = []
	var seen: Dictionary = {cur_rid: true}
	var enemy_cid: String = str(sim.conflict.state.get("target", ""))
	if enemy_cid != "":
		for rid in sim.regions_meta:
			if str(sim.owners.get(rid, "")) == enemy_cid and not seen.has(rid):
				seen[rid] = true
				targets.append(rid)
	var cur_rm: Dictionary = sim.regions_meta.get(cur_rid, {})
	for nb in cur_rm.get("neighbors", []):
		var nb_s := str(nb)
		if sim.regions_meta.has(nb_s) and not seen.has(nb_s):
			seen[nb_s] = true
			targets.append(nb_s)
	for st_pair in MilitaryEngine.STRAIT_CROSSINGS:
		if st_pair[0] == cur_rid and not seen.has(st_pair[1]):
			seen[st_pair[1]] = true
			targets.append(st_pair[1])
		elif st_pair[1] == cur_rid and not seen.has(st_pair[0]):
			seen[st_pair[0]] = true
			targets.append(st_pair[0])
	for rid in sim.owners:
		if str(sim.owners[rid]) == sim.player and not seen.has(rid):
			seen[rid] = true
			targets.append(rid)

	var cw := (area.size.x - 10.0) * 0.5
	var rh := 54.0 if compact else 64.0
	var rstride := rh + 6.0
	var rows_p := clampi(int((area.end.y - 34.0 - next_y + 6.0) / rstride), 1, 4)
	var total_rows := maxi(1, ceili(float(targets.size()) / 2.0))
	var page := clampi(main.march_target_page, 0, maxi(0, total_rows - rows_p))
	for i in range(page * 2, mini((page + rows_p) * 2, targets.size())):
		var li := i - page * 2
		var tid: String = targets[i]
		var tm: Dictionary = sim.regions_meta.get(tid, {})
		var towner: String = str(sim.owners.get(tid, ""))
		var t_terr: String = str(tm.get("terrain", "平原"))
		var w_cap: int = int(MilitaryEngine.TERRAIN_COMBAT.get(t_terr, {}).get("width", 24))
		var tcard := Rect2(area.position.x + float(li % 2) * (cw + 10.0), next_y + float(int(li / 2)) * rstride, cw, rh)
		var is_enemy: bool = (enemy_cid != "" and towner == enemy_cid)
		prim.panel(tcard, UITheme.CARD, UITheme.RED if is_enemy else UITheme.LINE)
		prim.text(theme.ellipsis("%s (%s)" % [str(tm.get("name", tid)), sim.country_name(towner)], cw - 92.0, 11, "display"), tcard.position + Vector2(10.0, 18.0), 11, UITheme.BRIGHT)
		prim.text("%s · 宽%d" % [t_terr, w_cap], tcard.position + Vector2(10.0, 38.0), 10, UITheme.MUTED)
		prim.button(Rect2(tcard.end.x - 84.0, tcard.position.y + (rh - 24.0) * 0.5, 76.0, 24.0), "进军", false, "march_army", [army.id, tid], "沿陆路与跨海峡通道进发", "", 10, "primary" if is_enemy else "secondary")

	main.march_target_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 32.0, area.size.x, 30.0), page, rows_p, total_rows, "set_march_target_page", next_y, targets.size(), 2)


static func _draw_fleets_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var compact := area.size.y < 520.0
	if sim.fleets.is_empty():
		prim.text("当前尚无远洋海军编队。", area.position + Vector2(12.0, 28.0), 12, UITheme.MUTED)
		return
	var sel_idx := clampi(int(main.selected_fleet_idx), 0, sim.fleets.size() - 1)
	var shown_fleets := mini(3, sim.fleets.size())
	var ftw := (area.size.x - float(maxi(0, shown_fleets - 1)) * 6.0) / float(shown_fleets)
	for fi in range(shown_fleets):
		var fl: Dictionary = sim.fleets[fi]
		prim.button(Rect2(area.position.x + float(fi) * (ftw + 6.0), area.position.y, ftw, 24.0), "%s (%d舰)" % [str(fl.name).left(10), MilitaryEngine.fleet_combat_stats(sim, fl).ships], fi == sel_idx, "select_fleet", [fi], "检视并调度该海军舰队", "", 10, "default" if fi == sel_idx else "secondary")

	var fleet: Dictionary = sim.fleets[sel_idx]
	var fstats: Dictionary = MilitaryEngine.fleet_combat_stats(sim, fleet)
	var funits: Dictionary = fleet.get("units", {})
	var cur_node: String = str(fleet.get("node", "channel"))
	var cur_mis: String = str(fleet.get("mission", "patrol"))
	var cmd_id: String = str(fleet.get("commander_id", ""))
	var cmd_meta: Dictionary = sim.commanders.get(cmd_id, {})
	var cmd_lbl := str(cmd_meta.get("name", "未指派海军上将"))

	var fcard_h := 118.0 if compact else 136.0
	var fcard := Rect2(area.position.x, area.position.y + 30.0, area.size.x, fcard_h)
	prim.glass_card(fcard, UITheme.BLUE, true)
	prim.text("%s · 锚泊: %s" % [str(fleet.name), str(_SEA_NODE_NAMES.get(cur_node, cur_node))], fcard.position + Vector2(12.0, 20.0), 14, UITheme.BRIGHT, "display")
	var mis_info: Dictionary = MilitaryEngine.FLEET_MISSIONS.get(cur_mis, {})
	prim.text("当前任务: %s" % str(mis_info.get("name", cur_mis)), Vector2(fcard.end.x - 168.0, fcard.position.y + 20.0), 11, UITheme.BLUE)
	prim.text(theme.ellipsis("司令: %s | 攻 %.0f / 防 %.0f / 破交 %.1f | 蒸汽护卫 %d · 铁甲舰 %d" % [cmd_lbl, float(fstats.offense), float(fstats.defense), float(fstats.raid), int(funits.get("frigates", 0)), int(funits.get("ironclads", 0))], fcard.size.x - 24.0, 10, "body"), fcard.position + Vector2(12.0, 39.0), 10, UITheme.BRASS_BRIGHT)

	# Ship expansion + Naval Unit Tier Upgrade row
	var sy1 := fcard.position.y + (50.0 if compact else 56.0)
	var hw2 := (fcard.size.x - 30.0) * 0.5
	var eh := 22.0 if compact else 24.0
	var ship_cols := [
		["frigates", "护卫", "£5K"],
		["ironclads", "主力", "£8.5K"],
	]
	for sci in range(ship_cols.size()):
		var s_type: String = str(ship_cols[sci][0])
		var s_short: String = str(ship_cols[sci][1])
		var s_cost_s: String = str(ship_cols[sci][2])
		var s_cnt: int = int(funits.get(s_type, 0))
		var st_info: Dictionary = sim.formation_unit_tier_info(fleet, s_type)
		var st_short: String = str(st_info.get("short", s_short))
		var s_can_upg: bool = bool(st_info.get("can_upgrade", false))
		var s_at_max: bool = bool(st_info.get("at_max_tier", false))
		var scol_x: float = fcard.position.x + 12.0 + float(sci) * (hw2 + 6.0)
		var supg_w: float = 56.0
		var sexp_w: float = hw2 - supg_w - 4.0
		prim.button(Rect2(scol_x, sy1, sexp_w, eh), "+1%s(%d) %s" % [st_short, s_cnt, s_cost_s], false, "expand_formation_unit", [fleet.id, s_type], "增建 1 艘【%s】（当前代际 T%d · 攻%.0f/防%.0f/破交%.1f）· 需对应舰船科技 · 下水需4周" % [str(st_info.get("name", "")), int(st_info.get("tier", 0)) + 1, float(st_info.get("off", 16.0)), float(st_info.get("def", 16.0)), float(st_info.get("raid", 1.2))], "", 9, "secondary")
		var supg_r := Rect2(scol_x + sexp_w + 4.0, sy1, supg_w, eh)
		if s_can_upg:
			var supg_tip: String = "换装升级至【%s】（需 £%d，士气-15%%）" % [str(st_info.get("next_name", "")), int(st_info.get("upgrade_cost", 1800))]
			prim.button(supg_r, "换装↑", false, "upgrade_formation_unit_tier", [fleet.id, s_type], supg_tip, "", 9, "primary")
		else:
			prim.panel(supg_r, UITheme.INSET, UITheme.BRASS if s_at_max else UITheme.LINE)
			prim.center_text("满代★" if s_at_max else ("T%d" % (int(st_info.get("tier", 0)) + 1)), supg_r, 9, UITheme.BRASS_BRIGHT if s_at_max else UITheme.MUTED)

	# 5 Naval Mission Selector Pills
	var mkeys := ["patrol", "escort_convoys", "raid_convoys", "blockade", "naval_invasion"]
	var mw5 := (fcard.size.x - 40.0) / 5.0
	var sy2 := sy1 + eh + 8.0
	var inv_rid := str(sim.conflict.state.get("goal_region", fleet.get("inv_target_region", "")))
	for mi in range(mkeys.size()):
		var mk: String = mkeys[mi]
		var mspec: Dictionary = MilitaryEngine.FLEET_MISSIONS.get(mk, {})
		prim.button(Rect2(fcard.position.x + 12.0 + float(mi) * (mw5 + 4.0), sy2, mw5, eh), str(mspec.get("short", mk)), cur_mis == mk, "order_fleet", [fleet.id, cur_node, mk, inv_rid], "%s: %s" % [str(mspec.get("name", mk)), str(mspec.get("desc", ""))], "", 9, "default" if cur_mis == mk else "secondary")

	var ny := fcard.end.y + 8.0
	if not sim.naval_battles.is_empty():
		var nb: Dictionary = sim.naval_battles[0]
		var nrect := Rect2(area.position.x, ny, area.size.x, 38.0)
		prim.panel(nrect, UITheme.INSET, UITheme.BLUE)
		prim.progress_row(Rect2(nrect.position.x + 10.0, nrect.position.y + 6.0, nrect.size.x - 20.0, 24.0), "两栖登陆战进行中 → %s" % str(sim.regions_meta.get(str(nb.get("target_region", "")), {}).get("name", "")), float(nb.get("progress", 0.3)), UITheme.BLUE, "攻 %.0f vs 守 %.0f" % [float(nb.get("attacker_power", 0.0)), float(nb.get("defender_power", 0.0))])
		ny = nrect.end.y + 8.0

	var sail_hint: String = ""
	var fleet_path: Array = fleet.get("path", [])
	if not fleet_path.is_empty():
		var fleet_days: float = maxf(0.0, float(fleet.get("march_days_left", 0.0)))
		sail_hint = " · 航行中：余 %d 节点 / 尚需约 %d 天 · 预计第 %d 周抵达" % [fleet_path.size(), int(ceil(fleet_days)), int(ceil(float(fleet.get("eta_day", 0.0)) / 7.0))]
	prim.text(theme.ellipsis("全球战略海区节点调度（跨洋航线 · 尊重苏伊士与巴拿马运河通航）%s" % sail_hint, area.size.x, 11, "body"), Vector2(area.position.x, ny + 10.0), 11, UITheme.BRASS_BRIGHT)
	ny += 16.0
	var nodes: Array = MilitaryEngine.SEA_NODES.keys()
	var cw := (area.size.x - 10.0) * 0.5
	var nrh := 46.0 if compact else 54.0
	var nstride := nrh + 6.0
	var rows_p := clampi(int((area.end.y - 34.0 - ny + 6.0) / nstride), 1, 5)
	var total_rows := maxi(1, ceili(float(nodes.size()) / 2.0))
	var page := clampi(main.fleet_node_page, 0, maxi(0, total_rows - rows_p))
	for i in range(page * 2, mini((page + rows_p) * 2, nodes.size())):
		var li := i - page * 2
		var nid: String = str(nodes[i])
		var ncard := Rect2(area.position.x + float(li % 2) * (cw + 10.0), ny + float(int(li / 2)) * nstride, cw, nrh)
		var is_here: bool = (nid == cur_node)
		prim.panel(ncard, UITheme.CARD, UITheme.BLUE if is_here else UITheme.LINE)
		prim.text(theme.ellipsis(str(_SEA_NODE_NAMES.get(nid, nid)), cw - 92.0, 12, "display"), ncard.position + Vector2(10.0, 19.0), 12, UITheme.BRIGHT)
		prim.text("海域代号: %s" % nid, ncard.position + Vector2(10.0, 37.0), 10, UITheme.MUTED)
		prim.button(Rect2(ncard.end.x - 82.0, ncard.position.y + (nrh - 22.0) * 0.5, 74.0, 22.0), "现已锚泊" if is_here else "启航前往", is_here, "order_fleet", [fleet.id, nid, cur_mis, inv_rid], "下令舰队按当前任务开赴此海域节点", "", 9, "default" if is_here else "primary")

	main.fleet_node_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 32.0, area.size.x, 30.0), page, rows_p, total_rows, "set_fleet_node_page", ny, nodes.size(), 2)


static func _draw_commanders_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var compact := area.size.y < 520.0
	var sel_army_id: String = str(sim.armies[clampi(int(main.selected_army_idx), 0, maxi(0, sim.armies.size() - 1))].get("id", "army_1")) if not sim.armies.is_empty() else "army_1"
	var sel_fleet_id: String = str(sim.fleets[clampi(int(main.selected_fleet_idx), 0, maxi(0, sim.fleets.size() - 1))].get("id", "fleet_1")) if not sim.fleets.is_empty() else "fleet_1"

	var hdr := Rect2(area.position.x, area.position.y, area.size.x, 34.0)
	prim.panel(hdr, UITheme.INSET, UITheme.BRASS)
	prim.text("授衔任命历史名将（招募费 £15,000） · 可直接指派至所选陆军或舰队", hdr.position + Vector2(12.0, 21.0), 11, UITheme.BRIGHT)

	var list: Array = []
	for cid in sim.commanders:
		list.append(sim.commanders[cid])
	list.sort_custom(func(a, b):
		var ra := 1 if bool(a.get("recruited", false)) else 0
		var rb := 1 if bool(b.get("recruited", false)) else 0
		if ra != rb:
			return ra > rb
		return int(a.get("rank", 1)) > int(b.get("rank", 1))
	)

	var gy := hdr.end.y + 8.0
	var cw := (area.size.x - 10.0) * 0.5
	var ch := 92.0 if compact else 112.0
	var stride := ch + 6.0
	var rows_p := clampi(int((area.end.y - 34.0 - gy + 6.0) / stride), 2, 4)
	var total_rows := maxi(1, ceili(float(list.size()) / 2.0))
	var page := clampi(main.commander_page, 0, maxi(0, total_rows - rows_p))
	for i in range(page * 2, mini((page + rows_p) * 2, list.size())):
		var li := i - page * 2
		var cmd: Dictionary = list[i]
		var card := Rect2(area.position.x + float(li % 2) * (cw + 10.0), gy + float(int(li / 2)) * stride, cw, ch)
		var is_rec := bool(cmd.get("recruited", false))
		var asg := str(cmd.get("assigned_to", ""))
		var is_gen := str(cmd.get("role", "general")) == "general"
		var stars := "★".repeat(clampi(int(cmd.get("rank", 2)), 1, 5))
		prim.glass_card(card, UITheme.GREEN if asg != "" else (UITheme.BRASS if is_rec else UITheme.LINE), true)
		prim.text(theme.ellipsis("%s %s" % [str(cmd.name), stars], cw - 110.0, 13, "display"), card.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display")
		prim.text("陆军名将" if is_gen else "海军上将", card.end - Vector2(72.0, card.size.y - 20.0), 10, UITheme.RED if is_gen else UITheme.BLUE)
		var b_str := ("%s · 攻+%d%% 防+%d%% 破交+%d%%" if is_gen else "%s · 攻+%d%% 防+%d%% 速+%d%%") % [str(cmd.get("trait", "")), int(round(float(cmd.get("offense", 0.0)) * 100.0)), int(round(float(cmd.get("defense", 0.0)) * 100.0)), int(round(float(cmd.get("convoy_raid", cmd.get("speed", 0.0))) * 100.0))]
		prim.text(theme.ellipsis(b_str, cw - 20.0, 10, "body"), card.position + Vector2(10.0, 38.0), 10, UITheme.BRASS_BRIGHT)
		if not compact:
			prim.text(theme.ellipsis(str(cmd.get("bio", "")), cw - 20.0, 10, "body"), card.position + Vector2(10.0, 56.0), 10, UITheme.MUTED)
		var form_id := sel_army_id if is_gen else sel_fleet_id
		var btn_r := Rect2(card.end.x - 122.0, card.end.y - 28.0, 112.0, 22.0)
		if not is_rec:
			prim.button(btn_r, "授衔招募 (£15K)", false, "recruit_commander", [cmd.id], "耗资 £15,000 正式授衔启用此历史名将", "", 9, "primary")
		elif asg == form_id:
			prim.button(btn_r, "统率本编制 ✓", true, "", [], "当前正亲自统率所选编队", "", 9, "default")
		else:
			prim.button(btn_r, "指派统率 ▸", false, "assign_commander", [form_id, cmd.id], "立刻调任该名将接管当前所选%s" % ("陆军军团" if is_gen else "远洋舰队"), "", 9, "secondary")

	main.commander_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 32.0, area.size.x, 30.0), page, rows_p, total_rows, "set_commander_page", gy, list.size(), 2)

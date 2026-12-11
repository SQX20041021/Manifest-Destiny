extends RefCounted
## Zoom-aware Country Overview and State Overview popups with categorized grand-strategy actions.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")


static func _modal_frame(prim: UIPrimitives, view: Vector2, w: float, h: float, title: String, icon_kind: String) -> Rect2:
	var fw: float = minf(w, maxf(view.x - 40.0, 560.0))
	var fh: float = minf(h, maxf(view.y - 40.0, 420.0))
	var rect := Rect2((view.x - fw) * 0.5, (view.y - fh) * 0.5, fw, fh)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, title, true, "close_modal", [], icon_kind)
	return rect


static func _country_regions(sim, cid: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for rid_v in sim.owners:
		var rid: String = str(rid_v)
		if str(sim.owners.get(rid, "")) != cid:
			continue
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		var pop_val: float = float(sim.region_pops.get(rid, {}).get("pop_m", rmeta.get("population", 0.1)))
		rows.append({"id": rid, "meta": rmeta, "pop": pop_val})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.pop) > float(b.pop)
	)
	return rows


static func _country_est_gdp(sim, cid: String, regs: Array[Dictionary]) -> float:
	if cid == sim.player:
		return float(sim.gdp)
	var total := 0.0
	for item in regs:
		var rid: String = str(item.id)
		var rp_pop: float = float(item.pop)
		var base_va: float = float(sim.region_gdp.get(rid, 0.0))
		if base_va <= 0.0:
			var lit: float = float(sim.countries.get(cid, {}).get("literacy", 0.25))
			if lit > 1.0:
				lit *= 0.01
			base_va = rp_pop * (10.5 + lit * 16.0) * 1000000.0 * 0.85
		total += base_va
	if total <= 0.0:
		var meta: Dictionary = sim.countries.get(cid, {})
		total = maxf(0.1, float(meta.get("population", 1.0))) * 12.0 * 1000000.0
	return total


static func _draw_subtabs(prim: UIPrimitives, rect: Rect2, y: float, items: Array, active_id: String, action_name: String) -> float:
	var pad := 18.0
	var bw: float = (rect.size.x - pad * 2.0 - float(items.size() - 1) * 6.0) / float(items.size())
	var x := rect.position.x + pad
	for it in items:
		var tid: String = str(it.id)
		prim.tab_item(Rect2(x, y, bw, 28.0), str(it.lbl), active_id == tid, action_name, [tid], str(it.get("tip", "")))
		x += bw + 6.0
	prim.host.draw_line(Vector2(rect.position.x + pad, y + 28.0), Vector2(rect.end.x - pad, y + 28.0), UITheme.LINE, 1.0)
	return y + 36.0


static func draw_country_modal(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var cid: String = str(main.inspected_country)
	if cid == "" or not sim.countries.has(cid):
		cid = str(sim.player)
	var meta: Dictionary = sim.countries.get(cid, {})
	var cname: String = str(meta.get("name", cid))
	var rect := _modal_frame(prim, view, 1040.0, 730.0, "国家概览 · %s" % cname, "diplomacy")

	var is_player: bool = (cid == sim.player)
	var is_dec: bool = sim.is_decentralized(cid)
	var regs: Array[Dictionary] = _country_regions(sim, cid)
	var est_gdp: float = _country_est_gdp(sim, cid, regs)
	var rank_info: Dictionary = sim.country_rank_info(cid)
	var suz: String = sim.suzerain_id(cid)
	var subs: Array[String] = sim.subject_ids(cid)
	var rel: int = int(sim.relations.get(cid, 0))
	var lev: float = float(sim.country_leverage.get(cid, 0.0))

	var cap_reg: String = sim.capital_region() if is_player else str(Data.CAPITAL_REGIONS.get(cid, meta.get("default_region", "")))
	if not sim.regions_meta.has(cap_reg) and not regs.is_empty():
		cap_reg = str(regs[0].id)

	# Header banner
	var hdr := Rect2(rect.position.x + 18.0, rect.position.y + 46.0, rect.size.x - 36.0, 76.0)
	prim.panel(hdr, UITheme.INSET, UITheme.BRASS if is_player else UITheme.LINE)
	Flags.draw_flag(prim.host, cid, Rect2(hdr.position.x + 12.0, hdr.position.y + 12.0, 76.0, 50.0), meta)
	var title_tag := "【本国】" if is_player else ("【松散部落】" if is_dec else "【%s】" % str(rank_info.get("label", "主权国家")))
	if suz != "":
		title_tag += " · %s的%s" % [sim.country_name(suz), sim.subject_type_name(cid)]
	elif not subs.is_empty():
		title_tag += " · 辖%d附庸" % subs.size()
	prim.text("%s  %s" % [cname, title_tag], hdr.position + Vector2(98.0, 25.0), 18, UITheme.BRIGHT, "display", true)

	var ruler_dict: Dictionary = sim.ruler if is_player else DiplomacyEngine.effective_ruler(sim, cid)
	var ruler_str: String = "%s %s" % [str(ruler_dict.get("title", "元首")), str(ruler_dict.get("name", "内阁执政"))] if not ruler_dict.is_empty() else str(meta.get("government", "传统政体"))
	var pop_v: float = float(sim.population) if is_player else float(meta.get("population", 0.5))
	var army_v: int = int(sim.army) if is_player else int(meta.get("army", 0))
	var navy_v: int = int(sim.navy) if is_player else int(meta.get("navy", 0))
	var pre_v: int = int(sim.prestige) if is_player else int(meta.get("prestige", 0))
	var pcul_txt: String = sim.primary_cultures_text(cid)
	var srel_txt: String = sim.state_religion_text(cid)
	prim.text(theme.ellipsis("%s · 首都: %s · 统治者: %s · 主流文化: %s (%s)" % [str(meta.get("government", "政体")), str(meta.get("capital", "-")), ruler_str, pcul_txt, srel_txt], hdr.size.x - 245.0, 12, "body"), hdr.position + Vector2(98.0, 45.0), 12, UITheme.BRASS_BRIGHT)
	var dip_tail := " · 态度: %s · 杠杆 %.0f%%" % [str(sim.ai_attitude(cid).get("label", "中立")), lev] if (not is_player and not is_dec) else ""
	prim.text("年GDP %s · 人口 %.2fM · 威望 %d · 陆/海 %d/%d · %d州%s" % [UITheme.money(est_gdp), pop_v, pre_v, army_v, navy_v, regs.size(), dip_tail], hdr.position + Vector2(98.0, 64.0), 12, UITheme.TEXT)

	if cap_reg != "":
		prim.button(Rect2(hdr.end.x - 122.0, hdr.position.y + 10.0, 110.0, 26.0), "聚焦首都", false, "focus_selected_region", [cap_reg, true], "将地图镜头移至该国首都并关闭概览", "", 12, "secondary")
	if cap_reg != "":
		prim.button(Rect2(hdr.end.x - 122.0, hdr.position.y + 42.0, 110.0, 24.0), "察看首都州", false, "inspect_state", [cap_reg], "切换至首都州详情面板", "", 12, "primary")

	var tabs := [
		{"id": "overview", "lbl": "国情概况", "tip": "查看核心国力、宪政法律与国内集团构成"},
		{"id": "politics", "lbl": "政局与法令", "tip": "查看执政党团、法案进程与外交互动"},
		{"id": "diplomacy", "lbl": "外交与协议", "tip": "分类执行外交条约、势力集团、附庸与外交博弈"},
		{"id": "states", "lbl": "下辖州域 (%d)" % regs.size(), "tip": "浏览该国全部直辖州域、直投建设与博弈宣称"},
		{"id": "military", "lbl": "军备对比", "tip": "评估陆海军力量对比、同盟协防链与战区威胁"},
	]
	var body_y := _draw_subtabs(prim, rect, hdr.end.y + 8.0, tabs, str(main.modal_country_tab), "set_modal_country_tab")
	var body := Rect2(rect.position.x + 18.0, body_y, rect.size.x - 36.0, rect.end.y - body_y - 14.0)

	match str(main.modal_country_tab):
		"overview":
			_draw_country_overview_tab(prim, theme, sim, cid, meta, is_player, is_dec, est_gdp, regs, suz, subs, body)
		"politics":
			_draw_country_politics_tab(prim, theme, sim, cid, meta, is_player, is_dec, ruler_str, body)
		"diplomacy":
			_draw_country_diplomacy_tab(main, prim, theme, sim, cid, meta, is_player, is_dec, regs, suz, body)
		"states":
			_draw_country_states_tab(main, prim, theme, sim, cid, is_player, is_dec, regs, body)
		"military":
			_draw_country_military_tab(prim, theme, sim, cid, meta, is_player, is_dec, regs, body)


static func _draw_country_overview_tab(prim: UIPrimitives, theme: UITheme, sim, cid: String, meta: Dictionary, is_player: bool, is_dec: bool, est_gdp: float, regs: Array[Dictionary], suz: String, subs: Array[String], body: Rect2) -> void:
	var cw := (body.size.x - 24.0) * 0.25
	var sol_v: float = float(sim.sol) if is_player else float(meta.get("sol", 8.0))
	var lit_v: float = float(sim.literacy) if is_player else float(meta.get("literacy", 0.25)) * (100.0 if float(meta.get("literacy", 0.25)) <= 1.0 else 1.0)
	var pop_v: float = float(sim.population) if is_player else float(meta.get("population", 0.5))
	var gdp_pc: float = est_gdp / maxf(pop_v * 1000000.0, 1000.0)
	prim.chip(Rect2(body.position.x, body.position.y, cw, 54.0), "gdp", "国内生产总值", "%s (£%.1f/人)" % [UITheme.money(est_gdp), gdp_pc], UITheme.BRASS_BRIGHT)
	prim.chip(Rect2(body.position.x + cw + 8.0, body.position.y, cw, 54.0), "population", "生活水平 / 识字率", "生活水平 %.1f · 识字 %.1f%%" % [sol_v, lit_v], UITheme.GREEN if sol_v >= 11.0 else UITheme.BRIGHT)
	if is_player:
		prim.chip(Rect2(body.position.x + (cw + 8.0) * 2.0, body.position.y, cw, 54.0), "bureaucracy", "行政 / 权威 / 影响", "%d / %d / %d" % [int(sim.bureaucracy - sim.bureaucracy_upkeep), int(sim.authority), int(sim.influence)], UITheme.BLUE)
		prim.chip(Rect2(body.position.x + (cw + 8.0) * 3.0, body.position.y, cw, 54.0), "warning", "激进派 vs 效忠派", "%.0f万 / %.0f万" % [sim.radicals / 10000.0, sim.loyalists / 10000.0], UITheme.RED if sim.radicals > sim.loyalists else UITheme.GREEN)
	else:
		# 只向玩家展示定性态度，不摊开关系值/杠杆等精确数字。
		var att: Dictionary = sim.ai_attitude(cid)
		var att_cols: Array = [UITheme.RED, UITheme.AMBER, UITheme.BRIGHT, UITheme.GREEN, UITheme.BRASS_BRIGHT, UITheme.BLUE]
		var att_col: Color = att_cols[clampi(int(att.get("tier", 2)), 0, 5)]
		prim.chip(Rect2(body.position.x + (cw + 8.0) * 2.0, body.position.y, cw, 54.0), "diplomacy", "对我国态度", str(att.get("label", "中立")), att_col, str(att.get("hint", "")))
		var ld_txt := " · 独立欲%.0f" % float(sim.subject_liberty_desire.get(cid, 0.0)) if (cid in sim.subject_ids()) else ""
		var ai_led_ui: Dictionary = sim.ai_ledgers.get(cid, {})
		var led_tip := "该国国库 %s · 未偿债务 %s · 对我国累计出口 %s / 自我国进口 %s · 金银净流 %s；赔款与岁贡须从其国库实付" % [UITheme.money(float(ai_led_ui.get("treasury", 0.0))), UITheme.money(float(ai_led_ui.get("debt", 0.0))), UITheme.money(float(ai_led_ui.get("imports_from", 0.0))), UITheme.money(float(ai_led_ui.get("exports_to", 0.0))), UITheme.money(float(ai_led_ui.get("specie_net", 0.0)), true)]
		prim.chip(Rect2(body.position.x + (cw + 8.0) * 3.0, body.position.y, cw, 54.0), "flag", "外交属性 / 恶名", "%s%s" % [sim.country_rank_info(cid).label, ld_txt], UITheme.BRASS_BRIGHT, led_tip)

	var col_w := (body.size.x - 12.0) * 0.5
	var top_y := body.position.y + 64.0
	var card_h := body.end.y - top_y
	var left_c := Rect2(body.position.x, top_y, col_w, card_h)
	var right_c := Rect2(body.position.x + col_w + 12.0, top_y, col_w, card_h)
	prim.glass_card(left_c, UITheme.BRASS, true)
	prim.glass_card(right_c, UITheme.BLUE, true)

	if is_player:
		prim.text("现行宪政与国家基础法典", left_c.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var show_grps := ["governance", "distribution_of_power", "economic_system", "trade_policy", "taxation", "citizenship", "colonization", "labor_rights"]
		var ly := left_c.position.y + 38.0
		for gid in show_grps:
			var gname := ""
			for gspec in Data.LAW_GROUPS:
				if str(gspec.id) == gid:
					gname = str(gspec.name)
					break
			var lid: String = sim.active_law_in_group(gid)
			var lname: String = str(Data.LAWS.get(lid, {}).get("name", "未制定"))
			prim.panel(Rect2(left_c.position.x + 12.0, ly, left_c.size.x - 24.0, 28.0), UITheme.INSET, UITheme.LINE)
			prim.text(gname, Vector2(left_c.position.x + 20.0, ly + 19.0), 11, UITheme.MUTED)
			var lcol := UITheme.BRASS_BRIGHT
			var lw := theme.measure(lname, 11, "body")
			prim.text(lname, Vector2(left_c.end.x - lw - 20.0, ly + 19.0), 11, lcol)
			ly += 33.0
		prim.button(Rect2(left_c.position.x + 12.0, left_c.end.y - 36.0, left_c.size.x - 24.0, 26.0), "打开完整议会立法面板 →", false, "open_drawer_tab", ["politics"], "跳转内政总署审议全部21类法案", "", 11, "secondary")

		prim.text("主要利益集团政治权势", right_c.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var gy := right_c.position.y + 38.0
		var ig_rows: Array = []
		for g_info in Data.GROUPS:
			var gn: String = str(g_info.name)
			ig_rows.append({"name": gn, "clout": sim.effective_group_clout(gn), "app": int(sim.group_approval.get(gn, 0))})
		ig_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.clout) > float(b.clout))
		for gi in range(mini(7, ig_rows.size())):
			var gr: Dictionary = ig_rows[gi]
			var gn: String = str(gr.name)
			var in_gov: bool = gn in sim.government_igs
			var app := int(gr.app)
			var lbl := "%s%s (%+d)" % [gn, " [执政]" if in_gov else "", app]
			prim.progress_row(Rect2(right_c.position.x + 12.0, gy, right_c.size.x - 24.0, 28.0), lbl, clampf(float(gr.clout) / 45.0, 0.0, 1.0), UITheme.GREEN if in_gov else UITheme.BLUE, "%.1f%%" % float(gr.clout))
			gy += 34.0
		prim.button(Rect2(right_c.position.x + 12.0, right_c.end.y - 36.0, right_c.size.x - 24.0, 26.0), "前往政治总署内阁改组 →", false, "open_drawer_tab", ["politics"], "在内政总署扶持/打压利益集团或邀煽动者", "", 11, "secondary")
	else:
		prim.text("国家体制、主流文化与地缘归属", left_c.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var c_prims: Array[String] = sim.primary_cultures(cid)
		var c_her_name: String = str(Data.HERITAGE_NAMES.get(Data.culture_heritage(c_prims[0]), "本土传统")) if not c_prims.is_empty() else "本土传统"
		var facts := [
			["外交分类", "松散部落（未建制，可殖民）" if is_dec else ("已获列强承认" if sim.is_recognized(cid) else "未受列强承认")],
			["主流文化 / 国教", "%s · %s (%s)" % [sim.primary_cultures_text(cid), sim.state_religion_text(cid), c_her_name]],
			["现行政体", str(meta.get("government", "传统体制"))],
			["宗主 / 附庸", "%s（%s）" % [sim.country_name(suz), sim.subject_type_name(cid)] if suz != "" else ("完全独立 · 辖%d国附庸" % subs.size() if not subs.is_empty() else "完全独立主权")],
			["领土规模", "%d 个大州 · 首都 %s" % [regs.size(), str(meta.get("capital", "-"))]],
			["势力集团", _foreign_bloc_label(sim, cid)],
		]
		var fy := left_c.position.y + 38.0
		for pair in facts:
			prim.panel(Rect2(left_c.position.x + 12.0, fy, left_c.size.x - 24.0, 30.0), UITheme.INSET, UITheme.LINE)
			prim.text(str(pair[0]), Vector2(left_c.position.x + 20.0, fy + 20.0), 11, UITheme.MUTED)
			var val_s := theme.ellipsis(str(pair[1]), left_c.size.x - 135.0, 11, "body")
			var vw := theme.measure(val_s, 11, "body")
			prim.text(val_s, Vector2(left_c.end.x - vw - 20.0, fy + 20.0), 11, UITheme.BRIGHT)
			fy += 35.0
		prim.button(Rect2(left_c.position.x + 12.0, left_c.end.y - 36.0, left_c.size.x - 24.0, 26.0), "查看全部 %d 处下辖州域 →" % regs.size(), false, "set_modal_country_tab", ["states"], "浏览州详情、境外投资或发起外交博弈", "", 11, "secondary")

		prim.text("对我国外交现状与协约摘要", right_c.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var active_tags := _active_treaty_names(sim, cid)
		var tag_str := "、".join(active_tags) if not active_tags.is_empty() else "尚无有效双边条约"
		prim.text("当前缔约状态:", right_c.position + Vector2(14.0, 46.0), 11, UITheme.BRASS_BRIGHT)
		var tlines := theme.wrap(tag_str, right_c.size.x - 28.0, 11)
		for li in range(mini(3, tlines.size())):
			prim.text(tlines[li], right_c.position + Vector2(14.0, 66.0 + float(li) * 16.0), 11, UITheme.TEXT)
		var ry_b := right_c.position.y + 126.0
		if not is_dec:
			var att_row: Dictionary = sim.ai_attitude(cid)
			var att_row_tier: int = clampi(int(att_row.get("tier", 2)), 0, 5)
			var att_row_pal: Array = [UITheme.RED, UITheme.AMBER, UITheme.BRIGHT, UITheme.GREEN, UITheme.BRASS_BRIGHT, UITheme.BLUE]
			prim.progress_row(Rect2(right_c.position.x + 12.0, ry_b, right_c.size.x - 24.0, 28.0), "对我国态度：%s" % str(att_row.get("label", "中立")), float(att_row_tier) / 5.0, att_row_pal[att_row_tier], str(att_row.get("label", "中立")))
			prim.progress_row(Rect2(right_c.position.x + 12.0, ry_b + 36.0, right_c.size.x - 24.0, 28.0), "我方外交杠杆渗透", clampf(float(sim.country_leverage.get(cid, 0.0)) / 100.0, 0.0, 1.0), UITheme.BLUE, "%.0f%%" % float(sim.country_leverage.get(cid, 0.0)))
			var btn_hw := (right_c.size.x - 30.0) * 0.5
			prim.button(Rect2(right_c.position.x + 12.0, right_c.end.y - 36.0, btn_hw, 26.0), "多条款条约工作台 ▸", false, "open_treaty_workbench", [cid], "打包拟定通商、同盟、投资、口岸、赠款与外债等多条款联合条约", "", 11, "primary")
			prim.button(Rect2(right_c.position.x + 18.0 + btn_hw, right_c.end.y - 36.0, btn_hw, 26.0), "分类外交操作 →", false, "set_modal_country_tab", ["diplomacy"], "开展同盟、商约、投资权、禁运与外交博弈", "", 11, "secondary")
		else:
			prim.text("该地区为未建制部族领地：可通过推进殖民法与邻海/接壤优势派遣拓殖远征队。", right_c.position + Vector2(14.0, ry_b + 10.0), 11, UITheme.MUTED)
			prim.button(Rect2(right_c.position.x + 12.0, right_c.end.y - 36.0, right_c.size.x - 24.0, 26.0), "进入拓殖目标州列表 →", false, "set_modal_country_tab", ["states"], "选择合适地区启动海外拓殖", "", 11, "primary")


static func _draw_country_politics_tab(prim: UIPrimitives, theme: UITheme, sim, cid: String, meta: Dictionary, is_player: bool, is_dec: bool, ruler_str: String, body: Rect2) -> void:
	if not is_player:
		var box := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(box, UITheme.BRASS, true)
		prim.text("外国政权结构与意识形态画像", box.position + Vector2(16.0, 24.0), 15, UITheme.BRIGHT, "display")
		prim.text("最高统治与内阁: %s   |   国家体制: %s" % [ruler_str, str(meta.get("government", "传统政体"))], box.position + Vector2(16.0, 48.0), 12, UITheme.BRASS_BRIGHT)
		var rinfo: Dictionary = sim.country_rank_info(cid)
		prim.text("外交等级: %s · 威望 %d · 恶名容忍线评估中" % [str(rinfo.label), int(meta.get("prestige", 0))], box.position + Vector2(16.0, 70.0), 11, UITheme.TEXT)
		var bloc_lbl := _foreign_bloc_label(sim, cid)
		prim.text("地缘势力集团: %s" % bloc_lbl, box.position + Vector2(16.0, 92.0), 11, UITheme.BLUE)
		if not is_dec:
			prim.divider(box.position + Vector2(14.0, 114.0), box.size.x - 28.0, 0.45)
			prim.text("外交政治渗透操作:", box.position + Vector2(16.0, 138.0), 13, UITheme.BRIGHT, "display")
			var m_kind: String = str(sim.ongoing_diplomacy.get(cid, {}).get("kind", ""))
			var exp_w: int = int(sim.expulsions.get(cid, 0))
			var is_riv: bool = cid in sim.rivals
			var has_pb_p: bool = not sim.power_bloc.is_empty()
			var r1_cnt_p: int = 3 if has_pb_p else 2
			var bw := (box.size.x - 32.0 - float(r1_cnt_p - 1) * 12.0) / float(r1_cnt_p)
			var bw_3 := (box.size.x - 56.0) / 3.0
			var imp_lbl := "改善中 ✓" if m_kind == "improve" else ("禁改善 %d周" % exp_w if exp_w > 0 else "改善关系 (15容)")
			prim.button(Rect2(box.position.x + 16.0, box.position.y + 150.0, bw, 32.0), imp_lbl, m_kind == "improve", "diplomatic_action", [cid], "持续外交使命：互信积累约半年 +1，有商约/同盟可加速，上限 +50；再次点击可撤回", "", 10, "primary" if m_kind == "improve" else "secondary")
			prim.button(Rect2(box.position.x + 28.0 + bw, box.position.y + 150.0, bw, 32.0), "扩张经济外交杠杆 (15影)", false, "build_leverage", [cid], "累积外交杠杆 (+25%+)，创造缔约与附庸化筹码", "", 10, "secondary")
			if has_pb_p:
				prim.button(Rect2(box.position.x + 40.0 + bw * 2.0, box.position.y + 150.0, bw, 32.0), "邀入我方势力集团 (20影)", cid in sim.power_bloc.get("members", []), "invite_to_bloc", [cid], "需杠杆>=50或关系>=40", "", 10, "secondary")
			var dmg_lbl := "恶化中 ✓" if m_kind == "damage" else "恶化关系 (10容)"
			prim.button(Rect2(box.position.x + 16.0, box.position.y + 188.0, bw_3, 30.0), dmg_lbl, m_kind == "damage", "damage_relations", [cid], "持续降低关系 (-0.45/天，下限-50)，占10影响力容量", "", 10, "danger" if m_kind == "damage" else "secondary")
			prim.button(Rect2(box.position.x + 28.0 + bw_3, box.position.y + 188.0, bw_3, 30.0), "驱逐外交官 (15影)", exp_w > 0, "expel_diplomats", [cid], "立即关系-20并禁止其5年内向我国改善关系", "", 10, "danger")
			prim.button(Rect2(box.position.x + 40.0 + bw_3 * 2.0, box.position.y + 188.0, bw_3, 30.0), "解除宿敌 ✓" if is_riv else "宣称宿敌 (+15容)", is_riv, "toggle_rival", [cid], "最多同时确立3个宿敌，每个提供+15影响力容量上限", "", 10, "primary" if is_riv else "secondary")
			# 持续外交使命：把每日推进的过程显性化（当前值 / 目标值 / 预计剩余天数）。
			if m_kind == "improve" or m_kind == "damage":
				var mf: Dictionary = sim.ongoing_diplomacy.get(cid, {})
				var cur_f: float = float(mf.get("rel_float", float(sim.relations.get(cid, 0))))
				var target_f: float = 50.0 if m_kind == "improve" else -50.0
				var daily: float = 0.008
				if m_kind == "improve":
					daily = 0.0055
					if cid in sim.trade_pacts:
						daily += 0.0015
					if cid in sim.power_bloc.get("members", []):
						daily += 0.0015
					if cid in sim.alliances:
						daily += 0.002
				var years_left: float = absf(target_f - cur_f) / maxf(0.0001, daily) / 365.0
				var mission_prog: float = clampf((cur_f + 50.0) / 100.0, 0.0, 1.0) if m_kind == "improve" else clampf((50.0 - cur_f) / 100.0, 0.0, 1.0)
				prim.divider(box.position + Vector2(14.0, 228.0), box.size.x - 28.0, 0.4)
				prim.text("持续外交使命 · 每日推进，无需反复下令", box.position + Vector2(16.0, 250.0), 12, UITheme.BRASS_BRIGHT)
				prim.progress_row(Rect2(box.position.x + 16.0, box.position.y + 260.0, box.size.x - 32.0, 26.0),
					("关系改善" if m_kind == "improve" else "关系恶化") + " → 目标 %+.0f" % target_f,
					mission_prog, UITheme.BLUE if m_kind == "improve" else UITheme.RED,
					"当前 %+.0f · 约需 %.1f 年" % [cur_f, years_left])
		return

	# Player domestic political console
	var top := Rect2(body.position.x, body.position.y, body.size.x, 76.0)
	prim.panel(top, UITheme.INSET, UITheme.BRASS_BRIGHT)
	var leg: int = sim.legitimacy()
	if sim.reform != "":
		var rspec: Dictionary = Data.LAWS.get(sim.reform, {})
		prim.text("正在审议法案: 《%s》  |  内阁合法性 %d%% (%s)" % [str(rspec.get("name", sim.reform)), leg, sim.legitimacy_tier()], top.position + Vector2(14.0, 22.0), 13, UITheme.BRIGHT, "display")
		prim.progress_row(Rect2(top.position.x + 14.0, top.position.y + 32.0, top.size.x - 210.0, 28.0), "三阶段议会审议进程", clampf(sim.reform_progress / maxf(1.0, float(rspec.get("weeks", 16))), 0.0, 1.0), UITheme.BRASS_BRIGHT, "%.1f/%d周" % [sim.reform_progress, int(rspec.get("weeks", 16))])
	else:
		prim.text("议会空闲 · 内阁合法性 %d%% (%s)  |  执法机构 %d 项在编" % [leg, sim.legitimacy_tier(), sim.institution_levels.size()], top.position + Vector2(14.0, 24.0), 13, UITheme.BRIGHT, "display")
		prim.text("可前往完整议会改革面板发起新法案、制定宪法修正或延揽历史煽动者。", top.position + Vector2(14.0, 48.0), 11, UITheme.MUTED)
	prim.button(Rect2(top.end.x - 182.0, top.position.y + 20.0, 168.0, 32.0), "打开完整议会厅 →", false, "open_drawer_tab", ["politics"], "跳转政治总署管理全部法案与机构", "", 11, "primary")

	var ig_top := top.end.y + 10.0
	var row_h := 38.0
	var row_gap := 5.0
	for i in range(mini(Data.GROUPS.size(), 7)):
		var g: Dictionary = Data.GROUPS[i]
		var gn: String = str(g.name)
		var ry := ig_top + float(i) * (row_h + row_gap)
		if ry + row_h > body.end.y:
			break
		var in_gov: bool = gn in sim.government_igs
		var card := Rect2(body.position.x, ry, body.size.x, row_h)
		prim.panel(card, UITheme.CARD, UITheme.GREEN if in_gov else UITheme.LINE)
		var cl: float = float(sim.effective_group_clout(gn))
		var ap := int(sim.group_approval.get(gn, 0))
		var st_m := int(sim.ig_stance.get(gn, 0))
		var st_lbl := " [扶持]" if st_m > 0 else (" [打压]" if st_m < 0 else "")
		prim.text("%s%s · 权势 %.1f%% · 好感 %+d" % [gn, st_lbl, cl, ap], card.position + Vector2(12.0, 23.0), 12, UITheme.BRIGHT if in_gov else UITheme.TEXT)
		prim.button(Rect2(card.end.x - 284.0, ry + 6.0, 88.0, 26.0), "移出内阁" if in_gov else "纳入执政", in_gov, "toggle_gov_ig", [gn], "调整执政联盟成员改变政府合法性", "", 10, "default" if in_gov else "secondary")
		prim.button(Rect2(card.end.x - 190.0, ry + 6.0, 88.0, 26.0), "扶持声势", st_m > 0, "bolster_ig", [gn, 1], "耗20权威扶持该利益集团政治权势", "", 10, "primary" if st_m > 0 else "secondary")
		prim.button(Rect2(card.end.x - 96.0, ry + 6.0, 84.0, 26.0), "打压异议", st_m < 0, "bolster_ig", [gn, -1], "耗20权威遏制该利益集团影响力", "", 10, "danger" if st_m < 0 else "secondary")


static func _draw_country_diplomacy_tab(main, prim: UIPrimitives, theme: UITheme, sim, cid: String, meta: Dictionary, is_player: bool, is_dec: bool, regs: Array[Dictionary], suz: String, body: Rect2) -> void:
	if is_player:
		var has_play: bool = not sim.conflict.state.is_empty()
		var card := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(card, UITheme.RED if has_play else UITheme.BRASS, true)
		if has_play:
			var tgt := str(sim.conflict.state.get("target", ""))
			prim.text("当前外交博弈 / 战争进程：对阵 %s" % sim.country_name(tgt), card.position + Vector2(16.0, 24.0), 15, UITheme.BRIGHT, "display")
			prim.text("首要目标（已锁定）: %s · 共 %d 项 · 我方支持 %.0f%% / 敌方 %.0f%%" % [str(Data.WARGOALS.get(sim.play_wargoal, {}).get("name", sim.play_wargoal)), sim.play_wargoals.size(), float(sim.conflict.state.get("own_support", 100.0)), float(sim.conflict.state.get("enemy_support", 100.0))], card.position + Vector2(16.0, 48.0), 11, UITheme.BRASS_BRIGHT)
			prim.button(Rect2(card.position.x + 16.0, card.position.y + 74.0, 230.0, 32.0), "战争目标清单 (%d) ▸" % sim.play_wargoals.size(), false, "open_play_goals", [], "追加 / 撤销割地、赔款、附庸、开放市场、外交承认等战争目标", "scales", 11, "primary")
		else:
			var pb: Dictionary = sim.prestige_breakdown
			var rk: Dictionary = sim.country_rank_info()
			prim.text("本国外交与威望总览 · %s · 威望 %d · 恶名 %.1f" % [str(rk.get("label", "")), sim.prestige, sim.infamy], card.position + Vector2(16.0, 24.0), 15, UITheme.BRIGHT, "display")
			var bloc_name: String = str(sim.power_bloc.get("name", "尚未组建"))
			var sub_cnt: int = sim.subject_ids().size()
			prim.text("影响力 %.0f (总容量 %.0f - 维持 %.0f = 净余 %+.0f)  |  宿敌 %d/3  |  现行外使 %d 项" % [sim.influence, sim.influence_capacity, sim.influence_upkeep, sim.influence_net, sim.rivals.size(), sim.ongoing_diplomacy.size()], card.position + Vector2(16.0, 50.0), 12, UITheme.TEXT)
			prim.text("威望构成: GDP %.0f · 军力 %.0f · 商品产冠 %.0f · 附庸 %.0f · 政体科技 %.0f · 奇观艺术 %.0f · 集团 %.0f" % [float(pb.get("gdp", 0.0)), float(pb.get("military", 0.0)), float(pb.get("producers", 0.0)), float(pb.get("subjects", 0.0)), float(pb.get("tier_tech", 0.0)), float(pb.get("monuments_arts", 0.0)), float(pb.get("bloc", 0.0))], card.position + Vector2(16.0, 74.0), 11, UITheme.BRASS_BRIGHT)
			prim.text("主导势力集团: %s  |  直辖附庸 %d 国  |  商约 %d  |  军盟 %d" % [bloc_name, sub_cnt, sim.trade_pacts.size(), sim.alliances.size()], card.position + Vector2(16.0, 96.0), 11, UITheme.MUTED)
			var m_y := card.position.y + 122.0
			for m_cid in sim.ongoing_diplomacy:
				if m_y > card.end.y - 54.0:
					break
				var mk: String = str(sim.ongoing_diplomacy[m_cid].get("kind", "improve"))
				var m_rel: int = int(sim.relations.get(m_cid, 0))
				var md: Dictionary = sim.ongoing_diplomacy[m_cid]
				var mcur: float = float(md.get("rel_float", float(m_rel)))
				var mtgt: float = 50.0 if mk == "improve" else -50.0
				var mdaily: float = 0.008
				if mk == "improve":
					mdaily = 0.0055
					if str(m_cid) in sim.trade_pacts:
						mdaily += 0.0015
					if str(m_cid) in sim.power_bloc.get("members", []):
						mdaily += 0.0015
					if str(m_cid) in sim.alliances:
						mdaily += 0.002
				var myears: float = absf(mtgt - mcur) / maxf(0.0001, mdaily) / 365.0
				prim.text("• %s：%s → %+.0f，当前 %+.0f，约需 %.1f 年" % [sim.country_name(str(m_cid)), "持续改善" if mk == "improve" else "持续恶化", mtgt, mcur, myears], Vector2(card.position.x + 20.0, m_y), 11, UITheme.GREEN if mk == "improve" else UITheme.RED)
				prim.button(Rect2(card.end.x - 108.0, m_y - 14.0, 88.0, 22.0), "撤回使节", false, "diplomatic_action" if mk == "improve" else "damage_relations", [str(m_cid)], "停止此项持续外交行动并释放容量", "", 10, "secondary")
				m_y += 26.0
		prim.button(Rect2(card.position.x + 16.0, card.end.y - 42.0, 220.0, 30.0), "前往完整外交总署 →", false, "open_drawer_tab", ["diplomacy"], "展开万国列强与势力集团详表", "", 11, "secondary")
		return

	if is_dec:
		var box := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(box, UITheme.BRASS, true)
		prim.text("松散部落政体 · 殖民开拓法则", box.position + Vector2(16.0, 26.0), 15, UITheme.BRIGHT, "display")
		prim.text("%s 属于未建制部落社会，无法签订主权商约、同盟或资本投资协议。" % str(meta.get("name", cid)), box.position + Vector2(16.0, 52.0), 12, UITheme.TEXT)
		prim.text("请切换至【下辖州域】挑选其沿海或邻接地区启动殖民远征（需《殖民》相关法案与抗疟技术）。", box.position + Vector2(16.0, 74.0), 11, UITheme.MUTED)
		prim.button(Rect2(box.position.x + 16.0, box.position.y + 102.0, 200.0, 32.0), "选择拓殖地区 →", false, "set_modal_country_tab", ["states"], "浏览该部落各块地盘并派遣拓殖队", "", 11, "primary")
		return

	var target_reg: String = str(meta.get("default_region", ""))
	if sim.owners.get(target_reg, "") != cid and not regs.is_empty():
		target_reg = str(regs[0].id)
	var target_rname: String = str(sim.regions_meta.get(target_reg, {}).get("name", target_reg))
	var bloc_mems: Array = sim.power_bloc.get("members", [])
	var is_sub: bool = (cid in sim.subject_ids())

	# 4 Categorized diplomatic operation panels cleanly arranged in 2x2 grid or 3 rows
	var sec1_btns: Array = [
		{"lbl": "改善关系 (+15)", "act": "diplomatic_action", "args": [cid], "on": false, "var": "secondary", "tip": "占用 15 点外交影响力容量，每日改善双边关系（不消耗储备，可撤回）"},
		{"lbl": "注入外交杠杆", "act": "build_leverage", "args": [cid], "on": false, "var": "secondary", "tip": "耗15影响力提升对该国外交杠杆+25%"},
	]
	if not sim.power_bloc.is_empty():
		sec1_btns.append({"lbl": "成员 ✓" if (cid in bloc_mems) else "纳入势力集团", "act": "invite_to_bloc", "args": [cid], "on": cid in bloc_mems, "var": "default" if (cid in bloc_mems) else "secondary", "tip": "邀入我方势力集团"})
	sec1_btns.append({"lbl": "宣称博弈(%s)" % theme.ellipsis(target_rname, 64.0, 10, "body"), "act": "modal_begin_play", "args": [cid, target_reg], "on": false, "var": "primary", "tip": "耗时局与30影响力围绕%s发动外交博弈" % target_rname})
	var sections: Array = [
		{
			"title": "一、外交通商关系与博弈遏制",
			"col": UITheme.BRASS,
			"btns": sec1_btns,
		},
		{
			"title": "二、双边条约工作台与单边制裁",
			"col": UITheme.BLUE,
			"btns": [
				{"lbl": "起草联合条约", "act": "open_treaty_workbench", "args": [cid], "on": false, "var": "primary", "tip": "前往外交条约工作台签署通商、投资权、口岸、同盟、保障独立、每周拨款等双边条约"},
				{"lbl": "解除禁运" if (cid in sim.embargoes) else "实施贸易禁运", "act": "sign_treaty", "args": [cid, "embargo"], "on": cid in sim.embargoes, "var": "danger" if (cid in sim.embargoes) else "secondary", "tip": Data.DIPLO_PACTS.embargo.desc},
			]
		},
	]
	if is_sub:
		var tier_i: int = DiplomacyEngine.subject_tier(sim, cid)
		var ld_i: float = float(sim.subject_liberty_desire.get(cid, 35.0))
		var sub_btns: Array = [
			{"lbl": "- 放宽自治层级", "act": "change_autonomy", "args": [cid, -1], "on": false, "var": "secondary", "tip": "下降附庸等级以安抚关系"},
			{"lbl": "+ 加强宗主集权", "act": "change_autonomy", "args": [cid, 1], "on": false, "var": "secondary", "tip": "提高隶属等级并收紧税贡整合"},
		]
		if tier_i >= 3 and ld_i <= 25.0:
			sub_btns.append({"lbl": "和平兼并吞并", "act": "annex_subject", "args": [cid], "on": false, "var": "primary", "tip": "附属国独立倾向<=25且关系>=40时兼并"})
		sections.append({
			"title": "四、宗主治权调控（%s · 独立倾向 %.0f）" % [sim.subject_type_name(cid), ld_i],
			"col": UITheme.RED if ld_i > 50.0 else UITheme.BRASS_BRIGHT,
			"btns": sub_btns,
		})

	var sy := body.position.y
	var row_h := 74.0 if sections.size() >= 4 else 88.0
	for sec in sections:
		var scard := Rect2(body.position.x, sy, body.size.x, row_h)
		prim.glass_card(scard, sec.col, true)
		prim.text(str(sec.title), scard.position + Vector2(14.0, 21.0), 12, UITheme.BRIGHT, "display")
		var btns: Array = sec.btns
		var bw := (scard.size.x - 28.0 - float(btns.size() - 1) * 8.0) / float(btns.size())
		var bx := scard.position.x + 14.0
		var bh := row_h - 36.0
		for b in btns:
			prim.button(Rect2(bx, scard.position.y + 30.0, bw, minf(34.0, bh)), str(b.lbl), bool(b.on), str(b.act), b.args, str(b.tip), "", 11, str(b.var))
			bx += bw + 8.0
		sy += row_h + 8.0


static func _draw_country_states_tab(main, prim: UIPrimitives, theme: UITheme, sim, cid: String, is_player: bool, is_dec: bool, regs: Array[Dictionary], body: Rect2) -> void:
	if regs.is_empty():
		var ebox := Rect2(body.position.x, body.position.y, body.size.x, 80.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("该国家当前无可浏览直辖州域。", ebox, 12, UITheme.MUTED)
		return
	var vis_rows := clampi(int((body.size.y - 34.0) / 72.0), 3, 5)
	var total_rows := regs.size()
	var start_row := clampi(int(main.modal_list_page), 0, maxi(0, total_rows - vis_rows))
	main.modal_list_page = start_row
	var ry := body.position.y
	for i in range(start_row, mini(start_row + vis_rows, regs.size())):
		var item: Dictionary = regs[i]
		var rid: String = str(item.id)
		var rmeta: Dictionary = item.meta
		var b_map: Dictionary = sim.buildings.get(rid, sim.foreign_investments.get(rid, {}))
		var b_sum := 0
		for bk in b_map:
			b_sum += int(b_map[bk])
		var res_s: String = str(rmeta.get("resource", "普通"))
		var card := Rect2(body.position.x, ry, body.size.x, 66.0)
		prim.panel(card, UITheme.CARD, UITheme.LINE)
		prim.text(str(rmeta.get("name", rid)), card.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display", true)
		var col_pct_str := " · 殖民进度 %.0f%%" % float(sim.colonies[rid]) if sim.colonies.has(rid) else ""
		prim.text("人口 %.2fM · 资源 %s · 在册建筑 %d 级%s" % [float(item.pop), res_s, b_sum, col_pct_str], card.position + Vector2(14.0, 44.0), 11, UITheme.MUTED)

		var bx_end := card.end.x - 10.0
		prim.button(Rect2(bx_end - 88.0, ry + 17.0, 88.0, 30.0), "州详情概览", false, "inspect_state", [rid], "打开此州的产业、15阶层人口与政令概览", "", 11, "primary")
		prim.button(Rect2(bx_end - 172.0, ry + 17.0, 78.0, 30.0), "镜头聚焦", false, "focus_selected_region", [rid, true], "缩放镜头至该州位置", "", 10, "secondary")
		if is_player:
			prim.button(Rect2(bx_end - 252.0, ry + 17.0, 74.0, 30.0), "+工坊", false, "modal_build", [rid, "textile"], "立即于该州新建纺织工坊", "", 10, "secondary")
		elif is_dec:
			var in_col: bool = sim.colonies.has(rid)
			prim.button(Rect2(bx_end - 260.0, ry + 17.0, 82.0, 30.0), "撤回拓殖" if in_col else "殖民开拓", in_col, "abandon_colony" if in_col else "start_colony", [rid], "在此地启动或撤回海外殖民据点", "", 10, "danger" if in_col else "primary")
		else:
			var fdi_ok_s: bool = (cid in sim.investment_rights) or (cid in sim.power_bloc.get("members", [])) or (sim.suzerain_id(cid) == sim.player) or ("foreign_investment" in sim.power_bloc.get("principles", []))
			if fdi_ok_s:
				prim.button(Rect2(bx_end - 260.0, ry + 17.0, 82.0, 30.0), "直投铁路", false, "modal_foreign_invest", [cid, rid, "rail"], "向此州境外直投铁路", "", 10, "secondary")
				prim.button(Rect2(bx_end - 344.0, ry + 17.0, 78.0, 30.0), "领土博弈", false, "modal_begin_play", [cid, rid], "以夺取/开放此州为由发动外交博弈", "", 10, "danger")
			else:
				prim.button(Rect2(bx_end - 256.0, ry + 17.0, 78.0, 30.0), "领土博弈", false, "modal_begin_play", [cid, rid], "以夺取/开放此州为由发动外交博弈", "", 10, "danger")
		ry += 72.0
	if total_rows > vis_rows:
		main.modal_list_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, body.end.y - 24.0, body.size.x, 22.0), start_row, vis_rows, total_rows, "set_modal_list_page", body.position.y, regs.size(), 1)


static func _draw_country_military_tab(prim: UIPrimitives, _theme: UITheme, sim, cid: String, meta: Dictionary, is_player: bool, is_dec: bool, regs: Array[Dictionary], body: Rect2) -> void:
	var my_army: int = int(sim.army)
	var my_navy: int = int(sim.navy)
	var t_army: int = my_army if is_player else int(meta.get("army", 0))
	var t_navy: int = my_navy if is_player else int(meta.get("navy", 0))
	var top := Rect2(body.position.x, body.position.y, body.size.x, 78.0)
	prim.panel(top, UITheme.INSET, UITheme.LINE)
	prim.text("国防武装力量投射对比", top.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
	prim.progress_row(Rect2(top.position.x + 14.0, top.position.y + 34.0, (top.size.x - 40.0) * 0.5, 30.0), "陆军常备师团 (我 %d vs %d)" % [my_army, t_army], clampf(float(t_army) / maxf(1.0, float(my_army + t_army)), 0.05, 0.95), UITheme.BRASS_BRIGHT, "%d 营" % t_army)
	prim.progress_row(Rect2(top.position.x + 26.0 + (top.size.x - 40.0) * 0.5, top.position.y + 34.0, (top.size.x - 40.0) * 0.5, 30.0), "海军主力舰队 (我 %d vs %d)" % [my_navy, t_navy], clampf(float(t_navy) / maxf(1.0, float(my_navy + t_navy)), 0.05, 0.95), UITheme.BLUE, "%d 艘" % t_navy)

	var detail := Rect2(body.position.x, top.end.y + 10.0, body.size.x, body.end.y - top.end.y - 10.0)
	prim.glass_card(detail, UITheme.RED if not is_player else UITheme.BRASS, true)
	if is_player:
		prim.text("本国在役军团与远洋舰队摘要 (%d支陆军 / %d支舰队)" % [sim.armies.size(), sim.fleets.size()], detail.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var ay := detail.position.y + 42.0
		for a in sim.armies:
			if ay + 30.0 > detail.end.y - 44.0:
				break
			var rnm: String = str(sim.regions_meta.get(str(a.get("state", "")), {}).get("name", a.get("state", "")))
			var stats: Dictionary = MilitaryEngine.army_combat_stats(sim, a)
			prim.panel(Rect2(detail.position.x + 14.0, ay, detail.size.x - 28.0, 28.0), UITheme.INSET, UITheme.LINE)
			prim.text("%s · 驻地: %s · 规模 %d 营 · 姿态: %s" % [str(a.get("name", "军团")), rnm, int(stats.battalions), str(a.get("posture", "advance"))], Vector2(detail.position.x + 22.0, ay + 19.0), 11, UITheme.TEXT)
			ay += 33.0
		prim.button(Rect2(detail.position.x + 14.0, detail.end.y - 38.0, 220.0, 28.0), "前往军事总署调度军团 →", false, "open_drawer_tab", ["military"], "打开陆海战区、征召名将与兵力扩编", "", 11, "primary")
	else:
		prim.text("战区安全评估与联军协防预警", detail.position + Vector2(14.0, 22.0), 14, UITheme.BRIGHT, "display")
		var truce_s := "休战期剩余 %d 周" % int(sim.truces[cid]) if sim.truces.has(cid) else "无休战限制"
		var ratio_s := "压倒性领先" if (my_army + my_navy) > (t_army + t_navy) * 1.5 else ("势均力敌" if (my_army + my_navy) > (t_army + t_navy) * 0.7 else "敌军优势")
		prim.text("军力评估: %s   |   条约状态: %s" % [ratio_s, truce_s], detail.position + Vector2(14.0, 48.0), 12, UITheme.BRASS_BRIGHT)
		var suz_warn := "警告：该国为 %s 的附属领，宣战可能引宗主国介入。" % sim.country_name(sim.suzerain_id(cid)) if sim.suzerain_id(cid) != "" else "独立作战评估：需留意目标国周边强权是否护约介入。"
		prim.text(suz_warn, detail.position + Vector2(14.0, 72.0), 11, UITheme.TEXT)
		if not is_dec and not regs.is_empty():
			var tr := str(regs[0].id)
			prim.button(Rect2(detail.position.x + 14.0, detail.end.y - 40.0, 240.0, 30.0), "就 %s 发动外交博弈" % str(regs[0].meta.get("name", tr)), false, "modal_begin_play", [cid, tr], "耗30影响力点燃地区危机并要求割让或赔款", "", 11, "danger")


static func draw_state_modal(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var rid: String = str(main.inspected_region)
	if rid == "" or not sim.regions_meta.has(rid):
		rid = sim.capital_region()
	# 首都回退后仍可能失效（首都本就是分裂子区等）：二次校验失败则直接放弃渲染，
	# 与国家弹窗的 regs[0] 回退策略一致，避免空名/空归属的面板。
	if rid == "" or not sim.regions_meta.has(rid):
		return
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var owner_cid: String = str(sim.owners.get(rid, sim.player))
	var ometa: Dictionary = sim.countries.get(owner_cid, {})
	var is_owned: bool = (owner_cid == sim.player)
	var is_dec: bool = sim.is_decentralized(owner_cid)
	var rname: String = str(rmeta.get("name", rid))
	var rect := _modal_frame(prim, view, 1050.0, 742.0, "州详情概览 · %s" % rname, "factory")

	var rp: Dictionary = sim.region_pops.get(rid, {})
	var pop_m: float = float(rp.get("pop_m", rmeta.get("population", 0.1)))
	var st_gdp: float = float(sim.region_gdp_value(rid))
	var mapi_pct: int = int(round(float(sim.market_access.get(rid, sim.mapi_score)) * 100.0))
	var res_s: String = str(rmeta.get("resource", "普通"))
	var dev: float = float(sim.region_devastation.get(rid, 0.0))

	# State Header Strip
	var hdr := Rect2(rect.position.x + 18.0, rect.position.y + 48.0, rect.size.x - 36.0, 96.0)
	prim.panel(hdr, UITheme.INSET, UITheme.BRASS if is_owned else UITheme.LINE)
	Flags.draw_flag(prim.host, owner_cid, Rect2(hdr.position.x + 12.0, hdr.position.y + 17.0, 64.0, 42.0), ometa)
	var status_s := "建制核心州" if bool(rmeta.get("incorporated", true)) else "未建制属地"
	if sim.colonies.has(rid):
		status_s = "我方殖民拓殖中 (%.0f%%)" % float(sim.colonies[rid])
	var dev_s := " · 战毁 %.0f%%" % dev if dev > 0.5 else ""
	prim.text("%s · 特色资源: %s · %s%s" % [rname, res_s, status_s, dev_s], hdr.position + Vector2(88.0, 25.0), 17, UITheme.BRIGHT, "display", true)
	var sol_s: float = float(rp.get("sol", ometa.get("sol", 8.5)))
	var lit_s: float = float(rp.get("lit", ometa.get("literacy", 0.25)))
	if lit_s <= 1.0:
		lit_s *= 100.0
	prim.text("人口 %.2fM · 州产值 %s · 市场通达率 %d%% · 生活水平 %.1f · 识字 %.1f%%" % [pop_m, UITheme.money(st_gdp), mapi_pct, sol_s, lit_s], hdr.position + Vector2(88.0, 48.0), 12, UITheme.TEXT)
	var dep_summary: String = _state_deposits_summary(sim, rid, rmeta)
	var home_txt: String = sim.region_homelands_text(rid, 3)
	prim.text(theme.ellipsis("所属: %s · 文化本土: ★%s · %s" % [sim.country_name(owner_cid), home_txt, dep_summary], hdr.size.x - 304.0, 12, "body"), hdr.position + Vector2(88.0, 66.0), 12, UITheme.BRASS_BRIGHT)
	var trait_ids: Array = Data.region_state_traits(rmeta, rid)
	var tx_t: float = hdr.position.x + 88.0
	for tr_id in trait_ids:
		var tspec: Dictionary = Data.STATE_TRAITS.get(str(tr_id), {})
		if tspec.is_empty():
			continue
		var tname: String = str(tspec.get("name", tr_id))
		var tw: float = theme.measure(tname, 10, "body") + 14.0
		if tx_t + tw > hdr.end.x - 14.0:
			break
		var mods: Dictionary = tspec.get("mods", {})
		var m_parts: Array[String] = []
		for mk in mods:
			var mv: float = float(mods[mk])
			m_parts.append("%s %+.0f%%" % [str(mk), mv if str(mk) == "infra" else mv * 100.0])
		var tr_tip := "【%s】%s\n加成：%s" % [tname, str(tspec.get("desc", "")), " · ".join(m_parts) if not m_parts.is_empty() else "地理优势"]
		var badge_r := Rect2(tx_t, hdr.position.y + 73.0, tw, 18.0)
		var t_pos: bool = bool(tspec.get("positive", true))
		prim.register_button(badge_r, "noop", [], tr_tip)
		TabHelpers.draw_badge(prim, badge_r.position, tname, UITheme.GREEN if t_pos else UITheme.AMBER, true, 10)
		tx_t += tw + 6.0

	prim.button(Rect2(hdr.end.x - 204.0, hdr.position.y + 10.0, 192.0, 27.0), "国家概览: %s →" % theme.ellipsis(sim.country_name(owner_cid), 92.0, 12, "body"), false, "inspect_country", [owner_cid], "切至该州所属主权国家完整概览窗口", "", 12, "primary")
	prim.button(Rect2(hdr.end.x - 204.0, hdr.position.y + 43.0, 192.0, 25.0), "聚焦州镜头", false, "focus_selected_region", [rid, true], "将相机对准该州核心并关闭窗口", "", 12, "secondary")

	var tabs := [
		{"id": "buildings", "lbl": "产业·生产方式", "tip": "查看本州建筑等级、公私股权、切换生产方式或直投建造"},
		{"id": "pops", "lbl": "15阶层人口·文化", "tip": "分析各职业人口占比、文化宗教成分与激进效忠派"},
		{"id": "market", "lbl": "地方市场物价", "tip": "对比国家世价与受通达度影响的地方市场价格"},
		{"id": "actions", "lbl": "政令·拓殖与外交", "tip": "颁布8类州政令、派遣殖民拓殖或就本州发起外交博弈"},
	]
	var body_y := _draw_subtabs(prim, rect, hdr.end.y + 8.0, tabs, str(main.modal_state_tab), "set_modal_state_tab")
	var body := Rect2(rect.position.x + 18.0, body_y, rect.size.x - 36.0, rect.end.y - body_y - 14.0)

	# 点击某座建筑后切换到独立详情页（生产方式、投入产出、工资、运营操作）。
	if str(main.modal_state_tab) == "buildings" and str(main.modal_state_detail_bid) != "":
		_draw_state_building_detail(main, prim, theme, sim, rid, rmeta, str(main.modal_state_detail_bid), body)
		return

	match str(main.modal_state_tab):
		"buildings":
			_draw_state_buildings_tab(main, prim, theme, sim, rid, rmeta, owner_cid, is_owned, is_dec, body)
		"pops":
			_draw_state_pops_tab(main, prim, theme, sim, rid, rmeta, owner_cid, rp, body)
		"market":
			_draw_state_market_tab(main, prim, theme, sim, rid, rmeta, body)
		"actions":
			_draw_state_actions_tab(prim, theme, sim, rid, rmeta, owner_cid, is_owned, is_dec, body)


static func _state_deposits_summary(sim, rid: String, rmeta: Dictionary) -> String:
	var res_dict: Dictionary = rmeta.get("resources", {})
	var parts: Array[String] = []
	var order := ["gold", "silver", "oil", "rubber", "coal", "iron", "copper", "sulfur_mine", "lead_mine", "logging", "fishing", "whaling"]
	for key in order:
		# 显示有效上限（含勘探发现/技术加成/品位衰减），与建造门槛一致；
		# 原先显示原始储量会与实际可建上限打架。
		var cap: int = sim.effective_deposit_cap(rid, key)
		if cap > 0:
			parts.append("%s %d/%d" % [sim.deposit_display_name(key), sim.used_deposit_levels(rid, key), cap])
		if parts.size() >= 4:
			break
	var arable_cap: int = int(rmeta.get("arable_land", 25))
	parts.append("耕地 %d/%d" % [sim.used_arable_levels(rid), arable_cap])
	return " · ".join(parts)


static func _draw_state_buildings_tab(main, prim: UIPrimitives, theme: UITheme, sim, rid: String, rmeta: Dictionary, owner_cid: String, is_owned: bool, is_dec: bool, body: Rect2) -> void:
	if is_dec:
		var box := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(box, UITheme.BRASS, true)
		prim.text("未建制热带/边疆自然产区 · %s" % str(rmeta.get("resource", "荒野")), box.position + Vector2(16.0, 26.0), 15, UITheme.BRIGHT, "display")
		prim.text("该地区尚未建立近代国家工商体系，人口主要从事游牧与传统生计采集。", box.position + Vector2(16.0, 52.0), 12, UITheme.TEXT)
		prim.button(Rect2(box.position.x + 16.0, box.position.y + 82.0, 220.0, 32.0), "前往殖民远征控制台 →", false, "set_modal_state_tab", ["actions"], "查看疟疾等级并启动拓殖", "", 11, "primary")
		return

	if not is_owned:
		_draw_foreign_state_buildings(prim, theme, sim, rid, owner_cid, body)
		return

	var blds: Dictionary = sim.buildings.get(rid, {})
	var privs: Dictionary = sim.private_levels.get(rid, {})
	var pms: Dictionary = sim.production_methods.get(rid, {})
	var res_name: String = str(rmeta.get("resource", ""))

	# Count built buildings and filter candidate keys
	var built_cnt := 0
	var queued_total := 0
	var all_candidates: Array[String] = []
	for bid_k in Data.BUILDINGS:
		var bid := str(bid_k)
		if bid == "monument_canal":
			continue
		var spec_chk: Dictionary = Data.BUILDINGS[bid]
		var u_st := str(spec_chk.get("unique_state", ""))
		if u_st != "" and u_st != rid:
			continue
		var lv := int(blds.get(bid, 0))
		var qv := int(sim.queued_building_count(rid, bid))
		var req_t_chk: String = str(spec_chk.get("tech", ""))
		if req_t_chk != "" and not (req_t_chk in sim.completed_tech) and lv <= 0 and qv <= 0:
			continue
		if not Data.wonder_eligible(sim, bid, spec_chk, lv, qv):
			continue
		# 本地不产该资源 / 没有可耕地时，这类建筑根本不可建，直接从列表隐藏；
		# 已建成或已在建的仍保留，便于管理与拆除。
		var cap_chk: Dictionary = _building_capacity_state(sim, rid, rmeta, bid)
		if bool(cap_chk.has_cap) and lv <= 0 and qv <= 0 and (int(cap_chk.max) <= 0 or bool(cap_chk.full)):
			continue
		if lv > 0:
			built_cnt += 1
		queued_total += qv
		all_candidates.append(bid)

	# Top symbolic filter pills + State resource slot chips
	var cur_filter: String = str(main.modal_state_bld_filter)
	var f_defs := [
		{"id": "all", "lbl": "全部", "ic": "factory"},
		{"id": "built", "lbl": "在役(%d)" % built_cnt, "ic": "hammer"},
		{"id": "农业", "lbl": "农林", "ic": "wheat"},
		{"id": "工业", "lbl": "工矿", "ic": "mine"},
		{"id": "基建", "lbl": "基建", "ic": "rail"},
	]
	var fx := body.position.x
	var fy := body.position.y
	for fd in f_defs:
		var fid: String = str(fd.id)
		var fw := 74.0 if fid == "built" else 64.0
		var is_f := (cur_filter == fid)
		prim.button(Rect2(fx, fy, fw, 26.0), str(fd.lbl), is_f, "set_modal_state_bld_filter", [fid], "筛选州建筑分类", str(fd.ic), 10, "default" if is_f else "secondary")
		fx += fw + 5.0

	_draw_state_capacity_chips(prim, theme, sim, rid, rmeta, Rect2(fx + 6.0, fy, body.end.x - fx - 112.0, 26.0), queued_total)
	if str(sim.owners.get(rid, "")) == sim.player:
		prim.button(Rect2(body.end.x - 100.0, fy, 94.0, 26.0), "地质勘探", false, "prospect_region", [rid], "耗资 £8,000 与 5 权威，在本州探明新的可采储量；已探明矿藏也可加深", "", 9, "secondary")

	# Filter and sort: built / queued first (desc by level), then unlocked & buildable, then locked, then zero-deposit
	var ordered: Array[String] = []
	for bid in all_candidates:
		var spec: Dictionary = Data.BUILDINGS[bid]
		var grp: String = str(spec.get("group", ""))
		var lv := int(blds.get(bid, 0))
		var qv := int(sim.queued_building_count(rid, bid))
		var keep := false
		match cur_filter:
			"all": keep = true
			"built": keep = (lv > 0 or qv > 0)
			"基建": keep = (grp == "基建" or grp == "奇观")
			_: keep = (grp == cur_filter)
		if keep:
			ordered.append(bid)

	var prio: Dictionary = {}
	for bid in ordered:
		var spec: Dictionary = Data.BUILDINGS[bid]
		var lv := int(blds.get(bid, 0))
		var qv := int(sim.queued_building_count(rid, bid))
		var cap_st := _building_capacity_state(sim, rid, rmeta, bid)
		var req_t := str(spec.get("tech", ""))
		var is_locked: bool = req_t != "" and not (req_t in sim.completed_tech)
		var score := 0
		if lv > 0 or qv > 0:
			score = 10000 + lv * 20 + qv * 5
		elif not is_locked and not bool(cap_st.full):
			score = 5000 + (200 if Data.has_resource_affinity(res_name, bid) else 0)
		elif not bool(cap_st.full):
			score = 2000
		else:
			score = 100
		prio[bid] = score
	ordered.sort_custom(func(a: String, b: String) -> bool:
		var sa: int = int(prio.get(a, 0))
		var sb: int = int(prio.get(b, 0))
		if sa != sb:
			return sa > sb
		return a < b
	)

	# Victoria 3 style direct-action Building Card Grid (no forced sub-page nesting!)
	var grid_y := fy + 34.0
	var pager_h := 24.0
	var avail_h := body.end.y - grid_y - pager_h
	if ordered.is_empty():
		var empty_box := Rect2(body.position.x, grid_y, body.size.x, avail_h)
		prim.panel(empty_box, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前筛选条件下该州暂无建筑（可切换『全部』直接扩建）", empty_box, 13, UITheme.MUTED)
		main.modal_buildings_page = 0
		return

	var cols := 3 if body.size.x >= 840.0 else 2
	var gap_x := 8.0
	var gap_y := 8.0
	var target_h := 118.0
	var rows := clampi(int((avail_h + gap_y) / (target_h + gap_y)), 2, 4)
	var col_w := (body.size.x - gap_x * float(cols - 1)) / float(cols)
	var row_h := clampf((avail_h - gap_y * float(rows - 1)) / float(rows), 108.0, 132.0)
	var total_rows := maxi(1, ceili(float(ordered.size()) / float(cols)))
	var start_row := clampi(main.modal_buildings_page, 0, maxi(0, total_rows - rows))
	var start_idx := start_row * cols
	var end_idx := mini((start_row + rows) * cols, ordered.size())
	for i in range(start_idx, end_idx):
		var local_i := i - start_idx
		var col_i := local_i % cols
		var row_i := int(local_i / cols)
		var cell := Rect2(body.position.x + float(col_i) * (col_w + gap_x), grid_y + float(row_i) * (row_h + gap_y), col_w, row_h)
		_draw_state_building_card(prim, theme, sim, rid, rmeta, res_name, ordered[i], blds, privs, pms, cell)
	var foot_rect := Rect2(body.position.x, body.end.y - pager_h + 2.0, body.size.x, 22.0)
	if total_rows > rows:
		main.modal_buildings_page = TabHelpers.draw_scroll_footer(prim, foot_rect, start_row, rows, total_rows, "set_modal_buildings_page", grid_y, ordered.size(), cols)
	else:
		main.modal_buildings_page = 0
		prim.text("共 %d 项产业 · Shift+点[+] 排建5级 · 点击查看明细" % ordered.size(), Vector2(body.position.x + 4.0, foot_rect.position.y + 16.0), 10, UITheme.MUTED)


# 建筑详情子页：生产方式切换 + 投入产出 + 工资 + 运营数据 + 建造操作，全部集中在这一页。
static func _draw_state_building_detail(main, prim: UIPrimitives, theme: UITheme, sim, rid: String, rmeta: Dictionary, bid: String, body: Rect2) -> void:
	if not Data.BUILDINGS.has(bid):
		return
	var spec: Dictionary = Data.BUILDINGS[bid]
	var blds: Dictionary = sim.buildings.get(rid, {})
	var privs: Dictionary = sim.private_levels.get(rid, {})
	var pms: Dictionary = sim.production_methods.get(rid, {})
	var lvl: int = int(blds.get(bid, 0))
	var plvl: int = int(privs.get(bid, 0))
	var queued: int = int(sim.queued_building_count(rid, bid))
	var pm_cur: String = str(pms.get(bid, "basic"))
	var pm_info: Dictionary = Data.sector_pm_info(bid, pm_cur)
	var out_mult: float = float(pm_info.get("out_mult", 1.0))
	var in_mult: float = float(pm_info.get("in_mult", 1.0))
	var req_tech: String = str(spec.get("tech", ""))
	var locked: bool = req_tech != "" and not (req_tech in sim.completed_tech)
	var cap_st: Dictionary = _building_capacity_state(sim, rid, rmeta, bid)
	var prof_v: float = float(sim.building_profits.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
	var eff_v: float = float(sim.building_efficiencies.get(rid, {}).get(bid, 1.0)) if lvl > 0 else 1.0
	var pen_v: float = float(sim.building_shortage_penalties.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
	var labor_f: float = float(sim.region_labor_factor.get(rid, 1.0))
	# 周工资粗估：等级 × 岗位数 × 工资单位 × 地方劳动力供需系数。
	var wage_est: float = float(lvl) * float(spec.get("jobs", 0)) * 0.015 * labor_f

	var top := Rect2(body.position, Vector2(body.size.x, 52.0))
	prim.glass_card(top, UITheme.BRASS, true)
	prim.button(Rect2(top.position.x + 8.0, top.position.y + 11.0, 120.0, 30.0), "← 产业总览", false, "close_building_detail", [], "返回本州全部建筑卡片网格", "", 12, "secondary")
	var art_rect := Rect2(top.position.x + 136.0, top.position.y + 7.0, 38.0, 38.0)
	var btex: Texture2D = theme.building_texture(bid, str(spec.get("group", "")))
	if btex != null:
		prim.host.draw_texture_rect(btex, art_rect, false, Color.WHITE)
		prim.host.draw_rect(art_rect, UITheme.BRASS, false, 1.1)
	var tx0: float = art_rect.end.x + 10.0 if btex != null else top.position.x + 138.0
	prim.text(str(spec.get("name", bid)), Vector2(tx0, top.position.y + 23.0), 16, UITheme.BRIGHT, "display", true)
	prim.text(theme.ellipsis(str(spec.get("desc", "")), maxf(120.0, body.size.x - (tx0 - body.position.x) - 295.0), 11, "body"), Vector2(tx0, top.position.y + 42.0), 11, UITheme.MUTED)
	prim.text(theme.ellipsis("等级 %d · 官%d/私%d · %s" % [lvl, maxi(0, lvl - plvl), plvl, str(spec.get("group", ""))], 280.0, 12, "body"), Vector2(top.end.x - 286.0, top.position.y + 22.0), 12, UITheme.BRASS_BRIGHT)
	prim.text("造价 %s · 工期约 %d 周 · 岗位 %d/级" % [UITheme.money(float(spec.get("cost", 0))), sim.building_build_weeks(bid), int(spec.get("jobs", 0))], Vector2(top.end.x - 286.0, top.position.y + 41.0), 11, UITheme.MUTED)

	var col_w: float = (body.size.x - 12.0) * 0.5
	var left := Rect2(body.position + Vector2(0.0, 60.0), Vector2(col_w, body.size.y - 60.0))
	var right := Rect2(body.position + Vector2(col_w + 12.0, 60.0), Vector2(col_w, body.size.y - 60.0))
	prim.panel(left, UITheme.INSET, UITheme.LINE)
	prim.panel(right, UITheme.INSET, UITheme.LINE)

	# 左栏：投入 / 产出 / 工资 / 建造条件
	var ly: float = left.position.y + 22.0
	prim.text("投入 / 产出 · 每级（按现行生产方式修正）", Vector2(left.position.x + 14.0, ly), 13, UITheme.BRASS_BRIGHT)
	ly += 24.0
	# 投入按现行生产方式取值（含工业建筑的蒸汽/电气化附加投入——此前只显示
	# 基础 spec.input，PM 附加的煤/电力/钢消耗从未展示）。
	var in_d: Dictionary = sim._method_inputs(rid, bid)
	if in_d.is_empty():
		prim.text("原料消耗：无", Vector2(left.position.x + 16.0, ly), 12, UITheme.MUTED)
		ly += 20.0
	else:
		for ik in in_d:
			var gnm: String = str(Data.GOODS.get(str(ik), {}).get("name", str(ik)))
			prim.text("消耗  %s  ×%.2f" % [gnm, float(in_d[ik])], Vector2(left.position.x + 16.0, ly), 12, UITheme.TEXT)
			ly += 20.0
	ly += 4.0
	prim.host.draw_line(Vector2(left.position.x + 14.0, ly), Vector2(left.end.x - 14.0, ly), UITheme.LINE, 1.0)
	ly += 20.0
	var out_d: Dictionary = sim._method_output(rid, bid)
	if out_d.is_empty():
		prim.text("产出：设施 / 服务（无实物商品）", Vector2(left.position.x + 16.0, ly), 12, UITheme.MUTED)
		ly += 20.0
	else:
		for ok in out_d:
			var onm: String = str(Data.GOODS.get(str(ok), {}).get("name", str(ok)))
			prim.text("产出  %s  +%.2f" % [onm, float(out_d[ok])], Vector2(left.position.x + 16.0, ly), 12, UITheme.GREEN)
			ly += 20.0
	if float(spec.get("minting", 0.0)) > 0.0:
		prim.text("产出  铸币税  +%s" % UITheme.money(float(spec.minting) * out_mult), Vector2(left.position.x + 16.0, ly), 12, UITheme.GREEN)
		ly += 20.0
	ly += 6.0
	prim.host.draw_line(Vector2(left.position.x + 14.0, ly), Vector2(left.end.x - 14.0, ly), UITheme.LINE, 1.0)
	ly += 22.0
	prim.text("预计周工资支出：%s" % UITheme.money(wage_est), Vector2(left.position.x + 16.0, ly), 12, UITheme.BRIGHT)
	ly += 21.0
	prim.text("劳动力市场：%s" % ["紧缺涨薪" if labor_f > 1.12 else ("过剩压薪" if labor_f < 0.90 else "供需均衡")][0], Vector2(left.position.x + 16.0, ly), 11, UITheme.MUTED)
	ly += 21.0
	prim.text("周利润 %s · 产能 %d%% · 缺料 -%d%%" % [UITheme.money(prof_v, true), int(round(eff_v * 100.0)), int(round(pen_v * 100.0))], Vector2(left.position.x + 16.0, ly), 12, UITheme.GREEN if prof_v >= 0.0 else UITheme.RED)
	ly += 21.0
	var tech_s: String = "无" if req_tech == "" else str(Data.TECHS.get(req_tech, {}).get("name", req_tech))
	prim.text("前置科技：%s%s" % [tech_s, "（未解锁）" if locked else ""], Vector2(left.position.x + 16.0, ly), 11, UITheme.RED if locked else UITheme.MUTED)
	ly += 21.0
	if bool(cap_st.get("has_cap", false)):
		prim.text("资源容量：%d / %d（%s）" % [int(cap_st.get("used", 0)), int(cap_st.get("max", 0)), "已满" if bool(cap_st.full) else "可扩建"], Vector2(left.position.x + 16.0, ly), 11, UITheme.AMBER if bool(cap_st.full) else UITheme.MUTED)
		ly += 20.0
	if not spec.get("out", {}).is_empty() and ly + 18.0 <= left.end.y - 4.0:
		var eos_b: float = (sim.economy_of_scale_mult(maxi(1, lvl)) - 1.0) * 100.0
		var eos_cap_p: float = sim.economy_of_scale_cap() * 100.0
		prim.text("规模经济吞吐：+%.0f%%（当前上限 +%.0f%%）" % [eos_b, eos_cap_p], Vector2(left.position.x + 16.0, ly), 11, UITheme.BRASS_BRIGHT if eos_b > 0.1 else UITheme.MUTED)
		ly += 20.0
	var b_tmods: Dictionary = Data.region_trait_mods(rmeta, rid)
	var tr_tp_pct: float = 0.0
	# 真实建筑 id（market_engine._MINE_BUILDINGS + oil_well）：旧列表用铅/硫/金/油的裸词，永不命中
	if bid in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_fields", "gold_mine", "silver_mine", "oil_well"]:
		tr_tp_pct = float(b_tmods.get("mining_tp", 0.0)) * 100.0
	elif str(spec.get("group", "")) == "农业":
		tr_tp_pct = float(b_tmods.get("agri_tp", 0.0)) * 100.0
	elif bid in ["port", "shipyard", "fishing", "whaling", "trade_center"]:
		tr_tp_pct = float(b_tmods.get("maritime_tp", 0.0)) * 100.0
	elif str(spec.get("group", "")) == "工业":
		tr_tp_pct = (float(b_tmods.get("industrial_tp", 0.0)) + (float(b_tmods.get("steel_tp", 0.0)) if bid == "steel" else 0.0)) * 100.0
	if absf(tr_tp_pct) > 0.1 and ly + 18.0 <= left.end.y - 4.0:
		prim.text("州域特质修正：吞吐 %+.0f%%" % tr_tp_pct, Vector2(left.position.x + 16.0, ly), 11, UITheme.GREEN if tr_tp_pct > 0.0 else UITheme.AMBER)

	# 右栏：生产方式 + 建造操作（仅显示已解锁或当前启用项；在役切换将进入改装队列）
	var ry: float = right.position.y + 22.0
	var refit_m: Dictionary = sim.queued_refit_project(rid, bid) if sim.has_method("queued_refit_project") else {}
	var refit_t_m: String = str(refit_m.get("target_pm", ""))
	var head_pm_s: String = "生产方式（点击列入改装）· 当前：%s" % str(pm_info.get("name", pm_cur))
	if not refit_m.is_empty():
		var rp_m: int = int(round(clampf(float(refit_m.get("cp_done", 0.0)) / maxf(1.0, float(refit_m.get("cp_cost", 1.0))), 0.0, 1.0) * 100.0))
		head_pm_s += "（改装→%s %d%%）" % [str(Data.sector_pm_info(bid, refit_t_m).get("name", refit_t_m)), rp_m]
	prim.text(theme.ellipsis(head_pm_s, right.size.x - 24.0, 13, "body"), Vector2(right.position.x + 14.0, ry), 13, UITheme.AMBER if not refit_m.is_empty() else UITheme.BRASS_BRIGHT)
	ry += 18.0
	var pm_ids: Array[String] = ["basic", "steam", "electric", "assembly"]
	var locked_pm_n := 0
	for pid in pm_ids:
		var pi_info: Dictionary = Data.sector_pm_info(bid, pid)
		var p_req: String = str(pi_info.get("tech", Data.PRODUCTION_METHODS.get(pid, {}).get("tech", "")))
		var unlocked: bool = p_req == "" or (p_req in sim.completed_tech)
		var active: bool = (pid == pm_cur)
		var is_rt: bool = (not refit_m.is_empty() and pid == refit_t_m)
		if not unlocked and not active and not is_rt:
			locked_pm_n += 1
			continue
		var pr := Rect2(right.position.x + 12.0, ry, right.size.x - 24.0, 50.0)
		var refit_hint: String = ("（改装约 %d 周）" % sim.building_refit_weeks(rid, bid, pid)) if (lvl > 0 and not active) else ""
		var tip_s: String = "%s%s：产出 ×%.2f、投入 ×%.2f。%s" % [str(pi_info.get("name", pid)), refit_hint, float(pi_info.get("out_mult", 1.0)), float(pi_info.get("in_mult", 1.0)), str(pi_info.get("desc", ""))]
		prim.button(pr, "", active or is_rt, "modal_set_method", [rid, bid, pid], tip_s, "", 11, "default" if (active or is_rt) else "secondary")
		theme.draw_pm_symbol(prim.host, pid, Vector2(pr.position.x + 22.0, pr.get_center().y), 11.0, UITheme.AMBER if is_rt else (UITheme.BRIGHT if active else UITheme.BRASS_BRIGHT))
		var nm_disp: String = str(pi_info.get("name", pid)) + (" [改装中]" if is_rt else ("" if active or lvl <= 0 else "（改装~%d周）" % sim.building_refit_weeks(rid, bid, pid)))
		prim.text(nm_disp, pr.position + Vector2(40.0, 20.0), 13, UITheme.AMBER if is_rt else (UITheme.BRIGHT if active else UITheme.TEXT))
		var extra_parts: Array[String] = []
		for ek in pi_info.get("extra", {}):
			extra_parts.append("%s+%.2f" % [str(Data.GOODS.get(str(ek), {}).get("name", str(ek))), float(pi_info.extra[ek])])
		var extra_s: String = (" · 追加 " + "、".join(extra_parts)) if not extra_parts.is_empty() else ""
		prim.text(theme.ellipsis("产出 ×%.2f · 投入 ×%.2f%s" % [float(pi_info.get("out_mult", 1.0)), float(pi_info.get("in_mult", 1.0)), extra_s], pr.size.x - 50.0, 11, "body"), pr.position + Vector2(40.0, 39.0), 11, UITheme.MUTED)
		ry += 55.0
	if locked_pm_n > 0:
		prim.text("另有 %d 项高阶生产方式待科技解锁" % locked_pm_n, Vector2(right.position.x + 14.0, ry + 4.0), 10, UITheme.MUTED)
		ry += 18.0
	ry += 8.0
	prim.text("建造与产权（Shift 点击扩建排建 5 级）", Vector2(right.position.x + 14.0, ry), 12, UITheme.BRASS_BRIGHT)
	ry += 14.0
	var f_tot_d: int = 0
	var fc_map_d: Dictionary = sim.foreign_capital.get(rid, {}).get(bid, {})
	for fc_k in fc_map_d:
		f_tot_d += int(fc_map_d[fc_k])
	var st_owned_d: int = maxi(0, lvl - plvl - f_tot_d)
	var non_state_d: int = maxi(0, lvl - st_owned_d)
	var can_demolish: bool = lvl > 0 or queued > 0
	var can_build: bool = (not locked) and (not bool(cap_st.full))
	var sub_chk: Dictionary = sim.can_subsidize_building(rid, bid)
	var sub_on: bool = sim.is_building_subsidized(rid, bid)
	var can_sub: bool = bool(sub_chk.get("ok", false)) and lvl > 0
	var nat_allowed: bool = non_state_d > 0 and sim.active_law_in_group("economic_system") != "investment"
	var nat_cost: float = float(spec.get("cost", 0)) * 0.65

	var act_list: Array[Dictionary] = []
	if can_demolish:
		act_list.append({"lbl": "－ 拆除", "on": false, "act": "modal_demolish", "args": [rid, bid], "tip": "拆除 1 级或撤回 1 项施工队列", "st": "danger"})
	if can_build:
		act_list.append({"lbl": "＋ 扩建", "on": false, "act": "modal_build", "args": [rid, bid], "tip": "扩建 1 级（按住 Shift 排建 5 级）· %s · %d 周" % [UITheme.money(float(spec.get("cost", 0))), int(spec.get("weeks", 0))], "st": "primary"})
	if st_owned_d > 0:
		act_list.append({"lbl": "私有化", "on": false, "act": "modal_privatize", "args": [rid, bid], "tip": "出售 1 级国有产权给私人资本", "st": "secondary"})
	if can_sub:
		act_list.append({"lbl": "取消补贴" if sub_on else "开启补贴", "on": sub_on, "act": "modal_toggle_subsidy", "args": [rid, bid], "tip": "由财政兜底亏损并维持高开工率", "st": "default" if sub_on else "secondary"})
	if nat_allowed:
		act_list.append({"lbl": "国有化赎买", "on": false, "act": "modal_nationalize", "args": [rid, bid, true], "tip": "支付 %s 赎买 1 级非国有产权（不产生激进）" % UITheme.money(nat_cost), "st": "secondary"})
		act_list.append({"lbl": "强制没收", "on": false, "act": "modal_nationalize", "args": [rid, bid, false], "tip": "无偿没收 1 级产权（激进上升且降低投资池/外交）", "st": "danger"})

	var row1_n: int = mini(3, act_list.size())
	if row1_n > 0:
		var gap_a := 6.0
		var bw1: float = (right.size.x - 24.0 - gap_a * float(row1_n - 1)) / float(row1_n)
		for ai1 in range(row1_n):
			var ab1: Dictionary = act_list[ai1]
			prim.button(Rect2(right.position.x + 12.0 + float(ai1) * (bw1 + gap_a), ry, bw1, 30.0), str(ab1.lbl), bool(ab1.on), str(ab1.act), ab1.args, str(ab1.tip), "", 11, str(ab1.st))
		ry += 35.0
	if act_list.size() > 3 and ry + 28.0 <= right.end.y - 4.0:
		var row2_n: int = act_list.size() - 3
		var gap_a2 := 6.0
		var bw2: float = (right.size.x - 24.0 - gap_a2 * float(row2_n - 1)) / float(row2_n)
		for ai2 in range(3, act_list.size()):
			var ab2: Dictionary = act_list[ai2]
			var loc_a: int = ai2 - 3
			prim.button(Rect2(right.position.x + 12.0 + float(loc_a) * (bw2 + gap_a2), ry, bw2, 28.0), str(ab2.lbl), bool(ab2.on), str(ab2.act), ab2.args, str(ab2.tip), "", 11, str(ab2.st))
		ry += 33.0
	if queued > 0 and ry + 26.0 <= right.end.y - 4.0:
		prim.button(Rect2(right.position.x + 12.0, ry, right.size.x - 24.0, 26.0), "撤回 1 项施工队列（+%d 在建）" % queued, false, "modal_cancel_queue", [rid, bid], "退回未耗资金的 80%", "", 11, "secondary")


static func _draw_foreign_state_buildings(prim: UIPrimitives, theme: UITheme, sim, rid: String, owner_cid: String, body: Rect2) -> void:
	var fdi_map: Dictionary = sim.foreign_investments.get(rid, {})
	var top_b := Rect2(body.position.x, body.position.y, body.size.x, 54.0)
	prim.panel(top_b, UITheme.INSET, UITheme.BLUE)
	var fdi_sum := 0
	for fk in fdi_map:
		fdi_sum += int(fdi_map[fk])
	prim.text("外国管辖州 (%s) · 我方境外持股: ×%d" % [sim.country_name(owner_cid), fdi_sum], top_b.position + Vector2(14.0, 21.0), 13, UITheme.BRIGHT, "display")
	prim.text("需缔结『投资协定』或同处势力集团 · 点 [+] 直接注资兴建并汇回利润", top_b.position + Vector2(14.0, 41.0), 11, UITheme.MUTED)
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var fdi_bids: Array[String] = []
	for fbid in ["rail", "textile", "coal", "iron", "tools", "steel", "farm", "cotton", "port"]:
		var fcap: Dictionary = _building_capacity_state(sim, rid, rmeta, str(fbid))
		if bool(fcap.has_cap) and int(fcap.max) <= 0 and int(fdi_map.get(fbid, 0)) <= 0:
			continue
		fdi_bids.append(str(fbid))
	var gy := top_b.end.y + 10.0
	var cols := 3
	var gap := 10.0
	var cw := (body.size.x - gap * 2.0) / 3.0
	var ch := clampf((body.end.y - gy - 16.0) / 3.0, 82.0, 102.0)
	for i in range(fdi_bids.size()):
		var bid: String = fdi_bids[i]
		var spec: Dictionary = Data.BUILDINGS.get(bid, {})
		var card := Rect2(body.position.x + float(i % cols) * (cw + gap), gy + float(int(i / cols)) * (ch + 8.0), cw, ch)
		var f_lvl := int(fdi_map.get(bid, 0))
		prim.panel(card, UITheme.CARD, UITheme.BRASS if f_lvl > 0 else UITheme.LINE)
		prim.register_button(card, "noop", [], "tip:bld:%s:%s" % [rid, bid])
		var port := Rect2(card.position.x + 8.0, card.position.y + 8.0, ch - 16.0, ch - 16.0)
		var ptex := theme.building_texture(bid, str(spec.get("group", "")))
		if ptex != null:
			prim.host.draw_texture_rect(ptex, port, false, Color.WHITE if f_lvl > 0 else Color(0.75, 0.78, 0.78, 0.85))
		prim.host.draw_rect(port, UITheme.BRASS if f_lvl > 0 else UITheme.LINE, false, 1.2)
		var bdg := Rect2(port.end.x - 28.0, port.end.y - 19.0, 26.0, 17.0)
		prim.panel(bdg, Color("#101517"), UITheme.BRASS_BRIGHT if f_lvl > 0 else UITheme.LINE)
		prim.center_text("×%d" % f_lvl if f_lvl > 0 else "0", bdg, 10, UITheme.BRASS_BRIGHT if f_lvl > 0 else UITheme.MUTED, "numbers")
		var rx := port.end.x + 10.0
		prim.text(theme.ellipsis(str(spec.get("name", bid)), card.end.x - rx - 8.0, 12, "display"), Vector2(rx, card.position.y + 22.0), 12, UITheme.BRIGHT, "display")
		theme.icon(prim.host, "coin", Vector2(rx + 6.0, card.position.y + 40.0), 0.36, UITheme.BRASS)
		prim.text(UITheme.money(float(spec.get("cost", 12000))), Vector2(rx + 15.0, card.position.y + 44.0), 11, UITheme.TEXT, "numbers")
		var invest_rect := Rect2(rx, card.end.y - 30.0, card.end.x - rx - 10.0, 22.0)
		prim.button(invest_rect, "+ 跨境直投", false, "modal_foreign_invest", [owner_cid, rid, bid], "于该州注资兴建 1 级%s" % str(spec.get("name", bid)), "", 10, "primary")


static func _draw_state_capacity_chips(prim: UIPrimitives, theme: UITheme, sim, rid: String, rmeta: Dictionary, rect: Rect2, queued_total: int) -> void:
	var chips: Array[Dictionary] = []
	var arable_cap: int = int(rmeta.get("arable_land", 25))
	chips.append({"ic": "wheat", "txt": "%d/%d" % [sim.used_arable_levels(rid), arable_cap], "col": UITheme.GREEN, "tip": "耕地使用情况（%d/%d）" % [sim.used_arable_levels(rid), arable_cap]})
	var dep_order := [
		{"k": "coal", "ic": "mine"},
		{"k": "iron", "ic": "mine"},
		{"k": "copper", "ic": "mine"},
		{"k": "gold", "ic": "coin"},
		{"k": "silver", "ic": "coin"},
		{"k": "oil", "ic": "mine"},
		{"k": "logging", "ic": "tree"},
		{"k": "fishing", "ic": "ship"},
	]
	for d_it in dep_order:
		var cap: int = sim.effective_deposit_cap(rid, str(d_it.k))
		if cap > 0:
			var used := int(sim.used_deposit_levels(rid, str(d_it.k)))
			chips.append({"ic": str(d_it.ic), "txt": "%d/%d" % [used, cap], "col": UITheme.BRASS_BRIGHT, "tip": "%s储量（%d/%d）" % [sim.deposit_display_name(str(d_it.k)), used, cap]})
		if chips.size() >= 4:
			break
	if queued_total > 0:
		chips.append({"ic": "hammer", "txt": "+%d" % queued_total, "col": UITheme.AMBER, "tip": "该州共有 %d 项在建排队工程" % queued_total})
	var cx := rect.end.x
	for ci in range(chips.size() - 1, -1, -1):
		var ch: Dictionary = chips[ci]
		var tw := theme.measure(str(ch.txt), 10, "numbers")
		var cw := tw + 26.0
		if cx - cw < rect.position.x:
			break
		cx -= cw
		var cr := Rect2(cx, rect.position.y + 2.0, cw, 22.0)
		prim.panel(cr, UITheme.INSET, Color((ch.col as Color).r, (ch.col as Color).g, (ch.col as Color).b, 0.50))
		prim.register_button(cr, "noop", [], str(ch.tip))
		theme.icon(prim.host, str(ch.ic), Vector2(cr.position.x + 11.0, cr.get_center().y), 0.36, ch.col)
		prim.text(str(ch.txt), Vector2(cr.position.x + 20.0, cr.position.y + 15.0), 10, ch.col, "numbers")
		cx -= 5.0


static func _building_capacity_state(sim, rid: String, rmeta: Dictionary, bid: String) -> Dictionary:
	var dep_key: String = sim.deposit_key_for_building(bid)
	if dep_key != "":
		var dep_cap: int = sim.effective_deposit_cap(rid, dep_key)
		var dep_used: int = sim.used_deposit_levels(rid, dep_key)
		return {
			"has_cap": true,
			"used": dep_used,
			"max": dep_cap,
			"full": dep_cap <= 0 or dep_used >= dep_cap,
			"ic": "coin" if (dep_key == "gold" or dep_key == "silver") else ("tree" if dep_key == "logging" else ("ship" if (dep_key == "fishing" or dep_key == "whaling") else "mine")),
			"reason": "该州无此矿脉资源" if dep_cap <= 0 else ("%s储量已满 (%d/%d)" % [sim.deposit_display_name(dep_key), dep_used, dep_cap]),
		}
	if bid in Data.ARABLE_BUILDINGS:
		var arable_cap: int = int(rmeta.get("arable_land", 25))
		var arable_used: int = sim.used_arable_levels(rid)
		return {
			"has_cap": true,
			"used": arable_used,
			"max": arable_cap,
			"full": arable_used >= arable_cap,
			"ic": "wheat",
			"reason": "耕地容量已满 (%d/%d)" % [arable_used, arable_cap],
		}
	return {"has_cap": false, "used": 0, "max": 0, "full": false, "ic": "", "reason": ""}


static func _draw_state_building_card(prim: UIPrimitives, theme: UITheme, sim, rid: String, rmeta: Dictionary, res_name: String, bid: String, blds: Dictionary, privs: Dictionary, pms: Dictionary, card: Rect2) -> void:
	var spec: Dictionary = Data.BUILDINGS[bid]
	var lvl := int(blds.get(bid, 0))
	var plvl := int(privs.get(bid, 0))
	var queued := int(sim.queued_building_count(rid, bid))
	var req_tech: String = str(spec.get("tech", ""))
	var locked: bool = req_tech != "" and not (req_tech in sim.completed_tech)
	var is_monument: bool = bool(spec.get("monument", false))
	var aff: bool = Data.has_resource_affinity(res_name, bid)
	var cap_st: Dictionary = _building_capacity_state(sim, rid, rmeta, bid)
	var cap_full: bool = bool(cap_st.full)

	var b_pen: float = float(sim.building_shortage_penalties.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
	var b_eff_v: float = float(sim.building_efficiencies.get(rid, {}).get(bid, 1.0)) if lvl > 0 else 1.0
	var b_prof_v: float = float(sim.building_profits.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0

	var card_bg := UITheme.CARD if lvl > 0 else Color(0.115, 0.145, 0.155, 0.94)
	var card_bcol := UITheme.RED if b_pen >= 0.25 else (UITheme.AMBER if b_pen >= 0.08 else (UITheme.BRASS if lvl > 0 else UITheme.LINE))
	prim.panel(card, card_bg, card_bcol)
	# Register full card tooltip first so child stepper/PM controls stacked after override hover & click cleanly
	prim.register_button(card, "noop", [], "tip:bld:%s:%s" % [rid, bid])

	# Left Stacked Building Illustration Plate + Level Badge + Micro Bars
	var port_s := clampf(card.size.y - 42.0, 56.0, 70.0)
	var px := card.position.x + 8.0
	var py := card.position.y + 8.0
	if lvl >= 5:
		var st2 := Rect2(px + 5.0, py + 5.0, port_s, port_s)
		prim.host.draw_rect(st2, Color(0.08, 0.10, 0.11, 0.95))
		prim.host.draw_rect(st2, UITheme.BRASS_DARK, false, 1.0)
	if lvl >= 2:
		var st1 := Rect2(px + 2.5, py + 2.5, port_s, port_s)
		prim.host.draw_rect(st1, Color(0.11, 0.14, 0.15, 0.98))
		prim.host.draw_rect(st1, UITheme.BRASS, false, 1.0)

	var port_rect := Rect2(px, py, port_s, port_s)
	var ptex := theme.building_texture(bid, str(spec.get("group", "")))
	var art_tint := Color.WHITE if lvl > 0 else (Color(0.45, 0.46, 0.48, 0.72) if (locked or cap_full) else Color(0.84, 0.86, 0.86, 0.92))
	if ptex != null:
		prim.host.draw_texture_rect(ptex, port_rect, false, art_tint)
	else:
		prim.host.draw_rect(port_rect, UITheme.INSET)
		theme.icon(prim.host, str(spec.get("icon", "factory")), port_rect.get_center(), 0.75, art_tint)
	prim.host.draw_rect(port_rect, UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.LINE, false, 1.3)

	# Top-left tiny emblem medallion (lock / affinity star / icon)
	var med := Rect2(px + 3.0, py + 3.0, 17.0, 17.0)
	prim.host.draw_rect(med, Color(0.06, 0.08, 0.09, 0.86))
	prim.host.draw_rect(med, UITheme.RED if locked else (UITheme.GREEN if aff else UITheme.BRASS_DARK), false, 0.9)
	if locked:
		theme.icon(prim.host, "lock", med.get_center(), 0.34, UITheme.RED)
	elif aff:
		prim.center_text("✦", med, 10, UITheme.GREEN)
	else:
		theme.icon(prim.host, str(spec.get("icon", "factory")), med.get_center(), 0.33, UITheme.BRASS_BRIGHT)

	# Top-right Queue Badge (clickable to cancel queue item!)
	# Portrait clicks open deep I/O detail sheet (optional drilldown without blocking direct +/-/PM controls)
	prim.register_button(port_rect, "open_building_detail", [bid], "点击查看 %s 详细投入产出与工资账单" % str(spec.name))
	if queued > 0:
		var qb_txt := "+%d" % queued
		var qb_w := maxf(26.0, theme.measure(qb_txt, 11, "numbers") + 8.0)
		var qb_rect := Rect2(port_rect.end.x - qb_w - 2.0, py + 2.0, qb_w, 17.0)
		prim.panel(qb_rect, Color("#52330f"), UITheme.AMBER)
		prim.register_button(qb_rect, "modal_cancel_queue", [rid, bid], "队列施工 +%d 级（点击撤回 1 项并退回 80%% 资金）" % queued)
		prim.center_text(qb_txt, qb_rect, 11, UITheme.AMBER, "numbers")

	# Bottom-right Stacked Level Number Pill
	var lvl_txt := ("×%d" % lvl) if lvl > 0 else "0"
	var ldg_w := clampf(theme.measure(lvl_txt, 12, "numbers") + 10.0, 26.0, 44.0)
	var ldg_rect := Rect2(port_rect.end.x - ldg_w - 2.0, port_rect.end.y - 20.0, ldg_w, 18.0)
	prim.panel(ldg_rect, Color(0.05, 0.07, 0.08, 0.94), UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.LINE)
	prim.center_text(lvl_txt, ldg_rect, 12, UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.MUTED, "numbers")

	# Dual Micro-Bars under Portrait (Ownership Split + Efficiency/Throughput)
	var by_bars := port_rect.end.y + 6.0
	var bar_own := Rect2(px, by_bars, port_s, 5.0)
	prim.host.draw_rect(bar_own, Color(0.07, 0.09, 0.10, 0.95))
	if lvl > 0:
		var st_ratio := clampf(float(maxi(0, lvl - plvl)) / float(lvl), 0.0, 1.0)
		var sw := port_s * st_ratio
		if sw > 0.5:
			prim.host.draw_rect(Rect2(px, by_bars, sw, 5.0), UITheme.BRASS)
		if port_s - sw > 0.5:
			prim.host.draw_rect(Rect2(px + sw, by_bars, port_s - sw, 5.0), UITheme.BLUE)
	prim.host.draw_rect(bar_own, UITheme.LINE, false, 0.7)

	var bar_eff := Rect2(px, by_bars + 7.0, port_s, 5.0)
	prim.host.draw_rect(bar_eff, Color(0.07, 0.09, 0.10, 0.95))
	if lvl > 0:
		var e_col := UITheme.RED if b_pen >= 0.25 else (UITheme.AMBER if b_eff_v < 0.85 else UITheme.GREEN)
		prim.host.draw_rect(Rect2(px, by_bars + 7.0, port_s * clampf(b_eff_v, 0.05, 1.0), 5.0), e_col)
	prim.host.draw_rect(bar_eff, UITheme.LINE, false, 0.7)

	var sub_cap := ("官%d·私%d" % [maxi(0, lvl - plvl), plvl]) if lvl > 0 else ("%d周 · %s" % [int(spec.weeks), str(spec.group)])
	prim.text(theme.ellipsis(sub_cap, port_s + 8.0, 10, "numbers"), Vector2(px, card.end.y - 5.0), 10, UITheme.MUTED, "numbers")

	# Right Symbolic Column
	var rx := port_rect.end.x + 11.0
	var rw := card.end.x - rx - 8.0

	# Row 1: Short Name + Top-right Symbol Status Chip
	var chip_w := 56.0
	var chip_r := Rect2(card.end.x - chip_w - 8.0, card.position.y + 8.0, chip_w, 20.0)
	if b_pen >= 0.08:
		var scol := UITheme.RED if b_pen >= 0.25 else UITheme.AMBER
		prim.panel(chip_r, Color("#351416"), scol)
		theme.icon(prim.host, "warning", Vector2(chip_r.position.x + 10.0, chip_r.get_center().y), 0.34, scol)
		prim.text("-%d%%" % int(round(b_pen * 100.0)), Vector2(chip_r.position.x + 19.0, chip_r.position.y + 14.5), 11, scol, "numbers")
	elif bool(cap_st.has_cap):
		var c_col := UITheme.RED if cap_full else UITheme.TEXT
		prim.panel(chip_r, UITheme.INSET, UITheme.RED if cap_full else UITheme.LINE)
		theme.icon(prim.host, str(cap_st.ic), Vector2(chip_r.position.x + 10.0, chip_r.get_center().y), 0.34, c_col)
		prim.text("%d/%d" % [int(cap_st.used), int(cap_st.max)], Vector2(chip_r.position.x + 19.0, chip_r.position.y + 14.5), 11, c_col, "numbers")
	else:
		prim.panel(chip_r, UITheme.INSET, UITheme.LINE)
		theme.icon(prim.host, "clockwork", Vector2(chip_r.position.x + 10.0, chip_r.get_center().y), 0.34, UITheme.MUTED)
		prim.text("%d周" % int(spec.weeks), Vector2(chip_r.position.x + 20.0, chip_r.position.y + 14.5), 11, UITheme.MUTED, "numbers")

	var name_col := UITheme.BRIGHT if (not locked and not cap_full) else UITheme.MUTED
	prim.text(theme.ellipsis(str(spec.name), maxf(48.0, rw - chip_w - 6.0), 14, "display"), Vector2(rx, card.position.y + 22.0), 14, name_col, "display", true)

	# Row 2: Symbolic Economic Indicators (2 compact icon+number pills)
	var m_y := card.position.y + 32.0
	var hw := (rw - 4.0) * 0.5
	var m1 := Rect2(rx, m_y, hw, 21.0)
	var m2 := Rect2(rx + hw + 4.0, m_y, hw, 21.0)
	prim.panel(m1, UITheme.INSET, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.5))
	prim.panel(m2, UITheme.INSET, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.5))
	if lvl > 0:
		var prof_col := UITheme.GREEN if b_prof_v >= 0.0 else UITheme.RED
		theme.icon(prim.host, "coin", Vector2(m1.position.x + 10.0, m1.get_center().y), 0.34, prof_col)
		prim.text(theme.ellipsis(UITheme.money(b_prof_v, true), hw - 20.0, 11, "numbers"), Vector2(m1.position.x + 19.0, m1.position.y + 15.0), 11, prof_col, "numbers")
		var e_col2 := UITheme.RED if b_pen >= 0.08 else (UITheme.GREEN if b_eff_v >= 0.90 else UITheme.AMBER)
		theme.icon(prim.host, "warning" if b_pen >= 0.08 else "gear", Vector2(m2.position.x + 10.0, m2.get_center().y), 0.34, e_col2)
		prim.text("%d%%" % int(round(b_eff_v * 100.0)), Vector2(m2.position.x + 20.0, m2.position.y + 15.0), 11, e_col2, "numbers")
	else:
		theme.icon(prim.host, "banknote", Vector2(m1.position.x + 10.0, m1.get_center().y), 0.34, UITheme.BRASS_BRIGHT)
		prim.text(UITheme.money(float(spec.cost)), Vector2(m1.position.x + 19.0, m1.position.y + 15.0), 11, UITheme.BRASS_BRIGHT, "numbers")
		var out_str := _building_compact_output_symbol(bid, spec)
		theme.icon(prim.host, "laurel" if is_monument else "factory", Vector2(m2.position.x + 10.0, m2.get_center().y), 0.32, UITheme.BLUE)
		prim.text(theme.ellipsis(out_str, hw - 20.0, 11, "numbers"), Vector2(m2.position.x + 19.0, m2.position.y + 15.0), 11, UITheme.TEXT, "numbers")

	# Row 3: Active Action Stepper + Privatize/Nationalize (zero disabled buttons)
	var st_y := m_y + 25.0
	var btn_h := 24.0
	var can_demolish := (not is_monument) and (lvl > 0 or queued > 0)
	var can_build := (not locked) and (not cap_full)
	var cur_x := rx
	if can_demolish:
		var minus_r := Rect2(cur_x, st_y, 28.0, btn_h)
		var dem_tip := "拆除 1 级%s（释放岗位于人口并腾出容量）" % str(spec.name) if lvl > 0 else "撤回 1 项排队施工"
		prim.button(minus_r, "", false, "modal_demolish", [rid, bid], dem_tip, "", 11, "danger")
		var mc := minus_r.get_center()
		prim.host.draw_line(mc + Vector2(-4.5, 0.0), mc + Vector2(4.5, 0.0), UITheme.BRIGHT, 2.0)
		cur_x += 30.0

	var mid_w := 44.0 if (can_demolish or can_build) else 54.0
	var mid_r := Rect2(cur_x, st_y, mid_w, btn_h)
	prim.panel(mid_r, UITheme.INSET, UITheme.BRASS if lvl > 0 else UITheme.LINE)
	prim.center_text("%d" % lvl if queued <= 0 else "%d+%d" % [lvl, queued], mid_r, 12, UITheme.BRASS_BRIGHT if lvl > 0 else (UITheme.AMBER if queued > 0 else UITheme.MUTED), "numbers")
	cur_x += mid_w + 2.0

	if can_build:
		var plus_r := Rect2(cur_x, st_y, 28.0, btn_h)
		var build_tip := "扩建 +1 级（Shift+点击排建5级）· 耗资 %s · 工期约 %d 周（%d 建造点）" % [UITheme.money(float(spec.cost)), sim.building_build_weeks(bid), int(Data.building_cp_cost(bid))]
		prim.button(plus_r, "", false, "modal_build", [rid, bid], build_tip, "", 11, "primary")
		var pc := plus_r.get_center()
		prim.host.draw_line(pc + Vector2(-4.5, 0.0), pc + Vector2(4.5, 0.0), UITheme.BRIGHT, 2.0)
		prim.host.draw_line(pc + Vector2(0.0, -4.5), pc + Vector2(0.0, 4.5), UITheme.BRIGHT, 2.0)
		cur_x += 32.0
	else:
		var cap_lbl := "已满" if cap_full else "锁定"
		var cap_r := Rect2(cur_x, st_y, 38.0, btn_h)
		prim.panel(cap_r, UITheme.INSET, UITheme.LINE)
		prim.center_text(cap_lbl, cap_r, 10, UITheme.MUTED)
		cur_x += 42.0

	var priv_r := Rect2(cur_x + 2.0, st_y, maxf(32.0, card.end.x - cur_x - 10.0), btn_h)
	var f_tot_c: int = 0
	var fc_map_c: Dictionary = sim.foreign_capital.get(rid, {}).get(bid, {})
	for fc_kc in fc_map_c:
		f_tot_c += int(fc_map_c[fc_kc])
	var state_owned := maxi(0, lvl - plvl - f_tot_c)
	var non_state := maxi(0, lvl - state_owned)
	if state_owned > 0:
		var buy_v := UITheme.money(float(spec.cost) * 0.5)
		prim.button(priv_r, "", false, "modal_privatize", [rid, bid], "向私人资本池私有化 1 级国有产权 (+%s)" % buy_v, "", 11, "secondary")
		theme.icon(prim.host, "bank", Vector2(priv_r.position.x + 12.0, priv_r.get_center().y), 0.36, UITheme.BRASS_BRIGHT)
		prim.text(theme.ellipsis("+" + buy_v, priv_r.size.x - 22.0, 11, "numbers"), Vector2(priv_r.position.x + 22.0, priv_r.position.y + 16.0), 11, UITheme.BRASS_BRIGHT, "numbers")
	elif non_state > 0 and sim.active_law_in_group("economic_system") != "investment":
		prim.button(priv_r, "国有", false, "modal_nationalize", [rid, bid, true], "支付 %s 赎买 1 级私营/外资股权归为国有" % UITheme.money(float(spec.cost) * 0.65), "", 11, "secondary")

	# Row 4: Unlocked / Active PM Slots + Subsidy + Detail Drilldown Pill
	var pm_y := st_y + 28.0
	var pm_h := clampf(card.end.y - pm_y - 6.0, 20.0, 24.0)
	var pm_cur := str(pms.get(bid, "basic"))
	var pm_specs := [
		{"id": "basic", "col": Color("#c69c5d"), "short": "手工"},
		{"id": "steam", "col": Color("#e09848"), "short": "蒸汽"},
		{"id": "electric", "col": Color("#59c8e8"), "short": "电力"},
		{"id": "assembly", "col": Color("#7ad68c"), "short": "流水"},
	]
	var active_short := "手工"
	var pm_vis := 0
	for pmd in pm_specs:
		var pm_id := str(pmd.id)
		var is_act := (pm_cur == pm_id)
		if is_act:
			active_short = str(pmd.short)
		var pm_info: Dictionary = Data.sector_pm_info(bid, pm_id)
		var pm_req := str(pm_info.get("tech", Data.PRODUCTION_METHODS.get(pm_id, {}).get("tech", "")))
		var pm_unlocked: bool = pm_req == "" or (pm_req in sim.completed_tech)
		if not pm_unlocked and not is_act:
			continue
		var pm_tip := "生产方式：%s — %s" % [str(pm_info.get("name", pmd.short)), str(pm_info.get("desc", ""))]
		var pm_r := Rect2(rx + float(pm_vis) * 30.0, pm_y, 27.0, pm_h)
		prim.button(pm_r, "", is_act, "modal_set_method", [rid, bid, pm_id], pm_tip, "", 10, "default" if is_act else "secondary")
		var pcol: Color = pmd.col if is_act else Color((pmd.col as Color).r, (pmd.col as Color).g, (pmd.col as Color).b, 0.85)
		if is_act:
			prim.host.draw_rect(pm_r, pmd.col, false, 1.4)
		theme.draw_pm_symbol(prim.host, pm_id, pm_r.get_center(), minf(pm_h * 0.36, 8.0), pcol)
		pm_vis += 1

	var tag_x := rx + float(maxi(1, pm_vis)) * 30.0 + 4.0
	var sub_ok: bool = lvl > 0 and bool(sim.can_subsidize_building(rid, bid).get("ok", false))
	if sub_ok and card.end.x - tag_x > 84.0:
		var sub_on_c: bool = sim.is_building_subsidized(rid, bid)
		prim.button(Rect2(tag_x, pm_y, 36.0, pm_h), "补贴", sub_on_c, "modal_toggle_subsidy", [rid, bid], "切换国家财政补贴（兜底亏损、稳定就业）", "", 10, "default" if sub_on_c else "secondary")
		var tag_r2 := Rect2(tag_x + 40.0, pm_y, card.end.x - (tag_x + 40.0) - 8.0, pm_h)
		prim.button(tag_r2, active_short + " ▸", false, "open_building_detail", [bid], "查看该建筑详细投入产出与工资账单", "", 11, "secondary")
	elif card.end.x - tag_x > 38.0:
		var tag_r := Rect2(tag_x, pm_y, card.end.x - tag_x - 8.0, pm_h)
		prim.button(tag_r, active_short + " ▸", false, "open_building_detail", [bid], "查看该建筑详细投入产出与工资账单", "", 11, "secondary")


static func _building_compact_output_symbol(bid: String, spec: Dictionary) -> String:
	var out_d: Dictionary = spec.get("out", {})
	for gk in out_d:
		var gnm: String = str(Data.GOODS.get(str(gk), {}).get("name", str(gk)))
		return "%s+%d" % [gnm.left(2), int(round(float(out_d[gk])))]
	if float(spec.get("minting", 0.0)) > 0.0:
		return "铸+" + UITheme.money(float(spec.get("minting", 0.0)))
	if bool(spec.get("monument", false)):
		return "威望+%d" % int(spec.get("prestige_base", 25))
	match bid:
		"rail": return "基建+25"
		"port": return "运力+"
		"trade_center": return "商贸+"
		"construction": return "建造力"
		"university": return "科研+"
		"government_admin": return "官僚+"
		"barracks": return "陆军+"
		"naval_base": return "海军+"
		_: return str(spec.get("group", "产出"))


static func _draw_state_pops_tab(_main, prim: UIPrimitives, _theme: UITheme, sim, rid: String, rmeta: Dictionary, owner_cid: String, live_rp: Dictionary, body: Rect2) -> void:
	var pop_m: float = float(live_rp.get("pop_m", rmeta.get("population", 0.1)))
	var sol_v: float = float(live_rp.get("sol", sim.countries.get(owner_cid, {}).get("sol", 8.5)))
	var lit_v: float = float(live_rp.get("lit", sim.countries.get(owner_cid, {}).get("literacy", 0.25)))
	if lit_v <= 1.0:
		lit_v *= 100.0
	var rad_v: float = float(live_rp.get("rad", pop_m * 14000.0))
	var loy_v: float = float(live_rp.get("loy", pop_m * 11000.0))
	var qual_v: float = float(live_rp.get("qual", 0.25)) * 100.0
	var mig_raw = sim.region_migration_info(rid)
	var mig_k: float = float(mig_raw.get("net_k", 0.0)) if mig_raw is Dictionary else float(mig_raw) * 1000.0
	var r_prof_wk: float = float(sim.region_profits.get(rid, 0.0))
	var r_mapi_pct: int = int(round(clampf(float(sim.market_access.get(rid, sim.mapi_score)), 0.35, 1.0) * 100.0))
	var lab_f: float = float(sim.region_labor_factor.get(rid, 1.0))
	var lab_lbl: String = "紧缺涨薪" if lab_f > 1.12 else ("过剩压薪" if lab_f < 0.90 else "供需均衡")

	var top := Rect2(body.position.x, body.position.y, body.size.x, 52.0)
	prim.panel(top, UITheme.INSET, UITheme.LINE)
	prim.text(_theme.ellipsis("人口 %.2fM · 生活水平 %.1f · 识字 %.1f%% · 资质 %.0f%% · 激/忠 %.0f/%.0f千" % [pop_m, sol_v, lit_v, qual_v, rad_v / 1000.0, loy_v / 1000.0], top.size.x - 24.0, 11, "body"), top.position + Vector2(12.0, 21.0), 11, UITheme.BRIGHT)
	prim.text(_theme.ellipsis("区域周盈 £%+.0f · 市场通达 %d%% · 消费物价 %d%% · 净迁移 %+.1f千/年 · 劳动力%s×%.2f" % [r_prof_wk, r_mapi_pct, int(round(float(sim.pop_economy_summary.get("demo", {}).get("basket_ratio", 1.0)) * 100.0)), mig_k, lab_lbl, lab_f], top.size.x - 24.0, 10, "body"), top.position + Vector2(12.0, 40.0), 10, UITheme.BRASS_BRIGHT)

	var col_w := (body.size.x - 12.0) * 0.5
	var left_c := Rect2(body.position.x, top.end.y + 8.0, col_w, body.end.y - top.end.y - 8.0)
	var right_c := Rect2(body.position.x + col_w + 12.0, top.end.y + 8.0, col_w, body.end.y - top.end.y - 8.0)
	prim.glass_card(left_c, UITheme.BRASS, true)
	prim.glass_card(right_c, UITheme.BLUE, true)

	prim.text("15 阶层职业分布 (单位: 万人 / 占比)", left_c.position + Vector2(12.0, 22.0), 13, UITheme.BRIGHT, "display")
	var strata: Array = live_rp.get("strata", [])
	var prof_rows: Array = []
	if strata.size() == Data.PROF_ORDER.size():
		for pi in range(Data.PROF_ORDER.size()):
			var cnt_m: float = float(strata[pi])
			if cnt_m > 0.0001:
				prof_rows.append({"id": Data.PROF_ORDER[pi], "val": cnt_m})
	else:
		# Non-mutating display estimate for foreign/unpopulated regions
		var urb: float = clampf(lit_v * 0.005, 0.05, 0.45)
		prof_rows = [
			{"id": "peasants", "val": pop_m * (0.68 - urb * 0.6)},
			{"id": "farmers", "val": pop_m * 0.14},
			{"id": "laborers", "val": pop_m * (0.10 + urb * 0.25)},
			{"id": "machinists", "val": pop_m * urb * 0.18},
			{"id": "shopkeepers", "val": pop_m * 0.03},
			{"id": "clergymen", "val": pop_m * 0.02},
			{"id": "soldiers", "val": pop_m * 0.02},
			{"id": "aristocrats", "val": pop_m * 0.01},
		]
	prof_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.val) > float(b.val))
	var py := left_c.position.y + 34.0
	for pri in range(mini(9, prof_rows.size())):
		var pr: Dictionary = prof_rows[pri]
		var pid: String = str(pr.id)
		var pspec: Dictionary = Data.POP_TYPES.get(pid, {})
		var share_pct: float = float(pr.val) / maxf(pop_m, 0.001) * 100.0
		var col_p := Color(str(pspec.get("color", "8fa898")))
		prim.progress_row(Rect2(left_c.position.x + 12.0, py, left_c.size.x - 24.0, 26.0), "%s (%s)" % [str(pspec.get("name", pid)), str(pspec.get("tier", "下层"))], clampf(share_pct / 75.0, 0.02, 1.0), col_p, "%.1f万 (%.1f%%)" % [float(pr.val) * 100.0, share_pct])
		py += 31.0

	prim.text("本州文化本土、族群构成与接纳度", right_c.position + Vector2(12.0, 22.0), 13, UITheme.BRIGHT, "display")
	var home_banner := Rect2(right_c.position.x + 12.0, right_c.position.y + 30.0, right_c.size.x - 24.0, 26.0)
	prim.panel(home_banner, UITheme.INSET, UITheme.BRASS)
	prim.text(_theme.ellipsis("★ 地块文化本土: %s（本土族群抗同化+85% · 本地接纳+10）" % sim.region_homelands_text(rid, 4), home_banner.size.x - 16.0, 11, "body"), home_banner.position + Vector2(8.0, 17.5), 11, UITheme.BRASS_BRIGHT)
	var cults: Array = live_rp.get("cultures", rmeta.get("cultures", []))
	var rels: Array = live_rp.get("religions", rmeta.get("religions", []))
	var owner_prims: Array[String] = sim.primary_cultures(owner_cid)
	var owner_srel: String = sim.state_religion(owner_cid)
	var cy := home_banner.end.y + 18.0
	prim.text("文化群体与接纳等级（所属国主流: %s）:" % sim.primary_cultures_text(owner_cid), Vector2(right_c.position.x + 12.0, cy), 11, UITheme.BRASS_BRIGHT)
	cy += 6.0
	if cults.is_empty():
		prim.text("主要本土文化群体 (约100%)", Vector2(right_c.position.x + 16.0, cy + 16.0), 11, UITheme.TEXT)
		cy += 26.0
	else:
		for ci in range(mini(4, cults.size())):
			var ce = cults[ci]
			var cid_raw := str(ce[0]) if (ce is Array and ce.size() >= 1) else str(ce)
			var cname_c := Data.culture_name(cid_raw)
			var c_w := float(ce[1]) * 100.0 if (ce is Array and ce.size() >= 2) else 100.0
			var c_sc: int = NationalitiesEngine.culture_acceptance_score(sim, cid_raw, owner_cid, rid)
			var t_info: Dictionary = NationalitiesEngine.acceptance_tier_info(c_sc)
			var is_home: bool = sim.is_homeland_of(rid, cid_raw)
			var is_prim: bool = cid_raw in owner_prims
			var home_tag: String = " ★本土" if is_home else ""
			var tier_tag: String = "主流·100" if is_prim else "%s·%d" % [str(t_info.get("name", "疏离")), c_sc]
			var row_col := Color(str(t_info.get("color", "dfc07a")))
			prim.progress_row(Rect2(right_c.position.x + 12.0, cy, right_c.size.x - 24.0, 24.0), "%s%s [%s]" % [cname_c, home_tag, tier_tag], clampf(c_w / 100.0, 0.02, 1.0), row_col, "%.1f%%" % c_w)
			cy += 27.0
	cy += 8.0
	prim.text("宗教信仰与国教关系（所属国国教: %s）:" % sim.state_religion_text(owner_cid), Vector2(right_c.position.x + 12.0, cy), 11, UITheme.BLUE)
	cy += 6.0
	if rels.is_empty():
		prim.text("传统主导信仰群体 (约100%)", Vector2(right_c.position.x + 16.0, cy + 16.0), 11, UITheme.TEXT)
	else:
		for ri in range(mini(3, rels.size())):
			if cy + 24.0 > right_c.end.y - 6.0:
				break
			var re = rels[ri]
			var rid_raw := str(re[0]) if (re is Array and re.size() >= 1) else str(re)
			var rname_c := Data.religion_name(rid_raw)
			var r_w := float(re[1]) * 100.0 if (re is Array and re.size() >= 2) else 100.0
			var r_sc: int = NationalitiesEngine.religion_acceptance_score(sim, rid_raw, owner_cid)
			var r_delta: int = NationalitiesEngine.religion_acceptance_delta(sim, rid_raw, owner_cid)
			var is_srel: bool = (rid_raw == owner_srel)
			var r_tag: String = "官方国教 %+d" % r_delta if is_srel else ("宽容 %+d" % r_delta if r_sc >= 60 else "受限 %+d" % r_delta)
			var r_col := UITheme.BLUE if is_srel else (UITheme.GREEN if r_sc >= 80 else UITheme.AMBER)
			prim.progress_row(Rect2(right_c.position.x + 12.0, cy, right_c.size.x - 24.0, 24.0), "%s [%s]" % [rname_c, r_tag], clampf(r_w / 100.0, 0.02, 1.0), r_col, "%.1f%%" % r_w)
			cy += 27.0


static func _draw_state_market_tab(main, prim: UIPrimitives, _theme: UITheme, sim, rid: String, rmeta: Dictionary, body: Rect2) -> void:
	var mapi: float = clampf(float(sim.market_access.get(rid, sim.mapi_score)), 0.35, 1.0)
	var top := Rect2(body.position.x, body.position.y, body.size.x, 44.0)
	prim.panel(top, UITheme.INSET, UITheme.BRASS)
	prim.text("本州市场价格与区域折溢价机制 · 通达度 %d%%（缺口部分受 %.0f%% 本地供需折溢影响）" % [int(round(mapi * 100.0)), (1.0 - mapi) * 100.0], top.position + Vector2(12.0, 27.0), 11, UITheme.BRIGHT)

	var blds: Dictionary = sim.buildings.get(rid, {})
	var res_name: String = str(rmeta.get("resource", ""))
	var raw_keys := ["grain", "clothes", "furniture", "wood", "coal", "iron", "tools", "steel", "fabric", "paper", "sulfur", "fertilizer", "engines", "oil", "electricity", "arms"]
	var keys: Array[String] = []
	for gk in raw_keys:
		var gs_chk: Dictionary = sim.goods.get(gk, {})
		if float(gs_chk.get("supply", 0.0)) >= 0.5 or float(gs_chk.get("demand", 0.0)) >= 0.5:
			keys.append(gk)
	if keys.is_empty():
		keys = ["grain", "clothes", "wood", "iron"]
	var vis_rows := clampi(int((body.size.y - 78.0) / 36.0), 5, 9)
	var total_rows := keys.size()
	var start_row := clampi(int(main.modal_market_page), 0, maxi(0, total_rows - vis_rows))
	main.modal_market_page = start_row
	var ry := top.end.y + 8.0
	for idx in range(start_row, mini(start_row + vis_rows, keys.size())):
		var gid: String = keys[idx]
		var gspec: Dictionary = sim.goods.get(gid, Data.GOODS.get(gid, {}))
		var nat_p: float = float(gspec.get("price", gspec.get("base", 20.0)))
		var chg: float = float(gspec.get("change", 0.0))
		var local_out := 0.0
		for bk in blds:
			var lvl := int(blds[bk])
			if lvl > 0:
				var out_dict: Dictionary = Data.BUILDINGS.get(str(bk), {}).get("out", {})
				if out_dict.has(gid):
					local_out += float(out_dict[gid]) * float(lvl) * (1.25 if Data.has_resource_affinity(res_name, str(bk)) else 1.0)
		var local_bias: float = -0.14 if local_out > 0.0 else 0.12
		var local_p: float = nat_p * mapi + nat_p * (1.0 + local_bias) * (1.0 - mapi)
		var row := Rect2(body.position.x, ry, body.size.x, 31.0)
		prim.panel(row, UITheme.CARD, UITheme.LINE)
		var gtex_m: Texture2D = prim.theme.good_texture(gid) if prim.theme != null else null
		if gtex_m != null:
			prim.host.draw_texture_rect(gtex_m, Rect2(row.position.x + 6.0, ry + 3.5, 24.0, 24.0), false, Color.WHITE)
		prim.text(str(gspec.get("name", gid)), Vector2(row.position.x + (36.0 if gtex_m != null else 12.0), ry + 20.0), 12, UITheme.BRIGHT)
		prim.text("本州日/周产能: %.0f" % local_out, Vector2(row.position.x + 140.0, ry + 20.0), 11, UITheme.GREEN if local_out > 0.0 else UITheme.MUTED)
		prim.text("全国市价: £%.1f (%+.0f%%)" % [nat_p, chg], Vector2(row.position.x + 310.0, ry + 20.0), 11, UITheme.RED if chg > 15.0 else UITheme.TEXT)
		prim.text("本州地方价: £%.1f" % local_p, Vector2(row.end.x - 160.0, ry + 20.0), 12, UITheme.GREEN if local_p < nat_p else UITheme.BRASS_BRIGHT, "numbers")
		ry += 35.0
	main.modal_market_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, body.end.y - 24.0, body.size.x, 22.0), start_row, vis_rows, total_rows, "set_modal_market_page", top.end.y + 8.0, keys.size(), 1)


static func _draw_state_actions_tab(prim: UIPrimitives, theme: UITheme, sim, rid: String, rmeta: Dictionary, owner_cid: String, is_owned: bool, is_dec: bool, body: Rect2) -> void:
	if is_owned:
		var dec_keys := Data.DECREES.keys()
		var active_decs: Array = sim.region_decrees.get(rid, [])
		prim.text("州级地方政令颁布（当前剩余权威值: %.0f · 本州已实施 %d 项政令）" % [sim.authority, active_decs.size()], body.position + Vector2(2.0, 16.0), 12, UITheme.BRASS_BRIGHT)
		var cw := (body.size.x - 10.0) * 0.5
		var rows_f: float = maxf(4.0, ceilf(float(dec_keys.size()) / 2.0))
		var ch := clampf((body.size.y - 34.0) / rows_f - 6.0, 50.0, 82.0)
		for i in range(dec_keys.size()):
			var did: String = str(dec_keys[i])
			var dspec: Dictionary = Data.DECREES[did]
			var is_on := did in active_decs
			var col_i := i % 2
			var row_i := int(i / 2)
			var card := Rect2(body.position.x + float(col_i) * (cw + 10.0), body.position.y + 26.0 + float(row_i) * (ch + 6.0), cw, ch)
			prim.glass_card(card, UITheme.GREEN if is_on else UITheme.LINE, true)
			prim.text("%s  (%s · %d权威)" % [str(dspec.name), str(dspec.category), int(dspec.auth)], card.position + Vector2(12.0, 21.0), 12, UITheme.BRIGHT, "display")
			var dlines := theme.wrap(str(dspec.desc), card.size.x - 118.0, 10)
			for li in range(mini(2, dlines.size())):
				prim.text(dlines[li], card.position + Vector2(12.0, 38.0 + float(li) * 14.0), 10, UITheme.TEXT)
			prim.button(Rect2(card.end.x - 94.0, card.position.y + ch * 0.5 - 14.0, 84.0, 28.0), "撤销政令" if is_on else "颁布政令", is_on, "toggle_decree", [rid, did], str(dspec.desc), "", 10, "default" if is_on else "primary")
		return

	if is_dec:
		var card := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
		prim.glass_card(card, UITheme.BRASS, true)
		var acc: Dictionary = DiplomacyEngine.state_colonization_access(sim, rid)
		var sum_c: Dictionary = DiplomacyEngine.state_colony_summary(sim, rid)
		var m_tier: int = DiplomacyEngine.region_malaria_tier(sim, rid)
		var m_lbl := "无疟疾" if m_tier == 0 else ("普通疟疾 (需奎宁)" if m_tier == 1 else "严重热带疟疾 (需抗疟预防)")
		var in_col: bool = not (sum_c.get("active_rids", []) as Array).is_empty()
		var col_prog := float(sum_c.get("progress", 0.0)) if in_col else 0.0
		var ten_v := float(sum_c.get("max_tension", sim.colonial_tension.get(rid, 0.0)))
		var st_nm := str(sum_c.get("state_name", acc.get("state_name", rmeta.get("name", rid))))
		prim.text("海外边疆整州殖民前线 · %s" % st_nm, card.position + Vector2(16.0, 24.0), 15, UITheme.BRIGHT, "display")
		prim.text("投送路线评估: %s   |   疫情环境: %s" % [str(acc.get("reason", "待检")), m_lbl], card.position + Vector2(16.0, 50.0), 12, UITheme.GREEN if bool(acc.get("ok", false)) else UITheme.RED)
		prim.progress_row(Rect2(card.position.x + 16.0, card.position.y + 72.0, card.size.x - 32.0, 30.0), "全州殖民建制控制度", col_prog / 100.0, UITheme.BRASS_BRIGHT, "%.1f%%" % col_prog)
		prim.progress_row(Rect2(card.position.x + 16.0, card.position.y + 110.0, card.size.x - 32.0, 30.0), "当地部族对抗紧张度", ten_v / 100.0, UITheme.RED if ten_v >= 70.0 else UITheme.BRASS, "%.1f%%" % ten_v)
		if in_col:
			prim.button(Rect2(card.position.x + 16.0, card.position.y + 154.0, 210.0, 34.0), "撤回全州殖民推进据点", false, "abandon_colony", [rid], "停止此整州殖民拓展并消除后续摩擦", "", 11, "danger")
		else:
			prim.button(Rect2(card.position.x + 16.0, card.position.y + 154.0, 210.0, 34.0), "启动整州殖民远征推进", not bool(acc.get("ok", false)), "start_colony", [rid], str(acc.get("reason", "派遣殖民拓殖队按完整州进驻")), "", 11, "primary" if bool(acc.get("ok", false)) else "secondary")
		return

	# Foreign sovereign state: War Play, FDI & Treaties
	var box := Rect2(body.position.x, body.position.y, body.size.x, body.size.y)
	prim.glass_card(box, UITheme.RED, true)
	prim.text("外国管辖重镇 · 对 %s 地区行动选项" % str(rmeta.get("name", rid)), box.position + Vector2(16.0, 26.0), 15, UITheme.BRIGHT, "display")
	prim.text("归属主权国家: %s (对我国态度: %s)  |  当地特色资源: %s" % [sim.country_name(owner_cid), str(sim.ai_attitude(owner_cid).get("label", "中立")), str(rmeta.get("resource", "普通"))], box.position + Vector2(16.0, 52.0), 12, UITheme.TEXT)
	var play_active: bool = not sim.conflict.state.is_empty()
	var play_target: String = str(sim.conflict.state.get("target", ""))
	if play_active:
		prim.text("当前博弈对手: %s · 已列战争目标 %d 项" % [sim.country_name(play_target), sim.play_wargoals.size()], box.position + Vector2(16.0, 70.0), 10, UITheme.AMBER)
	var fdi_allowed_s: bool = (owner_cid in sim.investment_rights) or (owner_cid in sim.power_bloc.get("members", [])) or (sim.suzerain_id(owner_cid) == sim.player) or ("foreign_investment" in sim.power_bloc.get("principles", []))
	var act_x := box.position.x + 16.0
	if play_active and play_target == owner_cid:
		var can_add: bool = str(sim.conflict.state.get("phase", "")) in ["negotiation", "war"] and sim.play_wargoals.size() < 6
		if can_add:
			prim.button(Rect2(act_x, box.position.y + 78.0, 220.0, 34.0), "加入本场博弈为割地目标", false, "add_state_to_play", [rid], "把本州追加为当前外交博弈的割地战争目标，和约将一并提出", "", 10, "primary")
			act_x += 232.0
	else:
		prim.button(Rect2(act_x, box.position.y + 78.0, 220.0, 34.0), "就此州发起外交博弈", false, "modal_begin_play", [owner_cid, rid], "耗30影响力围绕%s发动领土/赔款/开放市场博弈" % str(rmeta.get("name", rid)), "", 11, "danger")
		act_x += 232.0
	if fdi_allowed_s:
		prim.button(Rect2(act_x, box.position.y + 78.0, 210.0, 34.0), "向此州跨境直投铁路", false, "modal_foreign_invest", [owner_cid, rid, "rail"], "在该外国州直接持股投资铁路并回收股息", "", 11, "primary")
		prim.button(Rect2(act_x + 220.0, box.position.y + 78.0, 210.0, 34.0), "向此州跨境直投煤矿", false, "modal_foreign_invest", [owner_cid, rid, "coal"], "在该外国州直接持股开发煤炭", "", 11, "secondary")
	prim.divider(box.position + Vector2(16.0, 130.0), box.size.x - 32.0, 0.45)
	prim.text("快捷双边条约与宗主外交互动:", box.position + Vector2(16.0, 152.0), 12, UITheme.BRASS_BRIGHT)
	prim.button(Rect2(box.position.x + 16.0, box.position.y + 166.0, 160.0, 30.0), "签/解 互惠商约", owner_cid in sim.trade_pacts, "sign_treaty", [owner_cid, "trade_pact"], Data.DIPLO_PACTS.trade_pact.desc, "", 11, "secondary")
	prim.button(Rect2(box.position.x + 186.0, box.position.y + 166.0, 160.0, 30.0), "签/解 投资协定", owner_cid in sim.investment_rights, "sign_treaty", [owner_cid, "investment_rights"], Data.DIPLO_PACTS.investment_rights.desc, "", 11, "secondary")
	prim.button(Rect2(box.position.x + 356.0, box.position.y + 166.0, 160.0, 30.0), "索/退 条约口岸", owner_cid in sim.treaty_ports, "sign_treaty", [owner_cid, "treaty_port"], Data.DIPLO_PACTS.treaty_port.desc, "", 11, "secondary")
	prim.button(Rect2(box.position.x + 526.0, box.position.y + 166.0, 190.0, 30.0), "打开所属国完整概览 →", false, "inspect_country", [owner_cid], "查看%s完整国家概览" % sim.country_name(owner_cid), "", 11, "primary")


static func _active_treaty_names(sim, cid: String) -> Array[String]:
	var tags: Array[String] = []
	if cid in sim.alliances:
		tags.append("全面军盟")
	elif cid in sim.defensive_pacts:
		tags.append("防御同盟")
	if cid in sim.guarantees:
		tags.append("独立保障")
	if cid in sim.trade_pacts:
		tags.append("互惠商约")
	if cid in sim.investment_rights:
		tags.append("跨境投权")
	if cid in sim.treaty_ports:
		tags.append("条约口岸")
	if cid in sim.bankrolls:
		tags.append("财政资助")
	if cid in sim.embargoes:
		tags.append("贸易禁运")
	if cid in sim.rivals:
		tags.append("宣称宿敌")
	if sim.truces.has(cid):
		tags.append("休战(%d周)" % int(sim.truces[cid]))
	return tags


static func _foreign_bloc_label(sim, cid: String) -> String:
	if cid in sim.power_bloc.get("members", []) or str(sim.power_bloc.get("leader", "")) == cid:
		return "%s (%s)" % [str(sim.power_bloc.get("name", "势力集团")), str(Data.BLOC_IDENTITIES.get(sim.power_bloc.get("identity", ""), {}).get("name", "国际集团"))]
	for leader_id in Data.INITIAL_BLOCS:
		var bspec: Dictionary = Data.INITIAL_BLOCS[leader_id]
		if str(leader_id) == cid or (cid in bspec.get("members", [])):
			return "%s (主导: %s)" % [str(bspec.get("name", "势力集团")), sim.country_name(str(leader_id))]
	return "尚未加入主要势力集团"

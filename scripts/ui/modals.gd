extends RefCounted
## Imperial modal overlays: Illustrated Newspaper Events, 1836 Map-Pick Country Selection, Help, About, and Campaign Menu.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const Outliner = preload("res://scripts/ui/outliner.gd")
const CountryStateModals = preload("res://scripts/ui/country_state_modals.gd")


static func draw(main, prim: UIPrimitives, theme: UITheme) -> void:
	var active_modal: String = main.modal if main.modal != "" else str(main.get("_closing_modal"))
	if active_modal == "":
		return
	var sim = main.sim
	var view := Vector2(1600.0, 1000.0)
	if prim.host != null and prim.host.size.x > 0.0:
		view = prim.host.size

	# Fullscreen dimmed backdrop (overscanned to cover layer during scale-in pop)
	# 选国改为地图点选：不画全屏遮罩、不注册全屏按钮，保持地图可见且左键可直达选国。
	if active_modal != "country_select":
		var full := Rect2(Vector2.ZERO, view)
		prim.host.draw_rect(full.grow(120.0), Color(0.02, 0.04, 0.05, 0.72))
		var close_act := "noop" if active_modal in ["event", "civil_war_crisis"] else "close_modal"
		prim.register_button(full, close_act, [], "")

	match active_modal:
		"event":
			_draw_event_modal(main, prim, theme, sim, view)
		"civil_war_crisis":
			_draw_civil_war_crisis_modal(main, prim, theme, sim, view)
		"war_treaty":
			_draw_war_treaty_modal(main, prim, theme, sim, view)
		"play_goals":
			_draw_play_goals_modal(main, prim, theme, sim, view)
		"country_overview":
			CountryStateModals.draw_country_modal(main, prim, theme, sim, view)
		"state_overview":
			CountryStateModals.draw_state_modal(main, prim, theme, sim, view)
		"country_select":
			_draw_country_select(main, prim, theme, sim, view)
		"help":
			_draw_help_modal(prim, theme, view)
		"about":
			_draw_about_modal(prim, theme, view)
		"load":
			_draw_load_modal(prim, theme, view)
		"new":
			_draw_new_modal(prim, theme, view)
		"menu":
			_draw_menu_modal(prim, sim, view)
		"battle_details":
			_draw_battle_details(main, prim, theme, sim, view)
		"strait_detail":
			_draw_strait_detail_modal(main, prim, theme, sim, view)


static func _centered_rect(view: Vector2, w: float, h: float) -> Rect2:
	var fw: float = minf(w, maxf(view.x - 40.0, 320.0))
	var fh: float = minf(h, maxf(view.y - 40.0, 260.0))
	return Rect2((view.x - fw) * 0.5, (view.y - fh) * 0.5, fw, fh)


# 维多利亚3式外交博弈：谈判期 / 战争期间随时追加与撤销战争目标。
static func _draw_play_goals_modal(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var rect := _centered_rect(view, 760.0, 560.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "外交博弈 · 战争目标与博弈推演", true, "close_modal", [], "scales")
	var st: Dictionary = sim.conflict.state
	var inner := Rect2(rect.position.x + 20.0, rect.position.y + 56.0, rect.size.x - 40.0, rect.size.y - 112.0)
	prim.panel(inner, UITheme.INSET, UITheme.LINE)
	var esc_phase: String = str(st.get("escalation_phase", "opening"))
	var target_cid: String = str(st.get("target", ""))
	var esc_lbls := {
		"opening": "博弈初期 (Opening)",
		"maneuvering": "穿梭博弈 (Maneuvering)",
		"countdown": "终局倒计时 (Countdown)",
		"war": "全面战争 (War)",
		"settlement": "停战谈判"
	}
	var phase_lbl: String = str(esc_lbls.get(esc_phase, "谈判期")) if str(st.get("phase", "")) == "negotiation" else ("全面战争" if str(st.get("phase", "")) == "war" else "停战和谈")
	var cur_m: float = float(st.get("maneuvers", 100.0))
	prim.text("对手: %s · 阶段: %s · 博弈点数(Maneuvers): %.0f · 恶名: %.1f · 已列目标: %d/6" % [sim.country_name(str(st.get("target", ""))), phase_lbl, cur_m, float(sim.infamy), sim.play_wargoals.size()], inner.position + Vector2(14.0, 22.0), 11, UITheme.BRASS_BRIGHT, "display")
	var y: float = inner.position.y + 40.0
	for gi in range(sim.play_wargoals.size()):
		var g: Dictionary = sim.play_wargoals[gi]
		var row := Rect2(inner.position.x + 12.0, y, inner.size.x - 24.0, 30.0)
		prim.panel(row, UITheme.CARD, UITheme.BRASS if bool(g.get("primary", false)) else UITheme.LINE)
		prim.text("%d." % (gi + 1), row.position + Vector2(9.0, 20.0), 11, UITheme.MUTED, "numbers")
		prim.text(theme.ellipsis(sim.play_wargoal_label(g), row.size.x - 170.0, 11, "body"), row.position + Vector2(32.0, 20.0), 11, UITheme.BRIGHT)
		if bool(g.get("primary", false)):
			prim.text("首要目标 (Primary) · 让步必割", row.position + Vector2(row.size.x - 160.0, 20.0), 10, UITheme.MUTED)
		else:
			prim.button(Rect2(row.end.x - 84.0, row.position.y + 3.0, 76.0, 24.0), "撤销", false, "remove_play_wargoal", [gi], "撤回该附加目标：返还60%博弈点数；40%恶名不退", "", 10, "danger")
		y += 33.0
	y += 4.0
	prim.host.draw_line(Vector2(inner.position.x + 14.0, y), Vector2(inner.end.x - 14.0, y), UITheme.LINE, 1.0)
	y += 14.0
	prim.text("追加战争目标（消耗博弈点数，谈判期与战争期间均可追加）：", Vector2(inner.position.x + 14.0, y), 11, UITheme.BRASS_BRIGHT)
	y += 14.0
	var rows_def: Array = [
		["conquer", "take_treaty_port", "return_state", "annex_country", "make_puppet", "make_dominion"],
		["reparations", "open_market", "ban_slavery", "humiliation", "cut_down_to_size", "liberate_subject"]
	]
	var can_add: bool = str(st.get("phase", "")) in ["negotiation", "war"] and sim.play_wargoals.size() < 6 and esc_phase != "countdown"
	var next_rid: String = sim.next_conquer_candidate()
	var listed_wid: Dictionary = {}
	for g in sim.play_wargoals:
		listed_wid[str(g.get("type", ""))] = true
	var bw: float = (inner.size.x - 28.0 - 5.0 * 6.0) / 6.0
	for r_i in range(rows_def.size()):
		var cur_row_keys: Array = rows_def[r_i]
		for ki in range(cur_row_keys.size()):
			var wid: String = cur_row_keys[ki]
			var wg: Dictionary = Data.WARGOALS.get(wid, {})
			var m_need: float = float(wg.get("maneuvers", 15))
			var is_ter: bool = wid in ["conquer", "return_state", "take_treaty_port"]
			var region_arg: String = next_rid if is_ter else ""
			var already_have: bool = not is_ter and listed_wid.has(wid)
			var req_chk: Dictionary = sim.wargoal_requires_met(wid, target_cid, region_arg)
			var req_met: bool = bool(req_chk.get("met", true))
			var enabled: bool = can_add and not already_have and cur_m >= m_need and (not is_ter or next_rid != "") and req_met
			var tip_s: String = "【%s】%s\n消耗博弈点: %.0f · 恶名: +%.1f（随目标州人口上浮，最高2倍）" % [str(wg.get("name", wid)), str(wg.get("desc", "")), m_need, sim._wargoal_infamy(wid, (next_rid if (is_ter and next_rid != "") else region_arg)) * 0.45]
			if is_ter and next_rid != "":
				tip_s += "\n目标州域: %s" % str(sim.regions_meta.get(next_rid, {}).get("name", next_rid))
			if esc_phase == "countdown":
				tip_s += "\n(博弈进入倒计时，锁定追加)"
			elif cur_m < m_need:
				tip_s += "\n(博弈点数不足)"
			elif not req_met:
				tip_s += "\n(前置未满足: %s)" % str(req_chk.get("reason", ""))
			var btn_style: String = "default" if already_have else ("primary" if enabled else "disabled")
			prim.button(Rect2(inner.position.x + 14.0 + float(ki) * (bw + 6.0), y, bw, 28.0), "＋%s" % str(wg.get("name", wid)), false, "add_play_wargoal" if enabled else "", [wid, region_arg], tip_s, "", 10, btn_style)
		y += 34.0
	prim.text(theme.ellipsis("机制：博弈初期与穿梭期可追加目标；倒计时阶段将锁定交涉。弱方劣势过大时可在倒计时选择主动让步（只割让首要目标）。", inner.size.x - 28.0, 10, "body"), inner.position + Vector2(14.0, inner.size.y - 32.0), 10, UITheme.MUTED)
	prim.text(theme.ellipsis("若敌我兵力悬殊，可随时使用「妥协退让」脱身，避免无谓战争损耗与死伤。", inner.size.x - 28.0, 10, "body"), inner.position + Vector2(14.0, inner.size.y - 16.0), 10, UITheme.MUTED)


static func _draw_war_treaty_modal(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var t: Dictionary = sim.pending_treaty
	if t.is_empty():
		return
	var rect := _centered_rect(view, 560.0, 400.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "战后和约 · " + str(t.get("title", "和约")), true, "reject_treaty", [], "scales")
	var inner := Rect2(rect.position.x + 22.0, rect.position.y + 58.0, rect.size.x - 44.0, rect.size.y - 116.0)
	prim.paper_card(inner)
	var ws: float = float(t.get("war_score", 0.0))
	prim.text("战场态势评分 %.0f/100（占领度+双方战争支持差）" % ws, inner.position + Vector2(14.0, 24.0), 12, UITheme.BRASS_BRIGHT, "display")
	var y := inner.position.y + 48.0
	var lines: Array = []
	# 按博弈期间确定的战争目标清单逐条列示和约条款。
	var goals: Array = t.get("wargoals", [])
	if not goals.is_empty():
		for g_v in goals:
			lines.append("· 战争目标：%s" % sim.play_wargoal_label(g_v))
	elif bool(t.get("cede_goal", false)):
		var gr: String = str(t.get("goal_region", ""))
		lines.append("· 割让领土：%s 并入我国版图" % str(sim.regions_meta.get(gr, {}).get("name", gr)))
	else:
		lines.append("· 领土：维持现有边界不变")
	var rep: float = float(t.get("reparations", 0.0))
	if rep > 0.0:
		var rep_note: String = "延续执行中（不重复计）" if bool(t.get("reparations_continues", false)) else "对方每周支付，持续260周"
		lines.append("· 战争赔款：%s £%.0f/周" % [rep_note, rep])
	var ind: float = float(t.get("indemnity", 0.0))
	if ind > 0.0:
		lines.append("· 我方赔款：一次性支付 £%.0f" % ind)
	lines.append("· 停战协定：双方停战 %d 周" % int(t.get("truce_weeks", 26)))
	for li in range(mini(lines.size(), 9)):
		prim.text(theme.ellipsis(str(lines[li]), inner.size.x - 28.0, 12, "body"), Vector2(inner.position.x + 14.0, y), 12, UITheme.INK)
		y += 24.0
	prim.text(theme.ellipsis("签订后战争立即结束并记入国家日志；拒绝则战争继续。", inner.size.x - 28.0, 10, "body"), Vector2(inner.position.x + 14.0, inner.end.y - 20.0), 10, UITheme.INK_MUTED)
	var bw := (rect.size.x - 58.0) * 0.5
	prim.button(Rect2(rect.position.x + 22.0, rect.end.y - 46.0, bw, 34.0), "签订和约 ✒", false, "sign_war_treaty", [], "接受条款，结束战争", "scales", 13, "primary")
	prim.button(Rect2(rect.position.x + 30.0 + bw, rect.end.y - 46.0, bw, 34.0), "拒绝·继续作战", false, "reject_treaty", [], "拒绝条款，战争继续", "", 13, "secondary")


static func _event_visual_style(ev: Dictionary) -> Dictionary:
	var cat: String = str(ev.get("category", ""))
	if cat == "":
		var tag_s: String = str(ev.get("tag", ""))
		if "立法推进" in tag_s:
			cat = "law_advance"
		elif "立法辩论" in tag_s:
			cat = "law_debate"
		elif "立法" in tag_s:
			cat = "law_stall"
		elif "大选" in tag_s:
			cat = "election"
		elif "经济" in tag_s or "财政" in tag_s:
			cat = "economy"
		elif "殖民" in tag_s:
			cat = "colonial"
		elif "外交" in tag_s:
			cat = "diplomacy"
		else:
			cat = "society"
	match cat:
		"law_advance":
			return {"accent": UITheme.GREEN, "icon": "law", "tint": Color(0.68, 0.96, 0.78, 0.92), "badge": "议会推进"}
		"law_debate":
			return {"accent": UITheme.BRASS_BRIGHT, "icon": "law", "tint": Color(0.98, 0.90, 0.72, 0.92), "badge": "议会辩论"}
		"law_stall":
			return {"accent": UITheme.RED, "icon": "law", "tint": Color(0.98, 0.74, 0.72, 0.92), "badge": "议会僵局"}
		"election":
			return {"accent": UITheme.BLUE, "icon": "politics", "tint": Color(0.76, 0.88, 1.0, 0.92), "badge": "大选造势"}
		"economy":
			return {"accent": UITheme.BRASS_BRIGHT, "icon": "factory", "tint": Color(0.96, 0.90, 0.78, 0.92), "badge": "国计财经"}
		"colonial":
			return {"accent": Color("d4745c"), "icon": "globe", "tint": Color(0.96, 0.80, 0.72, 0.92), "badge": "边疆拓殖"}
		"diplomacy":
			return {"accent": Color("6da3d1"), "icon": "diplomacy", "tint": Color(0.80, 0.90, 0.98, 0.92), "badge": "外交照会"}
		_:
			return {"accent": Color("54ba91"), "icon": "people", "tint": Color(0.84, 0.95, 0.88, 0.92), "badge": "社会民生"}


static func _effect_chip_color(seg: String) -> Color:
	var has_plus: bool = "+" in seg or "上升" in seg or "改善" in seg or "增加" in seg or "缓和" in seg or "瓦解" in seg or "回暖" in seg or "回升" in seg or "提高" in seg or "提升" in seg or "微升" in seg
	var has_minus: bool = "-" in seg or "下降" in seg or "恶化" in seg or "受损" in seg or "回落" in seg or "流失" in seg or "消耗" in seg or "压低" in seg
	var bad_metric: bool = "激进" in seg or "恶名" in seg or "停滞" in seg or "赤字" in seg or "伤亡" in seg or "危机" in seg or "紧张" in seg
	if bad_metric:
		if has_plus and not ("激进派缓和" in seg or "激进派 -" in seg or "激进派大幅下降" in seg or "激进派微降" in seg or "激进派明显缓和" in seg or "紧张度大降" in seg or "紧张度下降" in seg or "紧张略降" in seg or "紧张大降" in seg):
			return UITheme.RED
		if has_minus or "缓和" in seg or "大降" in seg or "略降" in seg or "瓦解" in seg:
			return UITheme.GREEN
		if "上升" in seg:
			return UITheme.RED
	if "受损" in seg or "恶化" in seg or "回落" in seg or "流失" in seg:
		return UITheme.RED
	if has_minus and not has_plus:
		return UITheme.RED
	if has_plus:
		return UITheme.GREEN
	return UITheme.BRASS_BRIGHT


static func _draw_event_modal(_main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var ev: Dictionary = sim.active_event
	if ev.is_empty():
		return
	var has_c: bool = str(ev.get("c", "")) != ""
	var modal_h: float = 616.0 if has_c else 544.0
	var rect := _centered_rect(view, 668.0, modal_h)
	prim.register_button(rect, "noop", [], "")
	var style: Dictionary = _event_visual_style(ev)
	var accent: Color = style["accent"]
	var crest_icon: String = str(style["icon"])
	prim.ornate_panel(rect, str(ev.get("title", "帝国重大事件")), false, "switch_tab", ["overview"], crest_icon)

	var inner := Rect2(rect.position.x + 18.0, rect.position.y + 50.0, rect.size.x - 36.0, rect.size.y - 66.0)
	# 维多利亚3画报栏头 + 类别纹章 + 局势标签
	var art_rect := Rect2(inner.position.x, inner.position.y, inner.size.x, 120.0)
	prim.host.draw_rect(art_rect, Color("141d1e"))
	if theme.harbor_tex != null:
		prim.host.draw_texture_rect_region(theme.harbor_tex, art_rect, Rect2(0.0, 140.0, 1200.0, 240.0), style["tint"])
	prim.host.draw_rect(Rect2(art_rect.position.x, art_rect.position.y, 4.0, art_rect.size.y), accent)
	prim.host.draw_rect(Rect2(art_rect.position.x, art_rect.end.y - 34.0, art_rect.size.x, 34.0), Color(0.04, 0.06, 0.08, 0.80))
	prim.host.draw_rect(art_rect, accent, false, 1.4)

	var crest_c := Vector2(art_rect.position.x + 30.0, art_rect.position.y + 44.0)
	prim.host.draw_circle(crest_c, 20.0, Color(0.07, 0.10, 0.11, 0.90))
	prim.host.draw_arc(crest_c, 20.0, 0.0, TAU, 24, accent, 1.6, true)
	theme.icon(prim.host, crest_icon, crest_c, 0.62, accent)

	var pill_lbl: String = str(style["badge"])
	var pw: float = theme.measure(pill_lbl, 11, "body") + 16.0
	var pill_r := Rect2(art_rect.end.x - pw - 10.0, art_rect.position.y + 10.0, pw, 22.0)
	prim.host.draw_rect(pill_r, Color(0.06, 0.08, 0.10, 0.86))
	prim.host.draw_rect(pill_r, accent, false, 1.1)
	prim.center_text(pill_lbl, pill_r, 11, accent.lightened(0.18))

	var law_id: String = str(ev.get("law_id", ""))
	var ctx_parts: Array[String] = [sim.date_text(), str(ev.get("tag", "国政要闻"))]
	if law_id != "" and Data.LAWS.has(law_id):
		ctx_parts.append("议案《%s》" % str(Data.LAWS[law_id].get("name", law_id)))
	elif str(ev.get("state_id", "")) != "" and sim.regions_meta.has(str(ev.get("state_id", ""))):
		ctx_parts.append("事发地：%s" % str(sim.regions_meta[str(ev.get("state_id", ""))].get("name", "")))
	prim.text(theme.ellipsis("  ·  ".join(ctx_parts), art_rect.size.x - 24.0, 12, "display"), Vector2(art_rect.position.x + 12.0, art_rect.end.y - 11.0), 12, UITheme.BRASS_BRIGHT, "display", true)

	# 羊皮纸报刊正文与历史卷首引言
	var opt_count: int = 3 if has_c else 2
	var card_h: float = 62.0
	var card_gap: float = 6.0
	var opts_total_h: float = float(opt_count) * card_h + float(opt_count - 1) * card_gap
	var opt_y: float = inner.end.y - opts_total_h
	var paper_rect := Rect2(inner.position.x, art_rect.end.y + 8.0, inner.size.x, maxf(96.0, opt_y - art_rect.end.y - 16.0))
	prim.paper_card(paper_rect)
	var y: float = paper_rect.position.y + 20.0
	var flavor_txt: String = str(ev.get("flavor", ""))
	if flavor_txt != "":
		var fl_lines := theme.wrap(flavor_txt, paper_rect.size.x - 32.0, 11)
		for fl in fl_lines:
			if y > paper_rect.end.y - 44.0:
				break
			prim.text(fl, Vector2(paper_rect.position.x + 14.0, y), 11, Color("6b512c"))
			y += 16.0
		prim.host.draw_line(Vector2(paper_rect.position.x + 14.0, y - 4.0), Vector2(paper_rect.end.x - 14.0, y - 4.0), Color(0.42, 0.34, 0.22, 0.28), 1.0)
		y += 10.0

	var lines := theme.wrap(str(ev.get("body", "")), paper_rect.size.x - 28.0, 13)
	for l in lines:
		if y > paper_rect.end.y - 8.0:
			break
		prim.text(l, Vector2(paper_rect.position.x + 14.0, y), 13, UITheme.INK)
		y += 19.0

	# 维多利亚3双选或三选黄铜抉择卡 + 分色效果徽标条
	var opts := [
		{"title": str(ev.get("a", "批准实行")), "eff": str(ev.get("a_effect", "")), "idx": 0},
		{"title": str(ev.get("b", "暂且搁置")), "eff": str(ev.get("b_effect", "")), "idx": 1},
	]
	if has_c:
		opts.append({"title": str(ev.get("c", "折衷处断")), "eff": str(ev.get("c_effect", "")), "idx": 2})

	for opt in opts:
		var br := Rect2(inner.position.x, opt_y, inner.size.x, card_h)
		var oi: int = int(opt.idx)
		var hovered := prim.button(br, "", false, "choose_event", [oi], "作出这一历史抉择", "", 13, "primary" if oi == 0 else "secondary")
		var num_badge := "[%d]" % (oi + 1)
		prim.text(num_badge, br.position + Vector2(12.0, 22.0), 12, accent if oi == 0 else UITheme.BRASS, "numbers", true)
		prim.text(theme.ellipsis(str(opt.title), br.size.x - 52.0, 14, "display"), br.position + Vector2(40.0, 22.0), 14, UITheme.BRASS_BRIGHT if hovered else UITheme.BRIGHT, "display", true)
		var eff_raw: String = str(opt.eff)
		var eff_parts := eff_raw.replace("；", " · ").split(" · ")
		var cx: float = br.position.x + 14.0
		var cy: float = br.position.y + 33.0
		for seg_raw in eff_parts:
			var seg: String = str(seg_raw).strip_edges()
			if seg == "":
				continue
			var scol: Color = _effect_chip_color(seg)
			var avail_chip: float = br.end.x - 14.0 - cx
			if avail_chip < 44.0:
				break
			var disp_seg: String = theme.ellipsis(seg, avail_chip - 12.0, 10, "body")
			var cw: float = theme.measure(disp_seg, 10, "body") + 10.0
			var cr := Rect2(cx, cy, cw, 20.0)
			prim.host.draw_rect(cr, Color(scol.r, scol.g, scol.b, 0.14))
			prim.host.draw_rect(cr, Color(scol.r, scol.g, scol.b, 0.50), false, 1.0)
			prim.center_text(disp_seg, cr, 10, scol.lightened(0.24))
			cx += cw + 6.0
		opt_y += card_h + card_gap


const CONTINENT_OVERRIDES := {
	"TUR": "mideast_africa", "PER": "mideast_africa", "EGY": "mideast_africa",
	"KZH": "asia", "OZH": "asia", "UZH": "asia", "KHI": "asia", "KOK": "asia",
	"HAW": "asia",
}


static func country_continent(cid: String, m: Dictionary, regions_meta: Dictionary) -> String:
	if CONTINENT_OVERRIDES.has(cid):
		return CONTINENT_OVERRIDES[cid]
	var mc := str(m.get("continent", ""))
	if mc in ["europe", "americas", "mideast_africa", "asia"]:
		return mc
	var def_r: String = str(m.get("default_region", ""))
	var rm: Dictionary = regions_meta.get(def_r, {})
	var ctr = rm.get("center", [0.0, 0.0])
	var lon := float(ctr[0]) if ctr is Array and ctr.size() >= 2 else 0.0
	var lat := float(ctr[1]) if ctr is Array and ctr.size() >= 2 else 0.0
	if lon < -28.0:
		return "americas"
	if lon <= 63.0 and lat < 36.5:
		return "mideast_africa"
	if lon <= 60.0 and lat >= 36.5:
		return "europe"
	return "asia"


static func _draw_country_select(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	# 地图点选选国：左键点击地图国家由 main.gd 写入 preview_country（松散部落已被过滤）。
	# 这里只画右侧紧凑确认面板，不遮挡地图；面板随 preview_country 每帧即时刷新。
	var preview_id: String = str(main.get("preview_country"))
	var m: Dictionary = sim.countries.get(preview_id, {})
	if m.is_empty() or bool(m.get("decentralized", false)):
		preview_id = str(sim.player)
		m = sim.countries.get(preview_id, {})
	var valid: bool = not m.is_empty() and not bool(m.get("decentralized", false))
	var can_close: bool = bool(main.campaign_started)

	# 开局选国大厅（尚未进入战役、顶栏HUD未显示时）：在左上角展示帝国徽章与游戏主标题铭牌
	if not can_close:
		var brand_rect := Rect2(20.0, 16.0, 368.0, 76.0)
		prim.glass_card(brand_rect, UITheme.BRASS_BRIGHT, true)
		prim.draw_game_logo(brand_rect.position + Vector2(46.0, 38.0), 30.0, false)
		prim.text("昭昭天命 · MANIFEST DESTINY", brand_rect.position + Vector2(88.0, 30.0), 17, UITheme.BRIGHT, "display", true)
		prim.text("1836 — 1936 · 维多利亚时代列强政经与外交史诗", brand_rect.position + Vector2(88.0, 50.0), 11, UITheme.BRASS_BRIGHT)
		prim.text("世界列国 · 工业革命 · 议会宪政 · 全球贸易", brand_rect.position + Vector2(88.0, 66.0), 10, UITheme.MUTED)

	# 与右侧 outliner 列同宽对齐：面板落在侧栏列内，完全不覆盖地图。
	var col := Outliner.panel_rect(view.x, view.y)
	var pw := col.size.x
	var ph := 378.0 if can_close else 338.0
	var rect := Rect2(col.position.x, maxf(86.0, (view.y - ph) * 0.5), pw, ph)
	main.set_meta("_country_pick_panel", {"cid": preview_id if valid else "", "rect": rect})
	# 面板本体拦截点击，避免隔着面板误选其下地图国家；面板之外地图完全可点。
	prim.register_button(rect, "noop", [], "")
	prim.glass_card(rect, UITheme.BRASS_BRIGHT, true)

	prim.draw_game_logo(Vector2(rect.end.x - 32.0, rect.position.y + 29.0), 17.5, false)
	prim.text("1836 · 切换执掌国家" if can_close else "1836 · 开局选择国家", rect.position + Vector2(16.0, 26.0), 15, UITheme.BRASS_BRIGHT, "display", true)
	prim.text(theme.ellipsis("点击地图上的国家以选择 · 右键平移 · 滚轮缩放", rect.size.x - 68.0, 10, "body"), rect.position + Vector2(16.0, 46.0), 10, UITheme.MUTED)
	prim.divider(Vector2(rect.position.x + 14.0, rect.position.y + 58.0), rect.size.x - 28.0, 0.45)

	if not valid:
		prim.text("尚未选择可执政的主权国家", rect.position + Vector2(16.0, 96.0), 13, UITheme.TEXT)
		prim.text("请在地图上左键点击主权国家疆域（松散部落不可直辖）。", rect.position + Vector2(16.0, 120.0), 11, UITheme.MUTED)
		prim.button(Rect2(rect.position.x + 14.0, rect.end.y - 52.0, rect.size.x - 28.0, 38.0), "开始游戏", false, "noop", [], "请先在地图上点选一个主权国家", "lock", 13, "disabled")
		return

	# 国旗 + 国名 / 政体（沿用 dossier 飘旗插槽，main.gd 负责动画同步）
	var dflag := Rect2(rect.position.x + 16.0, rect.position.y + 70.0, 78.0, 50.0)
	main.set_meta("_flag_slot_dossier", {"cid": preview_id, "rect": dflag, "meta": m})
	if Flags.is_waving_supported():
		Flags.draw_waving_socket(prim.host, dflag)
	else:
		Flags.draw_flag(prim.host, preview_id, dflag, m)
	prim.text(theme.ellipsis(str(m.get("name", preview_id)), rect.size.x - 116.0, 17, "display"), rect.position + Vector2(104.0, 92.0), 17, UITheme.BRIGHT, "display", true)
	prim.text(theme.ellipsis("%s · 首都 %s" % [str(m.get("government", "")), str(m.get("capital", "-"))], rect.size.x - 116.0, 11, "body"), rect.position + Vector2(104.0, 112.0), 11, UITheme.BRASS_BRIGHT)

	# 人口 / GDP 估算 / 军备 / 难度提示
	var stats := _country_pick_stats(sim, preview_id, m)
	var y := rect.position.y + 140.0
	prim.text("人口 %.2fM · 直辖 %d 州" % [stats.pop, stats.regions], Vector2(rect.position.x + 16.0, y), 12, UITheme.TEXT)
	prim.text("GDP 估算 " + UITheme.money(stats.gdp), Vector2(rect.position.x + 16.0, y + 22.0), 12, UITheme.BRASS_BRIGHT, "numbers")
	prim.text("陆军 %d 旅 · 海军 %d 舰 · 威望 %d" % [int(m.get("army", 0)), int(m.get("navy", 0)), int(m.get("prestige", 0))], Vector2(rect.position.x + 16.0, y + 44.0), 11, UITheme.MUTED)
	var diff := _country_difficulty_hint(m)
	prim.text(str(diff.label), Vector2(rect.position.x + 16.0, y + 66.0), 12, diff.color)

	# 观察者模式开关（默认开启，可在此或右上角随时切换为亲自执政）+「开始战役」主按钮。
	var is_obs: bool = bool(main.get("observer_mode"))
	var obs_y: float = rect.end.y - (94.0 + (44.0 if can_close else 0.0))
	var obs_lbl := "观战模式：开启（AI 自动托管）" if is_obs else "观战模式：关闭（亲自执政）"
	prim.button(Rect2(rect.position.x + 14.0, obs_y, rect.size.x - 28.0, 32.0), obs_lbl, is_obs, "toggle_observer_mode", [], "开启后将由 AI 自动接管内政、研发、建造、外交与事件决策；可随时在右上角切换", "", 11, "primary" if is_obs else "secondary")
	var cta := Rect2(rect.position.x + 14.0, rect.end.y - (52.0 + (44.0 if can_close else 0.0)), rect.size.x - 28.0, 38.0)
	var cta_lbl: String = ("开始游戏 · 观战 %s ▸" if is_obs else "开始游戏 · 执掌 %s ▸") % str(m.get("name", preview_id))
	prim.button(cta, cta_lbl, false, "start_country", [preview_id], "以该国身份开始新游戏", "crown", 13, "primary")
	if can_close:
		prim.button(Rect2(rect.position.x + 14.0, rect.end.y - 46.0, rect.size.x - 28.0, 32.0), "返回游戏", false, "close_modal", [], "保留当前进度，返回游戏", "", 11, "secondary")


static func _country_pick_stats(sim, cid: String, m: Dictionary) -> Dictionary:
	# 轻量国情估算：按世界元数据归属汇总人口与建筑级别（沿用旧简报公式）。
	var reg_cnt := 0
	var total_pop := 0.0
	var bld_lvls := 0
	var scen_regs: Dictionary = Data.COUNTRY_SCENARIOS.get(cid, {}).get("regions", {})
	for rm in Data.get_world_meta().get("regions", []):
		if str(rm.get("owner", "")) != cid:
			continue
		reg_cnt += 1
		total_pop += float(rm.get("population", 0.0))
		var sb: Dictionary = scen_regs.get(str(rm.get("id", "")), rm.get("starting_buildings", {}))
		if sb is Dictionary and not sb.is_empty():
			for bk in sb:
				bld_lvls += int(sb[bk])
		else:
			bld_lvls += 1
	if total_pop <= 0.0:
		total_pop = float(m.get("population", 0.0))
	return {"pop": total_pop, "regions": reg_cnt, "gdp": float(bld_lvls) * 34000.0 + total_pop * 260000.0}


static func _country_difficulty_hint(m: Dictionary) -> Dictionary:
	var prestige := float(m.get("prestige", 0))
	if prestige >= 40.0:
		return {"label": "难度 · 稳健（列强底蕴，推荐新手）", "color": UITheme.GREEN}
	if prestige >= 15.0:
		return {"label": "难度 · 中等（区域强权，伺机扩张）", "color": UITheme.AMBER}
	return {"label": "难度 · 艰难（小国破局，谨慎外交）", "color": UITheme.RED}


static func _draw_help_modal(prim: UIPrimitives, _theme: UITheme, view: Vector2) -> void:
	var rect := _centered_rect(view, 680.0, 470.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "维多利亚时代经世指南与操作说明", true, "close_modal", [], "book")
	var inner := Rect2(rect.position.x + 22.0, rect.position.y + 56.0, rect.size.x - 44.0, rect.size.y - 74.0)

	var sections := [
		{"title": "地图勘察与镜头操作", "rows": [
			"鼠标滚轮 / 底部 + - 按钮：平滑缩放世界地图（近景显示3D工业与城市）",
			"右键或中键拖拽平移地图 · 左键点击省份检视当地市场通达、人口与工厂",
			"左键拖出选择框可框选军团 / 舰队，底部命令条可动员、驻防或指定进军目标",
			"快捷键 R 重置视角 · 底部八枚铜镜切换政治 / 人口 / 文化 / 宗教 / 工业 / 航线 / 价值 / 恶名图层",
		]},
		{"title": "时间推进与内阁快捷键", "rows": [
			"空格键 (Space)：暂停 / 继续时间流动  ·  N 键：单步推进 1 日（Shift+N 推进 1 周）",
			"数字键 1 ~ 5：随时切换 1× ~ 5× 游戏倍速（暂停时切换不会自动走时）",
		"方向键 ↑ ↓ ← →：流畅平移大地图视角（亦支持右键/中键拖拽与滚轮缩放）",
			"S 键：立即保存当前游戏进度  ·  Esc 键：取消框选 / 关闭弹窗 / 开启游戏菜单",
		]},
	]
	var y := inner.position.y
	for sec in sections:
		var scard := Rect2(inner.position.x, y, inner.size.x, 160.0)
		prim.paper_card(scard)
		prim.host.draw_circle(Vector2(inner.position.x + 18.0, y + 20.0), 3.5, UITheme.WAX_CRIMSON)
		prim.text(sec.title, Vector2(inner.position.x + 28.0, y + 25.0), 14, UITheme.INK, "display")
		prim.host.draw_line(Vector2(inner.position.x + 14.0, y + 32.0), Vector2(inner.end.x - 14.0, y + 32.0), Color(UITheme.INK_MUTED.r, UITheme.INK_MUTED.g, UITheme.INK_MUTED.b, 0.35), 1.0)
		var ry := y + 52.0
		for line in sec.rows:
			prim.text("•  " + line, Vector2(inner.position.x + 16.0, ry), 12, UITheme.INK_MUTED)
			ry += 26.0
		y += 174.0

	prim.button(Rect2(inner.position.x + inner.size.x - 120.0, inner.position.y + inner.size.y - 34.0, 120.0, 32.0), "知晓返回", true, "close_modal", [], "", "", 12, "primary")


static func _draw_about_modal(prim: UIPrimitives, theme: UITheme, view: Vector2) -> void:
	var rect := _centered_rect(view, 580.0, 396.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "关于《昭昭天命 · Manifest Destiny》", true, "close_modal", [], "crown")
	var inner := Rect2(rect.position.x + 22.0, rect.position.y + 58.0, rect.size.x - 44.0, rect.size.y - 76.0)
	var crest_hdr := Rect2(inner.position.x, inner.position.y, inner.size.x, 66.0)
	prim.panel(crest_hdr, UITheme.INSET, UITheme.BRASS)
	prim.draw_game_logo(crest_hdr.position + Vector2(38.0, 33.0), 26.0, false)
	prim.text("昭昭天命 · MANIFEST DESTINY", crest_hdr.position + Vector2(78.0, 27.0), 17, UITheme.BRIGHT, "display", true)
	prim.text("帝国枢密院文献 · 1836–1936 工业革命、宪政与海权世纪", crest_hdr.position + Vector2(78.0, 48.0), 11, UITheme.BRASS_BRIGHT)

	var world_cnt: int = Data.get_world_meta().get("countries", {}).size()
	var copy := "十九世纪的蒸汽汽笛与电报改变了全球秩序。\n\n在本作中，你将立足于 1836 年的世界 %d 个政权格局，通过规划 %d 类工业、农业与基础设施建设，调节 %d 种商品供需市场、商船运力、进出口补贴与关税，延揽历史煽动者推行宪政议会立法，组建跨国势力集团并颁授商业宪章、开凿运河与拓殖海外，谱写专属的维多利亚世纪史诗。" % [world_cnt, Data.BUILDINGS.size(), Data.GOODS.size()]
	var pcard := Rect2(inner.position.x, crest_hdr.end.y + 8.0, inner.size.x, inner.size.y - 118.0)
	prim.paper_card(pcard)
	var y := pcard.position.y + 26.0
	for l in theme.wrap(copy, pcard.size.x - 28.0, 12):
		if l == "":
			y += 8.0
			continue
		prim.text(l, Vector2(pcard.position.x + 14.0, y), 12, UITheme.INK)
		y += 20.0
	prim.text("提示：随时可从左上角国旗切换全球任意主权国家体察不同时代课题。", Vector2(pcard.position.x + 14.0, pcard.end.y - 16.0), 11, UITheme.INK_MUTED)
	prim.button(Rect2(inner.position.x + inner.size.x - 120.0, inner.position.y + inner.size.y - 34.0, 120.0, 32.0), "返回帝国", true, "close_modal", [], "", "", 12, "primary")


static func _draw_load_modal(prim: UIPrimitives, _theme: UITheme, view: Vector2) -> void:
	var rect := _centered_rect(view, 480.0, 320.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "读取国家档案", true, "close_modal", [], "save")
	var inner := Rect2(rect.position.x + 24.0, rect.position.y + 58.0, rect.size.x - 48.0, rect.size.y - 76.0)
	prim.text("读取存档将覆盖当前未保存进度（可按 F5 先行保存）。", inner.position + Vector2(0.0, 14.0), 12, UITheme.MUTED)
	var has_man := FileAccess.file_exists("user://campaign.json")
	var has_auto := FileAccess.file_exists("user://autosave.json")
	if has_man:
		prim.button(Rect2(inner.position.x, inner.position.y + 40.0, inner.size.x, 46.0), "读取手动存档 (campaign.json)", true, "load_campaign", ["user://campaign.json"], "载入上次手动存档", "save", 12, "primary")
	else:
		prim.button(Rect2(inner.position.x, inner.position.y + 40.0, inner.size.x, 46.0), "暂无手动存档", false, "", [], "", "save", 12, "disabled")
	if has_auto:
		prim.button(Rect2(inner.position.x, inner.position.y + 98.0, inner.size.x, 46.0), "读取季度自动存档 (autosave.json)", false, "load_campaign", ["user://autosave.json"], "载入自动存档", "scroll", 12, "secondary")
	else:
		prim.button(Rect2(inner.position.x, inner.position.y + 98.0, inner.size.x, 46.0), "暂无自动存档", false, "", [], "", "scroll", 12, "disabled")
	prim.button(Rect2(inner.position.x, inner.position.y + 168.0, inner.size.x, 40.0), "返回当前游戏", false, "close_modal", [], "", "", 12, "secondary")


static func _draw_new_modal(prim: UIPrimitives, _theme: UITheme, view: Vector2) -> void:
	var rect := _centered_rect(view, 480.0, 270.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "重新书写 1836 历史？", true, "close_modal", [], "military")
	var inner := Rect2(rect.position.x + 24.0, rect.position.y + 58.0, rect.size.x - 48.0, rect.size.y - 76.0)
	prim.text("当前未保存进度将被重置，既有手动存档将继续保留。", inner.position + Vector2(0.0, 18.0), 12, UITheme.TEXT)
	prim.button(Rect2(inner.position.x, inner.position.y + 54.0, inner.size.x, 46.0), "从 1836 年重新开始本国", true, "new_campaign", [], "", "crown", 12, "primary")
	prim.button(Rect2(inner.position.x, inner.position.y + 114.0, inner.size.x, 42.0), "返回当前治理", false, "close_modal", [], "", "", 12, "secondary")


static func _draw_menu_modal(prim: UIPrimitives, sim, view: Vector2) -> void:
	var rect := _centered_rect(view, 430.0, 524.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "帝国政务总菜单", true, "close_modal", [], "crown")
	var inner := Rect2(rect.position.x + 26.0, rect.position.y + 56.0, rect.size.x - 52.0, rect.size.y - 72.0)
	var crest_box := Rect2(inner.position.x, inner.position.y, inner.size.x, 52.0)
	prim.panel(crest_box, UITheme.INSET, UITheme.BRASS)
	prim.draw_game_logo(crest_box.position + Vector2(30.0, 26.0), 20.0, false)
	prim.text("昭昭天命 · MANIFEST DESTINY", crest_box.position + Vector2(60.0, 22.0), 14, UITheme.BRASS_BRIGHT, "display", true)
	prim.text("%s  ·  %s  ·  已暂停" % [sim.country_name(), sim.date_text()], crest_box.position + Vector2(60.0, 41.0), 11, UITheme.MUTED)
	var actions := [
		{"lbl": "继续当前治理", "act": "close_modal", "args": [], "icon": "crown", "active": true, "variant": "primary"},
		{"lbl": "快速保存 (F5 / S)", "act": "save_campaign", "args": [], "icon": "save", "active": false, "variant": "secondary"},
		{"lbl": "读取国家档案 (F9)", "act": "open_modal", "args": ["load"], "icon": "scroll", "active": false, "variant": "secondary"},
		{"lbl": "挑选新国家开启 1836 局", "act": "open_modal", "args": ["country_select"], "icon": "diplomacy", "active": false, "variant": "secondary"},
		{"lbl": "重置本国 1836 初始格局", "act": "open_modal", "args": ["new"], "icon": "military", "active": false, "variant": "secondary"},
		{"lbl": "操作指南与快捷键 (F1)", "act": "open_modal", "args": ["help"], "icon": "book", "active": false, "variant": "secondary"},
		{"lbl": "关于作品与世界观", "act": "open_modal", "args": ["about"], "icon": "journal", "active": false, "variant": "secondary"},
		{"lbl": "保存进度并退出桌面", "act": "save_and_quit", "args": [], "icon": "flag", "active": false, "variant": "danger"},
	]
	var y := crest_box.end.y + 10.0
	for item in actions:
		prim.button(Rect2(inner.position.x, y, inner.size.x, 40.0), item.lbl, item.active, item.act, item.args, "", item.icon, 12, item.variant)
		y += 47.0


# 维多利亚3 式战线详情：点击战场摘要可展开双方兵力、参战军团、将领、伤亡与态势。
static func _draw_battle_details(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var rows_n: int = mini(sim.armies.size(), 5)
	var box_h: float = 300.0 + float(maxi(1, rows_n)) * 50.0 + 30.0
	var box := _centered_rect(view, 860.0, box_h)
	prim.panel(box, UITheme.CARD, UITheme.BRASS)
	prim.register_button(box, "noop", [], "")
	var fsrc: Array = sim.fronts if not sim.fronts.is_empty() else sim.battles
	var bt_idx: int = clampi(int(main.get("battle_detail_idx")), 0, maxi(0, fsrc.size() - 1))
	prim.text("前线战况 · 第 %d/%d 战线" % [bt_idx + 1, maxi(1, fsrc.size())], box.position + Vector2(22.0, 34.0), 16, UITheme.BRIGHT, "display")
	if fsrc.size() > 1:
		prim.button(Rect2(box.end.x - 218.0, box.position.y + 14.0, 52.0, 26.0), "◂", false, "cycle_battle_detail", [-1], "上一条战线", "", 11, "secondary")
		prim.button(Rect2(box.end.x - 162.0, box.position.y + 14.0, 52.0, 26.0), "▸", false, "cycle_battle_detail", [1], "下一条战线", "", 11, "secondary")
	prim.button(Rect2(box.end.x - 96.0, box.position.y + 14.0, 78.0, 26.0), "关闭", false, "close_modal", [], "返回战区", "", 10, "secondary")
	if fsrc.is_empty():
		prim.text("当前没有进行中的会战。", box.position + Vector2(22.0, 82.0), 13, UITheme.MUTED)
		return
	var bt: Dictionary = fsrc[bt_idx]
	var enemy_cid: String = str(bt.get("enemy", ""))
	var rname: String = str(bt.get("region_name", "未知战场"))
	var terrain: String = str(bt.get("terrain", "平原"))
	prim.text("%s · 对阵 %s" % [rname, sim.country_name(enemy_cid)], box.position + Vector2(22.0, 62.0), 13, UITheme.BRASS_BRIGHT, "display")
	prim.text("%s地形 · 战场宽度 %d · 已持续 %d 周" % [terrain, int(bt.get("width", 24)), int(bt.get("weeks", 0))], box.position + Vector2(22.0, 84.0), 11, UITheme.MUTED)

	var att_p: float = float(bt.get("att_power", 0.0))
	var def_p: float = float(bt.get("def_power", 0.0))
	var prog: float = clampf(float(bt.get("att_prog", 50.0)) / 100.0, 0.0, 1.0)
	prim.progress_row(Rect2(box.position.x + 22.0, box.position.y + 108.0, box.size.x - 44.0, 30.0), "我军攻势推进", prog, UITheme.RED, "攻 %.0f / 守 %.0f" % [att_p, def_p])
	var cst: Dictionary = sim.conflict.state if sim.conflict != null else {}
	prim.text("累计伤亡  我军 %d 人  ·  敌军 %d 人" % [int(bt.get("att_cas", 0)), int(bt.get("def_cas", 0))], box.position + Vector2(22.0, 152.0), 12, UITheme.TEXT)
	prim.text("战线占领 %d%%  ·  战争分数 %+.0f  ·  敌方战争支持 %d%%" % [int(cst.get("occupation", 0.0)), float(cst.get("warscore", 0.0)), int(cst.get("enemy_support", 100.0))], box.position + Vector2(22.0, 174.0), 12, UITheme.TEXT)

	var ly: float = box.position.y + 206.0
	prim.text("参战序列", Vector2(box.position.x + 22.0, ly), 13, UITheme.BRIGHT, "display")
	ly += 22.0
	var shown := 0
	for a in sim.armies:
		if shown >= 5:
			break
		var units: Dictionary = a.get("units", {})
		var batt: int = int(units.get("infantry", 0)) + int(units.get("artillery", 0)) + int(units.get("cavalry", 0))
		var str_pct: float = clampf(float(a.get("strength", 0.0)) / maxf(1.0, float(a.get("max_strength", 1.0))), 0.0, 1.0)
		var cmd_id: String = str(a.get("commander_id", ""))
		var cmd_name: String = str(sim.commanders.get(cmd_id, {}).get("name", "暂缺主将")) if cmd_id != "" else "暂缺主将"
		var posture_txt: String = {"advance": "主动进攻", "defend": "依托固守", "garrison": "二线守备"}.get(str(a.get("posture", "advance")), "野战")
		var row := Rect2(box.position.x + 22.0, ly, box.size.x - 44.0, 44.0)
		prim.panel(row, UITheme.INSET, UITheme.LINE)
		prim.text(str(a.get("name", "军团")), row.position + Vector2(12.0, 18.0), 12, UITheme.BRIGHT)
		prim.text("%d 营 · %s · 战力 %d%% · 补给 %d%%" % [batt, posture_txt, int(round(str_pct * 100.0)), int(round(float(a.get("supplies", 1.0)) * 100.0))], row.position + Vector2(12.0, 36.0), 10, UITheme.MUTED)
		prim.text("主将 %s · 驻地 %s" % [cmd_name, str(sim.regions_meta.get(str(a.get("state", "")), {}).get("name", "—"))], row.position + Vector2(row.size.x - 300.0, 27.0), 10, UITheme.TEXT)
		ly += 50.0
		shown += 1
	if shown == 0:
		prim.text("暂无可参战野战军团。", Vector2(box.position.x + 22.0, ly + 8.0), 11, UITheme.MUTED)

	var by2: float = box.end.y - 46.0
	prim.button(Rect2(box.position.x + 22.0, by2, 190.0, 30.0), "调整军团姿态", false, "open_drawer_tab", ["military"], "前往总参谋部调整参战军团", "military", 10, "secondary")
	prim.button(Rect2(box.position.x + 222.0, by2, 190.0, 30.0), "拟定和约", false, "make_peace", [], "按当前战况拟定停战条款", "", 10, "secondary")
	prim.text("战斗每周结算，伤亡、士气与补给会持续改变攻守对比。", box.position + Vector2(430.0, by2 + 20.0), 10, UITheme.MUTED)


static func _draw_civil_war_crisis_modal(_main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var cr: Dictionary = sim.get("civil_war_crisis") if sim.get("civil_war_crisis") is Dictionary else {}
	if cr.is_empty():
		return
	var kind: String = str(cr.get("kind", "revolution"))
	var rect := _centered_rect(view, 640.0, 440.0)
	prim.register_button(rect, "noop", [], "")
	var hdr_lbl := "国内政治革命爆发 · 紧急抉择" if kind == "revolution" else "民族分离危机爆发 · 紧急抉择"
	prim.ornate_panel(rect, hdr_lbl, true, "noop", [], "warning")
	var inner := Rect2(rect.position.x + 22.0, rect.position.y + 56.0, rect.size.x - 44.0, rect.size.y - 122.0)
	prim.paper_card(inner)
	prim.text(str(cr.get("title", cr.get("label", hdr_lbl))), inner.position + Vector2(18.0, 28.0), 17, UITheme.INK, "display", true)
	var body_txt := str(cr.get("desc", "反对派已在多州建立武装委员会并下达最后通牒，请政府立即裁断应对方案。"))
	var lines := theme.wrap(body_txt, inner.size.x - 36.0, 13)
	var ty: float = inner.position.y + 58.0
	for l in lines:
		prim.text(str(l), Vector2(inner.position.x + 18.0, ty), 13, UITheme.INK)
		ty += 20.0
	ty += 10.0
	var reg_names: Array[String] = []
	for rid in Array(cr.get("seceding_regions", [])):
		reg_names.append(str(sim.regions_meta.get(str(rid), {}).get("name", str(rid))))
	var regs_s: String = "、".join(reg_names) if not reg_names.is_empty() else "首都周边州域"
	prim.text(theme.ellipsis("涉及起事州域：%s" % regs_s, inner.size.x - 36.0, 12, "body"), Vector2(inner.position.x + 18.0, ty), 12, UITheme.RED)
	ty += 24.0
	if kind == "revolution":
		var tlaw: String = str(cr.get("target_law", ""))
		var tlaw_nm: String = str(Data.LAWS.get(tlaw, {}).get("name", tlaw))
		var rigs: String = "、".join(Array(cr.get("rebel_igs", [])))
		prim.text(theme.ellipsis("核心诉求：立刻颁布《%s》 · 领衔集团：%s" % [tlaw_nm, rigs], inner.size.x - 36.0, 12, "body"), Vector2(inner.position.x + 18.0, ty), 12, UITheme.INK)
	else:
		prim.text("核心诉求：承认当地自治领地位，或将在独立叛乱中面临全面内战。", Vector2(inner.position.x + 18.0, ty), 12, UITheme.INK)

	var by: float = rect.end.y - 52.0
	if kind == "revolution":
		var bw := (rect.size.x - 64.0) / 3.0
		prim.button(Rect2(rect.position.x + 22.0, by, bw, 36.0), "武力镇压叛乱", false, "resolve_civil_war", ["suppress"], "分裂出革命政权并立即展开统一内战", "", 12, "danger")
		prim.button(Rect2(rect.position.x + 32.0 + bw, by, bw, 36.0), "屈服颁布法案", false, "resolve_civil_war", ["concede"], "立刻颁布诉求法律以平息危机（威望-10）", "", 12, "primary")
		prim.button(Rect2(rect.position.x + 42.0 + bw * 2.0, by, bw, 36.0), "倒向革命阵营", false, "resolve_civil_war", ["switch_sides"], "接纳革命阵线重组内阁并更换元首", "", 12, "secondary")
	else:
		var bw2 := (rect.size.x - 54.0) * 0.5
		prim.button(Rect2(rect.position.x + 22.0, by, bw2, 36.0), "出兵镇压分离势力", false, "resolve_civil_war", ["suppress"], "分裂出独立叛乱政权并展开剿匪内战", "", 12, "danger")
		prim.button(Rect2(rect.position.x + 32.0 + bw2, by, bw2, 36.0), "妥协授予自治领地位", false, "resolve_civil_war", ["concede"], "将该地区设为我方自治领属国以息事宁人（威望-8）", "", 12, "primary")


static func _draw_strait_detail_modal(main, prim: UIPrimitives, theme: UITheme, sim, view: Vector2) -> void:
	var st_id: String = str(main.get("modal_strait_id"))
	if st_id == "" and not Data.STRAITS.is_empty():
		st_id = str(Data.STRAITS[0].get("id", ""))
	var d: Dictionary = sim.get_strait_detail(st_id) if sim != null and sim.has_method("get_strait_detail") else {}
	if d.is_empty():
		return
	var rect := _centered_rect(view, 760.0, 560.0)
	prim.register_button(rect, "noop", [], "")
	prim.ornate_panel(rect, "国际海峡详览 · %s" % str(d.get("short_name", d.get("name", st_id))), true, "close_modal", [], "trade")

	# 内容区与外框花纹共用同一中心线：左右等距、上下留白一致，避免花纹框看起来偏移。
	var inner := Rect2(rect.position.x + 20.0, rect.position.y + 56.0, rect.size.x - 40.0, rect.size.y - 122.0)
	prim.panel(inner, UITheme.INSET, UITheme.LINE)

	var y := inner.position.y + 16.0
	prim.text("%s  ·  航运节点：%s" % [str(d.get("convention", "")), str(d.get("node_name", ""))], Vector2(inner.position.x + 14.0, y), 12, UITheme.BRASS_BRIGHT, "display")
	y += 18.0
	prim.text(theme.ellipsis(str(d.get("desc", "")), inner.size.x - 28.0, 11, "body"), Vector2(inner.position.x + 14.0, y), 11, UITheme.TEXT)
	y += 20.0

	# ── 控制者 ──
	var bank_list: Array = d.get("banks", [])
	var ctrl_names := ""
	var our_banks := 0
	for b_v in bank_list:
		var b0: Dictionary = b_v
		var onm := str(b0.get("owner_name", "无主"))
		if not (onm in ctrl_names.split("、", false)):
			ctrl_names = ctrl_names + ("、" if ctrl_names != "" else "") + onm
		if bool(b0.get("is_ours", false)):
			our_banks += 1
	var ctrl_txt := "控制者：%s  ·  我方控制岸线 %d/%d（控制份额 %d%%）· %s" % [
		ctrl_names if ctrl_names != "" else "无主", our_banks, bank_list.size(),
		int(round(float(d.get("ctrl_frac", 0.0)) * 100.0)),
		"可立法收税与管控通行" if bool(d.get("player_controls", false)) else "未掌控岸线，暂无管辖权"
	]
	prim.text(theme.ellipsis(ctrl_txt, inner.size.x - 28.0, 11, "body"), Vector2(inner.position.x + 14.0, y), 11, UITheme.BRASS_BRIGHT if bool(d.get("player_controls", false)) else UITheme.MUTED)
	y += 18.0
	prim.text("沿岸主权（控制者）", Vector2(inner.position.x + 14.0, y), 11, UITheme.BRASS_BRIGHT, "display")
	y += 8.0

	var bx := inner.position.x + 14.0
	for b_v in bank_list:
		var bk: Dictionary = b_v
		var ow_lbl := "%s：%s" % [str(bk.get("region_name", "")), str(bk.get("owner_name", ""))]
		var tw: float = clampf(theme.measure(ow_lbl, 10, "body") + 26.0, 120.0, 260.0)
		var chip := Rect2(bx, y, tw, 22.0)
		prim.panel(chip, UITheme.CARD, UITheme.BRASS if bool(bk.get("is_ours", false)) else UITheme.LINE)
		var c_hex := str(bk.get("color", "7d8c78"))
		if not c_hex.begins_with("#"):
			c_hex = "#" + c_hex
		prim.host.draw_rect(Rect2(chip.position.x + 6.0, chip.position.y + 5.0, 6.0, 12.0), Color(c_hex))
		prim.text(theme.ellipsis(ow_lbl, tw - 20.0, 10, "body"), chip.position + Vector2(16.0, 15.0), 10, UITheme.BRIGHT if bool(bk.get("is_ours", false)) else UITheme.TEXT)
		bx += tw + 8.0
		if bx + 120.0 > inner.end.x:
			break
	y += 28.0

	# ── 收税 ──
	prim.text("海峡收税与关税收益", Vector2(inner.position.x + 14.0, y), 11, UITheme.BRASS_BRIGHT, "display")
	y += 8.0
	var cw := (inner.size.x - 44.0) / 3.0
	var stats := [
		["每周过境运量", "%.0f 船次" % float(d.get("traffic", 0.0)), UITheme.BRIGHT],
		["现行航税倍率", "%.1f 镑/百吨 · [%s]" % [float(d.get("effective_rate", 0.0)), str(d.get("policy_name", ""))], UITheme.BRASS_BRIGHT],
		["我方周关税收益", ("+£ %.0f / 周" % float(d.get("player_income", 0.0))) if bool(d.get("player_controls", false)) else ("未控岸线（潜力 £%.0f/周）" % float(d.get("potential_income", 0.0))), UITheme.GREEN if bool(d.get("player_controls", false)) else UITheme.MUTED],
	]
	for si in range(3):
		var cr := Rect2(inner.position.x + 14.0 + float(si) * (cw + 8.0), y, cw, 44.0)
		prim.panel(cr, UITheme.CARD, UITheme.LINE)
		prim.text(str(stats[si][0]), cr.position + Vector2(10.0, 16.0), 10, UITheme.MUTED)
		prim.text(theme.ellipsis(str(stats[si][1]), cw - 18.0, 12, "numbers"), cr.position + Vector2(10.0, 35.0), 12, stats[si][2])
	y += 52.0

	# ── 通行权控制 ──
	var rules_r := Rect2(inner.position.x + 14.0, y, inner.size.x - 28.0, 98.0)
	prim.panel(rules_r, UITheme.CARD, UITheme.LINE)
	prim.text("通行权控制 · 商船 / 军舰 / 战时条例", rules_r.position + Vector2(10.0, 17.0), 11, UITheme.BRASS_BRIGHT, "display")
	prim.text(theme.ellipsis("· 商船通行：" + str(d.get("merchant_rule", "")), rules_r.size.x - 20.0, 11, "body"), rules_r.position + Vector2(10.0, 38.0), 11, UITheme.TEXT)
	prim.text(theme.ellipsis("· 军舰通行：" + str(d.get("warship_rule", "")), rules_r.size.x - 20.0, 11, "body"), rules_r.position + Vector2(10.0, 58.0), 11, UITheme.TEXT)
	prim.text(theme.ellipsis("· 战时条例：" + str(d.get("wartime_rule", "")), rules_r.size.x - 20.0, 11, "body"), rules_r.position + Vector2(10.0, 78.0), 11, UITheme.TEXT)
	prim.text(theme.ellipsis("· 外交效应：" + str(d.get("diplomacy_note", "")), rules_r.size.x - 20.0, 10, "body"), rules_r.position + Vector2(10.0, 90.0), 10, UITheme.MUTED)
	y += 108.0

	prim.text("重点过境大宗货物（按周流通量估算）", Vector2(inner.position.x + 14.0, y + 12.0), 11, UITheme.BRASS_BRIGHT, "display")
	y += 18.0
	var glist: Array = d.get("goods", [])
	for gi in range(mini(4, glist.size())):
		var gr: Dictionary = glist[gi]
		var grow := Rect2(inner.position.x + 14.0, y, inner.size.x - 28.0, 26.0)
		prim.panel(grow, UITheme.CARD if gi % 2 == 0 else UITheme.INSET, UITheme.LINE)
		prim.text(str(gr.get("name", "")), grow.position + Vector2(10.0, 17.0), 11, UITheme.BRIGHT)
		prim.text("市价 £%.1f" % float(gr.get("price", 20.0)), grow.position + Vector2(180.0, 17.0), 11, UITheme.TEXT, "numbers")
		prim.text("周过境 %.0f 单位" % float(gr.get("weekly_volume", 0.0)), grow.position + Vector2(340.0, 17.0), 11, UITheme.TEXT, "numbers")
		prim.text("税收占比约 £%.0f/周" % float(gr.get("duty_share", 0.0)), grow.position + Vector2(grow.size.x - 165.0, 17.0), 10, UITheme.GREEN if bool(d.get("player_controls", false)) else UITheme.MUTED, "numbers")
		y += 26.0

	var py := rect.end.y - 52.0
	var bw := (rect.size.x - 70.0) / 4.0
	var can_ctrl: bool = bool(d.get("player_controls", false))
	var cur_pol: String = str(d.get("policy_id", "standard_toll"))
	for pi in range(Data.STRAIT_POLICY_ORDER.size()):
		var pid: String = str(Data.STRAIT_POLICY_ORDER[pi])
		var pspec: Dictionary = Data.STRAIT_POLICIES.get(pid, {})
		var is_cur: bool = (pid == cur_pol)
		var lbl: String = ("✓ " if is_cur else "") + str(pspec.get("name", pid))
		var tip_s: String = str(pspec.get("merchant_rule", "")) if can_ctrl else "需控制该海峡任一岸主权或属国，方可颁布通行规则"
		prim.button(
			Rect2(rect.position.x + 20.0 + float(pi) * (bw + 10.0), py, bw, 34.0),
			lbl,
			(not can_ctrl) or is_cur,
			"set_strait_policy",
			[st_id, pid],
			tip_s,
			"",
			11,
			"primary" if is_cur else ("danger" if pid == "military_closure" else "secondary")
		)


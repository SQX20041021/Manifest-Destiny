extends RefCounted
## Progress drawer tab: National Technology Research Tree and Chartered Companies.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")


static func _roman_era(era: int) -> String:
	match era:
		1: return "I"
		2: return "II"
		3: return "III"
		4: return "IV"
		_: return "V"


static func _clip_segment_rect(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var dx := b.x - a.x
	var dy := b.y - a.y
	var t0 := 0.0
	var t1 := 1.0
	var checks := [
		[-dx, a.x - r.position.x],
		[dx, r.end.x - a.x],
		[-dy, a.y - r.position.y],
		[dy, r.end.y - a.y],
	]
	for c in checks:
		var p: float = c[0]
		var q: float = c[1]
		if absf(p) < 1e-6:
			if q < 0.0:
				return []
		else:
			var t := q / p
			if p < 0.0:
				if t > t1:
					return []
				t0 = maxf(t0, t)
			else:
				if t < t0:
					return []
				t1 = minf(t1, t)
	if t0 > t1:
		return []
	return [a + Vector2(dx, dy) * t0, a + Vector2(dx, dy) * t1]


static func _draw_clipped_edge(host: Control, pts: Array, clip_rect: Rect2, col: Color, width: float, draw_arrow: bool = true) -> void:
	for i in range(pts.size() - 1):
		var seg := _clip_segment_rect(pts[i], pts[i + 1], clip_rect)
		if seg.size() == 2:
			host.draw_line(seg[0], seg[1], col, width, true)
	if draw_arrow and pts.size() >= 2:
		var tip: Vector2 = pts[pts.size() - 1]
		if clip_rect.grow(-2.0).has_point(tip):
			host.draw_colored_polygon(PackedVector2Array([
				tip,
				tip + Vector2(-3.8, -6.5),
				tip + Vector2(3.8, -6.5),
			]), col)


static func _tech_short_badge(tid: String, spec_t: Dictionary, reqs_missing: int) -> String:
	for bid in Data.BUILDINGS:
		if str(Data.BUILDINGS[bid].get("tech", "")) == tid:
			return "解锁建筑: " + str(Data.BUILDINGS[bid].get("name", bid))
	for mid in Data.MONETARY_STANDARDS:
		if str(Data.MONETARY_STANDARDS[mid].get("tech", "")) == tid:
			return "解锁货币: " + str(Data.MONETARY_STANDARDS[mid].get("short", mid))
	var eff_d: Dictionary = spec_t.get("eff", {})
	if not eff_d.is_empty():
		var mod_names := {"ind": "产业", "build": "建造", "trade": "贸易", "pop": "人口", "res": "科研", "admin": "行政", "colon": "殖民", "army": "陆战", "navy": "海战", "morale": "士气"}
		var parts: Array[String] = []
		for mk in eff_d:
			parts.append("%s%+.1f%%" % [str(mod_names.get(str(mk), str(mk))), float(eff_d[mk]) * 100.0])
		return " ".join(parts.slice(0, 2))
	if reqs_missing > 0:
		return "前置需先研 %d 项" % reqs_missing
	return "点击可立即研发"


static func _branch_counts(sim, branch: String) -> Vector2i:
	var done := 0
	var total := 0
	for tid_v in Data.TECHS:
		var sp: Dictionary = Data.TECHS[str(tid_v)]
		if str(sp.get("branch", sp.get("field", "生产"))) != branch:
			continue
		total += 1
		if str(tid_v) in sim.completed_tech:
			done += 1
	return Vector2i(done, total)


static func draw_technology(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var cur_branch: String = str(main.tech_filter)
	if not (cur_branch in ["生产", "军事", "社会"]):
		cur_branch = "生产"
	var p_views := [
		{"id": "tech", "lbl": "科技树谱", "action": "set_progress_view", "args": ["tech"], "icon": "book", "badge": "%d/%d" % [sim.completed_tech.size(), Data.TECHS.size()], "tip": "维多利亚式生产、军事、社会三系五纪元树形科技树"},
		{"id": "companies", "lbl": "商业宪章", "action": "set_progress_view", "args": ["companies"], "icon": "bank", "badge": "%d/%d" % [sim.companies.size(), sim.max_companies()], "tip": "创立垄断特许公司、颁授四大商业宪章并培育名牌商品"},
		{"id": "decisions", "lbl": "历史决议", "action": "set_progress_view", "args": ["decisions"], "icon": "laurel", "badge": "%d/%d" % [sim.completed_decisions.size(), Data.DECISIONS.size()], "tip": "兴修跨洋运河、召开万国博览会及推行历史转型大计"},
	]
	var rate: float = sim.weekly_research_rate()
	var spread_rate: float = sim.weekly_tech_spread_rate()
	var kpis := [
		{"label": "周创新产出", "value": "%.0f 点/周" % rate, "color": UITheme.BLUE, "icon": "book", "bar": clampf(rate / maxf(1.0, float(sim.innovation_cap)), 0.0, 1.0), "tip": "大学与识字率带来的每周主动研发点数"},
		{"label": "创新上限", "value": "%.0f 点" % sim.innovation_cap, "color": UITheme.BRASS_BRIGHT, "icon": "gear", "tip": "国家识字率决定的每周有效创新上限"},
		{"label": "自然传播", "value": "+%.0f 点/周" % spread_rate, "color": UITheme.GREEN, "icon": "globe", "tip": "经由国际交流自动向生产/社会/军事三系传播的科技点数"},
		{"label": "特许公司 / 决议", "value": "%d 家 · %d 项" % [sim.companies.size(), sim.completed_decisions.size()], "color": UITheme.BRIGHT, "icon": "laurel", "tip": "已成立的垄断特许公司与已完成历史决议"},
	]
	var is_tech_view: bool = (main.progress_view == "tech")
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "科技树谱、商业宪章与国家决议", "book", p_views, main.progress_view, kpis, [], not is_tech_view)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	if main.progress_view == "companies":
		_draw_companies_view(main, prim, theme, sim, body, sr)
		return
	if main.progress_view == "decisions":
		_draw_decisions_view(main, prim, theme, sim, body, sr)
		return

	var compact := body.size.y < 520.0
	var spread_targets: Dictionary = sim.active_tech_spread_targets()
	var q_list: Array = sim.research_queue if sim.get("research_queue") is Array else []

	# ── 1. Top Victoria 3 Active Research & Queue Strip ──
	var dash_h := 74.0 if compact else 84.0
	var dash_y := body.position.y
	var cur_w := clampf(body.size.x * 0.43, 360.0, 488.0)
	var cur_box := Rect2(body.position.x, dash_y, cur_w, dash_h)
	var q_x := cur_box.end.x + 10.0
	var q_box := Rect2(q_x, dash_y, body.end.x - q_x, dash_h)

	# Left card: Currently Researching Tech + 3-branch Spread
	var cur_active: bool = sim.research != "" and Data.TECHS.has(sim.research)
	prim.panel(cur_box, UITheme.INSET, UITheme.BLUE if cur_active else UITheme.AMBER)
	var spread_parts: Array[String] = []
	for br_s in ["生产", "军事", "社会"]:
		if spread_targets.has(br_s):
			var stid := str(spread_targets[br_s])
			var scost := maxf(1.0, sim.tech_effective_cost(stid))
			var spct := int(round(clampf(float(sim.tech_spread_progress.get(stid, 0.0)) / scost, 0.0, 1.0) * 100.0))
			spread_parts.append("%s:%s(%d%%)" % [br_s, theme.ellipsis(str(Data.TECHS.get(stid, {}).get("name", stid)), 72.0, 10, "body"), spct])
		else:
			spread_parts.append("%s:已满" % br_s)
	var spread_line := "自然传播: " + " · ".join(spread_parts)

	if cur_active:
		var act_id: String = sim.research
		var tspec: Dictionary = Data.TECHS[act_id]
		var eff_cost: float = sim.tech_effective_cost(act_id)
		var prog_ratio: float = clampf(float(sim.research_progress) / maxf(eff_cost, 1.0), 0.0, 1.0)
		var rem_wks: int = maxi(1, int(ceil(maxf(0.0, eff_cost - float(sim.research_progress)) / maxf(rate, 1.0))))
		var eta_txt := "%.1f年(%d周)" % [float(rem_wks) / 52.0, rem_wks] if rem_wks >= 52 else "%d周" % rem_wks
		var art_w := 60.0 if compact else 70.0
		var art_h := 45.0 if compact else 52.0
		var art_r := Rect2(cur_box.position.x + 8.0, cur_box.position.y + 8.0, art_w, art_h)
		theme.draw_tech_illustration(prim.host, act_id, art_r, false, UITheme.BLUE)
		var tx0 := art_r.end.x + 10.0
		var tw0 := cur_box.end.x - tx0 - 10.0
		var title_s := "%s (%s · %s)" % [str(tspec.name), str(tspec.get("field", "生产")), _roman_era(int(tspec.get("era", 1)))]
		prim.text(theme.ellipsis(title_s, tw0, 14, "display"), Vector2(tx0, cur_box.position.y + 21.0), 14, UITheme.BRIGHT, "display", true)
		prim.progress_row(Rect2(tx0, cur_box.position.y + 27.0, tw0, 24.0), "还需 " + eta_txt, prog_ratio, UITheme.BLUE, "%.0f/%.0f (%d%%)" % [float(sim.research_progress), eff_cost, int(round(prog_ratio * 100.0))])
		prim.text(theme.ellipsis(spread_line, cur_box.size.x - 16.0, 10, "body"), Vector2(cur_box.position.x + 8.0, cur_box.end.y - 7.0), 10, UITheme.MUTED)
		prim.register_button(cur_box, "noop", [], "tip:tech:" + act_id)
	else:
		theme.icon(prim.host, "book", Vector2(cur_box.position.x + 26.0, cur_box.position.y + 26.0), 0.72, UITheme.AMBER)
		prim.text("科研待命中 · %.0f 创新点/周" % rate, Vector2(cur_box.position.x + 48.0, cur_box.position.y + 24.0), 14, UITheme.AMBER, "display", true)
		prim.text("左键点击下方任意科技立即开始研发，Shift+点击加入队列", Vector2(cur_box.position.x + 48.0, cur_box.position.y + 44.0), 11, UITheme.TEXT)
		prim.text(theme.ellipsis(spread_line, cur_box.size.x - 16.0, 10, "body"), Vector2(cur_box.position.x + 8.0, cur_box.end.y - 7.0), 10, UITheme.MUTED)

	# Right card: Research Queue Strip
	prim.panel(q_box, UITheme.INSET, UITheme.BRASS if not q_list.is_empty() else UITheme.LINE)
	prim.text("研究队列 (%d)" % q_list.size(), Vector2(q_box.position.x + 10.0, q_box.position.y + 18.0), 12, UITheme.BRASS_BRIGHT, "display", true)
	prim.text("Shift+点击加队列 · 点击队列项提至优先", Vector2(q_box.position.x + 102.0, q_box.position.y + 18.0), 10, UITheme.MUTED)
	if not q_list.is_empty():
		prim.button(Rect2(q_box.end.x - 66.0, q_box.position.y + 4.0, 58.0, 20.0), "清空", false, "clear_research_queue", [], "清空全部研究队列", "", 10, "secondary")
	if q_list.is_empty():
		var q_empty_r := Rect2(q_box.position.x + 10.0, q_box.position.y + 28.0, q_box.size.x - 20.0, q_box.size.y - 36.0)
		prim.host.draw_rect(q_empty_r, Color(0.06, 0.08, 0.09, 0.72))
		prim.host.draw_rect(q_empty_r, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.35), false, 1.0)
		prim.center_text("暂无排队课题 — 按住 Shift 并左键点击任意科技（支持直接选中跨代后续科技）按序排入队列", q_empty_r, 11, UITheme.MUTED)
	else:
		var card_h := q_box.size.y - 34.0
		var card_w := clampf(136.0 if not compact else 118.0, 108.0, 146.0)
		var q_gap := 6.0
		var max_q := maxi(1, int((q_box.size.x - 24.0 + q_gap) / (card_w + q_gap)))
		var show_q := mini(q_list.size(), max_q)
		var has_overflow := q_list.size() > max_q
		if has_overflow and show_q > 1:
			show_q -= 1
		var qx_cur := q_box.position.x + 10.0
		var qy_cur := q_box.position.y + 26.0
		for qi in range(show_q):
			var qtid := str(q_list[qi])
			var qspec: Dictionary = Data.TECHS.get(qtid, {})
			if qspec.is_empty():
				continue
			var qc := Rect2(qx_cur, qy_cur, card_w, card_h)
			prim.panel(qc, Color(0.125, 0.155, 0.165, 0.96), UITheme.BRASS)
			var qa := Rect2(qc.position.x + 4.0, qc.position.y + 4.0, 38.0, card_h - 8.0)
			theme.draw_tech_illustration(prim.host, qtid, qa, false, UITheme.BRASS_BRIGHT)
			var badge_r := Rect2(qa.position.x, qa.position.y, 17.0, 13.0)
			prim.host.draw_rect(badge_r, Color(0.08, 0.10, 0.11, 0.92))
			prim.center_text("#%d" % (qi + 1), badge_r, 9, UITheme.BRASS_BRIGHT, "numbers")
			var q_tx := qa.end.x + 6.0
			var q_tw := qc.end.x - q_tx - 18.0
			prim.text(theme.ellipsis(str(qspec.name), q_tw, 11, "display"), Vector2(q_tx, qc.position.y + 18.0), 11, UITheme.BRIGHT, "display")
			prim.text("%s · %.1fk" % [_roman_era(int(qspec.get("era", 1))), sim.tech_effective_cost(qtid) / 1000.0], Vector2(q_tx, qc.position.y + 34.0), 10, UITheme.BRASS_BRIGHT, "numbers")
			var rm_r := Rect2(qc.end.x - 16.0, qc.position.y + 2.0, 14.0, 14.0)
			var qc_hit := Rect2(qc.position.x, qc.position.y, qc.size.x - 18.0, qc.size.y)
			prim.register_button(qc_hit, "click_research_tech", [qtid], "tip:tech:" + qtid)
			prim.button(rm_r, "×", false, "remove_research_queue", [qtid], "移出研究队列（同时移出后续前置依赖它的排队科技）", "", 10, "secondary")
			qx_cur += card_w + q_gap
		if has_overflow:
			var more_r := Rect2(qx_cur, qy_cur, maxf(54.0, q_box.end.x - qx_cur - 10.0), card_h)
			prim.panel(more_r, Color(0.10, 0.13, 0.14, 0.90), UITheme.LINE)
			prim.center_text("+%d 项" % (q_list.size() - show_q), more_r, 11, UITheme.BRASS_BRIGHT, "numbers")

	# ── 2. Three-Tab Victoria 3 Tree Switcher (生产 / 军事 / 社会) + Era Jump & Pan Controls ──
	var bar_y := dash_y + dash_h + 7.0
	var bar_h := 30.0 if compact else 34.0
	var ctrl_w := 248.0
	var ctrl_x := body.end.x - ctrl_w
	var tabs_avail_w := maxf(320.0, ctrl_x - body.position.x - 12.0)
	var branch_defs := [
		{"id": "生产", "lbl": "生产工业", "icon": "factory", "accent": UITheme.AMBER},
		{"id": "军事", "lbl": "军事海军", "icon": "military", "accent": UITheme.RED},
		{"id": "社会", "lbl": "社会人文", "icon": "book", "accent": UITheme.BLUE},
	]
	var btw := clampf((tabs_avail_w - 16.0) / 3.0, 110.0, 210.0)
	var btx := body.position.x
	for bdef in branch_defs:
		var bid_s := str(bdef.id)
		var is_bact := (cur_branch == bid_s)
		var cnts: Vector2i = _branch_counts(sim, bid_s)
		var b_acc: Color = bdef.accent
		var tr := Rect2(btx, bar_y, btw, bar_h)
		var bg_c := Color(0.18, 0.165, 0.12, 0.98) if is_bact else Color(0.105, 0.13, 0.14, 0.92)
		var bd_c := UITheme.BRASS_BRIGHT if is_bact else Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.75)
		prim.panel(tr, bg_c, bd_c)
		if is_bact:
			prim.host.draw_rect(Rect2(tr.position.x + 1.0, tr.position.y + 1.0, tr.size.x - 2.0, 3.0), b_acc)
		theme.icon(prim.host, str(bdef.icon), Vector2(tr.position.x + 16.0, tr.get_center().y), 0.48, b_acc if is_bact else UITheme.MUTED)
		var cnt_txt := "%d/%d" % [cnts.x, cnts.y]
		var cnt_w := theme.measure(cnt_txt, 11, "numbers") + 14.0
		var lbl_max := maxf(40.0, tr.size.x - 42.0 - cnt_w)
		prim.text(theme.ellipsis(str(bdef.lbl), lbl_max, 13, "display"), Vector2(tr.position.x + 30.0, tr.get_center().y + 4.5), 13, UITheme.BRIGHT if is_bact else UITheme.TEXT, "display", is_bact)
		var pill_r := Rect2(tr.end.x - cnt_w - 6.0, tr.position.y + 6.0, cnt_w, bar_h - 12.0)
		prim.host.draw_rect(pill_r, Color(0.07, 0.09, 0.10, 0.85))
		prim.host.draw_rect(pill_r, b_acc if is_bact else UITheme.LINE, false, 1.0)
		prim.center_text(cnt_txt, pill_r, 11, UITheme.BRASS_BRIGHT if is_bact else UITheme.MUTED, "numbers")
		prim.register_button(tr, "set_tech_filter", [bid_s], "切换至%s科技树（已研 %d / %d）" % [str(bdef.lbl), cnts.x, cnts.y])
		btx += btw + 8.0

	if btx + 170.0 < ctrl_x:
		prim.text("左键立即研发 · Shift+左键入队 · 悬停看详情", Vector2(btx + 4.0, bar_y + bar_h * 0.5 + 4.0), 10, UITheme.MUTED)

	# ── 3. Top-Down 5-Era Tree Topology Layout (parent_y strictly < child_y) ──
	var b_tids: Array[String] = []
	var era_buckets: Dictionary = {1: [], 2: [], 3: [], 4: [], 5: []}
	var era_of: Dictionary = {}
	for tid_v in Data.TECHS:
		var tid_s: String = str(tid_v)
		var spec_t: Dictionary = Data.TECHS[tid_s]
		if str(spec_t.get("branch", spec_t.get("field", "生产"))) != cur_branch:
			continue
		var e_val: int = clampi(int(spec_t.get("era", 1)), 1, 5)
		b_tids.append(tid_s)
		era_buckets[e_val].append(tid_s)
		era_of[tid_s] = e_val

	var e_depth: Dictionary = {}
	for tid_s in b_tids:
		e_depth[tid_s] = 0
	for _pass in range(b_tids.size() + 1):
		var changed := false
		for tid_s in b_tids:
			var d := int(e_depth[tid_s])
			for rq in sim.tech_prereqs(tid_s):
				var rq_s := str(rq)
				if era_of.has(rq_s) and int(era_of[rq_s]) == int(era_of[tid_s]) and int(e_depth[rq_s]) + 1 > d:
					d = int(e_depth[rq_s]) + 1
			if d != int(e_depth[tid_s]):
				e_depth[tid_s] = d
				changed = true
		if not changed:
			break

	var node_w := 162.0
	var node_h := 56.0 if compact else 62.0
	var gap_x := 16.0
	var gap_y := 22.0 if compact else 26.0
	var era_hdr_h := 20.0 if compact else 24.0
	var band_pad := 10.0
	var max_per_row := 6
	var lane_gutter_w := 76.0

	var order_idx: Dictionary = {}
	for i_t in range(b_tids.size()):
		order_idx[b_tids[i_t]] = i_t

	var slot_of: Dictionary = {}
	var era_row_of: Dictionary = {}
	var era_rows_count: Dictionary = {}
	for e_i in range(1, 6):
		var e_tids: Array = era_buckets[e_i]
		var max_ed := 0
		for t_s in e_tids:
			max_ed = maxi(max_ed, int(e_depth[t_s]))
		var rows_in_era: Array = []
		for ed in range(max_ed + 1):
			var tier_nodes: Array = []
			for t_s in e_tids:
				if int(e_depth[t_s]) == ed:
					tier_nodes.append(t_s)
			if tier_nodes.is_empty():
				continue
			tier_nodes.sort_custom(func(a: String, b: String) -> bool:
				var pa := 0.0
				var pca := 0
				for rqa in sim.tech_prereqs(a):
					if slot_of.has(str(rqa)):
						pa += float(slot_of[str(rqa)])
						pca += 1
				var va := (pa / float(pca)) if pca > 0 else (float(int(order_idx.get(a, 0)) % 6))
				var pb := 0.0
				var pcb := 0
				for rqb in sim.tech_prereqs(b):
					if slot_of.has(str(rqb)):
						pb += float(slot_of[str(rqb)])
						pcb += 1
				var vb := (pb / float(pcb)) if pcb > 0 else (float(int(order_idx.get(b, 0)) % 6))
				if not is_equal_approx(va, vb):
					return va < vb
				return int(order_idx.get(a, 0)) < int(order_idx.get(b, 0))
			)
			if tier_nodes.size() <= max_per_row:
				rows_in_era.append(tier_nodes)
			else:
				var half := int(ceili(float(tier_nodes.size()) * 0.5))
				rows_in_era.append(tier_nodes.slice(0, half))
				rows_in_era.append(tier_nodes.slice(half))

		for r_idx in range(rows_in_era.size()):
			var r_arr: Array = rows_in_era[r_idx]
			var k := r_arr.size()
			var mean_p := 0.0
			var p_cnt := 0
			for t_s in r_arr:
				era_row_of[t_s] = r_idx
				for rqs in sim.tech_prereqs(t_s):
					if slot_of.has(str(rqs)):
						mean_p += float(slot_of[str(rqs)])
						p_cnt += 1
			var center_slot := (mean_p / float(p_cnt)) if p_cnt > 0 else (float(max_per_row - 1) * 0.5)
			var start_slot := clampf(center_slot - float(k - 1) * 0.5, 0.0, maxf(0.0, float(max_per_row - k)))
			for j in range(k):
				slot_of[str(r_arr[j])] = start_slot + float(j)
		era_rows_count[e_i] = maxi(1, rows_in_era.size())

	var era_top: Dictionary = {}
	var y_cursor := 8.0
	for e_i in range(1, 6):
		era_top[e_i] = y_cursor
		y_cursor += era_hdr_h + float(int(era_rows_count[e_i])) * (node_h + gap_y) + band_pad

	var world_tree_w := 28.0 + float(max_per_row) * node_w + float(max_per_row - 1) * gap_x
	var world_h := y_cursor + 8.0

	var graph_y := bar_y + bar_h + 6.0
	var graph_rect := Rect2(body.position.x, graph_y, body.size.x, body.end.y - graph_y)
	var inner_graph := Rect2(graph_rect.position.x + 2.0, graph_rect.position.y + 2.0, graph_rect.size.x - 4.0, graph_rect.size.y - 4.0)
	var tree_clip := Rect2(inner_graph.position.x + lane_gutter_w, inner_graph.position.y, maxf(120.0, inner_graph.size.x - lane_gutter_w), inner_graph.size.y)

	var max_sx := maxf(0.0, world_tree_w - tree_clip.size.x)
	var max_sy := maxf(0.0, world_h - inner_graph.size.y)
	var sx := clampf(float(main.tech_scroll_x), 0.0, max_sx)
	var sy := clampf(float(main.tech_scroll_y), 0.0, max_sy)

	# Era Jump & 4-Way Pan Strip (registered strictly inside bar_y right side)
	var btn_y := bar_y + (bar_h - 24.0) * 0.5
	prim.button(Rect2(ctrl_x, btn_y, 24.0, 24.0), "▲", false, "scroll_tech_tree", [0.0, -160.0], "向上滚至更早纪元", "", 11, "secondary")
	for e_i in range(1, 6):
		var target_sy: float = clampf(float(era_top[e_i]) - 4.0, 0.0, max_sy)
		var is_cur_era: bool = absf(sy - target_sy) < 90.0
		prim.button(Rect2(ctrl_x + 28.0 + float(e_i - 1) * 26.0, btn_y, 24.0, 24.0), _roman_era(e_i), is_cur_era, "jump_tech_era", [target_sy], "定位到第 %s 纪元" % _roman_era(e_i), "", 11, "default" if is_cur_era else "secondary")
	prim.button(Rect2(ctrl_x + 162.0, btn_y, 24.0, 24.0), "▼", false, "scroll_tech_tree", [0.0, 160.0], "向下滚至更晚纪元", "", 11, "secondary")
	prim.button(Rect2(ctrl_x + 190.0, btn_y, 24.0, 24.0), "◀", false, "scroll_tech_tree", [-162.0, 0.0], "向左平移科技树", "", 11, "secondary")
	prim.button(Rect2(ctrl_x + 218.0, btn_y, 24.0, 24.0), "▶", false, "scroll_tech_tree", [162.0, 0.0], "向右平移科技树", "", 11, "secondary")

	# ── 4. Tree Canvas Backdrop & Left Era Gutter + Era Horizontal Bands ──
	prim.panel(graph_rect, Color(0.048, 0.064, 0.070, 0.97), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.52))
	prim.host.draw_rect(Rect2(inner_graph.position.x, inner_graph.position.y, lane_gutter_w, inner_graph.size.y), Color(0.038, 0.048, 0.054, 0.96))
	prim.host.draw_line(Vector2(tree_clip.position.x, inner_graph.position.y), Vector2(tree_clip.position.x, inner_graph.end.y), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.42), 1.4)

	for e_i in range(1, 6):
		var raw_by := inner_graph.position.y + float(era_top[e_i]) - sy
		var band_h := era_hdr_h + float(int(era_rows_count[e_i])) * (node_h + gap_y) + band_pad - 4.0
		var band_r := Rect2(inner_graph.position.x, raw_by, inner_graph.size.x, band_h)
		if not band_r.intersects(inner_graph):
			continue
		var clipped_band := band_r.intersection(inner_graph)
		var band_col := Color(1.0, 1.0, 1.0, 0.018 if e_i % 2 == 1 else 0.040)
		prim.host.draw_rect(Rect2(tree_clip.position.x + 1.0, clipped_band.position.y, tree_clip.size.x - 2.0, clipped_band.size.y), band_col)
		if raw_by >= inner_graph.position.y - 1.0 and raw_by <= inner_graph.end.y:
			prim.host.draw_line(Vector2(inner_graph.position.x, raw_by), Vector2(inner_graph.end.x, raw_by), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.35), 1.0)
		var era_done := 0
		for t_e in era_buckets[e_i]:
			if str(t_e) in sim.completed_tech:
				era_done += 1
		if raw_by + 16.0 >= inner_graph.position.y and raw_by + 36.0 <= inner_graph.end.y:
			var med_c := Vector2(inner_graph.position.x + lane_gutter_w * 0.5, raw_by + 26.0)
			prim.host.draw_circle(med_c, 14.0, Color(0.11, 0.14, 0.15, 0.95))
			prim.host.draw_arc(med_c, 14.0, 0.0, TAU, 20, UITheme.BRASS_BRIGHT, 1.3, true)
			prim.center_text(_roman_era(e_i), Rect2(med_c - Vector2(14.0, 10.0), Vector2(28.0, 20.0)), 13, UITheme.BRASS_BRIGHT, "display")
		if raw_by + 44.0 >= inner_graph.position.y and raw_by + 58.0 <= inner_graph.end.y:
			prim.center_text("第%d纪元" % e_i, Rect2(inner_graph.position.x + 2.0, raw_by + 42.0, lane_gutter_w - 4.0, 14.0), 10, UITheme.BRIGHT)
			prim.center_text("%d/%d" % [era_done, era_buckets[e_i].size()], Rect2(inner_graph.position.x + 2.0, raw_by + 56.0, lane_gutter_w - 4.0, 13.0), 10, UITheme.GREEN if era_done == era_buckets[e_i].size() else UITheme.MUTED, "numbers")
		if raw_by + 18.0 >= inner_graph.position.y and raw_by + 20.0 <= inner_graph.end.y:
			prim.text("第 %s 纪元 · %s (%d 项)" % [_roman_era(e_i), cur_branch, era_buckets[e_i].size()], Vector2(tree_clip.position.x + 12.0, raw_by + 16.0), 11, UITheme.BRASS, "display")

	# ── 5. Compute Node Rects & Draw Top-Down Orthogonal Prerequisite Edges ──
	var node_rects: Dictionary = {}
	for tid_s in b_tids:
		var e_val: int = int(era_of[tid_s])
		var r_idx: int = int(era_row_of.get(tid_s, 0))
		var sl: float = float(slot_of.get(tid_s, 0.0))
		var nx := tree_clip.position.x + 12.0 + sl * (node_w + gap_x) - sx
		var ny2 := inner_graph.position.y + float(era_top[e_val]) + era_hdr_h + float(r_idx) * (node_h + gap_y) - sy
		node_rects[tid_s] = Rect2(nx, ny2, node_w, node_h)

	for child_id in b_tids:
		var c_rect: Rect2 = node_rects[child_id]
		var c_done: bool = child_id in sim.completed_tech
		var c_act: bool = (sim.research == child_id)
		var c_queued: bool = child_id in q_list
		var reqs: Array = sim.tech_prereqs(child_id)
		for ri in range(reqs.size()):
			var pid: String = str(reqs[ri])
			if not node_rects.has(pid):
				continue
			var p_rect: Rect2 = node_rects[pid]
			var p_done: bool = pid in sim.completed_tech
			var fan_dx := float(ri - int((reqs.size() - 1) / 2)) * 9.0
			var start_p := Vector2(p_rect.get_center().x, p_rect.end.y)
			var end_p := Vector2(c_rect.get_center().x + fan_dx, c_rect.position.y - 1.0)
			var bus_lane := float((int(round(slot_of.get(pid, 0.0))) % 3) - 1) * 3.0
			var mid_y := start_p.y + clampf((end_p.y - start_p.y) * 0.48 + bus_lane, 6.0, maxf(10.0, (end_p.y - start_p.y) - 6.0))
			var path_pts := [start_p, Vector2(start_p.x, mid_y), Vector2(end_p.x, mid_y), end_p]

			var edge_col := Color(0.42, 0.46, 0.48, 0.45)
			var ew := 1.4
			if p_done and c_done:
				edge_col = Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, 0.90)
				ew = 2.2
			elif p_done and c_act:
				edge_col = Color(UITheme.BLUE.r, UITheme.BLUE.g, UITheme.BLUE.b, 0.96)
				ew = 2.4
			elif c_queued or (c_act and not p_done):
				edge_col = Color(UITheme.AMBER.r, UITheme.AMBER.g, UITheme.AMBER.b, 0.90)
				ew = 2.1
			elif p_done:
				edge_col = Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.85)
				ew = 1.9
			_draw_clipped_edge(prim.host, path_pts, tree_clip, edge_col, ew, true)

	# ── 6. Render Illustrated Tech Cards & Register Click / Shift+Click / Hover Actions ──
	for tid_s in b_tids:
		var nr2: Rect2 = node_rects[tid_s]
		if not nr2.intersects(tree_clip):
			continue
		var vr: Rect2 = nr2.intersection(tree_clip)
		if vr.size.x < 18.0 or vr.size.y < 18.0:
			continue

		var spec_t: Dictionary = Data.TECHS[tid_s]
		var is_done: bool = tid_s in sim.completed_tech
		var is_act: bool = (sim.research == tid_s)
		var q_pos: int = q_list.find(tid_s)
		var can_res: bool = sim.tech_prereqs_met(tid_s)
		var eff_c: float = sim.tech_effective_cost(tid_s)
		var spread_p: float = float(sim.tech_spread_progress.get(tid_s, 0.0))
		var is_hov: bool = vr.has_point(prim.hover_pos)

		var fill_col := Color(0.088, 0.106, 0.114, 0.94)
		var edge_c := Color(0.34, 0.38, 0.40, 0.72)
		if is_done:
			fill_col = Color(0.105, 0.205, 0.140, 0.97)
			edge_c = UITheme.GREEN
		elif is_act:
			fill_col = Color(0.105, 0.180, 0.275, 0.99)
			edge_c = UITheme.BLUE
		elif q_pos >= 0:
			fill_col = Color(0.145, 0.155, 0.115, 0.98)
			edge_c = UITheme.BRASS_BRIGHT
		elif can_res:
			fill_col = Color(0.135, 0.158, 0.145, 0.97)
			edge_c = UITheme.BRASS
		if is_hov:
			fill_col = fill_col.lightened(0.08)

		prim.host.draw_rect(vr, fill_col)
		prim.host.draw_rect(vr, UITheme.BRIGHT if is_hov else edge_c, false, 1.9 if (is_act or q_pos >= 0 or is_hov) else 1.2)
		if vr.size.x > 6.0 and vr.size.y > 6.0:
			prim.host.draw_rect(Rect2(vr.position.x + 1.0, vr.position.y + 1.0, minf(3.0, vr.size.x - 2.0), vr.size.y - 2.0), edge_c)

		# Left Dedicated Tech Illustration
		var art_sz := Vector2(50.0, node_h - 14.0)
		var art_r := Rect2(nr2.position + Vector2(5.0, 5.0), art_sz)
		var art_dimmed := not (is_done or is_act or can_res or q_pos >= 0 or is_hov)
		theme.draw_tech_illustration(prim.host, tid_s, art_r, art_dimmed, edge_c, tree_clip)

		# Queue Number / Active Research / Done Stamp Badge overlaid on top-left of art frame
		if is_act or q_pos >= 0:
			var badge_txt := "研发中" if is_act else "#%d" % (q_pos + 1)
			var badge_w := 36.0 if is_act else 22.0
			var b_rect := Rect2(nr2.position + Vector2(5.0, 5.0), Vector2(badge_w, 14.0))
			if b_rect.intersects(tree_clip):
				var b_clip := b_rect.intersection(tree_clip)
				prim.host.draw_rect(b_clip, UITheme.BLUE.darkened(0.45) if is_act else Color(0.18, 0.13, 0.05, 0.94))
				prim.host.draw_rect(b_clip, UITheme.BRIGHT if is_act else UITheme.BRASS_BRIGHT, false, 1.0)
				if b_clip.size.x >= badge_w - 2.0 and b_clip.size.y >= 12.0:
					prim.center_text(badge_txt, b_clip, 9, UITheme.BRIGHT, "numbers")

		# Text Column strictly clipped within tree_clip bounds
		var text_x := nr2.position.x + art_sz.x + 9.0
		var text_w := nr2.end.x - text_x - 5.0
		if text_x >= tree_clip.position.x and text_x + 36.0 <= tree_clip.end.x:
			var fit_w := minf(text_w, tree_clip.end.x - text_x - 3.0)
			var title_col := UITheme.BRIGHT if (is_done or is_act or can_res or q_pos >= 0) else UITheme.TEXT.darkened(0.15)
			var y1 := nr2.position.y + 18.0
			if y1 - 11.0 >= tree_clip.position.y and y1 + 3.0 <= tree_clip.end.y:
				prim.text(theme.ellipsis(str(spec_t.name), fit_w, 11, "display"), Vector2(text_x, y1), 11, title_col, "display", is_act or is_hov)

			var y2 := nr2.position.y + 34.0
			if y2 - 10.0 >= tree_clip.position.y and y2 + 3.0 <= tree_clip.end.y:
				var stat_lbl := "✓ 已掌握" if is_done else ("%d%% · %.0f周" % [int(round(clampf(float(sim.research_progress) / maxf(eff_c, 1.0), 0.0, 1.0) * 100.0)), ceil(maxf(0.0, eff_c - float(sim.research_progress)) / maxf(rate, 1.0))] if is_act else ("队列 #%d · %.1fk" % [q_pos + 1, eff_c / 1000.0] if q_pos >= 0 else ("%s · %.1fk" % [_roman_era(int(spec_t.get("era", 1))), eff_c / 1000.0])))
				if not is_done and not is_act and q_pos < 0 and spread_p > 1.0:
					stat_lbl = "传播 %d%% · %.1fk" % [int(round(clampf(spread_p / maxf(eff_c, 1.0), 0.0, 1.0) * 100.0)), eff_c / 1000.0]
				var stat_col := UITheme.GREEN if is_done else (UITheme.BLUE if is_act else (UITheme.BRASS_BRIGHT if (q_pos >= 0 or spread_p > 1.0 or can_res) else UITheme.MUTED))
				prim.text(theme.ellipsis(stat_lbl, fit_w, 10, "numbers"), Vector2(text_x, y2), 10, stat_col, "numbers")

			var y3 := nr2.position.y + (47.0 if compact else 49.0)
			if y3 - 9.0 >= tree_clip.position.y and y3 + 3.0 <= tree_clip.end.y:
				var missing_cnt := 0
				for rqs in sim.tech_prereqs(tid_s):
					if not (str(rqs) in sim.completed_tech):
						missing_cnt += 1
				var hint_s := _tech_short_badge(tid_s, spec_t, missing_cnt)
				prim.text(theme.ellipsis(hint_s, fit_w, 9, "body"), Vector2(text_x, y3), 9, UITheme.BRASS_BRIGHT if (is_done or can_res or is_act) else UITheme.MUTED)

		# Progress bar along card bottom
		if is_act or (not is_done and spread_p > 0.0):
			var bar_r := Rect2(nr2.position.x + 6.0, nr2.end.y - 5.0, nr2.size.x - 12.0, 3.0)
			if bar_r.intersects(tree_clip):
				var b_c := bar_r.intersection(tree_clip)
				var bar_f: float = clampf((float(sim.research_progress) if is_act else spread_p) / maxf(eff_c, 1.0), 0.0, 1.0)
				prim.host.draw_rect(b_c, Color(0.04, 0.05, 0.06, 0.90))
				prim.host.draw_rect(Rect2(b_c.position.x, b_c.position.y, b_c.size.x * bar_f, b_c.size.y), UITheme.BLUE if is_act else UITheme.BRASS_BRIGHT)

		prim.register_button(vr, "select_tech_node", [tid_s], "tip:tech:" + tid_s)


static func _draw_companies_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	# ── Right Column: Prestige Goods, Holdings & Charter Summary ──
	var sy := TabHelpers.section_header(prim, sr, "特许公司与总部控股 (%d/%d)" % [sim.companies.size(), sim.max_companies()])
	var pg_list: Array = sim.active_prestige_goods()
	var total_owned_lv := 0
	var total_comp_div := 0.0
	for cid_s in sim.companies:
		var hd_s: Dictionary = sim.company_holdings.get(str(cid_s), {})
		total_owned_lv += int(hd_s.get("owned_levels", 1))
		total_comp_div += float(hd_s.get("weekly_dividend", 0.0))
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 25.0), "公司控股总产线", "%d 级" % total_owned_lv, UITheme.BRASS_BRIGHT)
	sy += 28.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 25.0), "公司周红利回流", UITheme.money(total_comp_div), UITheme.GREEN)
	sy += 30.0

	if not sim.companies.is_empty() and sy + 64.0 <= sr.end.y - 70.0:
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "旗下控股总部动态")
		for cid_h in sim.companies:
			if sy + 44.0 > sr.end.y - 70.0:
				break
			var hd: Dictionary = sim.company_holdings.get(str(cid_h), {})
			var c_sp: Dictionary = Data.COMPANIES.get(str(cid_h), {})
			var hq_r: String = str(hd.get("hq", sim.capital_region()))
			var hq_nm: String = str(sim.regions_meta.get(hq_r, {}).get("name", hq_r))
			var hbox := Rect2(sr.position.x, sy, sr.size.x, 40.0)
			prim.panel(hbox, UITheme.INSET, UITheme.BRASS)
			prim.text(theme.ellipsis("%s · 总部:%s" % [str(c_sp.get("name", cid_h)), hq_nm], hbox.size.x - 16.0, 11, "display"), hbox.position + Vector2(8.0, 15.0), 11, UITheme.BRIGHT, "display")
			prim.text(theme.ellipsis("控股 %d 级 · 红利 %s/周 · 自主扩建 %d%%" % [int(hd.get("owned_levels", 1)), UITheme.money(float(hd.get("weekly_dividend", 0.0))), int(roundf(float(hd.get("expand_progress", 0.0))))], hbox.size.x - 16.0, 10, "numbers"), hbox.position + Vector2(8.0, 32.0), 10, UITheme.GREEN, "numbers")
			sy += 44.0

	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "已激活名牌精品")
	if pg_list.is_empty():
		var ebox := Rect2(sr.position.x, sy, sr.size.x, 54.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("繁荣度≥65%或授皇家专营解锁(+12%溢价)", ebox, 11, UITheme.MUTED)
	else:
		for pg in pg_list:
			if sy + 28.0 > sr.end.y:
				break
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 25.0), "★ " + str(pg.get("name", "")), "+12% 溢价", UITheme.GREEN)
			sy += 28.0

	# ── Center Workspace: Chartered Companies Cards ──
	var cy := TabHelpers.section_header(prim, area, "可设特许垄断公司与四大商业宪章")
	var cids := Data.COMPANIES.keys()
	var cols := 2 if area.size.x >= 760.0 else 1
	var cw := (area.size.x - float(cols - 1) * 10.0) / float(cols)
	var card_h := 148.0 if cols == 2 else 138.0
	var stride := card_h + 8.0
	var vis_rows := clampi(int((area.end.y - 34.0 - cy + 8.0) / stride), 2, 5)
	var total_rows := maxi(1, ceili(float(cids.size()) / float(cols)))
	var start_row := clampi(main.company_page, 0, maxi(0, total_rows - vis_rows))

	for idx in range(start_row * cols, mini((start_row + vis_rows) * cols, cids.size())):
		var li := idx - start_row * cols
		var cid: String = cids[idx]
		var cspec: Dictionary = Data.COMPANIES[cid]
		var card := Rect2(area.position.x + float(li % cols) * (cw + 10.0), cy + float(int(li / cols)) * stride, cw, card_h)
		if card.end.y > area.end.y - 32.0:
			break
		var founded: bool = sim.companies.has(cid)
		var cur_ch: String = str(sim.company_charters.get(cid, ""))
		var prosp: float = float(sim.company_prosperity.get(cid, 0.0))
		# 只读：holdings 的物化在 reset/周更公司 tick 中完成，绘制循环不得改写 sim 状态。
		var hold_c: Dictionary = sim.company_holdings.get(str(cid), {}) if founded else {}
		prim.glass_card(card, UITheme.BRASS_BRIGHT if founded else UITheme.LINE, true)

		var total_lvl := 0
		for rid in sim.buildings:
			total_lvl += int(sim.buildings[rid].get(cspec.building, 0))
		var req_b: String = Data.BUILDINGS.get(cspec.building, {}).get("name", cspec.building)
		var comp_gid: String = str(cspec.get("prestige_good", ""))
		if comp_gid == "":
			var b_out: Dictionary = Data.BUILDINGS.get(cspec.building, {}).get("out", {})
			if not b_out.is_empty():
				comp_gid = str(b_out.keys()[0])
		var comp_tex: Texture2D = theme.good_texture(comp_gid) if comp_gid != "" else theme.building_texture(str(cspec.building), "")
		var ctx := card.position.x + 12.0
		if comp_tex != null:
			var cart := Rect2(card.position.x + 10.0, card.position.y + 10.0, 44.0, 44.0)
			prim.host.draw_texture_rect(comp_tex, cart, false, Color.WHITE)
			prim.host.draw_rect(cart, UITheme.BRASS_BRIGHT if founded else UITheme.LINE, false, 1.1)
			ctx = cart.end.x + 10.0

		var txt_max := maxf(80.0, card.end.x - ctx - 122.0)
		var ch_name: String = Data.COMPANY_CHARTERS.get(cur_ch, {}).get("name", "未授宪章")
		var title_tag: String = ch_name if founded else str(cspec.get("bonus_name", "-"))
		prim.text(theme.ellipsis("%s [%s]" % [cspec.name, title_tag], txt_max, 14, "display"), Vector2(ctx, card.position.y + 22.0), 14, UITheme.BRIGHT, "display", true)
		var status_line: String = ""
		if founded:
			var hq_rid_c: String = str(hold_c.get("hq", sim.capital_region()))
			var hq_nm_c: String = str(sim.regions_meta.get(hq_rid_c, {}).get("name", hq_rid_c))
			status_line = "总部:%s · 控股 %d/%d级%s · 红利 %s/周 · 扩建 %d%%" % [
				hq_nm_c, int(hold_c.get("owned_levels", 1)), total_lvl, req_b,
				UITheme.money(float(hold_c.get("weekly_dividend", 0.0))),
				int(roundf(float(hold_c.get("expand_progress", 0.0)))),
			]
		else:
			status_line = "核心: %s (%d/%d级) | %s" % [req_b, total_lvl, int(cspec.threshold), cspec.desc]
		var s_lines := theme.wrap(status_line, txt_max, 11)
		for si in range(mini(2, s_lines.size())):
			prim.text(s_lines[si], Vector2(ctx, card.position.y + 40.0 + float(si) * 15.0), 11, UITheme.GREEN if total_lvl >= int(cspec.threshold) else UITheme.MUTED)

		var fbtn := Rect2(card.end.x - 114.0, card.position.y + 10.0, 104.0, 26.0)
		var can_found: bool = total_lvl >= int(cspec.threshold) and sim.treasury >= 30000.0
		if founded:
			var can_acq: bool = sim.treasury >= 12000.0
			prim.button(fbtn, "注资扩股 £12K", false, "company_acquire_level", [cid], "向%s总部注资 £12,000 扩建并控股 1 级%s（繁荣度+8%%）" % [str(cspec.name), req_b], "", 10, "primary" if can_acq else "secondary")
		else:
			prim.button(fbtn, "成立 £30K", false, "found_company", [cid], cspec.desc, "", 11, "primary" if can_found else "secondary")

		var ch_order := [
			{"id": "trade", "lbl": "贸易宪章"},
			{"id": "industrial", "lbl": "工业垄断"},
			{"id": "colonial", "lbl": "殖民拓殖"},
			{"id": "monopoly", "lbl": "皇家专营"},
		]
		var chw := (card.size.x - 40.0) / 4.0
		if founded:
			var prestige_on: bool = prosp >= 65.0 or cur_ch == "monopoly"
			prim.progress_row(Rect2(card.position.x + 12.0, card.end.y - 68.0, card.size.x - 24.0, 26.0), "繁荣声誉" + (" (名牌★)" if prestige_on else ""), prosp / 100.0, UITheme.GREEN if prestige_on else UITheme.BRASS_BRIGHT, "%d%%" % int(round(prosp)))
			for chi in range(ch_order.size()):
				var co: Dictionary = ch_order[chi]
				var ch_spec: Dictionary = Data.COMPANY_CHARTERS[co.id]
				prim.button(Rect2(card.position.x + 12.0 + float(chi) * (chw + 5.0), card.end.y - 34.0, chw, 25.0), co.lbl, cur_ch == co.id, "grant_charter", [cid, co.id], "%s (耗10权威)" % ch_spec.desc, "", 10, "default" if cur_ch == co.id else "secondary")
		else:
			var thr := maxi(1, int(cspec.threshold))
			prim.progress_row(Rect2(card.position.x + 12.0, card.end.y - 54.0, card.size.x - 24.0, 26.0), "需「%s」%d 级" % [req_b, thr], clampf(float(total_lvl) / float(thr), 0.0, 1.0), UITheme.GREEN if total_lvl >= thr else UITheme.BRASS, "%d/%d" % [total_lvl, thr])
			prim.text("成立公司后解锁四项特许宪章", Vector2(card.position.x + 12.0, card.end.y - 14.0), 10, UITheme.MUTED)

	var footer := Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0)
	main.company_page = TabHelpers.draw_scroll_footer(prim, footer, start_row, vis_rows, total_rows, "set_company_page", cy, cids.size(), cols)


static func _draw_decisions_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	# ── Right Column: Treasury & Completed Historical Decisions ──
	var sy := TabHelpers.section_header(prim, sr, "决策国库储备")
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "国库现金", UITheme.money(sim.treasury), UITheme.BRIGHT)
	sy += 30.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "国家权威", "%.0f" % sim.authority, UITheme.BLUE)
	sy += 30.0
	TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "已执行决议", "%d 项" % sim.completed_decisions.size(), UITheme.GREEN)
	sy += 38.0
	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "已成宪历史壮举")
	if sim.completed_decisions.is_empty():
		var ebox := Rect2(sr.position.x, sy, sr.size.x, 62.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("尚未颁行重大历史决议", ebox, 12, UITheme.MUTED)
	else:
		for did in sim.completed_decisions:
			if sy + 28.0 > sr.end.y:
				break
			var nm := str(did)
			for d in Data.DECISIONS:
				if str(d.id) == str(did):
					nm = str(d.name)
					break
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 25.0), nm, "已颁行 ✓", UITheme.GREEN)
			sy += 29.0

	# ── Center Workspace: Applicable Historical Decisions Cards ──
	var list: Array = []
	for d in Data.DECISIONS:
		var ok: bool = ("ALL" in d.countries) or (sim.player in d.countries) or (("UNRECOGNIZED" in d.countries) and not sim.is_decentralized() and not sim.is_recognized())
		var done_d: bool = d.id in sim.completed_decisions
		if ok or done_d:
			list.append({"d": d, "eligible": ok})
	var dy := TabHelpers.section_header(prim, area, "适用国家大政与跨洋工程决议 (%d 项)" % list.size())

	var cols := 2 if area.size.x >= 740.0 else 1
	var cw := (area.size.x - float(cols - 1) * 10.0) / float(cols)
	var card_h := 136.0 if cols == 2 else 130.0
	var stride := card_h + 8.0
	var vis_rows := clampi(int((area.end.y - 26.0 - dy + 8.0) / stride), 2, 5)
	var total_rows := maxi(1, ceili(float(list.size()) / float(cols)))
	var start_row := clampi(main.decision_page, 0, maxi(0, total_rows - vis_rows))

	for idx in range(start_row * cols, mini((start_row + vis_rows) * cols, list.size())):
		var li := idx - start_row * cols
		var item: Dictionary = list[idx]
		var d: Dictionary = item.d
		var done: bool = d.id in sim.completed_decisions
		var card := Rect2(area.position.x + float(li % cols) * (cw + 10.0), dy + float(int(li / cols)) * stride, cw, card_h)
		if card.end.y > area.end.y - 24.0:
			break
		prim.glass_card(card, UITheme.GREEN if done else UITheme.BRASS_BRIGHT, true)

		prim.text(theme.ellipsis(d.name, cw - 134.0, 15, "display"), card.position + Vector2(12.0, 23.0), 15, UITheme.BRIGHT, "display", true)
		var req_tech: String = str(d.get("tech", ""))
		var t_ok: bool = req_tech == "" or req_tech in sim.completed_tech
		var t_name: String = str(Data.TECHS.get(req_tech, {}).get("name", "无")) if req_tech != "" else "无"
		prim.text(theme.ellipsis("耗资 %s · 权威 %d · 科技《%s》%s" % [UITheme.money(float(d.cost_money)), int(d.cost_auth), t_name, "✓" if t_ok else "✗"], cw - 24.0, 11, "body"), card.position + Vector2(12.0, 44.0), 11, UITheme.GREEN if t_ok else UITheme.AMBER)
		var scope_names: Array[String] = []
		for sc in d.countries:
			scope_names.append(sim.country_name(str(sc)))
		var scopes: String = "全球通用决议" if ("ALL" in d.countries) else ("未受承认主权国" if ("UNRECOGNIZED" in d.countries) else ("适用: " + "、".join(scope_names)))
		prim.text(theme.ellipsis(scopes, cw - 24.0, 11, "body"), card.position + Vector2(12.0, 62.0), 11, UITheme.MUTED)

		var d_lines := theme.wrap(d.desc, card.size.x - 24.0, 11)
		for l_i in range(mini(3, d_lines.size())):
			prim.text(d_lines[l_i], card.position + Vector2(12.0, 82.0 + float(l_i) * 15.0), 11, UITheme.TEXT)

		var dbtn := Rect2(card.end.x - 118.0, card.position.y + 10.0, 108.0, 26.0)
		if done:
			prim.button(dbtn, "已执行完成 ✓", true, "", [], "该历史决议已执行生效", "", 11, "default")
		else:
			prim.button(dbtn, "执行决议", false, "enact_decision", [d.id], d.desc, "", 11, "primary")

	var footer := Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0)
	main.decision_page = TabHelpers.draw_scroll_footer(prim, footer, start_row, vis_rows, total_rows, "set_decision_page", dy, list.size(), cols)

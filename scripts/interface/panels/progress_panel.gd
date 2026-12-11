extends RefCounted
## Commercial-Grade Victoria 3 Progress & Empire Panels:
## 1. Technology Tree (TIER_L ~95% vw):
##    - Top 3-Box Strip (Active Research + 3-Branch Natural Tech Spread | Clickable Queue Chips | Weekly Innovation vs Cap & Search)
##    - Production / Military / Society Tabs + Era I-V Quick Jump Scroll
##    - Topological Intra-Era Depth + Parent-Barycenter Untangled Bezier DAG + Oil-Painting Tech Plates + Unlock Badges
## 2. Chartered Companies (TIER_M Dual-Column Master+Detail):
##    - Company Holdings, Weekly Dividends, HQ Expansion, Prosperity & Prestige Goods + 4 Royal Charters & Capital Injection
## 3. Journal, Decisions & Era Milestones (TIER_M):
##    - Journal Entries (with live ratio bars & rewards) | Decisions (with readiness checks) | Era Milestones | Chronicle

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")


class TechTreeCanvas extends Control:
	## Lightweight cubic Bezier prerequisite edge renderer for native V3 Tech DAG.
	var edges: Array = [] # [{"from": Vector2, "to": Vector2, "color": Color, "width": float}]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for e_v in edges:
			var e: Dictionary = e_v
			var p0: Vector2 = e.from
			var p1: Vector2 = e.to
			var mid_y: float = (p0.y + p1.y) * 0.5
			var pts := PackedVector2Array()
			var steps := 14
			for si in range(steps + 1):
				var t: float = float(si) / float(steps)
				var u: float = 1.0 - t
				var c0 := Vector2(p0.x, mid_y)
				var c1 := Vector2(p1.x, mid_y)
				var pt := (u * u * u) * p0 + (3.0 * u * u * t) * c0 + (3.0 * u * t * t) * c1 + (t * t * t) * p1
				pts.append(pt)
			draw_polyline(pts, e.color, float(e.width), true)
			# Crisp directional arrowhead
			var arrow := PackedVector2Array([p1, p1 + Vector2(-4.0, -7.0), p1 + Vector2(4.0, -7.0)])
			draw_colored_polygon(arrow, e.color)


var ui_root
var main_ref
var vtheme: Vic3Theme

var tech_branch: String = "生产"
var tech_search: String = ""
var selected_company: String = "carnegie_steel"
var companies_tab: String = "companies"
var comp_filter: String = "all" # "all" | "founded" | "eligible"
var comp_search: String = ""
var selected_exchange: String = "nyse"
var selected_ipo_exchange: String = ""
var selected_found_rid: String = ""
var journal_tab: String = "entries"


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open_tech_tree(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var w_res: float = float(sim.weekly_research_rate()) if sim.has_method("weekly_research_rate") else 20.0
	var w_spr: float = float(sim.weekly_tech_spread_rate()) if sim.has_method("weekly_tech_spread_rate") else 10.0
	var body: Control = _build_tech_tree_body()
	ui_root.drawer_host.open_view(
		"technology",
		DrawerHost.WidthTier.TIER_L,
		"帝国科技树谱",
		"已掌握 %d / %d 项科技 · 周创新 %.1f (上限 %.0f) · 自然传播 +%.1f/周" % [
			sim.completed_tech.size(), Data.TECHS.size(), w_res, float(sim.innovation_cap), w_spr
		],
		body,
		{"branch": tech_branch},
		push_history
	)


func open_companies(push_history: bool = true, tab_override: String = "") -> void:
	if main_ref == null or main_ref.sim == null:
		return
	if tab_override != "":
		companies_tab = tab_override
	var sim = main_ref.sim
	var max_c: int = int(sim.max_companies()) if sim.has_method("max_companies") else 3
	var ex_n: int = sim.stock_exchanges.size() if sim.stock_exchanges is Dictionary else 0
	var sdiv: float = float(sim.stock_dividend_income) if sim.get("stock_dividend_income") != null else 0.0
	var body: Control = _build_companies_body()
	ui_root.drawer_host.open_view(
		"companies",
		DrawerHost.WidthTier.TIER_L,
		"特许公司与全球证券交易所",
		"特许名额 %d / %d · 全球交易所 %d 所 · 主权股票周分红 %s" % [sim.companies.size(), max_c, ex_n, Vic3Theme.money(sdiv)],
		body,
		{"tab": companies_tab},
		push_history
	)


func open_journal(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var body: Control = _build_journal_body()
	ui_root.drawer_host.open_view(
		"journal",
		DrawerHost.WidthTier.TIER_L,
		"帝国日志、国家决议与时代宿命",
		"已完成历史纪略 %d · 重大决议 %d" % [sim.completed_journals.size(), sim.completed_decisions.size()],
		body,
		{"tab": journal_tab},
		push_history
	)


func _build_tech_tree_body() -> Control:
	var sim = main_ref.sim
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)

	# ── 1. Top 3-Box Summary Strip ──
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	root.add_child(strip)

	# Box 1: Currently Researching + 3-Branch Natural Tech Spread
	var box1 := PanelContainer.new()
	box1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box1.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	strip.add_child(box1)
	var b1v := VBoxContainer.new()
	b1v.add_theme_constant_override("separation", 4)
	box1.add_child(b1v)

	var cur_t: String = str(sim.research)
	var rate: float = maxf(1.0, float(sim.weekly_research_rate()) if sim.has_method("weekly_research_rate") else 20.0)
	if cur_t != "" and Data.TECHS.has(cur_t):
		var eff_c: float = float(sim.tech_effective_cost(cur_t)) if sim.has_method("tech_effective_cost") else 1800.0
		var pct: float = clampf(float(sim.research_progress) / maxf(eff_c, 1.0) * 100.0, 0.0, 100.0)
		var rem_w: int = maxi(1, int(ceil(maxf(0.0, eff_c - float(sim.research_progress)) / rate)))
		var l_cur := Label.new()
		l_cur.text = "主导研发：%s  (%.0f / %.0f · 余 %d 周)" % [str(Data.TECHS[cur_t].get("name", cur_t)), float(sim.research_progress), eff_c, rem_w]
		l_cur.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		l_cur.add_theme_font_override("font", vtheme.font("display"))
		b1v.add_child(l_cur)
		var pb := ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = pct
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0.0, 7.0)
		b1v.add_child(pb)
		TooltipBinder.bind(box1, ui_root.tooltip_overlay, "tip:tech:" + cur_t)
	else:
		var l_idle := Label.new()
		l_idle.text = "科研待命中 — 点击下方任意科技卡立即开始研发"
		l_idle.add_theme_color_override("font_color", Vic3Theme.AMBER)
		b1v.add_child(l_idle)

	var spr_targets: Dictionary = sim.active_tech_spread_targets() if sim.has_method("active_tech_spread_targets") else {}
	var spr_parts: Array[String] = []
	for br_s in ["生产", "军事", "社会"]:
		if spr_targets.has(br_s):
			var stid: String = str(spr_targets[br_s])
			var scost: float = maxf(1.0, float(sim.tech_effective_cost(stid)) if sim.has_method("tech_effective_cost") else 1800.0)
			var spct: int = int(round(clampf(float(sim.tech_spread_progress.get(stid, 0.0)) / scost, 0.0, 1.0) * 100.0))
			spr_parts.append("%s:%s(%d%%)" % [br_s, str(Data.TECHS.get(stid, {}).get("name", stid)), spct])
		else:
			spr_parts.append("%s:已满" % br_s)
	var spr_l := Label.new()
	spr_l.text = "自然传播： " + " · ".join(spr_parts)
	spr_l.clip_text = true
	spr_l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	spr_l.add_theme_font_size_override("font_size", 10)
	b1v.add_child(spr_l)

	# Box 2: Interactive Research Queue Chips
	var box2 := PanelContainer.new()
	box2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box2.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
	strip.add_child(box2)
	var b2v := VBoxContainer.new()
	b2v.add_theme_constant_override("separation", 4)
	box2.add_child(b2v)

	var q_hdr := HBoxContainer.new()
	b2v.add_child(q_hdr)
	var q_arr: Array = sim.research_queue if sim.research_queue is Array else []
	var q_title := Label.new()
	q_title.text = "研究队列 (%d)" % q_arr.size()
	q_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_title.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	q_title.add_theme_font_override("font", vtheme.font("display"))
	q_title.add_theme_font_size_override("font_size", 12)
	q_hdr.add_child(q_title)
	if not q_arr.is_empty():
		var clq := Button.new()
		clq.text = "清空队列"
		clq.add_theme_font_size_override("font_size", 10)
		clq.pressed.connect(func():
			main_ref._dispatch_action("clear_research_queue", [])
			open_tech_tree(false)
		)
		q_hdr.add_child(clq)

	if q_arr.is_empty():
		var qe := Label.new()
		qe.text = "Shift+左键点击科技卡加入顺序研究队列"
		qe.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		qe.add_theme_font_size_override("font_size", 11)
		b2v.add_child(qe)
	else:
		var q_flow := HFlowContainer.new()
		q_flow.add_theme_constant_override("h_separation", 4)
		q_flow.add_theme_constant_override("v_separation", 3)
		b2v.add_child(q_flow)
		for qi in range(mini(5, q_arr.size())):
			var qtid: String = str(q_arr[qi])
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 2)
			var qb := Button.new()
			qb.text = "#%d %s" % [qi + 1, str(Data.TECHS.get(qtid, {}).get("name", qtid))]
			qb.add_theme_font_size_override("font_size", 10)
			qb.custom_minimum_size = Vector2(0.0, 22.0)
			var cap_qt: String = qtid
			qb.pressed.connect(func():
				main_ref.click_research_tech(cap_qt)
				open_tech_tree(false)
			)
			chip.add_child(qb)
			var rmb := Button.new()
			rmb.text = "×"
			rmb.add_theme_font_size_override("font_size", 10)
			rmb.custom_minimum_size = Vector2(20.0, 22.0)
			rmb.pressed.connect(func():
				main_ref._dispatch_action("remove_research_queue", [cap_qt])
				open_tech_tree(false)
			)
			chip.add_child(rmb)
			q_flow.add_child(chip)

	# Box 3: Innovation vs Cap + Search
	var box3 := PanelContainer.new()
	box3.custom_minimum_size = Vector2(296.0, 0.0)
	box3.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
	TooltipBinder.bind_metric(box3, ui_root.tooltip_overlay, "innovation")
	strip.add_child(box3)
	var b3v := VBoxContainer.new()
	b3v.add_theme_constant_override("separation", 4)
	box3.add_child(b3v)
	var inno_l := Label.new()
	inno_l.text = "每周创新：%.1f / %.0f 上限 · 识字率 %.1f%%" % [rate, float(sim.innovation_cap), float(sim.literacy)]
	inno_l.add_theme_color_override("font_color", Vic3Theme.BLUE)
	inno_l.add_theme_font_size_override("font_size", 11)
	b3v.add_child(inno_l)
	var s_le := LineEdit.new()
	s_le.placeholder_text = "搜索 %d 项科技..." % Data.TECHS.size()
	s_le.text = tech_search
	s_le.clear_button_enabled = true
	s_le.custom_minimum_size = Vector2(0.0, 26.0)
	s_le.text_changed.connect(func(nt: String):
		tech_search = nt
		open_tech_tree(false)
	)
	b3v.add_child(s_le)

	# ── 2. Branch Tabs + Era I-V Quick Scroll Jump ──
	var bar_hb := HBoxContainer.new()
	bar_hb.add_theme_constant_override("separation", 10)
	root.add_child(bar_hb)

	var branch_tabs: Array = []
	for br_k in ["生产", "军事", "社会"]:
		var cnt: Vector2i = _branch_done_total(sim, br_k)
		var b_nm := "生产工业" if br_k == "生产" else ("军事海军" if br_k == "军事" else "社会人文")
		branch_tabs.append({"id": br_k, "label": "%s (%d/%d)" % [b_nm, cnt.x, cnt.y]})
	var btabs := UIComponents.make_tab_strip(branch_tabs, tech_branch, func(bid: String):
		tech_branch = bid
		main_ref.tech_filter = bid
		open_tech_tree(false)
	, vtheme)
	btabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_hb.add_child(btabs)

	var era_hb := HBoxContainer.new()
	era_hb.add_theme_constant_override("separation", 3)
	bar_hb.add_child(era_hb)
	var roman_eras := ["", "I", "II", "III", "IV", "V"]

	# ── 3. Pannable Untangled Barycenter Bezier Tech Tree Canvas ──
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(sc)

	var b_tids: Array[String] = []
	var era_buckets: Dictionary = {1: [], 2: [], 3: [], 4: [], 5: []}
	var era_of: Dictionary = {}
	var q_l: String = tech_search.strip_edges().to_lower()
	for tid_v in Data.TECHS.keys():
		var tid: String = str(tid_v)
		var ts: Dictionary = Data.TECHS[tid]
		var br: String = str(ts.get("branch", ts.get("field", "生产")))
		if q_l == "" and br != tech_branch:
			continue
		if q_l != "" and not str(ts.get("name", tid)).to_lower().contains(q_l) and not tid.to_lower().contains(q_l):
			continue
		var er: int = clampi(int(ts.get("era", 1)), 1, 5)
		b_tids.append(tid)
		(era_buckets[er] as Array).append(tid)
		era_of[tid] = er

	# Intra-era topological depth so child tech always lies strictly below its intra-era parent
	var e_depth: Dictionary = {}
	for tid_s in b_tids:
		e_depth[tid_s] = 0
	for _pass in range(b_tids.size() + 1):
		var changed := false
		for tid_s in b_tids:
			var d: int = int(e_depth[tid_s])
			var reqs_t: Array = sim.tech_prereqs(tid_s) if sim.has_method("tech_prereqs") else []
			for rq in reqs_t:
				var rq_s: String = str(rq)
				if era_of.has(rq_s) and int(era_of[rq_s]) == int(era_of[tid_s]) and int(e_depth[rq_s]) + 1 > d:
					d = int(e_depth[rq_s]) + 1
			if d != int(e_depth[tid_s]):
				e_depth[tid_s] = d
				changed = true
		if not changed:
			break

	var order_idx: Dictionary = {}
	for i_t in range(b_tids.size()):
		order_idx[b_tids[i_t]] = i_t

	var slot_of: Dictionary = {}
	var era_row_of: Dictionary = {}
	var era_rows_count: Dictionary = {}
	var max_cols: int = 1
	var max_per_row: int = 6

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
				for rqa in (sim.tech_prereqs(a) if sim.has_method("tech_prereqs") else []):
					if slot_of.has(str(rqa)):
						pa += float(slot_of[str(rqa)])
						pca += 1
				var va: float = (pa / float(pca)) if pca > 0 else float(int(order_idx.get(a, 0)) % max_per_row)
				var pb := 0.0
				var pcb := 0
				for rqb in (sim.tech_prereqs(b) if sim.has_method("tech_prereqs") else []):
					if slot_of.has(str(rqb)):
						pb += float(slot_of[str(rqb)])
						pcb += 1
				var vb: float = (pb / float(pcb)) if pcb > 0 else float(int(order_idx.get(b, 0)) % max_per_row)
				if not is_equal_approx(va, vb):
					return va < vb
				return int(order_idx.get(a, 0)) < int(order_idx.get(b, 0))
			)
			if tier_nodes.size() <= max_per_row:
				rows_in_era.append(tier_nodes)
			else:
				var half: int = int(ceili(float(tier_nodes.size()) * 0.5))
				rows_in_era.append(tier_nodes.slice(0, half))
				rows_in_era.append(tier_nodes.slice(half))

		for r_idx in range(rows_in_era.size()):
			var r_arr: Array = rows_in_era[r_idx]
			var k: int = r_arr.size()
			max_cols = maxi(max_cols, k)
			var mean_p := 0.0
			var p_cnt := 0
			for t_s in r_arr:
				era_row_of[t_s] = r_idx
				for rqs in (sim.tech_prereqs(t_s) if sim.has_method("tech_prereqs") else []):
					if slot_of.has(str(rqs)):
						mean_p += float(slot_of[str(rqs)])
						p_cnt += 1
			var center_slot: float = (mean_p / float(p_cnt)) if p_cnt > 0 else (float(max_per_row - 1) * 0.5)
			var start_slot: float = clampf(center_slot - float(k - 1) * 0.5, 0.0, maxf(0.0, float(max_per_row - k)))
			for j in range(k):
				slot_of[str(r_arr[j])] = start_slot + float(j)
		era_rows_count[e_i] = maxi(1, rows_in_era.size())

	var card_w := 204.0
	var card_h := 68.0
	var gap_x := 20.0
	var gap_y := 34.0
	var era_hdr_h := 28.0
	var band_pad := 16.0
	var era_top_y: Dictionary = {}
	var cur_y := 12.0
	for e_i in range(1, 6):
		era_top_y[e_i] = cur_y
		cur_y += era_hdr_h + float(int(era_rows_count[e_i])) * (card_h + gap_y) + band_pad

	for e_i in range(1, 6):
		var eb := Button.new()
		eb.text = "纪元 " + roman_eras[e_i]
		eb.custom_minimum_size = Vector2(56.0, 28.0)
		eb.add_theme_font_size_override("font_size", 11)
		var target_y: int = maxi(0, int(era_top_y[e_i]) - 6)
		eb.pressed.connect(func(): sc.scroll_vertical = target_y)
		era_hb.add_child(eb)

	var canvas_w: float = maxf(1340.0, float(max_per_row) * (card_w + gap_x) + 120.0)
	var canvas_h: float = maxf(480.0, cur_y + 20.0)

	var canvas := Control.new()
	canvas.custom_minimum_size = Vector2(canvas_w, canvas_h)
	sc.add_child(canvas)

	var wire_layer := TechTreeCanvas.new()
	wire_layer.custom_minimum_size = Vector2(canvas_w, canvas_h)
	wire_layer.size = Vector2(canvas_w, canvas_h)
	canvas.add_child(wire_layer)

	var pos_by_tid: Dictionary = {}
	for er in range(1, 6):
		var etop: float = float(era_top_y[er])
		var era_tag := Label.new()
		era_tag.text = "第 %s 纪元 (%d项)" % [roman_eras[er], (era_buckets[er] as Array).size()]
		era_tag.position = Vector2(10.0, etop + 4.0)
		era_tag.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
		era_tag.add_theme_font_override("font", vtheme.font("display"))
		era_tag.add_theme_font_size_override("font_size", 12)
		canvas.add_child(era_tag)

	for tid_s in b_tids:
		var er_v: int = int(era_of[tid_s])
		var r_idx: int = int(era_row_of.get(tid_s, 0))
		var sl: float = float(slot_of.get(tid_s, 0.0))
		var cx: float = 96.0 + sl * (card_w + gap_x)
		var cy: float = float(era_top_y[er_v]) + era_hdr_h + float(r_idx) * (card_h + gap_y)
		var rect := Rect2(cx, cy, card_w, card_h)
		pos_by_tid[tid_s] = rect
		_spawn_tech_card(canvas, sim, tid_s, rect, roman_eras[er_v])

	# Build Cubic Bezier Prerequisite Wires
	for tid_v2 in pos_by_tid.keys():
		var tid2: String = str(tid_v2)
		var dst_r: Rect2 = pos_by_tid[tid2]
		var reqs: Array = sim.tech_prereqs(tid2) if sim.has_method("tech_prereqs") else []
		for rq_v in reqs:
			var rq: String = str(rq_v)
			if not pos_by_tid.has(rq):
				continue
			var src_r: Rect2 = pos_by_tid[rq]
			var is_act: bool = (str(sim.research) == tid2)
			var both_done: bool = (tid2 in sim.completed_tech) and (rq in sim.completed_tech)
			var next_up: bool = (rq in sim.completed_tech) and not (tid2 in sim.completed_tech)
			var col: Color = Color("#9ad5f5") if is_act else (Vic3Theme.GREEN if both_done else (Vic3Theme.BRASS_FRAME if next_up else Color(0.35, 0.44, 0.46, 0.50)))
			wire_layer.edges.append({
				"from": Vector2(src_r.get_center().x, src_r.end.y),
				"to": Vector2(dst_r.get_center().x, dst_r.position.y),
				"color": col,
				"width": 2.6 if is_act else (2.1 if (both_done or next_up) else 1.4),
			})
	wire_layer.queue_redraw()
	return root


func _spawn_tech_card(parent: Control, sim, tid: String, rect: Rect2, era_roman: String) -> void:
	var ts: Dictionary = Data.TECHS[tid]
	var is_done: bool = tid in sim.completed_tech
	var is_act: bool = (str(sim.research) == tid)
	var is_queued: bool = (sim.research_queue is Array) and (tid in sim.research_queue)
	var reqs_ok: bool = sim.tech_prereqs_met(tid) if sim.has_method("tech_prereqs_met") else true
	var eff_c: float = float(sim.tech_effective_cost(tid)) if sim.has_method("tech_effective_cost") else 1800.0
	var spr_p: float = float(sim.tech_spread_progress.get(tid, 0.0)) if sim.tech_spread_progress is Dictionary else 0.0

	var btn := Button.new()
	btn.position = rect.position
	btn.size = rect.size
	if is_act:
		btn.add_theme_stylebox_override("normal", vtheme.tex_box("entry_bg", 8.0, 8.0, 8.0, 8.0, 7.0, 5.0, Color(0.84, 1.06, 1.18, 0.98)))
	elif is_done:
		btn.add_theme_stylebox_override("normal", vtheme.tex_box("entry_bg", 8.0, 8.0, 8.0, 8.0, 7.0, 5.0, Color(0.76, 1.04, 0.80, 0.96)))
	elif reqs_ok or is_queued:
		btn.add_theme_stylebox_override("normal", vtheme.card_style(is_queued, is_queued))
	else:
		btn.add_theme_stylebox_override("normal", vtheme.tex_box("entry_bg_dark", 8.0, 8.0, 8.0, 8.0, 7.0, 5.0, Color(0.58, 0.66, 0.68, 0.88)))
	btn.add_theme_stylebox_override("hover", vtheme.card_style(true, true))
	var cap_t: String = tid
	btn.pressed.connect(func():
		if Input.is_key_pressed(KEY_SHIFT):
			main_ref.queue_research_tech(cap_t)
		else:
			main_ref.click_research_tech(cap_t)
		open_tech_tree(false)
	)
	TooltipBinder.bind(btn, ui_root.tooltip_overlay, "tip:tech:" + tid)
	parent.add_child(btn)

	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7.0
	hb.offset_right = -7.0
	hb.offset_top = 4.0
	hb.offset_bottom = -6.0
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	if vtheme.legacy_theme.tech_atlas_tex != null and vtheme.legacy_theme.tech_atlas_index.has(tid):
		var atex := AtlasTexture.new()
		atex.atlas = vtheme.legacy_theme.tech_atlas_tex
		atex.region = vtheme.legacy_theme.tech_atlas_rect(tid)
		var art_wrap := Control.new()
		art_wrap.custom_minimum_size = Vector2(54.0, 44.0)
		art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tr := TextureRect.new()
		tr.texture = atex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.modulate = Color.WHITE if (is_done or is_act or reqs_ok or is_queued) else Color(0.55, 0.58, 0.60, 0.90)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_wrap.add_child(tr)
		var cf_tex: Texture2D = vtheme.ui_texture("card_frame")
		if cf_tex != null:
			var np := NinePatchRect.new()
			np.texture = cf_tex
			np.patch_margin_left = 8
			np.patch_margin_top = 8
			np.patch_margin_right = 8
			np.patch_margin_bottom = 8
			np.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			np.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art_wrap.add_child(np)
		hb.add_child(art_wrap)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 1)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tv)

	var nm := Label.new()
	nm.text = str(ts.get("name", tid))
	nm.clip_text = true
	nm.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE if (is_done or is_act or reqs_ok) else Vic3Theme.TEXT_MUTED)
	nm.add_theme_font_size_override("font_size", 11)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(nm)

	var st_lbl := Label.new()
	var st_s := "✓ 已掌握" if is_done else ("研发中" if is_act else ("队列中" if is_queued else ("传播%d%%" % int(round(clampf(spr_p / maxf(eff_c, 1.0), 0.0, 1.0) * 100.0)) if spr_p > 1.0 else ("%s · %.1fk" % [era_roman, eff_c / 1000.0]))))
	st_lbl.text = st_s
	st_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if is_done else (Vic3Theme.ENTITY_CYAN if is_act else (Vic3Theme.BRASS_BRIGHT if (reqs_ok or is_queued or spr_p > 1.0) else Vic3Theme.TEXT_DIM)))
	st_lbl.add_theme_font_size_override("font_size", 10)
	st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(st_lbl)

	var badge_lbl := Label.new()
	badge_lbl.text = _tech_unlock_hint(tid, ts)
	badge_lbl.clip_text = true
	badge_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD if (is_done or is_act or reqs_ok) else Vic3Theme.TEXT_DIM)
	badge_lbl.add_theme_font_size_override("font_size", 9)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(badge_lbl)

	if is_act or (not is_done and spr_p > 1.0):
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = clampf((float(sim.research_progress) if is_act else spr_p) / maxf(eff_c, 1.0) * 100.0, 0.0, 100.0)
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_left = 6.0
		bar.offset_right = -6.0
		bar.offset_top = -5.0
		bar.offset_bottom = -2.0
		btn.add_child(bar)


func _build_companies_body() -> Control:
	var sim = main_ref.sim
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)

	var max_c: int = int(sim.max_companies()) if sim.has_method("max_companies") else 3
	var ex_cnt: int = sim.stock_exchanges.size() if sim.stock_exchanges is Dictionary else 0
	var port_cnt: int = sim.stock_portfolio.size() if sim.stock_portfolio is Dictionary else 0
	var sdiv_wk: float = float(sim.stock_dividend_income) if sim.get("stock_dividend_income") != null else 0.0

	# Top Victoria 3 Sub-Tabs: Chartered Companies | Global Stock Exchanges | Sovereign Portfolio
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	root.add_child(tab_hb)
	for t_pair in [
		["companies", "特许垄断公司 (%d/%d)" % [sim.companies.size(), max_c]],
		["exchanges", "全球证券交易所 (%d)" % ex_cnt],
		["portfolio", "主权持股与分红 (%d支 · %s/周)" % [port_cnt, Vic3Theme.money(sdiv_wk)]],
	]:
		var tk: String = str(t_pair[0])
		var act: bool = (companies_tab == tk)
		var tb := Button.new()
		tb.text = str(t_pair[1])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 32.0)
		tb.theme_type_variation = "CompactPillActive" if act else "CompactPillButton"
		var cap_tk: String = tk
		tb.pressed.connect(func():
			companies_tab = cap_tk
			open_companies(false)
		)
		tab_hb.add_child(tb)

	if companies_tab == "exchanges":
		_build_exchanges_tab(root, sim)
	elif companies_tab == "portfolio":
		_build_portfolio_tab(root, sim)
	else:
		_build_companies_tab(root, sim, max_c)
	return root


func _build_companies_tab(root: VBoxContainer, sim, max_c: int) -> void:
	var total_owned := 0
	var total_net := 0.0
	var total_div := 0.0
	for cid_s in sim.companies:
		var prof_d: Dictionary = sim.player_company_net_profit(str(cid_s)) if sim.has_method("player_company_net_profit") else {}
		total_owned += int(prof_d.get("owned_levels", sim.company_holdings.get(str(cid_s), {}).get("owned_levels", 1)))
		total_net += float(prof_d.get("net_profit_wk", 0.0))
		total_div += float(prof_d.get("dividend_wk", sim.company_holdings.get(str(cid_s), {}).get("weekly_dividend", 0.0)))
	var pg_list: Array = sim.active_prestige_goods() if sim.has_method("active_prestige_goods") else []

	var stat_hb := HBoxContainer.new()
	stat_hb.add_theme_constant_override("separation", 8)
	root.add_child(stat_hb)
	stat_hb.add_child(UIComponents.make_stat_card(vtheme, "特许名额", "%d / %d" % [sim.companies.size(), max_c], "随商业科技解锁扩展", Vic3Theme.BRASS_BRIGHT, "bank"))
	stat_hb.add_child(UIComponents.make_stat_card(vtheme, "控股产线", "%d 级" % total_owned, "享公司吞吐与繁荣加成", Vic3Theme.TEXT_TITLE, "factory"))
	stat_hb.add_child(UIComponents.make_stat_card(vtheme, "周净利润 / 分红池", Vic3Theme.money(total_net, true), "周分红池 %s" % Vic3Theme.money(total_div), Vic3Theme.GREEN if total_net >= 0.0 else Vic3Theme.RED, "coin"))
	stat_hb.add_child(UIComponents.make_stat_card(vtheme, "名牌精品", "%d 项" % pg_list.size(), "高繁荣或专卖宪章解锁", Vic3Theme.CONCEPT_GOLD, "laurel"))

	if not Data.COMPANIES.has(selected_company):
		selected_company = str(Data.COMPANIES.keys()[0])

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	root.add_child(cols)

	# Left Column: Search/Filter + Companies Directory (Founded first)
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	cols.add_child(left_v)

	left_v.add_child(UIComponents.make_search_filter_bar(
		"搜索特许公司或关联行业...",
		comp_search,
		func(nt: String):
			comp_search = nt
			open_companies(false),
		[
			{"id": "all", "label": "全部"},
			{"id": "historical", "label": "本国史实"},
			{"id": "founded", "label": "已特许 (%d)" % sim.companies.size()},
			{"id": "eligible", "label": "可成立"},
		],
		comp_filter,
		func(fid: String):
			comp_filter = fid
			open_companies(false)
	))

	var sc_l := UIComponents.make_smooth_scroll()
	sc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_child(sc_l)
	var vb_l := VBoxContainer.new()
	vb_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb_l.add_theme_constant_override("separation", 6)
	sc_l.add_child(vb_l)

	var ordered_cids: Array[String] = []
	for c_f in sim.companies:
		if Data.COMPANIES.has(str(c_f)):
			ordered_cids.append(str(c_f))
	for c_all in Data.COMPANIES.keys():
		var cs_all: String = str(c_all)
		if not (cs_all in ordered_cids) and sim.is_company_available_for(cs_all) and sim.is_company_historical_for(cs_all):
			ordered_cids.append(cs_all)
	for c_all2 in Data.COMPANIES.keys():
		var cs_all2: String = str(c_all2)
		if not (cs_all2 in ordered_cids) and sim.is_company_available_for(cs_all2):
			ordered_cids.append(cs_all2)
	if not (selected_company in ordered_cids) and not ordered_cids.is_empty():
		selected_company = ordered_cids[0]

	var slots_full: bool = sim.companies.size() >= max_c
	var q_comp: String = comp_search.strip_edges().to_lower()
	var shown_comp := 0
	for cid in ordered_cids:
		var cs: Dictionary = Data.COMPANIES[cid]
		var founded: bool = cid in sim.companies
		var is_hist_local: bool = sim.is_company_historical_for(cid)
		var f_yr: int = int(cs.get("founded_year", 0))
		var bid: String = str(cs.get("building", ""))
		var req_b: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
		var total_lvl: int = 0
		for rid in sim.buildings:
			total_lvl += int(sim.buildings[rid].get(bid, 0))
		var thr: int = int(cs.get("threshold", 3))
		if comp_filter == "founded" and not founded:
			continue
		elif comp_filter == "historical" and not is_hist_local:
			continue
		elif comp_filter == "eligible" and (founded or total_lvl < thr or slots_full):
			continue
		var cname_s: String = str(cs.get("name", cid))
		if q_comp != "" and not cname_s.to_lower().contains(q_comp) and not req_b.to_lower().contains(q_comp) and not cid.to_lower().contains(q_comp):
			continue
		shown_comp += 1
		var is_sel: bool = (cid == selected_company)
		var prosp: float = float(sim.company_prosperity.get(cid, 0.0)) if sim.company_prosperity is Dictionary else 0.0
		var hold: Dictionary = sim.company_holdings.get(cid, {}) if (founded and sim.company_holdings is Dictionary) else {}
		var prof_d: Dictionary = sim.player_company_net_profit(cid) if (founded and sim.has_method("player_company_net_profit")) else {}
		var listed_tid: String = str(prof_d.get("listed_ticker", ""))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(is_sel or founded, is_sel))
		vb_l.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		cv.add_child(hb)

		var logo_frame := PanelContainer.new()
		logo_frame.custom_minimum_size = Vector2(36.0, 36.0)
		logo_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		logo_frame.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.05, 0.08, 0.10, 0.94), Vic3Theme.BRASS_FRAME if founded else Vic3Theme.HAIRLINE, 1, 18, 2, 2))
		var logo_tr := TextureRect.new()
		logo_tr.texture = vtheme.company_texture(cid)
		logo_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_tr.custom_minimum_size = Vector2(30.0, 30.0)
		logo_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_frame.add_child(logo_tr)
		hb.add_child(logo_frame)

		var cap_c: String = cid
		var sel_b := Button.new()
		sel_b.text = str(cs.get("name", cid)) + (" 【已特许 ✓】" if founded else "")
		sel_b.theme_type_variation = "GhostButton"
		sel_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_b.clip_text = true
		sel_b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sel_b.custom_minimum_size = Vector2(120.0, 26.0)
		sel_b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if founded else Vic3Theme.TEXT_TITLE)
		sel_b.pressed.connect(func():
			selected_company = cap_c
			open_companies(false)
		)
		hb.add_child(sel_b)

		if is_hist_local:
			var h_tag: String = "★ 本国史实 · %d" % f_yr if f_yr > 0 else "★ 本国史实"
			hb.add_child(UIComponents.make_badge(h_tag, Vic3Theme.CONCEPT_GOLD, false, 9))
		elif f_yr > 0:
			hb.add_child(UIComponents.make_badge("史实 · %d" % f_yr, Vic3Theme.TEXT_MUTED, false, 9))

		if listed_tid != "" and sim.stock_listings.has(listed_tid):
			var l_d: Dictionary = sim.stock_listings[listed_tid]
			hb.add_child(UIComponents.make_badge("IPO %s £%.1f" % [str(l_d.get("ticker", "")), float(l_d.get("price", 0.0))], Vic3Theme.BLUE, true, 9))

		if founded:
			var acq_b := Button.new()
			acq_b.text = "注资扩股 £12K"
			acq_b.theme_type_variation = "TimberButton"
			acq_b.custom_minimum_size = Vector2(92.0, 24.0)
			acq_b.disabled = float(sim.treasury) < 12000.0
			acq_b.add_theme_font_size_override("font_size", 10)
			if acq_b.disabled:
				TooltipBinder.bind_custom(acq_b, ui_root.tooltip_overlay, "无法注资扩股", "需至少 £12,000 国库现金方可认购该公司新增控股产线。")
			else:
				TooltipBinder.bind_custom(acq_b, ui_root.tooltip_overlay, "注资扩股", "投入 £12,000 扩大公司控股产业规模与分红能力。")
			acq_b.pressed.connect(func():
				selected_company = cap_c
				main_ref._dispatch_action("company_acquire_level", [cap_c])
				open_companies(false)
			)
			hb.add_child(acq_b)

			var dis_b := Button.new()
			dis_b.text = "解散"
			dis_b.theme_type_variation = "CompactPillButton"
			dis_b.custom_minimum_size = Vector2(44.0, 24.0)
			dis_b.add_theme_font_size_override("font_size", 10)
			dis_b.pressed.connect(func():
				main_ref.disband_company(cap_c)
				open_companies(false)
			)
			hb.add_child(dis_b)
		else:
			var f_b := Button.new()
			f_b.text = "名额已满" if slots_full else "成立 £30K"
			f_b.theme_type_variation = "PrimaryButton"
			f_b.custom_minimum_size = Vector2(82.0, 24.0)
			f_b.disabled = slots_full or total_lvl < thr or float(sim.treasury) < 30000.0
			f_b.add_theme_font_size_override("font_size", 10)
			if f_b.disabled:
				var why_f: String = "已达特许公司数量上限（%d/%d），需研发商业科技扩额。" % [sim.companies.size(), max_c] if slots_full else (("本国「%s」仅 %d/%d 级，尚未达到特许门槛。" % [req_b, total_lvl, thr]) if total_lvl < thr else "成立特许公司需准备 £30,000 国库启动资金。")
				TooltipBinder.bind_custom(f_b, ui_root.tooltip_overlay, "暂无法成立公司", why_f)
			f_b.pressed.connect(func():
				selected_company = cap_c
				main_ref.found_company(cap_c)
				open_companies(false)
			)
			hb.add_child(f_b)

		if founded:
			var hq_nm: String = str(sim.regions_meta.get(str(hold.get("hq", sim.capital_region())), {}).get("name", "-"))
			var nw_v: float = float(prof_d.get("net_profit_wk", 0.0))
			var dv_v: float = float(prof_d.get("dividend_wk", float(hold.get("weekly_dividend", 0.0))))
			var ds := Label.new()
			ds.text = "总部:%s · 控股 %d/%d 级 %s · 周净利 %s · 周分红 %s" % [hq_nm, int(hold.get("owned_levels", 1)), total_lvl, req_b, Vic3Theme.money(nw_v, true), Vic3Theme.money(dv_v)]
			ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			ds.add_theme_font_size_override("font_size", 10)
			cv.add_child(ds)
			cv.add_child(UIComponents.make_progress_row(vtheme, "商业繁荣度", prosp / 100.0, Vic3Theme.GREEN if prosp >= 65.0 else Vic3Theme.BRASS_BRIGHT, "%.0f%%" % prosp, 18.0))
		else:
			var ds2 := Label.new()
			ds2.text = "门槛：%s 达 %d / %d 级 · %s" % [req_b, total_lvl, thr, str(cs.get("desc", ""))]
			ds2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds2.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			ds2.add_theme_font_size_override("font_size", 10)
			cv.add_child(ds2)

	if shown_comp == 0:
		vb_l.add_child(UIComponents.make_empty_state(
			vtheme, "bank", "当前筛选条件下无匹配公司",
			"请调整筛选页签或清空搜索关键词。",
			"查看全部公司", func():
				comp_filter = "all"
				comp_search = ""
				open_companies(false)
		))

	# Right Column: Inspector (Profit/Loss, Prosperity Chart, Prestige Good, IPO Flow, 4 Royal Charters)
	var right_p := PanelContainer.new()
	right_p.custom_minimum_size = Vector2(420.0, 0.0)
	right_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_p.add_theme_stylebox_override("panel", vtheme.drawer_shell_style())
	cols.add_child(right_p)

	var rp_pad := MarginContainer.new()
	rp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp_pad.add_theme_constant_override("margin_left", 10)
	rp_pad.add_theme_constant_override("margin_right", 10)
	rp_pad.add_theme_constant_override("margin_top", 10)
	rp_pad.add_theme_constant_override("margin_bottom", 10)
	right_p.add_child(rp_pad)

	var sc_r := UIComponents.make_smooth_scroll()
	rp_pad.add_child(sc_r)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 6)
	sc_r.add_child(rv)

	var cspec: Dictionary = Data.COMPANIES.get(selected_company, {})
	var is_founded_sel: bool = selected_company in sim.companies
	var cur_ch: String = str(sim.company_charters.get(selected_company, "")) if sim.company_charters is Dictionary else ""
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 10)
	rv.add_child(hdr_hb)
	var big_logo_frame := PanelContainer.new()
	big_logo_frame.custom_minimum_size = Vector2(48.0, 48.0)
	big_logo_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	big_logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	big_logo_frame.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.05, 0.08, 0.10, 0.96), Vic3Theme.BRASS_FRAME, 1, 24, 2, 2))
	var big_logo := TextureRect.new()
	big_logo.texture = vtheme.company_texture(selected_company)
	big_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big_logo.custom_minimum_size = Vector2(42.0, 42.0)
	big_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big_logo_frame.add_child(big_logo)
	hdr_hb.add_child(big_logo_frame)
	var hdr_vb := VBoxContainer.new()
	hdr_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_vb.add_theme_constant_override("separation", 3)
	hdr_hb.add_child(hdr_vb)
	var hdr_title := Label.new()
	hdr_title.text = str(cspec.get("name", selected_company))
	hdr_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_title.add_theme_font_override("font", vtheme.font("display"))
	hdr_title.add_theme_font_size_override("font_size", 15)
	hdr_title.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	hdr_vb.add_child(hdr_title)
	var hdr_status_row := HBoxContainer.new()
	hdr_status_row.add_theme_constant_override("separation", 6)
	hdr_status_row.add_child(UIComponents.make_badge(
		"已特许经营" if is_founded_sel else "未特许设立",
		Vic3Theme.GREEN if is_founded_sel else Vic3Theme.TEXT_MUTED,
		true,
		10
	))
	hdr_vb.add_child(hdr_status_row)
	rv.add_child(UIComponents.make_ornamental_divider(vtheme))

	var cd_l := Label.new()
	cd_l.text = str(cspec.get("desc", ""))
	cd_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cd_l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	cd_l.add_theme_font_size_override("font_size", 11)
	rv.add_child(cd_l)

	var sel_yr: int = int(cspec.get("founded_year", 0))
	var origins_arr: Array = Array(cspec.get("origin_countries", []))
	if sel_yr > 0 or not origins_arr.is_empty():
		var o_names: Array[String] = []
		for oc_v in origins_arr:
			o_names.append(sim.country_name(str(oc_v)))
		var yr_s: String = ("%d 年" % sel_yr) if sel_yr > 0 else "工业时代"
		var orig_s: String = "、".join(o_names) if not o_names.is_empty() else "各国通用"
		var excl_on: bool = not Array(cspec.get("exclusive_countries", [])).is_empty()
		rv.add_child(UIComponents.make_flat_row(vtheme, "史实沿革（%s）" % yr_s, orig_s + ("（专属）" if excl_on else ""), Vic3Theme.CONCEPT_GOLD if sim.is_company_historical_for(selected_company) else Vic3Theme.TEXT_MUTED, false))

	# Prestige good badge
	var pg_gid: String = str(cspec.get("prestige_good", ""))
	if pg_gid != "":
		var pg_name: String = str(cspec.get("bonus_name", Data.GOODS.get(pg_gid, {}).get("name", pg_gid)))
		var sel_p: float = float(sim.company_prosperity.get(selected_company, 0.0)) if is_founded_sel else 0.0
		var pg_unlocked: bool = is_founded_sel and (sel_p >= 65.0 or cur_ch == "monopoly")
		rv.add_child(UIComponents.make_flat_row(
			vtheme,
			"名牌精品产出（繁荣≥65%%或专卖）" if not pg_unlocked else "名牌精品已激活 ✓",
			"%s (%s)" % [pg_name, str(Data.GOODS.get(pg_gid, {}).get("name", pg_gid))],
			Vic3Theme.CONCEPT_GOLD if pg_unlocked else Vic3Theme.TEXT_MUTED,
			true
		))

	if is_founded_sel:
		var prof_s: Dictionary = sim.player_company_net_profit(selected_company) if sim.has_method("player_company_net_profit") else {}
		var hold_s: Dictionary = sim.company_holdings.get(selected_company, {}) if sim.company_holdings is Dictionary else {}
		rv.add_child(UIComponents.make_flat_row(vtheme, "周营业毛收 / 经营支出", "%s / -%s" % [Vic3Theme.money(float(prof_s.get("gross_rev_wk", 0.0))), Vic3Theme.money(float(prof_s.get("op_cost_wk", 0.0)))], Vic3Theme.TEXT_BODY, false))
		var nw_s: float = float(prof_s.get("net_profit_wk", 0.0))
		rv.add_child(UIComponents.make_flat_row(vtheme, "周实体净利润 / 分红拨备", "%s / %s" % [Vic3Theme.money(nw_s, true), Vic3Theme.money(float(prof_s.get("dividend_wk", 0.0)))], Vic3Theme.GREEN if nw_s >= 0.0 else Vic3Theme.RED, true))
		var phist_map = sim.get("company_prosperity_history")
		var phist: Array = phist_map.get(selected_company, []) if phist_map is Dictionary else []
		if phist.size() >= 2:
			rv.add_child(UIComponents.make_sparkline(phist, Vic3Theme.BRASS_BRIGHT, 52.0, "繁荣度走势", vtheme))
		rv.add_child(UIComponents.make_progress_row(vtheme, "总部自主扩建积蓄", float(hold_s.get("expand_progress", 0.0)) / 100.0, Vic3Theme.BLUE, "%.0f%%" % float(hold_s.get("expand_progress", 0.0)), 18.0))

		# IPO Card
		rv.add_child(UIComponents.make_section_header(vtheme, "公开发行上市 (IPO)"))
		var ipo_card := PanelContainer.new()
		ipo_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		rv.add_child(ipo_card)
		var iv := VBoxContainer.new()
		iv.add_theme_constant_override("separation", 4)
		ipo_card.add_child(iv)
		var l_tid: String = str(prof_s.get("listed_ticker", ""))
		if l_tid != "" and sim.stock_listings.has(l_tid):
			var l_info: Dictionary = sim.stock_listings[l_tid]
			var px: float = float(l_info.get("price", 0.0))
			var pv: float = maxf(1.0, float(l_info.get("prev_price", px)))
			var chg: float = ((px - pv) / pv) * 100.0
			var mcap: float = px * float(int(l_info.get("total_shares", 10000)))
			var ex_n: String = str(sim.stock_exchanges.get(str(l_info.get("exchange_id", "")), {}).get("name", ""))
			iv.add_child(UIComponents.make_flat_row(vtheme, "代码 %s · %s" % [str(l_info.get("ticker", l_tid)), ex_n], "£%.2f (%+.1f%%) · 市值 %s" % [px, chg, Vic3Theme.money(mcap)], Vic3Theme.GREEN if chg >= 0.0 else Vic3Theme.RED, false))
			var lhist: Array = l_info.get("history", [])
			if lhist.size() >= 2:
				iv.add_child(UIComponents.make_sparkline(lhist, Vic3Theme.GREEN if chg >= 0.0 else Vic3Theme.RED, 44.0, "股价走势", vtheme))
			var go_ex := Button.new()
			go_ex.text = "前往交易所交易该股  ▸"
			go_ex.theme_type_variation = "CompactPillActive"
			go_ex.custom_minimum_size = Vector2(0.0, 26.0)
			var cap_ex_id: String = str(l_info.get("exchange_id", "nyse"))
			go_ex.pressed.connect(func():
				selected_exchange = cap_ex_id
				companies_tab = "exchanges"
				open_companies(false)
			)
			iv.add_child(go_ex)
		else:
			var elig_exs: Array = sim.eligible_ipo_exchanges() if sim.has_method("eligible_ipo_exchanges") else []
			if not elig_exs.is_empty():
				var found_sel := false
				for ed in elig_exs:
					if str(ed.get("id", "")) == selected_ipo_exchange:
						found_sel = true
						break
				if not found_sel:
					selected_ipo_exchange = str(elig_exs[0].get("id", ""))
				var ex_pick_hb := HBoxContainer.new()
				ex_pick_hb.add_theme_constant_override("separation", 4)
				iv.add_child(ex_pick_hb)
				for idx_e in range(mini(3, elig_exs.size())):
					var ed2: Dictionary = elig_exs[idx_e]
					var eid2: String = str(ed2.get("id", ""))
					var pb := Button.new()
					pb.text = str(ed2.get("short_name", eid2)) + ("(本)" if bool(ed2.get("domestic", false)) else "(外)")
					pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					pb.theme_type_variation = "CompactPillActive" if selected_ipo_exchange == eid2 else "CompactPillButton"
					pb.custom_minimum_size = Vector2(0.0, 24.0)
					pb.add_theme_font_size_override("font_size", 10)
					var cap_eid2: String = eid2
					pb.pressed.connect(func():
						selected_ipo_exchange = cap_eid2
						open_companies(false)
					)
					ex_pick_hb.add_child(pb)

			var ipo_chk: Dictionary = sim.can_ipo_company(selected_company, selected_ipo_exchange) if sim.has_method("can_ipo_company") else {"ok": false, "reason": "未开放"}
			var ipo_ok: bool = bool(ipo_chk.get("ok", false))
			var ipo_btn := Button.new()
			ipo_btn.text = "申请 IPO 公开上市（80%注入私人投资池）"
			ipo_btn.theme_type_variation = "PrimaryButton"
			ipo_btn.custom_minimum_size = Vector2(0.0, 28.0)
			ipo_btn.disabled = not ipo_ok
			var cap_sc: String = selected_company
			var cap_se: String = selected_ipo_exchange
			ipo_btn.pressed.connect(func():
				main_ref.ipo_company(cap_sc, cap_se)
				open_companies(false)
			)
			iv.add_child(ipo_btn)
			if not ipo_ok:
				var r_l := Label.new()
				r_l.text = "上市条件：" + str(ipo_chk.get("reason", ""))
				r_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				r_l.add_theme_color_override("font_color", Vic3Theme.AMBER)
				r_l.add_theme_font_size_override("font_size", 10)
				iv.add_child(r_l)

	rv.add_child(UIComponents.make_section_header(vtheme, "四大特许宪章 (耗 10 权威)"))
	for ch_id in ["trade", "industrial", "colonial", "monopoly"]:
		var ch_spec: Dictionary = Data.COMPANY_CHARTERS.get(ch_id, {})
		var active_ch: bool = (cur_ch == ch_id)
		var ch_card := PanelContainer.new()
		ch_card.add_theme_stylebox_override("panel", vtheme.card_style(active_ch, active_ch))
		rv.add_child(ch_card)
		var chv := VBoxContainer.new()
		chv.add_theme_constant_override("separation", 3)
		ch_card.add_child(chv)
		var chb := HBoxContainer.new()
		chv.add_child(chb)
		var ch_nm := Label.new()
		ch_nm.text = str(ch_spec.get("name", ch_id))
		ch_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch_nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if active_ch else Vic3Theme.TEXT_TITLE)
		ch_nm.add_theme_font_size_override("font_size", 12)
		chb.add_child(ch_nm)
		var cap_cid: String = selected_company
		var cap_chid: String = ch_id
		var gbtn := Button.new()
		gbtn.text = "已颁授 ✓" if active_ch else "颁授宪章"
		gbtn.theme_type_variation = "ActiveButton" if active_ch else "TimberButton"
		gbtn.disabled = not is_founded_sel or active_ch or float(sim.authority) < 10.0
		gbtn.custom_minimum_size = Vector2(76.0, 24.0)
		gbtn.add_theme_font_size_override("font_size", 10)
		if gbtn.disabled and not active_ch:
			var ch_why: String = "需先特许成立该公司，方可为其颁授皇家宪章。" if not is_founded_sel else "颁授特许宪章需消耗 10 点国家权威。"
			TooltipBinder.bind_custom(gbtn, ui_root.tooltip_overlay, "暂无法颁授", ch_why)
		gbtn.pressed.connect(func():
			main_ref.grant_charter(cap_cid, cap_chid)
			open_companies(false)
		)
		chb.add_child(gbtn)
		var ch_ds := Label.new()
		ch_ds.text = str(ch_spec.get("desc", ""))
		ch_ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ch_ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		ch_ds.add_theme_font_size_override("font_size", 10)
		chv.add_child(ch_ds)


func _build_exchanges_tab(root: VBoxContainer, sim) -> void:
	var shocks: Dictionary = sim.market_shocks if sim.market_shocks is Dictionary else {}
	var shock_card := PanelContainer.new()
	shock_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	root.add_child(shock_card)
	var sh_hb := HBoxContainer.new()
	sh_hb.add_theme_constant_override("separation", 6)
	shock_card.add_child(sh_hb)
	var sent_v: float = float(shocks.get("global_sentiment", 1.0)) * 100.0
	sh_hb.add_child(UIComponents.make_badge("市场景气 %.0f%%" % sent_v, Vic3Theme.GREEN if sent_v >= 95.0 else (Vic3Theme.AMBER if sent_v >= 80.0 else Vic3Theme.RED), true, 10))
	sh_hb.add_child(UIComponents.make_badge("战时冲击 %+.0f%%" % (float(shocks.get("war_shock", 0.0)) * 100.0), Vic3Theme.RED if float(shocks.get("war_shock", 0.0)) < -0.01 else Vic3Theme.TEXT_MUTED, false, 10))
	sh_hb.add_child(UIComponents.make_badge("缺货冲击 %+.0f%%" % (float(shocks.get("shortage_shock", 0.0)) * 100.0), Vic3Theme.AMBER if float(shocks.get("shortage_shock", 0.0)) < -0.01 else Vic3Theme.TEXT_MUTED, false, 10))
	var sum_l := Label.new()
	sum_l.text = str(shocks.get("summary", "全球证券市场平稳"))
	sum_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_l.clip_text = true
	sum_l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	sum_l.add_theme_font_size_override("font_size", 11)
	sh_hb.add_child(sum_l)

	var ex_map: Dictionary = sim.stock_exchanges if sim.stock_exchanges is Dictionary else {}
	if not ex_map.has(selected_exchange) and not ex_map.is_empty():
		selected_exchange = str(ex_map.keys()[0])

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	root.add_child(cols)

	# Left Column: World Exchanges + Found New Exchange Panel
	var sc_l := UIComponents.make_smooth_scroll()
	sc_l.custom_minimum_size = Vector2(360.0, 0.0)
	cols.add_child(sc_l)
	var vb_l := VBoxContainer.new()
	vb_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb_l.add_theme_constant_override("separation", 6)
	sc_l.add_child(vb_l)

	vb_l.add_child(UIComponents.make_section_header(vtheme, "世界证券交易所名录 (%d)" % ex_map.size(), "含1836既有中心"))
	var ex_ids: Array[String] = []
	for k_e in ex_map.keys():
		ex_ids.append(str(k_e))
	ex_ids.sort_custom(func(a: String, b: String) -> bool:
		var oa: bool = str(ex_map[a].get("owner", "")) == sim.player
		var ob: bool = str(ex_map[b].get("owner", "")) == sim.player
		if oa != ob:
			return oa
		return float(ex_map[a].get("liquidity", 1.0)) > float(ex_map[b].get("liquidity", 1.0))
	)
	for eid in ex_ids:
		var ex: Dictionary = ex_map[eid]
		var is_sel_e: bool = (eid == selected_exchange)
		var owner_e: String = str(ex.get("owner", ""))
		var idx_v: float = float(ex.get("index", 1000.0))
		var pidx_v: float = maxf(1.0, float(ex.get("prev_index", idx_v)))
		var chg_e: float = ((idx_v - pidx_v) / pidx_v) * 100.0
		var open_f: bool = bool(ex.get("open_foreign", false))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(is_sel_e or owner_e == sim.player, is_sel_e))
		vb_l.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		cv.add_child(hb)

		var cap_e: String = eid
		var eb := Button.new()
		eb.text = str(ex.get("name", eid))
		eb.theme_type_variation = "GhostButton"
		eb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_sel_e else Vic3Theme.TEXT_TITLE)
		eb.pressed.connect(func():
			selected_exchange = cap_e
			open_companies(false)
		)
		hb.add_child(eb)
		hb.add_child(UIComponents.make_badge("%.0f (%+.1f%%)" % [idx_v, chg_e], Vic3Theme.GREEN if chg_e >= 0.0 else Vic3Theme.RED, false, 9))

		var info_hb := HBoxContainer.new()
		info_hb.add_theme_constant_override("separation", 4)
		cv.add_child(info_hb)
		info_hb.add_child(UIComponents.make_badge("%s · %d年" % [sim.country_name(owner_e), int(ex.get("founded_year", 1836))], Vic3Theme.BRASS_BRIGHT if owner_e == sim.player else Vic3Theme.TEXT_MUTED, owner_e == sim.player, 9))
		info_hb.add_child(UIComponents.make_badge("对国际开放" if open_f else "仅限本国", Vic3Theme.BLUE if open_f else Vic3Theme.RED, false, 9))

	# Strict New Exchange Founding Card
	vb_l.add_child(UIComponents.make_section_header(vtheme, "新设全国性证券交易所", "严苛 1836+ 准入"))
	var cand_rids: Array[String] = []
	for rid_o in sim.owners:
		if str(sim.owners[rid_o]) != sim.player:
			continue
		var busy := false
		for eid_c in ex_map:
			if str(ex_map[eid_c].get("region", "")) == str(rid_o):
				busy = true
				break
		if not busy:
			cand_rids.append(str(rid_o))
	cand_rids.sort_custom(func(a: String, b: String) -> bool:
		var fa: int = int(sim.buildings.get(a, {}).get("financial_district", 0))
		var fb: int = int(sim.buildings.get(b, {}).get("financial_district", 0))
		if fa != fb:
			return fa > fb
		return float(sim.regions_meta.get(a, {}).get("population", 0.0)) > float(sim.regions_meta.get(b, {}).get("population", 0.0))
	)
	if not cand_rids.is_empty():
		if not (selected_found_rid in cand_rids):
			selected_found_rid = cand_rids[0]
		var f_card := PanelContainer.new()
		f_card.add_theme_stylebox_override("panel", vtheme.card_style(false, false))
		vb_l.add_child(f_card)
		var fv := VBoxContainer.new()
		fv.add_theme_constant_override("separation", 4)
		f_card.add_child(fv)

		var pick_hb := HBoxContainer.new()
		pick_hb.add_theme_constant_override("separation", 4)
		fv.add_child(pick_hb)
		var cur_i: int = cand_rids.find(selected_found_rid)
		var prev_b := Button.new()
		prev_b.text = "◁"
		prev_b.theme_type_variation = "CompactPillButton"
		prev_b.custom_minimum_size = Vector2(28.0, 24.0)
		prev_b.pressed.connect(func():
			selected_found_rid = cand_rids[(cur_i - 1 + cand_rids.size()) % cand_rids.size()]
			open_companies(false)
		)
		pick_hb.add_child(prev_b)
		var city_l := Label.new()
		city_l.text = "选址：%s" % str(sim.regions_meta.get(selected_found_rid, {}).get("name", selected_found_rid))
		city_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		city_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		city_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		city_l.add_theme_font_size_override("font_size", 11)
		pick_hb.add_child(city_l)
		var next_b := Button.new()
		next_b.text = "▷"
		next_b.theme_type_variation = "CompactPillButton"
		next_b.custom_minimum_size = Vector2(28.0, 24.0)
		next_b.pressed.connect(func():
			selected_found_rid = cand_rids[(cur_i + 1) % cand_rids.size()]
			open_companies(false)
		)
		pick_hb.add_child(next_b)

		var chk_ex: Dictionary = sim.can_found_exchange(selected_found_rid) if sim.has_method("can_found_exchange") else {"ok": false, "checks": []}
		for citem in chk_ex.get("checks", []):
			var ok_c: bool = bool(citem.get("ok", false))
			var cl := Label.new()
			cl.text = "%s %s (%s)" % ["✓" if ok_c else "✗", str(citem.get("label", "")), str(citem.get("detail", ""))]
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cl.add_theme_color_override("font_color", Vic3Theme.GREEN if ok_c else Vic3Theme.TEXT_MUTED)
			cl.add_theme_font_size_override("font_size", 10)
			fv.add_child(cl)

		var fex_b := Button.new()
		fex_b.text = "批准设立证券交易所 (£180K · 25权威)"
		fex_b.theme_type_variation = "PrimaryButton"
		fex_b.custom_minimum_size = Vector2(0.0, 28.0)
		fex_b.disabled = not bool(chk_ex.get("ok", false))
		var cap_frid: String = selected_found_rid
		fex_b.pressed.connect(func():
			main_ref.found_exchange(cap_frid)
			open_companies(false)
		)
		fv.add_child(fex_b)

	# Right Column: Selected Exchange Trading Floor
	var right_p := PanelContainer.new()
	right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_p.add_theme_stylebox_override("panel", vtheme.drawer_shell_style())
	cols.add_child(right_p)

	var rp_pad := MarginContainer.new()
	rp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp_pad.add_theme_constant_override("margin_left", 10)
	rp_pad.add_theme_constant_override("margin_right", 10)
	rp_pad.add_theme_constant_override("margin_top", 10)
	rp_pad.add_theme_constant_override("margin_bottom", 10)
	right_p.add_child(rp_pad)

	var sc_r := UIComponents.make_smooth_scroll()
	rp_pad.add_child(sc_r)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 6)
	sc_r.add_child(rv)

	if ex_map.has(selected_exchange):
		var ex_d: Dictionary = ex_map[selected_exchange]
		var ex_own: String = str(ex_d.get("owner", ""))
		var ex_open: bool = bool(ex_d.get("open_foreign", false))
		var idx_d: float = float(ex_d.get("index", 1000.0))
		rv.add_child(UIComponents.make_section_header(vtheme, str(ex_d.get("name", selected_exchange)), "指数 %.1f · %s" % [idx_d, sim.country_name(ex_own)]))
		var edesc := Label.new()
		edesc.text = "%s（始创 %d 年 · 流动性 %.2fx · 周成交 %d 股）" % [str(ex_d.get("desc", "")), int(ex_d.get("founded_year", 1836)), float(ex_d.get("liquidity", 1.0)), int(ex_d.get("volume_wk", 0))]
		edesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		edesc.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
		edesc.add_theme_font_size_override("font_size", 11)
		rv.add_child(edesc)

		var ihist: Array = ex_d.get("index_history", [])
		if ihist.size() >= 2:
			rv.add_child(UIComponents.make_sparkline(ihist, Vic3Theme.BRASS_BRIGHT, 66.0, "综合指数曲线", vtheme))

		if ex_own == sim.player:
			var tog_b := Button.new()
			tog_b.text = ("外资准入：已对国际开放（点击关闭 · 5权威）" if ex_open else "外资准入：仅限本国投资者（点击开放 · 5权威）")
			tog_b.theme_type_variation = "CompactPillActive" if ex_open else "TimberButton"
			tog_b.custom_minimum_size = Vector2(0.0, 28.0)
			tog_b.disabled = float(sim.authority) < 5.0
			var cap_te: String = selected_exchange
			tog_b.pressed.connect(func():
				main_ref.toggle_exchange_foreign_open(cap_te)
				open_companies(false)
			)
			rv.add_child(tog_b)
		else:
			rv.add_child(UIComponents.make_flat_row(
				vtheme,
				"主权投资者准入政策（由东道国%s调控）" % sim.country_name(ex_own),
				"外资自由买卖 ✓" if ex_open else "封闭本国（禁止外国购股 ✗）",
				Vic3Theme.GREEN if ex_open else Vic3Theme.RED,
				true
			))

		rv.add_child(UIComponents.make_section_header(vtheme, "挂牌企业交易看板"))
		var listings: Dictionary = sim.stock_listings if sim.stock_listings is Dictionary else {}
		var row_cnt: int = 0
		for tid_v in listings:
			var tid: String = str(tid_v)
			var l: Dictionary = listings[tid]
			if str(l.get("exchange_id", "")) != selected_exchange:
				continue
			row_cnt += 1
			var px: float = float(l.get("price", 0.0))
			var pvx: float = maxf(1.0, float(l.get("prev_price", px)))
			var chg_p: float = ((px - pvx) / pvx) * 100.0
			var held_n: int = int(sim.stock_portfolio.get(tid, {}).get("shares", 0))
			var net_w: float = float(l.get("net_profit_wk", 0.0))
			var yld_pct: float = float(l.get("dividend_yield_ann", 0.0)) * 100.0

			var lcard := PanelContainer.new()
			lcard.add_theme_stylebox_override("panel", vtheme.card_style(held_n > 0 or bool(l.get("is_player_company", false)), false))
			rv.add_child(lcard)
			var lv := VBoxContainer.new()
			lv.add_theme_constant_override("separation", 4)
			lcard.add_child(lv)

			var top_hb := HBoxContainer.new()
			top_hb.add_theme_constant_override("separation", 6)
			lv.add_child(top_hb)
			var st_cid: String = str(l.get("company_id", ""))
			if st_cid != "":
				var st_logo := TextureRect.new()
				st_logo.texture = vtheme.company_texture(st_cid)
				st_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				st_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				st_logo.custom_minimum_size = Vector2(22.0, 22.0)
				st_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				st_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
				top_hb.add_child(st_logo)
			top_hb.add_child(UIComponents.make_badge(str(l.get("ticker", tid)), Vic3Theme.BRASS_BRIGHT, true, 10))
			var nm_l := Label.new()
			nm_l.text = "%s (%s)" % [str(l.get("name", tid)), sim.country_name(str(l.get("country", "")))]
			nm_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm_l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
			nm_l.add_theme_font_size_override("font_size", 11)
			top_hb.add_child(nm_l)
			var outl_r: String = str(l.get("outlook_rating", "中性观望"))
			var g_ann: float = float(l.get("expected_growth_ann", 0.0)) * 100.0
			var f_pe: float = float(l.get("forward_pe", 11.0))
			var outl_col: Color = Vic3Theme.GREEN if g_ann >= 5.0 else (Vic3Theme.RED if g_ann <= -4.0 else Vic3Theme.AMBER)
			top_hb.add_child(UIComponents.make_badge("%s %+.0f%%" % [outl_r, g_ann], outl_col, g_ann >= 14.0, 9))
			top_hb.add_child(UIComponents.make_badge("£%.2f (%+.1f%%)" % [px, chg_p], Vic3Theme.GREEN if chg_p >= 0.0 else Vic3Theme.RED, false, 10))

			var met_l := Label.new()
			met_l.text = "周净利 %s · 年化股息率 %.1f%% · 远期 P/E %.1fx · 持股 %d / 流通 %d 股" % [Vic3Theme.money(net_w, true), yld_pct, f_pe, held_n, int(l.get("public_float", 4000))]
			met_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			met_l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			met_l.add_theme_font_size_override("font_size", 10)
			lv.add_child(met_l)

			var outl_why: String = str(l.get("outlook_reason", ""))
			if outl_why != "":
				var why_l := Label.new()
				why_l.text = "市场前瞻预期：%s" % outl_why
				why_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				why_l.add_theme_color_override("font_color", outl_col.lerp(Vic3Theme.TEXT_BODY, 0.35))
				why_l.add_theme_font_size_override("font_size", 10)
				lv.add_child(why_l)

			var shist: Array = l.get("history", [])
			if shist.size() >= 2:
				lv.add_child(UIComponents.make_sparkline(shist, Vic3Theme.GREEN if chg_p >= 0.0 else Vic3Theme.RED, 34.0, "", vtheme))

			var act_hb := HBoxContainer.new()
			act_hb.add_theme_constant_override("separation", 4)
			lv.add_child(act_hb)
			var chk100: Dictionary = sim.can_trade_stock(tid, 100) if sim.has_method("can_trade_stock") else {"ok": false}
			var chk500: Dictionary = sim.can_trade_stock(tid, 500) if sim.has_method("can_trade_stock") else {"ok": false}
			var chks100: Dictionary = sim.can_trade_stock(tid, -100) if sim.has_method("can_trade_stock") else {"ok": false}
			var cap_tid: String = tid
			for bpair in [[100, "买 +100", chk100, "TimberButton"], [500, "买 +500", chk500, "PrimaryButton"]]:
				var sh_n: int = int(bpair[0])
				var chk_d: Dictionary = bpair[2]
				var bb := Button.new()
				bb.text = str(bpair[1])
				bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bb.custom_minimum_size = Vector2(0.0, 24.0)
				bb.theme_type_variation = str(bpair[3])
				bb.add_theme_font_size_override("font_size", 10)
				bb.disabled = not bool(chk_d.get("ok", false))
				if not bool(chk_d.get("ok", false)) and str(chk_d.get("reason", "")) != "":
					TooltipBinder.bind_custom(bb, ui_root.tooltip_overlay, "无法委托买入", str(chk_d.get("reason", "")), "证券准入限制")
				bb.pressed.connect(func():
					main_ref.buy_stock(cap_tid, sh_n)
					open_companies(false)
				)
				act_hb.add_child(bb)

			var sb := Button.new()
			sb.text = "卖 -100"
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.custom_minimum_size = Vector2(0.0, 24.0)
			sb.theme_type_variation = "CompactPillButton"
			sb.add_theme_font_size_override("font_size", 10)
			sb.disabled = not bool(chks100.get("ok", false))
			sb.pressed.connect(func():
				main_ref.sell_stock(cap_tid, 100)
				open_companies(false)
			)
			act_hb.add_child(sb)

		if row_cnt == 0:
			rv.add_child(UIComponents.make_empty_state(
				vtheme, "bank", "该交易所尚无企业挂牌",
				"可先于【特许垄断公司】页签培育达标企业并申请 IPO 上市。",
				"前往特许公司", func():
					companies_tab = "companies"
					open_companies(false)
			))


func _build_portfolio_tab(root: VBoxContainer, sim) -> void:
	var port: Dictionary = sim.stock_portfolio if sim.stock_portfolio is Dictionary else {}
	var listings: Dictionary = sim.stock_listings if sim.stock_listings is Dictionary else {}
	var tot_val: float = 0.0
	var tot_cost: float = 0.0
	for tid_k in port:
		var pos: Dictionary = port[tid_k]
		var sh: int = int(pos.get("shares", 0))
		if sh <= 0 or not listings.has(tid_k):
			continue
		tot_val += float(sh) * float(listings[tid_k].get("price", 0.0))
		tot_cost += float(pos.get("invested", 0.0))
	var pnl: float = tot_val - tot_cost
	var div_wk: float = float(sim.stock_dividend_income) if sim.get("stock_dividend_income") != null else 0.0

	var kpi_hb := HBoxContainer.new()
	kpi_hb.add_theme_constant_override("separation", 6)
	root.add_child(kpi_hb)
	kpi_hb.add_child(UIComponents.make_badge("主权持仓总市值 %s" % Vic3Theme.money(tot_val), Vic3Theme.BRASS_BRIGHT, true, 11))
	kpi_hb.add_child(UIComponents.make_badge("累计购股成本 %s" % Vic3Theme.money(tot_cost), Vic3Theme.TEXT_TITLE, false, 11))
	kpi_hb.add_child(UIComponents.make_badge("浮动盈亏 %s" % Vic3Theme.money(pnl, true), Vic3Theme.GREEN if pnl >= 0.0 else Vic3Theme.RED, false, 11))
	kpi_hb.add_child(UIComponents.make_badge("周股息入国库 +%s" % Vic3Theme.money(div_wk), Vic3Theme.GREEN, div_wk > 0.0, 11))

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	if port.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "bank", "主权证券持仓为空",
			"国家财政尚未持有任何国内外上市公司股票。可在【全球证券交易所】认购蓝筹股以获取每周国库股息。",
			"前往全球证券交易所选股  ▸", func():
				companies_tab = "exchanges"
				open_companies(false)
		))
		return

	vb.add_child(UIComponents.make_section_header(vtheme, "主权投资持股明细 (%d 支)" % port.size(), "分红自动计入周财政"))
	for tid_p in port:
		var pos2: Dictionary = port[tid_p]
		var sh2: int = int(pos2.get("shares", 0))
		if sh2 <= 0 or not listings.has(tid_p):
			continue
		var l2: Dictionary = listings[tid_p]
		var cur_px: float = float(l2.get("price", 0.0))
		var avg_c: float = float(pos2.get("avg_cost", cur_px))
		var val_p: float = float(sh2) * cur_px
		var pnl_p: float = val_p - float(pos2.get("invested", 0.0))
		var dv_p: float = float(sh2) * float(l2.get("dividend_per_share_wk", 0.0))
		var ex_n2: String = str(sim.stock_exchanges.get(str(l2.get("exchange_id", "")), {}).get("short_name", ""))

		var hcard := PanelContainer.new()
		hcard.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		vb.add_child(hcard)
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 4)
		hcard.add_child(hv)

		var htop := HBoxContainer.new()
		htop.add_theme_constant_override("separation", 6)
		hv.add_child(htop)
		htop.add_child(UIComponents.make_badge(str(l2.get("ticker", tid_p)), Vic3Theme.BRASS_BRIGHT, true, 10))
		var hl := Label.new()
		hl.text = "%s · %s · %d 股 (成本 £%.2f → 现价 £%.2f)" % [str(l2.get("name", tid_p)), ex_n2, sh2, avg_c, cur_px]
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		hl.add_theme_font_size_override("font_size", 11)
		htop.add_child(hl)
		htop.add_child(UIComponents.make_badge("盈亏 %s" % Vic3Theme.money(pnl_p, true), Vic3Theme.GREEN if pnl_p >= 0.0 else Vic3Theme.RED, false, 10))
		htop.add_child(UIComponents.make_badge("周股息 +%s" % Vic3Theme.money(dv_p), Vic3Theme.BLUE, false, 10))
		var p_outl: String = str(l2.get("outlook_rating", "中性观望"))
		var p_g: float = float(l2.get("expected_growth_ann", 0.0)) * 100.0
		var p_pe: float = float(l2.get("forward_pe", 11.0))
		var p_col: Color = Vic3Theme.GREEN if p_g >= 5.0 else (Vic3Theme.RED if p_g <= -4.0 else Vic3Theme.AMBER)
		htop.add_child(UIComponents.make_badge("%s %+.0f%% · P/E %.0fx" % [p_outl, p_g, p_pe], p_col, false, 9))
		var p_why: String = str(l2.get("outlook_reason", ""))
		if p_why != "":
			var pwl := Label.new()
			pwl.text = "前瞻共识：%s" % p_why
			pwl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			pwl.add_theme_font_size_override("font_size", 10)
			hv.add_child(pwl)

		var act2 := HBoxContainer.new()
		act2.add_theme_constant_override("separation", 6)
		hv.add_child(act2)
		var cap_tp: String = str(tid_p)
		var bp := Button.new()
		bp.text = "加仓 +100"
		bp.theme_type_variation = "TimberButton"
		bp.custom_minimum_size = Vector2(90.0, 24.0)
		bp.disabled = not bool((sim.can_trade_stock(cap_tp, 100) if sim.has_method("can_trade_stock") else {}).get("ok", false))
		bp.pressed.connect(func():
			main_ref.buy_stock(cap_tp, 100)
			open_companies(false)
		)
		act2.add_child(bp)
		var sp := Button.new()
		sp.text = "减仓 -100"
		sp.theme_type_variation = "CompactPillButton"
		sp.custom_minimum_size = Vector2(90.0, 24.0)
		sp.disabled = sh2 < 100
		sp.pressed.connect(func():
			main_ref.sell_stock(cap_tp, 100)
			open_companies(false)
		)
		act2.add_child(sp)
		var cp := Button.new()
		cp.text = "全部清仓"
		cp.theme_type_variation = "CompactPillButton"
		cp.custom_minimum_size = Vector2(88.0, 24.0)
		cp.pressed.connect(func():
			main_ref.sell_stock(cap_tp, sh2)
			open_companies(false)
		)
		act2.add_child(cp)


func _build_journal_body() -> Control:
	var sim = main_ref.sim
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	var tabs := UIComponents.make_tab_strip([
		{"id": "entries", "label": "历史纪略日志"},
		{"id": "decisions", "label": "国家大政决议"},
		{"id": "milestones", "label": "时代里程碑"},
		{"id": "chronicle", "label": "帝国编年史"},
	], journal_tab, func(tid: String):
		journal_tab = tid
		open_journal(false)
	, vtheme)
	root.add_child(tabs)

	var sc := UIComponents.make_smooth_scroll()
	root.add_child(sc)
	var use_grid: bool = journal_tab in ["entries", "decisions", "milestones"]
	var vb: Container = GridContainer.new() if use_grid else VBoxContainer.new()
	if use_grid:
		var gr := vb as GridContainer
		gr.columns = 2
		gr.add_theme_constant_override("h_separation", 10)
		gr.add_theme_constant_override("v_separation", 8)
	else:
		(vb as VBoxContainer).add_theme_constant_override("separation", 6)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)

	match journal_tab:
		"entries":
			for je_v in Data.JOURNAL_ENTRIES:
				var je: Dictionary = je_v
				var jid: String = str(je.get("id", ""))
				var cs_j: Array = Array(je.get("countries", []))
				var elig: bool = ("ALL" in cs_j) or (sim.player in cs_j) or (jid in sim.completed_journals)
				if not elig:
					continue
				var st: Dictionary = sim.journal_entry_status(jid) if sim.has_method("journal_entry_status") else {}
				var done: bool = bool(st.get("done", jid in sim.completed_journals))
				var ratio: float = float(st.get("ratio", 1.0 if done else 0.0))
				var card := PanelContainer.new()
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.add_theme_stylebox_override("panel", vtheme.card_style(true, done))
				vb.add_child(card)
				var cv := VBoxContainer.new()
				cv.add_theme_constant_override("separation", 4)
				card.add_child(cv)
				var hb := HBoxContainer.new()
				cv.add_child(hb)
				var nm := Label.new()
				nm.text = str(je.get("name", jid)) + (" ✓" if done else "")
				nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				nm.add_theme_color_override("font_color", Vic3Theme.GREEN if done else Vic3Theme.BRASS_BRIGHT)
				nm.add_theme_font_override("font", vtheme.font("display"))
				hb.add_child(nm)
				hb.add_child(UIComponents.make_badge(str(je.get("chapter", "")), Vic3Theme.BLUE, false, 10))
				cv.add_child(UIComponents.make_progress_row(vtheme, "目标完成进度", ratio, Vic3Theme.GREEN if done else Vic3Theme.BRASS_BRIGHT, str(st.get("progress_text", "")), 20.0))
				var ds := Label.new()
				ds.text = "%s\n奖励：%s" % [str(je.get("desc", "")), str(je.get("reward", ""))]
				ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
				ds.add_theme_font_size_override("font_size", 10)
				cv.add_child(ds)

		"decisions":
			for dec_v in Data.DECISIONS:
				var dec: Dictionary = dec_v
				var did: String = str(dec.get("id", ""))
				var d_cs: Array = Array(dec.get("countries", []))
				var elig_d: bool = ("ALL" in d_cs) or (sim.player in d_cs) or (("UNRECOGNIZED" in d_cs) and not sim.is_recognized()) or (did in sim.completed_decisions)
				if not elig_d:
					continue
				var done_d: bool = did in sim.completed_decisions
				var req_t: String = str(dec.get("tech", ""))
				var t_ok: bool = (req_t == "" or req_t in sim.completed_tech)
				var c_m: float = float(dec.get("cost_money", 0.0))
				var c_a: float = float(dec.get("cost_auth", 0.0))
				var ready: bool = (not done_d) and t_ok and float(sim.treasury) >= c_m and float(sim.authority) >= c_a

				var card := PanelContainer.new()
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.add_theme_stylebox_override("panel", vtheme.card_style(done_d or ready, done_d))
				vb.add_child(card)
				var hb := HBoxContainer.new()
				hb.add_theme_constant_override("separation", 8)
				card.add_child(hb)
				var tv := VBoxContainer.new()
				tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tv.add_theme_constant_override("separation", 3)
				hb.add_child(tv)
				var nm := Label.new()
				nm.text = str(dec.get("name", did))
				nm.add_theme_color_override("font_color", Vic3Theme.GREEN if done_d else Vic3Theme.BRASS_BRIGHT)
				nm.add_theme_font_override("font", vtheme.font("display"))
				tv.add_child(nm)
				var req_l := Label.new()
				var t_nm: String = str(Data.TECHS.get(req_t, {}).get("name", "无")) if req_t != "" else "无"
				req_l.text = "费用 %s · 权威 %.0f · 科技《%s》%s" % [Vic3Theme.money(c_m), c_a, t_nm, "✓" if t_ok else "✗"]
				req_l.add_theme_color_override("font_color", Vic3Theme.GREEN if t_ok else Vic3Theme.AMBER)
				req_l.add_theme_font_size_override("font_size", 10)
				tv.add_child(req_l)
				var ds := Label.new()
				ds.text = str(dec.get("desc", ""))
				ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
				ds.add_theme_font_size_override("font_size", 10)
				tv.add_child(ds)

				var cap_d: String = did
				var eb := Button.new()
				eb.text = "已颁行 ✓" if done_d else "颁布决议"
				eb.theme_type_variation = "PrimaryButton" if ready else ("ActiveButton" if done_d else "")
				eb.custom_minimum_size = Vector2(86.0, 30.0)
				eb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				eb.disabled = done_d or not ready
				eb.pressed.connect(func():
					main_ref.enact_decision(cap_d)
					open_journal(false)
				)
				hb.add_child(eb)

		"milestones":
			for m_v in Data.ERA_MILESTONES:
				var m: Dictionary = m_v
				var mid: String = str(m.get("id", ""))
				var mst: Dictionary = sim.milestone_status(mid) if sim.has_method("milestone_status") else {}
				var done_m: bool = bool(mst.get("done", false))
				var card_m := PanelContainer.new()
				card_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card_m.add_theme_stylebox_override("panel", vtheme.card_style(true, done_m))
				vb.add_child(card_m)
				var mv := VBoxContainer.new()
				mv.add_theme_constant_override("separation", 4)
				card_m.add_child(mv)
				mv.add_child(UIComponents.make_progress_row(vtheme, str(m.get("title", mid)), float(mst.get("ratio", 0.0)), Vic3Theme.GREEN if done_m else Vic3Theme.BRASS_BRIGHT, str(mst.get("progress_text", "")), 22.0))
				var mds := Label.new()
				mds.text = "%s\n成效：%s" % [str(m.get("desc", "")), str(m.get("reward_desc", ""))]
				mds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				mds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
				mds.add_theme_font_size_override("font_size", 10)
				mv.add_child(mds)

		"chronicle":
			var entries: Array = sim.journal if sim.journal is Array else []
			for i in range(entries.size() - 1, maxi(-1, entries.size() - 60), -1):
				var raw = entries[i]
				var t_s: String = str(raw.get("title", "")) if raw is Dictionary else ""
				var b_s: String = str(raw.get("body", raw.get("text", ""))) if raw is Dictionary else str(raw)
				var d_s: String = str(raw.get("date", "")) if raw is Dictionary else ""
				vb.add_child(UIComponents.make_flat_row(vtheme, (t_s + " — " + b_s) if t_s != "" else b_s, d_s, Vic3Theme.TEXT_MUTED, i % 2 == 1))
	return root


static func _branch_done_total(sim, branch: String) -> Vector2i:
	var done := 0
	var total := 0
	for tid_v in Data.TECHS.keys():
		var ts: Dictionary = Data.TECHS[str(tid_v)]
		if str(ts.get("branch", ts.get("field", "生产"))) != branch:
			continue
		total += 1
		if str(tid_v) in sim.completed_tech:
			done += 1
	return Vector2i(done, total)


static func _tech_unlock_hint(tid: String, ts: Dictionary) -> String:
	for bid_v in Data.BUILDINGS.keys():
		var bid: String = str(bid_v)
		if str(Data.BUILDINGS[bid].get("tech", "")) == tid:
			return "解锁：" + str(Data.BUILDINGS[bid].get("name", bid))
	for mid_v in Data.MONETARY_STANDARDS.keys():
		if str(Data.MONETARY_STANDARDS[mid_v].get("tech", "")) == tid:
			return "币制：" + str(Data.MONETARY_STANDARDS[mid_v].get("short", mid_v))
	var eff: Dictionary = ts.get("eff", {}) if ts.get("eff") is Dictionary else {}
	if not eff.is_empty():
		var names := {"ind": "产业", "build": "建造", "trade": "贸易", "pop": "人口", "res": "科研", "admin": "行政", "colon": "殖民", "army": "陆战", "navy": "海战", "morale": "士气"}
		var parts: Array[String] = []
		for mk in eff.keys():
			parts.append("%s%+.0f%%" % [str(names.get(str(mk), str(mk))), float(eff[mk]) * 100.0])
		return " ".join(parts.slice(0, 2))
	return str(ts.get("unlock", ts.get("desc", ""))).left(14)

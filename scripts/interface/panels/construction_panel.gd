extends RefCounted
## Authentic Victoria 3 Construction Queue Panel (Tier S on Queue/Foreign/Ships, Tier L on National Builder).
## - Top Tabs: 本国队列 | 外国队列 (N) | 船舰  (+ 产业扩建 national sector workbench)
## - Construction Sector Hero Plaque: Framed painting + level badge, > 建造部门, PM pill, used/cap, £ expense, gov pause & + expand buttons
## - Investment Pool Strip + Private Queue Status Box
## - Collapsible 5-Row Filter Drawer: 位置 / 群组 / 整合 / 资金来源 (政府/私人) / 清空队列
## - Victoria 3 Queue Progress Rows (#N, building painting, glowing teal progress bar w/ CP rate & weeks or 队列中, circular brass ▲ ▼ × buttons)

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "queue" # "queue" | "foreign_queue" | "ships" | "industry" | "rural" | "civic"
var queue_filter: String = "all" # "all" | "gov" | "private"
var location_filter: String = "all" # "all" | "home" | "overseas"
var group_filter: String = "all" # "all" | "工业" | "农业" | "基建"
var incorp_filter: String = "all" # "all" | "incorporated" | "unincorporated"
var filter_expanded: bool = false
var search_query: String = ""
var selected_bid: String = ""
var state_sort: String = "rec" # "rec" | "lv" | "prof" | "pop"
var only_built_states: bool = false


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	if active_tab == "national" or active_tab == "quick":
		active_tab = "industry"
	var is_queue_mode: bool = active_tab in ["queue", "foreign_queue", "ships"]
	var tier: int = DrawerHost.WidthTier.TIER_S if is_queue_mode else DrawerHost.WidthTier.TIER_L
	var cp: float = float(sim.construction_capacity()) if sim.has_method("construction_capacity") else float(sim.construction_points)
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"construction",
		tier,
		"建造" if is_queue_mode else "国家营造与产业规划",
		"" if is_queue_mode else ("总建造力 %.0f (官%.0f/私%.0f) · 效率 %.0f%% · 投资池 %s · 在建 %d 项" % [
			cp, float(sim.construction_gov_cp), float(sim.construction_priv_cp),
			float(sim.construction_efficiency) * 100.0,
			Vic3Theme.money(float(sim.investment_pool)),
			sim.queue.size()
		]),
		body,
		{"tab": active_tab, "bid": selected_bid},
		push_history
	)


func _foreign_queue_items(sim) -> Array:
	var out: Array = []
	for qi in range(sim.queue.size()):
		var q: Dictionary = sim.queue[qi]
		var rid: String = str(q.get("region", ""))
		if rid != "" and str(sim.owners.get(rid, sim.player)) != sim.player:
			out.append({"idx": qi, "item": q})
	return out


func _ship_queue_items(sim) -> Array:
	var out: Array = []
	if sim.get("recruitment") is Array:
		for r_v in sim.recruitment:
			if r_v is Dictionary and str(r_v.get("kind", "")) == "navy":
				out.append(r_v)
	return out


func _build_body() -> Control:
	var sim = main_ref.sim
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	var is_queue_mode: bool = active_tab in ["queue", "foreign_queue", "ships"]
	var f_cnt: int = _foreign_queue_items(sim).size()
	var s_cnt: int = _ship_queue_items(sim).size()

	if is_queue_mode:
		var tabs := UIComponents.make_tab_strip([
			{"id": "queue", "label": "本国队列"},
			{"id": "foreign_queue", "label": "外国队列 (%d)" % f_cnt},
			{"id": "ships", "label": ("船舰 (%d)" % s_cnt) if s_cnt > 0 else "船舰"},
			{"id": "industry", "label": "产业扩建 ▸"},
		], active_tab, func(tid: String):
			active_tab = tid
			open(false)
		, vtheme)
		root.add_child(tabs)
	else:
		var tabs_b := UIComponents.make_tab_strip([
			{"id": "queue", "label": "◂ 本国队列 (%d)" % sim.queue.size()},
			{"id": "industry", "label": "城市工业"},
			{"id": "rural", "label": "农林矿牧"},
			{"id": "civic", "label": "基建与政务"},
		], active_tab, func(tid: String):
			active_tab = tid
			open(false)
		, vtheme)
		root.add_child(tabs_b)

	match active_tab:
		"queue":
			_fill_queue_tab(root)
		"foreign_queue":
			_fill_foreign_queue_tab(root)
		"ships":
			_fill_ships_tab(root)
		_:
			_fill_sector_master_detail(root, active_tab)
	return root


func _simulate_weekly_allocation(sim) -> Dictionary:
	# Mirror simulation.gd's weekly track distribution so UI displays exact live CP/week & active vs waiting!
	var cp_tot: float = float(sim.construction_capacity()) if sim.has_method("construction_capacity") else float(sim.construction_points)
	var eff: float = maxf(0.1, float(sim.construction_efficiency))
	var max_wk: float = float(sim.max_project_weekly_cp()) if sim.has_method("max_project_weekly_cp") else 20.0
	var gov_pool: float = float(sim.construction_gov_cp)
	var priv_pool: float = float(sim.construction_priv_cp)
	var has_gov := false
	var has_priv := false
	for q_v in sim.queue:
		if bool((q_v as Dictionary).get("private", false)):
			has_priv = true
		else:
			has_gov = true
	if not has_priv:
		gov_pool += priv_pool
		priv_pool = 0.0
	elif not has_gov or bool(sim.gov_construction_paused):
		priv_pool += gov_pool
		gov_pool = 0.0

	var alloc: Dictionary = {} # qi -> weekly CP rate
	var used_tot: float = 0.0
	var pass_alloc := func(pool_in: float, want_priv: bool) -> float:
		var rem: float = pool_in
		for qi in range(sim.queue.size()):
			if rem <= 0.01:
				break
			var q: Dictionary = sim.queue[qi]
			if bool(q.get("private", false)) != want_priv:
				continue
			var already: float = float(alloc.get(qi, 0.0))
			var cap_left: float = maxf(0.0, max_wk - already)
			if cap_left <= 0.01:
				continue
			var cost_cp: float = maxf(1.0, float(q.get("cp_cost", 100.0)))
			var done_cp: float = float(q.get("cp_done", 0.0))
			var need_raw: float = maxf(0.0, (cost_cp - done_cp) / eff)
			var give: float = minf(rem, minf(cap_left, maxf(0.05, need_raw)))
			alloc[qi] = already + give
			rem -= give
			used_tot += give
		return rem

	if gov_pool > 0.01 and not bool(sim.gov_construction_paused):
		var left_g: float = pass_alloc.call(gov_pool, false)
		if left_g > 0.01 and has_priv:
			priv_pool += left_g
	if priv_pool > 0.01:
		var left_p: float = pass_alloc.call(priv_pool, true)
		if left_p > 0.01 and has_gov and not bool(sim.gov_construction_paused):
			pass_alloc.call(left_p, false)

	used_tot = 0.0
	for v_cp in alloc.values():
		used_tot += float(v_cp)
	return {"alloc": alloc, "used": used_tot, "cap": cp_tot, "eff": eff}


func _region_is_overseas(sim, rid: String) -> bool:
	if rid == "":
		return false
	if str(sim.owners.get(rid, sim.player)) != sim.player:
		return true
	var cs: Dictionary = sim.colonial_states if sim.get("colonial_states") is Dictionary else {}
	if cs.has(rid):
		return true
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var cap_rid: String = str(sim.countries.get(sim.player, {}).get("capital_region", ""))
	if cap_rid != "" and sim.regions_meta.has(cap_rid):
		var rc: Array = rmeta.get("center", [0.0, 0.0])
		var cc: Array = sim.regions_meta[cap_rid].get("center", [0.0, 0.0])
		var dx: float = absf(float(rc[0]) - float(cc[0]))
		var dy: float = absf(float(rc[1]) - float(cc[1]))
		if dx > 55.0 or dy > 32.0:
			return true
	return false


func _region_is_incorporated(sim, rid: String) -> bool:
	if rid == "":
		return true
	var cs: Dictionary = sim.colonial_states if sim.get("colonial_states") is Dictionary else {}
	return not cs.has(rid)


func _item_passes_filters(sim, q: Dictionary) -> bool:
	var is_priv: bool = bool(q.get("private", false))
	if queue_filter == "gov" and is_priv:
		return false
	if queue_filter == "private" and not is_priv:
		return false
	var rid: String = str(q.get("region", ""))
	if location_filter == "home" and _region_is_overseas(sim, rid):
		return false
	if location_filter == "overseas" and not _region_is_overseas(sim, rid):
		return false
	if incorp_filter == "incorporated" and not _region_is_incorporated(sim, rid):
		return false
	if incorp_filter == "unincorporated" and _region_is_incorporated(sim, rid):
		return false
	if group_filter != "all":
		var bid: String = str(q.get("building", ""))
		var grp: String = str(Data.BUILDINGS.get(bid, {}).get("group", ""))
		if group_filter == "基建":
			if not (grp in ["基建", "奇观"]):
				return false
		elif grp != group_filter:
			return false
	return true


func _format_eta_total(weeks: int) -> String:
	if weeks <= 0:
		return "空闲"
	if weeks >= 52:
		var yrs: int = weeks / 52
		var mos: int = int(round(float(weeks % 52) / 4.33))
		return ("%d年%d个月" % [yrs, mos]) if mos > 0 else ("%d年" % yrs)
	if weeks >= 8:
		return "%d个月" % maxi(1, int(round(float(weeks) / 4.33)))
	return "%d周" % weeks


func _circular_brass_btn(label_txt: String, diameter: float, active_flag: bool = false, btn_name: String = "") -> Button:
	var b := Button.new()
	if btn_name != "":
		b.name = btn_name
	b.text = label_txt
	b.custom_minimum_size = Vector2(diameter, diameter)
	b.add_theme_font_size_override("font_size", 12 if diameter >= 30.0 else 11)
	var rad: int = int(round(diameter * 0.5))
	if active_flag:
		b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.30, 0.24, 0.96), Color("#e6c473"), 2, rad, 0, 0))
		b.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.30, 0.38, 0.30, 0.98), Color("#f6dc96"), 2, rad, 0, 0))
		b.add_theme_color_override("font_color", Color("#ffeaa8"))
	else:
		b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.18, 0.17, 0.16, 0.94), Color("#9d8350"), 1, rad, 0, 0))
		b.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.26, 0.24, 0.20, 0.98), Color("#dfc072"), 2, rad, 0, 0))
		b.add_theme_stylebox_override("disabled", Vic3Theme.flat_box(Color(0.13, 0.13, 0.14, 0.72), Color(0.38, 0.36, 0.34, 0.50), 1, rad, 0, 0))
		b.add_theme_color_override("font_color", Color("#e8d6a8"))
	return b


func _fill_queue_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var alloc_res: Dictionary = _simulate_weekly_allocation(sim)
	var alloc_map: Dictionary = alloc_res.alloc
	var used_cp: float = float(alloc_res.used)
	var cap_cp: float = float(alloc_res.cap)
	var eff_mult: float = float(alloc_res.eff)

	# Count total Construction Sector levels & dominant PM tier
	var cs_lv: int = 0
	var cs_pm_tier: int = 1
	var cs_pm_name: String = "木结构建筑"
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var lv_c: int = int(sim.buildings.get(str(rid_v), {}).get("construction", 0))
		if lv_c > 0:
			cs_lv += lv_c
			var pm_k: String = str(sim.production_methods.get(str(rid_v), {}).get("construction", "basic"))
			var ti: int = Data.pm_tier_index(pm_k) + 1
			if ti > cs_pm_tier:
				cs_pm_tier = ti
				cs_pm_name = str(Data.sector_pm_info("construction", pm_k).get("name", pm_k))

	# Estimate weekly construction expenditure (real gov material cost)
	var exp_brk: Dictionary = sim.expenses_breakdown if sim.get("expenses_breakdown") is Dictionary else {}
	var weekly_const_cost: float = float(exp_brk.get("construction", 0.0))
	if weekly_const_cost <= 0.01 and used_cp > 0.01:
		weekly_const_cost = used_cp * 260.0

	# ── 1. Construction Sector Hero Card (Exact Images 4 & 5!) ──
	var hero_card := PanelContainer.new()
	hero_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.16, 0.19, 0.18, 0.96), Color("#5c523b"), 1, 5, 8, 7))
	parent.add_child(hero_card)

	var hero_hb := HBoxContainer.new()
	hero_hb.add_theme_constant_override("separation", 10)
	hero_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_card.add_child(hero_hb)

	# Left 62x62 framed Construction Sector painting with bottom-left level number
	var pic_frame := PanelContainer.new()
	pic_frame.custom_minimum_size = Vector2(62.0, 62.0)
	pic_frame.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.09, 0.09, 1.0), Color("#a98c55"), 2, 4, 2, 2))
	hero_hb.add_child(pic_frame)
	var pic_holder := Control.new()
	pic_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic_frame.add_child(pic_holder)
	var ctex: Texture2D = vtheme.building_texture("construction", "基建")
	if ctex != null:
		var ctr := TextureRect.new()
		ctr.texture = ctex
		ctr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ctr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		ctr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ctr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic_holder.add_child(ctr)
	var lv_bg := PanelContainer.new()
	lv_bg.position = Vector2(1.0, 38.0)
	lv_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_bg.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.06, 0.07, 0.08, 0.84), Color(0, 0, 0, 0), 0, 2, 4, 0))
	pic_holder.add_child(lv_bg)
	var lv_lbl := Label.new()
	lv_lbl.text = str(cs_lv)
	lv_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	lv_lbl.add_theme_font_size_override("font_size", 15)
	lv_lbl.add_theme_color_override("font_color", Color("#f2ebda"))
	lv_bg.add_child(lv_lbl)

	# Right info column
	var hero_rv := VBoxContainer.new()
	hero_rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_rv.add_theme_constant_override("separation", 5)
	hero_hb.add_child(hero_rv)

	var sector_btn := Button.new()
	sector_btn.text = "▸ 建造部门"
	sector_btn.theme_type_variation = "GhostButton"
	sector_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sector_btn.add_theme_font_override("font", vtheme.font("display"))
	sector_btn.add_theme_font_size_override("font_size", 15)
	sector_btn.add_theme_color_override("font_color", Color("#f0e6d2"))
	sector_btn.pressed.connect(func():
		active_tab = "civic"
		selected_bid = "construction"
		open(false)
	)
	TooltipBinder.bind_metric(sector_btn, ui_root.tooltip_overlay, "construction")
	hero_rv.add_child(sector_btn)

	var stats_hb := HBoxContainer.new()
	stats_hb.add_theme_constant_override("separation", 8)
	stats_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_rv.add_child(stats_hb)

	# PM badge square button (with tier superscript)
	var pm_btn := Button.new()
	pm_btn.text = "⚙%d" % cs_pm_tier
	pm_btn.custom_minimum_size = Vector2(36.0, 30.0)
	pm_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.20, 0.21, 0.22, 0.96), Color("#8c7a52"), 1, 4, 4, 2))
	pm_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.28, 0.29, 0.28, 0.98), Color("#d7ba74"), 1, 4, 4, 2))
	pm_btn.add_theme_color_override("font_color", Color("#f0d894"))
	pm_btn.add_theme_font_size_override("font_size", 12)
	TooltipBinder.bind_custom(pm_btn, ui_root.tooltip_overlay, "建造部门生产方式 · %s" % cs_pm_name, "点击切换全国建造部门的工艺与建材配方（效率 %d%%）。" % int(round(eff_mult * 100.0)))
	pm_btn.pressed.connect(func():
		active_tab = "civic"
		selected_bid = "construction"
		open(false)
	)
	stats_hb.add_child(pm_btn)

	# Trowel icon + used/cap readout
	var cp_hb := HBoxContainer.new()
	cp_hb.add_theme_constant_override("separation", 3)
	cp_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_hb.add_child(cp_hb)
	if vtheme.icon_texture("factory") != null:
		cp_hb.add_child(Vic3Theme.make_tinted_icon(vtheme, "factory", 17.0, Color("#e8a876")))
	var used_l := Label.new()
	used_l.text = "%.0f" % used_cp
	used_l.add_theme_font_override("font", vtheme.font("numbers"))
	used_l.add_theme_font_size_override("font_size", 15)
	used_l.add_theme_color_override("font_color", Color("#f5eee0"))
	cp_hb.add_child(used_l)
	var cap_l := Label.new()
	cap_l.text = "/%.0f" % cap_cp
	cap_l.add_theme_font_override("font", vtheme.font("numbers"))
	cap_l.add_theme_font_size_override("font_size", 14)
	cap_l.add_theme_color_override("font_color", Color("#9a9e9b"))
	cp_hb.add_child(cap_l)
	TooltipBinder.bind_metric(cp_hb, ui_root.tooltip_overlay, "construction")

	var sp_h := Control.new()
	sp_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_hb.add_child(sp_h)

	# Weekly construction goods expense (£ -XX.XK)
	var exp_l := Label.new()
	exp_l.text = "£ -%s" % Vic3Theme.money(weekly_const_cost).replace("£", "")
	exp_l.add_theme_font_override("font", vtheme.font("numbers"))
	exp_l.add_theme_font_size_override("font_size", 13)
	exp_l.add_theme_color_override("font_color", Color("#e2685b") if weekly_const_cost > 0.5 else Vic3Theme.TEXT_MUTED)
	stats_hb.add_child(exp_l)

	# Circular Gov Construction Pause toggle (matching Image 4/5 circular temple icon!)
	var gov_paused: bool = bool(sim.gov_construction_paused)
	var pause_b := _circular_brass_btn("⏸" if gov_paused else "🏛", 32.0, not gov_paused)
	pause_b.pressed.connect(func():
		main_ref.toggle_gov_construction()
		open(false)
	)
	TooltipBinder.bind_custom(pause_b, ui_root.tooltip_overlay, "恢复政府建设" if gov_paused else "暂停政府建设", "切换官营施工轨道启停；暂停时全部建造力将自动让渡给私人投资池。")
	stats_hb.add_child(pause_b)

	# Circular '+' Expand Construction Sector button
	var plus_b := _circular_brass_btn("+", 32.0, false)
	plus_b.add_theme_font_size_override("font_size", 17)
	plus_b.pressed.connect(func():
		active_tab = "civic"
		selected_bid = "construction"
		open(false)
	)
	TooltipBinder.bind_custom(plus_b, ui_root.tooltip_overlay, "扩建建造部门", "打开基建与政务选州页，在理想州域扩建建造部门提升全国总建造力。")
	stats_hb.add_child(plus_b)

	# ── 2. Investment Pool Strip + Private Queue Banner ──
	var gov_cnt := 0
	var priv_cnt := 0
	var first_priv_item: Dictionary = {}
	for q_v in sim.queue:
		var qd: Dictionary = q_v
		if bool(qd.get("private", false)):
			priv_cnt += 1
			if first_priv_item.is_empty():
				first_priv_item = qd
		else:
			gov_cnt += 1

	var pool_hb := HBoxContainer.new()
	pool_hb.add_theme_constant_override("separation", 6)
	parent.add_child(pool_hb)
	var pool_lbl := Label.new()
	pool_lbl.text = "投资池:"
	pool_lbl.add_theme_font_size_override("font_size", 13)
	pool_lbl.add_theme_color_override("font_color", Color("#d8a35c"))
	pool_hb.add_child(pool_lbl)

	var pool_val := Label.new()
	pool_val.text = Vic3Theme.money(float(sim.investment_pool))
	pool_val.add_theme_font_override("font", vtheme.font("numbers"))
	pool_val.add_theme_font_size_override("font_size", 13)
	pool_val.add_theme_color_override("font_color", Color("#76cc8a"))
	pool_hb.add_child(pool_val)

	var priv_cp_note := Label.new()
	priv_cp_note.text = "(私资配额 %.0f)" % float(sim.construction_priv_cp)
	priv_cp_note.add_theme_font_size_override("font_size", 11)
	priv_cp_note.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	pool_hb.add_child(priv_cp_note)

	var sp_p := Control.new()
	sp_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_hb.add_child(sp_p)

	var prev_inv_l := Label.new()
	prev_inv_l.text = "%d 私营在建" % priv_cnt
	prev_inv_l.add_theme_font_size_override("font_size", 12)
	prev_inv_l.add_theme_color_override("font_color", Color("#c6c2b4"))
	pool_hb.add_child(prev_inv_l)

	# Private investment banner strip (recessed dark olive-slate card like Images 4 & 5!)
	var priv_box := PanelContainer.new()
	priv_box.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.11, 0.14, 0.14, 0.92), Color(0.28, 0.32, 0.30, 0.52), 1, 4, 10, 6))
	parent.add_child(priv_box)
	var priv_l := Label.new()
	priv_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	priv_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	priv_l.add_theme_font_size_override("font_size", 12)
	priv_l.add_theme_color_override("font_color", Color("#d0cbbe"))
	if not first_priv_item.is_empty():
		var p_bid: String = str(first_priv_item.get("building", ""))
		var p_bnm: String = str(Data.BUILDINGS.get(p_bid, {}).get("name", p_bid))
		var p_rnm: String = str(first_priv_item.get("region_name", first_priv_item.get("region", "")))
		var p_pct: int = int(round(clampf(float(first_priv_item.get("cp_done", 0.0)) / maxf(1.0, float(first_priv_item.get("cp_cost", 100.0))) * 100.0, 0.0, 100.0)))
		priv_l.text = "国内资本家正在 %s 扩建 %s\n当前私人建造进度（%d%%）" % [p_rnm, p_bnm, p_pct]
	else:
		var ready_pct: int = clampi(int(round(float(sim.investment_pool) / 15000.0 * 100.0)), 0, 100)
		priv_l.text = "国内资本家正在评估盈利产业准备自主扩建\n等待投资池资助可用（%d%%）" % ready_pct
	priv_box.add_child(priv_l)

	# Collect filtered items & compute total ETA
	var filtered: Array = []
	var rem_cp_sum: float = 0.0
	for qi in range(sim.queue.size()):
		var q: Dictionary = sim.queue[qi]
		if _item_passes_filters(sim, q):
			filtered.append({"qi": qi, "q": q})
			rem_cp_sum += maxf(0.0, float(q.get("cp_cost", 100.0)) - float(q.get("cp_done", 0.0)))
	var eff_rate_tot: float = maxf(0.1, maxf(used_cp, cap_cp) * eff_mult)
	var tot_weeks: int = int(ceil(rem_cp_sum / eff_rate_tot)) if not filtered.is_empty() else 0

	# ── 3. Section Header: 建造队列 + Total ETA (e.g., 4个月) ──
	var hdr_bar := PanelContainer.new()
	hdr_bar.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.24, 0.14, 0.17, 0.94), Color("#8c6e44"), 1, 3, 10, 5))
	parent.add_child(hdr_bar)
	var hdr_hb := HBoxContainer.new()
	hdr_bar.add_child(hdr_hb)
	var hdr_l := Label.new()
	hdr_l.text = "建造队列"
	hdr_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_l.add_theme_font_override("font", vtheme.font("display"))
	hdr_l.add_theme_font_size_override("font_size", 14)
	hdr_l.add_theme_color_override("font_color", Color("#e2a663"))
	hdr_hb.add_child(hdr_l)
	var eta_tot_l := Label.new()
	eta_tot_l.text = _format_eta_total(tot_weeks)
	eta_tot_l.add_theme_font_override("font", vtheme.font("numbers"))
	eta_tot_l.add_theme_font_size_override("font_size", 14)
	eta_tot_l.add_theme_color_override("font_color", Color("#f2ebdc"))
	hdr_hb.add_child(eta_tot_l)

	# ── 4. Collapsible Filter Drawer (> 过滤器 / v 过滤器) — EXACT Image 5! ──
	var active_tag := "全部队列"
	if queue_filter == "gov":
		active_tag = "政府建设"
	elif queue_filter == "private":
		active_tag = "私人建设"
	if group_filter != "all":
		active_tag += " · " + group_filter
	if location_filter == "home":
		active_tag += " · 本国"
	elif location_filter == "overseas":
		active_tag += " · 海外"
	if incorp_filter == "incorporated":
		active_tag += " · 已整合"
	elif incorp_filter == "unincorporated":
		active_tag += " · 未整合"

	var f_hdr_btn := Button.new()
	f_hdr_btn.name = "QueueFilterToggleBtn"
	f_hdr_btn.custom_minimum_size = Vector2(0.0, 30.0)
	f_hdr_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.21, 0.16, 0.94), Color("#7d6942"), 1, 3, 8, 4))
	f_hdr_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.30, 0.26, 0.19, 0.98), Color("#bfa25c"), 1, 3, 8, 4))
	f_hdr_btn.pressed.connect(func():
		filter_expanded = not filter_expanded
		open(false)
	)
	parent.add_child(f_hdr_btn)
	var f_hdr_hb := HBoxContainer.new()
	f_hdr_hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f_hdr_hb.offset_left = 8.0
	f_hdr_hb.offset_right = -8.0
	f_hdr_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_hdr_btn.add_child(f_hdr_hb)
	var f_arrow := Label.new()
	f_arrow.text = ("▾  过滤器" if filter_expanded else "▸  过滤器")
	f_arrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	f_arrow.add_theme_font_size_override("font_size", 13)
	f_arrow.add_theme_color_override("font_color", Color("#d8d0bc"))
	f_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_hdr_hb.add_child(f_arrow)
	var f_tag_l := Label.new()
	f_tag_l.text = active_tag
	f_tag_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	f_tag_l.add_theme_font_size_override("font_size", 12)
	f_tag_l.add_theme_color_override("font_color", Color("#e8a258") if active_tag != "全部队列" else Vic3Theme.TEXT_MUTED)
	f_tag_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_hdr_hb.add_child(f_tag_l)

	if filter_expanded:
		var fbox := PanelContainer.new()
		fbox.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.13, 0.14, 0.15, 0.96), Color("#59503d"), 1, 4, 8, 6))
		parent.add_child(fbox)
		var fvb := VBoxContainer.new()
		fvb.add_theme_constant_override("separation", 5)
		fbox.add_child(fvb)

		var make_filter_row := func(row_title: String, opts: Array, cur_val: String, on_pick: Callable) -> void:
			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 4)
			fvb.add_child(rh)
			var rl := Label.new()
			rl.text = row_title
			rl.custom_minimum_size = Vector2(68.0, 0.0)
			rl.add_theme_font_size_override("font_size", 12)
			rl.add_theme_color_override("font_color", Color("#b8b2a2"))
			rh.add_child(rl)
			for opt in opts:
				var oid: String = str(opt[0])
				var olabel: String = str(opt[1])
				var is_on: bool = (oid == cur_val)
				var ob := Button.new()
				ob.text = olabel
				ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ob.custom_minimum_size = Vector2(0.0, 26.0)
				ob.add_theme_font_size_override("font_size", 11)
				if is_on:
					ob.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.23, 0.20, 0.98), Color("#e6c473"), 1, 3, 4, 2))
					ob.add_theme_color_override("font_color", Color("#fff2cc"))
				else:
					ob.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.18, 0.17, 0.22, 0.92), Color("#4c4952"), 1, 3, 4, 2))
					ob.add_theme_color_override("font_color", Color("#c4c0b4"))
				var cap_oid: String = oid
				ob.pressed.connect(func():
					on_pick.call(cap_oid)
					open(false)
				)
				rh.add_child(ob)

		# Row 1: 位置
		make_filter_row.call("位置", [["all", "⊞ 全部"], ["home", "⚑ 本国"], ["overseas", "⚓ 海外"]], location_filter, func(v: String): location_filter = v)
		# Row 2: 群组
		make_filter_row.call("群组", [["all", "⊞ 全部"], ["工业", "🏭 工业"], ["农业", "🌾 农业"], ["基建", "🏛 基建"]], group_filter, func(v: String): group_filter = v)
		# Row 3: 整合
		make_filter_row.call("整合", [["all", "⊞ 全部"], ["incorporated", "已整合"], ["unincorporated", "未整合"]], incorp_filter, func(v: String): incorp_filter = v)
		# Row 4: 资金来源 (clicking already-selected toggles back to "all")
		make_filter_row.call("资金来源", [["gov", "政府 (%d)" % gov_cnt], ["private", "私人 (%d)" % priv_cnt]], queue_filter, func(v: String):
			queue_filter = "all" if queue_filter == v else v
		)

		# Row 5: 清空队列 (移除筛选出的排队建设)
		var clr_hb := HBoxContainer.new()
		clr_hb.add_theme_constant_override("separation", 4)
		fvb.add_child(clr_hb)
		var clr_lbl := Label.new()
		clr_lbl.text = "清空队列"
		clr_lbl.custom_minimum_size = Vector2(68.0, 0.0)
		clr_lbl.add_theme_font_size_override("font_size", 12)
		clr_lbl.add_theme_color_override("font_color", Color("#b8b2a2"))
		clr_hb.add_child(clr_lbl)
		var clr_btn := Button.new()
		clr_btn.name = "ClearFilteredQueueBtn"
		clr_btn.text = "移除筛选出的排队建设"
		clr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clr_btn.custom_minimum_size = Vector2(0.0, 27.0)
		clr_btn.add_theme_font_size_override("font_size", 12)
		clr_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.19, 0.25, 0.94), Color("#7e6d82"), 1, 3, 6, 2))
		clr_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.38, 0.20, 0.24, 0.98), Color("#d88678"), 1, 3, 6, 2))
		clr_btn.add_theme_color_override("font_color", Color("#e8dfd2"))
		var gov_filtered_indices: Array[int] = []
		for f_rec in filtered:
			var qd_c: Dictionary = f_rec.q
			if not bool(qd_c.get("private", false)):
				gov_filtered_indices.append(int(f_rec.qi))
		clr_btn.disabled = gov_filtered_indices.is_empty()
		clr_btn.pressed.connect(func():
			for idx_pos in range(gov_filtered_indices.size() - 1, -1, -1):
				main_ref.cancel_build(gov_filtered_indices[idx_pos])
			open(false)
		)
		TooltipBinder.bind_custom(clr_btn, ui_root.tooltip_overlay, "清空筛选出的政府队列", "撤回当前筛选结果中的全部官营排队建设（共 %d 项，私营投资队列不受影响）。" % gov_filtered_indices.size())
		clr_hb.add_child(clr_btn)

	# ── 5. Queue Item List (Images 4 & 5 Victoria 3 Progress Rows!) ──
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	sc.add_child(vb)

	if filtered.is_empty():
		var has_any: bool = not sim.queue.is_empty()
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "factory",
			"当前筛选条件下无排队工程" if has_any else "当前施工队列为空",
			"调整上方过滤器或前往「产业扩建」选择地区兴建，也可使用下方生产透镜在地图点击建造。",
			"重置过滤器" if has_any else "前往产业扩建",
			func():
				if has_any:
					queue_filter = "all"
					location_filter = "all"
					group_filter = "all"
					incorp_filter = "all"
					open(false)
				else:
					active_tab = "industry"
					open(false)
		))
		return

	var first_gov_idx: int = -1
	var last_gov_idx: int = -1
	for gi in range(sim.queue.size()):
		if not bool(sim.queue[gi].get("private", false)):
			if first_gov_idx == -1:
				first_gov_idx = gi
			last_gov_idx = gi

	var f_body: Font = vtheme.font("body")
	var f_num: Font = vtheme.font("numbers")
	var trowel_tex: Texture2D = vtheme.icon_texture("factory")
	var fb = ui_root.feedback if ui_root != null else null

	for row_pos in range(filtered.size()):
		var entry: Dictionary = filtered[row_pos]
		var qi: int = int(entry.qi)
		var q: Dictionary = entry.q
		var is_priv: bool = bool(q.get("private", false))
		var bid: String = str(q.get("building", ""))
		var bspec: Dictionary = Data.BUILDINGS.get(bid, {})
		var bname: String = str(bspec.get("name", bid))
		var rid: String = str(q.get("region", ""))
		var rname: String = str(q.get("region_name", rid))
		var is_refit: bool = str(q.get("kind", "build")) == "refit"
		var target_pm: String = str(q.get("target_pm", ""))
		var tpm_name: String = str(Data.sector_pm_info(bid, target_pm).get("name", target_pm)) if is_refit else ""
		var cost_cp: float = maxf(1.0, float(q.get("cp_cost", 100.0)))
		var done_cp: float = float(q.get("cp_done", 0.0))
		var frac: float = clampf(done_cp / cost_cp, 0.0, 1.0)
		var wk_rate: float = float(alloc_map.get(qi, 0.0)) * eff_mult
		var is_active_now: bool = wk_rate > 0.05
		var eta_wk: int = maxi(1, int(ceil((cost_cp - done_cp) / maxf(0.1, wk_rate)))) if is_active_now else 0
		var rate_str: String = "%.1f" % wk_rate if is_active_now else ""
		var eta_str: String = ("%d周" % eta_wk) if is_active_now else "队列中"
		var disp_title: String = ("改装 %s→%s (%s)" % [bname, tpm_name, rname]) if is_refit else ("%s的%s" % [rname, bname])

		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 4)
		row_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(row_hb)

		# Left #N rank label
		var rk_l := Label.new()
		rk_l.text = "#%d" % (row_pos + 1)
		rk_l.custom_minimum_size = Vector2(26.0, 0.0)
		rk_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rk_l.add_theme_font_override("font", f_num)
		rk_l.add_theme_font_size_override("font_size", 11)
		rk_l.add_theme_color_override("font_color", Color("#d8d0bc") if is_active_now else Color("#7d8186"))
		row_hb.add_child(rk_l)

		# Square building icon painting (32x32)
		var icon_p := PanelContainer.new()
		icon_p.custom_minimum_size = Vector2(32.0, 32.0)
		icon_p.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.09, 0.10, 1.0), Color("#b89552") if is_refit else (Color("#5a7482") if is_priv else Color("#6e6046")), 1, 3, 1, 1))
		row_hb.add_child(icon_p)
		var btex: Texture2D = vtheme.building_texture(bid, str(bspec.get("group", "")))
		if btex != null:
			var tr := TextureRect.new()
			tr.texture = btex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_p.add_child(tr)

		# Wide Victoria 3 glowing progress bar button
		var pbar := V3Ornaments.V3QueueProgressBar.new(disp_title, frac, is_active_now, rate_str, eta_str, is_refit, is_priv, f_body, f_num, trowel_tex)
		var cap_rid: String = rid
		pbar.pressed.connect(func():
			if cap_rid != "":
				if main_ref.atlas != null:
					main_ref.atlas.smooth_focus_region(cap_rid)
				ui_root.open_state_panel(cap_rid, true)
		)
		TooltipBinder.bind_custom(pbar, ui_root.tooltip_overlay, disp_title, "%s · 已完成 %d%% (%.1f/%.0f CP)%s\n点击聚焦地图并打开该州详情。" % ["私人投资" if is_priv else ("工艺改装" if is_refit else "政府建设"), int(round(frac * 100.0)), done_cp, cost_cp, (" · 每周推进 %.1f CP" % wk_rate) if is_active_now else " · 等待分配建造力"])
		row_hb.add_child(pbar)

		# Right 3 circular brass action buttons (▲ ▼ ×)
		if not is_priv:
			var cap_q: int = qi
			var up_b := UIComponents.make_queue_arrow_button(
				-1, cap_q <= first_gov_idx,
				func(to_ext: bool): main_ref.move_build(cap_q, -1, to_ext),
				fb, ui_root.tooltip_overlay, Vector2(28.0, 28.0), "QueueUpBtn_%d" % cap_q
			)
			up_b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.18, 0.17, 0.18, 0.94), Color("#9e8452"), 1, 14, 0, 0))
			up_b.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.28, 0.25, 0.22, 0.98), Color("#e6c473"), 2, 14, 0, 0))
			row_hb.add_child(up_b)

			var dn_b := UIComponents.make_queue_arrow_button(
				1, cap_q >= last_gov_idx,
				func(to_ext: bool): main_ref.move_build(cap_q, 1, to_ext),
				fb, ui_root.tooltip_overlay, Vector2(28.0, 28.0), "QueueDownBtn_%d" % cap_q
			)
			dn_b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.18, 0.17, 0.18, 0.94), Color("#9e8452"), 1, 14, 0, 0))
			dn_b.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.28, 0.25, 0.22, 0.98), Color("#e6c473"), 2, 14, 0, 0))
			row_hb.add_child(dn_b)

			var del_b := _circular_brass_btn("×", 28.0, false)
			del_b.pressed.connect(func():
				main_ref.cancel_build(cap_q)
				open(false)
			)
			TooltipBinder.bind_custom(del_b, ui_root.tooltip_overlay, "取消该改装" if is_refit else "取消该工程", "撤回排期并按 80% 退还剩余费用。")
			row_hb.add_child(del_b)
		else:
			var priv_badge := UIComponents.make_badge("私资", Vic3Theme.BLUE, false, 10)
			priv_badge.custom_minimum_size = Vector2(46.0, 24.0)
			row_hb.add_child(priv_badge)


func _fill_foreign_queue_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var items: Array = _foreign_queue_items(sim)
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)

	if items.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "diplomacy", "暂无外国投资建造队列",
			"与他国签署『投资权条约』或拥有属国后，在海外领土启动的建造工程将显示于此。",
			"前往外交总署签约", func():
				main_ref.switch_tab("diplomacy")
		))
		return

	var f_body: Font = vtheme.font("body")
	var f_num: Font = vtheme.font("numbers")
	for i in range(items.size()):
		var q: Dictionary = items[i].item
		var bid: String = str(q.get("building", ""))
		var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
		var rname: String = str(q.get("region_name", q.get("region", "")))
		var frac: float = clampf(float(q.get("cp_done", 0.0)) / maxf(1.0, float(q.get("cp_cost", 100.0))), 0.0, 1.0)
		var pbar := V3Ornaments.V3QueueProgressBar.new("%s的%s" % [rname, bname], frac, true, "", "%d%%" % int(round(frac * 100.0)), false, false, f_body, f_num, null)
		vb.add_child(pbar)


func _fill_ships_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var ships: Array = _ship_queue_items(sim)
	var shipyard_lv: int = 0
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) == sim.player:
			shipyard_lv += int(sim.buildings.get(str(rid_v), {}).get("shipyard", 0))
			shipyard_lv += int(sim.buildings.get(str(rid_v), {}).get("naval_base", 0))

	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.14, 0.18, 0.20, 0.94), Color("#5c6c70"), 1, 5, 10, 8))
	parent.add_child(top_card)
	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	top_card.add_child(thb)
	var tl := Label.new()
	tl.text = "全国造船厂与海军基地总规模: Lv.%d · 现役舰队 %d 艘" % [shipyard_lv, int(sim.navy)]
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", Color("#e6dec8"))
	thb.add_child(tl)
	var go_mil := Button.new()
	go_mil.text = "扩编舰队 ▸"
	go_mil.theme_type_variation = "CompactPillButton"
	go_mil.custom_minimum_size = Vector2(78.0, 26.0)
	go_mil.pressed.connect(func(): main_ref.switch_tab("military"))
	thb.add_child(go_mil)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	sc.add_child(vb)

	if ships.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "ship", "当前无在建战舰",
			"在军事面板扩编海军舰队后，船坞舾装与下水排期将实时显示于此。",
			"前往军事总署造舰", func(): main_ref.switch_tab("military")
		))
		return

	var f_body: Font = vtheme.font("body")
	var f_num: Font = vtheme.font("numbers")
	for i in range(ships.size()):
		var s: Dictionary = ships[i]
		var wl: int = maxi(1, int(s.get("weeks_left", 4)))
		var wtot: int = maxi(wl, int(s.get("total_weeks", 8)))
		var frac: float = clampf(1.0 - float(wl) / float(wtot), 0.05, 1.0)
		var pbar := V3Ornaments.V3QueueProgressBar.new("海军舰艇舾装 #%d" % (i + 1), frac, true, "船坞", "%d周" % wl, false, false, f_body, f_num, null)
		vb.add_child(pbar)


func _building_matches_sector(bid: String, bspec: Dictionary, sec: String) -> bool:
	var grp: String = str(bspec.get("group", ""))
	if sec == "industry":
		return grp == "工业" and not (bid in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_fields", "gold_mine", "silver_mine", "oil_well"])
	elif sec == "rural":
		return grp == "农业" or (bid in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_fields", "gold_mine", "silver_mine", "oil_well"])
	elif sec == "civic":
		return grp in ["基建", "奇观"]
	return true


func _fill_sector_master_detail(parent: VBoxContainer, sec: String) -> void:
	var sim = main_ref.sim
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	parent.add_child(cols)

	# ── Left Column: National Building List ──
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 1.08
	left_v.add_theme_constant_override("separation", 5)
	cols.add_child(left_v)

	var sbar := UIComponents.make_search_filter_bar("搜索该门类建筑...", search_query, func(nt: String):
		search_query = nt
		open(false)
	)
	left_v.add_child(sbar)

	var sc_l := UIComponents.make_smooth_scroll()
	left_v.add_child(sc_l)
	var vb_l := VBoxContainer.new()
	vb_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb_l.add_theme_constant_override("separation", 4)
	sc_l.add_child(vb_l)

	var q_lower: String = search_query.strip_edges().to_lower()
	var list: Array = []
	for bid_v in Data.BUILDINGS.keys():
		var bid: String = str(bid_v)
		var bspec: Dictionary = Data.BUILDINGS[bid]
		if not _building_matches_sector(bid, bspec, sec):
			continue
		if bool(bspec.get("auto_only", false)):
			continue
		var req_t: String = str(bspec.get("tech", ""))
		var unlocked: bool = (req_t == "" or req_t in sim.completed_tech)
		var tot_lv: int = 0
		var tot_priv: int = 0
		var tot_q: int = 0
		var tot_prof: float = 0.0
		for rid_v in sim.owners:
			if str(sim.owners[rid_v]) != sim.player:
				continue
			var rid: String = str(rid_v)
			var lv: int = int(sim.buildings.get(rid, {}).get(bid, 0))
			var pv: int = int(sim.private_levels.get(rid, {}).get(bid, 0))
			var qv: int = int(sim.queued_building_count(rid, bid))
			if lv > 0:
				tot_lv += lv
				tot_priv += pv
				tot_prof += float(sim.building_profits.get(rid, {}).get(bid, 0.0))
			tot_q += qv
		if not unlocked and tot_lv == 0 and tot_q == 0:
			continue
		if not Data.wonder_eligible(sim, bid, bspec, tot_lv, tot_q):
			continue
		var bname: String = str(bspec.get("name", bid))
		if q_lower != "" and not bname.to_lower().contains(q_lower):
			continue
		list.append({"bid": bid, "spec": bspec, "lv": tot_lv, "priv": tot_priv, "q": tot_q, "prof": tot_prof})

	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.lv) != int(b.lv):
			return int(a.lv) > int(b.lv)
		return int(a.q) > int(b.q)
	)

	if selected_bid == "" and not list.is_empty():
		selected_bid = str(list[0].bid)
	var sel_in_list := false
	for x in list:
		if str(x.bid) == selected_bid:
			sel_in_list = true
			break
	if not sel_in_list and not list.is_empty():
		selected_bid = str(list[0].bid)

	for item in list:
		var bid: String = str(item.bid)
		var spec: Dictionary = item.spec
		var is_sel: bool = (bid == selected_bid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(is_sel, is_sel))
		vb_l.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		cv.add_child(hb)

		var btex: Texture2D = vtheme.building_texture(bid, str(spec.get("group", "")))
		var cap_b: String = bid
		if btex != null:
			var icon_wrap := Control.new()
			icon_wrap.custom_minimum_size = Vector2(38.0, 38.0)
			var tr := TextureRect.new()
			tr.texture = btex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_wrap.add_child(tr)
			if int(item.lv) > 0 and not bool(spec.get("monument", false)):
				var any_sub := false
				var any_ok := false
				var first_rsn := ""
				for rid_chk in sim.owners:
					if str(sim.owners[rid_chk]) != sim.player:
						continue
					var r_s: String = str(rid_chk)
					if int(sim.buildings.get(r_s, {}).get(bid, 0)) <= 0:
						continue
					if sim.is_building_subsidized(r_s, bid):
						any_sub = true
					var c_sub: Dictionary = sim.can_subsidize_building(r_s, bid)
					if bool(c_sub.get("ok", false)):
						any_ok = true
					elif first_rsn == "":
						first_rsn = str(c_sub.get("reason", ""))
				var ns_btn := Button.new()
				ns_btn.name = "NatSubCornerBtn_" + bid
				ns_btn.text = "£"
				ns_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
				ns_btn.offset_left = 1.0
				ns_btn.offset_top = 1.0
				ns_btn.offset_right = 19.0
				ns_btn.offset_bottom = 19.0
				ns_btn.custom_minimum_size = Vector2(18.0, 18.0)
				ns_btn.add_theme_font_size_override("font_size", 10)
				if any_sub:
					ns_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color("#1f5743"), Vic3Theme.BRASS_BRIGHT, 1, 3, 1, 0))
					ns_btn.add_theme_color_override("font_color", Color("#ffe89c"))
				elif any_ok:
					ns_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.06, 0.10, 0.12, 0.88), Vic3Theme.BRASS_FRAME, 1, 3, 1, 0))
					ns_btn.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
				else:
					ns_btn.disabled = true
					ns_btn.modulate = Color(1.0, 1.0, 1.0, 0.50)
				TooltipBinder.bind_custom(ns_btn, ui_root.tooltip_overlay, "全国批量补贴中（点此停补）" if any_sub else "全国批量开启补贴", "一键为全国所有该类产业开启/关闭财政补贴。" if (any_sub or any_ok) else first_rsn)
				ns_btn.pressed.connect(func():
					main_ref.modal_toggle_subsidy_all(cap_b)
					open(false)
				)
				icon_wrap.add_child(ns_btn)
			hb.add_child(icon_wrap)

		var mid_v := VBoxContainer.new()
		mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_v.add_theme_constant_override("separation", 1)
		hb.add_child(mid_v)

		var nb := Button.new()
		nb.text = "%s  (Lv.%d%s)" % [str(spec.get("name", bid)), int(item.lv), (" +%d" % int(item.q)) if int(item.q) > 0 else ""]
		nb.theme_type_variation = "GhostButton"
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nb.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_sel else Vic3Theme.TEXT_TITLE)
		nb.add_theme_font_override("font", vtheme.font("display"))
		nb.add_theme_font_size_override("font_size", 12)
		nb.pressed.connect(func():
			selected_bid = cap_b
			open(false)
		)
		mid_v.add_child(nb)

		var pr_l := Label.new()
		pr_l.text = "官%d/私%d · 周利 %s · %d周" % [maxi(0, int(item.lv) - int(item.priv)), int(item.priv), Vic3Theme.money(float(item.prof), true), sim.building_build_weeks(bid)]
		pr_l.add_theme_color_override("font_color", Vic3Theme.GREEN if float(item.prof) >= 0.0 else Vic3Theme.RED)
		pr_l.add_theme_font_size_override("font_size", 10)
		mid_v.add_child(pr_l)

		var sel_b := Button.new()
		sel_b.text = "已选 ✓" if is_sel else "选州 ▸"
		sel_b.theme_type_variation = "CompactPillActive" if is_sel else "CompactPillButton"
		sel_b.custom_minimum_size = Vector2(54.0, 26.0)
		sel_b.pressed.connect(func():
			selected_bid = cap_b
			open(false)
		)
		hb.add_child(sel_b)

		var sample_rid: String = ""
		var best_pm_idx: int = -1
		for rid_io in sim.buildings:
			if int(sim.buildings[rid_io].get(bid, 0)) > 0:
				var p_idx: int = Data.pm_tier_index(str(sim.production_methods.get(rid_io, {}).get(bid, "basic")))
				if p_idx > best_pm_idx:
					best_pm_idx = p_idx
					sample_rid = str(rid_io)
		var in_d: Dictionary = sim._method_inputs(sample_rid, bid) if (sample_rid != "" and sim.has_method("_method_inputs")) else Dictionary(spec.get("input", {}))
		var out_d: Dictionary = sim._method_output(sample_rid, bid) if (sample_rid != "" and sim.has_method("_method_output")) else Dictionary(spec.get("out", {}))
		if not in_d.is_empty() or not out_d.is_empty():
			cv.add_child(UIComponents.make_good_io_strip(vtheme, in_d, out_d, 1.0, 1.0, ui_root.tooltip_overlay))

	# ── Right Column: State Candidates & Batch PM Switcher ──
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_stretch_ratio = 0.95
	right_v.add_theme_constant_override("separation", 5)
	cols.add_child(right_v)

	if selected_bid == "" or not Data.BUILDINGS.has(selected_bid):
		right_v.add_child(UIComponents.make_empty_state(
			vtheme, "factory", "请选择一项建筑门类",
			"点击左侧任意产业卡片，查看全国统一工艺、各州资源上限与按州盈利情况。"
		))
		return

	var sspec: Dictionary = Data.BUILDINGS[selected_bid]
	right_v.add_child(UIComponents.make_section_header(vtheme, "%s · 全国统一工艺与选州" % str(sspec.get("name", selected_bid))))

	var pm_row := HBoxContainer.new()
	pm_row.add_theme_constant_override("separation", 3)
	right_v.add_child(pm_row)
	for pm_id_v in ["basic", "steam", "electric", "assembly"]:
		var pm_id: String = str(pm_id_v)
		var spm: Dictionary = Data.sector_pm_info(selected_bid, pm_id)
		var req_t: String = str(spm.get("tech", Data.PRODUCTION_METHODS.get(pm_id, {}).get("tech", "")))
		if req_t != "" and not (req_t in sim.completed_tech):
			continue
		var pmb := Button.new()
		pmb.text = str(spm.get("name", pm_id))
		pmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pmb.theme_type_variation = "CompactPillButton"
		pmb.custom_minimum_size = Vector2(0.0, 24.0)
		pmb.add_theme_font_size_override("font_size", 10)
		TooltipBinder.bind_custom(pmb, ui_root.tooltip_overlay, "全国改装 → %s" % str(spm.get("name", pm_id)), "将全国在役%s列入「改装」队列（产出×%.2f · 投入×%.2f）。%s" % [str(sspec.get("name", selected_bid)), float(spm.get("out_mult", 1.0)), float(spm.get("in_mult", 1.0)), str(spm.get("desc", ""))])
		var cap_pm: String = pm_id
		pmb.pressed.connect(func():
			main_ref.batch_set_method(selected_bid, cap_pm)
			open(false)
		)
		pm_row.add_child(pmb)

	var lens_b := Button.new()
	lens_b.text = "◎ 启动「生产透镜」在地图直接建造"
	lens_b.theme_type_variation = "PrimaryButton"
	lens_b.custom_minimum_size = Vector2(0.0, 32.0)
	lens_b.pressed.connect(func():
		if ui_root.bottom_lens != null:
			ui_root.bottom_lens.arm_build_tool(selected_bid)
	)
	right_v.add_child(lens_b)

	var st_ctrl := HBoxContainer.new()
	st_ctrl.add_theme_constant_override("separation", 4)
	right_v.add_child(st_ctrl)
	var sort_lbl := Label.new()
	sort_lbl.text = "选州排序:"
	sort_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	sort_lbl.add_theme_font_size_override("font_size", 11)
	st_ctrl.add_child(sort_lbl)
	for s_pair in [["rec", "推荐"], ["lv", "已建等级"], ["prof", "周盈利"], ["pop", "人口"]]:
		var sk: String = str(s_pair[0])
		var sact: bool = (state_sort == sk)
		var sb := Button.new()
		sb.text = str(s_pair[1])
		sb.theme_type_variation = "CompactPillActive" if sact else "CompactPillButton"
		sb.custom_minimum_size = Vector2(54.0, 22.0)
		sb.add_theme_font_size_override("font_size", 10)
		var cap_sk: String = sk
		sb.pressed.connect(func():
			state_sort = cap_sk
			open(false)
		)
		st_ctrl.add_child(sb)
	var sp_st := Control.new()
	sp_st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_ctrl.add_child(sp_st)
	var ob_b := Button.new()
	ob_b.text = "仅看已建"
	ob_b.theme_type_variation = "CompactPillActive" if only_built_states else "CompactPillButton"
	ob_b.custom_minimum_size = Vector2(64.0, 22.0)
	ob_b.add_theme_font_size_override("font_size", 10)
	ob_b.pressed.connect(func():
		only_built_states = not only_built_states
		open(false)
	)
	st_ctrl.add_child(ob_b)

	var sc_r := UIComponents.make_smooth_scroll()
	right_v.add_child(sc_r)
	var vb_r := VBoxContainer.new()
	vb_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb_r.add_theme_constant_override("separation", 3)
	sc_r.add_child(vb_r)

	var dep_key: String = sim.deposit_key_for_building(selected_bid) if sim.has_method("deposit_key_for_building") else ""
	var is_arable: bool = selected_bid in Data.ARABLE_BUILDINGS
	var states: Array = []
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		var aff: bool = Data.has_resource_affinity(str(rmeta.get("resource", "")), selected_bid)
		var lv: int = int(sim.buildings.get(rid, {}).get(selected_bid, 0))
		if only_built_states and lv <= 0:
			continue
		var qv: int = int(sim.queued_building_count(rid, selected_bid))
		var prof_s: float = float(sim.building_profits.get(rid, {}).get(selected_bid, 0.0))
		var pop_s: float = float(sim.region_pops.get(rid, {}).get("pop_m", rmeta.get("population", 0.2)))
		var cap_full := false
		var cap_str := ""
		if dep_key != "":
			var dcap: int = int(sim.effective_deposit_cap(rid, dep_key))
			var dused: int = int(sim.used_deposit_levels(rid, dep_key))
			cap_str = "%s %d/%d" % [sim.deposit_display_name(dep_key), dused, dcap]
			cap_full = (dcap <= 0 or dused >= dcap)
		elif is_arable:
			var suit_err: String = Data.crop_suitability_error(rmeta, selected_bid, lv)
			if suit_err != "" and lv == 0:
				continue
			var acap: int = int(rmeta.get("arable_land", 25))
			var aused: int = int(sim.used_arable_levels(rid))
			cap_str = "耕地 %d/%d · %s" % [aused, acap, Data.region_climate_label(rmeta)]
			cap_full = (aused >= acap)
		if dep_key != "" and int(sim.effective_deposit_cap(rid, dep_key)) <= 0 and lv == 0:
			continue
		states.append({"rid": rid, "name": str(rmeta.get("name", rid)), "aff": aff, "lv": lv, "q": qv, "prof": prof_s, "pop": pop_s, "cap_str": cap_str, "full": cap_full})

	if states.is_empty():
		vb_r.add_child(UIComponents.make_empty_state(
			vtheme, "farm" if is_arable else "mine",
			"当前筛选条件下无可选州域",
			"本国暂无适宜建设「%s」的州域，或可取消「仅看已建」过滤。" % str(sspec.get("name", selected_bid)),
			"显示所有可建州" if only_built_states else "",
			func():
				only_built_states = false
				open(false)
		))
		return

	states.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match state_sort:
			"lv":
				if int(a.lv) != int(b.lv):
					return int(a.lv) > int(b.lv)
			"prof":
				if absf(float(a.prof) - float(b.prof)) > 0.1:
					return float(a.prof) > float(b.prof)
			"pop":
				if absf(float(a.pop) - float(b.pop)) > 0.01:
					return float(a.pop) > float(b.pop)
			_:
				if bool(a.full) != bool(b.full):
					return not bool(a.full)
				if bool(a.aff) != bool(b.aff):
					return bool(a.aff)
		return int(a.lv) > int(b.lv)
	)

	for i in range(states.size()):
		var st: Dictionary = states[i]
		var rid: String = str(st.rid)
		var rpnl := PanelContainer.new()
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, bool(st.aff)))
		vb_r.add_child(rpnl)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		rpnl.add_child(hb)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 1)
		hb.add_child(info_v)

		var cap_r: String = rid
		var nm_b := Button.new()
		nm_b.text = str(st.name) + (" ★+25%" if bool(st.aff) else "")
		nm_b.theme_type_variation = "GhostButton"
		nm_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nm_b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if bool(st.aff) else Vic3Theme.TEXT_TITLE)
		nm_b.add_theme_font_size_override("font_size", 11)
		nm_b.pressed.connect(func(): ui_root.open_state_panel(cap_r, true))
		info_v.add_child(nm_b)

		var sub_s: String = "Lv.%d%s" % [int(st.lv), (" +%d" % int(st.q)) if int(st.q) > 0 else ""]
		if str(st.cap_str) != "":
			sub_s += " · " + str(st.cap_str)
		if int(st.lv) > 0:
			sub_s += " · " + Vic3Theme.money(float(st.prof), true)
		var sl := Label.new()
		sl.text = sub_s
		sl.add_theme_color_override("font_color", Vic3Theme.RED if bool(st.full) else Vic3Theme.TEXT_MUTED)
		sl.add_theme_font_size_override("font_size", 10)
		info_v.add_child(sl)

		if int(st.lv) > 0 and not bool(sspec.get("monument", false)):
			var r_sub_chk: Dictionary = sim.can_subsidize_building(rid, selected_bid)
			var r_sub_on: bool = sim.is_building_subsidized(rid, selected_bid)
			var r_sub_ok: bool = bool(r_sub_chk.get("ok", false))
			var s_sub_b := Button.new()
			s_sub_b.name = "StateSubBtn_" + rid
			s_sub_b.text = "£"
			s_sub_b.theme_type_variation = "CompactPillActive" if r_sub_on else "CompactPillButton"
			s_sub_b.custom_minimum_size = Vector2(24.0, 24.0)
			s_sub_b.disabled = not (r_sub_ok or r_sub_on)
			TooltipBinder.bind_custom(s_sub_b, ui_root.tooltip_overlay, "财政补贴中" if r_sub_on else "开启州财政补贴", "由国库兜底亏损维持开工率。" if (r_sub_on or r_sub_ok) else str(r_sub_chk.get("reason", "")))
			s_sub_b.pressed.connect(func():
				main_ref.modal_toggle_subsidy(cap_r, selected_bid)
				open(false)
			)
			hb.add_child(s_sub_b)

		var add_b := Button.new()
		add_b.text = "满" if bool(st.full) else "+1"
		add_b.theme_type_variation = "CompactPillButton"
		add_b.custom_minimum_size = Vector2(36.0, 24.0)
		add_b.disabled = bool(st.full)
		add_b.pressed.connect(func():
			main_ref.build_in_region(cap_r, selected_bid)
			open(false)
		)
		hb.add_child(add_b)


func _open_state_expansion_sub(bid: String) -> void:
	selected_bid = bid
	if active_tab in ["queue", "foreign_queue", "ships"]:
		var bspec: Dictionary = Data.BUILDINGS.get(bid, {})
		if _building_matches_sector(bid, bspec, "rural"):
			active_tab = "rural"
		elif _building_matches_sector(bid, bspec, "civic"):
			active_tab = "civic"
		else:
			active_tab = "industry"
	open(false)

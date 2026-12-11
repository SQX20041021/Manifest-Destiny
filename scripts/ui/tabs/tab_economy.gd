extends RefCounted
## Economy drawer tabs: National Construction Queue + Buildings, and Global Market + Tariff Policy.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")


static func _building_cap(sim, rid: String, rmeta: Dictionary, bid: String) -> Dictionary:
	var dep_key: String = sim.deposit_key_for_building(bid)
	if dep_key != "":
		var dep_cap: int = sim.effective_deposit_cap(rid, dep_key)
		var dep_used: int = sim.used_deposit_levels(rid, dep_key)
		return {
			"has_cap": true,
			"used": dep_used,
			"max": dep_cap,
			"full": dep_cap <= 0 or dep_used >= dep_cap,
			"reason": "该州无此矿脉" if dep_cap <= 0 else ("%s储量已满(%d/%d)" % [sim.deposit_display_name(dep_key), dep_used, dep_cap]),
		}
	if bid in Data.ARABLE_BUILDINGS:
		var arable_cap: int = int(rmeta.get("arable_land", 25))
		var arable_used: int = sim.used_arable_levels(rid)
		return {
			"has_cap": true,
			"used": arable_used,
			"max": arable_cap,
			"full": arable_used >= arable_cap,
			"reason": "耕地已满(%d/%d)" % [arable_used, arable_cap],
		}
	return {"has_cap": false, "used": 0, "max": 0, "full": false, "reason": ""}


static func _good_has_producer(gid: String) -> bool:
	for bid in Data.BUILDINGS:
		var out_d: Dictionary = Data.BUILDINGS[bid].get("out", {})
		if out_d.has(gid):
			return true
	return false


static func draw_construction(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var atlas = main.atlas
	var rid := TabHelpers.target_region_id(sim, atlas)
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var cap_id: String = sim.capital_region()

	var gov_pct := int(round(sim.construction_gov_cp / maxf(sim.construction_points, 1.0) * 100.0))
	var priv_pct := 100 - gov_pct
	var eff_pct: int = int(round(clampf(float(sim.construction_efficiency), 0.35, 1.0) * 100.0))
	var eff_col: Color = UITheme.GREEN if eff_pct >= 95 else (UITheme.BRASS_BRIGHT if eff_pct >= 70 else UITheme.RED)
	var pool_v: float = float(sim.get("investment_pool") if sim.get("investment_pool") != null else 0.0)

	var views := [
		{"id": "state", "lbl": "本州建造", "action": "set_build_view", "args": ["state"], "icon": "factory", "tip": "管理当前选中州的全部可建产业与生产方式"},
		{"id": "macro", "lbl": "按建筑选州", "action": "set_build_view", "args": ["macro"], "icon": "hammer", "tip": "维多利亚3式宏观建造器：先选建筑，再按天赐资源与容量选州"},
		{"id": "national", "lbl": "全国产业", "action": "set_build_view", "args": ["national"], "icon": "gear", "tip": "汇总全国在役产业并一键统一切换全国生产方式"},
	]
	var r_acts: Array = []
	if rid != cap_id:
		r_acts.append({"lbl": "回首府", "action": "focus_selected_region", "args": [cap_id], "tip": "切换回国家首府州", "w": 74.0})
	r_acts.append({"lbl": "%s · 州详情 ▸" % theme.ellipsis(str(rmeta.get("name", rid)), 92.0, 11, "body"), "action": "inspect_state", "args": [rid], "tip": "打开该州建筑网格 / 人口 / 地方市场详情", "style": "default", "w": 164.0})

	var kpis := [
		{"label": "全国建造力", "value": "%.0f 点" % sim.construction_points, "color": UITheme.BRASS_BRIGHT, "icon": "factory", "tip": "每周可投入施工的总建造点数"},
		{"label": "单项周上限", "value": "%.0f /周" % sim.max_project_weekly_cp(), "color": UITheme.BRIGHT, "icon": "clockwork", "tip": "单个施工项目每周最大进度上限"},
		{"label": "官办 / 私资轨道", "value": "%d%% / %d%%" % [gov_pct, priv_pct], "color": UITheme.TEXT, "icon": "scales", "tip": "经济法案决定的官办与私营建造配额"},
		{"label": "建材供需效率", "value": "%d%%" % eff_pct, "color": eff_col, "icon": "hammer", "bar": float(eff_pct) / 100.0, "tip": "木材/铁/钢/工具等建材供需决定的施工效率"},
		{"label": "私人投资池", "value": UITheme.money(pool_v), "color": UITheme.BLUE, "icon": "coin", "tip": "资本家与庄园主积累的私营再投资基金"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "国家建设与产业扩张", "factory", views, main.build_view, kpis, r_acts, true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	# ── Right Column: Persistent Victoria 3 Construction Queue Sidebar ──
	_draw_construction_queue_sidebar(main, prim, theme, sim, sr)

	# ── Main Workspace ──
	if main.build_view == "macro":
		_draw_construction_macro(main, prim, theme, sim, body)
		return
	if main.build_view == "national":
		_draw_construction_national(main, prim, theme, sim, body)
		return

	# Category filter underline tabs (horizontal stride 82 preserves set_filter glide test)
	var cats := ["全部", "工业", "农业", "基建", "奇观", "在役"]
	var tab_y := body.position.y
	for i in range(cats.size()):
		var tr := Rect2(body.position.x + float(i) * 82.0, tab_y, 78.0, 26.0)
		prim.tab_item(tr, cats[i], main.build_filter == cats[i], "set_filter", [cats[i]], "按产业类型筛选本州建筑")
	if body.size.x >= 590.0:
		var access_pct := int(round(float(sim.market_access.get(rid, 1.0)) * 100.0))
		var sh_hint := "%s · 通达 %d%% · Shift+点击排建5级" % [str(rmeta.get("name", rid)), access_pct]
		var sh_w := theme.measure(sh_hint, 11, "body")
		if body.position.x + 6.0 * 82.0 + sh_w + 12.0 <= body.end.x:
			prim.text(sh_hint, Vector2(body.end.x - sh_w - 4.0, tab_y + 17.0), 11, UITheme.BRASS_BRIGHT)
	prim.host.draw_line(Vector2(body.position.x, tab_y + 26.0), Vector2(body.end.x, tab_y + 26.0), UITheme.LINE, 1.0)

	# Smart filter: hide impossible zero-deposit / wrong-unique-state buildings
	var bldgs: Dictionary = sim.buildings.get(rid, {})
	var privs: Dictionary = sim.private_levels.get(rid, {})
	var methods: Dictionary = sim.production_methods.get(rid, {})
	var filtered: Array[String] = []
	for bid in Data.BUILDINGS:
		var spec: Dictionary = Data.BUILDINGS[bid]
		var lvl := int(bldgs.get(bid, 0))
		var queued := int(sim.queued_building_count(rid, bid))
		var req_tech_f: String = str(spec.get("tech", ""))
		if req_tech_f != "" and not sim.completed_tech.has(req_tech_f) and lvl == 0 and queued == 0:
			continue
		if str(bid) == "monument_canal" and lvl == 0 and queued == 0:
			continue
		# 奇观：不满足国家 / 历史地区 / 科技要求时直接隐藏，不占列表位置。
		if not Data.wonder_eligible(sim, str(bid), spec, lvl, queued):
			continue
		var ustate: String = str(spec.get("unique_state", ""))
		if ustate != "" and ustate != rid and lvl == 0 and queued == 0:
			continue
		var cap_st: Dictionary = _building_cap(sim, rid, rmeta, bid)
		if bool(cap_st.has_cap) and int(cap_st.max) <= 0 and lvl == 0 and queued == 0:
			continue
		if main.build_filter == "在役":
			if lvl <= 0 and queued <= 0:
				continue
		elif main.build_filter != "全部" and str(spec.group) != main.build_filter:
			continue
		filtered.append(bid)

	var res_name: String = str(rmeta.get("resource", ""))
	filtered.sort_custom(func(a: String, b: String) -> bool:
		var la := int(bldgs.get(a, 0))
		var lb := int(bldgs.get(b, 0))
		var qa := int(sim.queued_building_count(rid, a))
		var qb := int(sim.queued_building_count(rid, b))
		var act_a := 1 if (la > 0 or qa > 0) else 0
		var act_b := 1 if (lb > 0 or qb > 0) else 0
		if act_a != act_b:
			return act_a > act_b
		if la != lb:
			return la > lb
		var t_a: String = str(Data.BUILDINGS[a].get("tech", ""))
		var t_b: String = str(Data.BUILDINGS[b].get("tech", ""))
		var un_a := 1 if (t_a == "" or sim.completed_tech.has(t_a)) else 0
		var un_b := 1 if (t_b == "" or sim.completed_tech.has(t_b)) else 0
		if un_a != un_b:
			return un_a > un_b
		var af_a := 1 if Data.has_resource_affinity(res_name, a) else 0
		var af_b := 1 if Data.has_resource_affinity(res_name, b) else 0
		if af_a != af_b:
			return af_a > af_b
		return a < b
	)

	var list_y := tab_y + 34.0
	var pager_h := 22.0
	var cols := 3 if body.size.x >= 960.0 else (2 if body.size.x >= 680.0 else 1)
	var col_gap := 10.0
	var cw := (body.size.x - col_gap * float(cols - 1)) / float(cols)
	var card_h := 122.0 if body.size.y >= 560.0 else 104.0
	var stride := card_h + 8.0
	var rows_per := clampi(int((body.end.y - pager_h - list_y + 8.0) / stride), 2, 6)
	var total_rows := maxi(1, ceili(float(filtered.size()) / float(cols)))
	var start_row := clampi(main.build_page, 0, maxi(0, total_rows - rows_per))

	if filtered.is_empty():
		prim.text("当前筛选下本州暂无符合条件的产业。", Vector2(body.position.x + 12.0, list_y + 24.0), 13, UITheme.MUTED)
	else:
		for i in range(start_row * cols, mini((start_row + rows_per) * cols, filtered.size())):
			var li := i - start_row * cols
			var col := li % cols
			var row := int(li / cols)
			var card := Rect2(body.position.x + float(col) * (cw + col_gap), list_y + float(row) * stride, cw, card_h)
			if card.end.y > body.end.y - pager_h + 1.0:
				break
			var bid: String = filtered[i]
			var spec: Dictionary = Data.BUILDINGS[bid]
			var lvl := int(bldgs.get(bid, 0))
			var plvl := int(privs.get(bid, 0))
			var queued := int(sim.queued_building_count(rid, bid))
			var locked_tech: String = str(spec.get("tech", ""))
			var is_locked: bool = locked_tech != "" and not sim.completed_tech.has(locked_tech)
			var method: String = str(methods.get(bid, "basic"))
			var res_aff: bool = Data.has_resource_affinity(res_name, bid)
			var cap_st: Dictionary = _building_cap(sim, rid, rmeta, bid)
			var cap_full: bool = bool(cap_st.full)
			var pen_v: float = float(sim.building_shortage_penalties.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
			var prof_v: float = float(sim.building_profits.get(rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
			var eff_v: float = float(sim.building_efficiencies.get(rid, {}).get(bid, 1.0)) if lvl > 0 else 0.0
			var card_bcol := UITheme.RED if pen_v >= 0.25 else (UITheme.AMBER if pen_v >= 0.08 else (UITheme.BRASS if lvl > 0 else UITheme.LINE))
			prim.glass_card(card, card_bcol, lvl > 0)

			# Left Victoria 3 Building Oil-Painting Plate + Level Badge + Efficiency Fill Bar
			var art_s := 52.0 if card_h >= 115.0 else 42.0
			var art_box := Rect2(card.position.x + 8.0, card.position.y + 8.0, art_s, art_s)
			var btex: Texture2D = theme.building_texture(bid, str(spec.get("group", "")))
			if btex != null:
				prim.host.draw_texture_rect(btex, art_box, false, Color(0.42, 0.45, 0.48, 0.72) if is_locked else (Color.WHITE if lvl > 0 else Color(0.84, 0.86, 0.88, 0.92)))
			else:
				prim.panel(art_box, UITheme.INSET, UITheme.LINE)
				theme.icon(prim.host, spec.get("icon", "factory"), art_box.get_center(), 0.64, UITheme.MUTED if is_locked else UITheme.BRASS_BRIGHT)
			prim.host.draw_rect(art_box, UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.LINE, false, 1.3)
			var ldg := Rect2(art_box.end.x - 26.0, art_box.end.y - 15.0, 25.0, 14.0)
			prim.host.draw_rect(ldg, Color(0.05, 0.07, 0.08, 0.94))
			prim.host.draw_rect(ldg, UITheme.BRASS if lvl > 0 else UITheme.LINE, false, 0.9)
			prim.center_text("×%d" % lvl if lvl > 0 else "0", ldg, 10, UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.MUTED, "numbers")
			var eff_bar_col := UITheme.RED if pen_v >= 0.25 else (UITheme.AMBER if pen_v >= 0.08 else UITheme.GREEN)
			prim.bar(Rect2(art_box.position.x, art_box.end.y + 3.0, art_s, 3.5), clampf(eff_v, 0.0, 1.0) if lvl > 0 else 0.0, eff_bar_col)

			# Right of art: Title + Status + Victoria 3 Stepper [- lvl + cost]
			var tx := art_box.end.x + 8.0
			var rw_in := card.end.x - tx - 8.0
			var title_str := "%s%s" % [spec.name, " (+%d)" % queued if queued > 0 else ""]
			prim.text(theme.ellipsis(title_str, rw_in, 14, "display"), Vector2(tx, card.position.y + 20.0), 14, UITheme.BRIGHT if not is_locked else UITheme.MUTED, "display", true)
			var cap_txt := " · 容%d/%d" % [int(cap_st.used), int(cap_st.max)] if bool(cap_st.has_cap) else ""
			var aff_txt := " · ✦+25%" if res_aff else ""
			var meta_str := ""
			var meta_col := UITheme.GREEN if res_aff else UITheme.MUTED
			if lvl > 0:
				var pen_s := " · ⚠-%d%%" % int(round(pen_v * 100.0)) if pen_v >= 0.08 else ""
				meta_str = "官%d/私%d · 利 %s%s%s" % [maxi(0, lvl - plvl), plvl, UITheme.money(prof_v, true), pen_s, cap_txt]
				meta_col = UITheme.RED if (pen_v >= 0.25 or prof_v < -5.0) else (UITheme.AMBER if pen_v >= 0.08 else (UITheme.GREEN if prof_v > 0.0 else UITheme.TEXT))
			else:
				meta_str = "%s · 岗位%d%s%s" % [spec.group, int(spec.get("jobs", 0)), cap_txt, aff_txt]
			prim.text(theme.ellipsis(meta_str, rw_in, 11, "body"), Vector2(tx, card.position.y + 36.0), 11, meta_col)

			# Stepper row right below status (aligned cleanly with art_box bottom)
			var step_y := card.position.y + (42.0 if card_h >= 115.0 else 39.0)
			var step_h := 22.0 if card_h >= 115.0 else 20.0
			var dem_w := 24.0 if (lvl > 0 or queued > 0) else 0.0
			if lvl > 0 or queued > 0:
				prim.button(Rect2(tx, step_y, dem_w, step_h), "－", false, "demolish_in_region", [rid, bid], "拆除 1 级或撤回 1 项施工排期", "", 12, "danger")
			var bx := tx + (dem_w + 4.0 if dem_w > 0.0 else 0.0)
			var bw := card.end.x - bx - 8.0
			if is_locked:
				var tname: String = str(Data.TECHS.get(locked_tech, {}).get("name", locked_tech))
				var lbox := Rect2(bx, step_y, bw, step_h)
				prim.panel(lbox, UITheme.INSET, UITheme.LINE)
				prim.center_text("需: " + tname, lbox, 10, UITheme.MUTED)
			elif cap_full:
				var fbox := Rect2(bx, step_y, bw, step_h)
				prim.panel(fbox, UITheme.INSET, UITheme.LINE)
				prim.center_text("已达上限", fbox, 10, UITheme.MUTED)
			else:
				prim.button(Rect2(bx, step_y, bw, step_h), "＋ 扩建 (%s)" % UITheme.money(spec.cost), false, "build", [bid], "新建 1 级（按住 Shift 一次排建 5 级）· %.0f 建造点 · 约 %d 周" % [Data.building_cp_cost(bid), sim.building_build_weeks(bid)], "", 11, "primary")

			# Middle Visual Oil-Painting Commodity I/O Strip
			var io_rect := Rect2(card.position.x + 8.0, art_box.end.y + 9.0, card.size.x - 16.0, 20.0)
			prim.host.draw_rect(io_rect, Color(0.08, 0.10, 0.11, 0.60))
			# I/O 走现行生产方式（此前永远显示基础 PM 的数值）。
			TabHelpers.draw_goods_io_strip(prim, Rect2(io_rect.position.x + 4.0, io_rect.position.y, io_rect.size.x - 8.0, io_rect.size.y), sim._method_output(rid, bid), sim._method_inputs(rid, bid))

			# Bottom row: Unlocked / Active Victoria 3 PM Medallions + Privatize pill (when available)
			var pm_defs := [
				{"id": "basic", "lbl": "手工"},
				{"id": "steam", "lbl": "蒸汽"},
				{"id": "electric", "lbl": "电力"},
				{"id": "assembly", "lbl": "流水"},
			]
			var pm_s := 24.0 if card_h >= 115.0 else 21.0
			var bot_y := card.end.y - pm_s - 5.0
			var pmi_vis := 0
			for pmd in pm_defs:
				var spm: Dictionary = Data.sector_pm_info(bid, pmd.id)
				var req_tech: String = str(spm.get("tech", Data.PRODUCTION_METHODS.get(pmd.id, {}).get("tech", "")))
				var pm_unlocked: bool = req_tech == "" or sim.completed_tech.has(req_tech)
				var is_pm_active: bool = (method == pmd.id)
				if not pm_unlocked and not is_pm_active:
					continue
				var tip := "生产方式: %s — %s" % [spm.get("name", pmd.id), spm.get("desc", "")]
				var pm_r := Rect2(card.position.x + 8.0 + float(pmi_vis) * (pm_s + 4.0), bot_y, pm_s, pm_s)
				prim.button(pm_r, "", is_pm_active, "set_method", [bid, pmd.id], tip, "", 10, "default" if is_pm_active else "secondary")
				theme.draw_pm_symbol(prim.host, pmd.id, pm_r.get_center(), pm_s * 0.34, UITheme.BRASS_BRIGHT if is_pm_active else UITheme.TEXT)
				pmi_vis += 1

			var priv_x := card.position.x + 8.0 + float(maxi(1, pmi_vis)) * (pm_s + 4.0) + 4.0
			var priv_w := maxf(60.0, card.end.x - priv_x - 8.0)
			var priv_rect := Rect2(priv_x, bot_y, priv_w, pm_s)
			var state_owned := lvl - plvl
			if state_owned > 0:
				prim.button(priv_rect, "私有化 (%d)" % state_owned, false, "privatize", [bid], "出售 1 级国有产权回笼 %s" % UITheme.money(spec.cost * 0.5), "", 11, "secondary")
			else:
				var pm_zh := {"basic": "手工", "steam": "蒸汽", "electric": "电力", "assembly": "流水"}
				var cur_pm_lbl: String = str(pm_zh.get(method, "手工"))
				var lw_pm := theme.measure(cur_pm_lbl, 10, "body")
				prim.text(cur_pm_lbl, Vector2(card.end.x - lw_pm - 10.0, bot_y + pm_s * 0.5 + 4.0), 10, UITheme.MUTED)

	main.build_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, body.end.y - pager_h, body.size.x, pager_h), start_row, rows_per, total_rows, "set_build_page", list_y, filtered.size(), cols)


# Right Column across all Construction modes: Persistent Victoria 3 Construction Queue Sidebar
static func _draw_construction_queue_sidebar(main, prim: UIPrimitives, theme: UITheme, sim, sr: Rect2) -> void:
	var qy := TabHelpers.section_header(prim, sr, "公私联合施工队列 (%d)" % sim.queue.size())
	var gov_cnt := 0
	var priv_cnt := 0
	for qi_all in sim.queue:
		if bool(qi_all.get("private", false)):
			priv_cnt += 1
		else:
			gov_cnt += 1

	var pause_lbl := "恢复官办建造队列" if sim.gov_construction_paused else "暂停官办建造队列"
	var pause_style := "primary" if sim.gov_construction_paused else "secondary"
	prim.button(Rect2(sr.position.x, qy, sr.size.x, 28.0), pause_lbl, sim.gov_construction_paused, "toggle_gov_construction", [], "暂停或恢复政府建造轨道，保留私营投资建造与现存排期", "", 11, pause_style)
	qy += 34.0

	var q_tabs := [
		{"id": "all", "lbl": "全部(%d)" % sim.queue.size()},
		{"id": "gov", "lbl": "官办(%d)" % gov_cnt},
		{"id": "private", "lbl": "私资(%d)" % priv_cnt},
	]
	var qtw := (sr.size.x - 8.0) / 3.0
	for qti in range(q_tabs.size()):
		var qt: Dictionary = q_tabs[qti]
		var qtid: String = str(qt.id)
		var is_qf: bool = (main.build_queue_filter == qtid)
		prim.button(Rect2(sr.position.x + float(qti) * (qtw + 4.0), qy, qtw, 24.0), str(qt.lbl), is_qf, "set_build_queue_filter", [qtid], "筛选施工轨道队列", "", 11, "default" if is_qf else "secondary")
	qy += 30.0

	var q_indices: Array[int] = []
	for qi in range(sim.queue.size()):
		var is_p := bool(sim.queue[qi].get("private", false))
		if main.build_queue_filter == "gov" and is_p:
			continue
		if main.build_queue_filter == "private" and not is_p:
			continue
		q_indices.append(qi)

	var pager_h := 22.0
	if q_indices.is_empty():
		var ebox := Rect2(sr.position.x, qy, sr.size.x, 82.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		var empty_msg := "当前施工队列空闲\n点击左侧产业即可加入施工排期" if sim.queue.is_empty() else "当前筛选分类下暂无项目"
		prim.center_text(empty_msg, ebox, 12, UITheme.MUTED)
		main.build_queue_page = 0
		return

	var card_h := 60.0
	var stride := 65.0
	var q_per_page := clampi(int((sr.end.y - pager_h - qy + 5.0) / stride), 2, 12)
	var q_total_rows := q_indices.size()
	var q_start_row := clampi(main.build_queue_page, 0, maxi(0, q_total_rows - q_per_page))
	for idx_k in range(q_start_row, mini(q_start_row + q_per_page, q_indices.size())):
		if qy + card_h > sr.end.y - pager_h + 1.0:
			break
		var qi: int = q_indices[idx_k]
		var q: Dictionary = sim.queue[qi]
		var is_priv := bool(q.get("private", false))
		var is_refit := str(q.get("kind", "build")) == "refit"
		var qbid: String = str(q.building)
		var qspec: Dictionary = Data.BUILDINGS.get(qbid, {})
		var qname: String = str(qspec.get("name", qbid))
		var tpm_nm: String = str(Data.sector_pm_info(qbid, str(q.get("target_pm", ""))).get("name", q.get("target_pm", ""))) if is_refit else ""
		var tag := "改装" if is_refit else ("私资" if is_priv else ("官·停" if sim.gov_construction_paused else "官办"))
		var bar_col: Color = UITheme.MUTED if (not is_priv and sim.gov_construction_paused) else (UITheme.AMBER if is_refit else (UITheme.BLUE if is_priv else UITheme.BRASS_BRIGHT))
		var qcard := Rect2(sr.position.x, qy, sr.size.x, card_h)
		prim.glass_card(qcard, bar_col if not is_priv else UITheme.BLUE, not is_priv)

		# Left 40x40 Building Oil-Painting Plate inside queue card
		var qart := Rect2(qcard.position.x + 8.0, qcard.position.y + 10.0, 40.0, 40.0)
		var qbtex: Texture2D = theme.building_texture(qbid, str(qspec.get("group", "")))
		if qbtex != null:
			prim.host.draw_texture_rect(qbtex, qart, false, Color.WHITE)
		else:
			prim.panel(qart, UITheme.INSET, UITheme.LINE)
		prim.host.draw_rect(qart, bar_col, false, 1.1)

		var qtx := qart.end.x + 8.0
		var qtw_txt := qcard.end.x - qtx - 8.0
		var q_title := ("[%s] %s→%s · %s" % [tag, qname, tpm_nm, str(q.region_name)]) if is_refit else ("[%s] %s · %s" % [tag, qname, str(q.region_name)])
		prim.text(theme.ellipsis(q_title, qtw_txt, 12, "display"), Vector2(qtx, qcard.position.y + 18.0), 12, UITheme.BRIGHT, "display")
		var q_cp_cost: float = float(q.get("cp_cost", Data.building_cp_cost(qbid)))
		var q_cp_done: float = float(q.get("cp_done", (float(q.progress) / maxf(float(q.weeks), 1.0)) * q_cp_cost))
		var q_frac: float = clampf(q_cp_done / maxf(1.0, q_cp_cost), 0.0, 1.0)
		prim.bar(Rect2(qtx, qcard.position.y + 24.0, qtw_txt, 6.0), q_frac, bar_col)
		prim.text("%.0f/%.0f 点" % [q_cp_done, q_cp_cost], Vector2(qtx, qcard.position.y + 49.0), 11, UITheme.MUTED, "numbers")
		var bx0 := qcard.end.x - 98.0
		var by0 := qcard.end.y - 24.0
		prim.button(Rect2(bx0, by0, 22.0, 20.0), "↑", false, "move_build", [qi, -1], "提高优先级", "", 11, "secondary")
		prim.button(Rect2(bx0 + 25.0, by0, 22.0, 20.0), "↓", false, "move_build", [qi, 1], "降低优先级", "", 11, "secondary")
		prim.button(Rect2(bx0 + 50.0, by0, 42.0, 20.0), "取消", false, "cancel_build", [qi], "取消施工并退回80%余款", "", 10, "danger")
		qy += stride
	main.build_queue_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - pager_h, sr.size.x, pager_h), q_start_row, q_per_page, q_total_rows, "set_build_queue_page", sr.position.y + 94.0, q_indices.size(), 1)


static func _has_eligible_state(sim, bid: String) -> bool:
	var sp: Dictionary = Data.BUILDINGS.get(bid, {})
	if not Data.wonder_eligible(sim, bid, sp):
		return false
	var ustate: String = str(sp.get("unique_state", ""))
	for rid_k in sim.owners:
		if str(sim.owners[rid_k]) != sim.player:
			continue
		var rid: String = str(rid_k)
		if ustate != "" and ustate != rid:
			continue
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		var cap_st: Dictionary = _building_cap(sim, rid, rm, bid)
		if bool(cap_st.has_cap) and int(cap_st.max) <= 0:
			continue
		return true
	return false


# Victoria 3 Production Lens Macrobuilder: pick category & building -> ranked eligible states -> 1-click build!
static func _draw_construction_macro(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	# Horizontal Category Filter Strip across top of Macrobuilder
	var cat_y := area.position.y
	var m_cats := ["工业", "农业", "基建", "奇观"]
	for ci in range(m_cats.size()):
		var mc: String = m_cats[ci]
		prim.button(Rect2(area.position.x + float(ci) * 86.0, cat_y, 80.0, 24.0), mc, main.macro_cat == mc, "set_macro_cat", [mc], "筛选" + mc + "建筑", "", 11, "default" if main.macro_cat == mc else "secondary")

	# Collect unlocked buildings in selected category that have >= 1 eligible state
	var cat_bids: Array[String] = []
	for bid in Data.BUILDINGS:
		var sp: Dictionary = Data.BUILDINGS[bid]
		if str(sp.get("group", "")) != main.macro_cat:
			continue
		if str(bid) == "monument_canal":
			continue
		if not Data.wonder_eligible(sim, str(bid), sp):
			continue
		var req_t_b: String = str(sp.get("tech", ""))
		if req_t_b != "" and not sim.completed_tech.has(req_t_b):
			continue
		if not _has_eligible_state(sim, str(bid)):
			continue
		cat_bids.append(str(bid))
	cat_bids.sort()
	if cat_bids.is_empty():
		var e_m := Rect2(area.position.x, cat_y + 34.0, area.size.x, 84.0)
		prim.panel(e_m, UITheme.INSET, UITheme.LINE)
		prim.center_text("「%s」门类下当前暂无已解锁且具备合适州域的可建产业" % main.macro_cat, e_m, 12, UITheme.MUTED)
		main.macro_state_page = 0
		return
	if not (main.macro_bid in cat_bids):
		main.macro_bid = cat_bids[0]

	# Compact building picker grid
	var py := cat_y + 30.0
	var cols := 8 if area.size.x >= 960.0 else (6 if area.size.x >= 720.0 else 5)
	var pgap := 4.0
	var pw := (area.size.x - pgap * float(cols - 1)) / float(cols)
	var ph := 28.0
	var max_show := mini(cat_bids.size(), cols * 4)
	if max_show < cat_bids.size() and main.macro_bid in cat_bids:
		var sel_idx := cat_bids.find(main.macro_bid)
		if sel_idx >= max_show:
			cat_bids.remove_at(sel_idx)
			cat_bids.insert(0, main.macro_bid)
	var rows_used := maxi(1, ceili(float(max_show) / float(cols)))
	for bi in range(max_show):
		var bid: String = cat_bids[bi]
		var sp: Dictionary = Data.BUILDINGS[bid]
		var col := bi % cols
		var row := int(bi / cols)
		var pr := Rect2(area.position.x + float(col) * (pw + pgap), py + float(row) * (ph + 3.0), pw, ph)
		var is_sel: bool = (main.macro_bid == bid)
		prim.button(pr, "", is_sel, "select_macro_bid", [bid], "%s · %s · %s" % [sp.name, UITheme.money(float(sp.cost)), _format_building_io(sp)], "", 11, "default" if is_sel else "secondary")
		var thumb := Rect2(pr.position.x + 3.0, pr.position.y + 3.0, 22.0, 22.0)
		var btex: Texture2D = theme.building_texture(bid, str(sp.get("group", "")))
		if btex != null:
			prim.host.draw_texture_rect(btex, thumb, false, Color.WHITE)
		else:
			theme.icon(prim.host, sp.get("icon", "factory"), thumb.get_center(), 0.34, UITheme.BRASS_BRIGHT)
		prim.text(theme.ellipsis(str(sp.name), pr.size.x - 30.0, 11, "body"), Vector2(pr.position.x + 28.0, pr.position.y + 18.0), 11, UITheme.BRIGHT if is_sel else UITheme.TEXT)

	# Selected Building Info Strip
	var strip_y := py + float(rows_used) * (ph + 3.0) + 5.0
	var sel_bid: String = main.macro_bid
	var sel_spec: Dictionary = Data.BUILDINGS.get(sel_bid, {})
	var strip := Rect2(area.position.x, strip_y, area.size.x, 44.0)
	prim.panel(strip, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.48))
	var st_art := Rect2(strip.position.x + 6.0, strip.position.y + 6.0, 32.0, 32.0)
	var stex: Texture2D = theme.building_texture(sel_bid, str(sel_spec.get("group", "")))
	if stex != null:
		prim.host.draw_texture_rect(stex, st_art, false, Color.WHITE)
	prim.text("%s · 造价 %s · 岗位 %d/级" % [str(sel_spec.get("name", sel_bid)), UITheme.money(float(sel_spec.get("cost", 0))), int(sel_spec.get("jobs", 0))], Vector2(st_art.end.x + 8.0, strip.position.y + 18.0), 14, UITheme.BRIGHT, "display", true)
	var lock_hint := "按住 Shift 点「＋建造」一次排建 5 级"
	var lhw := theme.measure(lock_hint, 11, "body")
	prim.text(lock_hint, Vector2(strip.end.x - lhw - 10.0, strip.position.y + 18.0), 11, UITheme.BRASS_BRIGHT)
	prim.text(theme.ellipsis(_format_building_io(sel_spec), strip.size.x - 54.0, 11, "body"), Vector2(st_art.end.x + 8.0, strip.position.y + 36.0), 11, UITheme.MUTED)

	# Collect and rank all eligible player states
	var ustate: String = str(sel_spec.get("unique_state", ""))
	var states: Array[Dictionary] = []
	for rid_k in sim.owners:
		if str(sim.owners[rid_k]) != sim.player:
			continue
		var rid: String = str(rid_k)
		if ustate != "" and ustate != rid:
			continue
		var rm: Dictionary = sim.regions_meta.get(rid, {})
		var cap_st: Dictionary = _building_cap(sim, rid, rm, sel_bid)
		if bool(cap_st.has_cap) and int(cap_st.max) <= 0:
			continue
		var lvl := int(sim.buildings.get(rid, {}).get(sel_bid, 0))
		var qd := int(sim.queued_building_count(rid, sel_bid))
		var aff: bool = Data.has_resource_affinity(str(rm.get("resource", "")), sel_bid)
		var access_v: float = float(sim.market_access.get(rid, 1.0))
		var labor_f: float = float(sim.region_labor_factor.get(rid, 1.0))
		var prof_v: float = float(sim.building_profits.get(rid, {}).get(sel_bid, 0.0)) if lvl > 0 else 0.0
		var score: float = (1000.0 if aff else 0.0) + (500.0 if not bool(cap_st.full) else -500.0) + access_v * 100.0 + float(lvl) * 35.0 + prof_v * 1.5 + float(rm.get("pop", 0)) * 0.0001 - (labor_f - 1.0) * 80.0
		states.append({
			"rid": rid, "meta": rm, "cap": cap_st, "lvl": lvl, "qd": qd,
			"aff": aff, "access": access_v, "labor": labor_f, "prof": prof_v, "score": score,
		})
	states.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.score) > float(b.score)
	)

	var list_y := strip.end.y + 8.0
	var pager_h := 22.0
	var scols := 2 if area.size.x >= 760.0 else 1
	var scw := (area.size.x - float(scols - 1) * 10.0) / float(scols)
	var row_h := 52.0
	var row_stride := 57.0
	var rows_per := clampi(int((area.end.y - pager_h - list_y + 5.0) / row_stride), 2, 12)
	var total_rows := maxi(1, ceili(float(states.size()) / float(scols)))
	var start_row := clampi(main.macro_state_page, 0, maxi(0, total_rows - rows_per))

	if states.is_empty():
		prim.text("本国目前没有可兴建「%s」的合适州份（缺少对应矿脉或奇观州）。" % str(sel_spec.get("name", sel_bid)), Vector2(area.position.x + 12.0, list_y + 24.0), 12, UITheme.MUTED)
	else:
		for idx in range(start_row * scols, mini((start_row + rows_per) * scols, states.size())):
			var li := idx - start_row * scols
			var col := li % scols
			var r_i := int(li / scols)
			var row := Rect2(area.position.x + float(col) * (scw + 10.0), list_y + float(r_i) * row_stride, scw, row_h)
			if row.end.y > area.end.y - pager_h + 1.0:
				break
			var st: Dictionary = states[idx]
			var rid: String = str(st.rid)
			var rm: Dictionary = st.meta
			var cap_st: Dictionary = st.cap
			var lvl: int = int(st.lvl)
			var qd: int = int(st.qd)
			var aff: bool = bool(st.aff)
			var full: bool = bool(cap_st.full)
			var r_bcol := UITheme.GREEN if aff else (UITheme.BRASS if lvl > 0 else UITheme.LINE)
			prim.panel(row, UITheme.CARD if r_i % 2 == 0 else UITheme.CARD_ALT, r_bcol)

			var sname: String = str(rm.get("name", rid))
			var aff_tag := " ✦+25%" if aff else ""
			prim.text(theme.ellipsis(sname + aff_tag, row.size.x - 186.0, 13, "display"), row.position + Vector2(10.0, 20.0), 13, UITheme.GREEN if aff else UITheme.BRIGHT, "display", true)
			var cap_s := "容%d/%d" % [int(cap_st.used), int(cap_st.max)] if bool(cap_st.has_cap) else "不限"
			var lab_v: float = float(st.labor)
			var lab_s := "劳紧" if lab_v > 1.12 else ("劳丰" if lab_v < 0.90 else "均衡")
			var prof_s := (" · %s" % UITheme.money(float(st.prof), true)) if lvl > 0 else ""
			prim.text(theme.ellipsis("通达%d%% · %s · %s%s" % [int(round(float(st.access) * 100.0)), cap_s, lab_s, prof_s], row.size.x - 186.0, 11, "body"), row.position + Vector2(10.0, 41.0), 11, UITheme.MUTED)

			var lv_x := row.end.x - 172.0
			prim.text("Lv.%d" % lvl, Vector2(lv_x, row.position.y + (21.0 if qd > 0 else 30.0)), 12, UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.MUTED, "numbers")
			if qd > 0:
				prim.text("+%d" % qd, Vector2(lv_x, row.position.y + 39.0), 11, UITheme.AMBER, "numbers")
			var foc_r := Rect2(row.end.x - 126.0, row.position.y + 12.0, 42.0, 28.0)
			prim.button(foc_r, "定位", false, "focus_selected_region", [rid], "将地图镜头定位至 %s" % sname, "", 11, "secondary")
			var bld_r := Rect2(row.end.x - 80.0, row.position.y + 12.0, 72.0, 28.0)
			if full:
				prim.panel(bld_r, UITheme.INSET, UITheme.LINE)
				prim.center_text("已满", bld_r, 11, UITheme.MUTED)
			else:
				prim.button(bld_r, "＋ 建造", false, "build_in_region", [rid, sel_bid], "在 %s 兴建 1 级%s（按住 Shift 一次排建 5 级）" % [sname, str(sel_spec.get("name", sel_bid))], "", 11, "primary")

	main.macro_state_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - pager_h, area.size.x, pager_h), start_row, rows_per, total_rows, "set_macro_state_page", list_y, states.size(), scols)


# Victoria 3 Country Buildings Overview: national aggregated totals + 1-click National Batch PM switcher!
static func _draw_construction_national(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2) -> void:
	var ncats := ["全部", "工业", "农业", "基建", "奇观"]
	for ci in range(ncats.size()):
		prim.tab_item(Rect2(area.position.x + float(ci) * 86.0, area.position.y, 82.0, 26.0), ncats[ci], main.build_filter == ncats[ci], "set_filter", [ncats[ci]], "筛选全国在役产业门类")
	prim.host.draw_line(Vector2(area.position.x, area.position.y + 26.0), Vector2(area.end.x, area.position.y + 26.0), UITheme.LINE, 1.0)

	var hint_bar := Rect2(area.position.x, area.position.y + 32.0, area.size.x, 28.0)
	prim.panel(hint_bar, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.32))
	prim.text("全国在役产业汇总 · 点生产方式一键统一切换全国同业 · 点「按州扩建」直达选州建造", hint_bar.position + Vector2(12.0, 18.0), 11, UITheme.BRASS_BRIGHT)

	# Aggregate across all player-owned states
	var agg: Array[Dictionary] = []
	for bid_k in Data.BUILDINGS:
		var bid: String = str(bid_k)
		var spec: Dictionary = Data.BUILDINGS[bid]
		if main.build_filter != "全部" and main.build_filter != "在役" and str(spec.group) != main.build_filter:
			continue
		var tot_lvl := 0
		var tot_priv := 0
		var tot_q := 0
		var st_cnt := 0
		var tot_prof := 0.0
		var pm_cnts := {"basic": 0, "steam": 0, "electric": 0, "assembly": 0}
		for rid_k in sim.owners:
			if str(sim.owners[rid_k]) != sim.player:
				continue
			var rid: String = str(rid_k)
			var l := int(sim.buildings.get(rid, {}).get(bid, 0))
			var q := int(sim.queued_building_count(rid, bid))
			if l > 0:
				tot_lvl += l
				tot_priv += int(sim.private_levels.get(rid, {}).get(bid, 0))
				st_cnt += 1
				tot_prof += float(sim.building_profits.get(rid, {}).get(bid, 0.0))
				var pm_id: String = str(sim.production_methods.get(rid, {}).get(bid, "basic"))
				pm_cnts[pm_id] = int(pm_cnts.get(pm_id, 0)) + 1
			tot_q += q
		if tot_lvl > 0 or tot_q > 0:
			agg.append({
				"bid": bid, "spec": spec, "lvl": tot_lvl, "priv": tot_priv,
				"q": tot_q, "states": st_cnt, "prof": tot_prof, "pms": pm_cnts,
			})
	agg.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.lvl) != int(b.lvl):
			return int(a.lvl) > int(b.lvl)
		return int(a.q) > int(b.q)
	)

	var list_y := hint_bar.end.y + 8.0
	var pager_h := 22.0
	var cols := 2 if area.size.x >= 740.0 else 1
	var col_gap := 10.0
	var cw := (area.size.x - col_gap * float(cols - 1)) / float(cols)
	var card_h := 88.0
	var stride := 94.0
	var rows_per := clampi(int((area.end.y - pager_h - list_y + 6.0) / stride), 2, 8)
	var total_rows := maxi(1, ceili(float(agg.size()) / float(cols)))
	var start_row := clampi(main.national_bld_page, 0, maxi(0, total_rows - rows_per))

	if agg.is_empty():
		prim.text("本国当前该门类下尚无已建成或在建的产业。", Vector2(area.position.x + 12.0, list_y + 24.0), 12, UITheme.MUTED)
	else:
		var pm_defs := [
			{"id": "basic", "lbl": "手工"},
			{"id": "steam", "lbl": "蒸汽"},
			{"id": "electric", "lbl": "电力"},
			{"id": "assembly", "lbl": "流水"},
		]
		for idx in range(start_row * cols, mini((start_row + rows_per) * cols, agg.size())):
			var li := idx - start_row * cols
			var col := li % cols
			var r_i := int(li / cols)
			var card := Rect2(area.position.x + float(col) * (cw + col_gap), list_y + float(r_i) * stride, cw, card_h)
			if card.end.y > area.end.y - pager_h + 1.0:
				break
			var item: Dictionary = agg[idx]
			var bid: String = str(item.bid)
			var spec: Dictionary = item.spec
			var tot_lvl: int = int(item.lvl)
			var tot_priv: int = int(item.priv)
			var tot_q: int = int(item.q)
			var st_cnt: int = int(item.states)
			var tot_prof: float = float(item.prof)
			var pm_cnts: Dictionary = item.pms
			prim.panel(card, UITheme.CARD, UITheme.BRASS if tot_lvl > 0 else UITheme.LINE)

			var art_box := Rect2(card.position.x + 8.0, card.position.y + 8.0, 42.0, 42.0)
			var btex: Texture2D = theme.building_texture(bid, str(spec.get("group", "")))
			if btex != null:
				prim.host.draw_texture_rect(btex, art_box, false, Color.WHITE)
			else:
				prim.panel(art_box, UITheme.INSET, UITheme.LINE)
				theme.icon(prim.host, spec.get("icon", "factory"), art_box.get_center(), 0.56, UITheme.BRASS_BRIGHT)
			prim.host.draw_rect(art_box, UITheme.BRASS_BRIGHT, false, 1.2)
			var ldg := Rect2(art_box.end.x - 26.0, art_box.end.y - 14.0, 25.0, 13.0)
			prim.host.draw_rect(ldg, Color(0.05, 0.07, 0.08, 0.92))
			prim.center_text("×%d" % tot_lvl, ldg, 10, UITheme.BRASS_BRIGHT, "numbers")

			var tx := art_box.end.x + 8.0
			var q_tag := " (+%d)" % tot_q if tot_q > 0 else ""
			prim.text(theme.ellipsis("%s%s" % [spec.name, q_tag], card.size.x - 168.0, 14, "display"), Vector2(tx, card.position.y + 21.0), 14, UITheme.BRIGHT, "display", true)
			prim.text(theme.ellipsis("%d州 · 官%d/私%d · 利 %s" % [st_cnt, maxi(0, tot_lvl - tot_priv), tot_priv, UITheme.money(tot_prof, true)], card.size.x - 168.0, 11, "body"), Vector2(tx, card.position.y + 39.0), 11, UITheme.GREEN if tot_prof >= 0.0 else UITheme.RED)

			var uniform_pm := ""
			var pm_kinds := 0
			for pk in pm_cnts:
				if int(pm_cnts[pk]) > 0:
					pm_kinds += 1
					uniform_pm = str(pk)
			var pm_status := "暂无在役" if st_cnt == 0 else ("全国统一: %s" % str(Data.sector_pm_info(bid, uniform_pm).get("name", uniform_pm)) if pm_kinds == 1 else "混合生产方式（右侧一键统一）")
			prim.text(theme.ellipsis(pm_status, card.size.x - 194.0, 11, "body"), Vector2(card.position.x + 8.0, card.position.y + 74.0), 11, UITheme.AMBER if pm_kinds > 1 else UITheme.MUTED)

			prim.button(Rect2(card.end.x - 98.0, card.position.y + 8.0, 90.0, 26.0), "按州扩建 ▸", false, "select_macro_bid", [bid, true], "跳转到『按建筑选州』快速在各州扩建%s" % spec.name, "", 11, "primary")

			if st_cnt > 0:
				var vis_pms: Array[Dictionary] = []
				for pmd in pm_defs:
					var spm: Dictionary = Data.sector_pm_info(bid, pmd.id)
					var req_t: String = str(spm.get("tech", Data.PRODUCTION_METHODS.get(pmd.id, {}).get("tech", "")))
					var unlocked: bool = req_t == "" or sim.completed_tech.has(req_t)
					var all_using: bool = (pm_kinds == 1 and uniform_pm == pmd.id)
					if unlocked or all_using:
						vis_pms.append({"pmd": pmd, "spm": spm, "all_using": all_using})
				var pm_x0 := card.end.x - 8.0 - float(vis_pms.size()) * 43.0
				for pmi in range(vis_pms.size()):
					var vp: Dictionary = vis_pms[pmi]
					var pmd: Dictionary = vp.pmd
					var spm: Dictionary = vp.spm
					var all_using: bool = bool(vp.all_using)
					var tip := "全国一键切换至「%s」— %s" % [spm.get("name", pmd.id), spm.get("desc", "")]
					prim.button(Rect2(pm_x0 + float(pmi) * 43.0, card.end.y - 31.0, 40.0, 25.0), pmd.lbl, all_using, "batch_set_method", [bid, pmd.id], tip, "", 11, "default" if all_using else "secondary")

	main.national_bld_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - pager_h, area.size.x, pager_h), start_row, rows_per, total_rows, "set_national_bld_page", list_y, agg.size(), cols)


static func _format_building_io(spec: Dictionary) -> String:
	var out_parts: Array[String] = []
	for g in spec.get("out", {}):
		out_parts.append("%s%.0f" % [Data.GOODS.get(g, {}).get("name", g), float(spec.out[g])])
	var in_parts: Array[String] = []
	for g in spec.get("input", {}):
		in_parts.append("%s%.0f" % [Data.GOODS.get(g, {}).get("name", g), float(spec.input[g])])
	var otxt := "产出: " + (", ".join(out_parts) if not out_parts.is_empty() else "设施/服务")
	var itxt := "  |  消耗: " + (", ".join(in_parts) if not in_parts.is_empty() else "无原料消耗")
	return otxt + itxt


static func _draw_market_budget(main, prim: UIPrimitives, area: Rect2) -> void:
	var sim = main.sim
	var tax_grp: String = Data.law_group_id("taxation")
	var tax_law_id: String = sim.active_law_in_group(tax_grp)
	var tax_law_name: String = str(Data.LAWS.get(tax_law_id, {}).get("name", "传统混合税"))
	var waste_pct: int = int(round(sim.tax_waste_ratio * 100.0))
	var compact := area.size.y < 520.0
	var fbox_h := 124.0 if compact else 144.0

	# Tax Tier, Gov/Mil Wage Steppers & Revenue Summary Banner
	var fbox := Rect2(area.position.x, area.position.y, area.size.x, fbox_h)
	prim.panel(fbox, UITheme.INSET, UITheme.RED if waste_pct > 0 else UITheme.LINE)
	var fw := (fbox.size.x - 30.0) / 3.0
	var ch := 34.0 if compact else 44.0
	prim.chip(Rect2(fbox.position.x + 10.0, fbox.position.y + 6.0, fw, ch), "law", "现行税制法", tax_law_name, UITheme.BRASS_BRIGHT)
	prim.chip(Rect2(fbox.position.x + 15.0 + fw, fbox.position.y + 6.0, fw, ch), "warning", "官僚征税损耗", "-%d%% (%s)" % [waste_pct, UITheme.money(sim.tax_waste_amount)], UITheme.RED if waste_pct > 0 else UITheme.GREEN)
	prim.chip(Rect2(fbox.position.x + 20.0 + fw * 2.0, fbox.position.y + 6.0, fw, ch), "coin", "消费税 / 海峡运河", "%s / %s" % [UITheme.money(sim.consumption_tax_revenue), UITheme.money(sim.strait_income + sim.canal_income)], UITheme.GREEN)

	var tbar_y := fbox.position.y + (44.0 if compact else 56.0)
	var tbar_h := 22.0 if compact else 24.0
	if prim.theme != null:
		prim.theme.icon(prim.host, "coin", Vector2(fbox.position.x + 19.0, tbar_y + tbar_h * 0.5), 0.42, UITheme.BRASS_BRIGHT)
	prim.text("税档", Vector2(fbox.position.x + 31.0, tbar_y + tbar_h * 0.5 + 4.0), 12, UITheme.BRASS_BRIGHT)
	var tier_cols := [Color("78b88a"), Color("a5c787"), UITheme.BRASS_BRIGHT, Color("e39a54"), UITheme.RED]
	var tbw := (fbox.size.x - 86.0) / 5.0
	for ti in range(Data.TAX_TIERS.size()):
		var tspec: Dictionary = Data.TAX_TIERS[ti]
		var tr := Rect2(fbox.position.x + 70.0 + float(ti) * (tbw + 2.0), tbar_y, tbw - 2.0, tbar_h)
		var is_t := int(sim.tax_level) == ti
		var is_lit := ti <= int(sim.tax_level)
		var tcol: Color = tier_cols[clampi(ti, 0, tier_cols.size() - 1)]
		var ttip := "第 %d 档税率 (%.0f%%) · %s：%s" % [ti + 1, float(tspec.get("rate", 0.13)) * 100.0, str(tspec.get("name", "")), str(tspec.get("desc", ""))]
		prim.button(tr, "", is_t, "tax", [ti], ttip, "", 11, "default" if is_t else "secondary")
		if is_t:
			prim.host.draw_rect(Rect2(tr.position.x + 1.0, tr.end.y - 3.0, tr.size.x - 2.0, 2.5), tcol)
		var pip_w := 4.0
		var pip_gap := 2.0
		var pip_x0 := tr.position.x + 8.0
		var base_y := tr.end.y - 5.0
		for pi in range(5):
			var ph := 4.0 + float(pi) * 2.0
			var pr := Rect2(pip_x0 + float(pi) * (pip_w + pip_gap), base_y - ph, pip_w, ph)
			if pi <= ti:
				prim.host.draw_rect(pr, tcol if is_t else Color(tcol.r, tcol.g, tcol.b, 0.72 if is_lit else 0.34))
			else:
				prim.host.draw_rect(pr, Color(0.16, 0.19, 0.20, 0.65))
		var rtxt := "%.0f%%" % (float(tspec.get("rate", 0.13)) * 100.0)
		var rw_t := prim.theme.measure(rtxt, 11, "numbers") if prim.theme != null else 26.0
		prim.text(rtxt, Vector2(tr.end.x - rw_t - 8.0, tr.get_center().y + 4.0), 11, UITheme.BRIGHT if is_t else (tcol if is_lit else UITheme.MUTED), "numbers", is_t)

	var wage_rows := [
		{"y": fbox.position.y + (70.0 if compact else 84.0), "lbl": "公薪", "icon": "scroll", "act": "set_gov_wage", "cur": int(sim.gov_wage_level), "kind": "gov"},
		{"y": fbox.position.y + (96.0 if compact else 112.0), "lbl": "军饷", "icon": "sword", "act": "set_mil_wage", "cur": int(sim.mil_wage_level), "kind": "mil"},
	]
	for wrow in wage_rows:
		var wy: float = float(wrow["y"])
		if prim.theme != null:
			prim.theme.icon(prim.host, str(wrow["icon"]), Vector2(fbox.position.x + 19.0, wy + tbar_h * 0.5), 0.42, UITheme.BRASS_BRIGHT)
		prim.text(str(wrow["lbl"]), Vector2(fbox.position.x + 31.0, wy + tbar_h * 0.5 + 4.0), 12, UITheme.BRASS_BRIGHT)
		var cur_w: int = int(wrow["cur"])
		for wi in range(Data.WAGE_TIERS.size()):
			var wspec: Dictionary = Data.WAGE_TIERS[wi]
			var wr := Rect2(fbox.position.x + 70.0 + float(wi) * (tbw + 2.0), wy, tbw - 2.0, tbar_h)
			var is_w: bool = cur_w == wi
			var is_wlit: bool = wi <= cur_w
			var wcol: Color = tier_cols[clampi(wi, 0, tier_cols.size() - 1)]
			var mult_pct: int = int(round(float(wspec.get("mult", 1.0)) * 100.0))
			var wtip := ""
			if str(wrow["kind"]) == "gov":
				wtip = "第 %d 档政务薪资 (%d%% · %s)\n威望 %+.0f%% · 行政效率 %+.0f%% · 权威 %+.0f · 知识分子好感 %+d" % [wi + 1, mult_pct, str(wspec.get("name", "")), float(wspec.get("pres_mod", 0.0)) * 100.0, float(wspec.get("bur_mod", 0.0)) * 100.0, float(wspec.get("auth_mod", 0.0)), int(wspec.get("gov_ig_app", 0))]
			else:
				wtip = "第 %d 档军事军饷 (%d%% · %s)\n部队战力 %+.0f%% · 人力征召 %+.0f%% · 士气恢复 %+.0f%% · 军队好感 %+d" % [wi + 1, mult_pct, str(wspec.get("name", "")), float(wspec.get("mil_pow", 0.0)) * 100.0, float(wspec.get("manpower_rec", 0.0)) * 100.0, float(wspec.get("morale_rec", 0.0)) * 100.0, int(wspec.get("mil_ig_app", 0))]
			prim.button(wr, "", is_w, str(wrow["act"]), [wi], wtip, "", 11, "default" if is_w else "secondary")
			if is_w:
				prim.host.draw_rect(Rect2(wr.position.x + 1.0, wr.end.y - 3.0, wr.size.x - 2.0, 2.5), wcol)
			for pi in range(5):
				var ph2 := 4.0 + float(pi) * 2.0
				var pr2 := Rect2(wr.position.x + 8.0 + float(pi) * 6.0, wr.end.y - 5.0 - ph2, 4.0, ph2)
				prim.host.draw_rect(pr2, (wcol if is_w else Color(wcol.r, wcol.g, wcol.b, 0.72 if is_wlit else 0.34)) if pi <= wi else Color(0.16, 0.19, 0.20, 0.65))
			var wtxt := "%d%%" % mult_pct
			var wtw := prim.theme.measure(wtxt, 11, "numbers") if prim.theme != null else 28.0
			prim.text(wtxt, Vector2(wr.end.x - wtw - 8.0, wr.get_center().y + 4.0), 11, UITheme.BRIGHT if is_w else (wcol if is_wlit else UITheme.MUTED), "numbers", is_w)

	# Consumption Tax Goods Grid (2 cols, responsive rows per page)
	var hdr_y := area.position.y + fbox_h + 8.0
	var cy0 := TabHelpers.section_header(prim, Rect2(area.position.x, hdr_y, area.size.x, 30.0), "奢侈消费税征管 (%d / %d 已开征 · 每项 10 权威)" % [sim.consumption_taxes.size(), Data.CONSUMPTION_TAX_GOODS.size()])
	var cw := (area.size.x - 10.0) * 0.5
	var card_h := 84.0 if compact else 98.0
	var stride := 90.0 if compact else 106.0
	var rows_per_page := clampi(int((area.end.y - 34.0 - cy0 + (stride - card_h)) / stride), 1, 4)
	var total_rows := maxi(1, ceili(float(Data.CONSUMPTION_TAX_GOODS.size()) / 2.0))
	var start_row := clampi(main.budget_page, 0, maxi(0, total_rows - rows_per_page))
	for ci in range(start_row * 2, mini((start_row + rows_per_page) * 2, Data.CONSUMPTION_TAX_GOODS.size())):
		var local_i := ci - start_row * 2
		var gid: String = Data.CONSUMPTION_TAX_GOODS[ci]
		var gs: Dictionary = sim.goods.get(gid, Data.GOODS.get(gid, {}))
		var taxed: bool = gid in sim.consumption_taxes
		var dem_v: float = float(gs.get("demand", 0.0))
		var prc_v: float = float(gs.get("price", gs.get("base", 20.0)))
		var chg_v: float = float(gs.get("change", 0.0))
		var est_rev: float = maxf(10.0, maxf(dem_v, 10.0)) * prc_v * 0.95 * (1.0 - sim.tax_waste_ratio * 0.5)
		var col := local_i % 2
		var row := int(local_i / 2)
		var card := Rect2(area.position.x + float(col) * (cw + 10.0), cy0 + float(row) * stride, cw, card_h)
		if card.end.y > area.end.y - 34.0:
			break
		var ctip := "%s 消费税\n国内需求 %.0f · 市价 £%.1f (%+d%%)\n开征预计周税 +%s（消耗 10 权威）" % [str(gs.get("name", gid)), dem_v, prc_v, int(round(chg_v)), UITheme.money(est_rev)]
		prim.glass_card(card, UITheme.GREEN if taxed else UITheme.LINE, true)
		prim.register_button(card, "noop", [], ctip)
		var gtex: Texture2D = prim.theme.good_texture(gid) if prim.theme != null else null
		var tx0 := card.position.x + 12.0
		if gtex != null:
			var g_art := Rect2(card.position.x + 10.0, card.position.y + 9.0, 38.0, 38.0)
			prim.host.draw_texture_rect(gtex, g_art, false, Color.WHITE)
			prim.host.draw_rect(g_art, UITheme.GREEN if taxed else Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.55), false, 1.1)
			tx0 = g_art.end.x + 10.0
		var gname := str(gs.get("name", gid))
		prim.text(gname, Vector2(tx0, card.position.y + 22.0), 15, UITheme.BRIGHT, "display", true)
		var st_lbl := "✓ 征收中" if taxed else "未开征"
		var st_w := prim.theme.measure(st_lbl, 10, "body") + 14.0
		TabHelpers.draw_badge(prim, Vector2(card.end.x - st_w - 10.0, card.position.y + 9.0), st_lbl, UITheme.GREEN if taxed else UITheme.MUTED, taxed, 10)
		var sx_c := tx0
		var sy_c := card.position.y + 30.0
		sx_c += TabHelpers.draw_badge(prim, Vector2(sx_c, sy_c), "需 %.0f" % dem_v, UITheme.TEXT if dem_v >= 5.0 else UITheme.MUTED, false, 10)
		var p_col := UITheme.RED if chg_v > 15.0 else (UITheme.GREEN if chg_v < -12.0 else UITheme.BRASS_BRIGHT)
		sx_c += TabHelpers.draw_badge(prim, Vector2(sx_c, sy_c), "£%.1f (%+d%%)" % [prc_v, int(round(chg_v))], p_col, false, 10)
		if est_rev >= 800.0 and sx_c + 50.0 < card.end.x - 10.0:
			TabHelpers.draw_badge(prim, Vector2(sx_c, sy_c), "高收益", UITheme.BRASS_BRIGHT, false, 10)
		var rev_y := card.end.y - 26.0
		TabHelpers.draw_icon_stat(prim, Vector2(card.position.x + 10.0, rev_y), "coin", "+%s /周" % UITheme.money(est_rev), UITheme.GREEN if taxed else UITheme.BRASS_BRIGHT, "", 12)
		prim.button(Rect2(card.end.x - 104.0, card.end.y - 32.0, 94.0, 24.0), "停征" if taxed else "开征 · 10权", taxed, "toggle_consumption_tax", [gid], "开征/停征该商品的国内消费税", "", 11, "secondary" if taxed else "primary")
	main.budget_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, rows_per_page, total_rows, "set_budget_page", cy0, Data.CONSUMPTION_TAX_GOODS.size(), 2)


static func _draw_market_monetary(main, prim: UIPrimitives, area: Rect2) -> void:
	var sim = main.sim
	var compact := area.size.y < 460.0
	var std_id: String = str(sim.monetary_standard)
	var std_spec: Dictionary = Data.MONETARY_STANDARDS.get(std_id, Data.MONETARY_STANDARDS["bimetallism"])
	var st_spec: Dictionary = sim.monetary_stance_spec(sim.monetary_stance)

	var top_h := 88.0 if compact else 120.0
	var top := Rect2(area.position.x, area.position.y, area.size.x, top_h)
	prim.panel(top, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.42))
	var cw := (top.size.x - 42.0) * 0.25
	var ch := 36.0 if compact else 46.0
	prim.chip(Rect2(top.position.x + 12.0, top.position.y + 6.0, cw, ch), "bank", "货币本位制", "%s (%+d威望)" % [str(std_spec.get("short", std_id)), int(std_spec.get("prestige", 0))], UITheme.BRASS_BRIGHT)
	var fx: float = float(sim.currency_value)
	var fx_col := UITheme.GREEN if fx >= 1.02 else (UITheme.RED if fx < 0.85 else UITheme.BRIGHT)
	prim.chip(Rect2(top.position.x + 18.0 + cw, top.position.y + 6.0, cw, ch), "market", "本币汇率平价", "£%.2f /基准" % fx, fx_col)
	var infl_pct: float = float(sim.inflation_rate) * 100.0
	var infl_col := UITheme.RED if infl_pct >= 4.0 else (UITheme.AMBER if infl_pct >= 2.0 else UITheme.GREEN)
	prim.chip(Rect2(top.position.x + 24.0 + cw * 2.0, top.position.y + 6.0, cw, ch), "warning", "年化通胀率", "%+.1f%% /年" % infl_pct, infl_col)
	var mint_col := UITheme.GREEN if sim.minting_income >= 0.0 else UITheme.AMBER
	prim.chip(Rect2(top.position.x + 30.0 + cw * 3.0, top.position.y + 6.0, cw, ch), "coin", "净铸币 / 授信", "%s · %.0f%%" % [UITheme.money(sim.minting_income, true), float(std_spec.get("credit_mult", 1.0)) * 100.0], mint_col)

	var rr: float = clampf(float(sim.reserve_ratio), 0.0, 2.0)
	var rr_col := UITheme.GREEN if rr >= 0.85 else (UITheme.AMBER if rr >= 0.35 else UITheme.RED)
	var res_txt := "金库备付: 黄金 %s (+%.0f/周) · 白银 %s (+%.0f/周)" % [UITheme.money(sim.gold_reserve), sim.bullion_weekly_gold, UITheme.money(sim.silver_reserve), sim.bullion_weekly_silver]
	prim.progress_row(Rect2(top.position.x + 12.0, top.position.y + (48.0 if compact else 58.0), top.size.x - 24.0, 22.0 if compact else 26.0), res_txt, clampf(rr, 0.0, 1.0), rr_col, "覆盖 %d%%" % int(round(rr * 100.0)))
	if not compact:
		var cpi_m: float = 1.0 + clampf(sim.inflation_rate * 2.2, -0.08, 0.45)
		var eff_i: float = float(std_spec.get("interest_mult", 1.0)) * float(st_spec.get("interest_mult", 1.0))
		var fx_res: float = float(sim.gold_reserve) + float(sim.silver_reserve)
		var mx := top.position.x + 12.0
		var my := top.end.y - 25.0
		mx += TabHelpers.draw_badge(prim, Vector2(mx, my), "金银储备 %s" % UITheme.money(fx_res), UITheme.BRASS_BRIGHT)
		mx += TabHelpers.draw_badge(prim, Vector2(mx, my), "贸易差额 %s/周" % UITheme.money(sim.trade_balance_val, true), UITheme.GREEN if sim.trade_balance_val >= 0.0 else UITheme.RED)
		mx += TabHelpers.draw_badge(prim, Vector2(mx, my), "民生物价 ×%.2f" % cpi_m, UITheme.RED if cpi_m > 1.06 else (UITheme.GREEN if cpi_m < 0.98 else UITheme.TEXT))
		TabHelpers.draw_badge(prim, Vector2(mx, my), "公债利息 ×%.2f" % eff_i, UITheme.GREEN if eff_i < 0.98 else (UITheme.AMBER if eff_i > 1.05 else UITheme.TEXT))

	# 5-step Monetary Stance Bar (contraction -2 .. wartime devaluation +2)
	var st_h := 54.0 if compact else 76.0
	var st_box := Rect2(area.position.x, top.end.y + 6.0, area.size.x, st_h)
	prim.panel(st_box, UITheme.CARD, UITheme.LINE)
	prim.text("央行货币调控", st_box.position + Vector2(12.0, 17.0), 12, UITheme.BRASS_BRIGHT, "display")
	var st_badge_x := st_box.position.x + 96.0
	st_badge_x += TabHelpers.draw_badge(prim, Vector2(st_badge_x, st_box.position.y + 4.0), str(st_spec.get("name", "平价均衡")), UITheme.BLUE, true)
	TabHelpers.draw_badge(prim, Vector2(st_badge_x, st_box.position.y + 4.0), "切档 5权威", UITheme.MUTED)
	var sb_w := (st_box.size.x - 28.0) / 5.0
	for si in range(Data.MONETARY_STANCES.size()):
		var sp: Dictionary = Data.MONETARY_STANCES[si]
		var s_id := int(sp.get("id", 0))
		var is_sel := int(sim.monetary_stance) == s_id
		var sbtn := Rect2(st_box.position.x + 10.0 + float(si) * (sb_w + 2.0), st_box.position.y + 25.0, sb_w - 2.0, 22.0 if compact else 24.0)
		prim.button(sbtn, str(sp.get("short", s_id)), is_sel, "set_monetary_stance", [s_id], "%s — %s" % [str(sp.get("name", "")), str(sp.get("desc", ""))], "", 10, "default" if is_sel else "secondary")
	if not compact:
		var iss := float(st_spec.get("issue_mult", 0.0)) * 100.0
		var exp_e := float(st_spec.get("export_edge", 0.0)) * 100.0
		var int_m := float(st_spec.get("interest_mult", 1.0))
		var sx_m := st_box.position.x + 12.0
		var sy_m := st_box.end.y - 22.0
		sx_m += TabHelpers.draw_badge(prim, Vector2(sx_m, sy_m), "铸币发行 %+.0f%%" % iss, UITheme.GREEN if iss > 0.0 else (UITheme.BLUE if iss < 0.0 else UITheme.MUTED))
		sx_m += TabHelpers.draw_badge(prim, Vector2(sx_m, sy_m), "出口优势 %+.0f%%" % exp_e, UITheme.GREEN if exp_e > 0.0 else (UITheme.AMBER if exp_e < 0.0 else UITheme.MUTED))
		TabHelpers.draw_badge(prim, Vector2(sx_m, sy_m), "公债债息 ×%.2f" % int_m, UITheme.GREEN if int_m < 1.0 else (UITheme.RED if int_m > 1.05 else UITheme.MUTED))

	# Monetary Standards Catalog (scannable metric pill rows, full flavor in tooltip)
	var cat_y := st_box.end.y + 8.0
	var list_y := TabHelpers.section_header(prim, Rect2(area.position.x, cat_y, area.size.x, 28.0), "法定货币本位制 (改制 25权威 · 金本位需 25%+ 黄金备付)")
	var avail_h := area.end.y - list_y
	var row_h := 50.0 if compact else 58.0
	var row_stride := row_h + 6.0
	var fit_count := clampi(int((avail_h - 26.0) / row_stride), 2, 5)
	var order: Array[String] = []
	for m_raw in Data.MONETARY_STD_ORDER:
		var m_chk: String = str(m_raw)
		var ms_chk: Dictionary = Data.MONETARY_STANDARDS[m_chk]
		var r_chk: String = str(ms_chk.get("tech", ""))
		if (std_id == m_chk) or (r_chk == "") or (r_chk in sim.completed_tech):
			order.append(m_chk)
	var needs_pager := fit_count < order.size()
	var vis_rows := fit_count if needs_pager else order.size()
	var total_rows := order.size()
	var start_row := clampi(main.budget_page, 0, maxi(0, total_rows - vis_rows))
	var ry := list_y
	for idx in range(start_row, mini(start_row + vis_rows, order.size())):
		var m_id: String = order[idx]
		var m_spec: Dictionary = Data.MONETARY_STANDARDS[m_id]
		var is_cur := (std_id == m_id)
		var req_t: String = str(m_spec.get("tech", ""))
		var card := Rect2(area.position.x, ry, area.size.x, row_h)
		if card.end.y > area.end.y - (24.0 if needs_pager else 2.0):
			break
		var req_name := str(Data.TECHS.get(req_t, {}).get("name", req_t))
		var full_mtip := "%s\n%s%s" % [str(m_spec.get("name", m_id)), str(m_spec.get("desc", "")), ("\n前置科技: 《%s》" % req_name) if req_t != "" else ""]
		prim.glass_card(card, UITheme.GREEN if is_cur else UITheme.BRASS, true)
		prim.register_button(card, "noop", [], full_mtip)

		var btn_x := card.end.x - 114.0
		var mname := str(m_spec.get("name", m_id))
		var mnw := prim.theme.measure(mname, 13, "display")
		prim.text(prim.theme.ellipsis(mname, btn_x - card.position.x - 24.0, 13, "display"), card.position + Vector2(12.0, 20.0), 13, UITheme.BRIGHT, "display", true)
		var tx_m := card.position.x + 12.0 + mnw + 8.0
		if req_t != "" and not is_cur and tx_m + 78.0 < btn_x - 6.0:
			TabHelpers.draw_badge(prim, Vector2(tx_m, card.position.y + 7.0), "✓ %s" % req_name, UITheme.GREEN, false, 10)

		var px := card.position.x + 12.0
		var py := card.end.y - 24.0
		var gw_p := int(round(float(m_spec.get("gold_weight", 0.0)) * 100.0))
		var sw_p := int(round(float(m_spec.get("silver_weight", 0.0)) * 100.0))
		var cr_p := int(round(float(m_spec.get("credit_mult", 1.0)) * 100.0))
		var in_v := float(m_spec.get("interest_mult", 1.0))
		var inf_v := float(m_spec.get("base_inflation", 0.0)) * 100.0
		var pre_v := int(m_spec.get("prestige", 0))
		var pills := [
			["金%d%%/银%d%%" % [gw_p, sw_p], UITheme.BRASS_BRIGHT],
			["授信 %d%%" % cr_p, UITheme.BLUE if cr_p >= 100 else UITheme.MUTED],
			["债息 ×%.2f" % in_v, UITheme.GREEN if in_v < 0.95 else (UITheme.RED if in_v > 1.15 else UITheme.TEXT)],
			["基础通胀 %.1f%%" % inf_v, UITheme.GREEN if inf_v <= 0.6 else (UITheme.RED if inf_v >= 2.0 else UITheme.AMBER)],
			["威望 %+d" % pre_v, UITheme.GREEN if pre_v > 0 else (UITheme.RED if pre_v < 0 else UITheme.MUTED)],
		]
		for pl in pills:
			var plbl := str(pl[0])
			var plw := prim.theme.measure(plbl, 10, "body") + 16.0
			if px + plw > btn_x - 6.0:
				break
			px += TabHelpers.draw_badge(prim, Vector2(px, py), plbl, pl[1], false, 10)

		var b_rect := Rect2(btn_x, card.position.y + (row_h - 26.0) * 0.5, 102.0, 26.0)
		if is_cur:
			prim.button(b_rect, "现行本位 ✓", true, "", [], "当前施行此货币本位制度", "", 10, "default")
		else:
			prim.button(b_rect, "改制推行", false, "set_monetary_standard", [m_id], "消耗 25 权威改革币制为" + mname, "", 10, "primary")
		ry += row_stride
	if needs_pager:
		main.budget_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, vis_rows, total_rows, "set_budget_page", list_y, order.size(), 1)


const _MILITARY_GOODS := ["arms", "ammunition", "artillery"]
const _LUXURY_GOODS := ["fruit", "wine", "sugar", "coffee", "tea", "tobacco", "silk", "porcelain", "opium", "fine_art", "automobiles", "telephones", "radios"]
const _STAPLE_GOODS := ["grain", "fish", "livestock", "fabric", "wood", "clothes", "furniture", "groceries", "paper", "liquor"]


static func _market_good_category(gid: String) -> String:
	if gid in _MILITARY_GOODS:
		return "军需"
	if gid in _LUXURY_GOODS:
		return "奢侈"
	if gid in _STAPLE_GOODS:
		return "基础"
	return "工业"


static func draw_market(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var conv_ratio: float = sim.convoys_used / maxf(sim.convoys, 1.0)
	var net_trade: float = float(sim.tariff_revenue) - float(sim.subvention_cost)
	var m_filt: String = str(main.get("market_filter")) if main.get("market_filter") != null else "全部"
	var m_sort: String = str(main.get("market_sort")) if main.get("market_sort") != null else "price"
	var m_desc: bool = bool(main.get("market_sort_desc")) if main.get("market_sort_desc") != null else true
	var m_views := [
		{"id": "goods", "lbl": "商品世价", "action": "set_market_view", "args": ["goods"], "icon": "market", "tip": "查看全部43种商品世界价格、关税与进出口补贴"},
		{"id": "partners", "lbl": "贸易伙伴", "action": "set_market_view", "args": ["partners"], "icon": "ship", "tip": "查看活跃双边贸易伙伴、条约口岸与海峡运河"},
		{"id": "budget", "lbl": "财政消费税", "action": "set_market_view", "args": ["budget"], "icon": "treasury", "tip": "查看现行税制、国债发行偿还与消费税开征"},
		{"id": "monetary", "lbl": "货币本位", "action": "set_market_view", "args": ["monetary"], "icon": "coin", "tip": "本币汇率、金银准备金与法定货币本位调控"},
		{"id": "forex", "lbl": "外汇·货币区", "action": "set_market_view", "args": ["forex"], "icon": "globe", "tip": "检视各国货币外汇储备、买卖兑金与多国货币区同盟"},
	]
	var r_acts: Array = []
	if main.market_view == "goods":
		var fdefs := [
			{"id": "全部", "lbl": "全部", "w": 46.0, "tip": "显示全部市场商品"},
			{"id": "缺紧", "lbl": "缺紧", "w": 50.0, "tip": "仅显示缺料或高溢价 (+15%以上) 商品"},
			{"id": "基础", "lbl": "基础", "w": 46.0, "tip": "基础民生商品：粮、肉、衣、木、纸等"},
			{"id": "工业", "lbl": "工业", "w": 46.0, "tip": "工业与基建原料：煤、铁、钢、工具、机械等"},
			{"id": "奢侈", "lbl": "奢侈", "w": 46.0, "tip": "奢侈与高端消费品：茶、咖啡、丝绸、汽车等"},
			{"id": "军需", "lbl": "军需", "w": 46.0, "tip": "军工装备：轻武器、弹药、火炮"},
		]
		for fd in fdefs:
			var is_f: bool = (m_filt == str(fd.id))
			var fstyle := "default" if is_f else ("danger" if (str(fd.id) == "缺紧" and not sim.shortage_warnings.is_empty()) else "secondary")
			r_acts.append({"lbl": fd.lbl, "action": "set_market_filter", "args": [fd.id], "active": is_f, "tip": fd.tip, "w": fd.w, "style": fstyle})
		r_acts.append({"lbl": "产冠榜 ▸", "action": "open_goods_leaderboard", "args": [], "active": false, "tip": "检视全球 43 种大宗商品前三主产国排行榜与产冠威望加成", "w": 64.0, "style": "primary"})
	elif main.market_view == "forex":
		var fx_f: String = str(main.get("forex_filter")) if main.get("forex_filter") != null else "all"
		r_acts.append({"lbl": "全部币种", "action": "set_forex_filter", "args": ["all"], "active": fx_f == "all", "tip": "显示全部 10 种国际主要货币", "w": 68.0})
		r_acts.append({"lbl": "仅看持仓", "action": "set_forex_filter", "args": ["held"], "active": fx_f == "held", "tip": "仅显示我国当前持有的外汇币种", "w": 68.0})
	var kpis := [
		{"label": "商船运力", "value": "%d / %d" % [int(round(sim.convoys_used)), int(round(sim.convoys))], "color": UITheme.RED if conv_ratio > 0.95 else UITheme.BLUE, "icon": "ship", "bar": clampf(conv_ratio, 0.0, 1.0), "tip": "港口商船供给与跨洋商路运力占用"},
		{"label": "市场通达度", "value": "%d%%" % int(round(sim.mapi_score * 100.0)), "color": UITheme.BRASS_BRIGHT, "icon": "rail", "bar": clampf(float(sim.mapi_score), 0.0, 1.0), "tip": "全国各州基建决定的市场价格一体化程度"},
		{"label": "年产值 GDP", "value": UITheme.money(sim.gdp), "color": UITheme.BRIGHT, "icon": "bank", "tip": "国内各行业年化附加值总和"},
		{"label": "关税净收益", "value": UITheme.money(net_trade, true), "color": UITheme.GREEN if net_trade >= 0.0 else UITheme.RED, "icon": "coin", "tip": "海关关税收入扣除进出口补贴后的净额"},
		{"label": "周财政净额", "value": UITheme.money(sim.balance, true), "color": UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED, "icon": "treasury", "tip": "中央国库每周财政净结余"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "世界市场、海运运力与货币财政", "market", m_views, main.market_view, kpis, r_acts, true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	# ── Right Contextual Detail Sidebar ──
	_draw_market_sidebar(main, prim, theme, sim, sr)

	# ── Center Workspace ──
	if main.market_view == "budget":
		_draw_market_budget(main, prim, body)
		return
	if main.market_view == "monetary":
		_draw_market_monetary(main, prim, body)
		return
	if main.market_view == "forex":
		_draw_market_forex(main, prim, theme, body)
		return
	if main.market_view == "partners":
		_draw_market_partners(main, sim, prim, theme, body.position.y, body)
		return

	# Shared responsive table column coordinates (Victoria 3 5-column layout: Good | Supply/Demand/Balance | Local Price | Subventions | Tariffs)
	var rw := body.size.x
	var narrow := rw < 620.0
	var btn_w := 34.0 if narrow else 40.0
	var btn_gap := 2.0
	var tar_w := btn_w * 4.0 + btn_gap * 3.0
	var col_tar := rw - tar_w - 8.0
	var sub_w := 34.0 if narrow else 40.0
	var col_sub := col_tar - (sub_w * 2.0 + 3.0 + 10.0)
	var col_sup := 124.0 if narrow else 168.0
	var mid_span := col_sub - 8.0 - col_sup
	var col_price := col_sup + mid_span * 0.48

	# Interactive Shortage Alert Strip (1-click oil-painting chips to jump to Macrobuilder)
	var sh_warns: Array = sim.shortage_warnings
	var sh_off: float = 0.0
	if not sh_warns.is_empty():
		var sh_rect := Rect2(body.position.x, body.position.y, body.size.x, 28.0)
		prim.panel(sh_rect, Color(0.24, 0.09, 0.10, 0.94), UITheme.RED)
		var sx_w := sh_rect.position.x + 6.0
		sx_w += TabHelpers.draw_badge(prim, Vector2(sx_w, sh_rect.position.y + 5.0), "⚠ 缺料 (%d)" % sh_warns.size(), UITheme.RED, true, 10)
		sx_w += 2.0
		var shown_w := 0
		for wi in range(sh_warns.size()):
			var w: Dictionary = sh_warns[wi]
			var wgid: String = str(w.get("good", w.get("id", "")))
			var wname: String = str(w.get("name", Data.GOODS.get(wgid, {}).get("name", wgid)))
			var wsev: int = int(round(float(w.get("severity", 0.0)) * 100.0))
			var chip_lbl := "%s -%d%%" % [wname, wsev]
			var has_ic := (wgid != "" and theme.good_texture(wgid) != null)
			var chip_w := theme.measure(chip_lbl, 10, "body") + (30.0 if has_ic else 14.0)
			if sx_w + chip_w > sh_rect.end.x - 54.0:
				break
			var cr := Rect2(sx_w, sh_rect.position.y + 3.0, chip_w, 22.0)
			var can_jump := (wgid != "" and _good_has_producer(wgid))
			prim.host.draw_rect(cr, Color(0.32, 0.13, 0.14, 0.95))
			prim.host.draw_rect(cr, Color(UITheme.RED.r, UITheme.RED.g, UITheme.RED.b, 0.72), false, 1.0)
			if can_jump:
				prim.register_button(cr, "open_macro_for_good", [wgid], "缺料 %d%%（供给仅 %d%%）— 点击直达扩建「%s」产线" % [wsev, int(round(float(w.get("coverage", 0.0)) * 100.0)), wname])
			var lx_c := cr.position.x + 4.0
			if has_ic:
				prim.host.draw_texture_rect(theme.good_texture(wgid), Rect2(lx_c, cr.position.y + 2.0, 18.0, 18.0), false, Color.WHITE)
				lx_c += 21.0
			prim.text(chip_lbl, Vector2(lx_c, cr.position.y + 15.0), 10, UITheme.BRIGHT)
			sx_w += chip_w + 5.0
			shown_w += 1
		if sh_warns.size() > shown_w:
			prim.text("+%d项" % (sh_warns.size() - shown_w), Vector2(sx_w + 2.0, sh_rect.position.y + 18.0), 10, UITheme.AMBER, "numbers")
		sh_off = 32.0

	# Clickable Victoria 3 Sortable Column Header Strip (no redundant Trade Flow column)
	var hy := body.position.y + sh_off
	var sort_cols := [
		{"id": "name", "x": body.position.x + 4.0, "w": col_sup - 10.0, "lbl": "商品" if narrow else "商品 (点图扩产)"},
		{"id": "balance", "x": body.position.x + col_sup - 2.0, "w": col_price - col_sup - 8.0, "lbl": "供/需" if narrow else "供需 · 差额"},
		{"id": "price", "x": body.position.x + col_price - 2.0, "w": col_sub - col_price - 10.0, "lbl": "市价" if narrow else "本地市价"},
	]
	for sc in sort_cols:
		var sr_h := Rect2(float(sc.x), hy, maxf(36.0, float(sc.w)), 20.0)
		var is_s: bool = (m_sort == str(sc.id))
		var arrow := (" ▼" if m_desc else " ▲") if is_s else ""
		prim.register_button(sr_h, "set_market_sort", [sc.id], "点击按「%s」升/降序排列" % str(sc.lbl))
		if is_s:
			prim.host.draw_rect(sr_h, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.14))
			prim.host.draw_line(Vector2(sr_h.position.x, sr_h.end.y), Vector2(sr_h.end.x, sr_h.end.y), UITheme.BRASS_BRIGHT, 1.5)
		prim.text(theme.ellipsis(str(sc.lbl) + arrow, sr_h.size.x - 4.0, 12, "body"), Vector2(sr_h.position.x + 2.0, hy + 15.0), 12, UITheme.BRASS_BRIGHT if is_s else UITheme.BRASS)

	var is_free_trade: bool = sim.has_law("free_trade")
	prim.text("补贴" if narrow else "补贴 (-/+)", Vector2(body.position.x + col_sub + 4.0, hy + 15.0), 12, UITheme.BRASS)
	var tar_hdr := "关税(锁0%)" if (is_free_trade and narrow) else ("关税 (自由贸易锁0%)" if is_free_trade else ("关税" if narrow else "关税税率档位"))
	prim.text(tar_hdr, Vector2(body.position.x + col_tar + 2.0, hy + 15.0), 12, UITheme.AMBER if is_free_trade else UITheme.BRASS)
	prim.host.draw_line(Vector2(body.position.x, hy + 21.0), Vector2(body.end.x, hy + 21.0), UITheme.LINE, 1.0)

	# Filter & Sort Commodity List (hide dormant 0/0 un-unlocked goods to keep market scannable)
	var rows_data: Array[Dictionary] = []
	var hidden_dormant := 0
	for gk in sim.goods:
		var gid: String = str(gk)
		var g: Dictionary = sim.goods[gid]
		var g_sev := float(g.get("shortage", 0.0))
		var g_chg := float(g.get("change", 0.0))
		if m_filt == "缺紧":
			if g_sev < 0.05 and g_chg < 15.0:
				continue
		elif m_filt != "全部":
			if _market_good_category(gid) != m_filt:
				continue
		var sup := float(g.get("supply", 0.0))
		var dem := float(g.get("demand", 0.0))
		var fl: Dictionary = sim.trade_flows.get(gid, {})
		var imp := float(fl.get("import", 0.0))
		var exp := float(fl.get("export", 0.0))
		var dormant: bool = (sup < 0.5 and dem < 0.5 and imp < 0.5 and exp < 0.5)
		if dormant:
			hidden_dormant += 1
			continue
		rows_data.append({
			"gid": gid, "g": g, "sev": g_sev, "chg": g_chg,
			"sup": sup, "dem": dem, "bal": sup - dem,
			"imp": imp, "exp": exp, "net_flow": exp - imp,
			"dormant": false, "name": str(g.get("name", gid)),
		})
	rows_data.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if m_sort != "name" and bool(a.dormant) != bool(b.dormant):
			return not bool(a.dormant)
		var va: float = 0.0
		var vb: float = 0.0
		match m_sort:
			"name":
				return (str(a.name) > str(b.name)) if m_desc else (str(a.name) < str(b.name))
			"balance":
				va = float(a.bal)
				vb = float(b.bal)
			"flow":
				va = absf(float(a.net_flow))
				vb = absf(float(b.net_flow))
			_:
				va = float(a.sev) * 200.0 + float(a.chg)
				vb = float(b.sev) * 200.0 + float(b.chg)
		if is_equal_approx(va, vb):
			return str(a.gid) < str(b.gid)
		return (va > vb) if m_desc else (va < vb)
	)

	var ry := hy + 27.0
	var list_top_y := ry
	var foot_h := 22.0
	var per_page := clampi(int((body.end.y - foot_h - 2.0 - ry) / 54.0), 5, 14)
	var total_rows := rows_data.size()
	var page := clampi(main.market_page, 0, maxi(0, total_rows - per_page))

	if rows_data.is_empty():
		var empty_r := Rect2(body.position.x, ry + 8.0, body.size.x, 76.0)
		prim.panel(empty_r, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前筛选「%s」下暂无活跃商品" % m_filt, empty_r, 13, UITheme.MUTED)

	for idx in range(page, mini(page + per_page, rows_data.size())):
		if ry + 51.0 > body.end.y - foot_h - 2.0:
			break
		var rd: Dictionary = rows_data[idx]
		var gid: String = str(rd.gid)
		var g: Dictionary = rd.g
		var row := Rect2(body.position.x, ry, body.size.x, 51.0)
		var g_sev: float = float(rd.sev)
		var sup: float = float(rd.sup)
		var dem: float = float(rd.dem)
		var bal: float = float(rd.bal)
		var chg: float = float(rd.chg)
		var imp: float = float(rd.imp)
		var exp: float = float(rd.exp)
		var is_dormant: bool = bool(rd.dormant)
		var wp: float = float(g.get("world_price", g.base))

		var row_bg := Color(0.085, 0.105, 0.11, 0.72) if is_dormant else (Color(0.115, 0.145, 0.152, 0.92) if idx % 2 == 0 else Color(0.095, 0.122, 0.130, 0.92))
		var row_tip := "%s [%s]\n本地市价 £%.1f (%+d%%) · 基准 £%.0f · 世界均价 £%.1f\n国内供给 %.0f / 需求 %.0f（差额 %+.0f）%s\n跨境流量: 进口 %.0f / 出口 %.0f" % [
			str(g.name), _market_good_category(gid), float(g.price), int(round(chg)), float(g.base), wp,
			sup, dem, bal, ("\n⚠ 缺料惩罚: 严重度 %d%%" % int(round(g_sev * 100.0))) if g_sev >= 0.08 else "", imp, exp
		]
		# Refined Victoria 3 ledger row: clean alternating slate-teal band + hairline divider + subtle left severity accent
		prim.host.draw_rect(row, row_bg)
		prim.host.draw_line(Vector2(row.position.x, row.end.y), Vector2(row.end.x, row.end.y), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.42), 1.0)
		var left_accent := UITheme.RED if g_sev >= 0.25 else (UITheme.AMBER if g_sev >= 0.08 else Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.24 if not is_dormant else 0.10))
		prim.host.draw_rect(Rect2(row.position.x, row.position.y + 2.0, 3.0, row.size.y - 4.0), left_accent)
		prim.register_button(row, "noop", [], row_tip)

		# Col 1: Good Oil Painting Icon + Name + World Price
		var can_macro := _good_has_producer(gid)
		var good_hit := Rect2(row.position.x + 4.0, row.position.y + 4.0, maxf(68.0, col_sup - 8.0), row.size.y - 8.0)
		if can_macro:
			prim.register_button(good_hit, "open_macro_for_good", [gid], row_tip + "\n点击直达『按建筑选州』扩建主产线")
		var ibox := Rect2(row.position.x + 6.0, row.position.y + 6.5, 38.0, 38.0)
		var gtex: Texture2D = theme.good_texture(gid)
		if gtex != null:
			prim.host.draw_texture_rect(gtex, ibox, false, Color(0.72, 0.72, 0.72, 0.75) if is_dormant else Color.WHITE)
			prim.host.draw_rect(ibox, UITheme.RED if g_sev >= 0.25 else (UITheme.AMBER if g_sev >= 0.08 else Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45)), false, 1.0)
		else:
			prim.panel(ibox, UITheme.INSET, UITheme.AMBER if (can_macro and g_sev >= 0.08) else Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45 if can_macro else 0.30))
			theme.icon(prim.host, g.get("icon", "market"), ibox.get_center(), 0.46, UITheme.BRASS_BRIGHT if can_macro else UITheme.BRASS)
		if can_macro:
			var plus_badge := Rect2(ibox.end.x - 11.0, ibox.end.y - 11.0, 11.0, 11.0)
			prim.host.draw_rect(plus_badge, Color(0.08, 0.11, 0.12, 0.94))
			prim.center_text("+", plus_badge, 9, UITheme.AMBER if g_sev >= 0.08 else UITheme.BRASS_BRIGHT, "numbers")
		prim.text(theme.ellipsis(g.name, maxf(44.0, col_sup - 54.0), 13, "body"), row.position + Vector2(50.0, 21.0), 13, UITheme.MUTED if is_dormant else UITheme.BRIGHT)
		prim.text(theme.ellipsis("世 £%.1f" % wp, maxf(44.0, col_sup - 52.0), 11, "numbers"), row.position + Vector2(50.0, 39.0), 11, UITheme.MUTED if is_dormant else UITheme.BRASS_BRIGHT, "numbers")

		# Col 2: Supply / Demand + Signed Balance, Shortage & Inline Active Trade Volume (V3 style)
		var sx_col := row.position.x + col_sup
		var sd_str := "%.0f / %.0f" % [sup, dem]
		prim.text(sd_str, Vector2(sx_col, row.position.y + 20.0), 12, UITheme.MUTED if is_dormant else UITheme.TEXT, "numbers")
		var net_v: float = exp - imp
		if absf(net_v) >= 0.5:
			var sd_w := theme.measure(sd_str, 12, "numbers")
			var tr_x := sx_col + sd_w + 8.0
			var tr_str := "+%.0f" % net_v if net_v > 0.0 else "%.0f" % net_v
			var tr_col := UITheme.GREEN if net_v > 0.0 else UITheme.RED
			if tr_x + theme.measure(tr_str, 11, "numbers") + 20.0 < row.position.x + col_price - 4.0:
				TabHelpers.draw_icon_stat(prim, Vector2(tr_x, row.position.y + 6.0), "ship", tr_str, tr_col, "", 11)
		var b_y := row.position.y + 27.0
		var bx_s := sx_col
		if g_sev >= 0.08:
			var sev_col := UITheme.RED if g_sev >= 0.25 else UITheme.AMBER
			bx_s += TabHelpers.draw_badge(prim, Vector2(bx_s, b_y), "缺%d%%" % int(round(g_sev * 100.0)), sev_col, g_sev >= 0.25, 10, "", 16.0)
		if not is_dormant and absf(bal) >= 0.5:
			var b_col := UITheme.GREEN if bal > 0.0 else UITheme.RED
			var b_lbl := "%+.0f" % bal
			if bx_s + theme.measure(b_lbl, 10, "numbers") + 14.0 < row.position.x + col_price - 4.0:
				TabHelpers.draw_badge(prim, Vector2(bx_s, b_y), b_lbl, b_col, false, 10, "", 16.0)
		elif is_dormant:
			prim.text("暂无产销", Vector2(sx_col, row.position.y + 39.0), 10, UITheme.MUTED)

		# Col 3: Local Price + % Change Pill + Spacious Victoria 3 Diverging Price Bar
		var p_col := UITheme.RED if chg > 15.0 else (UITheme.GREEN if chg < -12.0 else (UITheme.MUTED if is_dormant else UITheme.BRIGHT))
		var price_col_w := maxf(84.0, col_sub - col_price - 16.0)
		var pr_str := "£%.1f" % float(g.price)
		var pr_w := theme.measure(pr_str, 13, "numbers")
		prim.text(pr_str, Vector2(row.position.x + col_price, row.position.y + 21.0), 13, p_col, "numbers", not is_dormant)
		var pct_lbl := "%+d%%" % int(round(chg))
		var pct_x := row.position.x + col_price + pr_w + 6.0
		if pct_x + theme.measure(pct_lbl, 10, "numbers") + 12.0 <= row.position.x + col_sub - 10.0:
			TabHelpers.draw_badge(prim, Vector2(pct_x, row.position.y + 7.0), pct_lbl, p_col, absf(chg) >= 35.0, 10, "", 16.0)
		TabHelpers.draw_diverging_bar(prim, Rect2(row.position.x + col_price, row.position.y + 30.0, minf(price_col_w, 176.0), 8.0), clampf(chg / 75.0, -1.0, 1.0), UITheme.GREEN, UITheme.RED)

		# Col 5: Import/Export Subventions
		var cur_sub: int = int(sim.subventions.get(gid, 0))
		var next_imp: int = 0 if cur_sub == -1 else -1
		var next_exp: int = 0 if cur_sub == 1 else 1
		prim.button(Rect2(row.position.x + col_sub, row.position.y + 13.0, sub_w, 25.0), "补进", cur_sub == -1, "set_subvention", [gid, next_imp], "资助进口补贴，压低国内缺口物价", "", 11, "default" if cur_sub == -1 else "secondary")
		prim.button(Rect2(row.position.x + col_sub + sub_w + 3.0, row.position.y + 13.0, sub_w, 25.0), "补出", cur_sub == 1, "set_subvention", [gid, next_exp], "资助出口补贴，争夺世界市场份额", "", 11, "default" if cur_sub == 1 else "secondary")

		# Col 6: Tariff Tiers (clean single status badge when locked at 0% by Free Trade)
		if is_free_trade:
			var ft_rect := Rect2(row.position.x + col_tar, row.position.y + 13.0, tar_w, 25.0)
			prim.panel(ft_rect, UITheme.INSET, UITheme.LINE)
			prim.center_text("自由贸易 · 0%", ft_rect, 11, UITheme.MUTED)
		else:
			var cur_tier := int(sim.tariffs.get(gid, 1))
			for t_i in range(Data.TARIFF_NAMES.size()):
				var lbl: String = "0%" if t_i == 0 else str(Data.TARIFF_NAMES[t_i])
				var bx := row.position.x + col_tar + float(t_i) * (btn_w + btn_gap)
				var bstyle := "default" if cur_tier == t_i else "secondary"
				prim.button(Rect2(bx, row.position.y + 13.0, btn_w, 25.0), lbl, cur_tier == t_i, "set_tariff", [gid, t_i], "%s 关税调整为 %s" % [g.name, Data.TARIFF_NAMES[t_i]], "", 11, bstyle)

		ry += 54.0

	var footer := Rect2(body.position.x, body.end.y - foot_h, body.size.x, foot_h)
	main.market_page = TabHelpers.draw_scroll_footer(prim, footer, page, per_page, total_rows, "set_market_page", list_top_y, rows_data.size(), 1)
	if hidden_dormant > 0:
		prim.text("已自动隐藏 %d 项未启用商品" % hidden_dormant, Vector2(body.position.x + 2.0, footer.position.y + 15.0), 10, UITheme.MUTED)


static func _draw_market_sidebar(main, prim: UIPrimitives, theme: UITheme, sim, sr: Rect2) -> void:
	if main.market_view == "budget":
		var sy := TabHelpers.section_header(prim, sr, "国债与信用管理")
		var debt_amt: float = absf(minf(sim.treasury, 0.0))
		prim.panel(Rect2(sr.position.x, sy, sr.size.x, 96.0), UITheme.INSET, UITheme.RED if debt_amt > sim.credit_limit * 0.8 else UITheme.LINE)
		prim.progress_row(Rect2(sr.position.x + 10.0, sy + 8.0, sr.size.x - 20.0, 26.0), "信用限额", clampf(debt_amt / maxf(sim.credit_limit, 1.0), 0.0, 1.0), UITheme.RED if debt_amt > sim.credit_limit * 0.8 else UITheme.BLUE, "%s / %s" % [UITheme.money(debt_amt), UITheme.money(sim.credit_limit)])
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x + 10.0, sy + 38.0, sr.size.x - 20.0, 24.0), "国债余额 / 周息", "%s · %s" % [UITheme.money(sim.bond_debt), UITheme.money(sim.debt_interest)], UITheme.RED if sim.bond_debt > 0.0 else UITheme.MUTED)
		var bw := (sr.size.x - 26.0) * 0.5
		if sim.bond_debt > 0.0:
			prim.button(Rect2(sr.position.x + 10.0, sy + 66.0, bw, 24.0), "发债 £50K", false, "issue_bond", [], "发行 £50,000 国债补充国库", "", 11, "primary")
			prim.button(Rect2(sr.position.x + 16.0 + bw, sy + 66.0, bw, 24.0), "还债 £50K", false, "repay_bond", [], "提前偿还 £50,000 国债", "", 11, "secondary")
		else:
			prim.button(Rect2(sr.position.x + 10.0, sy + 66.0, sr.size.x - 20.0, 24.0), "发债 £50K（当前无国债）", false, "issue_bond", [], "发行 £50,000 国债补充国库", "", 11, "primary")
		sy += 108.0
		var tb: Dictionary = sim.tax_breakdown
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "税基结构与占比")
		var tax_rows := [
			["个人所得税", float(tb.get("income", 0.0)), UITheme.BRASS_BRIGHT],
			["人头税收", float(tb.get("per_capita", 0.0)), UITheme.BLUE],
			["地租税收", float(tb.get("land", 0.0)), UITheme.GREEN],
			["资本股息税", float(tb.get("dividend", 0.0)), UITheme.AMBER],
			["奢侈消费税", float(sim.consumption_tax_revenue), UITheme.BRIGHT],
			["赔款与岁贡", float(sim.reparation_received + sim.subject_tribute_received), UITheme.MUTED],
		]
		var tax_sum: float = 0.0
		for tr_item in tax_rows:
			tax_sum += maxf(0.0, float(tr_item[1]))
		var tax_denom := maxf(1.0, tax_sum)
		for tr_item in tax_rows:
			if sy + 30.0 > sr.end.y - 84.0:
				break
			var amt: float = maxf(0.0, float(tr_item[1]))
			var share := amt / tax_denom
			var col_t: Color = tr_item[2]
			var val_s := "%s (%d%%)" % [UITheme.money(amt), int(round(share * 100.0))] if amt > 0.5 else "£0"
			prim.progress_row(Rect2(sr.position.x + 2.0, sy, sr.size.x - 4.0, 26.0), str(tr_item[0]), share, col_t if amt > 0.5 else UITheme.MUTED, val_s)
			sy += 30.0
		if sy + 88.0 <= sr.end.y:
			sy += 4.0
			sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "每周财政收支总览")
			var sum_box := Rect2(sr.position.x, sy, sr.size.x, minf(84.0, sr.end.y - sy))
			prim.panel(sum_box, UITheme.INSET, UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED)
			var tot_io := maxf(1.0, sim.income + sim.expenses)
			prim.text("周收入 %s" % UITheme.money(sim.income), sum_box.position + Vector2(10.0, 18.0), 11, UITheme.GREEN, "numbers")
			var exp_s := "周支出 %s" % UITheme.money(sim.expenses)
			prim.text(exp_s, Vector2(sum_box.end.x - theme.measure(exp_s, 11, "numbers") - 10.0, sum_box.position.y + 18.0), 11, UITheme.RED, "numbers")
			TabHelpers.draw_diverging_bar(prim, Rect2(sum_box.position.x + 10.0, sum_box.position.y + 26.0, sum_box.size.x - 20.0, 8.0), clampf(sim.balance / tot_io * 2.0, -1.0, 1.0), UITheme.RED, UITheme.GREEN)
			prim.text("净结余 %s" % UITheme.money(sim.balance, true), sum_box.position + Vector2(10.0, 52.0), 12, UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED, "numbers", true)
			var tr_s := "国库 %s" % UITheme.money(sim.treasury)
			prim.text(tr_s, Vector2(sum_box.end.x - theme.measure(tr_s, 11, "numbers") - 10.0, sum_box.position.y + 52.0), 11, UITheme.BRASS_BRIGHT, "numbers")
			if float(sim.subsidy_cost) > 0.5 and sum_box.size.y >= 74.0:
				prim.text("产业补贴 -%s/周" % UITheme.money(float(sim.subsidy_cost)), sum_box.position + Vector2(10.0, 70.0), 10, UITheme.AMBER, "numbers")
		return

	if main.market_view == "forex":
		_draw_market_forex_sidebar(main, prim, theme, sim, sr)
		return

	if main.market_view == "monetary":
		var sy := TabHelpers.section_header(prim, sr, "汇率走势与外汇储备")
		var fx_hist: Array = sim.currency_history
		var plot := Rect2(sr.position.x, sy, sr.size.x, 128.0)
		prim.panel(plot, UITheme.INSET, UITheme.BRASS)
		if fx_hist.size() >= 2:
			# 以首个历史值初始化极值，而不是假设汇率永远在 ±9 内。
			var mn := float(fx_hist[0])
			var mx := float(fx_hist[0])
			for fv in fx_hist:
				mn = minf(mn, float(fv))
				mx = maxf(mx, float(fv))
			var span := maxf(0.02, mx - mn)
			var pts := PackedVector2Array()
			for i in range(fx_hist.size()):
				var t := float(i) / float(maxi(1, fx_hist.size() - 1))
				pts.append(Vector2(plot.position.x + 10.0 + t * (plot.size.x - 20.0), plot.position.y + 32.0 + (1.0 - (float(fx_hist[i]) - mn) / span) * (plot.size.y - 44.0)))
			prim.host.draw_polyline(pts, UITheme.BRASS_BRIGHT, 2.0, true)
			prim.text("本币汇率近 %d 周 (%.2f ~ %.2f)" % [fx_hist.size(), mn, mx], plot.position + Vector2(10.0, 18.0), 12, UITheme.BRASS_BRIGHT)
		else:
			prim.center_text("推进数周后生成本币汇率曲线", plot, 12, UITheme.MUTED)
		sy = plot.end.y + 12.0
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "金银储备与物价传导")
		var fx_res := float(sim.gold_reserve) + float(sim.silver_reserve)
		var g_share := float(sim.gold_reserve) / maxf(1.0, fx_res)
		if sy + 32.0 <= sr.end.y:
			prim.progress_row(Rect2(sr.position.x + 2.0, sy, sr.size.x - 4.0, 26.0), "黄金占比（金/银结构）", g_share, UITheme.AMBER, "%d%% 金 / %d%% 银" % [int(round(g_share * 100.0)), int(round((1.0 - g_share) * 100.0))])
			sy += 34.0
		var m_rows := [
			["金银外汇总储备", UITheme.money(fx_res), UITheme.BRASS_BRIGHT],
			["黄金储备", UITheme.money(sim.gold_reserve), UITheme.AMBER],
			["白银储备", UITheme.money(sim.silver_reserve), UITheme.TEXT],
			["周贸易差额", UITheme.money(sim.trade_balance_val, true), UITheme.GREEN if sim.trade_balance_val >= 0.0 else UITheme.RED],
			["年化通胀率", "%+.1f%%" % (float(sim.inflation_rate) * 100.0), UITheme.RED if sim.inflation_rate >= 0.04 else UITheme.GREEN],
		]
		for mr in m_rows:
			if sy + 28.0 > sr.end.y:
				break
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), str(mr[0]), str(mr[1]), mr[2])
			sy += 30.0
		return

	if main.market_view == "partners":
		var sy := TabHelpers.section_header(prim, sr, "世界海峡与跨洋运河")
		var strait_by_id: Dictionary = {}
		if sim.strait_breakdown is Array:
			for st_row in sim.strait_breakdown:
				if st_row is Dictionary:
					strait_by_id[str(st_row.get("id", ""))] = st_row
		elif sim.strait_breakdown is Dictionary:
			strait_by_id = sim.strait_breakdown
		for st_spec in Data.STRAITS:
			if sy + 34.0 > sr.end.y - 120.0:
				break
			var sid: String = str(st_spec.id)
			var st_info: Dictionary = strait_by_id.get(sid, {})
			var st_owned := bool(st_info.get("controlled", st_info.get("owned", false)))
			var st_rev := float(st_info.get("income", st_info.get("revenue", 0.0)))
			var st_ctrl := str(st_info.get("owner", st_info.get("controller", st_spec.get("default_owner", ""))))
			var ctrl_name: String = sim.country_name(st_ctrl)
			var regs: Array = st_spec.get("regions", [])
			var focus_rid := str(regs[0]) if not regs.is_empty() else ""
			var srow := Rect2(sr.position.x, sy, sr.size.x, 32.0)
			prim.panel(srow, Color(0.11, 0.22, 0.16, 0.90) if st_owned else UITheme.INSET, UITheme.GREEN if st_owned else UITheme.LINE)
			prim.register_button(srow, "focus_selected_region" if focus_rid != "" else "noop", [focus_rid] if focus_rid != "" else [], "%s (%s): %s" % [str(st_spec.name), ctrl_name, str(st_spec.desc)])
			prim.text(str(st_spec.name), srow.position + Vector2(10.0, 20.0), 12, UITheme.GREEN if st_owned else UITheme.BRIGHT)
			var val_s := ("✓ +%s/周" % UITheme.money(st_rev)) if st_owned else ctrl_name
			var vw := theme.measure(val_s, 10, "body") + 14.0
			TabHelpers.draw_badge(prim, Vector2(srow.end.x - vw - 6.0, srow.position.y + 7.0), val_s, UITheme.GREEN if st_owned else UITheme.MUTED, st_owned, 10)
			sy += 36.0
		sy += 6.0
		var suez_ok: bool = "build_suez" in sim.completed_decisions
		var pan_ok: bool = "build_panama" in sim.completed_decisions
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "苏伊士运河", "已通航 ✓" if suez_ok else "未通航", UITheme.GREEN if suez_ok else UITheme.MUTED)
		sy += 30.0
		if sy + 26.0 <= sr.end.y:
			TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "巴拿马运河", "已通航 ✓" if pan_ok else "未通航", UITheme.GREEN if pan_ok else UITheme.MUTED)
			sy += 34.0
		if sy + 82.0 <= sr.end.y:
			sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "海运与航道收益摘要")
			var conv_r := clampf(sim.convoys_used / maxf(sim.convoys, 1.0), 0.0, 1.0)
			prim.progress_row(Rect2(sr.position.x + 2.0, sy, sr.size.x - 4.0, 26.0), "商船运力负载", conv_r, UITheme.RED if conv_r > 0.92 else UITheme.BLUE, "%d / %d" % [int(round(sim.convoys_used)), int(round(sim.convoys))])
			sy += 32.0
			if sy + 26.0 <= sr.end.y:
				TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 26.0), "海峡与运河周收益", UITheme.money(sim.strait_income + sim.canal_income, true), UITheme.GREEN)
		return

	# Default goods sidebar: Domestic Scarcity Leaderboard with Deficit Badges & 1-click Macrobuilder Jump
	var sy := TabHelpers.section_header(prim, sr, "紧缺与高溢价 · 快速扩产")
	var hot: Array[Dictionary] = []
	for gid in sim.goods:
		if not _good_has_producer(str(gid)):
			continue
		var g: Dictionary = sim.goods[gid]
		var chg := float(g.get("change", 0.0))
		var sev := float(g.get("shortage", 0.0))
		var bal := float(g.get("supply", 0.0)) - float(g.get("demand", 0.0))
		var score := sev * 200.0 + chg + maxf(0.0, -bal) * 0.25
		if sev >= 0.05 or chg >= 10.0:
			hot.append({"gid": str(gid), "g": g, "sev": sev, "chg": chg, "bal": bal, "score": score})
	hot.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score))

	if hot.is_empty():
		var okbox := Rect2(sr.position.x, sy, sr.size.x, 66.0)
		prim.panel(okbox, UITheme.INSET, UITheme.GREEN)
		prim.center_text("国内各类商品供需充裕\n点击左侧任意商品可直接扩产", okbox, 12, UITheme.GREEN)
		sy = okbox.end.y + 12.0
	else:
		var max_hot := clampi(int((sr.end.y - sy - 86.0) / 48.0), 2, 10)
		for hi in range(mini(max_hot, hot.size())):
			var item: Dictionary = hot[hi]
			var gid: String = str(item.gid)
			var g: Dictionary = item.g
			var hcard := Rect2(sr.position.x, sy, sr.size.x, 44.0)
			var col := UITheme.RED if float(item.sev) >= 0.25 else (UITheme.AMBER if float(item.sev) >= 0.08 else UITheme.BRASS_BRIGHT)
			prim.panel(hcard, UITheme.CARD, col)
			var gtex_h: Texture2D = theme.good_texture(gid)
			var htx := hcard.position.x + 8.0
			if gtex_h != null:
				var h_art := Rect2(hcard.position.x + 6.0, hcard.position.y + 6.0, 32.0, 32.0)
				prim.host.draw_texture_rect(gtex_h, h_art, false, Color.WHITE)
				prim.host.draw_rect(h_art, col, false, 1.0)
				htx = h_art.end.x + 8.0
			var btn_x := hcard.end.x - 78.0
			prim.text(theme.ellipsis(str(g.name), btn_x - htx - 6.0, 13, "display"), Vector2(htx, hcard.position.y + 17.0), 13, UITheme.BRIGHT, "display")
			var bx_h := htx
			if float(item.sev) >= 0.08:
				bx_h += TabHelpers.draw_badge(prim, Vector2(bx_h, hcard.position.y + 22.0), "缺%d%%" % int(round(float(item.sev) * 100.0)), col, float(item.sev) >= 0.25, 10, "", 16.0)
			var chg_s := "%+d%%" % int(round(float(item.chg)))
			if bx_h + theme.measure(chg_s, 10, "numbers") + 14.0 < btn_x - 2.0:
				bx_h += TabHelpers.draw_badge(prim, Vector2(bx_h, hcard.position.y + 22.0), chg_s, UITheme.RED if float(item.chg) >= 35.0 else UITheme.AMBER, false, 10, "", 16.0)
			if float(item.bal) <= -1.0:
				var d_s := "%.0f" % float(item.bal)
				if bx_h + theme.measure(d_s, 10, "numbers") + 10.0 < btn_x - 2.0:
					prim.text(d_s, Vector2(bx_h + 2.0, hcard.position.y + 34.0), 10, UITheme.MUTED, "numbers")
			prim.button(Rect2(btn_x, hcard.position.y + 9.0, 72.0, 26.0), "+ 扩产", false, "open_macro_for_good", [gid], "一键跳转『按建筑选州』增建%s产线" % str(g.name), "", 11, "primary")
			sy += 48.0

	if sy + 64.0 <= sr.end.y:
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy + 4.0, sr.size.x, sr.end.y - sy), "名牌溢价商品")
		var pg_arr: Array = sim.active_prestige_goods()
		if pg_arr.is_empty():
			var pbox := Rect2(sr.position.x, sy, sr.size.x, minf(42.0, sr.end.y - sy))
			prim.panel(pbox, UITheme.INSET, UITheme.LINE)
			prim.center_text("公司繁荣达标后激活名牌溢价 (+12%)", pbox, 11, UITheme.MUTED)
		else:
			for pgi in range(mini(3, pg_arr.size())):
				if sy + 26.0 > sr.end.y:
					break
				var pg: Dictionary = pg_arr[pgi]
				TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "★ " + str(pg.get("name", "")), "+12% 溢价", UITheme.GREEN)
				sy += 28.0


static func _draw_market_partners(main, sim, prim: UIPrimitives, theme: UITheme, top_y: float, body: Rect2) -> void:
	var summary := Rect2(body.position.x, top_y, body.size.x, 38.0)
	prim.panel(summary, UITheme.INSET, UITheme.LINE)
	var net_strait: float = float(sim.strait_income) + float(sim.canal_income)
	var sx_p := summary.position.x + 10.0
	var sy_p := summary.position.y + 9.0
	prim.text("跨洋商路总览", Vector2(sx_p, summary.position.y + 24.0), 13, UITheme.BRASS_BRIGHT, "display")
	sx_p += 98.0
	sx_p += TabHelpers.draw_badge(prim, Vector2(sx_p, sy_p), "互惠商约 %d" % sim.trade_pacts.size(), UITheme.GREEN if not sim.trade_pacts.is_empty() else UITheme.MUTED, false, 10, "", 20.0)
	sx_p += TabHelpers.draw_badge(prim, Vector2(sx_p, sy_p), "条约口岸 %d" % sim.treaty_ports.size(), UITheme.BRASS_BRIGHT if not sim.treaty_ports.is_empty() else UITheme.MUTED, false, 10, "", 20.0)
	sx_p += TabHelpers.draw_badge(prim, Vector2(sx_p, sy_p), "贸易禁运 %d" % sim.embargoes.size(), UITheme.RED if not sim.embargoes.is_empty() else UITheme.MUTED, false, 10, "", 20.0)
	TabHelpers.draw_badge(prim, Vector2(sx_p, sy_p), "航道 +%s/周" % UITheme.money(net_strait), UITheme.BLUE if net_strait > 0.0 else UITheme.MUTED, net_strait > 0.0, 10, "", 20.0)

	var py := summary.end.y + 8.0
	if sim.trade_partners.is_empty():
		var ebox := Rect2(body.position.x, py, body.size.x, 78.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("暂无活跃国际贸易伙伴（建造贸易中心或推进一周后生成世界商路）", ebox, 12, UITheme.MUTED)
		return
	var avail_h := body.end.y - 38.0 - py
	var cols := 2 if body.size.x >= 760.0 else 1
	var col_gap := 10.0
	var cw := (body.size.x - col_gap * float(cols - 1)) / float(cols)
	var card_h := 98.0 if cols == 2 else 84.0
	var stride := card_h + 8.0
	var rows_per := clampi(int((avail_h + 8.0) / stride), 2, 7)
	var total_rows := maxi(1, ceili(float(sim.trade_partners.size()) / float(cols)))
	var start_row := clampi(main.market_page, 0, maxi(0, total_rows - rows_per))
	for pi in range(start_row * cols, mini((start_row + rows_per) * cols, sim.trade_partners.size())):
		var li := pi - start_row * cols
		var col := li % cols
		var r_i := int(li / cols)
		var card := Rect2(body.position.x + float(col) * (cw + col_gap), py + float(r_i) * stride, cw, card_h)
		if card.end.y > body.end.y - 34.0:
			break
		var p: Dictionary = sim.trade_partners[pi]
		var cid: String = str(p.get("cid", ""))
		var p_gid: String = str(p.get("good", "grain"))
		var g_name: String = Data.GOODS.get(p_gid, {}).get("name", "大宗商品")
		var is_exp := str(p.get("dir", "export")) == "export"
		var dir_lbl := "出口 →" if is_exp else "← 进口"
		var led_p: Dictionary = sim.ai_ledgers.get(cid, {})
		var net_p: float = float(p.get("net_balance", float(led_p.get("exports_to", 0.0)) - float(led_p.get("imports_from", 0.0))))
		var has_port: bool = (cid in sim.treaty_ports)
		var has_pact: bool = (cid in sim.trade_pacts)
		var has_emb: bool = (cid in sim.embargoes)
		var net_tag: String = "顺差" if net_p > 0.5 else ("逆差" if net_p < -0.5 else "平衡")
		var ptip := "%s · 主营%s「%s」\n双边流量 %.0f · 本周贸易%s %s" % [str(p.get("name", cid)), "出口" if is_exp else "进口", g_name, float(p.get("volume", 0.0)), net_tag, UITheme.money(net_p, true)]

		prim.glass_card(card, UITheme.BRASS_BRIGHT if (has_pact or has_port or p.get("bloc", false)) else UITheme.LINE, true)
		prim.register_button(card, "noop", [], ptip)
		var cmeta: Dictionary = sim.countries.get(cid, {})
		Flags.draw_flag(prim.host, cid, Rect2(card.position.x + 10.0, card.position.y + 10.0, 44.0, 30.0), cmeta)
		var p_gtex: Texture2D = theme.good_texture(p_gid)
		var g_pad := 50.0 if p_gtex != null else 10.0
		if p_gtex != null:
			var g_art := Rect2(card.end.x - 46.0, card.position.y + 8.0, 36.0, 36.0)
			prim.host.draw_texture_rect(p_gtex, g_art, false, Color.WHITE)
			prim.host.draw_rect(g_art, UITheme.GREEN if is_exp else UITheme.BLUE, false, 1.1)

		var pname := str(p.get("name", cid))
		var pnw := theme.measure(pname, 14, "display")
		prim.text(theme.ellipsis(pname, cw - 68.0 - g_pad, 14, "display"), card.position + Vector2(62.0, 22.0), 14, UITheme.BRIGHT, "display", true)
		var tag_x := card.position.x + 62.0 + pnw + 8.0
		var tag_max := card.end.x - g_pad - 4.0
		if bool(p.get("same_currency", false)) and tag_x + 44.0 <= tag_max:
			tag_x += TabHelpers.draw_badge(prim, Vector2(tag_x, card.position.y + 9.0), "同币区", UITheme.BLUE, false, 10, "", 16.0)
		if has_pact and tag_x + 38.0 <= tag_max:
			tag_x += TabHelpers.draw_badge(prim, Vector2(tag_x, card.position.y + 9.0), "商约", UITheme.GREEN, false, 10, "", 16.0)
		if has_port and tag_x + 38.0 <= tag_max:
			tag_x += TabHelpers.draw_badge(prim, Vector2(tag_x, card.position.y + 9.0), "口岸", UITheme.BRASS_BRIGHT, false, 10, "", 16.0)
		if has_emb and tag_x + 38.0 <= tag_max:
			TabHelpers.draw_badge(prim, Vector2(tag_x, card.position.y + 9.0), "禁运", UITheme.RED, true, 10, "", 16.0)

		var sub_x := card.position.x + 62.0
		var sub_y := card.position.y + 30.0
		sub_x += TabHelpers.draw_badge(prim, Vector2(sub_x, sub_y), "%s %s" % [dir_lbl, g_name], UITheme.GREEN if is_exp else UITheme.BLUE, false, 10, "", 17.0)
		sub_x += TabHelpers.draw_badge(prim, Vector2(sub_x, sub_y), "量 %.0f" % float(p.get("volume", 0.0)), UITheme.BRASS_BRIGHT, false, 10, "", 17.0)
		if absf(net_p) >= 1.0 and sub_x + 74.0 <= tag_max:
			TabHelpers.draw_badge(prim, Vector2(sub_x, sub_y), "%s %s" % [net_tag, UITheme.money(net_p, true)], UITheme.GREEN if net_p > 0.0 else UITheme.RED, false, 10, "", 17.0)

		var bw3 := (cw - 28.0) / 3.0
		var btn_y := card.end.y - 31.0
		prim.button(Rect2(card.position.x + 10.0, btn_y, bw3, 24.0), "✓ 口岸" if has_port else "设口岸", has_port, "sign_treaty", [cid, "treaty_port"], "开辟/撤销双边条约口岸 (-25影响，+4威望，降低运力损耗)", "", 11, "default" if has_port else "secondary")
		prim.button(Rect2(card.position.x + 14.0 + bw3, btn_y, bw3, 24.0), "✓ 商约" if has_pact else "签商约", has_pact, "sign_treaty", [cid, "trade_pact"], "签订/解除双边互惠商约 (-15影响)", "", 11, "default" if has_pact else "secondary")
		prim.button(Rect2(card.position.x + 18.0 + bw3 * 2.0, btn_y, bw3, 24.0), "解禁运" if has_emb else "禁运", has_emb, "sign_treaty", [cid, "embargo"], "对其实施贸易禁运 (-10影响)", "", 11, "danger" if has_emb else "secondary")
	main.market_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, body.end.y - 24.0, body.size.x, 22.0), start_row, rows_per, total_rows, "set_market_page", py, sim.trade_partners.size(), cols)


static func _draw_market_forex(main, prim: UIPrimitives, theme: UITheme, area: Rect2) -> void:
	var sim = main.sim
	var compact := area.size.y < 500.0
	var total_fx: float = float(sim.total_forex_value())
	var pz: Dictionary = sim.player_currency_zone()
	var own_cur: String = str(sim.country_currency_code())
	var is_leader: bool = (not pz.is_empty()) and (str(pz.get("leader", "")) == sim.player)
	var mem_cnt: int = Array(pz.get("members", [])).size()

	# Top 4 KPI summary chips for Forex & Currency Zone
	var top_h := 48.0 if compact else 56.0
	var cw4 := (area.size.x - 24.0) * 0.25
	var z_lbl := ("%s (%s)" % [str(pz.get("name", "")), str(pz.get("symbol", ""))]) if not pz.is_empty() else "独立主权货币"
	var z_col := UITheme.GREEN if is_leader else (UITheme.BLUE if not pz.is_empty() else UITheme.MUTED)
	var seig_v: float = float(sim.zone_seigniorage_income)
	var ben_lbl := ("+%s /周" % UITheme.money(seig_v)) if is_leader else ("汇率锚定" if not pz.is_empty() else "自主汇率")
	prim.chip(Rect2(area.position.x, area.position.y, cw4, top_h), "coin", "外汇总储备", UITheme.money(total_fx), UITheme.BRASS_BRIGHT, "我国持有的各国可兑换外汇储备总估值")
	prim.chip(Rect2(area.position.x + cw4 + 8.0, area.position.y, cw4, top_h), "globe", "所属货币区", z_lbl, z_col, "同一货币区成员国共用货币、跨境结算零汇损")
	prim.chip(Rect2(area.position.x + (cw4 + 8.0) * 2.0, area.position.y, cw4, top_h), "people", "同区成员国", "%d 国共用" % maxi(1, mem_cnt), UITheme.BRIGHT, "与我国共用同一流通货币的主权国家及属国总数")
	prim.chip(Rect2(area.position.x + (cw4 + 8.0) * 3.0, area.position.y, cw4, top_h), "bank", "货币区红利", ben_lbl, UITheme.GREEN if (is_leader and seig_v > 0.0) else UITheme.BLUE, "主导货币区可收取成员国国际铸币税并持续增长外交杠杆")

	# Build sorted currency list (own currency excluded or flagged; sorted by holdings desc)
	var fx_f: String = str(main.get("forex_filter")) if main.get("forex_filter") != null else "all"
	var cur_rows: Array[Dictionary] = []
	for code in Data.WORLD_CURRENCY_ORDER:
		var cspec: Dictionary = Data.WORLD_CURRENCIES[code]
		var is_own: bool = (code == own_cur)
		var hold: float = float(sim.forex_reserves.get(code, 0.0))
		if fx_f == "held" and hold < 1.0:
			continue
		var rate: float = float(sim.forex_rates.get(code, 1.0))
		var flow: float = float(sim.forex_flows.get(code, 0.0))
		var zid: String = str(cspec.get("zone_id", ""))
		var zinfo: Dictionary = sim.currency_zones.get(zid, {})
		var zmems: Array = Array(zinfo.get("members", []))
		cur_rows.append({
			"code": code, "spec": cspec, "hold": hold, "rate": rate, "flow": flow,
			"is_own": is_own, "zinfo": zinfo, "zcnt": zmems.size(),
		})
	cur_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_own) != bool(b.is_own):
			return not bool(a.is_own)
		if not is_equal_approx(float(a.hold), float(b.hold)):
			return float(a.hold) > float(b.hold)
		return float(a.rate) > float(b.rate)
	)

	var hy := area.position.y + top_h + 10.0
	var list_y := TabHelpers.section_header(prim, Rect2(area.position.x, hy, area.size.x, 28.0), "国际外汇储备篮子与央行汇兑 (%d 种主要货币)" % cur_rows.size())
	var cols := 2 if area.size.x >= 720.0 else 1
	var col_gap := 10.0
	var cw := (area.size.x - col_gap * float(cols - 1)) / float(cols)
	var card_h := 94.0 if compact else 108.0
	var stride := card_h + 8.0
	var pager_h := 22.0
	var rows_avail := clampi(int((area.end.y - pager_h - list_y + 8.0) / stride), 2, 6)
	var total_rows := maxi(1, ceili(float(maxi(1, cur_rows.size())) / float(cols)))
	var cur_p: int = int(main.get("forex_page")) if main.get("forex_page") != null else 0
	var page := clampi(cur_p, 0, maxi(0, total_rows - rows_avail))
	var denom_fx := maxf(1.0, total_fx)

	if cur_rows.is_empty():
		var ebox := Rect2(area.position.x, list_y, area.size.x, 72.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("当前筛选下暂无外汇持仓", ebox, 12, UITheme.MUTED)

	for idx in range(page * cols, mini((page + rows_avail) * cols, cur_rows.size())):
		var li := idx - page * cols
		var col := li % cols
		var r_i := int(li / cols)
		var card := Rect2(area.position.x + float(col) * (cw + col_gap), list_y + float(r_i) * stride, cw, card_h)
		if card.end.y > area.end.y - pager_h - 1.0:
			break
		var item: Dictionary = cur_rows[idx]
		var code: String = str(item.code)
		var cspec: Dictionary = item.spec
		var hold: float = float(item.hold)
		var rate: float = float(item.rate)
		var flow: float = float(item.flow)
		var is_own: bool = bool(item.is_own)
		var zinfo: Dictionary = item.zinfo
		var zcnt: int = int(item.zcnt)
		var issuer: String = str(cspec.get("issuer", ""))
		var gold_ok: bool = bool(cspec.get("gold_redeemable", false))
		var share_pct: float = (hold / denom_fx) if total_fx > 1.0 else 0.0
		var m_names: Array[String] = []
		for mc in Array(zinfo.get("members", [])):
			m_names.append(sim.country_name(str(mc)))
		var full_tip := "%s (%s · %s)\n%s\n实时汇率: %.2f× 基准 · 持仓: %s (占 %.0f%%)\n周贸易外汇净流: %s/周\n货币区成员 (%d国): %s" % [
			str(cspec.name), code, str(cspec.symbol), str(cspec.desc), rate,
			UITheme.money(hold), share_pct * 100.0, UITheme.money(flow, true),
			zcnt, "、".join(m_names) if not m_names.is_empty() else sim.country_name(issuer)
		]

		var border_col := UITheme.GREEN if is_own else (UITheme.BRASS_BRIGHT if hold >= 15000.0 else UITheme.LINE)
		prim.glass_card(card, border_col, true)
		prim.register_button(card, "noop", [], full_tip)

		# Top Row: Issuer Flag + Symbol Medallion + Currency Name + Code/Zone Badges + Live FX Rate
		Flags.draw_flag(prim.host, issuer, Rect2(card.position.x + 10.0, card.position.y + 10.0, 34.0, 22.0), sim.countries.get(issuer, {}))
		var sym_c := Vector2(card.position.x + 58.0, card.position.y + 21.0)
		prim.host.draw_circle(sym_c, 11.5, Color(0.11, 0.14, 0.15, 0.96))
		prim.host.draw_arc(sym_c, 11.5, 0.0, TAU, 18, UITheme.BRASS_BRIGHT if gold_ok else UITheme.BLUE, 1.2, true)
		prim.center_text(str(cspec.symbol), Rect2(sym_c - Vector2(12.0, 10.0), Vector2(24.0, 20.0)), 11, UITheme.BRASS_BRIGHT if gold_ok else UITheme.BRIGHT, "numbers")

		var nx := card.position.x + 76.0
		var rate_lbl := "%.2f×" % rate
		var rate_col := UITheme.GREEN if rate >= 1.02 else (UITheme.RED if rate < 0.96 else UITheme.BRIGHT)
		var rate_w := theme.measure(rate_lbl, 11, "numbers") + 16.0
		var rate_x := card.end.x - rate_w - 8.0
		TabHelpers.draw_badge(prim, Vector2(rate_x, card.position.y + 11.0), rate_lbl, rate_col, rate >= 1.04, 10, "", 18.0)

		var cname := str(cspec.name)
		var cnw := theme.measure(cname, 14, "display")
		prim.text(theme.ellipsis(cname, maxf(48.0, rate_x - nx - 6.0), 14, "display"), Vector2(nx, card.position.y + 24.0), 14, UITheme.BRIGHT, "display", true)
		var tx_b := nx + cnw + 6.0
		if tx_b + 38.0 < rate_x:
			tx_b += TabHelpers.draw_badge(prim, Vector2(tx_b, card.position.y + 12.0), code, UITheme.MUTED, false, 10, "", 16.0)
		if is_own and tx_b + 54.0 < rate_x:
			TabHelpers.draw_badge(prim, Vector2(tx_b, card.position.y + 12.0), "本国通货", UITheme.GREEN, true, 10, "", 16.0)
		elif zcnt >= 2 and tx_b + 52.0 < rate_x:
			TabHelpers.draw_badge(prim, Vector2(tx_b, card.position.y + 12.0), "%d国共用" % zcnt, UITheme.BLUE, false, 10, "", 16.0)

		# Middle Row: Holdings Amount + Weekly Flow Pill + Portfolio Share Bar
		var my := card.position.y + (40.0 if compact else 44.0)
		if is_own:
			prim.text("本位结算币 · 计入国库 (%s)" % UITheme.money(sim.treasury), Vector2(card.position.x + 10.0, my + 13.0), 12, UITheme.GREEN)
		else:
			var h_str := UITheme.money(hold)
			var hw := theme.measure(h_str, 15, "numbers")
			prim.text(h_str, Vector2(card.position.x + 10.0, my + 14.0), 15, UITheme.BRASS_BRIGHT if hold >= 1000.0 else UITheme.MUTED, "numbers", true)
			var fx_bx := card.position.x + 10.0 + hw + 8.0
			if absf(flow) >= 10.0:
				var fl_lbl := "%s/周" % UITheme.money(flow, true)
				fx_bx += TabHelpers.draw_badge(prim, Vector2(fx_bx, my + 1.0), fl_lbl, UITheme.GREEN if flow > 0.0 else UITheme.RED, false, 10, "", 16.0)
			var pct_s := "%d%%" % int(round(share_pct * 100.0))
			var pw_s := theme.measure(pct_s, 11, "numbers")
			prim.text(pct_s, Vector2(card.end.x - pw_s - 10.0, my + 13.0), 11, UITheme.MUTED, "numbers")
			var bar_x := maxf(fx_bx + 4.0, card.end.x - 108.0)
			var bar_w := card.end.x - pw_s - 16.0 - bar_x
			if bar_w >= 24.0:
				prim.bar(Rect2(bar_x, my + 6.0, bar_w, 6.0), clampf(share_pct * 2.4, 0.02 if hold > 0.0 else 0.0, 1.0), UITheme.BRASS_BRIGHT if gold_ok else UITheme.BLUE)

		# Bottom Row: Actionable Forex Operations Only (no disabled buttons)
		var btn_y := card.end.y - 29.0
		if is_own:
			var ib := Rect2(card.position.x + 10.0, btn_y, cw - 20.0, 22.0)
			prim.panel(ib, UITheme.INSET, Color(UITheme.GREEN.r, UITheme.GREEN.g, UITheme.GREEN.b, 0.45))
			prim.center_text("本货币区通用本位币 · 与区外贸易自动收付外币", ib, 10, UITheme.GREEN)
		else:
			var can_buy: bool = float(sim.treasury) >= 25000.0
			var can_sell: bool = hold >= 100.0
			var can_gold: bool = gold_ok and hold >= 100.0
			var fx_btns: Array[Dictionary] = []
			if can_buy:
				fx_btns.append({"lbl": "购汇 £25K", "act": "buy_forex", "tip": "动用国库 £25K 购入%s外汇储备" % cname, "style": "primary"})
			if can_sell:
				fx_btns.append({"lbl": "结汇 £25K", "act": "sell_forex", "tip": "按当前汇率抛售最多 £25K %s 回笼国库" % cname, "style": "secondary"})
			if can_gold:
				fx_btns.append({"lbl": "兑金 £25K", "act": "redeem_forex_gold", "tip": "凭%s汇票向海外清算行兑回实体黄金入库（3%%手续费）" % cname, "style": "secondary"})
			if fx_btns.is_empty():
				var ib2 := Rect2(card.position.x + 10.0, btn_y, cw - 20.0, 22.0)
				prim.panel(ib2, UITheme.INSET, UITheme.LINE)
				prim.center_text("国库满 £25K 可购汇 · 银本位不可兑金" if not gold_ok else "国库满 £25K 可购入外汇", ib2, 10, UITheme.MUTED)
			else:
				var fb_gap := 4.0
				var fb_w := (cw - 20.0 - fb_gap * float(fx_btns.size() - 1)) / float(fx_btns.size())
				for fbi in range(fx_btns.size()):
					var fbd: Dictionary = fx_btns[fbi]
					prim.button(Rect2(card.position.x + 10.0 + float(fbi) * (fb_w + fb_gap), btn_y, fb_w, 22.0), str(fbd.lbl), false, str(fbd.act), [code, 25000.0], str(fbd.tip), "", 10, str(fbd.style))

	main.forex_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 22.0, area.size.x, 20.0), page, rows_avail, total_rows, "set_forex_page", list_y, cur_rows.size(), cols)


static func _draw_market_forex_sidebar(main, prim: UIPrimitives, theme: UITheme, sim, sr: Rect2) -> void:
	var sy := TabHelpers.section_header(prim, sr, "本国货币区地位")
	var pz: Dictionary = sim.player_currency_zone()
	var is_leader: bool = (not pz.is_empty()) and (str(pz.get("leader", "")) == sim.player)
	var in_foreign: bool = (not pz.is_empty()) and (not is_leader)

	var my_h := 118.0 if sr.size.y >= 460.0 else 104.0
	var my_box := Rect2(sr.position.x, sy, sr.size.x, my_h)
	prim.glass_card(my_box, UITheme.GREEN if is_leader else (UITheme.BLUE if in_foreign else UITheme.LINE), true)
	var my_mems: Array = Array(pz.get("members", []))
	var m_names: Array[String] = []
	for mc in my_mems:
		m_names.append(sim.country_name(str(mc)))
	var my_tip := ("当前货币区成员 (%d国): " % my_mems.size() + "、".join(m_names)) if not m_names.is_empty() else "当前实行独立货币制度，未加入任何多国货币区。"
	prim.register_button(my_box, "noop", [], my_tip)

	var ztitle := str(pz.get("name", "独立主权货币")) if not pz.is_empty() else "独立主权货币"
	var role_lbl := "主导国" if is_leader else ("成员国" if in_foreign else "独立")
	var role_col := UITheme.GREEN if is_leader else (UITheme.BLUE if in_foreign else UITheme.MUTED)
	prim.text(theme.ellipsis(ztitle, sr.size.x - 76.0, 14, "display"), my_box.position + Vector2(10.0, 21.0), 14, UITheme.BRIGHT, "display", true)
	TabHelpers.draw_badge(prim, Vector2(my_box.end.x - theme.measure(role_lbl, 10, "body") - 22.0, my_box.position.y + 8.0), role_lbl, role_col, is_leader, 10, "", 18.0)

	var bx_m := my_box.position.x + 10.0
	var by_m := my_box.position.y + 32.0
	if not pz.is_empty():
		bx_m += TabHelpers.draw_badge(prim, Vector2(bx_m, by_m), "%s %s" % [str(pz.get("symbol", "")), str(pz.get("currency", ""))], UITheme.BRASS_BRIGHT, false, 10, "", 17.0)
		bx_m += TabHelpers.draw_badge(prim, Vector2(bx_m, by_m), "%d 国共用" % my_mems.size(), UITheme.BLUE, false, 10, "", 17.0)
		if is_leader and float(sim.zone_seigniorage_income) > 0.0:
			TabHelpers.draw_badge(prim, Vector2(bx_m, by_m), "+%s/周" % UITheme.money(sim.zone_seigniorage_income), UITheme.GREEN, false, 10, "", 17.0)
	else:
		TabHelpers.draw_badge(prim, Vector2(bx_m, by_m), "自主汇率 · 无同盟成员", UITheme.MUTED, false, 10, "", 17.0)

	var mem_preview := ("共用国: " + "、".join(m_names)) if not m_names.is_empty() else "建立本国货币区可吸纳属国与盟友共用本币"
	prim.text(theme.ellipsis(mem_preview, my_box.size.x - 20.0, 11, "body"), my_box.position + Vector2(10.0, 68.0), 11, UITheme.TEXT)

	if is_leader:
		# Find best eligible invite candidate right inside the status card footer or separate row
		var best_cand := ""
		var best_score := -1.0
		for cid in sim.countries:
			var scid: String = str(cid)
			if scid == sim.player or sim.is_country_extinct(scid) or (scid in my_mems):
				continue
			var cmeta: Dictionary = sim.countries[scid]
			if bool(cmeta.get("decentralized", false)):
				continue
			var is_sub: bool = str(cmeta.get("subject_of", "")) == sim.player
			var in_b: bool = scid in sim.power_bloc.get("members", [])
			var is_a: bool = scid in sim.alliances
			var rel: int = int(sim.relations.get(scid, 0))
			var lev: float = float(sim.country_leverage.get(scid, 0.0))
			if is_sub or in_b or is_a or rel >= 30 or lev >= 40.0:
				var sc := (200.0 if is_sub else 0.0) + (120.0 if in_b else 0.0) + float(rel) + lev + float(cmeta.get("prestige", 0.0)) * 0.2
				if sc > best_score:
					best_score = sc
					best_cand = scid
		if best_cand != "":
			prim.button(Rect2(my_box.position.x + 10.0, my_box.end.y - 30.0, my_box.size.x - 20.0, 23.0), "吸纳 %s 加入本币区 (15影)" % sim.country_name(best_cand).left(5), false, "invite_currency_zone", [best_cand], "消耗 15 影响力邀请 %s 加入本货币区并共用本币" % sim.country_name(best_cand), "", 10, "primary")
		else:
			var nb := Rect2(my_box.position.x + 10.0, my_box.end.y - 28.0, my_box.size.x - 20.0, 20.0)
			prim.panel(nb, UITheme.INSET, UITheme.LINE)
			prim.center_text("提升他国关系≥30或杠杆≥40%可吸纳加入", nb, 10, UITheme.MUTED)
	else:
		if in_foreign:
			var bw2 := (my_box.size.x - 26.0) * 0.5
			prim.button(Rect2(my_box.position.x + 10.0, my_box.end.y - 30.0, bw2, 23.0), "建本国币区(25权)", false, "create_currency_zone", [], "耗 25 权威与 20 影响力创立本国主导的货币区", "", 10, "primary")
			prim.button(Rect2(my_box.position.x + 16.0 + bw2, my_box.end.y - 30.0, bw2, 23.0), "退出货币区(20权)", false, "leave_currency_zone", [], "耗 20 权威退出当前货币区，恢复货币独立", "", 10, "danger")
		else:
			prim.button(Rect2(my_box.position.x + 10.0, my_box.end.y - 30.0, my_box.size.x - 20.0, 23.0), "创立本国货币区 (25权威 · 20影)", false, "create_currency_zone", [], "建立以我国为主导的货币区，自动吸纳属国并获取铸币红利", "", 10, "primary")
	sy = my_box.end.y + 10.0

	# Section 2: Global Currency Zones Directory (multi-country shared currencies)
	var zlist: Array[Dictionary] = []
	for zid in sim.currency_zones:
		var z: Dictionary = sim.currency_zones[zid]
		var zm: Array = Array(z.get("members", []))
		if zm.is_empty():
			continue
		var comb_p: float = 0.0
		for mc in zm:
			var scid: String = str(mc)
			comb_p += float(sim.prestige) if scid == sim.player else float(sim.countries.get(scid, {}).get("prestige", 10.0))
		zlist.append({"zid": str(zid), "z": z, "cnt": zm.size(), "pres": comb_p})
	zlist.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.cnt) != int(b.cnt):
			return int(a.cnt) > int(b.cnt)
		return float(a.pres) > float(b.pres)
	)

	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "世界多国货币区 (%d)" % zlist.size())
	var zrow_h := 52.0
	var zstride := 56.0
	var zpager_h := 26.0
	var z_per := clampi(int((sr.end.y - zpager_h - sy + 4.0) / zstride), 2, 8)
	var z_total := zlist.size()
	var cur_zp: int = int(main.get("zone_page")) if main.get("zone_page") != null else 0
	var zpage := clampi(cur_zp, 0, maxi(0, z_total - z_per))
	var my_zid: String = str(sim.country_zone_id())
	var z_top_y := sy

	for zi in range(zpage, mini(zpage + z_per, zlist.size())):
		if sy + zrow_h > sr.end.y - zpager_h:
			break
		var ze: Dictionary = zlist[zi]
		var zid: String = str(ze.zid)
		var z: Dictionary = ze.z
		var ldr: String = str(z.get("leader", ""))
		var is_mine: bool = (zid == my_zid)
		var zm: Array = Array(z.get("members", []))
		var znames: Array[String] = []
		for mc in zm:
			znames.append(sim.country_name(str(mc)))
		var ztip := "『%s』(%s %s)\n主导国: %s · 共 %d 国共用\n成员国: %s" % [
			str(z.get("name", zid)), str(z.get("symbol", "")), str(z.get("currency", "")),
			sim.country_name(ldr), zm.size(), "、".join(znames)
		]
		var zrect := Rect2(sr.position.x, sy, sr.size.x, zrow_h)
		prim.panel(zrect, Color(0.11, 0.20, 0.16, 0.90) if is_mine else UITheme.CARD, UITheme.GREEN if is_mine else UITheme.LINE)
		prim.register_button(zrect, "noop", [], ztip)
		Flags.draw_flag(prim.host, ldr, Rect2(zrect.position.x + 8.0, zrect.position.y + 8.0, 28.0, 18.0), sim.countries.get(ldr, {}))
		var act_w := 56.0
		var zname := str(z.get("name", zid))
		prim.text(theme.ellipsis(zname, zrect.size.x - act_w - 56.0, 12, "display"), zrect.position + Vector2(42.0, 19.0), 12, UITheme.GREEN if is_mine else UITheme.BRIGHT, "display")
		var sub_x := zrect.position.x + 8.0
		sub_x += TabHelpers.draw_badge(prim, Vector2(sub_x, zrect.position.y + 30.0), "%s·%d国" % [str(z.get("symbol", "")), zm.size()], UITheme.BRASS_BRIGHT if is_mine else UITheme.BLUE, false, 10, "", 16.0)
		var preview_s := "、".join(znames.slice(0, mini(3, znames.size()))) + ("…" if znames.size() > 3 else "")
		prim.text(theme.ellipsis(preview_s, maxf(30.0, zrect.end.x - act_w - sub_x - 10.0), 10, "body"), Vector2(sub_x + 2.0, zrect.position.y + 42.0), 10, UITheme.MUTED)
		if is_mine:
			TabHelpers.draw_badge(prim, Vector2(zrect.end.x - 48.0, zrect.position.y + 16.0), "所在✓", UITheme.GREEN, true, 10, "", 20.0)
		else:
			prim.button(Rect2(zrect.end.x - act_w - 6.0, zrect.position.y + 14.0, act_w, 24.0), "加入", false, "join_currency_zone", [zid], "耗 15 权威并入『%s』（需与主导国关系≥+5或同盟/商约）" % zname, "", 10, "secondary")
		sy += zstride

	if z_total > z_per:
		main.zone_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - zpager_h, sr.size.x, zpager_h), zpage, z_per, z_total, "set_zone_page", z_top_y, zlist.size(), 1)
	else:
		main.zone_page = 0

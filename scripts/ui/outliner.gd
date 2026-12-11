extends RefCounted
## Right-edge stacked translucent Outliner: selected region / national summary, active processes, and Chronicle Ticker.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")


static func panel_rect(vw: float, vh: float) -> Rect2:
	var w: float = 304.0 if vw < 1260.0 else 320.0
	return Rect2(vw - w - 10.0, 108.0, w, maxf(280.0, vh - 118.0))


func draw(main, prim: UIPrimitives, theme: UITheme) -> void:
	if not main.right_panel_open and float(main.get("_outliner_anim")) <= 0.01:
		return
	var sim = main.sim
	var atlas = main.atlas
	if sim == null or atlas == null:
		return

	var view := (prim.host as Control).size if (prim.host is Control and (prim.host as Control).size.x > 0.0) else Vector2(1600.0, 1000.0)
	var pr := panel_rect(view.x, view.y)
	var x := pr.position.x
	var w := pr.size.x
	var y := pr.position.y
	var bottom_limit := view.y - 10.0
	var compact := view.y < 820.0

	# Victoria 3 sleek translucent right-docked Outliner column backdrop
	var back_r := Rect2(x - 2.0, y - 2.0, w + 4.0, bottom_limit - y + 4.0)
	prim.host.draw_rect(Rect2(back_r.position + Vector2(-3.0, 3.0), back_r.size), Color(0.01, 0.015, 0.02, 0.36))
	prim.host.draw_rect(back_r, Color(0.088, 0.112, 0.118, 0.90))
	prim.host.draw_rect(back_r, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.44), false, 1.1)
	prim.host.draw_line(Vector2(back_r.position.x + 2.0, back_r.position.y + 1.0), Vector2(back_r.end.x - 2.0, back_r.position.y + 1.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.36), 1.0)

	if atlas.selected_id != "":
		var r_sel: Dictionary = atlas.find_region(atlas.selected_id)
		var reg_h := 228.0 if compact else 244.0
		if not r_sel.is_empty():
			var dec_extra := (68.0 if compact else 76.0) if str(r_sel.owner) == sim.player else 0.0
			reg_h = 114.0 + 56.0 + dec_extra + 44.0
		y += _draw_region_card(main, prim, theme, sim, atlas, Rect2(x, y, w, reg_h)) + (6.0 if compact else 8.0)
	else:
		var nat_h := 236.0 if compact else 258.0
		y += _draw_nation_card(main, prim, theme, sim, Rect2(x, y, w, nat_h)) + (6.0 if compact else 8.0)

	var has_mm: bool = not sim.mass_migrations.is_empty()
	var proc_h := clampf(bottom_limit - y - 104.0, 206.0 if has_mm else 188.0, 286.0 if has_mm else 244.0) if compact else (298.0 if has_mm else 252.0)
	y += _draw_processes_card(prim, theme, sim, Rect2(x, y, w, proc_h)) + (6.0 if compact else 8.0)

	var avail_chron := bottom_limit - y
	if avail_chron >= 84.0:
		_draw_chronicle_card(prim, theme, sim, Rect2(x, y, w, avail_chron))


func _draw_region_card(main, prim: UIPrimitives, theme: UITheme, sim, atlas, rect: Rect2) -> float:
	var r: Dictionary = atlas.find_region(atlas.selected_id)
	if r.is_empty():
		return _draw_nation_card(main, prim, theme, sim, Rect2(rect.position.x, rect.position.y, rect.size.x, 260.0))

	prim.glass_card(rect, UITheme.BRASS, true)
	var owner_id: String = r.owner
	var owner_meta: Dictionary = sim.countries.get(owner_id, {})
	Flags.draw_flag(prim.host, owner_id, Rect2(rect.position.x + 12.0, rect.position.y + 10.0, 32.0, 21.0), owner_meta)
	prim.text(theme.ellipsis(r.name, rect.size.x - 168.0, 16, "display"), Vector2(rect.position.x + 52.0, rect.position.y + 25.0), 16, UITheme.BRIGHT, "display", true)

	# Direct State Overview + Focus buttons (Paradox one-click state management)
	prim.button(Rect2(rect.position.x + rect.size.x - 108.0, rect.position.y + 8.0, 52.0, 22.0), "州详情", false, "inspect_state", [r.id], "直接打开本州建筑、人口与政令详情", "", 11, "primary")
	prim.button(Rect2(rect.position.x + rect.size.x - 52.0, rect.position.y + 8.0, 42.0, 22.0), "定位", false, "focus_selected_region", [r.id], "镜头聚焦此州", "", 11, "secondary")
	var split_tag := " [分治领土]" if sim.region_splits.has(r.id) else ""
	var owner_suz: String = sim.suzerain_id(owner_id)
	var suz_tag := " (%s%s)" % [sim.country_name(owner_suz), sim.subject_type_name(owner_id)] if owner_suz != "" else ""
	var r_gdp := float(sim.region_gdp.get(r.id, 0.0))
	var r_va := float(sim.region_va.get(r.id, 0.0))
	var rp: Dictionary = sim.region_pops.get(r.id, {})
	var cul_name := _dominant_tag(rp.get("cultures", []), true)
	prim.text(theme.ellipsis("%s%s%s · 人口 %.2fM · %s" % [owner_meta.get("name", owner_id), suz_tag, split_tag, float(r.population), cul_name if cul_name != "" else r.terrain], rect.size.x - 24.0, 12, "body"), Vector2(rect.position.x + 12.0, rect.position.y + 45.0), 12, UITheme.MUTED)
	var access := float(sim.market_access.get(r.id, 1.0))
	var reg_hdr := Rect2(rect.position.x + 12.0, rect.position.y + 52.0, rect.size.x - 24.0, 32.0)
	prim.register_button(reg_hdr, "noop", [], "tip:region:" + r.id)
	var gdp_label := "年产值 %s (周 +%s) · %s" % [UITheme.money(r_gdp), UITheme.money(r_va), r.resource] if (r.owner == sim.player or r_gdp > 0.0) else "境外估产 %s · %s" % [UITheme.money(float(r.population) * 240000.0), r.resource]
	prim.progress_row(Rect2(rect.position.x + 12.0, rect.position.y + 52.0, rect.size.x - 24.0, 24.0), gdp_label, access, UITheme.BLUE, "通达%d%%" % int(round(access * 100.0)))
	prim.divider(Vector2(rect.position.x + 12.0, rect.position.y + 86.0), rect.size.x - 24.0, 0.35)

	var mig_info: Dictionary = sim.region_migration.get(r.id, {})
	var mig_score := int(round(float(mig_info.get("score", 0.0))))
	var dev_pct := int(round(float(sim.region_devastation.get(r.id, 0.0))))
	prim.text("本地产业架构", Vector2(rect.position.x + 12.0, rect.position.y + 104.0), 13, UITheme.BRASS_BRIGHT)
	var mig_txt := "移民引力 %+d%s" % [mig_score, (" · 战毁%d%%" % dev_pct) if dev_pct >= 1 else ""]
	var mw := theme.measure(mig_txt, 11, "numbers")
	prim.text(mig_txt, Vector2(rect.position.x + rect.size.x - mw - 12.0, rect.position.y + 104.0), 11, UITheme.RED if dev_pct >= 10 else (UITheme.GREEN if mig_score >= 25 else UITheme.MUTED), "numbers")

	var bldgs: Dictionary = sim.buildings[r.id] if sim.buildings.has(r.id) else sim.regions_meta.get(r.id, {}).get("starting_buildings", {})
	var keys := bldgs.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var la := int(bldgs.get(a, 0))
		var lb := int(bldgs.get(b, 0))
		if la != lb:
			return la > lb
		return a < b
	)
	var ly := rect.position.y + 114.0
	if keys.is_empty():
		var empty_r := Rect2(rect.position.x + 12.0, ly, rect.size.x - 24.0, 46.0)
		prim.panel(empty_r, UITheme.INSET, UITheme.LINE)
		prim.center_text("暂无在役产业 · 点击查看州建筑面板", empty_r, 10, UITheme.MUTED)
		prim.register_button(empty_r, "inspect_state", [r.id], "打开州建筑详情面板")
	else:
		var max_tiles := 5
		var t_gap := 6.0
		var t_s := clampf((rect.size.x - 24.0 - t_gap * float(max_tiles - 1)) / float(max_tiles), 42.0, 50.0)
		for i in range(mini(keys.size(), max_tiles)):
			var bid: String = str(keys[i])
			var spec: Dictionary = Data.BUILDINGS.get(bid, {})
			var lvl := int(bldgs[bid])
			var tr := Rect2(rect.position.x + 12.0 + float(i) * (t_s + t_gap), ly, t_s, t_s)
			var pen := float(sim.building_shortage_penalties.get(r.id, {}).get(bid, 0.0))
			var bcol := UITheme.RED if pen >= 0.25 else (UITheme.AMBER if pen >= 0.08 else UITheme.BRASS)
			if lvl >= 2:
				prim.host.draw_rect(Rect2(tr.position + Vector2(2.0, 2.0), tr.size), Color(0.10, 0.12, 0.13, 0.9))
				prim.host.draw_rect(Rect2(tr.position + Vector2(2.0, 2.0), tr.size), UITheme.BRASS_DARK, false, 0.9)
			var ptex := theme.building_texture(bid, str(spec.get("group", "")))
			if ptex != null:
				prim.host.draw_texture_rect(ptex, tr, false, Color.WHITE)
			else:
				prim.panel(tr, UITheme.INSET, bcol)
				theme.icon(prim.host, str(spec.get("icon", "factory")), tr.get_center(), 0.50, UITheme.BRASS)
			prim.host.draw_rect(tr, bcol, false, 1.2)
			prim.register_button(tr, "inspect_state", [r.id], "tip:bld:%s:%s" % [r.id, bid])
			var ldg := Rect2(tr.end.x - 26.0, tr.end.y - 16.0, 24.0, 15.0)
			prim.panel(ldg, Color(0.05, 0.07, 0.08, 0.92), bcol)
			prim.center_text("×%d" % lvl, ldg, 10, UITheme.BRASS_BRIGHT, "numbers")
	ly += 52.0

	if owner_id == sim.player:
		var reg_decs: Array = sim.region_decrees.get(r.id, [])
		var dec_compact := rect.size.y < 290.0
		var dy_hdr := ly + (12.0 if dec_compact else 15.0)
		prim.text("州域政令 (%d 项施行 · 权威 %.0f)" % [reg_decs.size(), sim.authority], Vector2(rect.position.x + 12.0, dy_hdr), 11, UITheme.BRASS_BRIGHT)
		var dec_items := [
			["cut_industry_tax", "工税"],
			["cut_agriculture_tax", "农税"],
			["cut_mining_tax", "矿税"],
			["cut_commerce_tax", "商税"],
			["cut_service_tax", "服税"],
			["cut_household_tax", "民税"],
			["road_maintenance", "道路"],
			["greener_grass", "迁补"],
			["promote_social_mobility", "兴学"],
			["promote_national_values", "同化"],
			["violent_suppression", "宵禁"],
			["emergency_relief", "赈济"],
		]
		var dw := (rect.size.x - 36.0) / 6.0
		var dh := 20.0 if dec_compact else 22.0
		var d_stride := 23.0 if dec_compact else 26.0
		var dy0 := dy_hdr + 8.0
		for di in range(dec_items.size()):
			var did: String = dec_items[di][0]
			var dlbl: String = dec_items[di][1]
			var dspec: Dictionary = Data.DECREES.get(did, {})
			var is_on: bool = did in reg_decs
			var dr := Rect2(rect.position.x + 12.0 + float(di % 6) * (dw + 4.0), dy0 + float(int(di / 6)) * d_stride, dw, dh)
			var dtip := "%s (占 %d 权威): %s" % [str(dspec.get("name", did)), int(dspec.get("auth", 15)), str(dspec.get("desc", ""))]
			prim.button(dr, dlbl, is_on, "toggle_decree", [r.id, did], dtip, "", 9, "default" if is_on else "secondary")

	var half_bw: float = (rect.size.x - 32.0) * 0.5
	var full_bw: float = rect.size.x - 24.0
	if owner_id == sim.player:
		prim.button(Rect2(rect.position.x + 12.0, rect.position.y + rect.size.y - 34.0, half_bw, 24.0), "前往新建产业", false, "switch_tab", ["construction"], "打开建造界面在此州开工", "factory", 11, "primary")
		var infra_b := "rail" if sim.completed_tech.has("railways") else "port"
		var b_name: String = Data.BUILDINGS.get(infra_b, {}).get("name", "港口")
		prim.button(Rect2(rect.position.x + 20.0 + half_bw, rect.position.y + rect.size.y - 34.0, half_bw, 24.0), "+ 建" + b_name, false, "build", [infra_b], "在此州快速排期基建", "", 11)
	elif sim.is_decentralized(owner_id):
		if sim.colonies.has(r.id):
			prim.button(Rect2(rect.position.x + 12.0, rect.position.y + rect.size.y - 34.0, full_bw, 24.0), "放弃拓殖据点 (进度 %.1f%%)" % float(sim.colonies[r.id]), false, "abandon_colony", [r.id], "撤出该松散部落拓殖点", "globe", 11, "danger")
		else:
			prim.button(Rect2(rect.position.x + 12.0, rect.position.y + rect.size.y - 34.0, full_bw, 24.0), "发起殖民拓殖 (£12K·15影)", false, "start_colony", [r.id], "向该松散部落地区派遣殖民开拓队", "globe", 11, "primary")
	else:
		prim.button(Rect2(rect.position.x + 12.0, rect.position.y + rect.size.y - 34.0, half_bw, 24.0), "外交交涉", false, "diplomatic_action", [owner_id], "改善与该国的外交关系", "diplomacy", 11)
		prim.button(Rect2(rect.position.x + 20.0 + half_bw, rect.position.y + rect.size.y - 34.0, half_bw, 24.0), "发起博弈", false, "begin_play", [owner_id, r.id], "围绕该州发起外交博弈索取", "military", 11, "primary")
	return rect.size.y


func _draw_nation_card(_main, prim: UIPrimitives, theme: UITheme, sim, rect: Rect2) -> float:
	prim.glass_card(rect, UITheme.BRASS, true)
	var meta: Dictionary = sim.countries.get(sim.player, {})
	Flags.draw_flag(prim.host, sim.player, Rect2(rect.position.x + 12.0, rect.position.y + 10.0, 32.0, 21.0), meta)
	prim.text(theme.ellipsis("%s · 国家大纲" % meta.get("name", sim.player), rect.size.x - 64.0, 15, "display"), Vector2(rect.position.x + 52.0, rect.position.y + 25.0), 15, UITheme.BRIGHT, "display", true)
	var suz: String = sim.suzerain_id()
	var subs: Array[String] = sim.subject_ids()
	var sub_hint := "点地图州域检视地方产业"
	if suz != "":
		sub_hint = "宗主(%s): %s" % [sim.subject_type_name(), sim.country_name(suz)]
	elif not subs.is_empty():
		sub_hint = "统辖附庸 %d 国 · 点地图检视州域" % subs.size()
	prim.text(theme.ellipsis(sub_hint, rect.size.x - 24.0, 10, "body"), Vector2(rect.position.x + 12.0, rect.position.y + 45.0), 10, UITheme.BRASS_BRIGHT if (suz != "" or not subs.is_empty()) else UITheme.MUTED)
	prim.divider(Vector2(rect.position.x + 12.0, rect.position.y + 54.0), rect.size.x - 24.0, 0.35)

	# Weekly Budget Balance breakdown
	prim.text(theme.ellipsis("周收入 %s · 支出 %s" % [UITheme.money(sim.income), UITheme.money(sim.expenses)], rect.size.x - 24.0, 11, "body"), Vector2(rect.position.x + 12.0, rect.position.y + 72.0), 11, UITheme.TEXT)
	var net_ratio := clampf(0.5 + sim.balance / maxf(sim.income + sim.expenses, 100.0), 0.05, 0.95)
	prim.progress_row(Rect2(rect.position.x + 12.0, rect.position.y + 80.0, rect.size.x - 24.0, 25.0), "每周国库净额", net_ratio, UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED, UITheme.money(sim.balance, true))
	var bloc_str := str(sim.power_bloc.get("name", "未建势力集团")).left(7) if not sim.power_bloc.is_empty() else ("殖民%d" % sim.colonies.size() if not sim.colonies.is_empty() else "无集团")
	var rname := str(sim.ruler.get("name", "执政官"))
	var mig_cnt: int = sim.mass_migrations.size()
	prim.text(theme.ellipsis("%s · 商船%.0f/%.0f · 潮%d · %s" % [rname, sim.convoys_used, sim.convoys, mig_cnt, bloc_str], rect.size.x - 24.0, 10, "numbers"), Vector2(rect.position.x + 12.0, rect.position.y + 120.0), 10, UITheme.BLUE, "numbers", true)

	# Top Interest Groups snapshot
	prim.text("执政院与核心利益集团", Vector2(rect.position.x + 12.0, rect.position.y + 136.0), 11, UITheme.BRASS_BRIGHT)
	var gy := rect.position.y + 143.0
	var max_ig := 3 if rect.size.y < 248.0 else 4
	var bar_w: float = rect.size.x - 166.0
	for i in range(mini(max_ig, Data.GROUPS.size())):
		var gspec: Dictionary = Data.GROUPS[i]
		var app := float(sim.group_approval.get(gspec.name, gspec.approval))
		var ratio := clampf((app + 10.0) / 20.0, 0.08, 0.96)
		var row := Rect2(rect.position.x + 12.0, gy, rect.size.x - 24.0, 18.0)
		prim.text(theme.ellipsis(gspec.name, 104.0, 11, "body"), Vector2(row.position.x, row.position.y + 13.0), 11, UITheme.TEXT)
		prim.bar(Rect2(row.position.x + 110.0, row.position.y + 6.0, bar_w, 6.0), ratio, UITheme.GREEN if app >= 2.0 else (UITheme.RED if app < -1.0 else UITheme.AMBER))
		var app_txt := "%+d" % int(round(app))
		prim.text(app_txt, Vector2(row.position.x + row.size.x - 26.0, row.position.y + 13.0), 11, UITheme.MUTED, "numbers")
		gy += 19.0

	var bwidth: float = (rect.size.x - 32.0) * 0.5
	prim.button(Rect2(rect.position.x + 12.0, rect.position.y + rect.size.y - 32.0, bwidth, 22.0), "财政与市场", false, "switch_tab", ["market"], "查看全球市场与关税", "market", 11, "secondary")
	prim.button(Rect2(rect.position.x + 20.0 + bwidth, rect.position.y + rect.size.y - 32.0, bwidth, 22.0), "内政与立法", false, "switch_tab", ["politics"], "调整政治与法律改革", "politics", 11, "secondary")
	return rect.size.y


func _draw_process_row(prim: UIPrimitives, theme: UITheme, box: Rect2, accent: Color, icon_kind: String, action_tab: String, tip: String, title: String, sub: String, ratio: float, val_txt: String, has_prog: bool, is_alert: bool = false, action_name: String = "switch_tab", action_args: Array = []) -> void:
	var fill := Color(0.21, 0.14, 0.14, 0.90) if is_alert else Color(0.145, 0.172, 0.178, 0.92)
	prim.panel(box, fill, Color(accent.r, accent.g, accent.b, 0.55 if is_alert else 0.36))
	prim.host.draw_rect(Rect2(box.position.x + 1.0, box.position.y + 3.0, 3.0, maxf(4.0, box.size.y - 6.0)), accent)
	var dispatch_args: Array = [action_tab] if (action_name == "switch_tab" and action_args.is_empty()) else action_args
	prim.register_button(box, action_name, dispatch_args, tip)

	var ic_c := Vector2(box.position.x + 21.0, box.get_center().y)
	var ic_r := clampf(box.size.y * 0.28, 10.0, 13.0)
	prim.host.draw_circle(ic_c, ic_r, Color(0.11, 0.135, 0.14, 0.96))
	prim.host.draw_arc(ic_c, ic_r, 0.0, TAU, 18, Color(accent.r, accent.g, accent.b, 0.65), 1.1, true)
	theme.icon(prim.host, icon_kind, ic_c, clampf(ic_r / 24.0, 0.38, 0.52), accent if (has_prog or is_alert) else UITheme.BRASS)

	var tx := box.position.x + 38.0
	var tw := maxf(40.0, box.size.x - 48.0)
	if has_prog:
		var vw := theme.measure(val_txt, 12, "numbers")
		prim.text(theme.ellipsis(title, maxf(28.0, tw - vw - 8.0), 12, "body"), Vector2(tx, box.position.y + 17.0), 12, UITheme.BRIGHT)
		prim.text(val_txt, Vector2(box.end.x - vw - 10.0, box.position.y + 17.0), 12, accent, "numbers", true)
		prim.bar(Rect2(tx, box.position.y + box.size.y - 12.0, tw, 6.0), ratio, accent)
	else:
		prim.text(theme.ellipsis(title, tw - 48.0, 12, "body"), Vector2(tx, box.position.y + box.size.y * 0.43), 12, accent if is_alert else UITheme.TEXT)
		prim.text(theme.ellipsis(sub, tw - 48.0, 11, "body"), Vector2(tx, box.position.y + box.size.y * 0.80), 11, UITheme.MUTED)
		var pill_lbl := "选择 ▸" if is_alert else "前往 ▸"
		var pill_w := theme.measure(pill_lbl, 10, "body") + 12.0
		var pr := Rect2(box.end.x - pill_w - 8.0, box.get_center().y - 9.0, pill_w, 18.0)
		prim.host.draw_rect(pr, Color(accent.r, accent.g, accent.b, 0.20 if is_alert else 0.12))
		prim.host.draw_rect(pr, Color(accent.r, accent.g, accent.b, 0.65 if is_alert else 0.38), false, 1.0)
		prim.center_text(pill_lbl, pr, 10, UITheme.BRIGHT if is_alert else accent.lightened(0.25))


func _draw_processes_card(prim: UIPrimitives, theme: UITheme, sim, rect: Rect2) -> float:
	prim.glass_card(rect, UITheme.BLUE, true)
	prim.text("国家进行中事务", Vector2(rect.position.x + 12.0, rect.position.y + 22.0), 14, UITheme.BRIGHT, "display", true)
	var has_mm: bool = not sim.mass_migrations.is_empty()
	var row_cnt: int = 5 if has_mm else 4
	var compact := rect.size.y < (278.0 if has_mm else 235.0)
	var box_h := clampf((rect.size.y - 42.0) / float(row_cnt) - 4.0, 33.0, 48.0)
	var pitch := box_h + (3.5 if has_mm else (4.0 if compact else 5.0))
	var py := rect.position.y + (30.0 if compact else 34.0)

	# 1. Construction
	var cbox := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
	if not sim.queue.is_empty():
		var item: Dictionary = sim.queue[0]
		var qbid_o: String = str(item.get("building", ""))
		var bname: String = str(Data.BUILDINGS.get(qbid_o, {}).get("name", qbid_o))
		var is_refit_o: bool = str(item.get("kind", "build")) == "refit"
		var pct := float(item.get("cp_done", item.progress)) / maxf(float(item.get("cp_cost", item.weeks)), 1.0)
		var lbl_o: String = ("改装: %s→%s (%s)" % [bname, str(Data.sector_pm_info(qbid_o, str(item.get("target_pm", ""))).get("name", "")), str(item.region_name)]) if is_refit_o else ("建造: %s (%s)" % [bname, str(item.region_name)])
		_draw_process_row(prim, theme, cbox, UITheme.AMBER if is_refit_o else UITheme.BRASS_BRIGHT, "factory", "construction", "打开建造队列", lbl_o, "", pct, "%d/%d周" % [int(item.progress), int(item.weeks)], true)
	else:
		_draw_process_row(prim, theme, cbox, UITheme.BRASS, "factory", "construction", "点击安排国家产业或铁路建设", "建造队列 · 空闲", "0 项在建 · 安排产业/铁路", 0.0, "", false)
	py += pitch

	# 2. Research
	var rbox := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
	if sim.research != "" and Data.TECHS.has(sim.research):
		var tspec: Dictionary = Data.TECHS[sim.research]
		var pct := clampf(float(sim.research_progress) / maxf(sim.tech_effective_cost(sim.research), 1.0), 0.0, 1.0)
		_draw_process_row(prim, theme, rbox, UITheme.BLUE, "book", "technology", "打开科技研发树", "科研: " + tspec.name, "", pct, "%d%%" % int(round(pct * 100.0)), true)
	else:
		_draw_process_row(prim, theme, rbox, UITheme.AMBER, "book", "technology", "点击选取下一项科技突破", "未指定研发科技", "创新产出待分配", 0.0, "", false, true)
	py += pitch

	# 3. Law Reform
	var lbox := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
	if sim.reform != "" and Data.LAWS.has(sim.reform):
		var lspec: Dictionary = Data.LAWS[sim.reform]
		var st_len: float = maxf(PoliticsEngine.law_stage_weeks(sim.reform), 1.0)
		var lpct: float = clampf((float(int(sim.reform_stage)) + clampf(float(sim.reform_progress) / st_len, 0.0, 1.0)) / 3.0, 0.0, 1.0)
		_draw_process_row(prim, theme, lbox, UITheme.GREEN, "law", "politics", "打开立法议程", "审议法案: " + lspec.name, "", lpct, "阶段%d/3 · %d%%" % [mini(3, int(sim.reform_stage) + 1), int(roundf(lpct * 100.0))], true)
	else:
		_draw_process_row(prim, theme, lbox, UITheme.GREEN, "law", "politics", "点击推进国家法典与立法", "立法议会 · 休会", "已立现代法 %d 项" % sim.reform_law_count(), 0.0, "", false)
	py += pitch

	# 3b. 内战/分离危机（革命或分离运动酝酿度进入临界即示警）
	var cr_o = sim.get("civil_war_crisis")
	if cr_o is Dictionary and not cr_o.is_empty() and bool(cr_o.get("active", false)):
		var cr_box := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
		var cr_pct_o := clampf(float(cr_o.get("progress", 0.0)), 0.0, 100.0) / 100.0
		var cr_pending: bool = bool(cr_o.get("pending_choice", false))
		_draw_process_row(prim, theme, cr_box, UITheme.RED if cr_pending else UITheme.AMBER, "politics", "politics", "打开危机处置决议面板", "危机: " + str(cr_o.get("label", "国内危机")), "酝酿中" if not cr_pending else "待抉择", cr_pct_o, "%d%%" % int(round(cr_pct_o * 100.0)), true)
		py += pitch
	# 4. Mass Migration Target (when active)
	if has_mm:
		var w0: Dictionary = sim.mass_migrations[0]
		var did: String = str(w0.get("target_region", ""))
		var dnm: String = str(sim.regions_meta.get(did, {}).get("name", w0.get("target_name", did)))
		var cul_z: String = str(w0.get("culture_zh", ""))
		if cul_z == "":
			cul_z = Data.culture_name(str(w0.get("culture", "")))
		var rem_w: int = int(w0.get("remaining_weeks", w0.get("weeks_left", 0)))
		var tot_w: int = maxi(1, int(w0.get("total_weeks", 20)))
		var mpct: float = clampf(float(tot_w - rem_w) / float(tot_w), 0.08, 1.0)
		var mbox := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
		_draw_process_row(prim, theme, mbox, Color("3ec277"), "people", "population", "查看活跃跨国大规模移民潮", "移民潮: %s → %s" % [cul_z, dnm], "", mpct, "余%d周" % rem_w, true, false, "open_migration_view", [])
		py += pitch

	# 5. Conflict or Era Objective
	var fbox := Rect2(rect.position.x + 10.0, py, rect.size.x - 20.0, box_h)
	if not sim.conflict.state.is_empty():
		var cname: String = sim.countries.get(str(sim.conflict.state.get("target", "")), {}).get("name", sim.conflict.state.target)
		var occ := float(sim.conflict.state.get("occupation", 0.0))
		var phase_cn := "谈判" if str(sim.conflict.state.get("phase", "")) == "negotiation" else ("交战" if str(sim.conflict.state.get("phase", "")) == "war" else str(sim.conflict.state.get("phase", "")))
		_draw_process_row(prim, theme, fbox, UITheme.RED, "sword", "military", "检视军事前线", "对 %s 战事 (%s)" % [cname, phase_cn], "", occ / 100.0, "%d%%" % int(round(occ)), true, true)
	else:
		var active_m: Dictionary = Data.ERA_MILESTONES[0]
		var all_done := true
		for m in Data.ERA_MILESTONES:
			var mst: Dictionary = sim.milestone_status(m.id)
			if not bool(mst.get("done", false)):
				active_m = m
				all_done = false
				break
		var cur_st: Dictionary = sim.milestone_status(active_m.id)
		var sub_txt := "全部时代目标已达成 ✓" if all_done else "进度 %s" % str(cur_st.get("progress_text", ""))
		_draw_process_row(prim, theme, fbox, UITheme.BRASS_BRIGHT if all_done else UITheme.BRASS, "laurel", "journal", "查看时代日志", active_m.title, sub_txt, 0.0, "", false)
	return rect.size.y


func _draw_chronicle_card(prim: UIPrimitives, theme: UITheme, sim, rect: Rect2) -> float:
	# Compute actual needed content height so the bottom chronicle never leaves a giant hollow void
	var entry_lines: Array = []
	var max_w := rect.size.x - 46.0
	var line_h := 15.0
	var content_h := 0.0
	var avail_inner := rect.size.y - 72.0
	for i in range(sim.journal.size()):
		var entry = sim.journal[i]
		var date_txt := ""
		var body_txt := ""
		if entry is Dictionary:
			date_txt = str(entry.get("date", ""))
			body_txt = "%s: %s" % [str(entry.get("title", "")), str(entry.get("body", ""))]
		else:
			body_txt = str(entry)
		var wrapped := theme.wrap(body_txt, max_w, 12)
		var take := mini(wrapped.size(), 3)
		var block_h := (15.0 if date_txt != "" else 0.0) + float(take) * line_h + 6.0
		if content_h + block_h > avail_inner and not entry_lines.is_empty():
			break
		entry_lines.append({"date": date_txt, "lines": wrapped.slice(0, take), "latest": i == 0})
		content_h += block_h

	# Determine milestone summary footer if chronicle entries are still sparse early in campaign
	var next_m: Dictionary = {}
	var done_cnt := 0
	for m in Data.ERA_MILESTONES:
		var mst: Dictionary = sim.milestone_status(m.id)
		if bool(mst.get("done", false)):
			done_cnt += 1
		elif next_m.is_empty():
			next_m = {"title": m.title, "prog": str(mst.get("progress_text", ""))}

	var show_footer := false
	var foot_h := 0.0
	var ideal_h := clampf(54.0 + maxf(content_h + 14.0, 56.0), 124.0, rect.size.y)
	var card_rect := Rect2(rect.position.x, rect.position.y, rect.size.x, ideal_h)

	prim.glass_card(card_rect, Color("b8985c"), true)
	prim.text("帝国编年史", Vector2(card_rect.position.x + 12.0, card_rect.position.y + 22.0), 14, UITheme.BRIGHT, "display", true)
	prim.button(Rect2(card_rect.position.x + card_rect.size.x - 68.0, card_rect.position.y + 7.0, 58.0, 22.0), "全卷 ▸", false, "switch_tab", ["journal"], "查看完整历史日志", "", 11, "secondary")

	# Ragged-edge vellum scroll folio nested inside chronicle card
	var folio_y := card_rect.position.y + 34.0
	var folio_h := card_rect.size.y - 42.0 - foot_h
	var folio := Rect2(card_rect.position.x + 8.0, folio_y, card_rect.size.x - 16.0, folio_h)
	prim.paper_card(folio)

	var y := folio.position.y + 20.0
	for blk in entry_lines:
		if y > folio.end.y - 12.0:
			break
		if blk.date != "":
			prim.text(blk.date, Vector2(folio.position.x + 15.0, y), 12, Color("#6b1e16") if blk.latest else Color("#4a3b2a"), "numbers")
			y += 16.0
		for ln in blk.lines:
			if y > folio.end.y - 10.0:
				break
			prim.text(ln, Vector2(folio.position.x + 15.0, y), 12, UITheme.INK if blk.latest else UITheme.INK_MUTED)
			y += line_h
		y += 4.0

	if show_footer:
		var fy := folio.end.y + 6.0
		var fbox := Rect2(card_rect.position.x + 10.0, fy, card_rect.size.x - 20.0, 34.0)
		prim.panel(fbox, Color(0.145, 0.17, 0.175, 0.90), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.38))
		prim.register_button(fbox, "switch_tab", ["journal"], "检视时代日志与历史里程碑")
		var m_lbl := "时代进度 %d/%d" % [done_cnt, Data.ERA_MILESTONES.size()]
		if not next_m.is_empty():
			var short_title := str(next_m.title).replace("时代目标：", "").replace("时代目标:", "").strip_edges()
			m_lbl += " · 下项: %s (%s)" % [short_title, str(next_m.prog)]
		prim.text(theme.ellipsis(m_lbl, fbox.size.x - 16.0, 11, "body"), Vector2(fbox.position.x + 8.0, fbox.position.y + 21.0), 11, UITheme.BRASS_BRIGHT)

	return ideal_h


static func _dominant_tag(m, is_culture: bool) -> String:
	var best_k := ""
	var best_v := -1.0
	if m is Array:
		for item in m:
			if item is Array and item.size() >= 2:
				var v := float(item[1])
				if v > best_v:
					best_v = v
					best_k = str(item[0])
	elif m is Dictionary:
		for k in m:
			var v := float(m[k])
			if v > best_v:
				best_v = v
				best_k = str(k)
	if best_k == "":
		return ""
	return Data.culture_name(best_k) if is_culture else Data.religion_name(best_k)

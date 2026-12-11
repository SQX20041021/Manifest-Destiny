extends RefCounted
## Society drawer tabs: Demographics, Social Movements, Interest Groups, and Parliament Law Reform.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")


static func draw_population(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var s_views := [
		{"id": "overview", "lbl": "人口·思潮集团", "action": "set_society_view", "args": ["overview"], "icon": "population", "tip": "检视人口结构、GDP 曲线、政治运动与 8 大利益集团"},
		{"id": "strata", "lbl": "15阶层·文化", "action": "set_society_view", "args": ["strata"], "icon": "scales", "tip": "查看 15 类职业人数、生活水平与文化宗教构成"},
		{"id": "migration", "lbl": "大规模移民", "action": "set_society_view", "args": ["migration"], "icon": "compass", "badge": str(sim.mass_migrations.size()), "tip": "检视跨国移民潮与各州移民吸引力"},
		{"id": "agitators", "lbl": "人民之声·煽动", "action": "set_society_view", "args": ["agitators"], "icon": "newspaper", "badge": str(sim.agitators.get("active", []).size()), "tip": "延揽或驱逐历史煽动者，扶持或打压利益集团"},
	]
	var loy_share := float(sim.loyalists) / maxf(1.0, float(sim.loyalists + sim.radicals))
	var kpis := [
		{"label": "全国总人口", "value": "%.1fM" % sim.population, "color": UITheme.BRIGHT, "icon": "population", "tip": "tip:pop"},
		{"label": "在业劳动力", "value": "%.1fM" % sim.workforce_pop, "color": UITheme.TEXT, "icon": "hammer", "tip": "tip:pop"},
		{"label": "生活水平 (SoL)", "value": "%.1f" % sim.sol, "color": UITheme.GREEN if sim.sol >= 11.0 else UITheme.BRASS_BRIGHT, "icon": "laurel", "bar": clampf(float(sim.sol) / 25.0, 0.05, 1.0), "tip": "tip:sol"},
		{"label": "识字率 · 资质", "value": "%d%% / %d%%" % [int(round(sim.literacy)), int(round(sim.qualifications_avg * 100.0))], "color": UITheme.BLUE, "icon": "book", "bar": clampf(float(sim.literacy) / 100.0, 0.0, 1.0), "tip": "tip:lit"},
		{"label": "忠诚 / 激进 (万)", "value": "%.0f / %.0f" % [sim.loyalists / 10000.0, sim.radicals / 10000.0], "color": UITheme.RED if sim.radicals > sim.loyalists else UITheme.GREEN, "icon": "alert", "bar": loy_share, "tip": "tip:radicals"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "国民人口、阶层与人民之声", "population", s_views, main.society_view, kpis, [], true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	if main.society_view == "agitators":
		_draw_agitators_view(main, prim, theme, sim, body, sr)
		return
	if main.society_view == "strata":
		_draw_strata_view(main, prim, theme, sim, body, sr)
		return
	if main.society_view == "migration":
		_draw_migration_view(main, prim, theme, sim, body, sr)
		return

	# ── Right Column (Overview): GDP Chart + 5 Political Movements ──
	var ry := TabHelpers.section_header(prim, sr, "GDP 近52周趋势")
	var chart_h := 132.0 if sr.size.y >= 540.0 else 98.0
	var chart := Rect2(sr.position.x, ry, sr.size.x, chart_h)
	prim.panel(chart, UITheme.INSET, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.32))
	prim.text("在业 %.1f 万 · 移民潮 %d 股" % [float(sim.jobs) / 10000.0, sim.mass_migrations.size()], chart.position + Vector2(10.0, 17.0), 11, UITheme.BRASS_BRIGHT, "numbers")
	_draw_gdp_chart(prim, sim.history, Rect2(chart.position.x + 10.0, chart.position.y + 24.0, chart.size.x - 20.0, chart_h - 32.0))
	ry = chart.end.y + 12.0

	ry = TabHelpers.section_header(prim, Rect2(sr.position.x, ry, sr.size.x, sr.end.y - ry), "五大政治运动与社会思潮")
	var movements := [
		{"id": "labor", "name": "劳工运动", "col": UITheme.RED},
		{"id": "reform", "name": "宪政改革", "col": UITheme.BLUE},
		{"id": "royalist", "name": "保皇秩序", "col": UITheme.AMBER},
		{"id": "national", "name": "民族觉醒思潮", "col": UITheme.BRASS_BRIGHT},
		{"id": "abolition", "name": "废奴与人道运动", "col": UITheme.GREEN},
	]
	for mv in movements:
		if ry + 30.0 > sr.end.y:
			break
		var sup_r: float = sim.movement_support(mv.id) / 100.0
		prim.progress_row(Rect2(sr.position.x, ry, sr.size.x, 28.0), mv.name, sup_r, mv.col, "%d%%" % int(round(sup_r * 100.0)))
		ry += 34.0

	if ry + 48.0 <= sr.end.y:
		var sol_box := Rect2(sr.position.x, ry + 6.0, sr.size.x, minf(68.0, sr.end.y - ry - 8.0))
		prim.panel(sol_box, UITheme.INSET, UITheme.LINE)
		prim.text("三阶层生活水平", sol_box.position + Vector2(10.0, 20.0), 12, UITheme.BRASS_BRIGHT, "display")
		prim.text("基层 %.1f · 中产 %.1f · 上层 %.1f" % [sim.sol_lower, sim.sol_middle, sim.sol_upper], sol_box.position + Vector2(10.0, 42.0), 12, UITheme.BRIGHT, "numbers")

	# ── Center Workspace (Overview): 8 Interest Groups Cards ──
	var gy := TabHelpers.section_header(prim, body, "国内八大利益集团势力与政治倾向")
	var cols := 2
	var gw := (body.size.x - 10.0) * 0.5
	var pager_h := 22.0
	var compact := body.size.y < 600.0
	var ig_h := clampf((body.end.y - pager_h - gy - 18.0) / 4.0, 88.0, 148.0)
	var ig_stride := ig_h + 6.0
	var rows_p := clampi(int((body.end.y - pager_h - gy + 6.0) / ig_stride), 2, 4)
	var total_rows := maxi(1, ceili(float(Data.GROUPS.size()) / float(cols)))
	var start_row := clampi(main.pop_ig_page, 0, maxi(0, total_rows - rows_p))
	for i in range(start_row * cols, mini((start_row + rows_p) * cols, Data.GROUPS.size())):
		var local_i := i - start_row * cols
		var g: Dictionary = Data.GROUPS[i]
		var col := local_i % cols
		var row := int(local_i / cols)
		var card := Rect2(body.position.x + float(col) * (gw + 10.0), gy + float(row) * ig_stride, gw, ig_h)
		var ig_col := Color(g.color)
		prim.glass_card(card, ig_col, true)
		var app := int(sim.group_approval.get(g.name, g.approval))
		var clout_pct: int = sim.effective_group_clout(g.name)
		var stance := int(sim.ig_stance.get(g.name, 0))
		var in_gov: bool = str(g.name) in sim.government_igs
		var stance_tag := " ★在朝" if in_gov else ""
		if stance == 1:
			stance_tag += " [扶持]"
		elif stance == -1:
			stance_tag += " [打压]"
		var app_col := UITheme.GREEN if app >= 2 else (UITheme.RED if app < 0 else UITheme.AMBER)
		# Victoria 3 Colored Interest Group Crest Medallion
		var ig_icon_map := {
			"工业家": "factory", "地主": "crown", "知识分子": "book", "乡村民众": "farm",
			"武装力量": "sword", "工会": "hammer", "小市民": "bank", "虔信者": "laurel",
		}
		var med_c := Vector2(card.position.x + 26.0, card.position.y + 24.0)
		prim.host.draw_circle(med_c, 15.0, Color(ig_col.r * 0.35, ig_col.g * 0.35, ig_col.b * 0.35, 0.95))
		prim.host.draw_arc(med_c, 15.0, 0.0, TAU, 24, ig_col, 1.8, true)
		theme.icon(prim.host, str(ig_icon_map.get(g.name, "people")), med_c, 0.48, UITheme.BRIGHT)
		var htx := card.position.x + 48.0
		prim.text(theme.ellipsis(g.name + stance_tag, gw - 186.0, 14, "display"), Vector2(htx, card.position.y + 22.0), 14, UITheme.BRIGHT, "display", true)
		prim.text("势力 %d%%" % clout_pct, card.position + Vector2(card.size.x - 134.0, 22.0), 13, UITheme.BRASS_BRIGHT, "numbers", true)
		prim.text("态度 %+d" % app, card.position + Vector2(card.size.x - 64.0, 22.0), 12, app_col, "numbers")
		prim.bar(Rect2(htx, card.position.y + 30.0, card.end.x - htx - 12.0, 6.0), clampf(float(clout_pct) / 40.0, 0.04, 1.0), ig_col)
		var lines := theme.wrap(g.desc, card.size.x - 24.0, 12 if not compact else 11)
		var max_lines := 2 if ig_h >= 115.0 else 1
		for li in range(mini(max_lines, lines.size())):
			prim.text(lines[li], card.position + Vector2(12.0, 56.0 + float(li) * 18.0), 12 if not compact else 11, UITheme.TEXT)
		if ig_h >= 114.0:
			var app_tier := "忠顺拥护" if app >= 5 else ("满意支持" if app >= 2 else ("温和观望" if app >= 0 else ("心怀不满" if app >= -3 else "激进抵制")))
			var role_lbl := "执政内阁成员" if in_gov else "在野议会集团"
			prim.text("%s · %s" % [app_tier, role_lbl], Vector2(card.position.x + 12.0, card.end.y - 14.0), 11, app_col)
			prim.button(Rect2(card.end.x - 166.0, card.end.y - 31.0, 74.0, 23.0), "扶持 ✓" if stance == 1 else "扶持", stance == 1, "bolster_ig", [g.name, 0 if stance == 1 else 1], "消耗权威扶持该集团扩大势力占比", "", 11, "default" if stance == 1 else "secondary")
			prim.button(Rect2(card.end.x - 86.0, card.end.y - 31.0, 74.0, 23.0), "打压 ✓" if stance == -1 else "打压", stance == -1, "bolster_ig", [g.name, 0 if stance == -1 else -1], "消耗权威打压该集团削弱势力", "", 11, "danger" if stance == -1 else "secondary")
	main.pop_ig_page = TabHelpers.draw_scroll_footer(prim, Rect2(body.position.x, body.end.y - pager_h, body.size.x, pager_h), start_row, rows_p, total_rows, "set_pop_ig_page", gy, Data.GROUPS.size(), cols)


static func _draw_agitators_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	var compact := area.size.y < 620.0
	var active_ids: Array = sim.agitators.get("active", [])
	var leaders: Dictionary = sim.agitators.get("leaders", {})

	# ── Right Column: Active Agitators ──
	var sy := TabHelpers.section_header(prim, sr, "国内活跃煽动者 (%d / 3)" % active_ids.size())
	var rule_strip := Rect2(sr.position.x, sy, sr.size.x, 32.0)
	prim.panel(rule_strip, UITheme.INSET, UITheme.BRASS)
	prim.text("权威 %.0f · 煽动者主推法案：领袖 +8%% / 非领袖 +3%%" % sim.authority, rule_strip.position + Vector2(10.0, 20.0), 11, UITheme.BRIGHT)
	sy += 38.0
	if active_ids.is_empty():
		var ebox := Rect2(sr.position.x, sy, sr.size.x, 82.0)
		prim.panel(ebox, UITheme.INSET, UITheme.LINE)
		prim.center_text("国内暂无活跃煽动者\n可从中央名录延揽入国", ebox, 12, UITheme.MUTED)
	else:
		var ah := clampf((sr.end.y - sy - 20.0) / 3.0 - 8.0, 96.0, 152.0)
		for ai in range(mini(3, active_ids.size())):
			var ag_id: String = str(active_ids[ai])
			var spec: Dictionary = {}
			for ag in Data.AGITATORS:
				if ag.id == ag_id:
					spec = ag
					break
			if spec.is_empty():
				continue
			var acard := Rect2(sr.position.x, sy, sr.size.x, ah)
			var is_ldr: bool = leaders.has(ag_id)
			prim.glass_card(acard, UITheme.BRASS_BRIGHT if is_ldr else UITheme.BLUE, true)
			var law_name: String = str(Data.LAWS.get(spec.law, {}).get("name", spec.law))
			prim.text(theme.ellipsis("%s · %s" % [spec.name, spec.ig], acard.size.x - 20.0, 13, "display"), acard.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display", true)
			prim.text("主推《%s》（支持 +%d%%）%s" % [law_name, 8 if is_ldr else 3, " ★领袖" if is_ldr else ""], acard.position + Vector2(10.0, 38.0), 11, UITheme.GREEN if is_ldr else UITheme.BRASS_BRIGHT)
			if ah >= 118.0:
				var blines := theme.wrap(spec.bio, acard.size.x - 20.0, 11)
				if not blines.is_empty():
					prim.text(blines[0], acard.position + Vector2(10.0, 56.0), 11, UITheme.MUTED)
			var bw := (acard.size.x - 24.0) * 0.62
			var by := acard.end.y - 30.0
			if is_ldr:
				prim.button(Rect2(acard.position.x + 10.0, by, bw, 24.0), "核心领袖 ✓", true, "", [], "已担任该利益集团核心领袖", "", 11, "default")
			else:
				prim.button(Rect2(acard.position.x + 10.0, by, bw, 24.0), "任命领袖(-15)", false, "grant_agitator_leadership", [ag_id], "任命为利益集团领袖以强化提案支持", "", 11, "primary")
			prim.button(Rect2(acard.position.x + 14.0 + bw, by, acard.size.x - 24.0 - bw, 24.0), "驱逐", false, "exile_agitator", [ag_id], "驱逐出境：+2威望，但激进派略增", "", 11, "danger")
			sy += ah + 8.0

	# ── Center Section 1: 8 IG Bolster/Suppress Controls (2 cols x 4 rows) ──
	var gy := TabHelpers.section_header(prim, area, "利益集团姿态调控 (切换扶持/打压耗 10 权威)")
	var gw := (area.size.x - 10.0) * 0.5
	var ig_h := 34.0 if compact else 38.0
	var ig_stride := ig_h + 4.0
	for i in range(Data.GROUPS.size()):
		var g: Dictionary = Data.GROUPS[i]
		var col := i % 2
		var row := int(i / 2)
		var card := Rect2(area.position.x + float(col) * (gw + 10.0), gy + float(row) * ig_stride, gw, ig_h)
		var stance := int(sim.ig_stance.get(g.name, 0))
		prim.panel(card, UITheme.CARD, Color(g.color) if stance != 0 else UITheme.LINE)
		prim.text(theme.ellipsis("%s (%d%%)" % [g.name, sim.effective_group_clout(g.name)], gw - 134.0, 12, "body"), card.position + Vector2(10.0, ig_h * 0.5 + 4.0), 12, UITheme.BRIGHT, "body", true)
		var bx := card.end.x - 126.0
		var bh := 24.0 if not compact else 22.0
		var by_off := (ig_h - bh) * 0.5
		prim.button(Rect2(bx, card.position.y + by_off, 38.0, bh), "扶持", stance == 1, "bolster_ig", [g.name, 1], "扶持『%s』势力+25%%并提升态度" % g.name, "", 11, "default" if stance == 1 else "secondary")
		prim.button(Rect2(bx + 41.0, card.position.y + by_off, 38.0, bh), "中立", stance == 0, "bolster_ig", [g.name, 0], "恢复对该集团中立姿态", "", 11, "default" if stance == 0 else "secondary")
		prim.button(Rect2(bx + 82.0, card.position.y + by_off, 38.0, bh), "打压", stance == -1, "bolster_ig", [g.name, -1], "打压『%s』势力-28%%并降低好感" % g.name, "", 11, "danger" if stance == -1 else "secondary")

	# ── Center Section 2: Available Agitators ──
	var avail: Array = sim.available_agitators()
	avail.sort_custom(func(a, b):
		var a_nat: int = 1 if sim.player in a.countries else 0
		var b_nat: int = 1 if sim.player in b.countries else 0
		if a_nat != b_nat:
			return a_nat > b_nat
		return int(a.pop) > int(b.pop)
	)
	var av_top := gy + 4.0 * ig_stride + 12.0
	var av_y := TabHelpers.section_header(prim, Rect2(area.position.x, av_top, area.size.x, area.end.y - av_top), "可延揽历史煽动者 (%d 位符合时代与国情条件)" % avail.size())
	if avail.is_empty():
		var e2 := Rect2(area.position.x, av_y, area.size.x, 70.0)
		prim.panel(e2, UITheme.INSET, UITheme.LINE)
		prim.center_text("随年代推进，更多世界著名思想家与社会活动家将出现在此名录中", e2, 12, UITheme.MUTED)
	else:
		var auth_need := 10 if "censorship" in sim.passed_laws else 15
		var avail_h := maxf(96.0, area.end.y - 34.0 - av_y)
		var v_h := 104.0 if avail_h >= 220.0 else 90.0
		var v_stride := v_h + 6.0
		var rows_p := clampi(int((avail_h + 6.0) / v_stride), 1, 5)
		var total_rows := maxi(1, ceili(float(avail.size()) / 2.0))
		var start_row := clampi(main.agitator_page, 0, maxi(0, total_rows - rows_p))
		for vi in range(start_row * 2, mini((start_row + rows_p) * 2, avail.size())):
			var local_vi := vi - start_row * 2
			var ag: Dictionary = avail[vi]
			var vc := local_vi % 2
			var vr := int(local_vi / 2)
			var vcard := Rect2(area.position.x + float(vc) * (gw + 10.0), av_y + float(vr) * v_stride, gw, v_h)
			if vcard.end.y > area.end.y - 32.0:
				break
			var is_native: bool = sim.player in ag.countries
			prim.glass_card(vcard, UITheme.BRASS if is_native else UITheme.LINE, true)
			prim.text("%s · %s" % [ag.name, ag.ig], vcard.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display", true)
			var lnm: String = str(Data.LAWS.get(ag.law, {}).get("name", ag.law))
			prim.text("%s · 诉求《%s》" % [ag.ideology, lnm], vcard.position + Vector2(10.0, 38.0), 11, UITheme.BRASS_BRIGHT if is_native else UITheme.MUTED)
			var b_lines := theme.wrap(ag.bio, vcard.size.x - 20.0, 11)
			var bio_rows := 2 if v_h >= 100.0 else 1
			for bi in range(mini(bio_rows, b_lines.size())):
				var bw_lim := vcard.size.x - (128.0 if bi >= bio_rows - 1 else 20.0)
				prim.text(theme.ellipsis(b_lines[bi], bw_lim, 11, "body"), vcard.position + Vector2(10.0, 56.0 + float(bi) * 16.0), 11, UITheme.TEXT)
			prim.button(Rect2(vcard.end.x - 116.0, vcard.end.y - 30.0, 106.0, 24.0), "延揽 (-%d权)" % auth_need, false, "invite_agitator", [ag.id], ag.bio, "", 11, "primary")
		main.agitator_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, rows_p, total_rows, "set_agitator_page", av_y, avail.size(), 2)


static func _draw_gdp_chart(prim: UIPrimitives, history: Array, area: Rect2) -> void:
	prim.host.draw_rect(area, Color(0.05, 0.08, 0.09, 0.75))
	prim.host.draw_line(Vector2(area.position.x, area.position.y + area.size.y * 0.5), Vector2(area.position.x + area.size.x, area.position.y + area.size.y * 0.5), Color(1, 1, 1, 0.06), 1.0)
	if history.size() < 2:
		prim.center_text("推进数周后将生成 GDP 历史走势曲线", area, 11, UITheme.MUTED)
		return
	var min_v := float(history[0])
	var max_v := float(history[0])
	for v in history:
		min_v = minf(min_v, float(v))
		max_v = maxf(max_v, float(v))
	var span := maxf(max_v - min_v, max_v * 0.1 + 1.0)
	var pts := PackedVector2Array()
	for i in range(history.size()):
		var t := float(i) / float(maxi(1, history.size() - 1))
		var norm := (float(history[i]) - min_v) / span
		pts.append(Vector2(area.position.x + t * area.size.x, area.position.y + area.size.y - 6.0 - norm * (area.size.y - 12.0)))
	prim.host.draw_polyline(pts, UITheme.BRASS_BRIGHT, 2.0, true)
	prim.text(UITheme.money(max_v), area.position + Vector2(4.0, 11.0), 10, UITheme.MUTED, "numbers")
	prim.text(UITheme.money(min_v), Vector2(area.position.x + 4.0, area.position.y + area.size.y - 4.0), 10, UITheme.MUTED, "numbers")


static func _draw_coalition_and_institutions_view(main, prim: UIPrimitives, theme: UITheme, area: Rect2, sr: Rect2) -> void:
	var sim = main.sim
	var leg: int = sim.legitimacy()
	var leg_col: Color = UITheme.GREEN if leg >= 75 else (UITheme.BRASS_BRIGHT if leg >= 50 else (UITheme.AMBER if leg >= 25 else UITheme.RED))

	# ── Right Column: Head of State, Legitimacy & 8 IG Cabinet Seats ──
	var has_heir: bool = sim.get("heir") is Dictionary and not sim.heir.is_empty()
	var sy := TabHelpers.section_header(prim, sr, "元首与执政内阁 (%d%% %s)" % [leg, sim.legitimacy_tier()])
	var cab := Rect2(sr.position.x, sy, sr.size.x, 102.0 if has_heir else 86.0)
	prim.panel(cab, UITheme.INSET, leg_col)
	var ruler_nm: String = "%s %s · %d岁 (%s)" % [str(sim.ruler.get("title", "元首")), str(sim.ruler.get("name", "执政官")), int(sim.ruler.get("age", 45)), str(sim.ruler.get("trait", "稳健"))]
	prim.text(theme.ellipsis(ruler_nm, cab.size.x - 20.0, 13, "display"), cab.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display", true)
	prim.progress_row(Rect2(cab.position.x + 10.0, cab.position.y + 28.0, cab.size.x - 20.0, 24.0), "内阁合法性指数", float(leg) / 100.0, leg_col, "%d%%" % leg)
	prim.text(theme.ellipsis("理念 %s · 权威%+.0f · 合法%+d · 官僚%+d" % [str(sim.ruler.get("ideology", "温和宪政")), float(sim.ruler.get("auth_mod", 0.0)), int(sim.ruler.get("leg_mod", 0)), int(sim.bureaucracy - sim.bureaucracy_upkeep)], cab.size.x - 20.0, 11, "body"), cab.position + Vector2(10.0, 74.0), 11, UITheme.MUTED)
	if has_heir:
		var h_txt := "继承人：%s %s（%d岁 · %s）" % [str(sim.heir.get("title", "王储")), str(sim.heir.get("name", "继承人")), int(sim.heir.get("age", 20)), str(sim.heir.get("ideology", "正统"))]
		prim.text(theme.ellipsis(h_txt, cab.size.x - 20.0, 10, "body"), cab.position + Vector2(10.0, 92.0), 10, UITheme.BRASS_BRIGHT)
	sy = cab.end.y + 10.0

	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "利益集团内阁席位")
	var row_h := clampf((sr.end.y - sy - 4.0) / float(Data.GROUPS.size()) - 4.0, 32.0, 48.0)
	for gi in range(Data.GROUPS.size()):
		if sy + row_h > sr.end.y:
			break
		var g: Dictionary = Data.GROUPS[gi]
		var gname: String = str(g.name)
		var in_gov: bool = gname in sim.government_igs
		var clout: int = sim.effective_group_clout(gname)
		var app: int = int(sim.group_approval.get(gname, 0))
		var ld: Dictionary = sim.ig_leaders.get(gname, {})
		var ld_name := str(ld.get("name", ""))
		var ld_tip := "切换该集团在阁状态 · 领袖: %s [%s/%s]" % [ld_name, str(ld.get("ideology", "")), str(ld.get("trait", ""))] if ld_name != "" else "切换该利益集团是否参与执政内阁"
		var icard := Rect2(sr.position.x, sy, sr.size.x, row_h)
		prim.panel(icard, UITheme.CARD, UITheme.GREEN if in_gov else UITheme.LINE)
		prim.text(theme.ellipsis("%s%s" % [gname, (" · " + ld_name) if (ld_name != "" and row_h >= 40.0) else ""], sr.size.x - 86.0, 12, "display"), icard.position + Vector2(10.0, 16.0 if row_h >= 40.0 else row_h * 0.5 + 4.0), 12, UITheme.BRIGHT if in_gov else UITheme.TEXT, "display")
		if row_h >= 40.0:
			prim.text("权%d%% · 态度%+d · %s" % [clout, app, "在朝" if in_gov else "在野"], icard.position + Vector2(10.0, 34.0), 10, UITheme.GREEN if in_gov else UITheme.MUTED)
		prim.button(Rect2(icard.end.x - 72.0, icard.position.y + (row_h - 24.0) * 0.5, 64.0, 24.0), "移出" if in_gov else "入阁", in_gov, "toggle_gov_ig", [gname], ld_tip, "", 11, "default" if in_gov else "secondary")
		sy += row_h + 4.0

	# ── Center Workspace: National Institutions Lv.0-5 Grid ──
	var iy_head := TabHelpers.section_header(prim, area, "国家行政机构经费 (0 - 5 档 · 首都编制 %d 人 · 周薪 £%d)" % [sim.institution_jobs, int(sim.institution_wage_bill)])
	var inst_keys: Array = []
	for ik in Data.INSTITUTIONS.keys():
		var ik_max: int = sim.institution_max_level(str(ik))
		if ik_max <= 0 and not bool(sim.institution_built.get(str(ik), false)):
			continue
		inst_keys.append(ik)
	var cols := 2 if area.size.x >= 680.0 else 1
	var cw := (area.size.x - float(cols - 1) * 10.0) / float(cols)
	var card_h := 124.0 if area.size.y >= 620.0 else 108.0
	var stride := card_h + 8.0
	var foot_res := 22.0
	var rows_p := clampi(int((area.end.y - foot_res - iy_head + 8.0) / stride), 2, 5)
	var total_rows := maxi(1, ceili(float(inst_keys.size()) / float(cols)))
	var start_row := clampi(main.inst_page, 0, maxi(0, total_rows - rows_p))
	for ii in range(start_row * cols, mini((start_row + rows_p) * cols, inst_keys.size())):
		var local_i := ii - start_row * cols
		var inst_id: String = str(inst_keys[ii])
		var spec: Dictionary = Data.INSTITUTIONS[inst_id]
		var cur_lvl: int = int(sim.institution_levels.get(inst_id, 0))
		var max_lvl: int = sim.institution_max_level(inst_id)
		var act_law: String = sim.active_law_in_group(str(spec.law_group))
		var law_name: String = str(Data.LAWS.get(act_law, {}).get("name", "未通过对应法案"))
		var col := local_i % cols
		var row := int(local_i / cols)
		var icard := Rect2(area.position.x + float(col) * (cw + 10.0), iy_head + float(row) * stride, cw, card_h)
		if icard.end.y > area.end.y - foot_res + 1.0:
			break
		var is_built: bool = bool(sim.institution_built.get(inst_id, false))
		var build_q: Dictionary = {}
		for q_it in sim.institution_build_queue:
			if str(q_it.get("inst_id", "")) == inst_id:
				build_q = q_it
				break
		var building: bool = not build_q.is_empty()
		var b_cost: float = float(spec.get("build_cost", 20000.0))
		var b_weeks: int = int(spec.get("build_weeks", 8))
		var card_border: Color = UITheme.BRASS if is_built else (UITheme.AMBER if building else UITheme.LINE)
		if is_built and max_lvl <= 0:
			card_border = UITheme.RED
		prim.glass_card(icard, card_border, true)
		var lvl_txt := "经费 %d 档 / 上限 %d" % [cur_lvl, max_lvl]
		if is_built and max_lvl <= 0:
			lvl_txt = "法案已废止"
		elif not is_built:
			lvl_txt = ("施工中 %d 周" % int(build_q.get("weeks_left", 0))) if building else "未设立"
		var lw := theme.measure(lvl_txt, 12, "numbers")
		prim.text(theme.ellipsis(str(spec.name), icard.size.x - lw - 24.0, 14, "display"), icard.position + Vector2(12.0, 22.0), 14, UITheme.BRIGHT, "display")
		prim.text(lvl_txt, Vector2(icard.end.x - lw - 10.0, icard.position.y + 22.0), 12, UITheme.AMBER if (max_lvl == 0 or not is_built) else UITheme.BRASS_BRIGHT, "numbers")
		var funding_txt := "周拨款 £%d · 官僚 %d · %s" % [int(float(spec.get("weekly", 220.0)) * float(cur_lvl)), int(float(spec.get("cost", 10.0)) * float(cur_lvl)), law_name]
		if not is_built:
			funding_txt = "建造 £%d · 工期 %d 周 · 法案: %s" % [int(b_cost), b_weeks, law_name]
		prim.text(theme.ellipsis(funding_txt, icard.size.x - 24.0, 11, "body"), icard.position + Vector2(12.0, 42.0), 11, UITheme.MUTED, "body", true)
		prim.text(theme.ellipsis(str(spec.get("desc", "")), icard.size.x - 24.0, 11, "body"), icard.position + Vector2(12.0, 60.0), 11, UITheme.TEXT, "body", true)
		prim.bar(Rect2(icard.position.x + 12.0, icard.position.y + 68.0, icard.size.x - 24.0, 7.0), float(cur_lvl) / 5.0, UITheme.BLUE if (max_lvl > 0 and is_built) else UITheme.MUTED)
		var bw := (icard.size.x - 28.0) * 0.5
		var btn_y := icard.end.y - 32.0
		var btn_h := 25.0
		if not is_built:
			var full_w := icard.size.x - 24.0
			if building:
				var pb := Rect2(icard.position.x + 12.0, btn_y, full_w, btn_h)
				prim.panel(pb, UITheme.INSET, UITheme.AMBER)
				prim.center_text("施工中 · 尚需 %d 周" % int(build_q.get("weeks_left", 0)), pb, 11, UITheme.AMBER)
			elif max_lvl > 0:
				prim.button(Rect2(icard.position.x + 12.0, btn_y, full_w, btn_h), "在首都动工建造 (£%d · %d周)" % [int(b_cost), b_weeks], false, "build_institution", [inst_id], "在首都兴建该机构总部，落成后即可调节经费档位", "", 11, "primary")
		else:
			var can_dec: bool = cur_lvl > 0
			var can_inc: bool = cur_lvl < max_lvl
			if can_dec and can_inc:
				prim.button(Rect2(icard.position.x + 12.0, btn_y, bw, btn_h), "-1 削减预算", false, "change_institution", [inst_id, -1], "下调一档经费投入", "", 11, "secondary")
				prim.button(Rect2(icard.position.x + 18.0 + bw, btn_y, bw, btn_h), "+1 增加预算", false, "change_institution", [inst_id, 1], "上调一档经费投入", "", 11, "primary")
			elif can_dec:
				prim.button(Rect2(icard.position.x + 12.0, btn_y, icard.size.x - 24.0, btn_h), "-1 削减预算", false, "change_institution", [inst_id, -1], "下调一档经费投入", "", 11, "secondary")
			elif can_inc:
				prim.button(Rect2(icard.position.x + 12.0, btn_y, icard.size.x - 24.0, btn_h), "+1 增加预算", false, "change_institution", [inst_id, 1], "上调一档经费投入", "", 11, "primary")
	main.inst_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, rows_p, total_rows, "set_inst_page", iy_head, inst_keys.size(), cols)


static func _draw_strata_view(_main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	var compact := area.size.y < 600.0
	var tot_pop := maxf(sim.population, 0.01)

	# ── Right Column: Primary Culture, State Religion, Acceptance Tiers & Homelands ──
	var sy := TabHelpers.section_header(prim, sr, "国家主流文化·国教与接纳度")
	var bd: Dictionary = sim.national_culture_religion_breakdown()
	var prim_box := Rect2(sr.position.x, sy, sr.size.x, 50.0)
	prim.panel(prim_box, UITheme.INSET, UITheme.BRASS)
	prim.text(theme.ellipsis("主流文化: %s  ·  国教: %s" % [str(bd.get("primary_culture_names", "-")), str(bd.get("state_religion_name", "-"))], prim_box.size.x - 16.0, 12, "display"), prim_box.position + Vector2(8.0, 19.0), 12, UITheme.BRASS_BRIGHT, "display")
	var acc_pct: int = int(round(float(bd.get("accepted_pop_share", 1.0)) * 100.0))
	var avg_acc: int = int(bd.get("avg_acceptance", 85))
	prim.text(theme.ellipsis("接纳人口占比 %d%% · 均值 %d/100 · %s" % [acc_pct, avg_acc, str(bd.get("heritage_name", "本土传统"))], prim_box.size.x - 16.0, 11, "body"), prim_box.position + Vector2(8.0, 39.0), 11, UITheme.GREEN if acc_pct >= 75 else UITheme.AMBER)
	sy += 56.0

	var cul_list: Array = bd.get("cultures", [])
	var max_culs := 3 if compact else 4
	for ci in range(mini(max_culs, cul_list.size())):
		if sy + 26.0 > sr.end.y - 160.0:
			break
		var c_it: Dictionary = cul_list[ci]
		var pct: float = float(c_it.get("share", 0.0))
		var is_prim: bool = bool(c_it.get("is_primary", false))
		var h_cnt: int = int(c_it.get("homeland_count", 0))
		var h_tag: String = (" · ★%d本土" % h_cnt) if h_cnt > 0 else ""
		var status_tag: String = "主流·100" if is_prim else "%s·%d" % [str(c_it.get("tier_name", "疏离")), int(c_it.get("score", 50))]
		var c_lbl: String = "%s (%s%s)" % [str(c_it.get("name", "")), status_tag, h_tag]
		var c_col := Color(str(c_it.get("color", "dfc07a")))
		prim.progress_row(Rect2(sr.position.x, sy, sr.size.x, 24.0), c_lbl, clampf(pct, 0.02, 1.0), c_col, "%d%%" % int(round(pct * 100.0)))
		sy += 27.0
	sy += 4.0
	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "主要宗教信仰与宗教接纳")
	var rel_list: Array = bd.get("religions", [])
	var max_rels := 2 if compact else 3
	for ri in range(mini(max_rels, rel_list.size())):
		if sy + 26.0 > sr.end.y - 96.0:
			break
		var r_it: Dictionary = rel_list[ri]
		var rpct: float = float(r_it.get("share", 0.0))
		var is_srel: bool = bool(r_it.get("is_state_religion", false))
		var r_tag: String = "国教·%+d" % int(r_it.get("delta", 5)) if is_srel else "%s·%+d" % [str(r_it.get("tier_name", "信仰")), int(r_it.get("delta", 0))]
		var r_lbl: String = "%s (%s)" % [str(r_it.get("name", "")), r_tag]
		var r_col := UITheme.BLUE if is_srel else Color(str(r_it.get("color", "7bb0c4")))
		prim.progress_row(Rect2(sr.position.x, sy, sr.size.x, 24.0), r_lbl, clampf(rpct, 0.02, 1.0), r_col, "%d%%" % int(round(rpct * 100.0)))
		sy += 27.0

	if sy + 88.0 <= sr.end.y:
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy + 4.0, sr.size.x, sr.end.y - sy), "民族宗教法典与地方安定")
		var citizen_law: String = sim.active_law_in_group("citizenship")
		var citizen_name: String = str(Data.LAWS.get(citizen_law, {}).get("name", "族群区隔制"))
		var church_law: String = sim.active_law_in_group("church_and_state")
		var church_name: String = str(Data.LAWS.get(church_law, {}).get("name", "国教体制"))
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "公民 / 宗教法", "%s · %s" % [citizen_name, church_name], UITheme.BRASS_BRIGHT)
		sy += 27.0
		TabHelpers.draw_kpi_row(prim, Rect2(sr.position.x, sy, sr.size.x, 24.0), "平均民族紧张", "%d%%" % int(round(float(sim.get("ethnic_tension_avg")) * 100.0)), UITheme.AMBER)
		sy += 28.0
		var hot_rid := ""
		var hot_v := 0.0
		var et_map: Dictionary = sim.get("ethnic_tension") if sim.get("ethnic_tension") is Dictionary else {}
		for hr in et_map.keys():
			var hv: float = float(et_map[hr])
			if hv > hot_v:
				hot_v = hv
				hot_rid = str(hr)
		if hot_rid != "" and hot_v > 0.22 and sy + 26.0 <= sr.end.y:
			prim.button(Rect2(sr.position.x, sy, sr.size.x, 26.0), "拨款安抚 %s" % str(sim.regions_meta.get(hot_rid, {}).get("name", hot_rid)), false, "conciliate_region", [hot_rid], "拨款 £6,000 与 8 权威安抚少数族群，降低紧张并推进同化", "", 11, "secondary")

	# ── Center Workspace: Victoria 3 Hierarchical Strata Pyramid (上层 -> 中产 -> 基层) ──
	var grid_y := TabHelpers.section_header(prim, area, "全国三大社会阶层金字塔层级（点击或悬停职业检视构成与政治倾向）")
	var pe_sum: Dictionary = sim.pop_economy_summary
	var le: Dictionary = pe_sum.get("lower", {})
	var me: Dictionary = pe_sum.get("middle", {})
	var ue: Dictionary = pe_sum.get("upper", {})
	var dm: Dictionary = pe_sum.get("demo", {})

	var foot_h := 54.0 if area.size.y < 540.0 else 62.0
	var hier_top := grid_y
	var hier_h := maxf(290.0, area.end.y - hier_top - foot_h - 6.0)
	var tier_gap := 6.0 if area.size.y < 540.0 else 10.0

	var tiers := [
		{
			"idx": 2,
			"roman": "Ⅰ",
			"title": "上层阶级 · 精英顶层",
			"color": UITheme.BRASS_BRIGHT,
			"sol": float(sim.sol_upper),
			"econ": ue,
			"width_ratio": 0.72,
			"profs": ["capitalists", "aristocrats"],
			"cols": 2,
		},
		{
			"idx": 1,
			"roman": "Ⅱ",
			"title": "中产阶级 · 专业与政务骨干",
			"color": UITheme.BLUE,
			"sol": float(sim.sol_middle),
			"econ": me,
			"width_ratio": 0.87,
			"profs": ["bureaucrats", "academics", "engineers", "shopkeepers", "clergymen", "officers"],
			"cols": 3,
		},
		{
			"idx": 0,
			"roman": "Ⅲ",
			"title": "基层民众 · 劳动与兵源基座",
			"color": UITheme.GREEN,
			"sol": float(sim.sol_lower),
			"econ": le,
			"width_ratio": 1.00,
			"profs": ["farmers", "machinists", "clerks", "soldiers", "laborers", "peasants", "slaves"],
			"cols": 4,
		},
	]

	var hdr_h := 25.0 if area.size.y < 540.0 else 28.0
	var row_gap := 4.0 if area.size.y < 540.0 else 5.0
	var total_rows := 0
	for td in tiers:
		var ps: Array = td.profs
		var cs: int = int(td.cols)
		total_rows += ceili(float(ps.size()) / float(cs))
	var tier_fixed_h := float(tiers.size()) * (hdr_h + 10.0) + float(tiers.size() - 1) * tier_gap + float(total_rows - tiers.size()) * row_gap
	var child_h := clampf((hier_h - tier_fixed_h) / float(total_rows), 32.0, 68.0)

	var cur_y := hier_top
	for ti in range(tiers.size()):
		var td: Dictionary = tiers[ti]
		var t_col: Color = td.color
		var ps: Array = td.profs
		var cs: int = int(td.cols)
		var n_rows: int = ceili(float(ps.size()) / float(cs))
		var tier_pop := 0.0
		for pk in ps:
			tier_pop += float(sim.pop_strata_totals.get(str(pk), 0.0))
		var tier_share := tier_pop / tot_pop
		var block_w := clampf(area.size.x * float(td.width_ratio), minf(area.size.x, 460.0), area.size.x)
		var block_x := area.position.x + (area.size.x - block_w) * 0.5
		var block_h := hdr_h + 10.0 + float(n_rows) * child_h + float(maxi(0, n_rows - 1)) * row_gap
		var tier_box := Rect2(block_x, cur_y, block_w, block_h)

		# Tier backdrop with subtle hierarchical top/side trim
		var tier_bg := Color(0.085, 0.105, 0.112, 0.94) if ti != 0 else Color(0.115, 0.105, 0.088, 0.94)
		prim.panel(tier_box, tier_bg, Color(t_col.r, t_col.g, t_col.b, 0.58))

		# Parent Header Banner of this Pyramid Layer
		var hdr_r := Rect2(tier_box.position.x + 2.0, tier_box.position.y + 2.0, tier_box.size.x - 4.0, hdr_h)
		prim.host.draw_rect(hdr_r, Color(t_col.r * 0.22 + 0.05, t_col.g * 0.22 + 0.06, t_col.b * 0.22 + 0.07, 0.96))
		prim.host.draw_line(Vector2(hdr_r.position.x, hdr_r.end.y), Vector2(hdr_r.end.x, hdr_r.end.y), Color(t_col.r, t_col.g, t_col.b, 0.55), 1.2)

		var badge_r := Rect2(hdr_r.position.x + 5.0, hdr_r.position.y + 3.0, 22.0, hdr_h - 6.0)
		prim.host.draw_rect(badge_r, Color(t_col.r, t_col.g, t_col.b, 0.22))
		prim.host.draw_rect(badge_r, t_col, false, 1.0)
		prim.center_text(str(td.roman), badge_r, 11, t_col, "display", true)

		var econ_d: Dictionary = td.econ
		var surp_pct := float(econ_d.get("surplus_pct", 0.0))
		var tier_pop_str := "%.2fM" % tier_pop if tier_pop >= 0.05 else "%.1f万" % (tier_pop * 100.0)
		var tier_right := "%s (%.1f%%) · SoL %.1f · 结余 %+.0f%%" % [tier_pop_str, tier_share * 100.0, float(td.sol), surp_pct]
		var tr_w := theme.measure(tier_right, 10, "numbers")
		var hdr_title_w := maxf(90.0, hdr_r.size.x - tr_w - 42.0)
		prim.text(theme.ellipsis(str(td.title), hdr_title_w, 11, "display"), Vector2(badge_r.end.x + 7.0, hdr_r.position.y + hdr_h * 0.5 + 4.0), 11, t_col, "display", true)
		prim.text(tier_right, Vector2(hdr_r.end.x - tr_w - 8.0, hdr_r.position.y + hdr_h * 0.5 + 4.0), 10, UITheme.BRIGHT, "numbers")

		# Hierarchical Tree Trunk & Indented Child Profession Nodes
		var spine_x := tier_box.position.x + 15.0
		var child_x0 := tier_box.position.x + 28.0
		var child_area_w := tier_box.size.x - 36.0
		var child_gap := 6.0
		var cw := (child_area_w - child_gap * float(cs - 1)) / float(cs)
		var cy0 := hdr_r.end.y + 5.0
		var last_branch_y := cy0 + child_h * 0.5
		if n_rows > 1:
			last_branch_y = cy0 + float(n_rows - 1) * (child_h + row_gap) + child_h * 0.5
		prim.host.draw_line(Vector2(spine_x, hdr_r.end.y), Vector2(spine_x, last_branch_y), Color(t_col.r, t_col.g, t_col.b, 0.65), 1.5)

		for ri in range(n_rows):
			var by := cy0 + float(ri) * (child_h + row_gap)
			var mid_y := by + child_h * 0.5
			prim.host.draw_line(Vector2(spine_x, mid_y), Vector2(child_x0 - 2.0, mid_y), Color(t_col.r, t_col.g, t_col.b, 0.65), 1.3)
			prim.host.draw_circle(Vector2(spine_x, mid_y), 2.2, t_col)

		for pi in range(ps.size()):
			var pk := str(ps[pi])
			var spec: Dictionary = Data.POP_TYPES.get(pk, {})
			var cnt_m := float(sim.pop_strata_totals.get(pk, 0.0))
			var nat_share := cnt_m / tot_pop
			var tier_rel := cnt_m / maxf(tier_pop, 0.001)
			var col_i := pi % cs
			var row_i := int(pi / cs)
			var cx := child_x0 + float(col_i) * (cw + child_gap)
			var cy := cy0 + float(row_i) * (child_h + row_gap)
			var c_rect := Rect2(cx, cy, cw, child_h)
			var pcol := Color(str(spec.get("color", "a8b0aa")))
			prim.panel(c_rect, UITheme.CARD, Color(pcol.r, pcol.g, pcol.b, 0.55))
			prim.host.draw_rect(Rect2(c_rect.position.x + 2.0, c_rect.position.y + 4.0, 3.0, c_rect.size.y - 8.0), pcol)

			var val_s := "%.2fM" % cnt_m if cnt_m >= 0.05 else "%.1f万" % (cnt_m * 100.0)
			var vw_p := theme.measure(val_s, 11, "numbers")
			var nm_max_w := maxf(42.0, c_rect.size.x - vw_p - 18.0)
			prim.text(theme.ellipsis(str(spec.get("name", pk)), nm_max_w, 12, "display"), c_rect.position + Vector2(9.0, 15.0), 12, UITheme.BRIGHT, "display")
			prim.text(val_s, Vector2(c_rect.end.x - vw_p - 6.0, c_rect.position.y + 15.0), 11, t_col, "numbers")

			var bar_y := c_rect.position.y + (20.0 if child_h < 42.0 else 22.0)
			prim.bar(Rect2(c_rect.position.x + 9.0, bar_y, c_rect.size.x - 16.0, 4.5), clampf(tier_rel, 0.02, 1.0), pcol)
			if child_h >= 37.0:
				var sub_s := "全国 %.1f%% · 层内 %.0f%%" % [nat_share * 100.0, tier_rel * 100.0]
				prim.text(theme.ellipsis(sub_s, c_rect.size.x - 16.0, 10, "body"), Vector2(c_rect.position.x + 9.0, c_rect.end.y - 5.0), 10, UITheme.MUTED)
			prim.register_button(c_rect, "noop", [], "tip:pop_prof:" + pk)

		if ti < tiers.size() - 1:
			var axis_x := area.position.x + area.size.x * 0.5
			prim.host.draw_line(Vector2(axis_x, cur_y + block_h), Vector2(axis_x, cur_y + block_h + tier_gap), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.72), 2.0)
			prim.host.draw_circle(Vector2(axis_x, cur_y + block_h + tier_gap * 0.5), 3.0, UITheme.BRASS_BRIGHT)

		cur_y += block_h + tier_gap

	var foot := Rect2(area.position.x, area.end.y - foot_h, area.size.x, foot_h)
	prim.paper_card(foot)
	var econ_line := "各层级周净结余: 上层 %+.0f%% (£%.0f/£%.0f) · 中产 %+.0f%% (£%.0f/£%.0f) · 基层 %+.0f%% (£%.0f/£%.0f)" % [
		float(ue.get("surplus_pct", 0.0)), float(ue.get("income_wk", 0.0)), float(ue.get("expense_wk", 0.0)),
		float(me.get("surplus_pct", 0.0)), float(me.get("income_wk", 0.0)), float(me.get("expense_wk", 0.0)),
		float(le.get("surplus_pct", 0.0)), float(le.get("income_wk", 0.0)), float(le.get("expense_wk", 0.0)),
	]
	prim.text(theme.ellipsis(econ_line, foot.size.x - 24.0, 11, "body"), foot.position + Vector2(12.0, 20.0), 11, Color("#1f4d2e") if float(le.get("surplus_pct", 0.0)) >= 0.0 else Color("#8a231c"))
	var demo_line := "人口年变动: 出生 +%.2f%% · 死亡 %.2f%% · 净增长 %+.2f%% · 净移民 %+.2f%% · 跨阶层晋升 %.2f%%" % [
		float(dm.get("birth_yr_pct", 2.4)), float(dm.get("death_yr_pct", 1.8)), float(dm.get("net_yr_pct", 0.6)),
		float(dm.get("migration_yr_pct", 0.0)), float(dm.get("promo_yr_pct", 0.0)),
	]
	prim.text(theme.ellipsis(demo_line, foot.size.x - 24.0, 11, "body"), foot.position + Vector2(12.0, foot_h - 12.0), 11, UITheme.INK_MUTED)


static func _law_cat_icon(cat_s: String) -> String:
	match cat_s:
		"政体原则": return "crown"
		"权力分配": return "congress"
		"经济体制", "金融商法": return "coin"
		"贸易政策": return "sail_ship"
		"税制模式": return "treasury"
		"军制模式": return "sword"
		"教育制度", "言论出版": return "book"
		"公民身份", "移民政策", "奴隶制度": return "people"
		"殖民事务": return "globe"
		"劳工权益": return "hammer"
		_: return "law"


static func _short_ig_name(ig: String) -> String:
	match ig:
		"工业家": return "工业"
		"地主": return "地主"
		"知识分子": return "知识"
		"乡村民众": return "乡村"
		"武装力量": return "武装"
		"工会": return "工会"
		"小市民": return "市民"
		"虔信者": return "虔信"
		_: return ig.left(2)


static func _law_effect_chips(spec: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var d: String = str(spec.get("desc", "")).strip_edges()
	var payload := d
	var c_idx := d.find("：")
	if c_idx < 0:
		c_idx = d.find(":")
	if c_idx >= 0 and c_idx + 1 < d.length():
		payload = d.substr(c_idx + 1).strip_edges()
	payload = payload.trim_suffix("。")
	for part in payload.split("，"):
		for sub in part.split("、"):
			var s := sub.strip_edges()
			if s == "":
				continue
			if s.length() > 14:
				s = s.left(13) + "…"
			out.append(s)
			if out.size() >= 2:
				return out
	return out


static func draw_politics(main, prim: UIPrimitives, theme: UITheme) -> void:
	var sim = main.sim
	var leg_v: int = int(sim.legitimacy())
	var bur_net: int = int(sim.bureaucracy - sim.bureaucracy_upkeep)
	var decree_total_cnt: int = 0
	for _dk in sim.region_decrees:
		var _da = sim.region_decrees[_dk]
		if _da is Array:
			decree_total_cnt += _da.size()
	var has_crisis: bool = sim.get("civil_war_crisis") is Dictionary and not sim.civil_war_crisis.is_empty()
	var party_badge: String = "危机" if has_crisis else ("%d党" % sim.parties.size() if not sim.parties.is_empty() else "")
	var p_views := [
		{"id": "laws", "lbl": "法案·国家法典", "action": "set_politics_view", "args": ["laws"], "icon": "law", "tip": "查看三阶段立法审议进度与 %d 项国家法典" % Data.LAWS.size()},
		{"id": "coalition", "lbl": "元首内阁·机构", "action": "set_politics_view", "args": ["coalition"], "icon": "congress", "tip": "检视国家元首、重组执政内阁并调整行政机构 0-5 级"},
		{"id": "decrees", "lbl": "州域政令总管", "action": "set_politics_view", "args": ["decrees"], "icon": "wax_seal", "badge": "%d" % decree_total_cnt, "tip": "为直辖各州颁布或撤回地方财政与民生政令"},
		{"id": "parties", "lbl": "政党·大选·危机", "action": "set_politics_view", "args": ["parties"], "icon": "congress", "badge": party_badge, "tip": "查看政党联盟、四年大选周期、集团领袖与革命/分离危机"},
	]
	var r_acts: Array = []
	if main.politics_view == "laws":
		for fc in [
			{"id": "全部", "lbl": "全部"},
			{"id": "未颁布", "lbl": "待改"},
			{"id": "经济贸易", "lbl": "经贸"},
			{"id": "社会平权", "lbl": "平权"},
			{"id": "政体军制", "lbl": "政体"},
		]:
			r_acts.append({"lbl": fc.lbl, "action": "set_politics_filter", "args": [fc.id], "active": main.politics_filter == str(fc.id), "tip": "筛选法典门类：" + str(fc.lbl), "w": 54.0})
	var kpis := [
		{"label": "内阁合法性", "value": "%d%%" % leg_v, "color": UITheme.RED if leg_v < 25 else (UITheme.GREEN if leg_v >= 75 else UITheme.BRASS_BRIGHT), "icon": "crown", "bar": float(leg_v) / 100.0, "tip": "执政内阁合法性决定议会法案推进速率与稳定度"},
		{"label": "国家权威点", "value": "%.0f" % sim.authority, "color": UITheme.BLUE, "icon": "wax_seal", "tip": "用于颁布州域政令、征收消费税与扶持/打压集团"},
		{"label": "官僚余量", "value": "%+d" % bur_net, "color": UITheme.RED if bur_net < 0 else UITheme.BRASS_BRIGHT, "icon": "scroll", "tip": "政府行政机构产出扣除机构与疆域维护后的官僚余量"},
		{"label": "行政征税损耗", "value": "-%d%%" % int(round(sim.tax_waste_ratio * 100.0)), "color": UITheme.RED if sim.tax_waste_ratio > 0.0 else UITheme.GREEN, "icon": "scales", "tip": "官僚不足导致的国库税款征管损耗率"},
	]
	var shell: Dictionary = TabHelpers.begin_vic3_page(prim, "国家立法议会与体制改革", "politics", p_views, main.politics_view, kpis, r_acts, true)
	var body: Rect2 = shell.main
	var sr: Rect2 = shell.side

	if main.politics_view == "coalition":
		_draw_coalition_and_institutions_view(main, prim, theme, body, sr)
		return
	if main.politics_view == "decrees":
		_draw_decrees_view(main, prim, theme, sim, body, sr)
		return
	if main.politics_view == "parties":
		_draw_parties_and_crisis_view(main, prim, theme, body, sr)
		return

	# ── Right Column (Laws View): Parliament Active Bill / Debate & Upper House ──
	var leg: int = sim.legitimacy()
	var sy := TabHelpers.section_header(prim, sr, "议会审议状态")
	if sim.reform != "" and Data.LAWS.has(sim.reform):
		var lspec: Dictionary = Data.LAWS[sim.reform]
		var ch_act: Dictionary = PoliticsEngine.law_enactment_chances(sim, sim.reform)
		var stage_len: float = float(ch_act.get("stage_weeks", 18.0))
		var uh: float = PoliticsEngine.upper_house_support(sim, sim.reform)
		var uh_txt: String = "上院支持" if uh > 0.15 else ("否决风险" if uh < -0.15 else "上院中立")
		var uh_col: Color = UITheme.GREEN if uh > 0.15 else (UITheme.RED if uh < -0.15 else UITheme.AMBER)
		var stage_names := ["一读提案 1/3", "二读辩论 2/3", "三读表决 3/3"]
		var st_lbl: String = stage_names[clampi(int(sim.reform_stage), 0, 2)]
		var bill := Rect2(sr.position.x, sy, sr.size.x, 174.0)
		prim.glass_card(bill, UITheme.RED if leg < 25 else UITheme.BRASS_BRIGHT, true)
		prim.text(theme.ellipsis(str(lspec.name), bill.size.x - 84.0, 15, "display"), bill.position + Vector2(12.0, 22.0), 15, UITheme.BRIGHT, "display", true)
		prim.button(Rect2(bill.end.x - 66.0, bill.position.y + 8.0, 56.0, 22.0), "撤回", false, "cancel_law", [], "主动撤回当前议案（主导支持集团好感 -1）", "", 11, "danger")
		var bx_r := bill.position.x + 12.0
		bx_r += TabHelpers.draw_badge(prim, Vector2(bx_r, bill.position.y + 30.0), str(lspec.category), UITheme.BRASS_BRIGHT)
		bx_r += TabHelpers.draw_badge(prim, Vector2(bx_r, bill.position.y + 30.0), st_lbl, UITheme.BLUE)
		if int(sim.reform_stalls) > 0:
			TabHelpers.draw_badge(prim, Vector2(bx_r, bill.position.y + 30.0), "受阻 %d/3" % int(sim.reform_stalls), UITheme.RED)
		# Victoria 3 3-Phase Enactment Segmented Gauge
		var phase_ratio := (float(int(sim.reform_stage)) + clampf(float(sim.reform_progress) / maxf(stage_len, 1.0), 0.0, 1.0)) / 3.0
		TabHelpers.draw_segmented_bar(prim, Rect2(bill.position.x + 12.0, bill.position.y + 54.0, bill.size.x - 24.0, 8.0), phase_ratio, UITheme.RED if leg < 25 else UITheme.GREEN, 3)
		var b2 := bill.position.x + 12.0
		var p_s: float = float(ch_act.get("success", 0.0))
		var p_a: float = float(ch_act.get("advance", 0.0))
		var p_d: float = float(ch_act.get("debate", 0.0))
		var p_st: float = float(ch_act.get("stall", 0.0))
		b2 += TabHelpers.draw_badge(prim, Vector2(b2, bill.position.y + 68.0), "通%d%%" % int(round(p_s)), UITheme.GREEN if p_s >= 30.0 else UITheme.AMBER, true, 10)
		b2 += TabHelpers.draw_badge(prim, Vector2(b2, bill.position.y + 68.0), "进%d%%" % int(round(p_a)), UITheme.BLUE, false, 10)
		b2 += TabHelpers.draw_badge(prim, Vector2(b2, bill.position.y + 68.0), "辩%d%%" % int(round(p_d)), UITheme.BRASS_BRIGHT, false, 10)
		if b2 + 42.0 <= bill.end.x - 8.0:
			TabHelpers.draw_badge(prim, Vector2(b2, bill.position.y + 68.0), "阻%d%%" % int(round(p_st)), UITheme.RED if p_st >= 20.0 else UITheme.MUTED, false, 10)
		var gov_sup_arr: Array = Array(ch_act.get("gov_support_igs", []))
		var gov_opp_arr: Array = Array(ch_act.get("gov_oppose_igs", []))
		var gov_line := ""
		var gov_col := UITheme.MUTED
		if not bool(ch_act.get("has_sponsor", false)):
			gov_line = "⚠ 无在朝集团或运动支持 (极低通过率)"
			gov_col = UITheme.RED
		elif not gov_opp_arr.is_empty():
			gov_line = "内阁掣肘: %s" % "、".join(gov_opp_arr)
			gov_col = UITheme.RED
		elif not gov_sup_arr.is_empty():
			gov_line = "在朝支持: %s" % "、".join(gov_sup_arr)
			gov_col = UITheme.GREEN
		else:
			gov_line = "社会运动推动 · %s" % uh_txt
			gov_col = UITheme.BLUE
		prim.text(theme.ellipsis(gov_line, bill.size.x - 24.0, 11, "body"), bill.position + Vector2(12.0, 104.0), 11, gov_col)
		prim.progress_row(Rect2(bill.position.x + 12.0, bill.position.y + 114.0, bill.size.x - 24.0, 26.0), "本阶段辩论" if leg >= 25 else "合法性不足冻结", clampf(float(sim.reform_progress) / maxf(stage_len, 1.0), 0.0, 1.0), UITheme.RED if leg < 25 else UITheme.BRASS_BRIGHT, "%.1f/%.0f周" % [float(sim.reform_progress), stage_len])
		var out_opp_arr: Array = Array(ch_act.get("out_oppose_igs", []))
		var foot_txt := "%s · 约%d周 · %s" % [uh_txt, int(round(float(ch_act.get("est_total_weeks", stage_len * 3.0)))), ("在野阻挠:" + "、".join(out_opp_arr)) if not out_opp_arr.is_empty() else "无在野剧烈抵制"]
		prim.text(theme.ellipsis(foot_txt, bill.size.x - 24.0, 10, "body"), bill.position + Vector2(12.0, 158.0), 10, uh_col if uh < -0.15 else UITheme.MUTED)
		sy = bill.end.y + 12.0
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "议会修正案协商")
		var ams := [
			{"id": "gradual", "name": "渐进过渡 (受阻 -20%)"},
			{"id": "funded", "name": "专项拨款 £5K (通过 +6%)"},
			{"id": "compromise", "name": "议会妥协 (通+4% 阻-28%)"},
		]
		for am in ams:
			if sy + 32.0 > sr.end.y:
				break
			prim.button(Rect2(sr.position.x, sy, sr.size.x, 30.0), am.name, sim.reform_amendment == am.id, "amend_law", [am.id], "协商修正确保议会通过", "", 12, "default" if sim.reform_amendment == am.id else "secondary")
			sy += 36.0
	else:
		var idle_b := Rect2(sr.position.x, sy, sr.size.x, 128.0)
		prim.glass_card(idle_b, UITheme.RED if leg < 25 else UITheme.LINE, false)
		prim.text("议会休会中", idle_b.position + Vector2(12.0, 24.0), 15, UITheme.BRIGHT, "display")
		var uh_seats: Dictionary = sim.upper_house_seats()
		var uh_total: int = 0
		for sk in uh_seats:
			uh_total += int(uh_seats[sk])
		var ibx := idle_b.position.x + 12.0
		ibx += TabHelpers.draw_badge(prim, Vector2(ibx, idle_b.position.y + 34.0), "法典 %d/%d" % [sim.passed_laws.size(), Data.LAW_GROUPS.size()], UITheme.BRASS_BRIGHT)
		TabHelpers.draw_badge(prim, Vector2(ibx, idle_b.position.y + 34.0), "上院 %d席" % uh_total, UITheme.BLUE)
		prim.progress_row(Rect2(idle_b.position.x + 12.0, idle_b.position.y + 62.0, idle_b.size.x - 24.0, 26.0), "进步改革完成度", float(sim.reform_law_count()) / float(maxi(1, Data.LAW_GROUPS.size())), UITheme.BRASS_BRIGHT, "%d 项" % sim.reform_law_count())
		TabHelpers.draw_badge(prim, Vector2(idle_b.position.x + 12.0, idle_b.end.y - 24.0), "点左侧「提议」启动立法", UITheme.GREEN if leg >= 25 else UITheme.RED)
		sy = idle_b.end.y + 12.0

	# ── Center Workspace (Laws View): Victoria 3 Scannable Law Cards Grid ──
	var active_ags: Array = sim.agitators.get("active", [])
	var law_ids: Array[String] = []
	for lid in Data.LAWS:
		var spec: Dictionary = Data.LAWS[lid]
		var cat: String = str(spec.category)
		match main.politics_filter:
			"未颁布":
				if sim.passed_laws.has(lid):
					continue
			"经济贸易":
				if not (cat in ["贸易政策", "经济体制", "税制模式", "金融商法", "土地制度", "殖民事务"]):
					continue
			"社会平权":
				if not (cat in ["教育制度", "医疗保障", "劳工权益", "公民身份", "移民政策", "社会救济", "妇女地位", "奴隶制度"]):
					continue
			"政体军制":
				if not (cat in ["官僚体系", "权力分配", "政体原则", "警政治安", "政教关系", "军制模式", "言论出版"]):
					continue
		law_ids.append(lid)

	var ly := TabHelpers.section_header(prim, body, "国家法典汇编 (%d 项 · %s)" % [law_ids.size(), main.politics_filter])
	var cols := 2 if body.size.x >= 740.0 else 1
	var lw_gap := 10.0
	var card_w := (body.size.x - float(cols - 1) * lw_gap) / float(cols)
	var card_h := 104.0 if cols == 2 else 94.0
	var stride := card_h + 8.0
	var vis_rows := clampi(int((body.end.y - 26.0 - ly + 8.0) / stride), 2, 7)
	var total_rows := maxi(1, ceili(float(law_ids.size()) / float(cols)))
	var start_row := clampi(main.politics_page, 0, maxi(0, total_rows - vis_rows))

	for i in range(start_row * cols, mini((start_row + vis_rows) * cols, law_ids.size())):
		var li := i - start_row * cols
		var lid: String = law_ids[i]
		var spec: Dictionary = Data.LAWS[lid]
		var card := Rect2(body.position.x + float(li % cols) * (card_w + lw_gap), ly + float(int(li / cols)) * stride, card_w, card_h)
		if card.end.y > body.end.y - 26.0:
			break
		var passed: bool = sim.passed_laws.has(lid)
		var active_bill: bool = sim.reform == lid
		var has_ag_boost := false
		for ag in Data.AGITATORS:
			if ag.id in active_ags and str(ag.law) == lid:
				has_ag_boost = true
				break
		var cur_lid: String = sim.active_law_in_group(Data.law_group_id(lid))
		var cur_name: String = str(Data.LAWS.get(cur_lid, {}).get("name", "未设法典"))
		var ch: Dictionary = PoliticsEngine.law_enactment_chances(sim, lid)
		var succ_v: float = float(ch.get("success", 0.0))
		var adv_v: float = float(ch.get("advance", 0.0))
		var deb_v: float = float(ch.get("debate", 0.0))
		var stall_v: float = float(ch.get("stall", 0.0))
		var est_wks: int = int(round(float(ch.get("est_total_weeks", float(spec.weeks)))))
		var gov_sup_list: Array = Array(ch.get("gov_support_igs", []))
		var gov_opp_list: Array = Array(ch.get("gov_oppose_igs", []))
		var backers_arr: Array = spec.get("backers", [])
		var oppose_arr: Array = spec.get("oppose", [])
		var full_tip := "《%s》 · %s\n%s\n通过 %d%% · 进展 %d%% · 辩论 %d%% · 受阻 %d%%\n在朝支持: %s · 内阁掣肘: %s\n主导: %s · 赞成: %s · 反对: %s\n现行同组: %s · 预计约 %d 周（三阶段）" % [
			str(spec.name), str(spec.category), str(spec.desc),
			int(round(succ_v)), int(round(adv_v)), int(round(deb_v)), int(round(stall_v)),
			"、".join(gov_sup_list) if not gov_sup_list.is_empty() else "无",
			"、".join(gov_opp_list) if not gov_opp_list.is_empty() else "无",
			str(spec.group),
			"、".join(backers_arr) if not backers_arr.is_empty() else "无",
			"、".join(oppose_arr) if not oppose_arr.is_empty() else "无",
			cur_name, est_wks
		]

		prim.glass_card(card, UITheme.GREEN if passed else (UITheme.BRASS_BRIGHT if active_bill else UITheme.LINE), true)
		prim.register_button(card, "noop", [], full_tip)

		var cat_s: String = str(spec.category)
		var cat_col := UITheme.BLUE if cat_s in ["贸易政策", "经济体制", "税制模式", "金融商法", "土地制度", "殖民事务"] else (UITheme.GREEN if cat_s in ["教育制度", "医疗保障", "劳工权益", "公民身份", "移民政策", "社会救济", "妇女地位", "奴隶制度"] else UITheme.BRASS_BRIGHT)
		prim.host.draw_rect(Rect2(card.position.x + 2.0, card.position.y + 3.0, 3.5, card.size.y - 6.0), cat_col)

		# Category medallion icon
		var ic_pos := card.position + Vector2(24.0, 22.0)
		prim.host.draw_circle(ic_pos, 13.0, Color(0.11, 0.14, 0.15, 0.96))
		prim.host.draw_arc(ic_pos, 13.0, 0.0, TAU, 18, Color(cat_col.r, cat_col.g, cat_col.b, 0.65), 1.2, true)
		theme.icon(prim.host, _law_cat_icon(cat_s), ic_pos, 0.48, UITheme.BRIGHT if passed else cat_col)

		# Title + inline category pill (reserve space for right action button)
		var btn_rect := Rect2(card.end.x - 114.0, card.position.y + 8.0, 104.0, 26.0)
		var title_max := card.size.x - 168.0
		var lname := str(spec.name)
		var ltw := theme.measure(lname, 15, "display")
		prim.text(theme.ellipsis(lname, title_max, 15, "display"), card.position + Vector2(44.0, 24.0), 15, UITheme.BRIGHT, "display", true)
		var pill_x := card.position.x + 44.0 + minf(ltw, title_max) + 8.0
		if pill_x + 56.0 < btn_rect.position.x - 4.0:
			pill_x += TabHelpers.draw_badge(prim, Vector2(pill_x, card.position.y + 11.0), cat_s, cat_col)
		if has_ag_boost and pill_x + 48.0 < btn_rect.position.x - 4.0:
			TabHelpers.draw_badge(prim, Vector2(pill_x, card.position.y + 11.0), "★煽动", UITheme.AMBER, true)

		# Action button (exact same action & args)
		if passed:
			prim.button(btn_rect, "✓ 现行生效", true, "", [], "该法案已写入国家法典并生效", "", 11, "default")
		elif active_bill:
			prim.panel(btn_rect, Color(0.28, 0.24, 0.14, 0.9), UITheme.BRASS_BRIGHT)
			prim.center_text("议会审议中", btn_rect, 11, UITheme.BRASS_BRIGHT)
		else:
			prim.button(btn_rect, "提议 (20权威)", false, "enact", [lid], "向议会提交《%s》法案 (通过 %d%% / 受阻 %d%% · 约 %d 周)" % [spec.name, int(round(succ_v)), int(round(stall_v)), est_wks], "", 11, "primary")

		# Middle Row: Top Backer/Opposer IG pills on left + Enactment/Stall % gauge on right
		var ig_x := card.position.x + 14.0
		var ig_y := card.position.y + 42.0
		var sup_area_w := 152.0 if stall_v >= 15.0 else 124.0
		var ig_max_x := card.end.x - sup_area_w - 8.0
		ig_x += TabHelpers.draw_badge(prim, Vector2(ig_x, ig_y), "主·%s" % _short_ig_name(str(spec.group)), UITheme.BRASS_BRIGHT, false, 10, "主导利益集团: %s" % str(spec.group))
		for bi in range(mini(1, backers_arr.size())):
			var bn := _short_ig_name(str(backers_arr[bi]))
			if ig_x + 42.0 > ig_max_x:
				break
			ig_x += TabHelpers.draw_badge(prim, Vector2(ig_x, ig_y), "+%s" % bn, UITheme.GREEN, false, 10, "赞成集团: %s" % str(backers_arr[bi]))
		for oi in range(mini(1, oppose_arr.size())):
			var raw_o := str(oppose_arr[oi])
			var on := _short_ig_name(raw_o)
			var is_gov_opp: bool = raw_o in gov_opp_list
			if ig_x + 46.0 > ig_max_x:
				break
			var o_lbl := ("-%s★" % on) if is_gov_opp else ("-%s" % on)
			var o_tip := ("★在朝内阁掣肘: %s" % raw_o) if is_gov_opp else ("反对集团: %s" % raw_o)
			ig_x += TabHelpers.draw_badge(prim, Vector2(ig_x, ig_y), o_lbl, UITheme.RED, false, 10, o_tip)

		var sup_col := UITheme.GREEN if succ_v >= 30.0 else (UITheme.AMBER if succ_v >= 15.0 else UITheme.RED)
		var sup_txt := "通%d%% 阻%d%%" % [int(round(succ_v)), int(round(stall_v))] if stall_v >= 15.0 else "通%d%%" % int(round(succ_v))
		var stw := theme.measure(sup_txt, 11, "numbers")
		prim.text(sup_txt, Vector2(card.end.x - stw - 10.0, ig_y + 13.0), 11, sup_col, "numbers", true)
		var bar_w := maxf(24.0, sup_area_w - stw - 18.0)
		prim.bar(Rect2(card.end.x - sup_area_w, ig_y + 6.0, bar_w, 6.0), clampf(succ_v / 100.0, 0.02, 1.0), sup_col)

		# Bottom Row: Up to 2 Key Effect Chips + Duration Badge (concise)
		var ex := card.position.x + 14.0
		var ey := card.end.y - 28.0
		var emax_x := card.end.x - 10.0
		var eff_chips := _law_effect_chips(spec)
		var chip_shown := 0
		for ec in eff_chips:
			if chip_shown >= 2:
				break
			var ew := theme.measure(ec, 10, "body") + 16.0
			if ex + ew > emax_x - 64.0:
				break
			ex += TabHelpers.draw_badge(prim, Vector2(ex, ey), ec, UITheme.BRASS if passed else UITheme.BLUE, false, 10)
			chip_shown += 1
		var wk_lbl := "~%d周" % est_wks
		var wkw := theme.measure(wk_lbl, 10, "numbers") + 14.0
		TabHelpers.draw_badge(prim, Vector2(emax_x - wkw, ey), wk_lbl, UITheme.MUTED, false, 10, "预计三阶段合计约 %d 周（基础每阶段 %.0f 周）" % [est_wks, float(ch.get("stage_weeks", float(spec.weeks)))])

	var footer := Rect2(body.position.x, body.end.y - 24.0, body.size.x, 22.0)
	main.politics_page = TabHelpers.draw_scroll_footer(prim, footer, start_row, vis_rows, total_rows, "set_politics_page", ly, law_ids.size(), cols)


static func _draw_migration_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	var compact := area.size.y < 600.0
	# 法律组 id 是 "migration"（见 game_data LAW_GROUPS），先前误用不存在的
	# "migration_policy" 导致移民国策视图永远显示全面开放。
	var mig_law_id: String = sim.active_law_in_group("migration")
	var mig_law_name: String = str(Data.LAWS.get(mig_law_id, {}).get("name", "移民管控"))

	# ── Right Column: Migration Policy & Active Mass Migration Waves ──
	var sy := TabHelpers.section_header(prim, sr, "国策与跨国移民潮 (%d)" % sim.mass_migrations.size())
	var hdr := Rect2(sr.position.x, sy, sr.size.x, 74.0)
	var mig_col := UITheme.RED if mig_law_id == "closed_borders" else (UITheme.BRASS_BRIGHT if mig_law_id == "migration_controls" else UITheme.GREEN)
	var rule_hint := "禁止跨国大规模移民流入，仅限境内低烈度人口迁徙。" if mig_law_id == "closed_borders" else ("仅接纳主流与受容忍文化族群的大规模移民潮。" if mig_law_id == "migration_controls" else "欢迎全球受苦民众赴我高生活水准及高薪州域安家。")
	prim.panel(hdr, UITheme.INSET, mig_col)
	prim.register_button(hdr, "noop", [], "《%s》：%s" % [mig_law_name, rule_hint])
	prim.text("国策:《%s》" % mig_law_name, hdr.position + Vector2(10.0, 20.0), 14, UITheme.BRIGHT, "display")
	var mstatus := "禁跨国流入" if mig_law_id == "closed_borders" else ("接纳容忍文化" if mig_law_id == "migration_controls" else "全面开放接纳")
	var m_bx := hdr.position.x + 10.0
	m_bx += TabHelpers.draw_badge(prim, Vector2(m_bx, hdr.position.y + 32.0), mstatus, mig_col, true)
	TabHelpers.draw_badge(prim, Vector2(m_bx, hdr.position.y + 32.0), "活跃潮 %d 股" % sim.mass_migrations.size(), UITheme.BLUE)
	sy = hdr.end.y + 12.0

	sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "活跃跨国移民目标")
	var waves: Array = sim.mass_migrations
	var active_dest_map: Dictionary = {}
	for aw in waves:
		active_dest_map[str(aw.get("target_region", ""))] = true
	if waves.is_empty():
		var ecard := Rect2(sr.position.x, sy, sr.size.x, 86.0)
		prim.panel(ecard, UITheme.CARD, UITheme.LINE)
		prim.center_text("暂无跨国大规模移民潮\n高生活水平与开放公民权可吸引跨海迁入", ecard, 12, UITheme.MUTED)
	else:
		for wi in range(mini(4, waves.size())):
			if sy + 72.0 > sr.end.y:
				break
			var w: Dictionary = waves[wi]
			var wr := Rect2(sr.position.x, sy, sr.size.x, 70.0)
			var dest_id := str(w.get("target_region", ""))
			var dest_nm := str(sim.regions_meta.get(dest_id, {}).get("name", w.get("target_name", dest_id)))
			var cul_nm: String = str(w.get("culture_zh", ""))
			if cul_nm == "":
				cul_nm = Data.culture_name(str(w.get("culture", "")))
			var origin_cid: String = str(w.get("origin_cid", w.get("source_country", "")))
			var src_nm: String = str(w.get("origin_name", ""))
			if src_nm == "":
				src_nm = sim.country_name(origin_cid) if origin_cid != "" else "海外"
			var rem_w: int = int(w.get("remaining_weeks", w.get("weeks_left", 0)))
			var acc_sc: int = int(w.get("acceptance", 50))
			var abs_k: float = float(w.get("absorbed_k", 0.0))
			prim.glass_card(wr, UITheme.GREEN, true)
			prim.text(theme.ellipsis("%s → %s" % [cul_nm, dest_nm], wr.size.x - 86.0, 13, "display"), wr.position + Vector2(10.0, 20.0), 13, UITheme.BRIGHT, "display")
			prim.text("源自%s · +%.1f千/周 · 余%d周" % [src_nm, float(w.get("weekly_m", 0.0)) * 1000.0, rem_w], wr.position + Vector2(10.0, 40.0), 11, UITheme.GREEN)
			prim.text("接纳度 %d · 累计迁入 %.1f千" % [acc_sc, abs_k], wr.position + Vector2(10.0, 57.0), 10, UITheme.MUTED)
			prim.button(Rect2(wr.end.x - 66.0, wr.position.y + 20.0, 58.0, 26.0), "定位", false, "focus_selected_region", [dest_id], "聚焦该移民目的州", "", 11, "primary")
			sy += 76.0

	# ── Center Workspace: All Owned States by Migration Attraction ──
	var wy := TabHelpers.section_header(prim, area, "全国各州移民吸引力排行榜 (点击《移民安置补助》或定位)")
	var pull_rows: Array = []
	for rid in sim.owners:
		if str(sim.owners[rid]) != sim.player:
			continue
		var mi: Dictionary = sim.region_migration.get(rid, {})
		pull_rows.append({"rid": rid, "score": float(mi.get("score", 0.0)), "net_k": float(mi.get("net_k", 0.0)), "sol": float(sim.region_pops.get(rid, {}).get("sol", sim.sol))})
	pull_rows.sort_custom(func(a, b): return a.score > b.score)

	var cw := (area.size.x - 10.0) * 0.5
	var rh := 66.0 if compact else 76.0
	var rstride := rh + 6.0
	var foot_h := 22.0
	var rows_avail := clampi(int((area.end.y - foot_h - wy + 6.0) / rstride), 2, 10)
	var total_rows := maxi(1, ceili(float(pull_rows.size()) / 2.0))
	var start_row := clampi(main.pop_ig_page, 0, maxi(0, total_rows - rows_avail))
	for pi in range(start_row * 2, mini((start_row + rows_avail) * 2, pull_rows.size())):
		var li := pi - start_row * 2
		var item: Dictionary = pull_rows[pi]
		var rid: String = item.rid
		var rname := str(sim.regions_meta.get(rid, {}).get("name", rid))
		var decs: Array = sim.region_decrees.get(rid, [])
		var has_gg: bool = "greener_grass" in decs
		var is_mm_target: bool = active_dest_map.has(rid)
		var card := Rect2(area.position.x + float(li % 2) * (cw + 10.0), wy + float(int(li / 2)) * rstride, cw, rh)
		if card.end.y > area.end.y - foot_h:
			break
		prim.panel(card, UITheme.CARD, UITheme.GREEN if (has_gg or is_mm_target) else UITheme.LINE)
		var hdr_lbl: String = ("%s [移民目标★]" % rname) if is_mm_target else rname
		prim.text(theme.ellipsis(hdr_lbl, cw - 108.0, 14, "display"), card.position + Vector2(10.0, 22.0), 14, UITheme.GREEN if is_mm_target else UITheme.BRIGHT)
		prim.text("引力 %+.0f" % item.score, Vector2(card.end.x - 74.0, card.position.y + 22.0), 12, UITheme.GREEN if item.score >= 25.0 else UITheme.BRASS_BRIGHT, "numbers")
		prim.text("生活水平 %.1f · 周净迁 %+.1f千" % [item.sol, float(item.net_k)], card.position + Vector2(10.0, 46.0), 11, UITheme.MUTED)
		prim.button(Rect2(card.end.x - 94.0, card.end.y - 28.0, 84.0, 22.0), "已补助 ✓" if has_gg else "移民补助", has_gg, "toggle_decree", [rid, "greener_grass"], "在该州颁布/撤回《移民安置补助》(20权威)", "", 11, "default" if has_gg else "secondary")
	main.pop_ig_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - foot_h, area.size.x, foot_h), start_row, rows_avail, total_rows, "set_pop_ig_page", wy, pull_rows.size(), 2)


static func _draw_decrees_view(main, prim: UIPrimitives, theme: UITheme, sim, area: Rect2, sr: Rect2) -> void:
	var compact := area.size.y < 600.0
	var target_rid := TabHelpers.target_region_id(sim, main.atlas)
	var owned_rids: Array[String] = []
	for rid in sim.owners:
		if str(sim.owners[rid]) == sim.player:
			owned_rids.append(str(rid))
	owned_rids.sort()
	if not (target_rid in owned_rids) and not owned_rids.is_empty():
		target_rid = owned_rids[0]

	# ── Right Column: Scrollable State Selector List ──
	var sy := TabHelpers.section_header(prim, sr, "直辖州列表 (%d 州)" % owned_rids.size())
	var s_top_y := sy
	var s_foot_h := 22.0
	var vis_states := clampi(int((sr.end.y - s_foot_h - sy) / 32.0), 3, 24)
	var s_cur_p: int = int(main.get("decree_state_page")) if main.get("decree_state_page") != null else 0
	var s_start := clampi(s_cur_p, 0, maxi(0, owned_rids.size() - vis_states))
	for si in range(s_start, mini(s_start + vis_states, owned_rids.size())):
		if sy + 28.0 > sr.end.y - s_foot_h:
			break
		var orid := owned_rids[si]
		var oname := str(sim.regions_meta.get(orid, {}).get("name", orid))
		var dcnt: int = sim.region_decrees.get(orid, []).size()
		var is_cur := (orid == target_rid)
		TabHelpers.draw_nav_button(prim, Rect2(sr.position.x, sy, sr.size.x, 28.0), oname, is_cur, "focus_selected_region", [orid], "切换政令施政州", str(dcnt) if dcnt > 0 else "")
		sy += 32.0
	main.decree_state_page = TabHelpers.draw_scroll_footer(prim, Rect2(sr.position.x, sr.end.y - s_foot_h, sr.size.x, s_foot_h), s_start, vis_states, owned_rids.size(), "set_decree_state_page", s_top_y, owned_rids.size(), 1)

	# ── Center Workspace: 12 State Decrees 2-Col Cards ──
	var rname := str(sim.regions_meta.get(target_rid, {}).get("name", target_rid))
	var reg_decs: Array = sim.region_decrees.get(target_rid, [])
	var gy := TabHelpers.section_header(prim, area, "目标州：%s (%d 项政令生效 · 国库权威 %.0f)" % [rname, reg_decs.size(), sim.authority])
	var dec_keys := Data.DECREES.keys()
	var cw := (area.size.x - 10.0) * 0.5
	var card_h := 94.0 if compact else 112.0
	var stride := card_h + 8.0
	var foot_res := 22.0
	var rows_p := clampi(int((area.end.y - foot_res - gy + 8.0) / stride), 2, 6)
	var total_rows := maxi(1, ceili(float(dec_keys.size()) / 2.0))
	var start_row := clampi(main.politics_page, 0, maxi(0, total_rows - rows_p))

	for i in range(start_row * 2, mini((start_row + rows_p) * 2, dec_keys.size())):
		var li := i - start_row * 2
		var did: String = str(dec_keys[i])
		var spec: Dictionary = Data.DECREES[did]
		var is_on: bool = did in reg_decs
		var card := Rect2(area.position.x + float(li % 2) * (cw + 10.0), gy + float(int(li / 2)) * stride, cw, card_h)
		if card.end.y > area.end.y - foot_res + 1.0:
			break
		prim.glass_card(card, UITheme.GREEN if is_on else UITheme.LINE, true)
		prim.text("%s  [%s]" % [str(spec.name), str(spec.get("category", "政令"))], card.position + Vector2(12.0, 22.0), 14, UITheme.BRIGHT, "display")
		prim.text("权威 %d" % int(spec.get("auth", 15)), card.position + Vector2(card.size.x - 66.0, 22.0), 11, UITheme.BLUE, "numbers")
		var dlines := theme.wrap(str(spec.get("desc", "")), card.size.x - 24.0, 12)
		for dl in range(mini(2, dlines.size())):
			prim.text(dlines[dl], card.position + Vector2(12.0, 44.0 + float(dl) * 16.0), 12, UITheme.TEXT)
		prim.button(Rect2(card.end.x - 114.0, card.end.y - 32.0, 102.0, 25.0), "撤回政令 ✓" if is_on else "颁布施行", is_on, "toggle_decree", [target_rid, did], str(spec.get("desc", "")), "", 11, "default" if is_on else "primary")

	main.politics_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, rows_p, total_rows, "set_politics_page", gy, dec_keys.size(), 2)


static func _draw_parties_and_crisis_view(main, prim: UIPrimitives, theme: UITheme, area: Rect2, sr: Rect2) -> void:
	var sim = main.sim
	var compact: bool = area.size.y < 520.0
	var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
	var has_elec: bool = PoliticsEngine.has_elections(sim)
	var crisis: Dictionary = sim.get("civil_war_crisis") if sim.get("civil_war_crisis") is Dictionary else {}

	# ── Right Sidebar: Monarch/Heir + IG Leaders Lifecycle ──
	var has_heir: bool = sim.get("heir") is Dictionary and not sim.heir.is_empty()
	var sy := TabHelpers.section_header(prim, sr, "国家元首与继承体制")
	var dyn_h := 94.0 if has_heir else 74.0
	var dyn_box := Rect2(sr.position.x, sy, sr.size.x, minf(dyn_h, maxf(60.0, sr.end.y - sy)))
	prim.panel(dyn_box, UITheme.INSET, UITheme.BRASS_BRIGHT)
	var r_line := "%s %s（%d岁）· %s" % [str(sim.ruler.get("title", "元首")), str(sim.ruler.get("name", "执政官")), int(sim.ruler.get("age", 45)), str(sim.ruler.get("ideology", "温和"))]
	prim.text(theme.ellipsis(r_line, dyn_box.size.x - 16.0, 12, "display"), dyn_box.position + Vector2(8.0, 20.0), 12, UITheme.BRIGHT, "display", true)
	prim.text(theme.ellipsis("特质：%s · 权威%+.0f · 合法%+d" % [str(sim.ruler.get("trait", "稳健")), float(sim.ruler.get("auth_mod", 0.0)), int(sim.ruler.get("leg_mod", 0))], dyn_box.size.x - 16.0, 11, "body"), dyn_box.position + Vector2(8.0, 42.0), 11, UITheme.MUTED)
	if has_heir:
		var h_line := "王位/继任：%s %s（%d岁 · %s）" % [str(sim.heir.get("title", "王储")), str(sim.heir.get("name", "继承人")), int(sim.heir.get("age", 20)), str(sim.heir.get("ideology", "保守"))]
		prim.text(theme.ellipsis(h_line, dyn_box.size.x - 16.0, 11, "body"), dyn_box.position + Vector2(8.0, 68.0), 11, UITheme.BRASS_BRIGHT)
	else:
		prim.text("现行体制无世袭储君，元首随内阁或先君逝世更迭。", dyn_box.position + Vector2(8.0, 62.0), 10, UITheme.MUTED)
	sy = dyn_box.end.y + 8.0

	if sy + 44.0 <= sr.end.y:
		sy = TabHelpers.section_header(prim, Rect2(sr.position.x, sy, sr.size.x, sr.end.y - sy), "集团领袖谱系（年老自动退休）")
		var row_h := clampf((sr.end.y - sy - 4.0) / float(Data.GROUPS.size()) - 4.0, 34.0, 48.0)
		var can_rep: bool = sim.authority >= 15.0
		for g in Data.GROUPS:
			if sy + row_h > sr.end.y:
				break
			var gname: String = str(g.name)
			var ld: Dictionary = sim.ig_leaders.get(gname, {})
			var lcard := Rect2(sr.position.x, sy, sr.size.x, row_h)
			prim.panel(lcard, UITheme.CARD, UITheme.LINE)
			var txt_lim: float = lcard.size.x - (78.0 if can_rep else 16.0)
			var ld_txt := "%s · %s (%d岁)" % [gname, str(ld.get("name", "—")), int(ld.get("age", 40))]
			prim.text(theme.ellipsis(ld_txt, txt_lim, 11, "display"), lcard.position + Vector2(8.0, 16.0 if row_h >= 40.0 else row_h * 0.5 + 4.0), 11, UITheme.BRIGHT)
			if row_h >= 40.0:
				prim.text(theme.ellipsis("%s · %s" % [str(ld.get("ideology", "温和")), str(ld.get("trait", ""))], txt_lim, 10, "body"), lcard.position + Vector2(8.0, 34.0), 10, UITheme.MUTED)
			if can_rep:
				prim.button(Rect2(lcard.end.x - 66.0, lcard.position.y + (row_h - 22.0) * 0.5, 60.0, 22.0), "撤换", false, "replace_ig_leader", [gname], "消耗 15 权威更换该利益集团领袖（刷新其立法意识形态）", "", 10, "secondary")
			sy += row_h + 4.0

	# ── Center Main: Election Banner, Crisis Tracker & Party Cards ──
	var cy: float = area.position.y
	var e_h: float = 64.0 if compact else 74.0
	var e_box := Rect2(area.position.x, cy, area.size.x, e_h)
	var el_act: bool = bool(el.get("active", false))
	prim.panel(e_box, UITheme.INSET, UITheme.GREEN if el_act else UITheme.BRASS)
	if not has_elec:
		prim.text("专制/非选举体制 · 尚无合法议会政党与大选", e_box.position + Vector2(12.0, 24.0), 14, UITheme.AMBER, "display", true)
		prim.text("颁布【有产者选举】【财富投票】或【普选权】后，各大利益集团将自动整合为议会政党并每四年（208周）举行大选。", e_box.position + Vector2(12.0, 48.0), 11, UITheme.MUTED)
	elif el_act:
		var rem_w: int = int(el.get("weeks_left", 0))
		prim.text("全国大选竞选动员进行中 · 距投票计票剩余 %d 周" % rem_w, e_box.position + Vector2(12.0, 22.0), 14, UITheme.GREEN, "display", true)
		prim.progress_row(Rect2(e_box.position.x + 12.0, e_box.position.y + 32.0, e_box.size.x - 24.0, 24.0), "半年竞选周期进度", clampf(float(26 - rem_w) / 26.0, 0.0, 1.0), UITheme.GREEN, "%d / 26 周" % (26 - rem_w))
	else:
		var nxt: int = int(el.get("next_week", int(sim.week) + 208))
		var mand_p: String = str(el.get("mandate_party", ""))
		var mand_w: int = int(el.get("mandate_weeks", 0))
		# 授权党在朝 +10 / 在野 -10（与 legitimacy 公式一致）：渲染实际方向。
		var mand_in_gov := false
		for p_v in sim.parties:
			if p_v is Dictionary and str(p_v.get("id", "")) == mand_p:
				mand_in_gov = bool(p_v.get("in_gov", false))
				break
		var mand_str := " · 胜选授权：%s（余 %d 周，合法性%+d）" % [str(Data.PARTY_ARCHETYPES.get(mand_p, {}).get("name", mand_p)), mand_w, 10 if mand_in_gov else -10] if mand_w > 0 and mand_p != "" else ""
		prim.text("议会竞选休会期 · 距下届全国大选 %d 周（第 %d 周）" % [maxi(0, nxt - int(sim.week)), nxt], e_box.position + Vector2(12.0, 24.0), 14, UITheme.BRIGHT, "display", true)
		prim.text(theme.ellipsis("上届胜选：%s%s" % [str(Data.PARTY_ARCHETYPES.get(str(el.get("last_winner", "")), {}).get("name", "尚未计票")), mand_str], e_box.size.x - 24.0, 11, "body"), e_box.position + Vector2(12.0, 48.0), 11, UITheme.BRASS_BRIGHT if mand_w > 0 else UITheme.MUTED)
	cy = e_box.end.y + 8.0

	if not crisis.is_empty() and bool(crisis.get("active", false)):
		var c_box := Rect2(area.position.x, cy, area.size.x, 62.0)
		prim.panel(c_box, UITheme.INSET, UITheme.RED)
		var c_prog: float = float(crisis.get("progress", 0.0))
		var c_title: String = str(crisis.get("title", crisis.get("label", "国内宪政危机")))
		var pending_c: bool = bool(crisis.get("pending_choice", false))
		prim.text(theme.ellipsis("%s · 酝酿州域 %d 处" % [c_title, Array(crisis.get("seceding_regions", [])).size()], c_box.size.x - 150.0, 13, "display"), c_box.position + Vector2(12.0, 20.0), 13, UITheme.RED, "display", true)
		prim.progress_row(Rect2(c_box.position.x + 12.0, c_box.position.y + 28.0, c_box.size.x - 154.0, 24.0), "爆发阈值", clampf(c_prog / 100.0, 0.0, 1.0), UITheme.RED, "%.0f%%" % c_prog)
		if pending_c:
			prim.button(Rect2(c_box.end.x - 126.0, c_box.position.y + 16.0, 114.0, 30.0), "危机决断", false, "open_modal", ["civil_war_crisis"], "开启革命/分离危机处置决议面板", "", 11, "danger")
		else:
			TabHelpers.draw_badge(prim, Vector2(c_box.end.x - 86.0, c_box.position.y + 20.0), "戒备中", UITheme.AMBER, false, 11, "", 22.0)
		cy = c_box.end.y + 8.0

	cy = TabHelpers.section_header(prim, Rect2(area.position.x, cy, area.size.x, 30.0), "议会政党与内阁席位 (%d)" % sim.parties.size())
	var parties_arr: Array = sim.parties
	if parties_arr.is_empty():
		var emp_h: float = minf(84.0, area.end.y - cy - 10.0)
		if emp_h >= 40.0:
			var emp_r := Rect2(area.position.x, cy, area.size.x, emp_h)
			prim.panel(emp_r, UITheme.INSET, UITheme.LINE)
			prim.text("当前暂无合法政党。实行选举法后，各利益集团按意识形态自动结盟组党。", emp_r.position + Vector2(14.0, 30.0), 12, UITheme.MUTED)
		main.politics_page = 0
		return

	var cols := 2 if area.size.x >= 680.0 else 1
	var cw := (area.size.x - 10.0 * float(cols - 1)) / float(cols)
	var card_h := 94.0 if compact else 106.0
	var stride := card_h + 8.0
	var rows_p := clampi(int((area.end.y - 24.0 - cy + 8.0) / stride), 1, 4)
	var total_rows := maxi(1, ceili(float(parties_arr.size()) / float(cols)))
	var start_row := clampi(main.politics_page, 0, maxi(0, total_rows - rows_p))
	for pi in range(start_row * cols, mini((start_row + rows_p) * cols, parties_arr.size())):
		var loc := pi - start_row * cols
		var p: Dictionary = parties_arr[pi]
		var pid: String = str(p.get("id", ""))
		var in_g: bool = bool(p.get("in_gov", false))
		var col_i := loc % cols
		var row_i := int(loc / cols)
		var card := Rect2(area.position.x + float(col_i) * (cw + 10.0), cy + float(row_i) * stride, cw, card_h)
		if card.end.y > area.end.y - 24.0:
			break
		var pcol := Color(str(p.get("color", "b8a472")))
		prim.glass_card(card, pcol if in_g else UITheme.LINE, true)
		prim.host.draw_rect(Rect2(card.position.x + 1.0, card.position.y + 4.0, 4.0, card.size.y - 8.0), pcol)
		prim.text(str(p.get("name", pid)), card.position + Vector2(12.0, 22.0), 14, UITheme.BRIGHT, "display", true)
		if in_g:
			var b_w := prim.theme.measure("执政党", 10, "body") + 14.0
			TabHelpers.draw_badge(prim, Vector2(card.end.x - b_w - 8.0, card.position.y + 8.0), "执政党", UITheme.GREEN, true, 10)
		var ig_s := " · ".join(Array(p.get("igs", [])))
		prim.text(theme.ellipsis("成员集团：%s" % ig_s, card.size.x - 24.0, 11, "body"), card.position + Vector2(12.0, 42.0), 11, UITheme.TEXT)
		prim.text("政治势能 %d%% · 得票 %.1f%% · 竞选动量 %+.0f" % [int(p.get("clout", 0)), float(p.get("votes", 0.0)), float(p.get("momentum", 0.0))], card.position + Vector2(12.0, 60.0), 11, UITheme.BRASS_BRIGHT)
		var can_boost: bool = el_act and float(sim.authority) >= 10.0 and (int(sim.week) - int(el.get("last_boost_week", -99)) >= 8)
		var by_p := card.end.y - 30.0
		if can_boost:
			var btn_w := (card.size.x - 30.0) * 0.5
			prim.button(Rect2(card.position.x + 12.0, by_p, btn_w, 24.0), "全体出阁" if in_g else "全党入阁", in_g, "toggle_party_gov", [pid], "将该政党全部成员利益集团整体调入或调出执政内阁", "", 11, "default" if in_g else "primary")
			prim.button(Rect2(card.position.x + 18.0 + btn_w, by_p, btn_w, 24.0), "竞选造势 (10权)", false, "campaign_boost", [pid], "大选期间消耗 10 权威提升该政党选战势头 (+12%，冷却 8 周)", "", 11, "secondary")
		else:
			prim.button(Rect2(card.position.x + 12.0, by_p, card.size.x - 24.0, 24.0), "全体出阁" if in_g else "全党入阁", in_g, "toggle_party_gov", [pid], "将该政党全部成员利益集团整体调入或调出执政内阁", "", 11, "default" if in_g else "primary")
	main.politics_page = TabHelpers.draw_scroll_footer(prim, Rect2(area.position.x, area.end.y - 24.0, area.size.x, 22.0), start_row, rows_p, total_rows, "set_politics_page", cy, parties_arr.size(), cols)


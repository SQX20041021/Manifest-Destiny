extends RefCounted
## Shared Victoria 3-style full-screen page framework:
## ornate header -> horizontal sub-tab ribbon -> macro KPI strip -> wide 2-column asymmetric split
## (72% main workspace + 28% contextual right inspector/queue), plus reusable Victoria 3 gauges.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")

const PAGE_LEFT := 58.0
const PAGE_TOP := 76.0
const PAGE_MARGIN := 6.0
const PAGE_HEADER := 52.0
const COL_GAP := 14.0

# Page state tracked for wheel-scroll hit-testing (main.gd) and legacy callers.
static var page_has_side := true
static var _active_side_rect := Rect2()


static func drawer_rect(view_size: Vector2) -> Rect2:
	return page_rect(view_size)


static func page_rect(view_size: Vector2) -> Rect2:
	var vw: float = maxf(view_size.x, 800.0)
	var vh: float = maxf(view_size.y, 560.0)
	# Victoria 3 authentic left-docked slide-over panel on wide viewports:
	# Leaves the Right Outliner + live 3D map strip visible beside the panel!
	var pw: float = vw - PAGE_LEFT - PAGE_MARGIN
	if vw >= 1460.0:
		pw = clampf(vw - PAGE_LEFT - 344.0, 1080.0, 1218.0)
	return Rect2(PAGE_LEFT, PAGE_TOP, pw, vh - PAGE_TOP - PAGE_MARGIN)


static func _inner(view_size: Vector2) -> Rect2:
	var pr := page_rect(view_size)
	return Rect2(pr.position.x + 14.0, pr.position.y + PAGE_HEADER, pr.size.x - 28.0, pr.size.y - PAGE_HEADER - 10.0)


static func nav_width(_view_size: Vector2) -> float:
	return 0.0


static func side_width(view_size: Vector2) -> float:
	return clampf(_inner(view_size).size.x * 0.275, 274.0, 412.0)


static func nav_rect(view_size: Vector2) -> Rect2:
	var inner := _inner(view_size)
	return Rect2(inner.position, Vector2(0.0, inner.size.y))


static func side_rect(view_size: Vector2) -> Rect2:
	if not page_has_side:
		return Rect2()
	if _active_side_rect.size.x > 40.0 and _active_side_rect.size.y > 40.0:
		return _active_side_rect
	var inner := _inner(view_size)
	var sw := side_width(view_size)
	return Rect2(inner.end.x - sw, inner.position.y, sw, inner.size.y)


static func main_rect(view_size: Vector2) -> Rect2:
	var inner := _inner(view_size)
	var x1 := inner.end.x
	if page_has_side:
		x1 -= side_width(view_size) + COL_GAP
	return Rect2(inner.position.x, inner.position.y, x1 - inner.position.x, inner.size.y)


static func target_region_id(sim, atlas) -> String:
	if atlas != null and atlas.selected_id != "" and sim.owners.get(atlas.selected_id, "") == sim.player:
		return atlas.selected_id
	return sim.capital_region()


static func host_view(prim: UIPrimitives) -> Vector2:
	if prim.host is Control and (prim.host as Control).size.x > 0.0:
		return (prim.host as Control).size
	return Vector2(1600.0, 1000.0)


# Victoria 3 Full-Screen Page Shell:
# Renders ornate arched header + horizontal gilded sub-tabs + optional macro KPI ribbon
# + asymmetric wide 2-column workspace ("main" + "side").
# tabs: Array of {"id", "lbl", "action", "args", "tip", "badge" (opt), "icon" (opt)}
# kpis: Array of {"label", "value", "color", "icon" (opt), "tip" (opt), "bar" (opt 0..1)}
# right_actions: Array of {"lbl", "action", "args", "tip", "active" (opt), "style" (opt), "w" (opt)}
static func begin_vic3_page(
	prim: UIPrimitives,
	title: String,
	header_icon: String,
	tabs: Array,
	active_tab: String,
	kpis: Array = [],
	right_actions: Array = [],
	has_side: bool = true
) -> Dictionary:
	page_has_side = has_side
	var view := host_view(prim)
	var pr := page_rect(view)
	var inner := _inner(view)
	var compact := view.y < 760.0

	# Victoria 3 left-docked slide-over panel backdrop (never covers right Outliner or exposed map strip!)
	prim.host.draw_rect(Rect2(pr.end.x + 2.0, pr.position.y + 4.0, 14.0, pr.size.y), Color(0.01, 0.015, 0.02, 0.42))
	prim.host.draw_rect(pr, Color(0.062, 0.078, 0.084, 0.975))
	prim.ornate_panel(pr, title, true, "switch_tab", ["overview"], header_icon)

	# Subtle Art Nouveau damask tint band beneath the header
	var top_band_h := 38.0 + (42.0 if (not kpis.is_empty() and not compact) else (34.0 if not kpis.is_empty() else 0.0))
	prim.host.draw_rect(Rect2(pr.position.x + 8.0, inner.position.y - 2.0, pr.size.x - 16.0, top_band_h), Color(0.095, 0.118, 0.125, 0.55))

	# 1. Horizontal Victoria 3 Sub-Tab Strip
	var tab_h := 32.0 if compact else 35.0
	var cur_y := inner.position.y
	var right_used := 0.0
	if not right_actions.is_empty():
		var rx := inner.end.x
		for ri in range(right_actions.size() - 1, -1, -1):
			var ra: Dictionary = right_actions[ri]
			var rw: float = float(ra.get("w", 112.0))
			if compact:
				rw = minf(rw, 108.0)
			rx -= rw
			var rstyle: String = str(ra.get("style", "default" if bool(ra.get("active", false)) else "secondary"))
			prim.button(
				Rect2(rx, cur_y + 2.0, rw, tab_h - 4.0),
				str(ra.get("lbl", "")),
				bool(ra.get("active", false)),
				str(ra.get("action", "")),
				ra.get("args", []),
				str(ra.get("tip", "")),
				str(ra.get("icon", "")),
				11,
				rstyle
			)
			rx -= 6.0
		right_used = inner.end.x - rx + 6.0

	var avail_tab_w := inner.size.x - right_used
	var n_tabs := maxi(1, tabs.size())
	var ideal_tw := clampf((avail_tab_w - float(n_tabs - 1) * 6.0) / float(n_tabs), 92.0, 210.0)
	var tx := inner.position.x
	for t_item in tabs:
		var td: Dictionary = t_item
		var tid: String = str(td.get("id", ""))
		var is_act: bool = (tid == active_tab)
		var trect := Rect2(tx, cur_y, ideal_tw, tab_h)
		var bg_col := Color(0.20, 0.175, 0.115, 0.96) if is_act else Color(0.11, 0.135, 0.145, 0.90)
		var bd_col := UITheme.BRASS_BRIGHT if is_act else Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.72)
		prim.panel(trect, bg_col, bd_col)
		prim.register_button(trect, str(td.get("action", "")), td.get("args", [tid]), str(td.get("tip", "")))
		if is_act:
			# Victoria 3 gilded top highlight crest & warm bottom open seam
			prim.host.draw_rect(Rect2(trect.position.x + 1.0, trect.position.y + 1.0, trect.size.x - 2.0, 3.0), UITheme.BRASS_BRIGHT)
			prim.host.draw_line(Vector2(trect.position.x + 2.0, trect.end.y), Vector2(trect.end.x - 2.0, trect.end.y), bg_col, 2.0)
		var icon_k: String = str(td.get("icon", ""))
		var lx := trect.position.x + 10.0
		if icon_k != "" and prim.theme != null:
			prim.theme.icon(prim.host, icon_k, Vector2(lx + 8.0, trect.get_center().y), 0.44, UITheme.BRASS_BRIGHT if is_act else UITheme.MUTED)
			lx += 22.0
		var badge_s: String = str(td.get("badge", ""))
		var badge_w := 0.0
		if badge_s != "" and prim.theme != null:
			badge_w = prim.theme.measure(badge_s, 11, "numbers") + 16.0
		var lbl_max := maxf(40.0, trect.end.x - lx - badge_w - 8.0)
		var ltxt := prim.theme.ellipsis(str(td.get("lbl", tid)), lbl_max, 13 if not compact else 12, "display") if prim.theme != null else str(td.get("lbl", tid))
		prim.text(ltxt, Vector2(lx, trect.get_center().y + 4.5), 13 if not compact else 12, UITheme.BRIGHT if is_act else UITheme.TEXT, "display", is_act)
		if badge_s != "" and prim.theme != null:
			var brect := Rect2(trect.end.x - badge_w - 4.0, trect.position.y + 6.0, badge_w, trect.size.y - 12.0)
			prim.host.draw_rect(brect, Color(0.08, 0.10, 0.11, 0.85))
			prim.host.draw_rect(brect, UITheme.BRASS if is_act else UITheme.LINE, false, 1.0)
			prim.center_text(badge_s, brect, 11, UITheme.BRASS_BRIGHT if is_act else UITheme.MUTED, "numbers")
		tx += ideal_tw + 6.0

	# Ornate brass rule beneath the tab ribbon
	cur_y += tab_h + 2.0
	prim.host.draw_line(Vector2(inner.position.x, cur_y), Vector2(inner.end.x, cur_y), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.52), 1.2)
	cur_y += 6.0

	# 2. Optional Victoria 3 Macro KPI Ribbon
	if not kpis.is_empty():
		var kh := 32.0 if compact else 40.0
		cur_y = draw_kpi_strip(prim, Rect2(inner.position.x, cur_y, inner.size.x, kh), kpis) + 8.0

	# 3. Wide 2-Column Asymmetric Split
	var body_h := maxf(120.0, inner.end.y - cur_y)
	var sw := side_width(view) if has_side else 0.0
	var main_w := inner.size.x - (sw + COL_GAP if has_side else 0.0)
	var main_r := Rect2(inner.position.x, cur_y, main_w, body_h)
	var side_r := Rect2(inner.end.x - sw, cur_y, sw, body_h) if has_side else Rect2()
	_active_side_rect = side_r

	if has_side:
		# Recessed ledger plate for right inspector/queue column + gilded divider rule
		prim.host.draw_rect(side_r.grow(5.0), Color(0.068, 0.083, 0.089, 0.80))
		prim.host.draw_rect(side_r.grow(5.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.24), false, 1.0)
		var div_x := main_r.end.x + COL_GAP * 0.5
		prim.host.draw_line(Vector2(div_x, cur_y), Vector2(div_x, inner.end.y), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.36), 1.0)

	var fy := pr.end.y - 6.0
	prim.divider(Vector2(pr.position.x + 18.0, fy), pr.size.x - 36.0, 0.28)
	return {"main": main_r, "side": side_r, "inner": inner, "top_y": cur_y}


# Draws a horizontal row of Victoria 3 dark-brass KPI plaques and returns rect.end.y.
static func draw_kpi_strip(prim: UIPrimitives, rect: Rect2, kpis: Array) -> float:
	if kpis.is_empty():
		return rect.position.y
	var n := kpis.size()
	var gap := 8.0
	var pw := (rect.size.x - gap * float(n - 1)) / float(n)
	var compact := rect.size.y < 36.0
	for i in range(n):
		var k: Dictionary = kpis[i]
		var pr := Rect2(rect.position.x + float(i) * (pw + gap), rect.position.y, pw, rect.size.y)
		var vcol: Color = k.get("color", UITheme.BRIGHT)
		prim.panel(pr, Color(0.115, 0.140, 0.148, 0.94), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.42))
		# Top warm bevel accent line
		prim.host.draw_line(Vector2(pr.position.x + 2.0, pr.position.y + 1.0), Vector2(pr.end.x - 2.0, pr.position.y + 1.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.26), 1.0)
		var tip_s: String = str(k.get("tip", ""))
		if tip_s != "":
			prim.register_button(pr, "noop", [], tip_s)
		var lx := pr.position.x + 8.0
		var icon_k: String = str(k.get("icon", ""))
		if icon_k != "" and prim.theme != null:
			prim.theme.icon(prim.host, icon_k, Vector2(lx + 9.0, pr.get_center().y), 0.48 if not compact else 0.40, vcol)
			lx += 22.0
		var val_s: String = str(k.get("value", ""))
		var lbl_s: String = str(k.get("label", ""))
		if compact:
			var vw := prim.theme.measure(val_s, 12, "numbers") if prim.theme != null else 54.0
			var lmax := maxf(30.0, pr.end.x - lx - vw - 12.0)
			var lt := prim.theme.ellipsis(lbl_s, lmax, 11, "body") if prim.theme != null else lbl_s
			prim.text(lt, Vector2(lx, pr.get_center().y + 4.0), 11, UITheme.MUTED)
			prim.text(val_s, Vector2(pr.end.x - vw - 8.0, pr.get_center().y + 4.0), 12, vcol, "numbers")
		else:
			var has_bar := k.has("bar")
			var text_max := maxf(40.0, pr.end.x - lx - 8.0)
			var lt := prim.theme.ellipsis(lbl_s, text_max, 10, "body") if prim.theme != null else lbl_s
			prim.text(lt, Vector2(lx, pr.position.y + 14.0), 10, UITheme.MUTED)
			var vt := prim.theme.ellipsis(val_s, text_max, 13, "numbers") if prim.theme != null else val_s
			prim.text(vt, Vector2(lx, pr.position.y + (30.0 if has_bar else 32.0)), 13, vcol, "numbers", true)
			if has_bar:
				var br := Rect2(lx, pr.end.y - 5.0, maxf(24.0, pr.end.x - lx - 8.0), 3.0)
				prim.bar(br, clampf(float(k.get("bar", 0.0)), 0.0, 1.0), vcol)
	return rect.end.y


# Legacy fallback wrapper (kept for compatibility if any caller uses draw_drawer_frame directly).
static func draw_drawer_frame(prim: UIPrimitives, title: String, header_icon: String = "wax_seal") -> Rect2:
	var view := host_view(prim)
	var pr := page_rect(view)
	prim.host.draw_rect(Rect2(PAGE_LEFT - 4.0, PAGE_TOP - 4.0, view.x - PAGE_LEFT + 4.0, view.y - PAGE_TOP + 4.0), Color(0.052, 0.065, 0.070, 0.98))
	prim.ornate_panel(pr, title, true, "switch_tab", ["overview"], header_icon)
	var fy := pr.end.y - 6.0
	prim.divider(Vector2(pr.position.x + 18.0, fy), pr.size.x - 36.0, 0.28)
	_active_side_rect = Rect2()
	if page_has_side:
		var sr := side_rect(view)
		_active_side_rect = sr
		prim.host.draw_rect(sr.grow(4.0), Color(0.068, 0.083, 0.089, 0.80))
		prim.host.draw_line(Vector2(sr.position.x - COL_GAP * 0.5, sr.position.y), Vector2(sr.position.x - COL_GAP * 0.5, sr.end.y), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.34), 1.0)
	return main_rect(view)


# Victoria 3 Section Header: brass caption + tapered brass divider rule.
static func section_header(prim: UIPrimitives, rect: Rect2, label: String) -> float:
	prim.text(label, Vector2(rect.position.x + 2.0, rect.position.y + 15.0), 13, UITheme.BRASS_BRIGHT, "display", true)
	prim.host.draw_line(Vector2(rect.position.x, rect.position.y + 21.0), Vector2(rect.end.x, rect.position.y + 21.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45), 1.0)
	return rect.position.y + 28.0


# Left-rail vertical ledger button (also usable in side lists).
static func draw_nav_button(prim: UIPrimitives, rect: Rect2, label: String, active: bool, action: String, args: Array = [], tip: String = "", badge: String = "") -> void:
	prim.button(rect, "", active, action, args, tip, "", 12, "default" if active else "secondary")
	if active:
		prim.host.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 4.0, 3.5, maxf(4.0, rect.size.y - 8.0)), UITheme.BRASS_BRIGHT)
	var b_reserve: float = 34.0 if badge != "" else 8.0
	var max_tw := maxf(40.0, rect.size.x - 12.0 - b_reserve)
	var ltxt := prim.theme.ellipsis(label, max_tw, 12, "display") if prim.theme != null else label
	prim.text(ltxt, Vector2(rect.position.x + 11.0, rect.get_center().y + 4.5), 12, UITheme.BRIGHT if active else UITheme.TEXT, "display", active)
	if badge != "" and prim.theme != null:
		var bw := prim.theme.measure(badge, 11, "numbers")
		prim.text(badge, Vector2(rect.end.x - bw - 8.0, rect.get_center().y + 4.5), 11, UITheme.BRASS_BRIGHT if active else UITheme.MUTED, "numbers")


# Compact stacked KPI row in side columns.
static func draw_kpi_row(prim: UIPrimitives, rect: Rect2, label: String, value: String, vcol: Color = UITheme.BRIGHT, tip: String = "") -> void:
	prim.panel(rect, UITheme.INSET, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.72))
	if tip != "":
		prim.register_button(rect, "noop", [], tip)
	var vw := prim.theme.measure(value, 12, "numbers") if prim.theme != null else 48.0
	var lbl_max := maxf(40.0, rect.size.x - vw - 20.0)
	var ltxt := prim.theme.ellipsis(label, lbl_max, 11, "body") if prim.theme != null else label
	prim.text(ltxt, Vector2(rect.position.x + 8.0, rect.get_center().y + 4.0), 11, UITheme.MUTED)
	prim.text(value, Vector2(rect.end.x - vw - 8.0, rect.get_center().y + 4.0), 12, vcol, "numbers")


# Victoria 3 Center-Zero Diverging Gauge Bar (-1.0 left .. 0.0 center .. +1.0 right).
# Used for Market Price Balance (-75%..+75%), Diplomatic Relations (-100..+100), Front Tug-of-War, etc.
static func draw_diverging_bar(prim: UIPrimitives, rect: Rect2, norm_val: float, neg_col: Color, pos_col: Color) -> void:
	var v := clampf(norm_val, -1.0, 1.0)
	prim.host.draw_rect(rect, Color(0.08, 0.10, 0.11, 0.92))
	prim.host.draw_rect(rect, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55), false, 1.0)
	var mid_x := rect.get_center().x
	var half_w := maxf(1.0, (rect.size.x - 2.0) * 0.5)
	if v > 0.01:
		var fw := maxf(2.0, half_w * v)
		prim.host.draw_rect(Rect2(mid_x, rect.position.y + 1.0, fw, maxf(1.0, rect.size.y - 2.0)), pos_col)
	elif v < -0.01:
		var fw := maxf(2.0, half_w * (-v))
		prim.host.draw_rect(Rect2(mid_x - fw, rect.position.y + 1.0, fw, maxf(1.0, rect.size.y - 2.0)), neg_col)
	# Center brass zero-tick
	prim.host.draw_line(Vector2(mid_x, rect.position.y - 1.0), Vector2(mid_x, rect.end.y + 1.0), UITheme.BRASS_BRIGHT, 1.4)


# Victoria 3 Segmented Meter (for Legitimacy 0..100, Institutions 0..5, Enactment Phases 1..3).
static func draw_segmented_bar(prim: UIPrimitives, rect: Rect2, filled_ratio: float, fill_col: Color, segments: int = 5) -> void:
	var n := maxi(1, segments)
	var gap := 3.0
	var sw := (rect.size.x - gap * float(n - 1)) / float(n)
	var total_fill := clampf(filled_ratio, 0.0, 1.0) * float(n)
	for i in range(n):
		var sr := Rect2(rect.position.x + float(i) * (sw + gap), rect.position.y, sw, rect.size.y)
		prim.host.draw_rect(sr, Color(0.08, 0.10, 0.11, 0.92))
		var seg_fill := clampf(total_fill - float(i), 0.0, 1.0)
		if seg_fill > 0.01:
			prim.host.draw_rect(Rect2(sr.position.x + 1.0, sr.position.y + 1.0, maxf(1.0, (sr.size.x - 2.0) * seg_fill), maxf(1.0, sr.size.y - 2.0)), fill_col)
		prim.host.draw_rect(sr, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45), false, 1.0)


# Victoria 3 Miniature Oil-Painting Goods I/O Strip inside Building Cards.
# Renders [产 icon qty ...]  [耗 icon qty ...] using real oil-painting commodity textures!
static func draw_goods_io_strip(prim: UIPrimitives, rect: Rect2, out_dict: Dictionary, in_dict: Dictionary) -> void:
	if prim.theme == null:
		return
	var x := rect.position.x
	var max_x := rect.end.x
	var icon_s := clampf(rect.size.y - 2.0, 14.0, 18.0)
	var iy := rect.position.y + (rect.size.y - icon_s) * 0.5
	var ty := rect.get_center().y + 4.0

	if out_dict.is_empty():
		prim.text("设施/服务", Vector2(x, ty), 10, UITheme.MUTED)
		x += prim.theme.measure("设施/服务", 10, "body") + 8.0
	else:
		prim.text("产", Vector2(x, ty), 10, UITheme.GREEN)
		x += 13.0
		var o_shown := 0
		for gk in out_dict:
			if o_shown >= 3 or x + icon_s + 22.0 > max_x:
				break
			var gid: String = str(gk)
			var gtex: Texture2D = prim.theme.good_texture(gid)
			if gtex != null:
				prim.host.draw_texture_rect(gtex, Rect2(x, iy, icon_s, icon_s), false, Color.WHITE)
				x += icon_s + 2.0
			else:
				var gnm: String = str(Data.GOODS.get(gid, {}).get("name", gid))
				prim.text(gnm, Vector2(x, ty), 10, UITheme.TEXT)
				x += prim.theme.measure(gnm, 10, "body") + 2.0
			var qtxt := "%.0f" % float(out_dict[gk])
			prim.text(qtxt, Vector2(x, ty), 10, UITheme.BRIGHT, "numbers")
			x += prim.theme.measure(qtxt, 10, "numbers") + 6.0
			o_shown += 1

	if not in_dict.is_empty() and x + 36.0 < max_x:
		prim.host.draw_line(Vector2(x, rect.position.y + 3.0), Vector2(x, rect.end.y - 3.0), Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55), 1.0)
		x += 6.0
		prim.text("耗", Vector2(x, ty), 10, UITheme.AMBER)
		x += 13.0
		var i_shown := 0
		for gk in in_dict:
			if i_shown >= 3 or x + icon_s + 20.0 > max_x:
				break
			var gid: String = str(gk)
			var gtex: Texture2D = prim.theme.good_texture(gid)
			if gtex != null:
				prim.host.draw_texture_rect(gtex, Rect2(x, iy, icon_s, icon_s), false, Color.WHITE)
				x += icon_s + 2.0
			else:
				var gnm: String = str(Data.GOODS.get(gid, {}).get("name", gid))
				prim.text(gnm, Vector2(x, ty), 10, UITheme.MUTED)
				x += prim.theme.measure(gnm, 10, "body") + 2.0
			var qtxt := "%.0f" % float(in_dict[gk])
			prim.text(qtxt, Vector2(x, ty), 10, UITheme.MUTED, "numbers")
			x += prim.theme.measure(qtxt, 10, "numbers") + 5.0
			i_shown += 1


static func draw_scroll_footer(
	prim: UIPrimitives,
	rect: Rect2,
	scroll_row: int,
	vis_rows: int,
	total_rows: int,
	action_name: String = "set_page",
	list_top_y: float = -1.0,
	total_items: int = -1,
	step_cols: int = 1
) -> int:
	var vr := maxi(1, vis_rows)
	var tr := maxi(0, total_rows)
	var max_off := maxi(0, tr - vr)
	var cur := clampi(scroll_row, 0, max_off)
	if max_off <= 0:
		return cur

	# Slim vertical scrollbar thumb along the right edge of the scrollable list area
	if list_top_y >= 0.0 and rect.position.y > list_top_y + 20.0:
		var vtrack := Rect2(rect.end.x - 5.0, list_top_y + 2.0, 4.0, rect.position.y - list_top_y - 6.0)
		prim.host.draw_rect(vtrack, Color(0.06, 0.08, 0.09, 0.60))
		prim.host.draw_rect(vtrack, Color(0.28, 0.31, 0.34, 0.45), false, 1.0)
		var vfrac := clampf(float(vr) / float(maxi(1, tr)), 0.14, 1.0)
		var vthumb_h := maxf(20.0, vtrack.size.y * vfrac)
		var vpos := float(cur) / float(maxi(1, max_off))
		var vthumb_y := vtrack.position.y + (vtrack.size.y - vthumb_h) * vpos
		prim.host.draw_rect(Rect2(vtrack.position.x, vthumb_y, vtrack.size.x, vthumb_h), Color(0.76, 0.62, 0.35, 0.88))

	# Minimalist bottom indicator + active-only micro chevrons (zero disabled clutter)
	var bh := clampf(rect.size.y, 14.0, 18.0)
	var cy := rect.end.y - bh - 1.0
	var bw := 20.0
	var gap := 4.0
	var right_x := rect.end.x - 2.0
	var can_down := cur < max_off
	var can_up := cur > 0
	var down_x := right_x - bw
	var up_x := (down_x - bw - gap) if can_down else down_x
	if can_up:
		prim.button(Rect2(up_x, cy, bw, bh), "▴", false, action_name, [cur - 1], "向上滚动（支持鼠标滚轮）", "", 10, "secondary")
	if can_down:
		prim.button(Rect2(down_x, cy, bw, bh), "▾", false, action_name, [cur + 1], "向下滚动（支持鼠标滚轮）", "", 10, "secondary")

	var cols_n := maxi(1, step_cols)
	var item_tot := total_items if total_items > 0 else (tr * cols_n)
	var first_i := mini(item_tot, cur * cols_n + 1)
	var last_i := mini(item_tot, (cur + vr) * cols_n)
	var lbl := "%d–%d / %d" % [first_i, last_i, item_tot]
	var limit_x := (up_x if can_up else down_x) - 8.0
	var lw := prim.theme.measure(lbl, 10, "numbers") if prim.theme != null else float(lbl.length() * 6)
	var tx := maxf(rect.position.x + 2.0, limit_x - lw)
	var avail_w := maxf(24.0, limit_x - tx)
	prim.text(prim.theme.ellipsis(lbl, avail_w, 10, "numbers") if prim.theme != null else lbl, Vector2(tx, cy + bh * 0.5 + 3.5), 10, UITheme.MUTED, "numbers")
	return cur


static func draw_pager(prim: UIPrimitives, rect: Rect2, page: int, total_pages: int, action_name: String = "set_page") -> int:
	return draw_scroll_footer(prim, rect, page, 1, maxi(1, total_pages), action_name, -1.0, maxi(1, total_pages), 1)


# Compact color-coded Victoria 3 pill badge; returns horizontal advance width (bw + 4).
static func draw_badge(prim: UIPrimitives, pos: Vector2, label: String, accent: Color, filled: bool = false, fsize: int = 10, tip: String = "", height: float = 18.0) -> float:
	if prim.theme == null or label == "":
		return 0.0
	var tw := prim.theme.measure(label, fsize, "body")
	var bw := maxf(24.0, tw + 12.0)
	var rect := Rect2(pos, Vector2(bw, height))
	if tip != "":
		prim.register_button(rect, "noop", [], tip)
	var fill := Color(accent.r, accent.g, accent.b, 0.28 if filled else 0.14)
	var rim := Color(accent.r, accent.g, accent.b, 0.78 if filled else 0.48)
	prim.host.draw_rect(rect, fill)
	prim.host.draw_rect(rect, rim, false, 1.0)
	var tcol := UITheme.BRIGHT if filled else accent.lightened(0.28)
	prim.center_text(label, rect, fsize, tcol, "body", filled)
	return bw + 4.0


# Inline Victoria 3 icon + numeric stat token; returns horizontal advance width.
static func draw_icon_stat(prim: UIPrimitives, pos: Vector2, icon_kind: String, value: String, vcol: Color = UITheme.BRIGHT, tip: String = "", fsize: int = 11) -> float:
	if prim.theme == null:
		return 0.0
	var vw := prim.theme.measure(value, fsize, "numbers")
	var w := 18.0 + vw + 4.0
	var rect := Rect2(pos, Vector2(w, 18.0))
	if tip != "":
		prim.register_button(rect, "noop", [], tip)
	prim.theme.icon(prim.host, icon_kind, Vector2(pos.x + 8.0, pos.y + 9.0), 0.42, vcol)
	prim.text(value, Vector2(pos.x + 17.0, pos.y + 13.0), fsize, vcol, "numbers")
	return w + 6.0

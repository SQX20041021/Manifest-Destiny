extends RefCounted
## Authentic Victoria 3 reusable native Control component factory.
## Zero gold-border spam: burgundy arched headers, flat hairline-divided rows,
## 5-coin brass selectors, 4-col oil-painting building tiles, collapsible accordions,
## real-time LineEdit search bars, and TooltipBinder integration baked in.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const Flags = preload("res://scripts/ui/flags.gd")
const Data = preload("res://scripts/game_data.gd")


class FlagCanvas extends Control:
	var cid: String = ""
	var cmeta: Dictionary = {}

	func _init(p_cid: String = "", p_meta: Dictionary = {}, p_sz: Vector2 = Vector2(36.0, 24.0)) -> void:
		cid = p_cid
		cmeta = p_meta
		var adj_w: float = maxf(6.0, p_sz.x)
		var adj_h: float = round(adj_w / 1.5)
		if adj_h > p_sz.y and p_sz.y >= 4.0:
			adj_h = p_sz.y
			adj_w = round(adj_h * 1.5)
		custom_minimum_size = Vector2(adj_w, adj_h)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var draw_w: float = size.x
		var draw_h: float = draw_w / 1.5
		if draw_h > size.y:
			draw_h = size.y
			draw_w = draw_h * 1.5
		var r := Rect2((size.x - draw_w) * 0.5, (size.y - draw_h) * 0.5, draw_w, draw_h)
		var draw_meta := cmeta.duplicate()
		draw_meta["_no_rim"] = true
		Flags.draw_flag(self, cid, r, draw_meta)
		draw_rect(r, Vic3Theme.BRASS_FRAME, false, 1.0)
		draw_rect(r.grow(-1.0), Color(1.0, 0.96, 0.85, 0.16), false, 0.8)


class SparklineGraph extends Control:
	var values: Array = []
	var line_col: Color = Vic3Theme.BRASS_BRIGHT
	var unit_prefix: String = ""
	var vtheme: Vic3Theme = null

	func _init(p_theme: Vic3Theme, p_values: Array, p_col: Color, p_min_h: float = 52.0, p_prefix: String = "") -> void:
		vtheme = p_theme
		values = p_values
		line_col = p_col
		unit_prefix = p_prefix
		custom_minimum_size = Vector2(140.0, p_min_h)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 24.0 or r.size.y < 20.0:
			return
		draw_rect(r, Color(0.05, 0.08, 0.09, 0.90))
		draw_rect(r, Vic3Theme.HAIRLINE, false, 1.0)
		var plot := Rect2(8.0, 14.0, r.size.x - 16.0, r.size.y - 22.0)
		for f in [0.25, 0.5, 0.75]:
			var gy := plot.position.y + plot.size.y * float(f)
			draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(1.0, 1.0, 1.0, 0.06), 1.0)
		var fn: Font = vtheme.font("numbers") if vtheme != null else ThemeDB.fallback_font
		var fb: Font = vtheme.font("body") if vtheme != null else ThemeDB.fallback_font
		if values.size() < 2:
			if fb != null:
				draw_string(fb, Vector2(plot.position.x + 6.0, plot.position.y + plot.size.y * 0.56), "推进数周后生成历史曲线", HORIZONTAL_ALIGNMENT_LEFT, plot.size.x - 12.0, 10, Vic3Theme.TEXT_DIM)
			return
		var clean_vals: Array[float] = []
		for v in values:
			var fv: float = float(v)
			if is_finite(fv):
				clean_vals.append(fv)
		if clean_vals.size() < 2:
			return
		var min_v: float = clean_vals[0]
		var max_v: float = clean_vals[0]
		for fv in clean_vals:
			min_v = minf(min_v, fv)
			max_v = maxf(max_v, fv)
		# Downsample long campaign histories (>160 weeks) while preserving min/max peaks and exact endpoints
		var plotted: Array[float] = clean_vals
		if clean_vals.size() > 160:
			plotted = []
			var buckets := 78
			var step_f: float = float(clean_vals.size() - 2) / float(buckets)
			plotted.append(clean_vals[0])
			for bi in range(buckets):
				var lo_i: int = 1 + int(floor(float(bi) * step_f))
				var hi_i: int = mini(clean_vals.size() - 2, 1 + int(floor(float(bi + 1) * step_f)))
				if hi_i < lo_i:
					hi_i = lo_i
				var b_min: float = clean_vals[lo_i]
				var b_max: float = clean_vals[lo_i]
				var min_idx: int = lo_i
				var max_idx: int = lo_i
				for ki in range(lo_i + 1, hi_i + 1):
					var kv: float = clean_vals[ki]
					if kv < b_min:
						b_min = kv
						min_idx = ki
					if kv > b_max:
						b_max = kv
						max_idx = ki
				if min_idx == max_idx:
					plotted.append(b_min)
				elif min_idx < max_idx:
					plotted.append(b_min)
					plotted.append(b_max)
				else:
					plotted.append(b_max)
					plotted.append(b_min)
			plotted.append(clean_vals[clean_vals.size() - 1])
		var span: float = maxf(max_v - min_v, maxf(absf(max_v) * 0.06, 0.02))
		var pts := PackedVector2Array()
		for i in range(plotted.size()):
			var t: float = float(i) / float(maxi(1, plotted.size() - 1))
			var norm: float = clampf((plotted[i] - min_v) / span, 0.0, 1.0)
			pts.append(Vector2(plot.position.x + t * plot.size.x, plot.end.y - norm * plot.size.y))
		var area_pts := PackedVector2Array(pts)
		area_pts.append(Vector2(pts[pts.size() - 1].x, plot.end.y))
		area_pts.append(Vector2(pts[0].x, plot.end.y))
		draw_colored_polygon(area_pts, Color(line_col.r, line_col.g, line_col.b, 0.14))
		draw_polyline(pts, line_col, 2.0, true)
		draw_circle(pts[0], 2.2, Color(line_col.r, line_col.g, line_col.b, 0.7))
		draw_circle(pts[pts.size() - 1], 3.0, Vic3Theme.TEXT_TITLE)
		if fn != null:
			var fmt_max: String = (unit_prefix + Vic3Theme.money(max_v)) if unit_prefix == "£" else ("%s%.2f" % [unit_prefix, max_v])
			var fmt_min: String = (unit_prefix + Vic3Theme.money(min_v)) if unit_prefix == "£" else ("%s%.2f" % [unit_prefix, min_v])
			if unit_prefix == "£":
				fmt_max = Vic3Theme.money(max_v)
				fmt_min = Vic3Theme.money(min_v)
			draw_string(fn, Vector2(plot.position.x, 11.0), fmt_max, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Vic3Theme.TEXT_MUTED)
			draw_string(fn, Vector2(plot.position.x, r.size.y - 2.0), fmt_min, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Vic3Theme.TEXT_DIM)
			var first_v: float = clean_vals[0]
			var last_v: float = clean_vals[clean_vals.size() - 1]
			var pct: float = (last_v - first_v) / maxf(absf(first_v), 0.01) * 100.0
			var delta_s: String = "%d周 %+.1f%%" % [clean_vals.size(), pct]
			draw_string(fn, Vector2(r.size.x - 84.0, 11.0), delta_s, HORIZONTAL_ALIGNMENT_RIGHT, 78.0, 9, Vic3Theme.GREEN if pct >= 0.0 else Vic3Theme.RED)
			if fb != null and r.size.y >= 48.0:
				draw_string(fb, Vector2(r.size.x - 94.0, r.size.y - 2.0), "开局→今", HORIZONTAL_ALIGNMENT_RIGHT, 86.0, 8, Vic3Theme.TEXT_DIM)


class FiveStepTierButton extends Button:
	var tier_idx: int = 0
	var active_idx: int = 2
	var step_label: String = ""
	var tier_col: Color = Vic3Theme.BRASS_BRIGHT
	var num_font: Font = null

	func _init(p_idx: int, p_active_idx: int, p_lbl: String, p_col: Color, p_font: Font = null) -> void:
		tier_idx = p_idx
		active_idx = p_active_idx
		step_label = p_lbl
		tier_col = p_col
		num_font = p_font
		text = ""
		flat = true
		custom_minimum_size = Vector2(46.0, 26.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 14.0 or r.size.y < 14.0:
			return
		var is_cur: bool = (tier_idx == active_idx)
		var is_lit: bool = (tier_idx <= active_idx)
		var hov: bool = is_hovered()
		var bg := Color(0.18, 0.16, 0.11, 0.96) if is_cur else (Color(0.13, 0.19, 0.21, 0.95) if hov else Color(0.085, 0.125, 0.138, 0.92))
		draw_rect(r, bg)
		draw_rect(r, Vic3Theme.BRASS_BRIGHT if is_cur else (Vic3Theme.BRASS_FRAME if hov else Vic3Theme.HAIRLINE), false, 1.3 if is_cur else 1.0)
		if is_cur:
			draw_rect(Rect2(1.0, r.size.y - 3.0, r.size.x - 2.0, 2.5), tier_col)

		# 5 ascending brass coinage bars inside button
		var pip_w: float = 3.2
		var pip_gap: float = 1.8
		var pip_x0: float = 6.0
		var base_y: float = r.size.y - 5.0
		for pi in range(5):
			var ph: float = 4.0 + float(pi) * 2.0
			var pr := Rect2(pip_x0 + float(pi) * (pip_w + pip_gap), base_y - ph, pip_w, ph)
			if pi <= tier_idx:
				var pcol := tier_col if is_cur else Color(tier_col.r, tier_col.g, tier_col.b, 0.78 if is_lit else 0.36)
				draw_rect(pr, pcol)
			else:
				draw_rect(pr, Color(0.15, 0.19, 0.21, 0.65))

		var f: Font = num_font if num_font != null else ThemeDB.fallback_font
		if f != null and step_label != "":
			var tx: float = r.size.x - 6.0
			var fsz: int = 10
			var tw: float = f.get_string_size(step_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			var tcol := Vic3Theme.TEXT_TITLE if is_cur else (tier_col if is_lit else Vic3Theme.TEXT_MUTED)
			draw_string(f, Vector2(maxf(pip_x0 + 26.0, tx - tw), r.size.y * 0.5 + 3.5), step_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol)


class DivergingBar extends Control:
	var value: float = 0.0 # -1.0 .. +1.0
	var pos_color: Color = Vic3Theme.GREEN
	var neg_color: Color = Vic3Theme.RED

	func _init(p_val: float = 0.0, p_pos: Color = Vic3Theme.GREEN, p_neg: Color = Vic3Theme.RED) -> void:
		value = clampf(p_val, -1.0, 1.0)
		pos_color = p_pos
		neg_color = p_neg
		custom_minimum_size = Vector2(54.0, 6.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.08, 0.09, 0.85))
		var mid_x: float = size.x * 0.5
		if value >= 0.0:
			var w: float = mid_x * value
			draw_rect(Rect2(mid_x, 1.0, w, maxf(2.0, size.y - 2.0)), pos_color)
		else:
			var w2: float = mid_x * absf(value)
			draw_rect(Rect2(mid_x - w2, 1.0, w2, maxf(2.0, size.y - 2.0)), neg_color)
		draw_line(Vector2(mid_x, 0.0), Vector2(mid_x, size.y), Color(1.0, 1.0, 1.0, 0.35), 1.0)


class QueueArrowIcon extends Control:
	var direction: int = -1 # -1 = up, 1 = down
	var is_disabled: bool = false
	var is_hovered: bool = false

	func _init(p_dir: int = -1, p_disabled: bool = false) -> void:
		direction = -1 if p_dir < 0 else 1
		is_disabled = p_disabled
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var c: Vector2 = size * 0.5
		var s: float = minf(size.x, size.y)
		var hw: float = clampf(s * 0.25, 3.8, 6.2)
		var hh: float = clampf(s * 0.24, 3.6, 5.8)
		var stem_w: float = maxf(2.0, hw * 0.64)
		var fg_col: Color = Color(0.55, 0.51, 0.43, 0.38) if is_disabled else (Color("ffebb0") if is_hovered else Vic3Theme.BRASS_BRIGHT)
		var sh_col := Color(0.0, 0.0, 0.0, 0.65)
		var sh_off := Vector2(0.0, 1.0)

		var head_pts: PackedVector2Array
		var stem_rect: Rect2
		if direction < 0:
			head_pts = PackedVector2Array([
				Vector2(c.x, c.y - hh),
				Vector2(c.x + hw, c.y + hh * 0.15),
				Vector2(c.x - hw, c.y + hh * 0.15),
			])
			stem_rect = Rect2(c.x - stem_w * 0.5, c.y + hh * 0.05, stem_w, hh * 0.90)
		else:
			head_pts = PackedVector2Array([
				Vector2(c.x, c.y + hh),
				Vector2(c.x + hw, c.y - hh * 0.15),
				Vector2(c.x - hw, c.y - hh * 0.15),
			])
			stem_rect = Rect2(c.x - stem_w * 0.5, c.y - hh * 0.95, stem_w, hh * 0.90)

		if not is_disabled:
			var sh_pts := PackedVector2Array([head_pts[0] + sh_off, head_pts[1] + sh_off, head_pts[2] + sh_off])
			draw_colored_polygon(sh_pts, sh_col)
			draw_rect(Rect2(stem_rect.position + sh_off, stem_rect.size), sh_col)
		draw_colored_polygon(head_pts, fg_col)
		draw_rect(stem_rect, fg_col)


static func make_ornamental_divider(vtheme: Vic3Theme) -> Control:
	var div_tex: Texture2D = vtheme.ui_texture("divider_fade") if vtheme != null else null
	if div_tex == null and vtheme != null:
		div_tex = vtheme.ui_texture("divider")
	var orn_tex: Texture2D = vtheme.ui_texture("divider_ornament") if vtheme != null else null
	return V3Ornaments.OrnamentalDivider.new(div_tex, orn_tex)


static func make_v3_header(
	vtheme: Vic3Theme,
	title: String,
	subtitle: String = "",
	can_back: bool = false,
	on_back: Callable = Callable(),
	on_close: Callable = Callable(),
	extra_right: Array = []
) -> Control:
	var damask_tex: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	var orn_tex: Texture2D = vtheme.ui_texture("divider_ornament") if vtheme != null else null
	var hdr := V3Ornaments.DamaskBurgundyHeader.new(damask_tex, orn_tex, false)
	hdr.custom_minimum_size = Vector2(0.0, 56.0)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_child(hbox)

	# Iconic Victoria 3 top-left circular sculpted wood-and-brass Back medallion
	var back_btn := Button.new()
	back_btn.name = "BackBtn"
	back_btn.text = "←"
	back_btn.theme_type_variation = "RoundNavButton"
	back_btn.custom_minimum_size = Vector2(34.0, 34.0)
	back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.disabled = not can_back
	back_btn.visible = on_back.is_valid()
	back_btn.tooltip_text = ""
	if on_back.is_valid():
		back_btn.pressed.connect(on_back)
	UIFeedback.bind_tactile(back_btn, null, "", 1.07, 0.93)
	hbox.add_child(back_btn)

	# Centered ivory serif title & optional gold subtitle with subtle drop shadow
	var center_col := VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_theme_constant_override("separation", 0)
	hbox.add_child(center_col)

	var t_lbl := Label.new()
	t_lbl.name = "HeaderTitle"
	t_lbl.text = title
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	t_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	t_lbl.add_theme_constant_override("shadow_offset_x", 1)
	t_lbl.add_theme_constant_override("shadow_offset_y", 1)
	if vtheme != null:
		t_lbl.add_theme_font_override("font", vtheme.font("display"))
	t_lbl.add_theme_font_size_override("font_size", Vic3Theme.FONT_TITLE)
	center_col.add_child(t_lbl)

	if subtitle != "":
		var s_lbl := Label.new()
		s_lbl.name = "HeaderSubtitle"
		s_lbl.text = subtitle
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
		s_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
		s_lbl.add_theme_constant_override("shadow_offset_y", 1)
		s_lbl.add_theme_font_size_override("font_size", Vic3Theme.FONT_SMALL)
		center_col.add_child(s_lbl)

	for extra in extra_right:
		if extra is Control:
			var ec: Control = extra as Control
			ec.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ec.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			hbox.add_child(ec)

	# Iconic Victoria 3 top-right sculpted crimson-wax & gold Close medallion
	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	var has_close_tex: bool = (vtheme != null and vtheme.ui_texture("close_button") != null)
	close_btn.text = "" if has_close_tex else "×"
	close_btn.theme_type_variation = "CloseMedallionButton" if has_close_tex else "RoundNavButton"
	close_btn.custom_minimum_size = Vector2(34.0, 34.0)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if on_close.is_valid():
		close_btn.pressed.connect(on_close)
	UIFeedback.bind_tactile(close_btn, null, "", 1.07, 0.93)
	hbox.add_child(close_btn)

	return hdr


static func make_tab_strip(tabs: Array, active_id: String, on_select: Callable, vtheme: Vic3Theme = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for t_v in tabs:
		var t: Dictionary = t_v
		var tid: String = str(t.get("id", ""))
		var is_act: bool = (tid == active_id)
		var btn := Button.new()
		btn.text = str(t.get("label", tid))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 按实际文字宽度预留最小宽度，避免页签被挤压后只显示半个词（如「欧洲」显示成「欧」）。
		var tab_font: Font = vtheme.font("display") if vtheme != null else ThemeDB.fallback_font
		var label_w: float = tab_font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, Vic3Theme.FONT_BODY).x if tab_font != null else float(btn.text.length()) * 12.0
		btn.custom_minimum_size = Vector2(maxf(30.0, label_w + 30.0), 30.0)
		btn.clip_text = false
		btn.theme_type_variation = "ActiveButton" if is_act else "Button"
		if vtheme != null:
			btn.add_theme_stylebox_override("normal", vtheme.tab_textured_style(is_act))
		btn.add_theme_color_override("font_color", Color("#fff4d4") if is_act else Vic3Theme.TEXT_MUTED)
		btn.add_theme_font_size_override("font_size", Vic3Theme.FONT_BODY)
		var cap_id: String = tid
		if on_select.is_valid():
			btn.pressed.connect(func(): on_select.call(cap_id))
		row.add_child(btn)
	return row


static func make_flat_row(
	vtheme: Vic3Theme,
	label_text: String,
	value_text: String,
	value_color: Color = Vic3Theme.TEXT_TITLE,
	odd: bool = false,
	overlay: TooltipOverlay = null,
	tip_key: String = ""
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(odd, false))
	pnl.mouse_filter = Control.MOUSE_FILTER_PASS
	# Hover glow: brighten to the hover row style on mouse-over.
	UIFeedback.bind_hover_glow(
		pnl,
		Vic3Theme.flat_row_style(odd, false),
		Vic3Theme.flat_row_style(odd, true),
		0.10
	)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	pnl.add_child(hbox)

	var l := Label.new()
	l.text = label_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	l.add_theme_font_size_override("font_size", Vic3Theme.FONT_BODY)
	hbox.add_child(l)

	var v := Label.new()
	v.text = value_text
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_color_override("font_color", value_color)
	if vtheme != null:
		v.add_theme_font_override("font", vtheme.font("numbers"))
	v.add_theme_font_size_override("font_size", Vic3Theme.FONT_BODY)
	hbox.add_child(v)

	if overlay != null and tip_key != "":
		TooltipBinder.bind(pnl, overlay, tip_key)
	return pnl


static func make_coin_tier_selector(
	current_level: int,
	max_levels: int,
	on_select: Callable,
	labels: Array = [],
	overlay: TooltipOverlay = null,
	tip_key: String = ""
) -> HBoxContainer:
	## Authentic Victoria 3 embossed 5-coin brass sovereign selector (Budget Taxes/Wages & Institutions).
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	for i in range(max_levels):
		var active: bool = (i == current_level)
		var filled: bool = (i <= current_level)
		var lbl_s: String = str(labels[i]) if i < labels.size() else str(i + 1)
		var btn := V3Ornaments.CoinPipButton.new(lbl_s, active, filled)
		var cap_i: int = i
		if on_select.is_valid():
			btn.pressed.connect(func(): on_select.call(cap_i))
		if overlay != null and tip_key != "":
			TooltipBinder.bind(btn, overlay, tip_key)
		row.add_child(btn)
	return row


static func make_search_filter_bar(
	placeholder: String,
	initial_text: String,
	on_search_changed: Callable,
	filters: Array = [],
	active_filter: String = "",
	on_filter_selected: Callable = Callable()
) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)

	var line := LineEdit.new()
	line.name = "SearchInput"
	line.placeholder_text = placeholder
	line.text = initial_text
	line.clear_button_enabled = true
	line.custom_minimum_size = Vector2(0.0, 28.0)
	if on_search_changed.is_valid():
		line.text_changed.connect(on_search_changed)
	box.add_child(line)

	if not filters.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		box.add_child(flow)
		for f_v in filters:
			var f: Dictionary = f_v
			var fid: String = str(f.get("id", ""))
			var is_act: bool = (fid == active_filter)
			var pill := Button.new()
			pill.text = str(f.get("label", fid))
			pill.add_theme_font_size_override("font_size", 11)
			# 胶囊页签按文字实际宽度预留空间，避免「欧洲」等标签被裁成单字。
			var pill_font: Font = ThemeDB.fallback_font
			var pill_w: float = pill_font.get_string_size(pill.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x if pill_font != null else float(pill.text.length()) * 11.0
			pill.custom_minimum_size = Vector2(maxf(28.0, pill_w + 24.0), 24.0)
			pill.clip_text = false
			pill.add_theme_stylebox_override("normal", Vic3Theme.flat_box(
				Color("#284c45") if is_act else Vic3Theme.SECONDARY_BTN_BG,
				Vic3Theme.BRASS_BRIGHT if is_act else Vic3Theme.HAIRLINE,
				1, 12, 9, 3
			))
			pill.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE if is_act else Vic3Theme.TEXT_MUTED)
			var cap_f: String = fid
			if on_filter_selected.is_valid():
				pill.pressed.connect(func(): on_filter_selected.call(cap_f))
			flow.add_child(pill)

	return box


class SmoothScrollContainer extends ScrollContainer:
	var _target_v: float = 0.0
	var _cur_v: float = 0.0
	var _last_set_v: int = 0
	var _animating: bool = false

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		follow_focus = true
		set_process(false)

	func _gui_input(ev: InputEvent) -> void:
		if vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			return
		if not (ev is InputEventMouseButton):
			return
		var mb := ev as InputEventMouseButton
		if not mb.pressed or mb.ctrl_pressed or mb.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		var vb: VScrollBar = get_v_scroll_bar()
		if vb == null or vb.max_value <= vb.page + 0.5:
			return
		var max_v: float = maxf(0.0, vb.max_value - vb.page)
		var factor: float = maxf(0.25, mb.factor) if mb.factor > 0.0 else 1.0
		var delta_px: float = (-84.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 84.0) * factor
		var base_v: float = _target_v if _animating else float(scroll_vertical)
		_target_v = clampf(base_v + delta_px, 0.0, max_v)
		if not _animating:
			_cur_v = float(scroll_vertical)
			_last_set_v = scroll_vertical
			_animating = true
			set_process(true)
		accept_event()

	func _process(delta: float) -> void:
		if not _animating:
			set_process(false)
			return
		if scroll_vertical != _last_set_v:
			_animating = false
			set_process(false)
			return
		var vb: VScrollBar = get_v_scroll_bar()
		var max_v: float = maxf(0.0, vb.max_value - vb.page) if vb != null else 1e6
		_target_v = clampf(_target_v, 0.0, max_v)
		var dt: float = clampf(delta, 0.0, 0.05)
		_cur_v = lerpf(_cur_v, _target_v, 1.0 - exp(-18.0 * dt))
		if absf(_target_v - _cur_v) < 0.6:
			scroll_vertical = int(round(_target_v))
			_cur_v = float(scroll_vertical)
			_last_set_v = scroll_vertical
			_animating = false
			set_process(false)
			return
		scroll_vertical = int(round(_cur_v))
		_last_set_v = scroll_vertical


static func make_smooth_scroll() -> ScrollContainer:
	return SmoothScrollContainer.new()


static func make_collapsible_section(
	vtheme: Vic3Theme,
	title: String,
	count_text: String = "",
	expanded_default: bool = true,
	on_toggled: Callable = Callable(),
	compact: bool = false
) -> Dictionary:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 2)

	var hdr_btn := Button.new()
	hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr_btn.custom_minimum_size = Vector2(0.0, 24.0 if compact else 28.0)
	if compact:
		var sb_n := StyleBoxFlat.new()
		sb_n.bg_color = Color(0.075, 0.115, 0.125, 0.72)
		sb_n.border_color = Vic3Theme.DIVIDER_BRASS
		sb_n.border_width_bottom = 1
		sb_n.content_margin_left = 6.0
		sb_n.content_margin_right = 6.0
		sb_n.content_margin_top = 3.0
		sb_n.content_margin_bottom = 3.0
		var sb_h := sb_n.duplicate() as StyleBoxFlat
		sb_h.bg_color = Color(0.115, 0.175, 0.188, 0.90)
		sb_h.border_color = Vic3Theme.BRASS_FRAME
		hdr_btn.add_theme_stylebox_override("normal", sb_n)
		hdr_btn.add_theme_stylebox_override("hover", sb_h)
		hdr_btn.add_theme_stylebox_override("pressed", sb_h)
		hdr_btn.add_theme_stylebox_override("focus", sb_n)
	elif vtheme != null:
		hdr_btn.add_theme_stylebox_override("normal", vtheme.card_style(false, false))
	else:
		hdr_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.13, 0.19, 0.21, 0.90), Vic3Theme.HAIRLINE, 1, 3, 8, 4))
	hdr_btn.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	if vtheme != null:
		hdr_btn.add_theme_font_override("font", vtheme.font("display"))
	hdr_btn.add_theme_font_size_override("font_size", 12)
	root.add_child(hdr_btn)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 2)
	body.visible = expanded_default
	root.add_child(body)

	var update_lbl := func(is_exp: bool):
		var arrow: String = "▾ " if is_exp else "▸ "
		hdr_btn.text = arrow + title + (("  (%s)" % count_text) if count_text != "" else "")

	update_lbl.call(expanded_default)
	hdr_btn.pressed.connect(func():
		body.visible = not body.visible
		update_lbl.call(body.visible)
		if on_toggled.is_valid():
			on_toggled.call(body.visible)
	)
	return {"root": root, "header": hdr_btn, "body": body}


static func make_building_tile(
	vtheme: Vic3Theme,
	bid: String,
	bname: String,
	group: String,
	level: int,
	queued: int,
	profit_str: String,
	profit_col: Color,
	eff_ratio: float,
	can_build: bool,
	can_demolish: bool,
	on_build: Callable,
	on_demolish: Callable,
	on_inspect: Callable,
	overlay: TooltipOverlay = null,
	tip_key: String = "",
	is_subsidized: bool = false,
	can_subsidize: bool = false,
	subsidy_reason: String = "",
	on_toggle_subsidy: Callable = Callable()
) -> PanelContainer:
	## Authentic Victoria 3 square oil-painting building tile (seen in v3_ref_tier_s_state_buildings.jpg).
	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(108.0, 134.0)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_FILL
	if vtheme != null:
		tile.add_theme_stylebox_override("panel", vtheme.card_style(level > 0, false))
	else:
		tile.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color("#152023"), Vic3Theme.HAIRLINE, 1, 4, 4, 4))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	tile.add_child(vbox)

	# Title bar (compact display font)
	var name_btn := Button.new()
	name_btn.text = bname
	name_btn.theme_type_variation = "GhostButton"
	name_btn.clip_text = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if vtheme != null:
		name_btn.add_theme_font_override("font", vtheme.font("display"))
	name_btn.add_theme_font_size_override("font_size", 11)
	name_btn.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE if level > 0 else Vic3Theme.TEXT_BODY)
	if on_inspect.is_valid():
		name_btn.pressed.connect(on_inspect)
	vbox.add_child(name_btn)

	# Artwork frame with gilded brass card_frame, profit badge & employment bar
	var art_box := Control.new()
	art_box.custom_minimum_size = Vector2(0.0, 58.0)
	art_box.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(art_box)

	var tex: Texture2D = vtheme.building_texture(bid, group) if vtheme != null else null
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(tr)

	var frame_tex: Texture2D = vtheme.ui_texture("card_frame") if vtheme != null else null
	if frame_tex != null:
		var fr_np := NinePatchRect.new()
		fr_np.texture = frame_tex
		fr_np.patch_margin_left = 10
		fr_np.patch_margin_top = 10
		fr_np.patch_margin_right = 10
		fr_np.patch_margin_bottom = 10
		fr_np.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fr_np.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(fr_np)

	if profit_str != "":
		var prof_bg := PanelContainer.new()
		prof_bg.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.05, 0.08, 0.09, 0.88), Vic3Theme.BRASS_FRAME, 1, 3, 4, 1))
		prof_bg.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		prof_bg.offset_left = -4.0
		prof_bg.offset_top = 3.0
		prof_bg.offset_right = -3.0
		prof_bg.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		prof_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pl := Label.new()
		pl.text = profit_str
		pl.add_theme_font_size_override("font_size", 10)
		pl.add_theme_color_override("font_color", profit_col)
		if vtheme != null:
			pl.add_theme_font_override("font", vtheme.font("numbers"))
		prof_bg.add_child(pl)
		art_box.add_child(prof_bg)

	if level > 0 and (can_subsidize or is_subsidized or subsidy_reason != ""):
		var sub_btn := Button.new()
		sub_btn.name = "SubCornerBtn_" + bid
		sub_btn.text = "£"
		sub_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
		sub_btn.offset_left = 3.0
		sub_btn.offset_top = 3.0
		sub_btn.offset_right = 25.0
		sub_btn.offset_bottom = 25.0
		sub_btn.custom_minimum_size = Vector2(22.0, 22.0)
		sub_btn.add_theme_font_size_override("font_size", 11)
		if is_subsidized:
			var sb_on := Vic3Theme.flat_box(Color("#1f5743"), Vic3Theme.BRASS_BRIGHT, 1, 4, 2, 1)
			sub_btn.add_theme_stylebox_override("normal", sb_on)
			sub_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color("#286e55"), Vic3Theme.BRASS_BRIGHT, 1, 4, 2, 1))
			sub_btn.add_theme_color_override("font_color", Color("#ffe89c"))
		elif can_subsidize:
			var sb_off := Vic3Theme.flat_box(Color(0.06, 0.10, 0.12, 0.88), Vic3Theme.BRASS_FRAME, 1, 4, 2, 1)
			sub_btn.add_theme_stylebox_override("normal", sb_off)
			sub_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color("#1e3d35"), Vic3Theme.BRASS_BRIGHT, 1, 4, 2, 1))
			sub_btn.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		else:
			sub_btn.add_theme_stylebox_override("disabled", Vic3Theme.flat_box(Color(0.06, 0.08, 0.09, 0.72), Vic3Theme.HAIRLINE_SOFT, 1, 4, 2, 1))
			sub_btn.add_theme_color_override("font_disabled_color", Vic3Theme.TEXT_MUTED)
			sub_btn.disabled = true
			sub_btn.modulate = Color(1.0, 1.0, 1.0, 0.50)
		if on_toggle_subsidy.is_valid():
			sub_btn.pressed.connect(on_toggle_subsidy)
		if overlay != null:
			var s_title: String = "财政补贴中（点此停补）" if is_subsidized else ("开启国家财政补贴" if can_subsidize else "不可启用补贴")
			var s_body: String = "由国库兜底亏损并维持满员用工开工率。" if (is_subsidized or can_subsidize) else subsidy_reason
			TooltipBinder.bind_custom(sub_btn, overlay, s_title, s_body)
		art_box.add_child(sub_btn)

	# Employment / efficiency bar
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(eff_ratio * 100.0, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 5.0)
	vbox.add_child(bar)

	# Bottom sculpted wood-medallion [-] [Lv +N] [+] stepper (authentic V3!)
	var step := HBoxContainer.new()
	step.add_theme_constant_override("separation", 4)
	vbox.add_child(step)

	if can_demolish:
		var m_btn := Button.new()
		m_btn.text = "−"
		m_btn.theme_type_variation = "RoundNavButton"
		m_btn.custom_minimum_size = Vector2(24.0, 24.0)
		m_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		m_btn.add_theme_font_size_override("font_size", 12)
		if on_demolish.is_valid():
			m_btn.pressed.connect(on_demolish)
		step.add_child(m_btn)

	var lv_pill := PanelContainer.new()
	lv_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv_pill.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color("#0c1416"), Vic3Theme.BRASS_DIM if level > 0 else Vic3Theme.HAIRLINE_SOFT, 1, 3, 4, 2))
	step.add_child(lv_pill)

	var lv_lbl := Label.new()
	lv_lbl.text = "%d%s" % [level, (" +%d" % queued) if queued > 0 else ""]
	lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv_lbl.add_theme_font_size_override("font_size", 11)
	lv_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if level > 0 else Vic3Theme.TEXT_MUTED)
	if vtheme != null:
		lv_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	lv_pill.add_child(lv_lbl)

	if can_build:
		var p_btn := Button.new()
		p_btn.text = "+"
		p_btn.theme_type_variation = "RoundNavButton"
		p_btn.modulate = Color(0.92, 1.12, 0.94, 1.0)
		p_btn.custom_minimum_size = Vector2(24.0, 24.0)
		p_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p_btn.add_theme_font_size_override("font_size", 12)
		if on_build.is_valid():
			p_btn.pressed.connect(on_build)
		step.add_child(p_btn)

	if overlay != null and tip_key != "":
		TooltipBinder.bind(tile, overlay, tip_key)
	return tile


static func make_add_building_tile(
	vtheme: Vic3Theme,
	avail_count: int,
	on_click: Callable,
	overlay: TooltipOverlay = null,
	subtitle_override: String = ""
) -> PanelContainer:
	## Equal-sized "+" placeholder tile that matches make_building_tile (108x134) pixel-for-pixel.
	var tile := PanelContainer.new()
	tile.name = "AddNewBuildingTile"
	tile.custom_minimum_size = Vector2(108.0, 134.0)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_FILL

	var st_norm := Vic3Theme.flat_box(Color(0.075, 0.112, 0.122, 0.90), Vic3Theme.BRASS_DIM, 1, 5, 4, 4)
	var st_hov := Vic3Theme.flat_box(Color(0.115, 0.172, 0.184, 0.96), Vic3Theme.BRASS_BRIGHT, 2, 5, 4, 4)
	tile.add_theme_stylebox_override("panel", st_norm)

	var btn := Button.new()
	btn.name = "AddNewBuildingBtn"
	btn.flat = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb := StyleBoxEmpty.new()
	for s_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(s_name, empty_sb)
	btn.mouse_entered.connect(func(): tile.add_theme_stylebox_override("panel", st_hov))
	btn.mouse_exited.connect(func(): tile.add_theme_stylebox_override("panel", st_norm))
	if on_click.is_valid():
		btn.pressed.connect(on_click)
	tile.add_child(btn)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_child(vb)

	var plus_lbl := Label.new()
	plus_lbl.text = "＋"
	plus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus_lbl.add_theme_font_size_override("font_size", 36)
	plus_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vtheme != null:
		plus_lbl.add_theme_font_override("font", vtheme.font("display"))
	vb.add_child(plus_lbl)

	var title_lbl := Label.new()
	title_lbl.text = "新建产业"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vtheme != null:
		title_lbl.add_theme_font_override("font", vtheme.font("display"))
	vb.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = subtitle_override if subtitle_override != "" else ("%d 种未建可造" % avail_count)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 10)
	sub_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sub_lbl)

	if overlay != null:
		TooltipBinder.bind_custom(btn, overlay, "新建尚未建造的产业建筑", "点开本州未建产业目录，从中选取工业、农业、基建或奇观开始建造（当前有 %d 种可用）。" % avail_count)
	return tile


static func make_kpi_metric(
	vtheme: Vic3Theme,
	icon_key: String,
	value_text: String,
	value_color: Color = Vic3Theme.TEXT_TITLE,
	overlay: TooltipOverlay = null,
	tip_key: String = ""
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	if vtheme != null and icon_key != "":
		row.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_key, 15.0))

	var lbl := Label.new()
	lbl.name = "ValueLabel"
	lbl.text = value_text
	lbl.add_theme_color_override("font_color", value_color)
	if vtheme != null:
		lbl.add_theme_font_override("font", vtheme.font("numbers"))
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	if overlay != null and tip_key != "":
		TooltipBinder.bind(row, overlay, tip_key)
	return row


static func make_flag_node(cid: String, meta: Dictionary = {}, sz: Vector2 = Vector2(36.0, 24.0)) -> Control:
	return FlagCanvas.new(cid, meta, sz)


static func make_sparkline(values: Array, line_col: Color, min_h: float = 52.0, unit_prefix: String = "", vtheme: Vic3Theme = null) -> Control:
	return SparklineGraph.new(vtheme, values, line_col, min_h, unit_prefix)


static func make_badge(text_str: String, col: Color, filled: bool = false, font_size: int = 10) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := Color(col.r, col.g, col.b, 0.24 if filled else 0.10)
	var bdr := Color(col.r, col.g, col.b, 0.85 if filled else 0.48)
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(bg, bdr, 1, 3, 6, 2))
	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE if filled else col.lightened(0.15))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_child(lbl)
	return pnl


static func make_progress_row(
	vtheme: Vic3Theme,
	left_lbl: String,
	ratio: float,
	fill_col: Color,
	right_lbl: String,
	bar_h: float = 22.0,
	overlay: TooltipOverlay = null,
	tip_token: String = ""
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.custom_minimum_size = Vector2(0.0, bar_h)
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.065, 0.102, 0.112, 0.92), Vic3Theme.HAIRLINE, 1, 3, 6, 2))

	var stack := Control.new()
	stack.custom_minimum_size = Vector2(0.0, maxf(16.0, bar_h - 4.0))
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_child(stack)

	var bg_bar := ProgressBar.new()
	bg_bar.min_value = 0.0
	bg_bar.max_value = 100.0
	bg_bar.value = clampf(ratio * 100.0, 0.0, 100.0)
	bg_bar.show_percentage = false
	bg_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_bar.add_theme_stylebox_override("background", Vic3Theme.flat_box(Color(0.04, 0.065, 0.075, 0.85), Color(0, 0, 0, 0), 0, 2, 0, 0))
	bg_bar.add_theme_stylebox_override("fill", Vic3Theme.flat_box(Color(fill_col.r, fill_col.g, fill_col.b, 0.40), Color(0, 0, 0, 0), 0, 2, 0, 0))
	stack.add_child(bg_bar)

	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(hb)

	var l := Label.new()
	l.text = " " + left_lbl
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)

	var r := Label.new()
	r.text = right_lbl + " "
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", 11)
	r.add_theme_color_override("font_color", fill_col.lightened(0.22))
	if vtheme != null:
		r.add_theme_font_override("font", vtheme.font("numbers"))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(r)

	if overlay != null and tip_token != "":
		TooltipBinder.bind(pnl, overlay, tip_token)
	return pnl


static func make_diverging_bar(ratio_neg1_to_1: float, neg_col: Color = Vic3Theme.RED, pos_col: Color = Vic3Theme.GREEN, sz: Vector2 = Vector2(76.0, 10.0)) -> Control:
	var bar := DivergingBar.new(ratio_neg1_to_1, pos_col, neg_col)
	bar.custom_minimum_size = sz
	return bar


static func make_five_coin_row(
	vtheme: Vic3Theme,
	title_str: String,
	icon_key: String,
	tiers: Array,
	active_idx: int,
	label_fn: Callable,
	tip_fn: Callable,
	on_select: Callable,
	overlay: TooltipOverlay = null
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.12, 0.135, 0.94), Vic3Theme.HAIRLINE, 1, 4, 8, 5))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	pnl.add_child(hb)

	if vtheme != null and icon_key != "":
		hb.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_key, 15.0))

	var tl := Label.new()
	tl.text = title_str
	tl.custom_minimum_size = Vector2(56.0, 0.0)
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	if vtheme != null:
		tl.add_theme_font_override("font", vtheme.font("display"))
	hb.add_child(tl)

	var tier_cols := [Vic3Theme.GREEN, Color("#a5c787"), Vic3Theme.BRASS_BRIGHT, Vic3Theme.AMBER, Vic3Theme.RED]
	var num_f: Font = vtheme.font("numbers") if vtheme != null else null
	for i in range(tiers.size()):
		var tspec = tiers[i]
		var lbl_s: String = str(label_fn.call(i, tspec)) if label_fn.is_valid() else str(i + 1)
		var tcol: Color = tier_cols[clampi(i, 0, tier_cols.size() - 1)]
		var b := FiveStepTierButton.new(i, active_idx, lbl_s, tcol, num_f)
		var cap_i: int = i
		if on_select.is_valid():
			b.pressed.connect(func(): on_select.call(cap_i))
		if overlay != null and tip_fn.is_valid():
			var tip_data = tip_fn.call(i, tspec)
			if tip_data is Dictionary:
				TooltipBinder.bind_custom(b, overlay, str(tip_data.get("title", title_str)), str(tip_data.get("body", "")), str(tip_data.get("sub", "")))
			elif str(tip_data) != "":
				TooltipBinder.bind_custom(b, overlay, title_str, str(tip_data), "")
		hb.add_child(b)
	return pnl


static func make_good_io_strip(
	vtheme: Vic3Theme,
	inputs: Dictionary,
	outputs: Dictionary,
	in_mult: float = 1.0,
	out_mult: float = 1.0,
	overlay: TooltipOverlay = null
) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 3)
	for ik in inputs:
		var gid: String = str(ik)
		var qty: float = float(inputs[ik]) * in_mult
		flow.add_child(_make_good_chip(vtheme, gid, "-%.0f" % qty if absf(qty - round(qty)) < 0.05 else "-%.1f" % qty, Vic3Theme.RED, overlay))
	if not inputs.is_empty() and not outputs.is_empty():
		var arr := Label.new()
		arr.text = "→"
		arr.add_theme_font_size_override("font_size", 11)
		arr.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		flow.add_child(arr)
	for ok in outputs:
		var ogid: String = str(ok)
		var oqty: float = float(outputs[ok]) * out_mult
		flow.add_child(_make_good_chip(vtheme, ogid, "+%.0f" % oqty if absf(oqty - round(oqty)) < 0.05 else "+%.1f" % oqty, Vic3Theme.GREEN, overlay))
	return flow


static func _make_good_chip(vtheme: Vic3Theme, gid: String, qty_s: String, col: Color, overlay: TooltipOverlay = null) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(col.r, col.g, col.b, 0.10), Color(col.r, col.g, col.b, 0.35), 1, 3, 4, 1))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_child(hb)
	var gtex: Texture2D = vtheme.good_texture(gid) if vtheme != null else null
	if gtex != null:
		var tr := TextureRect.new()
		tr.texture = gtex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(16.0, 16.0)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr)
	var gnm: String = str(Data.GOODS.get(gid, {}).get("name", gid))
	var lb := Label.new()
	lb.text = "%s %s" % [gnm, qty_s]
	lb.add_theme_font_size_override("font_size", 10)
	lb.add_theme_color_override("font_color", col.lightened(0.18))
	if vtheme != null:
		lb.add_theme_font_override("font", vtheme.font("numbers"))
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lb)
	if overlay != null:
		TooltipBinder.bind_entity(pnl, overlay, "good", gid)
	return pnl


static func make_section_header(vtheme: Vic3Theme, title: String, right_text: String = "", icon_key: String = "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	if vtheme != null and icon_key != "" and vtheme.icon_texture(icon_key) != null:
		hb.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_key, 15.0))
	var t := Label.new()
	t.text = title
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	if vtheme != null:
		t.add_theme_font_override("font", vtheme.font("display"))
	t.add_theme_font_size_override("font_size", Vic3Theme.FONT_SECTION)
	hb.add_child(t)
	if right_text != "":
		var r := Label.new()
		r.text = right_text
		r.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		if vtheme != null:
			r.add_theme_font_override("font", vtheme.font("numbers"))
		r.add_theme_font_size_override("font_size", 11)
		hb.add_child(r)
	v.add_child(make_ornamental_divider(vtheme))
	return v


static func make_stat_card(
	vtheme: Vic3Theme,
	title: String,
	value: String,
	subtext: String = "",
	accent: Color = Vic3Theme.BRASS_BRIGHT,
	icon_key: String = "",
	overlay: TooltipOverlay = null,
	tip_key: String = ""
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.082, 0.128, 0.140, 0.94)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.border_width_top = 2
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	pnl.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_child(vb)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 5)
	thb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(thb)
	if vtheme != null and icon_key != "" and vtheme.icon_texture(icon_key) != null:
		thb.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_key, 13.0, accent))
	var tl := Label.new()
	tl.text = title
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	tl.add_theme_font_size_override("font_size", 11)
	tl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thb.add_child(tl)

	var vl := Label.new()
	vl.text = value
	vl.clip_text = true
	vl.add_theme_font_size_override("font_size", 16)
	vl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE if accent == Vic3Theme.BRASS_BRIGHT else accent.lightened(0.15))
	if vtheme != null:
		vl.add_theme_font_override("font", vtheme.font("numbers"))
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(vl)

	if subtext != "":
		var sl := Label.new()
		sl.text = subtext
		sl.clip_text = true
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", Vic3Theme.TEXT_DIM)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sl)

	if overlay != null and tip_key != "":
		TooltipBinder.bind(pnl, overlay, tip_key)
	return pnl


static func make_empty_state(
	vtheme: Vic3Theme,
	icon_key: String,
	title: String,
	subtitle: String = "",
	action_label: String = "",
	on_action: Callable = Callable()
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.068, 0.105, 0.116, 0.78), Vic3Theme.HAIRLINE, 1, 5, 16, 18))

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	pnl.add_child(vb)

	if vtheme != null and icon_key != "" and vtheme.icon_texture(icon_key) != null:
		var ic := Vic3Theme.make_tinted_icon(vtheme, icon_key, 26.0, Color(0.62, 0.56, 0.42, 0.65))
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(ic)

	var tl := Label.new()
	tl.text = title
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if vtheme != null:
		tl.add_theme_font_override("font", vtheme.font("display"))
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	vb.add_child(tl)

	if subtitle != "":
		var sl := Label.new()
		sl.text = subtitle
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		vb.add_child(sl)

	if action_label != "" and on_action.is_valid():
		var btn := Button.new()
		btn.text = action_label
		btn.theme_type_variation = "TimberButton"
		btn.custom_minimum_size = Vector2(140.0, 28.0)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(on_action)
		vb.add_child(btn)

	return pnl


static func make_table_header(
	vtheme: Vic3Theme,
	columns: Array,
	sort_by: String = "",
	sort_desc: bool = true,
	on_sort: Callable = Callable()
) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.108, 0.118, 0.94)
	sb.border_color = Vic3Theme.DIVIDER_BRASS
	sb.border_width_bottom = 1
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	pnl.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	pnl.add_child(hb)

	for col_v in columns:
		var c: Dictionary = col_v
		var lbl_s: String = str(c.get("label", ""))
		var key_s: String = str(c.get("key", ""))
		var w: float = float(c.get("width", 0.0))
		var align_mode: HorizontalAlignment = c.get("align", HORIZONTAL_ALIGNMENT_LEFT if w <= 0.0 else HORIZONTAL_ALIGNMENT_RIGHT)
		if key_s != "" and on_sort.is_valid():
			var b := Button.new()
			var is_act: bool = (sort_by == key_s)
			var arrow: String = (" ▾" if sort_desc else " ▴") if is_act else ""
			b.text = lbl_s + arrow
			b.theme_type_variation = "GhostButton"
			b.alignment = align_mode
			if w > 0.0:
				b.custom_minimum_size = Vector2(w, 22.0)
			else:
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.custom_minimum_size = Vector2(0.0, 22.0)
			b.add_theme_font_size_override("font_size", 11)
			b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_act else Vic3Theme.TEXT_MUTED)
			var cap_k: String = key_s
			b.pressed.connect(func(): on_sort.call(cap_k))
			hb.add_child(b)
		else:
			var l := Label.new()
			l.text = lbl_s
			l.horizontal_alignment = align_mode
			if w > 0.0:
				l.custom_minimum_size = Vector2(w, 0.0)
			else:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.add_theme_font_size_override("font_size", 11)
			l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			hb.add_child(l)
	return pnl


static func make_inline_progress_row(
	vtheme: Vic3Theme,
	left_lbl: String,
	right_lbl: String,
	ratio: float,
	fill_col: Color,
	right_col: Color,
	on_click: Callable = Callable(),
	overlay: TooltipOverlay = null,
	tip_key: String = "",
	row_h: float = 26.0
) -> Button:
	var btn := Button.new()
	btn.theme_type_variation = "GhostButton"
	btn.custom_minimum_size = Vector2(0.0, row_h)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on_click.is_valid():
		btn.pressed.connect(on_click)
	if overlay != null and tip_key != "":
		TooltipBinder.bind(btn, overlay, tip_key)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(ratio * 100.0, 0.0, 100.0)
	bar.show_percentage = false
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", Vic3Theme.flat_box(Color(0.06, 0.095, 0.106, 0.55), Color(0, 0, 0, 0), 0, 3, 0, 0))
	bar.add_theme_stylebox_override("fill", Vic3Theme.flat_box(Color(fill_col.r, fill_col.g, fill_col.b, 0.24), Color(0, 0, 0, 0), 0, 3, 0, 0))
	btn.add_child(bar)

	var accent_strip := ColorRect.new()
	accent_strip.color = Color(fill_col.r, fill_col.g, fill_col.b, 0.85)
	accent_strip.position = Vector2(0.0, 3.0)
	accent_strip.size = Vector2(2.5, maxf(10.0, row_h - 6.0))
	accent_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(accent_strip)

	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7.0
	hb.offset_right = -6.0
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	var l := Label.new()
	l.text = left_lbl
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)

	var r := Label.new()
	r.text = right_lbl
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", 11)
	r.add_theme_color_override("font_color", right_col)
	if vtheme != null:
		r.add_theme_font_override("font", vtheme.font("numbers"))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(r)

	return btn


static func make_queue_arrow_button(
	direction: int,
	is_disabled: bool,
	on_trigger: Callable,
	feedback = null,
	overlay: TooltipOverlay = null,
	btn_size: Vector2 = Vector2(24.0, 22.0),
	btn_name: String = ""
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.theme_type_variation = "CompactPillButton"
	btn.custom_minimum_size = btn_size
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.disabled = is_disabled
	btn.focus_mode = Control.FOCUS_NONE
	if btn_name != "":
		btn.name = btn_name

	var icon := QueueArrowIcon.new(direction, is_disabled)
	btn.add_child(icon)
	btn.mouse_entered.connect(func():
		icon.is_hovered = true
		icon.queue_redraw()
	)
	btn.mouse_exited.connect(func():
		icon.is_hovered = false
		icon.queue_redraw()
	)

	if not is_disabled:
		UIFeedback.bind_tactile(btn, feedback, "click", 1.06, 0.92)
		var shift_flag: Array[bool] = [false]
		btn.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				shift_flag[0] = ev.shift_pressed
		)
		btn.pressed.connect(func():
			var to_ext: bool = shift_flag[0] or Input.is_key_pressed(KEY_SHIFT)
			shift_flag[0] = false
			if on_trigger.is_valid():
				on_trigger.call(to_ext)
		)

	if overlay != null:
		if direction < 0:
			TooltipBinder.bind_custom(
				btn, overlay, "上移施工优先级",
				"点击：上移一位\nShift + 点击：直接移至队列最前",
				"当前已位于官营队列最前" if is_disabled else "调整官营施工队列顺序"
			)
		else:
			TooltipBinder.bind_custom(
				btn, overlay, "下移施工优先级",
				"点击：下移一位\nShift + 点击：直接移至队列最后",
				"当前已位于官营队列最后" if is_disabled else "调整官营施工队列顺序"
			)

	return btn


class PieChartControl extends Control:
	var slices: Array = []
	var title_text: String = ""
	var vtheme: Vic3Theme = null

	func _init(p_theme: Vic3Theme, p_slices: Array, p_title: String = "", p_min_h: float = 176.0) -> void:
		vtheme = p_theme
		slices = p_slices
		title_text = p_title
		custom_minimum_size = Vector2(260.0, p_min_h)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 80.0 or r.size.y < 80.0:
			return
		draw_rect(r, Color(0.06, 0.08, 0.09, 0.90))
		draw_rect(r, Vic3Theme.HAIRLINE, false, 1.0)
		var fb: Font = vtheme.font("body") if vtheme != null else ThemeDB.fallback_font
		var fn: Font = vtheme.font("numbers") if vtheme != null else ThemeDB.fallback_font
		var y_off: float = 8.0
		if title_text != "" and fb != null:
			draw_string(fb, Vector2(10.0, 20.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 11, Vic3Theme.BRASS_BRIGHT)
			y_off = 26.0
		var total: float = 0.0
		for sl_v in slices:
			if sl_v is Dictionary:
				total += maxf(0.0, float(sl_v.get("value", 0.0)))
		if total <= 0.001:
			if fb != null:
				draw_string(fb, Vector2(12.0, y_off + 36.0), "该商品当前尚未形成全球规模产量", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24.0, 11, Vic3Theme.TEXT_DIM)
			return
		var pie_area_h: float = maxf(40.0, r.size.y - y_off - 10.0)
		var radius: float = clampf(minf(pie_area_h * 0.44, r.size.x * 0.21), 28.0, 68.0)
		var center := Vector2(14.0 + radius, y_off + pie_area_h * 0.5)
		var ang: float = -PI * 0.5
		for sl_v in slices:
			if not (sl_v is Dictionary):
				continue
			var sl: Dictionary = sl_v
			var val: float = maxf(0.0, float(sl.get("value", 0.0)))
			if val <= 0.0:
				continue
			var span: float = (val / total) * TAU
			var col: Color = sl.get("color", Vic3Theme.BRASS_BRIGHT)
			var steps: int = maxi(4, int(ceil(span / 0.14)))
			var poly := PackedVector2Array([center])
			for si in range(steps + 1):
				var a: float = ang + span * (float(si) / float(steps))
				poly.append(center + Vector2(cos(a) * radius, sin(a) * radius))
			draw_colored_polygon(poly, col)
			draw_line(center, center + Vector2(cos(ang) * radius, sin(ang) * radius), Color(0.07, 0.07, 0.08, 0.85), 1.2)
			ang += span
		draw_arc(center, radius, 0.0, TAU, 48, Vic3Theme.BRASS_FRAME, 1.5, true)
		draw_arc(center, radius * 0.36, 0.0, TAU, 32, Color(0.07, 0.08, 0.09, 0.92), 1.0, true)
		draw_circle(center, radius * 0.34, Color(0.07, 0.09, 0.10, 0.96))
		if fn != null:
			draw_string(fn, center + Vector2(-radius * 0.32, 4.0), "100%", HORIZONTAL_ALIGNMENT_CENTER, radius * 0.64, 10, Vic3Theme.TEXT_TITLE)

		var lx: float = center.x + radius + 16.0
		var ly: float = y_off + 14.0
		var leg_w: float = maxf(60.0, r.size.x - lx - 10.0)
		for sl_v in slices:
			if not (sl_v is Dictionary):
				continue
			var sl: Dictionary = sl_v
			var val: float = maxf(0.0, float(sl.get("value", 0.0)))
			if val <= 0.0:
				continue
			if ly > r.size.y - 6.0:
				break
			var col: Color = sl.get("color", Vic3Theme.BRASS_BRIGHT)
			draw_rect(Rect2(lx, ly - 9.0, 10.0, 10.0), col)
			draw_rect(Rect2(lx, ly - 9.0, 10.0, 10.0), Vic3Theme.BRASS_FRAME, false, 0.8)
			var pct: float = (val / total) * 100.0
			var lbl_s: String = "%s  %.1f%%" % [str(sl.get("label", "")), pct]
			if fb != null:
				draw_string(fb, Vector2(lx + 15.0, ly), lbl_s, HORIZONTAL_ALIGNMENT_LEFT, leg_w - 15.0, 10, Vic3Theme.TEXT_TITLE if bool(sl.get("is_player", false)) else Vic3Theme.TEXT_BODY)
			ly += 19.0


class ExchangeRateChart extends Control:
	var series_list: Array = []
	var current_week: int = 0
	var vtheme: Vic3Theme = null

	func _init(p_theme: Vic3Theme, p_series: Array, p_week: int = 0, p_min_h: float = 156.0) -> void:
		vtheme = p_theme
		series_list = p_series
		current_week = p_week
		custom_minimum_size = Vector2(240.0, p_min_h)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 80.0 or r.size.y < 60.0:
			return
		draw_rect(r, Color(0.05, 0.08, 0.09, 0.92))
		draw_rect(r, Vic3Theme.HAIRLINE, false, 1.0)
		var fb: Font = vtheme.font("body") if vtheme != null else ThemeDB.fallback_font
		var fn: Font = vtheme.font("numbers") if vtheme != null else ThemeDB.fallback_font

		var min_v: float = 0.88
		var max_v: float = 1.12
		var max_pts: int = 0
		for s_v in series_list:
			if not (s_v is Dictionary):
				continue
			var vals: Array = Array(s_v.get("values", []))
			max_pts = maxi(max_pts, vals.size())
			for v in vals:
				var fv: float = float(v)
				if is_finite(fv):
					min_v = minf(min_v, fv)
					max_v = maxf(max_v, fv)
		var pad_v: float = maxf(0.04, (max_v - min_v) * 0.14)
		min_v = maxf(0.20, min_v - pad_v)
		max_v = minf(2.00, max_v + pad_v)
		var span_v: float = maxf(0.06, max_v - min_v)

		var leg_h: float = 20.0
		var plot := Rect2(44.0, 12.0 + leg_h, r.size.x - 56.0, r.size.y - 34.0 - leg_h)
		if plot.size.x < 20.0 or plot.size.y < 20.0:
			return

		var lx: float = 10.0
		for s_v in series_list:
			if not (s_v is Dictionary):
				continue
			var sd: Dictionary = s_v
			var scol: Color = sd.get("color", Vic3Theme.BRASS_BRIGHT)
			var vals_s: Array = Array(sd.get("values", []))
			var cur_rate: float = float(vals_s[vals_s.size() - 1]) if not vals_s.is_empty() else 1.0
			draw_line(Vector2(lx, 15.0), Vector2(lx + 12.0, 15.0), scol, 2.4)
			var txt: String = "%s %.2f×" % [str(sd.get("label", "")), cur_rate]
			if fb != null:
				draw_string(fb, Vector2(lx + 15.0, 19.0), txt, HORIZONTAL_ALIGNMENT_LEFT, 96.0, 10, scol.lightened(0.18))
			lx += 94.0
			if lx > r.size.x - 60.0:
				break

		for f in [0.0, 0.5, 1.0]:
			var gy: float = plot.position.y + plot.size.y * float(f)
			var gv: float = max_v - span_v * float(f)
			draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(1.0, 1.0, 1.0, 0.07), 1.0)
			if fn != null:
				draw_string(fn, Vector2(4.0, gy + 4.0), "%.2f×" % gv, HORIZONTAL_ALIGNMENT_RIGHT, 36.0, 9, Vic3Theme.TEXT_MUTED)
		if 1.0 >= min_v and 1.0 <= max_v:
			var py_par: float = plot.position.y + plot.size.y * (1.0 - (1.0 - min_v) / span_v)
			draw_line(Vector2(plot.position.x, py_par), Vector2(plot.end.x, py_par), Color(0.86, 0.74, 0.44, 0.38), 1.0)

		if max_pts < 2:
			if fb != null:
				draw_string(fb, Vector2(plot.position.x + 8.0, plot.position.y + plot.size.y * 0.54), "开局采样已记录，推进时间后展开汇率趋势曲线", HORIZONTAL_ALIGNMENT_LEFT, plot.size.x - 16.0, 10, Vic3Theme.TEXT_DIM)
		else:
			for s_v in series_list:
				if not (s_v is Dictionary):
					continue
				var sd: Dictionary = s_v
				var vals: Array = Array(sd.get("values", []))
				if vals.size() < 2:
					continue
				var scol: Color = sd.get("color", Vic3Theme.BRASS_BRIGHT)
				var lw: float = 2.4 if bool(sd.get("primary", false)) else 1.5
				var pts := PackedVector2Array()
				var denom: float = float(maxi(1, vals.size() - 1))
				for vi in range(vals.size()):
					var fv: float = clampf(float(vals[vi]), min_v, max_v)
					var px: float = plot.position.x + plot.size.x * (float(vi) / denom)
					var py: float = plot.position.y + plot.size.y * (1.0 - (fv - min_v) / span_v)
					pts.append(Vector2(px, py))
				draw_polyline(pts, scol, lw, true)
				draw_circle(pts[pts.size() - 1], 3.0 if bool(sd.get("primary", false)) else 2.2, scol)

		var cur_yr: int = 1836 + int(floor(float(current_week) / 52.0))
		if fn != null:
			draw_string(fn, Vector2(plot.position.x, r.size.y - 6.0), "1836年", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 9, Vic3Theme.TEXT_MUTED)
			draw_string(fn, Vector2(plot.end.x - 68.0, r.size.y - 6.0), "%d年 (第%d周)" % [cur_yr, current_week], HORIZONTAL_ALIGNMENT_RIGHT, 70.0, 9, Vic3Theme.TEXT_MUTED)


static func make_pie_chart(vtheme: Vic3Theme, slices: Array, title: String = "", min_h: float = 176.0) -> Control:
	return PieChartControl.new(vtheme, slices, title, min_h)


static func make_fx_chart(vtheme: Vic3Theme, series_list: Array, current_week: int = 0, min_h: float = 156.0) -> Control:
	return ExchangeRateChart.new(vtheme, series_list, current_week, min_h)

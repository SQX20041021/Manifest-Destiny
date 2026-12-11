extends RefCounted
## Custom Victorian 3 Canvas ornaments drawn natively inside Godot Control nodes:
## beveled chamfered HUD slabs with damask weave & double brass molding, burgundy velvet
## arched headers, ornamental brass dividers, clockwork speed dial, metallic reserve bar,
## and embossed sovereign coin selectors.


class ShapedSlabContainer extends MarginContainer:
	var cut_tl: float = 0.0
	var cut_tr: float = 0.0
	var cut_bl: float = 0.0
	var cut_br: float = 0.0
	var fill_top: Color = Color(0.118, 0.168, 0.178, 0.97)
	var fill_bot: Color = Color(0.074, 0.112, 0.122, 0.97)
	var damask_tex: Texture2D = null
	var damask_alpha: float = 0.085
	var draw_shadow: bool = true
	var brass_outer: Color = Color("#c6a463")
	var brass_inner: Color = Color(0.44, 0.35, 0.20, 0.58)
	var pad_top_sheen: float = 22.0

	func _init(
		p_cut_tl: float = 0.0,
		p_cut_tr: float = 0.0,
		p_cut_bl: float = 0.0,
		p_cut_br: float = 0.0,
		p_damask: Texture2D = null
	) -> void:
		cut_tl = p_cut_tl
		cut_tr = p_cut_tr
		cut_bl = p_cut_bl
		cut_br = p_cut_br
		damask_tex = p_damask
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 8.0 or h < 8.0:
			return
		var ctl: float = minf(cut_tl, minf(w * 0.35, h * 0.45))
		var ctr: float = minf(cut_tr, minf(w * 0.35, h * 0.45))
		var cbl: float = minf(cut_bl, minf(w * 0.35, h * 0.45))
		var cbr: float = minf(cut_br, minf(w * 0.35, h * 0.45))

		var poly := PackedVector2Array([
			Vector2(ctl, 0.0),
			Vector2(w - ctr, 0.0),
			Vector2(w, ctr),
			Vector2(w, h - cbr),
			Vector2(w - cbr, h),
			Vector2(cbl, h),
			Vector2(0.0, h - cbl),
			Vector2(0.0, ctl),
		])

		if draw_shadow:
			var sh_poly := PackedVector2Array()
			for pt in poly:
				sh_poly.append(pt + Vector2(0.0, 4.0))
			draw_colored_polygon(sh_poly, Color(0.015, 0.02, 0.025, 0.56))

		draw_colored_polygon(poly, fill_bot)

		# Smooth 5-band vertical satin dome gradient clipped inside top/bottom chamfers
		var grad_steps := 5
		for gi in range(grad_steps):
			var y0: float = (h * float(gi)) / float(grad_steps)
			var y1: float = minf(h, (h * float(gi + 1)) / float(grad_steps))
			if y1 - y0 < 0.5:
				continue
			var t_top: float = clampf(1.0 - (float(gi) / float(grad_steps - 1)), 0.0, 1.0)
			var band_c: Color = fill_bot.lerp(fill_top, t_top)
			var xl0: float = maxf(maxf(0.0, ctl - y0), maxf(0.0, cbl - (h - y0)))
			var xr0: float = minf(w - maxf(0.0, ctr - y0), w - maxf(0.0, cbr - (h - y0)))
			var xl1: float = maxf(maxf(0.0, ctl - y1), maxf(0.0, cbl - (h - y1)))
			var xr1: float = minf(w - maxf(0.0, ctr - y1), w - maxf(0.0, cbr - (h - y1)))
			if xr0 - xl0 > 2.0 and xr1 - xl1 > 2.0:
				draw_colored_polygon(PackedVector2Array([
					Vector2(xl0, y0), Vector2(xr0, y0), Vector2(xr1, y1), Vector2(xl1, y1),
				]), band_c)

		# Subtle bottom recessed shadow band inside lower bevel
		var bot_h: float = minf(3.0, h * 0.16)
		if bot_h >= 1.0:
			var by0: float = h - bot_h
			var bxl: float = maxf(0.0, cbl - bot_h)
			var bxr: float = w - maxf(0.0, cbr - bot_h)
			draw_colored_polygon(PackedVector2Array([
				Vector2(bxl, by0), Vector2(bxr, by0), Vector2(w - cbr, h), Vector2(cbl, h),
			]), Color(0.01, 0.02, 0.025, 0.34))

		# Tiled botanical damask watermark inside safe inner bounds
		if damask_tex != null and damask_alpha > 0.005:
			var inset_l: float = maxf(ctl, cbl) * 0.45 + 3.0
			var inset_r: float = maxf(ctr, cbr) * 0.45 + 3.0
			var pat_r := Rect2(inset_l, 3.0, maxf(10.0, w - inset_l - inset_r), maxf(6.0, h - 6.0))
			draw_texture_rect(damask_tex, pat_r, true, Color(1.0, 0.94, 0.80, damask_alpha))

		# Top inner specular gleam
		draw_line(Vector2(ctl + 2.0, 2.0), Vector2(w - ctr - 2.0, 2.0), Color(0.98, 0.90, 0.72, 0.24), 1.0, true)

		# Double sculpted antique-brass molding
		var outer_line := PackedVector2Array(poly)
		outer_line.append(poly[0])
		draw_polyline(outer_line, Color(brass_outer.r, brass_outer.g, brass_outer.b, 0.88), 1.6, true)

		var in_ctl: float = maxf(0.0, ctl - 1.5)
		var in_ctr: float = maxf(0.0, ctr - 1.5)
		var in_cbl: float = maxf(0.0, cbl - 1.5)
		var in_cbr: float = maxf(0.0, cbr - 1.5)
		var inner := PackedVector2Array([
			Vector2(3.0 + in_ctl, 3.0),
			Vector2(w - 3.0 - in_ctr, 3.0),
			Vector2(w - 3.0, 3.0 + in_ctr),
			Vector2(w - 3.0, h - 3.0 - in_cbr),
			Vector2(w - 3.0 - in_cbr, h - 3.0),
			Vector2(3.0 + in_cbl, h - 3.0),
			Vector2(3.0, h - 3.0 - in_cbl),
			Vector2(3.0, 3.0 + in_ctl),
		])
		inner.append(inner[0])
		draw_polyline(inner, brass_inner, 0.9, true)

		# 4 subtle embossed brass corner rivet dots
		if w >= 64.0 and h >= 28.0:
			var riv_c := Color(0.90, 0.78, 0.50, 0.52)
			draw_circle(Vector2(6.5 + in_ctl * 0.65, 6.5), 1.2, riv_c)
			draw_circle(Vector2(w - 6.5 - in_ctr * 0.65, 6.5), 1.2, riv_c)
			draw_circle(Vector2(6.5 + in_cbl * 0.65, h - 6.5), 1.2, riv_c)
			draw_circle(Vector2(w - 6.5 - in_cbr * 0.65, h - 6.5), 1.2, riv_c)


class DamaskBurgundyHeader extends MarginContainer:
	var damask_tex: Texture2D = null
	var orn_tex: Texture2D = null
	var compact: bool = false

	func _init(p_damask: Texture2D = null, p_orn: Texture2D = null, p_compact: bool = false) -> void:
		damask_tex = p_damask
		orn_tex = p_orn
		compact = p_compact
		mouse_filter = Control.MOUSE_FILTER_STOP
		var pad_h: int = 10 if compact else 12
		var pad_v: int = 4 if compact else 7
		add_theme_constant_override("margin_left", pad_h)
		add_theme_constant_override("margin_right", pad_h)
		add_theme_constant_override("margin_top", pad_v)
		add_theme_constant_override("margin_bottom", pad_v)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		# Deep burgundy velvet dome base + smooth 6-band claret gradient
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#260c13"))
		var dome_cols := [
			Color(0.28, 0.09, 0.15, 0.92),
			Color(0.35, 0.12, 0.19, 0.92),
			Color(0.31, 0.10, 0.16, 0.92),
			Color(0.25, 0.08, 0.13, 0.94),
			Color(0.19, 0.06, 0.09, 0.96),
			Color(0.13, 0.04, 0.06, 0.98),
		]
		var dome_n := dome_cols.size()
		for di in range(dome_n):
			var dy0: float = 1.0 + ((h - 2.0) * float(di)) / float(dome_n)
			var dy1: float = 1.0 + ((h - 2.0) * float(di + 1)) / float(dome_n)
			draw_rect(Rect2(1.0, dy0, maxf(2.0, w - 2.0), maxf(1.0, dy1 - dy0)), dome_cols[di])

		# Tiled botanical damask filigree
		if damask_tex != null:
			draw_texture_rect(damask_tex, Rect2(2.0, 2.0, maxf(4.0, w - 4.0), maxf(4.0, h - 4.0)), true, Color(1.0, 0.90, 0.72, 0.14))

		# Top subtle specular arch & antique brass border
		draw_line(Vector2(2.0, 1.0), Vector2(w - 2.0, 1.0), Color("#c6a463"), 1.3, true)
		draw_line(Vector2(4.0, 3.5), Vector2(w - 4.0, 3.5), Color(0.88, 0.74, 0.46, 0.34), 0.9, true)

		# Side brass frame hairlines
		draw_line(Vector2(1.0, 1.0), Vector2(1.0, h - 1.0), Color(0.62, 0.51, 0.32, 0.55), 1.0)
		draw_line(Vector2(w - 1.0, 1.0), Vector2(w - 1.0, h - 1.0), Color(0.62, 0.51, 0.32, 0.55), 1.0)

		# Corner Victorian brass scrolls & nested gold studs
		var leg: float = 7.0 if compact else 11.0
		var corner_col := Color(0.88, 0.76, 0.48, 0.74)
		var pts := PackedVector2Array([
			Vector2(4.0, 4.0 + leg), Vector2(4.0, 4.0), Vector2(4.0, 4.0), Vector2(4.0 + leg, 4.0),
			Vector2(w - 4.0 - leg, 4.0), Vector2(w - 4.0, 4.0), Vector2(w - 4.0, 4.0), Vector2(w - 4.0, 4.0 + leg),
			Vector2(4.0, h - 4.0 - leg), Vector2(4.0, h - 4.0), Vector2(4.0, h - 4.0), Vector2(4.0 + leg, h - 4.0),
			Vector2(w - 4.0 - leg, h - 4.0), Vector2(w - 4.0, h - 4.0), Vector2(w - 4.0, h - 4.0), Vector2(w - 4.0, h - 4.0 - leg),
		])
		draw_multiline(pts, corner_col, 1.1)
		var dot_c := Color(0.94, 0.82, 0.54, 0.80)
		draw_circle(Vector2(6.5, 6.5), 1.3, dot_c)
		draw_circle(Vector2(w - 6.5, 6.5), 1.3, dot_c)
		draw_circle(Vector2(6.5, h - 6.5), 1.3, dot_c)
		draw_circle(Vector2(w - 6.5, h - 6.5), 1.3, dot_c)

		# Double bottom antique brass rule
		draw_line(Vector2(2.0, h - 4.0), Vector2(w - 2.0, h - 4.0), Color(0.48, 0.38, 0.21, 0.65), 1.0)
		draw_line(Vector2(0.0, h - 1.2), Vector2(w, h - 1.2), Color("#d4b472"), 1.6, true)

		# Center bottom finial ornament
		if not compact and orn_tex != null and w >= 180.0:
			var ow: float = 48.0
			var oh: float = 10.0
			draw_texture_rect(orn_tex, Rect2(w * 0.5 - ow * 0.5, h - oh * 0.55, ow, oh), false, Color(1.0, 0.96, 0.86, 0.92))
		else:
			var mx: float = w * 0.5
			var my: float = h - 1.5
			draw_colored_polygon(PackedVector2Array([
				Vector2(mx, my - 3.5), Vector2(mx + 5.0, my), Vector2(mx, my + 3.5), Vector2(mx - 5.0, my),
			]), Color("#e6cb8c"))


class OrnamentalDivider extends Control:
	var div_tex: Texture2D = null
	var orn_tex: Texture2D = null

	func _init(p_div: Texture2D = null, p_orn: Texture2D = null) -> void:
		div_tex = p_div
		orn_tex = p_orn
		custom_minimum_size = Vector2(0.0, 12.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var cy: float = size.y * 0.5
		if w <= 8.0:
			return
		if div_tex != null and w >= 48.0:
			var dw: float = minf(w, 320.0)
			var ox: float = (w - dw) * 0.5
			if ox > 2.0:
				var line_c := Color(0.62, 0.51, 0.32, 0.45)
				draw_line(Vector2(0.0, cy), Vector2(ox + 12.0, cy), line_c, 1.0)
				draw_line(Vector2(ox + dw - 12.0, cy), Vector2(w, cy), line_c, 1.0)
			draw_texture_rect(div_tex, Rect2(ox, cy - 4.0, dw, 8.0), false, Color(1.0, 0.95, 0.85, 0.82))
		else:
			draw_line(Vector2(0.0, cy), Vector2(w, cy), Color(0.62, 0.51, 0.32, 0.52), 1.0)
		if orn_tex != null and w >= 120.0:
			var ow: float = 48.0 if w >= 190.0 else 36.0
			var oh: float = ow * (20.0 / 96.0)
			draw_texture_rect(orn_tex, Rect2(w * 0.5 - ow * 0.5, cy - oh * 0.5, ow, oh), false, Color(1.0, 0.96, 0.88, 0.92))
		elif w >= 40.0:
			draw_colored_polygon(PackedVector2Array([
				Vector2(w * 0.5, cy - 2.5), Vector2(w * 0.5 + 4.0, cy),
				Vector2(w * 0.5, cy + 2.5), Vector2(w * 0.5 - 4.0, cy),
			]), Color("#e6cb8c"))


class ClockworkSpeedDial extends Control:
	const TIER_COLS := [Color("#72b88a"), Color("#a4c474"), Color("#e6c265"), Color("#e89e4c"), Color("#e47254")]
	const ROMAN := ["I", "II", "III", "IV", "V"]

	var vtheme = null
	var is_paused: bool = true
	var sim_speed: int = 3
	var pause_btn: Button
	var speed_btns: Array[Button] = []
	var _wood_tex: Texture2D = null
	var _wood_hover_tex: Texture2D = null

	func _init(p_theme = null) -> void:
		vtheme = p_theme
		if vtheme != null:
			_wood_tex = vtheme.ui_texture("round_button_wood")
			_wood_hover_tex = vtheme.ui_texture("round_button_wood_hover")
		custom_minimum_size = Vector2(204.0, 38.0)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_PASS
		_build_hit_controls()

	func _build_hit_controls() -> void:
		var empty := StyleBoxEmpty.new()
		pause_btn = Button.new()
		pause_btn.name = "PauseBtn"
		pause_btn.text = ""
		pause_btn.flat = true
		pause_btn.position = Vector2(0.0, 0.0)
		pause_btn.size = Vector2(38.0, 38.0)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			pause_btn.add_theme_stylebox_override(st, empty)
		pause_btn.mouse_entered.connect(queue_redraw)
		pause_btn.mouse_exited.connect(queue_redraw)
		add_child(pause_btn)

		var x_cur: float = 47.0
		var cell_w: float = 28.0
		var gap: float = 2.5
		for i in range(5):
			var sb := Button.new()
			sb.name = "SpeedBtn_" + str(i + 1)
			sb.text = ""
			sb.flat = true
			sb.position = Vector2(x_cur + float(i) * (cell_w + gap), 4.0)
			sb.size = Vector2(cell_w, 30.0)
			for st2 in ["normal", "hover", "pressed", "focus", "disabled"]:
				sb.add_theme_stylebox_override(st2, empty)
			sb.mouse_entered.connect(queue_redraw)
			sb.mouse_exited.connect(queue_redraw)
			add_child(sb)
			speed_btns.append(sb)

	func sync_state(paused: bool, spd: int) -> void:
		var clamped_spd: int = clampi(spd, 1, 5)
		if paused == is_paused and clamped_spd == sim_speed:
			return
		is_paused = paused
		sim_speed = clamped_spd
		queue_redraw()

	func _draw() -> void:
		var p_center := Vector2(19.0, 19.0)
		var cog_r_in: float = 15.8
		var cog_r_out: float = 18.6
		var teeth := 12
		var cog_pts := PackedVector2Array()
		for t_i in range(teeth * 4):
			var ang: float = (float(t_i) / float(teeth * 4)) * TAU
			var rad: float = cog_r_out if (t_i % 4 == 1 or t_i % 4 == 2) else cog_r_in
			cog_pts.append(p_center + Vector2(cos(ang) * rad, sin(ang) * rad))
		var cog_col := Color("#d4b16a") if not is_paused else Color("#8f7546")
		draw_colored_polygon(cog_pts, cog_col)
		cog_pts.append(cog_pts[0])
		draw_polyline(cog_pts, Color("#4e3c1e"), 0.9, true)

		var p_hov: bool = pause_btn != null and pause_btn.is_hovered()
		if not is_paused:
			draw_arc(p_center, 18.2, 0.0, TAU, 28, Color(0.48, 0.78, 0.52, 0.28), 2.4, true)
		var med_tex: Texture2D = _wood_hover_tex if (p_hov or not is_paused) else _wood_tex
		if med_tex != null:
			draw_texture_rect(med_tex, Rect2(2.0, 2.0, 34.0, 34.0), false, Color(1.08, 1.04, 0.95) if p_hov else Color.WHITE)
		else:
			draw_circle(p_center, 15.0, Color("#1b2a2d"))
		var rim_col := Color("#e5a34e") if is_paused else Color("#7bc883")
		if p_hov:
			rim_col = Color("#fff0b8")
		draw_arc(p_center, 15.2, 0.0, TAU, 28, rim_col, 1.4, true)
		# Precision chronometer brass tick marks
		for mk_i in range(8):
			var mang: float = float(mk_i) * (TAU / 8.0)
			var m0 := p_center + Vector2(cos(mang) * 12.2, sin(mang) * 12.2)
			var m1 := p_center + Vector2(cos(mang) * 14.0, sin(mang) * 14.0)
			draw_line(m0, m1, Color(rim_col.r, rim_col.g, rim_col.b, 0.42), 1.0, true)

		# Centered crisp Play triangle or Pause bars with subtle shadow
		if is_paused:
			var tri_sh := PackedVector2Array([
				p_center + Vector2(-4.0, -5.5),
				p_center + Vector2(7.0, 1.0),
				p_center + Vector2(-4.0, 7.5),
			])
			draw_colored_polygon(tri_sh, Color(0.0, 0.0, 0.0, 0.65))
			var tri := PackedVector2Array([
				p_center + Vector2(-4.5, -6.5),
				p_center + Vector2(6.5, 0.0),
				p_center + Vector2(-4.5, 6.5),
			])
			draw_colored_polygon(tri, Color("#fff2be"))
		else:
			draw_rect(Rect2(p_center.x - 4.5, p_center.y - 5.5, 3.2, 12.0), Color(0.0, 0.0, 0.0, 0.55))
			draw_rect(Rect2(p_center.x + 2.0, p_center.y - 5.5, 3.2, 12.0), Color(0.0, 0.0, 0.0, 0.55))
			draw_rect(Rect2(p_center.x - 5.0, p_center.y - 6.0, 3.2, 12.0), Color("#d7f5dc"))
			draw_rect(Rect2(p_center.x + 1.5, p_center.y - 6.0, 3.2, 12.0), Color("#d7f5dc"))

		# Right 5-speed stepped clockwork gauge housing
		var housing := Rect2(43.0, 2.0, 159.0, 34.0)
		draw_rect(housing, Color("#0b1214"))
		draw_rect(housing, Color("#9e8453"), false, 1.3)
		draw_rect(housing.grow(-2.0), Color(0.55, 0.45, 0.28, 0.45), false, 0.8)

		var active_idx: int = clampi(sim_speed - 1, 0, 4)
		var x_cur: float = 47.0
		var cell_w: float = 28.0
		var gap: float = 2.5
		var font_num: Font = vtheme.font("numbers") if vtheme != null else ThemeDB.fallback_font
		for i in range(5):
			var sr := Rect2(x_cur + float(i) * (cell_w + gap), 5.0, cell_w, 28.0)
			var hov: bool = i < speed_btns.size() and speed_btns[i].is_hovered()
			var sel: bool = (i == active_idx)
			var lit: bool = (not is_paused) and (i <= active_idx)
			var tc: Color = TIER_COLS[i]

			var cell_bg := Color("#162124") if not is_paused else Color("#181b1d")
			if lit:
				cell_bg = Color(tc.r, tc.g, tc.b, 0.28 if sel else 0.16)
			elif is_paused and sel:
				cell_bg = Color("#24292c")
			elif hov:
				cell_bg = Color("#243134")
			draw_rect(sr, cell_bg)

			var frac: float = 0.36 + 0.64 * (float(i) / 4.0)
			var fh: float = maxf(4.0, (sr.size.y - 4.0) * frac)
			var fr := Rect2(sr.position.x + 2.0, sr.end.y - 1.5 - fh, sr.size.x - 4.0, fh)
			var bcol: Color
			if is_paused:
				bcol = Color("#5a6063") if i <= active_idx else Color("#282c2f")
			elif lit:
				bcol = tc.lightened(0.14) if sel else tc
			else:
				bcol = Color("#242f32")
			draw_rect(fr, bcol)
			if lit:
				draw_rect(Rect2(fr.position.x, fr.position.y, fr.size.x, 2.0), bcol.lightened(0.38))
				draw_rect(Rect2(fr.position.x + 1.0, fr.position.y + 2.0, 2.0, maxf(1.0, fr.size.y - 3.0)), Color(1.0, 0.98, 0.90, 0.18))

			var s_rim: Color
			if hov:
				s_rim = Color("#fff0b8")
			elif is_paused:
				s_rim = Color("#6b7074") if sel else Color("#34393c")
			elif sel:
				s_rim = Color("#fff0b8")
			elif lit:
				s_rim = Color(tc.r, tc.g, tc.b, 0.72)
			else:
				s_rim = Color(0.32, 0.38, 0.39, 0.75)
			draw_rect(sr, s_rim, false, 1.4 if (sel or hov) else 1.0)

			var lcol: Color
			if is_paused:
				lcol = Color("#a8aeb0") if (sel or hov) else Color("#6a7073")
			elif sel or hov:
				lcol = Color("#fff6d2")
			elif lit:
				lcol = Color("#e8dab2")
			else:
				lcol = Color("#7a8587")
			if font_num != null:
				var glyph: String = ROMAN[i]
				var tw: float = font_num.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				var tx: float = sr.position.x + (sr.size.x - tw) * 0.5
				var ty: float = sr.position.y + sr.size.y * 0.5 + 4.0
				draw_string(font_num, Vector2(tx + 1.0, ty + 1.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.0, 0.0, 0.0, 0.75))
				draw_string(font_num, Vector2(tx, ty), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lcol)


class MetallicReserveBar extends Control:
	var ratio: float = 0.5
	var in_debt: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(104.0, 8.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_ratio(val: float, p_debt: bool = false) -> void:
		var cl: float = clampf(val, 0.0, 1.0)
		if absf(cl - ratio) < 0.004 and p_debt == in_debt:
			return
		ratio = cl
		in_debt = p_debt
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 8.0 or r.size.y < 4.0:
			return
		draw_rect(r, Color("#0b1113"))
		draw_line(Vector2(1.0, 1.5), Vector2(r.size.x - 1.0, 1.5), Color(0.0, 0.0, 0.0, 0.45), 1.0)
		var fill_w: float = maxf(0.0, (r.size.x - 2.0) * ratio)
		if fill_w > 1.0:
			var base_c := Color("#993028") if in_debt else Color("#8f6c28")
			var mid_c := Color("#c6483e") if in_debt else Color("#c89e48")
			var hi_c := Color("#f08d7f") if in_debt else Color("#f4dd96")
			var fr := Rect2(1.0, 1.0, fill_w, r.size.y - 2.0)
			draw_rect(fr, base_c)
			draw_rect(Rect2(1.0, 1.0, fill_w, maxf(2.0, fr.size.y * 0.62)), mid_c)
			draw_rect(Rect2(1.0, 1.0, fill_w, maxf(1.5, fr.size.y * 0.28)), hi_c)
			draw_line(Vector2(1.0 + fill_w - 0.5, 1.0), Vector2(1.0 + fill_w - 0.5, r.size.y - 1.0), hi_c, 1.2)
		for frac in [0.25, 0.50, 0.75]:
			var tx: float = r.size.x * float(frac)
			draw_line(Vector2(tx, 1.0), Vector2(tx, r.size.y - 1.0), Color(0.04, 0.06, 0.07, 0.65), 1.0)
		draw_rect(r, Color("#b89a5c"), false, 1.1)
		draw_rect(Rect2(0.0, 0.0, 2.0, r.size.y), Color("#e6cb8c"))
		draw_rect(Rect2(r.size.x - 2.0, 0.0, 2.0, r.size.y), Color("#e6cb8c"))


class CoinPipButton extends Button:
	var is_active: bool = false
	var is_filled: bool = false
	var pip_label: String = ""
	var pip_font: Font = null

	func _init(p_label: String, p_active: bool, p_filled: bool, p_font: Font = null) -> void:
		pip_label = p_label
		is_active = p_active
		is_filled = p_filled
		pip_font = p_font
		text = ""
		flat = true
		custom_minimum_size = Vector2(28.0, 28.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var c := size * 0.5
		var rad: float = minf(size.x, size.y) * 0.44
		if rad < 4.0:
			return
		var hov: bool = is_hovered()
		draw_circle(c + Vector2(0.0, 1.5), rad, Color(0.0, 0.0, 0.0, 0.55))

		if is_active:
			draw_circle(c, rad, Color("#8b6826"))
			draw_circle(c, rad - 1.8, Color("#c49b45"))
			draw_arc(c, rad * 0.74, deg_to_rad(-145.0), deg_to_rad(-35.0), 12, Color("#fff3c2"), 1.6, true)
			draw_arc(c, rad - 0.5, 0.0, TAU, 24, Color("#fff0b8"), 1.8, true)
		elif is_filled:
			draw_circle(c, rad, Color("#3f321a"))
			draw_circle(c, rad - 1.5, Color("#594726"))
			draw_arc(c, rad - 0.5, 0.0, TAU, 24, Color("#c6a463") if not hov else Color("#fff0b8"), 1.3, true)
		else:
			draw_circle(c, rad, Color("#121c1e"))
			draw_circle(c, rad - 1.5, Color("#182427"))
			draw_arc(c, rad - 0.5, 0.0, TAU, 24, Color("#c6a463") if hov else Color("#3a4b4d"), 1.2, true)

		var f: Font = pip_font if pip_font != null else ThemeDB.fallback_font
		if f != null and pip_label != "":
			var fsz: int = 10
			var tw: float = f.get_string_size(pip_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			var tx: float = c.x - tw * 0.5
			var ty: float = c.y + 3.5
			var tcol := Color("#fff8e0") if is_active else (Color("#e8c87e") if (is_filled or hov) else Color("#8a9894"))
			draw_string(f, Vector2(tx + 0.8, ty + 0.8), pip_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.0, 0.0, 0.0, 0.75))
			draw_string(f, Vector2(tx, ty), pip_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol)


class DrawerFiligreeOverlay extends Control:
	var target_panels: Array[Control] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		z_index = 2

	func set_targets(panels: Array[Control]) -> void:
		target_panels = panels
		queue_redraw()

	func _draw() -> void:
		for p in target_panels:
			if p == null or not is_instance_valid(p) or not p.visible:
				continue
			var r := Rect2(p.position, p.size)
			if r.size.x < 40.0 or r.size.y < 40.0:
				continue
			# Crisp antique brass double hairline border + corner L-scrolls
			var brass_hi := Color(0.86, 0.74, 0.45, 0.52)
			var brass_lo := Color(0.55, 0.45, 0.25, 0.30)
			draw_rect(r.grow(-1.0), brass_lo, false, 1.0)
			draw_rect(r.grow(-3.5), brass_hi, false, 0.9)
			var leg: float = 12.0
			var x0 := r.position.x + 6.0
			var x1 := r.end.x - 6.0
			var y1 := r.end.y - 6.0
			var corners := PackedVector2Array([
				Vector2(x0, y1 - leg), Vector2(x0, y1), Vector2(x0, y1), Vector2(x0 + leg, y1),
				Vector2(x1 - leg, y1), Vector2(x1, y1), Vector2(x1, y1), Vector2(x1, y1 - leg),
			])
			draw_multiline(corners, Color(0.92, 0.80, 0.52, 0.68), 1.2)
			var mx := r.position.x + r.size.x * 0.5
			draw_colored_polygon(PackedVector2Array([
				Vector2(mx, r.end.y - 3.5), Vector2(mx + 5.0, r.end.y - 1.5),
				Vector2(mx, r.end.y + 0.5), Vector2(mx - 5.0, r.end.y - 1.5),
			]), Color("#d8b978"))


class PauseMedallionBanner extends Button:
	## Authentic Victoria 3 center-screen "已暂停" brass-and-obsidian pause medallion.
	## Circular double-ring gilded brass pause disc overlapping a dark pill nameplate.
	var display_font: Font = null
	var banner_text: String = "已暂停"

	func _init(p_theme = null) -> void:
		name = "CenterPauseBanner"
		text = ""
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(140.0, 74.0)
		size = Vector2(140.0, 74.0)
		if p_theme != null and p_theme.has_method("font"):
			display_font = p_theme.font("display")
		var empty_sb := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty_sb)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _pill_poly(cx: float, cy: float, half_w: float, half_h: float, segs: int = 12) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var r: float = half_h
		var straight: float = maxf(0.0, half_w - r)
		# Right semicircle (-PI/2 .. +PI/2)
		for i in range(segs + 1):
			var a: float = -PI * 0.5 + (PI * float(i)) / float(segs)
			pts.append(Vector2(cx + straight + cos(a) * r, cy + sin(a) * r))
		# Left semicircle (+PI/2 .. 3*PI/2)
		for i in range(segs + 1):
			var a: float = PI * 0.5 + (PI * float(i)) / float(segs)
			pts.append(Vector2(cx - straight + cos(a) * r, cy + sin(a) * r))
		return pts

	func _draw() -> void:
		var w: float = size.x
		var cx: float = w * 0.5
		var hov: bool = is_hovered()
		var down: bool = button_pressed
		var press_y: float = 1.0 if down else 0.0

		# --- 1. Lower Obsidian & Brass Pill Plaque ("已暂停") ---
		var pill_cy: float = 50.0 + press_y
		var pill_hw: float = 60.0
		var pill_hh: float = 17.0

		# Soft dark floating drop shadow so badge reads crisply on bright snow AND dark sea
		draw_colored_polygon(_pill_poly(cx, pill_cy + 3.5, pill_hw + 2.5, pill_hh + 2.0), Color(0.0, 0.0, 0.0, 0.44))
		draw_colored_polygon(_pill_poly(cx, pill_cy + 1.5, pill_hw + 1.2, pill_hh + 1.0), Color(0.0, 0.0, 0.0, 0.52))

		# Outer brushed gilded brass molding
		var brass_outer: Color = Color("#e7ca82") if hov else Color("#c19f59")
		var brass_mid: Color = Color("#6e5628") if not hov else Color("#8d7038")
		var brass_inner: Color = Color("#f0d895") if hov else Color("#cfa960")
		draw_colored_polygon(_pill_poly(cx, pill_cy, pill_hw, pill_hh), brass_outer)
		draw_colored_polygon(_pill_poly(cx, pill_cy, pill_hw - 1.8, pill_hh - 1.8), brass_mid)

		# Deep dark obsidian / bronze inner plate with subtle top satin dome
		var plate_base: Color = Color("#181511") if not hov else Color("#221d17")
		draw_colored_polygon(_pill_poly(cx, pill_cy, pill_hw - 3.0, pill_hh - 3.0), plate_base)
		draw_colored_polygon(_pill_poly(cx, pill_cy - 3.0, pill_hw - 8.0, pill_hh - 7.5), Color(0.24, 0.20, 0.14, 0.24))

		# Fine recessed inner gold outline
		var inner_outline := _pill_poly(cx, pill_cy, pill_hw - 4.4, pill_hh - 4.4)
		inner_outline.append(inner_outline[0])
		draw_polyline(inner_outline, Color(brass_inner.r, brass_inner.g, brass_inner.b, 0.52), 1.0, true)

		# Delicate left/right brass apex studs
		draw_circle(Vector2(cx - pill_hw + 6.0, pill_cy), 1.7, brass_outer)
		draw_circle(Vector2(cx + pill_hw - 6.0, pill_cy), 1.7, brass_outer)

		# Crisp centered serif "已暂停" text with soft shadow
		var f: Font = display_font if display_font != null else ThemeDB.fallback_font
		if f != null:
			var fsz: int = 16
			var tsz: Vector2 = f.get_string_size(banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var tx: float = cx - tsz.x * 0.5
			var ty: float = pill_cy + tsz.y * 0.30
			var tcol: Color = Color("#fff3ce") if hov else Color("#e7d39b")
			draw_string(f, Vector2(tx + 1.0, ty + 1.2), banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.0, 0.0, 0.0, 0.88))
			draw_string(f, Vector2(tx, ty), banner_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol)

		# --- 2. Upper Overlapping Circular Pause Disc Medallion ("II") ---
		var mc := Vector2(cx, 22.5 + press_y)
		var r_out: float = 19.0
		draw_circle(mc + Vector2(0.0, 3.0), r_out + 1.8, Color(0.0, 0.0, 0.0, 0.50))
		draw_circle(mc, r_out, brass_outer)
		draw_circle(mc, r_out - 2.0, brass_mid)
		draw_circle(mc, r_out - 3.4, Color("#171410") if not hov else Color("#231e17"))
		draw_arc(mc, r_out - 4.6, 0.0, TAU, 36, Color(brass_inner.r, brass_inner.g, brass_inner.b, 0.72), 1.1, true)
		# Upper metallic rim specular arc
		draw_arc(mc, r_out - 0.8, -PI * 0.82, -PI * 0.18, 20, Color(1.0, 0.94, 0.76, 0.55 if not hov else 0.78), 1.2, true)

		# Twin vertical antique-gold pause bars ("II")
		var bar_w: float = 4.4
		var bar_h: float = 13.6
		var bar_gap: float = 4.0
		var bar_col: Color = Color("#f0d68e") if hov else Color("#d2b268")
		var bar_hi: Color = Color("#fff4cf")
		var bar_sh: Color = Color("#705420")
		for sx in [-1.0, 1.0]:
			var bx: float = mc.x + (-(bar_gap * 0.5 + bar_w) if sx < 0.0 else (bar_gap * 0.5))
			var by: float = mc.y - bar_h * 0.5
			draw_rect(Rect2(bx + 0.8, by + 1.2, bar_w, bar_h), Color(0.0, 0.0, 0.0, 0.72), true)
			draw_rect(Rect2(bx, by, bar_w, bar_h), bar_col, true)
			draw_rect(Rect2(bx, by, bar_w, 2.0), bar_hi, true)
			draw_rect(Rect2(bx, by + bar_h - 1.8, bar_w, 1.8), bar_sh, true)
			draw_rect(Rect2(bx, by, bar_w, bar_h), Color(0.98, 0.88, 0.62, 0.55), false, 0.8)


class GradientNavSpine extends Control:
	var group_rects: Array = [] # Array of Rect2 in local coordinates

	func _init() -> void:
		name = "NavBronzeSpine"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var spine_w: float = 28.0
		for rv in group_rects:
			var r: Rect2 = rv
			if r.size.y < 12.0:
				continue
			var y0: float = r.position.y - 5.0
			var y1: float = r.position.y + r.size.y + 5.0
			# Deep bronze-slate vertical spine
			draw_rect(Rect2(0.0, y0, spine_w, y1 - y0), Color(0.12, 0.11, 0.10, 0.94), true)
			# Subtle horizontal metallic sheen along left border
			draw_rect(Rect2(0.0, y0, 3.0, y1 - y0), Color(0.28, 0.23, 0.16, 0.85), true)
			# Engraved brass outer trim & top/bottom corner brackets
			var brass := Color("#b69454")
			var brass_dim := Color(0.55, 0.44, 0.26, 0.72)
			draw_line(Vector2(0.0, y0), Vector2(spine_w + 6.0, y0), brass, 1.5, true)
			draw_line(Vector2(0.0, y1), Vector2(spine_w + 6.0, y1), brass, 1.5, true)
			draw_line(Vector2(spine_w, y0), Vector2(spine_w, y1), brass_dim, 1.2, true)
			draw_line(Vector2(spine_w - 3.0, y0 + 2.0), Vector2(spine_w - 3.0, y1 - 2.0), Color(0.86, 0.74, 0.46, 0.26), 0.9, true)
			# Small ornamental top & bottom brass corner medallions
			draw_circle(Vector2(14.0, y0 + 2.0), 2.2, brass)
			draw_circle(Vector2(14.0, y1 - 2.0), 2.2, brass)


class GradientNavButton extends Button:
	var nav_label: String = ""
	var icon_tex: Texture2D = null
	var icon_tint: Color = Color(0.95, 0.90, 0.78, 1.0)
	var label_font: Font = null
	var is_major: bool = true
	var is_active_nav: bool = false
	var compact_mode: bool = false

	func _init(p_label: String, p_icon: Texture2D = null, p_font: Font = null, p_major: bool = true) -> void:
		nav_label = p_label
		icon_tex = p_icon
		label_font = p_font
		is_major = p_major
		text = ""
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty_sb := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty_sb)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func set_nav_state(p_active: bool, p_compact: bool) -> void:
		var changed: bool = (is_active_nav != p_active) or (compact_mode != p_compact)
		is_active_nav = p_active
		compact_mode = p_compact
		var h: float = 42.0 if is_major else 37.0
		var w: float = 52.0 if compact_mode else 156.0
		if absf(custom_minimum_size.x - w) > 0.5 or absf(size.x - w) > 0.5:
			custom_minimum_size = Vector2(w, h)
			size = Vector2(w, h)
		if changed:
			queue_redraw()

	func _draw_hgrad_rect(x0: float, x1: float, y0: float, y1: float, c_left: Color, c_right: Color) -> void:
		if x1 <= x0 + 0.5 or y1 <= y0 + 0.5:
			return
		var pts := PackedVector2Array([
			Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)
		])
		var cols := PackedColorArray([c_left, c_right, c_right, c_left])
		draw_polygon(pts, cols)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 24.0 or h < 20.0:
			return
		var hov: bool = is_hovered()
		var down: bool = button_pressed
		var cy: float = h * 0.5
		var mc := Vector2(25.0, cy)
		var r_med: float = (18.5 if is_major else 16.5)

		# 1) Smooth horizontal dark-to-transparent gradient ribbon (only when expanded over the map!)
		if not compact_mode and w > 64.0:
			var rx0: float = 20.0
			var rx_mid1: float = rx0 + (w - rx0) * 0.44
			var rx_mid2: float = rx0 + (w - rx0) * 0.78
			var rx_end: float = w
			var ry0: float = 2.0
			var ry1: float = h - 2.0

			var c0: Color
			var c1: Color
			var c2: Color
			var c3: Color
			if is_active_nav:
				c0 = Color(0.32, 0.23, 0.11, 0.96)
				c1 = Color(0.24, 0.17, 0.08, 0.84)
				c2 = Color(0.18, 0.13, 0.07, 0.42)
				c3 = Color(0.14, 0.10, 0.06, 0.0)
			elif hov:
				c0 = Color(0.28, 0.22, 0.13, 0.95) if not down else Color(0.34, 0.26, 0.14, 0.97)
				c1 = Color(0.21, 0.17, 0.11, 0.80)
				c2 = Color(0.16, 0.13, 0.09, 0.36)
				c3 = Color(0.12, 0.10, 0.08, 0.0)
			else:
				c0 = Color(0.10, 0.11, 0.12, 0.92)
				c1 = Color(0.12, 0.13, 0.13, 0.76)
				c2 = Color(0.11, 0.11, 0.11, 0.32)
				c3 = Color(0.10, 0.10, 0.10, 0.0)

			_draw_hgrad_rect(rx0, rx_mid1, ry0, ry1, c0, c1)
			_draw_hgrad_rect(rx_mid1, rx_mid2, ry0, ry1, c1, c2)
			_draw_hgrad_rect(rx_mid2, rx_end, ry0, ry1, c2, c3)

			# Subtle inner top sheen gradient on hover/active
			if hov or is_active_nav:
				var gl0 := Color(0.96, 0.82, 0.46, 0.16 if is_active_nav else 0.11)
				var gl1 := Color(0.96, 0.82, 0.46, 0.0)
				_draw_hgrad_rect(rx0, rx_mid2, ry0 + 1.0, ry0 + (ry1 - ry0) * 0.48, gl0, gl1)

			# Fading top & bottom thin brass hairlines (exact Victoria 3 horizontal gradient strip trim!)
			var line_col := Color(0.84, 0.70, 0.40, 0.78 if (hov or is_active_nav) else 0.36)
			var line_mid := Color(line_col.r, line_col.g, line_col.b, line_col.a * 0.42)
			var line_end := Color(line_col.r, line_col.g, line_col.b, 0.0)
			_draw_hgrad_rect(rx0, rx_mid1, ry0, ry0 + 1.1, line_col, line_mid)
			_draw_hgrad_rect(rx_mid1, rx_end, ry0, ry0 + 1.1, line_mid, line_end)
			_draw_hgrad_rect(rx0, rx_mid1, ry1 - 1.1, ry1, line_col, line_mid)
			_draw_hgrad_rect(rx_mid1, rx_end, ry1 - 1.1, ry1, line_mid, line_end)

			# Crisp Chinese label text on the gradient ribbon
			var f: Font = label_font if label_font != null else ThemeDB.fallback_font
			if f != null and nav_label != "":
				var fsz: int = 14 if is_major else 13
				var tsz: Vector2 = f.get_string_size(nav_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
				var tx: float = 52.0
				var ty: float = cy + tsz.y * 0.30
				var tcol: Color = Color("#fff3d0") if (hov or is_active_nav) else Color("#e6dec9")
				draw_string(f, Vector2(tx + 1.0, ty + 1.3), nav_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.0, 0.0, 0.0, 0.86))
				draw_string(f, Vector2(tx, ty), nav_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol)

		# 2) Embossed circular medallion on the left (matching Image 6!)
		draw_circle(mc + Vector2(0.0, 2.0), r_med + 1.4, Color(0.0, 0.0, 0.0, 0.48))
		var rim_outer := Color("#ebd089") if is_active_nav else (Color("#d7b86e") if hov else Color("#8f7852"))
		var rim_dark := Color("#463928") if not (hov or is_active_nav) else Color("#6e562c")
		var disc_bg := Color("#2f2519") if is_active_nav else (Color("#272428") if hov else Color("#1c1e24"))
		draw_circle(mc, r_med, rim_outer)
		draw_circle(mc, r_med - 1.7, rim_dark)
		draw_circle(mc, r_med - 2.8, disc_bg)
		# Subtle upper metallic dome highlight inside medallion
		draw_arc(mc, r_med - 3.8, -PI * 0.85, -PI * 0.15, 18, Color(0.96, 0.88, 0.72, 0.28 if (hov or is_active_nav) else 0.16), 1.3, true)
		draw_arc(mc, r_med - 3.6, 0.0, TAU, 28, Color(rim_outer.r, rim_outer.g, rim_outer.b, 0.45), 0.9, true)

		# Centered icon inside circular medallion
		if icon_tex != null:
			var isz: float = (20.0 if is_major else 17.5)
			var ir := Rect2(mc.x - isz * 0.5, mc.y - isz * 0.5, isz, isz)
			var ic_mod := Color(1.0, 0.97, 0.88, 1.0) if (hov or is_active_nav) else icon_tint
			draw_texture_rect(icon_tex, ir, false, ic_mod)


class MiniPriceSparkline extends Control:
	var points: Array = []
	var base_price: float = 20.0
	var line_color: Color = Color("#d9c28a")

	func _init(p_points: Array = [], p_base: float = 20.0, p_color: Color = Color("#d9c28a")) -> void:
		points = p_points
		base_price = maxf(1.0, p_base)
		line_color = p_color
		custom_minimum_size = Vector2(44.0, 22.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 12.0 or h < 10.0:
			return
		# Recessed dark charcoal grid box (matching Image 8's mini sparkline box next to £ price!)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.10, 0.11, 0.12, 0.92), true)
		var gc := Color(0.32, 0.34, 0.36, 0.28)
		for xi in [0.25, 0.5, 0.75]:
			draw_line(Vector2(w * xi, 1.0), Vector2(w * xi, h - 1.0), gc, 0.8)
		draw_line(Vector2(1.0, h * 0.5), Vector2(w - 1.0, h * 0.5), Color(0.55, 0.48, 0.34, 0.34), 0.8)
		draw_rect(Rect2(0.5, 0.5, w - 1.0, h - 1.0), Color(0.36, 0.35, 0.32, 0.55), false, 1.0)
		if points.size() >= 2:
			var lo: float = base_price * 0.25
			var hi: float = base_price * 1.75
			var poly := PackedVector2Array()
			var n: int = points.size()
			for i in range(n):
				var v: float = clampf(float(points[i]), lo, hi)
				var tx: float = lerpf(2.0, w - 2.0, float(i) / float(n - 1))
				var ty: float = lerpf(h - 2.5, 2.5, (v - lo) / maxf(hi - lo, 0.01))
				poly.append(Vector2(tx, ty))
			draw_polyline(poly, line_color, 1.4, true)


class MarketPriceChart extends Control:
	var points: Array = []
	var base_price: float = 20.0
	var cur_price: float = 20.0
	var font_ref: Font = null
	var num_font: Font = null
	var title_text: String = "市场价格"

	func _init(p_points: Array, p_base: float, p_cur: float, p_font: Font = null, p_num_font: Font = null) -> void:
		points = p_points
		base_price = maxf(1.0, p_base)
		cur_price = maxf(0.1, p_cur)
		font_ref = p_font
		num_font = p_num_font if p_num_font != null else p_font
		custom_minimum_size = Vector2(0.0, 128.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 60.0 or h < 48.0:
			return
		# Outer warm parchment-stone matte plaque (matching Image 7!)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.24, 0.21, 0.18, 0.90), true)
		draw_rect(Rect2(0.5, 0.5, w - 1.0, h - 1.0), Color(0.45, 0.39, 0.30, 0.62), false, 1.2)
		var f: Font = font_ref if font_ref != null else ThemeDB.fallback_font
		if f != null:
			var tsz: Vector2 = f.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
			draw_string(f, Vector2((w - tsz.x) * 0.5, 17.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.78, 0.74, 0.66, 0.90))

		# Inner recessed dark grid area
		var gx0: float = 38.0
		var gy0: float = 24.0
		var gx1: float = w - 12.0
		var gy1: float = h - 10.0
		var gw: float = maxf(20.0, gx1 - gx0)
		var gh: float = maxf(20.0, gy1 - gy0)
		draw_rect(Rect2(gx0, gy0, gw, gh), Color(0.14, 0.13, 0.12, 0.94), true)
		var grid_c := Color(0.32, 0.30, 0.28, 0.32)
		for ci in range(1, 16):
			var lx: float = gx0 + gw * (float(ci) / 16.0)
			draw_line(Vector2(lx, gy0), Vector2(lx, gy1), grid_c, 0.8)
		for ri in range(1, 6):
			var ly: float = gy0 + gh * (float(ri) / 6.0)
			draw_line(Vector2(gx0, ly), Vector2(gx1, ly), grid_c, 0.8)
		# Center base-price reference line
		var base_y: float = gy0 + gh * 0.5
		draw_line(Vector2(gx0, base_y), Vector2(gx1, base_y), Color(0.66, 0.56, 0.36, 0.45), 1.0)
		draw_rect(Rect2(gx0, gy0, gw, gh), Color(0.36, 0.32, 0.26, 0.72), false, 1.0)

		var lo: float = base_price * 0.16
		var hi: float = base_price * 1.84
		var nf: Font = num_font if num_font != null else f
		if nf != null:
			draw_string(nf, Vector2(6.0, gy0 + 10.0), "£%.0f" % (base_price * 1.75), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.65, 0.58, 0.80))
			draw_string(nf, Vector2(6.0, base_y + 4.0), "£%.0f" % base_price, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.76, 0.68, 0.50, 0.86))
			draw_string(nf, Vector2(6.0, gy1 - 1.0), "£%.0f" % (base_price * 0.25), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.65, 0.58, 0.80))

		if points.size() < 2:
			if f != null:
				var empty_s := "无历史数据"
				var esz: Vector2 = f.get_string_size(empty_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
				draw_string(f, Vector2(gx0 + (gw - esz.x) * 0.5, gy0 + gh * 0.5 + 4.0), empty_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.66, 0.63, 0.58, 0.78))
		else:
			var n: int = points.size()
			var poly := PackedVector2Array()
			var fill_poly := PackedVector2Array()
			fill_poly.append(Vector2(gx0 + 1.0, gy1 - 1.0))
			for i in range(n):
				var v: float = clampf(float(points[i]), lo, hi)
				var px: float = lerpf(gx0 + 2.0, gx1 - 2.0, float(i) / float(n - 1))
				var py: float = lerpf(gy1 - 3.0, gy0 + 3.0, (v - lo) / maxf(hi - lo, 0.01))
				poly.append(Vector2(px, py))
				fill_poly.append(Vector2(px, py))
			fill_poly.append(Vector2(gx1 - 2.0, gy1 - 1.0))
			var is_cheap: bool = cur_price <= base_price
			var stroke_c := Color("#6ec4dc") if is_cheap else Color("#e3a857")
			var area_c := Color(stroke_c.r, stroke_c.g, stroke_c.b, 0.16)
			draw_colored_polygon(fill_poly, area_c)
			draw_polyline(poly, stroke_c, 2.0, true)
			var last_pt: Vector2 = poly[poly.size() - 1]
			draw_circle(last_pt, 3.0, Color("#fff3d0"))
			draw_circle(last_pt, 2.0, stroke_c)


class V3QueueProgressBar extends Button:
	var title_text: String = ""
	var rate_text: String = ""
	var eta_text: String = ""
	var progress_frac: float = 0.0
	var is_active_build: bool = false
	var is_refit: bool = false
	var is_private: bool = false
	var label_font: Font = null
	var num_font: Font = null
	var icon_trowel: Texture2D = null

	func _init(p_title: String, p_frac: float, p_active: bool, p_rate: String, p_eta: String, p_refit: bool = false, p_priv: bool = false, p_font: Font = null, p_num: Font = null, p_trowel: Texture2D = null) -> void:
		title_text = p_title
		progress_frac = clampf(p_frac, 0.0, 1.0)
		is_active_build = p_active
		rate_text = p_rate
		eta_text = p_eta
		is_refit = p_refit
		is_private = p_priv
		label_font = p_font
		num_font = p_num if p_num != null else p_font
		icon_trowel = p_trowel
		text = ""
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(120.0, 32.0)
		var empty_sb := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty_sb)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 40.0 or h < 16.0:
			return
		var hov: bool = is_hovered()
		# Deep recessed dark slate bar track (matching Images 4 & 5!)
		var bg_c := Color(0.13, 0.16, 0.19, 0.94) if hov else Color(0.10, 0.12, 0.15, 0.94)
		draw_rect(Rect2(0.0, 0.0, w, h), bg_c, true)
		# Progress fill
		var fw: float = maxf(0.0, (w - 2.0) * progress_frac)
		if fw >= 1.5:
			var fl_l: Color
			var fl_r: Color
			if is_refit:
				fl_l = Color(0.42, 0.27, 0.09, 0.90)
				fl_r = Color(0.72, 0.48, 0.16, 0.96)
			elif is_active_build:
				fl_l = Color(0.11, 0.30, 0.38, 0.92)
				fl_r = Color(0.24, 0.56, 0.66, 0.96)
			else:
				fl_l = Color(0.16, 0.24, 0.30, 0.72)
				fl_r = Color(0.24, 0.36, 0.44, 0.78)
			var pts := PackedVector2Array([
				Vector2(1.0, 1.0), Vector2(1.0 + fw, 1.0), Vector2(1.0 + fw, h - 1.0), Vector2(1.0, h - 1.0)
			])
			draw_polygon(pts, PackedColorArray([fl_l, fl_r, fl_r, fl_l]))
			# Glowing vertical progress edge highlight (exact V3 queue bar sparkle!)
			var edge_c := Color(0.95, 0.80, 0.46, 0.90) if is_refit else Color(0.56, 0.90, 0.98, 0.88 if is_active_build else 0.45)
			draw_rect(Rect2(maxf(1.0, fw - 1.0), 1.0, 2.2, h - 2.0), edge_c, true)

		# Subtle top shadow + recessed brass-slate border
		draw_line(Vector2(1.0, 1.5), Vector2(w - 1.0, 1.5), Color(0.0, 0.0, 0.0, 0.36), 1.0)
		var b_c := Color(0.72, 0.60, 0.36, 0.80) if hov else (Color(0.36, 0.46, 0.50, 0.68) if is_active_build else Color(0.28, 0.32, 0.36, 0.58))
		draw_rect(Rect2(0.5, 0.5, w - 1.0, h - 1.0), b_c, false, 1.1)

		var f: Font = label_font if label_font != null else ThemeDB.fallback_font
		var nf: Font = num_font if num_font != null else f
		var cy: float = h * 0.5
		if f != null:
			# Right side: either active "[icon] 21.2   6周" OR waiting "队列中"
			var right_margin: float = 8.0
			var right_used: float = 0.0
			if is_active_build:
				var eta_sz: Vector2 = nf.get_string_size(eta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
				var eta_x: float = w - right_margin - eta_sz.x
				draw_string(nf, Vector2(eta_x + 1.0, cy + 5.0), eta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.0, 0.0, 0.0, 0.82))
				draw_string(nf, Vector2(eta_x, cy + 4.0), eta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#e8dfd0"))
				var rate_sz: Vector2 = nf.get_string_size(rate_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
				var rate_x: float = eta_x - 10.0 - rate_sz.x
				draw_string(nf, Vector2(rate_x + 1.0, cy + 5.0), rate_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.0, 0.0, 0.0, 0.82))
				draw_string(nf, Vector2(rate_x, cy + 4.0), rate_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f2e4c2"))
				if icon_trowel != null:
					draw_texture_rect(icon_trowel, Rect2(rate_x - 16.0, cy - 7.0, 14.0, 14.0), false, Color(0.95, 0.78, 0.52, 0.95))
					right_used = w - (rate_x - 22.0)
				else:
					right_used = w - (rate_x - 8.0)
			else:
				var q_sz: Vector2 = f.get_string_size(eta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
				var qx: float = w - right_margin - q_sz.x
				draw_string(f, Vector2(qx, cy + 4.0), eta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.48, 0.50, 0.52, 0.78))
				right_used = q_sz.x + 18.0

			# Left building & state title clipped cleanly before right readout
			var max_tw: float = maxf(30.0, w - right_used - 12.0)
			var disp_t: String = title_text
			while disp_t.length() > 3 and f.get_string_size(disp_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > max_tw:
				disp_t = disp_t.substr(0, disp_t.length() - 1)
			if disp_t != title_text and disp_t.length() > 2:
				disp_t = disp_t.substr(0, disp_t.length() - 1) + "…"
			var tc: Color = Color("#ffe5a6") if is_refit else (Color("#e8dcbe") if is_active_build else Color("#d2c7ae"))
			draw_string(f, Vector2(9.0, cy + 5.2), disp_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.0, 0.0, 0.0, 0.86))
			draw_string(f, Vector2(8.0, cy + 4.2), disp_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tc)

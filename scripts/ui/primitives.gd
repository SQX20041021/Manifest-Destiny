extends RefCounted
## Imperial brass-and-vellum beveled ledger panels, engraved filigree frames, circular brass medallions, buttons, and graduated gauges.

const UITheme = preload("res://scripts/ui/theme.gd")

var host: Control
var button_target: Object = null
var theme: UITheme
var hover_pos := Vector2(-9999.0, -9999.0)
var anim_time: float = 0.0
var mouse_down := false
var _frame_dt: float = 0.016
var _hover_blend: Dictionary = {}
var _bar_blend: Dictionary = {}
var _tab_glide: Dictionary = {}
var _pending_glides: Array = []
var _any_fading := false


func step_animations(delta: float) -> void:
	_frame_dt = clampf(delta, 0.0, 0.08)
	_any_fading = false
	_pending_glides.clear()


func flush_glides() -> void:
	for gr in _pending_glides:
		var r: Rect2 = gr
		host.draw_rect(Rect2(r.position.x + 1.0, r.position.y + r.size.y - 5.0, r.size.x - 2.0, 4.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.22))
		host.draw_rect(Rect2(r.position.x + 2.0, r.position.y + r.size.y - 3.0, r.size.x - 4.0, 3.0), UITheme.BRASS_BRIGHT)
	_pending_glides.clear()


func is_fading() -> bool:
	return _any_fading


func request_anim_frame() -> void:
	_any_fading = true


func _smooth_hover(key: String, active: bool) -> float:
	var prev: float = float(_hover_blend.get(key, 0.0))
	var target := 1.0 if active else 0.0
	var rate := 16.0 if active else 11.0
	var nxt := lerpf(prev, target, 1.0 - exp(-rate * maxf(_frame_dt, 0.001)))
	if absf(nxt - target) < 0.01:
		nxt = target
	else:
		_any_fading = true
	if nxt <= 0.001 and not active:
		_hover_blend.erase(key)
		return 0.0
	_hover_blend[key] = nxt
	return nxt


func _smooth_bar(key: String, target: float) -> float:
	if not _bar_blend.has(key):
		_bar_blend[key] = target
		return target
	var prev: float = float(_bar_blend[key])
	var nxt := lerpf(prev, target, 1.0 - exp(-12.0 * maxf(_frame_dt, 0.001)))
	if absf(nxt - target) < 0.003:
		nxt = target
	else:
		_any_fading = true
	_bar_blend[key] = nxt
	return nxt


func _init(canvas: Control, ui_theme: UITheme) -> void:
	host = canvas
	theme = ui_theme


func draw_nine_patch(rect: Rect2, key: String, dst_margin_h: float, dst_margin_v: float = -1.0, modulate: Color = Color.WHITE, draw_center: bool = false) -> bool:
	if host == null or theme == null:
		return false
	var tex: Texture2D = theme.get_tex(key) if theme.has_method("get_tex") else theme.ui_textures.get(key, null)
	if tex == null:
		return false
	var tsize := tex.get_size()
	if tsize.x <= 4.0 or tsize.y <= 4.0 or rect.size.x < 4.0 or rect.size.y < 4.0:
		return false
	var m_info: Dictionary = theme.ui_margins.get(key, {})
	var sl := float(m_info.get("left", 16.0))
	var st := float(m_info.get("top", sl))
	var sr := float(m_info.get("right", sl))
	var sb := float(m_info.get("bottom", st))
	var dv := dst_margin_v if dst_margin_v > 0.0 else dst_margin_h
	var dl := minf(dst_margin_h, rect.size.x * 0.44)
	var dr := minf(dst_margin_h, rect.size.x * 0.44)
	var dt := minf(dv, rect.size.y * 0.44)
	var db := minf(dv, rect.size.y * 0.44)
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var sw := tsize.x
	var sh := tsize.y
	var smw := maxf(1.0, sw - sl - sr)
	var smh := maxf(1.0, sh - st - sb)
	var dmw := maxf(0.0, w - dl - dr)
	var dmh := maxf(0.0, h - dt - db)

	# 4 unstretched corners
	host.draw_texture_rect_region(tex, Rect2(x, y, dl, dt), Rect2(0.0, 0.0, sl, st), modulate)
	host.draw_texture_rect_region(tex, Rect2(x + w - dr, y, dr, dt), Rect2(sw - sr, 0.0, sr, st), modulate)
	host.draw_texture_rect_region(tex, Rect2(x, y + h - db, dl, db), Rect2(0.0, sh - sb, sl, sb), modulate)
	host.draw_texture_rect_region(tex, Rect2(x + w - dr, y + h - db, dr, db), Rect2(sw - sr, sh - sb, sr, sb), modulate)

	# Top & bottom edges
	if dmw > 0.5:
		host.draw_texture_rect_region(tex, Rect2(x + dl, y, dmw, dt), Rect2(sl, 0.0, smw, st), modulate)
		host.draw_texture_rect_region(tex, Rect2(x + dl, y + h - db, dmw, db), Rect2(sl, sh - sb, smw, sb), modulate)
	# Left & right edges
	if dmh > 0.5:
		host.draw_texture_rect_region(tex, Rect2(x, y + dt, dl, dmh), Rect2(0.0, st, sl, smh), modulate)
		host.draw_texture_rect_region(tex, Rect2(x + w - dr, y + dt, dr, dmh), Rect2(sw - sr, st, sr, smh), modulate)
	# Optional center
	if draw_center and dmw > 0.5 and dmh > 0.5:
		host.draw_texture_rect_region(tex, Rect2(x + dl, y + dt, dmw, dmh), Rect2(sl, st, smw, smh), modulate)
	return true


func _draw_corner_filigree(rect: Rect2, col: Color, leg: float = 8.0, width: float = 1.3) -> void:
	if rect.size.x < leg * 2.2 or rect.size.y < leg * 2.2:
		return
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.position.x + rect.size.x
	var y1 := rect.position.y + rect.size.y
	var pts := PackedVector2Array([
		Vector2(x0, y0 + leg), Vector2(x0, y0), Vector2(x0, y0), Vector2(x0 + leg, y0),
		Vector2(x1 - leg, y0), Vector2(x1, y0), Vector2(x1, y0), Vector2(x1, y0 + leg),
		Vector2(x0, y1 - leg), Vector2(x0, y1), Vector2(x0, y1), Vector2(x0 + leg, y1),
		Vector2(x1 - leg, y1), Vector2(x1, y1), Vector2(x1, y1), Vector2(x1, y1 - leg),
	])
	host.draw_multiline(pts, col, width)


func _to_target_rect(rect: Rect2, target: Object) -> Rect2:
	if target != host and host is Control and target is Control:
		var xf: Transform2D = (host as Control).get_transform()
		var p0: Vector2 = xf * rect.position
		var p1: Vector2 = xf * rect.end
		return Rect2(p0, p1 - p0)
	return rect


func _record_disabled_rect(rect: Rect2) -> void:
	if host == null:
		return
	var target: Object = button_target if button_target != null else host
	if target.has_method("_note_disabled_rect"):
		target._note_disabled_rect(_to_target_rect(rect, target))


func register_button(rect: Rect2, action: String, args: Array = [], tip: String = "", enabled: bool = true) -> int:
	if host == null:
		return -1
	var target: Object = button_target if button_target != null else host
	var hit_rect := _to_target_rect(rect, target)
	var cb := Callable(target, "_dispatch_action").bind(action, args) if (enabled and action != "" and target.has_method("_dispatch_action")) else Callable()
	if target.has_method("_register_layer_button"):
		return int(target._register_layer_button({"rect": hit_rect, "action": action, "args": args, "callback": cb, "enabled": enabled, "tip": tip}))
	var idx: int = target.buttons.size()
	target.buttons.append({"rect": hit_rect, "action": action, "args": args, "callback": cb, "enabled": enabled, "tip": tip})
	return idx


func is_hovered(rect: Rect2, idx: int = -1) -> bool:
	var target: Object = button_target if button_target != null else host
	var check_rect := _to_target_rect(rect, target)
	if target != null and idx >= 0 and "focused_button" in target and target.focused_button >= 0:
		if target == host and target.focused_button == idx:
			return true
		if "buttons" in target and target.focused_button < target.buttons.size():
			if target.buttons[target.focused_button].rect.is_equal_approx(check_rect):
				return true
	return check_rect.has_point(hover_pos)


func text(content: String, pos: Vector2, size: int, color: Color = UITheme.TEXT, kind: String = "body", shadow: bool = false) -> void:
	theme.text(host, content, pos, size, color, kind, shadow)


func center_text(content: String, rect: Rect2, size: int, color: Color = UITheme.BRIGHT, kind: String = "body", shadow: bool = false) -> void:
	var f := theme.font(kind)
	var tw := f.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := rect.position.x + (rect.size.x - tw) * 0.5
	var y := rect.position.y + rect.size.y * 0.5 + size * 0.34
	theme.text(host, content, Vector2(x, y), size, color, kind, shadow)


func divider(pos: Vector2, width: float, brass_alpha: float = 0.45) -> void:
	if width <= 4.0:
		return
	var tex_key := "divider_fade" if brass_alpha <= 0.55 else "divider"
	var div_tex: Texture2D = theme.ui_textures.get(tex_key, theme.ui_textures.get("divider", null)) if theme != null else null
	var orn_tex: Texture2D = theme.ui_textures.get("divider_ornament", null) if theme != null else null
	if div_tex != null and width >= 56.0:
		var dh := 10.0 if tex_key == "divider_fade" else 8.0
		var dw := minf(width, 256.0)
		var ox := pos.x + (width - dw) * 0.5
		if ox > pos.x + 2.0 and tex_key == "divider":
			var lcol := Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, brass_alpha * 0.72)
			host.draw_line(pos, Vector2(ox + 8.0, pos.y), lcol, 1.0)
			host.draw_line(Vector2(ox + dw - 8.0, pos.y), Vector2(pos.x + width, pos.y), lcol, 1.0)
		host.draw_texture_rect(div_tex, Rect2(ox, pos.y - dh * 0.5, dw, dh), false, Color(1.0, 0.96, 0.88, clampf(brass_alpha + 0.35, 0.42, 0.94)))
		if orn_tex != null and width >= 110.0 and brass_alpha >= 0.42:
			var ow := 54.0 if width >= 180.0 else 40.0
			var oh := ow * (20.0 / 96.0)
			host.draw_texture_rect(orn_tex, Rect2(pos.x + width * 0.5 - ow * 0.5, pos.y - oh * 0.5, ow, oh), false, Color(1.0, 0.97, 0.90, clampf(brass_alpha + 0.45, 0.55, 0.98)))
		return
	var mid := pos.x + width * 0.5
	var col := Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, brass_alpha)
	host.draw_line(pos, Vector2(pos.x + width, pos.y), Color(0.04, 0.05, 0.05, 0.55), 2.0)
	host.draw_line(pos, Vector2(pos.x + width, pos.y), col, 1.0)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(mid, pos.y - 3.0),
		Vector2(mid + 4.5, pos.y),
		Vector2(mid, pos.y + 3.0),
		Vector2(mid - 4.5, pos.y),
	]), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, brass_alpha + 0.15))


func panel(rect: Rect2, fill: Color = UITheme.PANEL, border: Color = UITheme.LINE) -> void:
	host.draw_rect(Rect2(rect.position + Vector2(0.0, 2.0), rect.size), Color(0.02, 0.03, 0.03, 0.44))
	var neutral_fill := absf(fill.r - fill.g) < 0.045 and absf(fill.b - fill.g) < 0.055 and fill.r < 0.20
	if neutral_fill and rect.size.x >= 56.0 and rect.size.y >= 24.0:
		if draw_nine_patch(rect, "entry_bg_dark", 8.0, 8.0, Color(1.0, 0.99, 0.97, clampf(fill.a + 0.12, 0.72, 0.98)), true):
			if border != UITheme.LINE:
				host.draw_rect(rect, Color(border.r, border.g, border.b, maxf(border.a, 0.65)), false, 1.1)
			return
	host.draw_rect(rect, fill)
	host.draw_line(rect.position + Vector2(1.0, 1.0), rect.position + Vector2(rect.size.x - 1.0, 1.0), Color(0.92, 0.85, 0.70, 0.14), 1.0)
	host.draw_rect(rect, border, false, 1.0)


func glass_card(rect: Rect2, accent: Color = UITheme.BRASS, left_bar: bool = false) -> void:
	host.draw_rect(Rect2(rect.position + Vector2(1.5, 3.0), rect.size), Color(0.02, 0.025, 0.03, 0.56))
	if not draw_nine_patch(rect, "entry_bg", 10.0, 10.0, Color(1.0, 0.99, 0.96, 0.98), true):
		host.draw_rect(rect, UITheme.LEDGER_CARD)
		host.draw_line(rect.position + Vector2(1.0, 1.0), rect.position + Vector2(rect.size.x - 1.0, 1.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.34), 1.0)
		host.draw_rect(rect, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.42), false, 1.1)
	var band_h := minf(28.0, rect.size.y * 0.24)
	host.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 2.0, maxf(2.0, rect.size.x - 4.0), band_h), Color(0.24, 0.28, 0.29, 0.34))
	if rect.size.x >= 200.0 and rect.size.y >= 88.0:
		draw_nine_patch(rect, "card_frame", 12.0, 12.0, Color(1.0, 0.96, 0.86, 0.38), false)
	if left_bar:
		host.draw_rect(Rect2(rect.position.x + 3.0, rect.position.y + 4.0, 3.5, maxf(4.0, rect.size.y - 8.0)), accent)
		host.draw_line(rect.position + Vector2(7.0, 4.0), rect.position + Vector2(7.0, rect.size.y - 4.0), Color(0.03, 0.04, 0.04, 0.5), 1.0)


func paper_card(rect: Rect2) -> void:
	if not draw_nine_patch(rect, "paper_card", 16.0, 16.0, Color(1.0, 0.99, 0.96, 0.98), true):
		host.draw_rect(Rect2(rect.position + Vector2(2.0, 3.0), rect.size), Color(0.02, 0.02, 0.02, 0.45))
		host.draw_rect(rect, Color("dcd0b4"))
		host.draw_rect(rect, Color("8b7552"), false, 1.2)


func ornate_panel(rect: Rect2, title: String = "", show_close: bool = false, close_action: String = "switch_tab", close_args: Array = ["overview"], header_icon: String = "wax_seal") -> void:
	# Soft drop shadow cast onto the 3D map
	host.draw_rect(Rect2(rect.position + Vector2(4.0, 6.0), rect.size + Vector2(6.0, 6.0)), Color(0.012, 0.018, 0.022, 0.64))
	# 花纹九宫格的目标边距与素材 ninepatch_margin 保持一致，避免四角花纹被压缩后
	# 与内框 / 内容区不同心（此前固定 24px 而素材为 36px，视觉上「花纹框没居中」）。
	var frame_m: Dictionary = theme.ui_margins.get("panel_frame_dark", {}) if theme != null else {}
	var frame_mh: float = float(frame_m.get("left", 36.0))
	var frame_mv: float = float(frame_m.get("top", frame_mh))
	if not draw_nine_patch(rect.grow(2.0), "panel_frame_dark", frame_mh, frame_mv, Color(1.0, 0.99, 0.96, 0.99), true):
		host.draw_rect(rect, UITheme.PANEL_GLASS)
		host.draw_rect(rect, UITheme.BRASS.darkened(0.18), false, 1.8)
	# Crisp Victoria 3 double aged-brass inner border & corner diamond rivets
	host.draw_rect(rect.grow(-2.0), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.48), false, 1.0)
	for rc in [
		rect.position + Vector2(6.0, 6.0),
		Vector2(rect.end.x - 6.0, rect.position.y + 6.0),
		Vector2(rect.position.x + 6.0, rect.end.y - 6.0),
		rect.end - Vector2(6.0, 6.0),
	]:
		host.draw_colored_polygon(PackedVector2Array([
			rc + Vector2(0.0, -3.0), rc + Vector2(3.0, 0.0),
			rc + Vector2(0.0, 3.0), rc + Vector2(-3.0, 0.0),
		]), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.72))

	if title != "":
		var hdr := Rect2(rect.position.x + 3.0, rect.position.y + 3.0, rect.size.x - 6.0, 46.0)
		host.draw_rect(hdr, UITheme.LEDGER_HEADER)
		# Warm Victoria 3 upper sheen & Art Nouveau damask overlay
		host.draw_rect(Rect2(hdr.position.x, hdr.position.y, hdr.size.x, 16.0), Color(0.28, 0.24, 0.14, 0.18))
		var pat_tex: Texture2D = theme.ui_textures.get("header_pattern", null) if theme != null else null
		if pat_tex != null:
			host.draw_texture_rect(pat_tex, hdr, true, Color(1.0, 0.94, 0.80, 0.24))
		var plaque := Rect2(rect.position.x + 8.0, rect.position.y + 4.0, rect.size.x - 16.0, 44.0)
		# 标题花纹同样按素材边距等比缩放，保证左右对称、与外框同中心。
		var head_m: Dictionary = theme.ui_margins.get("header_frame", {}) if theme != null else {}
		var head_scale: float = clampf(plaque.size.y / 48.0, 0.75, 1.35)
		var head_mh: float = float(head_m.get("left", 64.0)) * head_scale
		var head_mv: float = float(head_m.get("top", 14.0)) * head_scale
		draw_nine_patch(plaque, "header_frame", head_mh, head_mv, Color(1.0, 0.98, 0.92, 0.98), true)
		# Brass cornice molding + filigree scroll line under header
		var rule_y := rect.position.y + 50.0
		host.draw_line(Vector2(rect.position.x + 6.0, rule_y), Vector2(rect.end.x - 6.0, rule_y), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.80), 1.4)
		divider(Vector2(rect.position.x + 16.0, rule_y + 2.0), rect.size.x - 32.0, 0.55)

		# Sculpted brass emblem medallion + Art Nouveau title + flanking filigree scroll
		var emblem := Vector2(rect.position.x + 30.0, rect.position.y + 26.0)
		host.draw_circle(emblem, 13.0, Color("1a2826"))
		host.draw_arc(emblem, 13.0, 0.0, TAU, 24, UITheme.BRASS_BRIGHT, 1.4, true)
		host.draw_arc(emblem, 10.5, 0.0, TAU, 20, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.45), 0.8, true)
		theme.icon(host, header_icon, emblem, 0.52, UITheme.BRASS_BRIGHT)
		var max_tw := maxf(60.0, rect.size.x - 130.0)
		var fit_title := theme.ellipsis(title, max_tw, 19, "display")
		text(fit_title, rect.position + Vector2(54.0, 32.5), 19, UITheme.BRIGHT, "display", true)
		var title_end_x := rect.position.x + 54.0 + theme.measure(fit_title, 19, "display") + 14.0
		var fil_end_x := rect.end.x - (56.0 if show_close else 24.0)
		if fil_end_x - title_end_x >= 48.0:
			var fy := rect.position.y + 26.0
			host.draw_line(Vector2(title_end_x, fy), Vector2(fil_end_x, fy), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.42), 1.0)
			host.draw_colored_polygon(PackedVector2Array([
				Vector2(title_end_x, fy - 3.0), Vector2(title_end_x + 4.0, fy),
				Vector2(title_end_x, fy + 3.0), Vector2(title_end_x - 4.0, fy),
			]), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.72))
	if show_close:
		var cpos := Vector2(rect.position.x + rect.size.x - 30.0, rect.position.y + 26.0)
		var crect := Rect2(cpos - Vector2(14.0, 14.0), Vector2(28.0, 28.0))
		var idx := register_button(crect, close_action, close_args, "关闭当前面板")
		var hov := is_hovered(crect, idx)
		var close_tex: Texture2D = theme.ui_textures.get("close_button", null) if theme != null else null
		if close_tex != null:
			var cmod := Color(1.20, 0.88, 0.84, 1.0) if hov else Color(0.95, 0.92, 0.88, 0.95)
			host.draw_texture_rect(close_tex, crect, false, cmod)
		else:
			host.draw_circle(cpos, 11.5, UITheme.WAX_CRIMSON if hov else Color("2b2322"))
			host.draw_arc(cpos, 11.5, 0.0, TAU, 20, UITheme.BRASS_BRIGHT if hov else UITheme.BRASS, 1.5, true)
			host.draw_line(cpos + Vector2(-4.0, -4.0), cpos + Vector2(4.0, 4.0), UITheme.BRIGHT, 1.6, true)
			host.draw_line(cpos + Vector2(4.0, -4.0), cpos + Vector2(-4.0, 4.0), UITheme.BRIGHT, 1.6, true)


func button(rect: Rect2, label: String, active: bool = false, action: String = "", args: Array = [], tip: String = "", icon_kind: String = "", font_size: int = 12, variant: String = "default") -> bool:
	var is_dis := (variant == "disabled")
	var idx := -1
	if action != "" or tip != "":
		idx = register_button(rect, "" if is_dis else action, [] if is_dis else args, tip, (not is_dis) and action != "")
	if is_dis:
		_record_disabled_rect(rect)
	var hovered := false if is_dis else is_hovered(rect, idx)
	draw_button_visual(rect, label, active, hovered, icon_kind, font_size, variant)
	return hovered


func draw_button_visual(rect: Rect2, label: String, active: bool, hovered: bool, icon_kind: String = "", font_size: int = 12, variant: String = "default") -> void:
	if _hover_blend.size() > 180:
		_hover_blend.clear()
	var b_key := "%d|%d|%d|%d" % [int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y)]
	var is_dis := variant == "disabled"
	var h_amt: float = 0.0 if is_dis else float(_hover_blend.get(b_key, 1.0 if hovered else 0.0))
	if not is_dis:
		var target_h := 1.0 if hovered else 0.0
		var step_t := minf(1.0, _frame_dt * 14.0)
		h_amt = lerpf(h_amt, target_h, step_t)
		if absf(target_h - h_amt) < 0.015:
			h_amt = target_h
		else:
			_any_fading = true
		_hover_blend[b_key] = h_amt

	var pressed := (not is_dis) and hovered and mouse_down
	var vrect := Rect2(rect.position + Vector2(0.0, 1.0), rect.size) if pressed else rect
	if not pressed and not is_dis:
		host.draw_rect(Rect2(rect.position + Vector2(0.0, 1.8), rect.size), Color(0.02, 0.025, 0.03, 0.56))

	var bkey := "button_normal"
	var bmod := Color(1.0, 1.0, 1.0, 0.98)
	if is_dis:
		bkey = "button_disabled"
		bmod = Color(0.92, 0.92, 0.92, 0.88)
	elif variant == "primary":
		if pressed:
			bkey = "button_pressed"
		elif active:
			bkey = "button_active"
		elif hovered:
			bkey = "button_primary_hover"
		else:
			bkey = "button_primary"
	elif variant == "secondary":
		if pressed:
			bkey = "button_pressed"
		elif active:
			bkey = "button_active"
		elif hovered:
			bkey = "button_secondary_hover"
			bmod = Color(1.06, 1.04, 1.0, 0.99)
		else:
			bkey = "button_secondary"
			bmod = Color(1.0, 0.99, 0.97, 0.98)
	elif variant == "danger":
		bkey = "button_pressed" if pressed else ("button_active" if active else ("button_hover" if hovered else "button_normal"))
		bmod = Color(1.26, 0.78, 0.74, 0.98)
	else:
		bkey = "button_pressed" if pressed else ("button_active" if active else ("button_hover" if hovered else "button_normal"))

	var used_9p := false
	if vrect.size.x >= 22.0 and vrect.size.y >= 16.0:
		var dm := clampf(minf(vrect.size.x * 0.25, vrect.size.y * 0.30), 4.0, 12.0)
		var pulse := (0.96 + 0.04 * sin(anim_time * 5.0)) if (hovered and not is_dis) else 1.0
		used_9p = draw_nine_patch(vrect, bkey, dm, dm, Color(bmod.r * pulse, bmod.g * pulse, bmod.b * pulse, bmod.a), true)
	if not used_9p:
		var top_col := Color("252a2b") if is_dis else (Color("241e12") if pressed else (Color("5c4b28") if active else Color("233b35").lerp(Color("31534a"), h_amt)))
		var bot_col := Color("1d2122") if is_dis else (Color("19150d") if pressed else (Color("3a2f18") if active else Color("172824").lerp(Color("223c35"), h_amt)))
		var half_h := vrect.size.y * 0.5
		host.draw_rect(Rect2(vrect.position.x, vrect.position.y, vrect.size.x, half_h), top_col)
		host.draw_rect(Rect2(vrect.position.x, vrect.position.y + half_h, vrect.size.x, vrect.size.y - half_h), bot_col)
		var rim := Color("555852") if is_dis else (UITheme.BRASS_BRIGHT if active else Color("85734d").lerp(UITheme.BRASS_BRIGHT, h_amt))
		host.draw_rect(vrect, rim, false, 1.25)
	if not pressed and h_amt > 0.02 and not active and not is_dis:
		host.draw_rect(vrect.grow(-1.5), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.09 * h_amt))

	var text_col := Color("888f8a") if is_dis else (UITheme.BRIGHT if (active or hovered or variant == "primary") else (UITheme.TEXT if variant != "secondary" else UITheme.MUTED.lightened(0.14)))
	var eff_fs := maxi(font_size, 11) if (vrect.size.y >= 22.0 and font_size <= 10) else font_size
	var eff_icon := "lock" if (is_dis and icon_kind == "" and vrect.size.x >= 72.0 and not label.begins_with("◂") and not label.ends_with("▸")) else icon_kind
	if eff_icon != "" and vrect.size.x >= 44.0:
		var icon_scale := clampf(vrect.size.y / 50.0, 0.40, 0.62)
		var icon_side := clampf(26.0 * icon_scale, 11.0, 18.0)
		var ix := vrect.position.x + 8.0 + icon_side * 0.5
		theme.icon(host, eff_icon, Vector2(ix, vrect.get_center().y), icon_scale, UITheme.BRASS_BRIGHT if (active or variant == "primary") and not is_dis else text_col)
		var tx0 := ix + icon_side * 0.5 + 5.0
		var text_rect := Rect2(tx0, vrect.position.y, maxf(16.0, vrect.end.x - tx0 - 5.0), vrect.size.y)
		center_text(theme.ellipsis(label, text_rect.size.x, eff_fs, "body"), text_rect, eff_fs, text_col, "body", not is_dis)
	elif eff_icon != "" and label == "":
		theme.icon(host, eff_icon, vrect.get_center(), clampf(vrect.size.y / 38.0, 0.45, 0.72), text_col)
	else:
		center_text(theme.ellipsis(label, maxf(16.0, vrect.size.x - 8.0), eff_fs, "body"), vrect, eff_fs, text_col, "body", not is_dis)


func tab_item(rect: Rect2, label: String, active: bool, action: String, args: Array = [], tip: String = "") -> void:
	var idx := register_button(rect, action, args, tip)
	var hovered := is_hovered(rect, idx)
	var t_key := "tab|%d|%d|%s" % [int(rect.position.x), int(rect.position.y), label]
	var h_amt := _smooth_hover(t_key, hovered)
	if active:
		if not draw_nine_patch(rect, "button_active", 8.0, 6.0, Color(1.0, 0.97, 0.90, 0.94), true):
			host.draw_rect(rect, Color(0.28, 0.25, 0.16, 0.88))
		host.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 1.0, rect.size.x - 4.0, 2.0), UITheme.VELLUM_SHEEN)
		var gkey := "%s|%d" % [action, int(round(rect.position.y * 0.25))]
		var cur_g: Rect2 = _tab_glide.get(gkey, rect)
		if not _tab_glide.has(gkey) or absf(cur_g.position.y - rect.position.y) > 4.0:
			cur_g = rect
		else:
			var gstep := 1.0 - exp(-22.0 * maxf(_frame_dt, 0.004))
			cur_g = Rect2(lerpf(cur_g.position.x, rect.position.x, gstep), rect.position.y, lerpf(cur_g.size.x, rect.size.x, gstep), rect.size.y)
			if absf(cur_g.position.x - rect.position.x) < 0.5 and absf(cur_g.size.x - rect.size.x) < 0.5:
				cur_g = rect
			else:
				_any_fading = true
		_tab_glide[gkey] = cur_g
		_pending_glides.append(cur_g)
	else:
		var tmod := Color(0.95, 0.95, 0.95, 0.82).lerp(Color(1.16, 1.12, 1.04, 0.95), h_amt)
		if not draw_nine_patch(rect, "entry_bg_dark", 8.0, 6.0, tmod, true):
			host.draw_rect(rect, Color(0.14, 0.17, 0.18, 0.72).lerp(Color(0.21, 0.25, 0.26, 0.90), h_amt))
			host.draw_rect(rect, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.55), false, 1.0)
		if h_amt > 0.02:
			host.draw_line(rect.position + Vector2(6.0, rect.size.y - 1.5), rect.position + Vector2(rect.size.x - 6.0, rect.size.y - 1.5), Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.55 * h_amt), 1.6)
	var tcol := UITheme.BRIGHT if (active or h_amt > 0.35) else Color("c4cbc4")
	var t_sz := 13 if rect.size.x >= 68.0 else 12
	center_text(theme.ellipsis(label, maxf(16.0, rect.size.x - 10.0), t_sz, "body"), rect, t_sz, tcol, "body", active)


func circle_medallion(center_pos: Vector2, radius: float, kind: String, active: bool, action: String = "", args: Array = [], tip: String = "", badge_text: String = "", badge_col: Color = UITheme.RED) -> bool:
	var rect := Rect2(center_pos - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
	var idx := -1
	if action != "":
		idx = register_button(rect, action, args, tip)
	var hovered := is_hovered(rect, idx)

	host.draw_circle(center_pos + Vector2(0.0, 2.0), radius + 2.0, Color(0.02, 0.03, 0.03, 0.65))
	var tex_key := "round_button_wood_hover" if (hovered or active) else "round_button_wood"
	var orb_tex: Texture2D = theme.ui_textures.get(tex_key, null) if theme != null else null
	if orb_tex != null:
		var mcol := Color(1.18, 1.06, 0.84, 1.0) if active else Color.WHITE
		host.draw_texture_rect(orb_tex, Rect2(center_pos - Vector2(radius + 1.5, radius + 1.5), Vector2((radius + 1.5) * 2.0, (radius + 1.5) * 2.0)), false, mcol)
		if active:
			var glow := 0.22 + 0.06 * sin(anim_time * 3.2)
			host.draw_arc(center_pos, radius + 1.0, 0.0, TAU, 28, Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, glow + 0.45), 1.8, true)
	else:
		var fill := Color("433b22") if active else (Color("2b433d") if hovered else Color("1d2f2b"))
		host.draw_circle(center_pos, radius, fill)
		var rim := UITheme.BRASS_BRIGHT if active else (UITheme.GOLD if hovered else Color("85734d"))
		host.draw_arc(center_pos, radius, 0.0, TAU, 28, rim, 2.0, true)

	theme.icon(host, kind, center_pos, clampf(radius / 24.0, 0.44, 0.78), UITheme.BRIGHT if (active or hovered) else Color("dcd8cb"))

	if badge_text != "":
		var bp := center_pos + Vector2(radius * 0.68, -radius * 0.68)
		host.draw_circle(bp, 8.5, badge_col)
		host.draw_arc(bp, 8.5, 0.0, TAU, 16, UITheme.BRASS_BRIGHT, 1.1, true)
		var tw := theme.measure(badge_text, 10, "numbers")
		theme.text(host, badge_text, bp + Vector2(-tw * 0.5, 3.5), 10, UITheme.BRIGHT, "numbers")

	return hovered


func bar(rect: Rect2, ratio: float, fill: Color, bg: Color = UITheme.INSET) -> void:
	if _bar_blend.size() > 220:
		_bar_blend.clear()
	var b_key := "bar|%d|%d|%d" % [int(rect.position.x), int(rect.position.y), int(rect.size.x)]
	var r := _smooth_bar(b_key, clampf(ratio, 0.0, 1.0))
	host.draw_rect(rect, bg)
	if r > 0.005:
		var fw := maxf(2.0, rect.size.x * r)
		host.draw_rect(Rect2(rect.position, Vector2(fw, rect.size.y)), fill)
		host.draw_rect(Rect2(rect.position, Vector2(fw, maxf(1.0, rect.size.y * 0.40))), fill.lightened(0.24))
	if rect.size.x >= 68.0 and rect.size.y >= 4.0:
		for q in [0.25, 0.50, 0.75]:
			var tx := rect.position.x + rect.size.x * float(q)
			host.draw_line(Vector2(tx, rect.position.y), Vector2(tx, rect.position.y + rect.size.y), Color(0.04, 0.05, 0.06, 0.45), 1.0)
	host.draw_rect(rect, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.48), false, 1.0)


func chip(rect: Rect2, kind: String, label: String, value: String, value_col: Color = UITheme.BRIGHT, tip: String = "") -> void:
	if tip != "":
		register_button(rect, "noop", [], tip)
	host.draw_rect(Rect2(rect.position + Vector2(1.0, 2.0), rect.size), Color(0.02, 0.025, 0.03, 0.46))
	if not draw_nine_patch(rect, "chip_frame", 10.0, 10.0, Color(1.0, 0.98, 0.94, 0.97), true):
		host.draw_rect(rect, UITheme.CARD)
		host.draw_rect(rect, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.40), false, 1.0)
	var disc_c := rect.position + Vector2(18.0, rect.size.y * 0.5)
	host.draw_circle(disc_c, 11.0, Color(0.14, 0.18, 0.18, 0.96))
	host.draw_arc(disc_c, 11.0, 0.0, TAU, 18, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.60), 1.1, true)
	theme.icon(host, kind, disc_c, 0.45, UITheme.BRASS_BRIGHT)
	var tx := rect.position.x + 35.0
	var avail_w := maxf(24.0, rect.size.x - 42.0)
	var lsz := 12 if rect.size.y >= 46.0 else 11
	var fit_lbl := theme.ellipsis(label, avail_w, lsz, "body")
	text(fit_lbl, Vector2(tx, rect.position.y + 17.0), lsz, UITheme.MUTED)
	var vsz := 16 if rect.size.y >= 48.0 else 15
	while vsz > 11 and theme.measure(value, vsz, "numbers") > avail_w:
		vsz -= 1
	var fit_val := theme.ellipsis(value, avail_w, vsz, "numbers")
	text(fit_val, Vector2(tx, rect.position.y + rect.size.y - 10.0), vsz, value_col, "numbers", true)


func progress_row(rect: Rect2, label: String, amount: float, fill: Color, value_text: String) -> void:
	var fs := 13 if rect.size.y >= 25.0 else 12
	var vw := theme.measure(value_text, fs, "numbers")
	var max_lbl_w := maxf(24.0, rect.size.x - vw - 14.0)
	var fit_label := theme.ellipsis(label, max_lbl_w, fs, "body")
	text(fit_label, rect.position + Vector2(0.0, 14.0), fs, UITheme.TEXT)
	text(value_text, Vector2(rect.position.x + rect.size.x - vw, rect.position.y + 14.0), fs, fill, "numbers")
	bar(Rect2(rect.position.x, rect.position.y + 19.0, rect.size.x, 6.0), amount, fill)


## ---- 维多利亚3同款五档黄铜变速槽 (Victoria 3 5-bar brass speed rack) ----
## 5 枚嵌入式阶梯光柱档位块（1× ~ 5×），运行态按当前档位逐格点亮暖金/琥珀光辉，暂停态整体冷灰休眠。
var last_gauge_state: Dictionary = {}


func speed_gauge(rect: Rect2, multipliers: Array, active_idx: int, is_paused: bool) -> Dictionary:
	var count := multipliers.size()
	if count <= 0 or host == null:
		return {}
	active_idx = clampi(active_idx, 0, count - 1)

	# 1. Recessed ornate Victorian brass & dark-enamel trough housing
	host.draw_rect(Rect2(rect.position + Vector2(0.0, 1.5), rect.size), Color(0.015, 0.02, 0.024, 0.65))
	var bg_col := Color("11191c") if not is_paused else Color("141719")
	var rim_col := Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.85) if not is_paused else Color("4f5457")
	host.draw_rect(rect, bg_col)
	# Subtle upper inset bevel + brass outer frame
	host.draw_line(rect.position + Vector2(2.0, 1.0), Vector2(rect.end.x - 2.0, rect.position.y + 1.0), Color(UITheme.BRASS_BRIGHT.r, UITheme.BRASS_BRIGHT.g, UITheme.BRASS_BRIGHT.b, 0.34 if not is_paused else 0.14), 1.0)
	host.draw_rect(rect, rim_col, false, 1.2)

	# 4 corner micro brass rivets
	var riv_col := UITheme.BRASS_BRIGHT if not is_paused else Color("5c6164")
	for rc in [
		rect.position + Vector2(2.5, 2.5),
		Vector2(rect.end.x - 2.5, rect.position.y + 2.5),
		Vector2(rect.position.x + 2.5, rect.end.y - 2.5),
		rect.end - Vector2(2.5, 2.5),
	]:
		host.draw_circle(rc, 1.1, riv_col)

	# 2. Five machined Victoria 3 speed bar blocks (1× .. 5×)
	var pad_x := 4.0
	var pad_y := 3.5
	var gap := 3.0
	var inner_w := rect.size.x - pad_x * 2.0
	var seg_w := (inner_w - gap * float(count - 1)) / float(count)
	var seg_h := rect.size.y - pad_y * 2.0
	var tier_cols := [Color("72b88a"), Color("a4c474"), Color("e6c265"), Color("e89e4c"), Color("e47254")]
	var active_tint: Color = tier_cols[clampi(active_idx, 0, tier_cols.size() - 1)]

	var rects: Array = []
	var label_cols: Array = []
	var bar_cols: Array = []
	for i in range(count):
		var sr := Rect2(rect.position.x + pad_x + float(i) * (seg_w + gap), rect.position.y + pad_y, seg_w, seg_h)
		var mult := float(multipliers[i])
		var tip := "倍速档位 %d：%.0f× 演算流速（快捷键 %d）%s" % [i + 1, mult, i + 1, " · 当前暂停，点击不会自动走时" if is_paused else ""]
		var idx := register_button(sr, "set_speed", [i + 1], tip)
		var hov := is_hovered(sr, idx)
		var sel := (i == active_idx)
		var lit := (not is_paused) and (i <= active_idx)

		# Recessed glass cell background
		var cell_bg := Color("192427") if not is_paused else Color("1a1d1f")
		if lit:
			var sc: Color = tier_cols[clampi(i, 0, tier_cols.size() - 1)]
			cell_bg = Color(sc.r, sc.g, sc.b, 0.28 if sel else 0.16)
		elif is_paused and sel:
			cell_bg = Color("24282b")
		elif hov:
			cell_bg = Color("263235")
		host.draw_rect(sr, cell_bg)

		# Victoria 3 luminous stepped bar inside each segment (rising left-to-right)
		var step_frac := 0.36 + 0.64 * (float(i) / maxf(1.0, float(count - 1)))
		var fill_h := maxf(4.0, (sr.size.y - 3.0) * step_frac)
		var fill_r := Rect2(sr.position.x + 2.0, sr.end.y - 1.5 - fill_h, sr.size.x - 4.0, fill_h)
		var bcol: Color
		if is_paused:
			bcol = Color("5f6468") if i <= active_idx else Color("2a2e31")
		elif lit:
			bcol = tier_cols[clampi(i, 0, tier_cols.size() - 1)]
			if sel:
				bcol = bcol.lightened(0.14)
		else:
			bcol = Color("273135")
		host.draw_rect(fill_r, bcol)
		if lit:
			# Crisp glowing top glass rim on lit speed bars
			host.draw_rect(Rect2(fill_r.position.x, fill_r.position.y, fill_r.size.x, 2.0), bcol.lightened(0.38))

		# Machined brass border per segment
		var seg_rim: Color
		if is_paused:
			seg_rim = Color("6b7074") if (sel or hov) else Color("34383b")
		elif sel:
			seg_rim = Color("fff0b8")
		elif lit:
			seg_rim = Color(active_tint.r, active_tint.g, active_tint.b, 0.72)
		elif hov:
			seg_rim = UITheme.BRASS_BRIGHT
		else:
			seg_rim = Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.75)
		host.draw_rect(sr, seg_rim, false, 1.4 if sel else 1.0)

		# Crisp etched numeral (1..5) centered cleanly in segment
		var lcol: Color
		if is_paused:
			lcol = Color("868b8e") if (sel or hov) else Color("5e6366")
		elif sel:
			lcol = Color("fff4c8")
		elif lit:
			lcol = Color("dfd3a8")
		elif hov:
			lcol = UITheme.BRIGHT
		else:
			lcol = Color("7a8284")
		center_text("%.0f" % mult, sr, 11, lcol, "numbers", lit or sel)

		rects.append(sr)
		label_cols.append(lcol)
		bar_cols.append(bcol)

	last_gauge_state = {
		"style": "v3_bars",
		"rect": rect,
		"active_idx": active_idx,
		"paused": is_paused,
		"lit_count": 0 if is_paused else (active_idx + 1),
		"hit_rects": rects,
		"bar_colors": bar_cols,
		"label_colors": label_cols,
	}
	return last_gauge_state


## ---- 维多利亚3风格帝国罗盘·齿轮·桂冠立体矢量徽章 (Sculpted Vector Imperial Crest Logo) ----
func draw_game_logo(center: Vector2, radius: float, show_banner: bool = false, title_text: String = "昭昭天命", sub_text: String = "MANIFEST DESTINY · 1836") -> void:
	if host == null or radius <= 4.0:
		return
	var r := radius
	var glint := 0.5 + 0.5 * sin(anim_time * 2.2)
	var gold_lit := Color("fff2be").lerp(Color("ffffff"), glint * 0.18)
	var gold_mid := Color("dfc07a")
	var gold_shade := Color("96702e")
	var gold_dark := Color("583f16")
	var crimson := Color("8e1c1e")
	var crimson_dark := Color("581113")

	# 1. Soft drop shadow & Outer Imperial Medallion Shield
	host.draw_circle(center + Vector2(0.0, r * 0.06), r * 1.04, Color(0.02, 0.03, 0.04, 0.58))
	host.draw_circle(center, r, Color("0f1f26"))
	host.draw_arc(center, r, 0.0, TAU, 48, gold_mid, maxf(1.4, r * 0.055), true)
	host.draw_arc(center, r * 0.96, 0.0, TAU, 48, gold_lit, maxf(0.9, r * 0.022), true)
	host.draw_arc(center, r * 0.90, 0.0, TAU, 40, gold_shade, maxf(0.8, r * 0.018), true)

	# 2. Sculpted Laurel Wreath Branches (Left & Right)
	host.draw_arc(center, r * 0.85, deg_to_rad(-60.0), deg_to_rad(60.0), 20, gold_mid, maxf(1.0, r * 0.022), true)
	host.draw_arc(center, r * 0.85, deg_to_rad(120.0), deg_to_rad(240.0), 20, gold_mid, maxf(1.0, r * 0.022), true)
	for side in [-1.0, 1.0]:
		for k in range(8):
			var t := float(k) / 7.0
			var ang := deg_to_rad(148.0 - t * 112.0) * float(side)
			var lx := center.x + sin(ang) * r * 0.855
			var ly := center.y + cos(ang) * r * 0.855
			var la := -ang + 0.34 * float(side)
			var l_len := r * 0.095
			var l_wid := r * 0.034
			var tip := Vector2(lx + sin(la) * l_len, ly - cos(la) * l_len)
			var base := Vector2(lx - sin(la) * (l_len * 0.25), ly + cos(la) * (l_len * 0.25))
			var perp := Vector2(cos(la) * l_wid, sin(la) * l_wid)
			var mid_pt := ( Vector2(lx, ly) + tip ) * 0.5
			host.draw_colored_polygon(PackedVector2Array([base, mid_pt + perp, tip, mid_pt - perp]), gold_lit if (k % 2 == 0) else gold_mid)

	# 3. 16-Tooth Machined Industrial Brass Cogwheel
	var teeth := 16
	var cog_pts := PackedVector2Array()
	var r_cog_in := r * 0.68
	var r_cog_out := r * 0.785
	for i in range(teeth * 4):
		var a := (float(i) / float(teeth * 4)) * TAU
		var cr := r_cog_out if (i % 4 == 1 or i % 4 == 2) else r_cog_in
		cog_pts.append(center + Vector2(cos(a) * cr, sin(a) * cr))
	host.draw_colored_polygon(cog_pts, gold_mid)
	cog_pts.append(cog_pts[0])
	host.draw_polyline(cog_pts, gold_dark, maxf(1.0, r * 0.022), true)
	host.draw_circle(center, r * 0.655, gold_shade)

	# 4. Deep Prussian-Blue Enamel Globe with Specular Sphere Shading & Golden Armillary Meridians
	var r_globe := r * 0.62
	host.draw_circle(center, r_globe, Color("0d2029"))
	host.draw_circle(center + Vector2(-r_globe * 0.08, -r_globe * 0.09), r_globe * 0.84, Color("14323f"))
	host.draw_circle(center + Vector2(-r_globe * 0.16, -r_globe * 0.18), r_globe * 0.62, Color("1f495a"))
	host.draw_circle(center + Vector2(-r_globe * 0.24, -r_globe * 0.26), r_globe * 0.36, Color("2b5e73"))

	var mer_col := Color(gold_mid.r, gold_mid.g, gold_mid.b, 0.62)
	var mer_w := maxf(0.9, r * 0.018)
	host.draw_line(center + Vector2(-r_globe, 0.0), center + Vector2(r_globe, 0.0), mer_col, mer_w, true)
	host.draw_line(center + Vector2(0.0, -r_globe), center + Vector2(0.0, r_globe), mer_col, mer_w, true)
	for rx_ratio in [0.36, 0.72]:
		var pts_v := PackedVector2Array()
		var pts_h := PackedVector2Array()
		for s_i in range(25):
			var sa := (float(s_i) / 24.0) * TAU
			pts_v.append(center + Vector2(cos(sa) * r_globe * float(rx_ratio), sin(sa) * r_globe))
			pts_h.append(center + Vector2(cos(sa) * r_globe, sin(sa) * r_globe * float(rx_ratio) * 0.55))
		host.draw_polyline(pts_v, mer_col, mer_w, true)
		if float(rx_ratio) < 0.5:
			host.draw_polyline(pts_h, mer_col, mer_w, true)
	host.draw_arc(center, r_globe, 0.0, TAU, 40, gold_lit, maxf(1.2, r * 0.035), true)

	# 5. Sculpted 3D Faceted 8-Point Compass Rose (Dual-Facet Relief)
	var passes := [
		{"n": 4, "tip": r * 0.56, "waist": r * 0.15, "off": PI * 0.25},
		{"n": 4, "tip": r * 0.77, "waist": r * 0.195, "off": 0.0},
	]
	for p_spec in passes:
		var n_pts: int = int(p_spec.n)
		var r_tip: float = float(p_spec.tip)
		var r_waist: float = float(p_spec.waist)
		var ang_off: float = float(p_spec.off)
		for i in range(n_pts):
			var a := ang_off + float(i) * (TAU / float(n_pts))
			var a_l := a - PI / float(n_pts)
			var a_r := a + PI / float(n_pts)
			var tip_v := center + Vector2(cos(a) * r_tip, sin(a) * r_tip)
			var lft_v := center + Vector2(cos(a_l) * r_waist, sin(a_l) * r_waist)
			var rgt_v := center + Vector2(cos(a_r) * r_waist, sin(a_r) * r_waist)
			host.draw_colored_polygon(PackedVector2Array([center, tip_v, lft_v]), gold_lit)
			host.draw_colored_polygon(PackedVector2Array([center, tip_v, rgt_v]), gold_shade)
			host.draw_line(center, tip_v, gold_lit, maxf(0.8, r * 0.015), true)
			host.draw_line(tip_v, lft_v, gold_dark, maxf(0.8, r * 0.016), true)
			host.draw_line(tip_v, rgt_v, gold_dark, maxf(0.8, r * 0.016), true)

	# 6. Center Crimson & Gold Cabochon Jewel
	host.draw_circle(center, r * 0.125, gold_lit)
	host.draw_circle(center, r * 0.10, crimson)
	host.draw_circle(center, r * 0.042, gold_lit)

	# 7. Top Victorian Imperial Crown Finial
	var cy_top := center.y - r * 0.79
	var cw_half := r * 0.285
	var ch := r * 0.25
	var crown_pts := PackedVector2Array([
		Vector2(center.x - cw_half, cy_top),
		Vector2(center.x - cw_half * 0.78, cy_top - ch * 0.76),
		Vector2(center.x - cw_half * 0.38, cy_top - ch * 0.34),
		Vector2(center.x, cy_top - ch),
		Vector2(center.x + cw_half * 0.38, cy_top - ch * 0.34),
		Vector2(center.x + cw_half * 0.78, cy_top - ch * 0.76),
		Vector2(center.x + cw_half, cy_top),
	])
	host.draw_colored_polygon(crown_pts, gold_lit)
	crown_pts.append(crown_pts[0])
	host.draw_polyline(crown_pts, gold_dark, maxf(0.9, r * 0.02), true)
	var band_r := Rect2(center.x - cw_half, cy_top - r * 0.03, cw_half * 2.0, r * 0.072)
	host.draw_rect(band_r, crimson)
	host.draw_rect(band_r, gold_lit, false, maxf(0.9, r * 0.02))
	host.draw_circle(Vector2(center.x, cy_top - ch - r * 0.015), maxf(1.3, r * 0.032), gold_lit)
	host.draw_circle(Vector2(center.x - cw_half * 0.78, cy_top - ch * 0.76 - r * 0.012), maxf(1.1, r * 0.025), gold_lit)
	host.draw_circle(Vector2(center.x + cw_half * 0.78, cy_top - ch * 0.76 - r * 0.012), maxf(1.1, r * 0.025), gold_lit)

	# 8. Bottom Crimson Heraldic Swallowtail Ribbon Scroll
	var ry := center.y + r * 0.67
	var rw_half := r * (1.28 if show_banner else 0.70)
	var rh := r * (0.34 if show_banner else 0.23)
	var tail_w := r * 0.20
	var tail_y := ry + rh * 0.22
	var l_tail := PackedVector2Array([
		Vector2(center.x - rw_half - tail_w, tail_y),
		Vector2(center.x - rw_half + r * 0.04, tail_y),
		Vector2(center.x - rw_half + r * 0.02, tail_y + rh * 0.88),
		Vector2(center.x - rw_half - tail_w, tail_y + rh * 0.88),
		Vector2(center.x - rw_half - tail_w * 0.45, tail_y + rh * 0.44),
	])
	var r_tail := PackedVector2Array([
		Vector2(center.x + rw_half + tail_w, tail_y),
		Vector2(center.x + rw_half - r * 0.04, tail_y),
		Vector2(center.x + rw_half - r * 0.02, tail_y + rh * 0.88),
		Vector2(center.x + rw_half + tail_w, tail_y + rh * 0.88),
		Vector2(center.x + rw_half + tail_w * 0.45, tail_y + rh * 0.44),
	])
	host.draw_colored_polygon(l_tail, crimson_dark)
	host.draw_colored_polygon(r_tail, crimson_dark)
	var main_rib := PackedVector2Array([
		Vector2(center.x - rw_half, ry),
		Vector2(center.x + rw_half, ry),
		Vector2(center.x + rw_half * 0.94, ry + rh),
		Vector2(center.x - rw_half * 0.94, ry + rh),
	])
	host.draw_colored_polygon(main_rib, crimson)
	host.draw_line(Vector2(center.x - rw_half, ry), Vector2(center.x + rw_half, ry), gold_lit, maxf(1.1, r * 0.028), true)
	host.draw_line(Vector2(center.x - rw_half * 0.94, ry + rh), Vector2(center.x + rw_half * 0.94, ry + rh), gold_mid, maxf(1.1, r * 0.028), true)
	if show_banner and r >= 22.0:
		var t_rect := Rect2(center.x - rw_half, ry, rw_half * 2.0, rh)
		center_text(title_text, t_rect, clampi(int(r * 0.34), 11, 16), gold_lit, "display", true)
		if sub_text != "":
			var sub_rect := Rect2(center.x - rw_half * 1.4, ry + rh + 3.0, rw_half * 2.8, 16.0)
			center_text(sub_text, sub_rect, 10, UITheme.BRASS_BRIGHT, "display", true)
	else:
		for sx_off in [-rw_half * 0.45, 0.0, rw_half * 0.45]:
			var sc := Vector2(center.x + float(sx_off), ry + rh * 0.5)
			var sr_d := r * (0.045 if absf(float(sx_off)) < 0.1 else 0.032)
			host.draw_colored_polygon(PackedVector2Array([
				sc + Vector2(0.0, -sr_d), sc + Vector2(sr_d, 0.0),
				sc + Vector2(0.0, sr_d), sc + Vector2(-sr_d, 0.0),
			]), gold_lit)


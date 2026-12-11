extends Control
## Phase 1 Priority: Authentic Victoria 3 Native 4-Layer Nested Tooltip & Concept/Entity Overlay.
## Works EVERYWHERE (HUD, drawers, modals, event options, live map) — zero table suppression ban.
## Supports 0.26s soft preview delay, clockwise gold lock ring (0.55s) / Shift / Middle-Click lock,
## up to 4 nested concept cards, inline RichTextLabel links, embedded sparkline chart,
## and cyan entity jump links wired directly into UIRoot's navigation stack.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const TooltipFormatters = preload("res://scripts/interface/core/tooltip_formatters.gd")

signal entity_activated(entity_type: String, entity_id: String)

const SHOW_DELAY := 0.26
# 「悬停过一段时间才锁定」的这段时间太短，延长 1 秒（0.55 → 1.55）。
const LOCK_DELAY := 1.55
const GRACE_TIME := 0.36
const MAX_DEPTH := 4
const CARD_MIN_W := 290.0
const CARD_MAX_W := 420.0


class LockRingBadge extends Control:
	var progress: float = 0.0
	var locked: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(18.0, 18.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := 6.5
		draw_arc(c, r, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.14), 1.6, true)
		if locked:
			draw_circle(c, 3.2, Vic3Theme.BRASS_BRIGHT)
			draw_arc(c, r, 0.0, TAU, 24, Vic3Theme.BRASS_BRIGHT, 2.0, true)
		elif progress > 0.02:
			var a0 := -PI * 0.5
			draw_arc(c, r, a0, a0 + TAU * clampf(progress, 0.0, 1.0), 24, Vic3Theme.BRASS_BRIGHT, 2.0, true)


class SparklineChart extends Control:
	var title_text: String = ""
	var values: Array = []
	var accent: Color = Vic3Theme.BRASS_BRIGHT
	var vtheme: Vic3Theme

	func _init(p_theme: Vic3Theme, chart: Dictionary) -> void:
		vtheme = p_theme
		title_text = str(chart.get("title", "历史走势"))
		values = Array(chart.get("values", []))
		accent = chart.get("accent", Vic3Theme.BRASS_BRIGHT)
		custom_minimum_size = Vector2(260.0, 74.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.045, 0.070, 0.078, 0.90))
		draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.34), false, 1.0)
		var f: Font = vtheme.font("body") if vtheme != null else ThemeDB.fallback_font
		var fn: Font = vtheme.font("numbers") if vtheme != null else f
		draw_string(f, Vector2(7.0, 13.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 14.0, 10, Vic3Theme.TEXT_MUTED)
		var plot := Rect2(Vector2(7.0, 18.0), Vector2(size.x - 14.0, size.y - 24.0))
		var grid_c := Color(accent.r, accent.g, accent.b, 0.10)
		for gfrac in [0.25, 0.50, 0.75]:
			var gy: float = plot.position.y + plot.size.y * float(gfrac)
			draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), grid_c, 1.0)
		for vfrac in [0.25, 0.50, 0.75]:
			var vx: float = plot.position.x + plot.size.x * float(vfrac)
			draw_line(Vector2(vx, plot.end.y - 3.0), Vector2(vx, plot.end.y), grid_c, 1.0)
		if values.size() < 2:
			draw_circle(Vector2(plot.position.x + 6.0, plot.position.y + plot.size.y * 0.50), 2.5, accent)
			draw_string(f, Vector2(plot.position.x + 14.0, plot.position.y + plot.size.y * 0.56), "推进数周后生成历史曲线", HORIZONTAL_ALIGNMENT_LEFT, plot.size.x - 20.0, 10, Vic3Theme.TEXT_DIM)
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
		var span: float = maxf(max_v - min_v, maxf(absf(max_v) * 0.08, 0.05))
		var pts := PackedVector2Array()
		for i in range(plotted.size()):
			var t: float = float(i) / float(maxi(1, plotted.size() - 1))
			var norm: float = clampf((plotted[i] - min_v) / span, 0.0, 1.0)
			pts.append(Vector2(plot.position.x + t * plot.size.x, plot.end.y - 3.0 - norm * (plot.size.y - 6.0)))
		draw_polyline(pts, accent, 2.0, true)
		draw_circle(pts[pts.size() - 1], 2.5, Vic3Theme.TEXT_TITLE)
		draw_string(fn, Vector2(plot.position.x + 2.0, plot.position.y + 9.0), Vic3Theme.money(max_v) if max_v >= 100.0 else ("%.2f" % max_v), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Vic3Theme.TEXT_MUTED)
		draw_string(fn, Vector2(plot.position.x + 2.0, plot.end.y - 2.0), Vic3Theme.money(min_v) if min_v >= 100.0 else ("%.2f" % min_v), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Vic3Theme.TEXT_MUTED)
		var chg: float = (clean_vals[clean_vals.size() - 1] - clean_vals[0]) / maxf(absf(clean_vals[0]), 0.01) * 100.0
		draw_string(fn, Vector2(plot.end.x - 104.0, plot.position.y + 9.0), "%d周 %+.1f%%" % [clean_vals.size(), chg], HORIZONTAL_ALIGNMENT_RIGHT, 100.0, 9, Vic3Theme.GREEN if chg >= 0.0 else Vic3Theme.RED)
		draw_string(f, Vector2(plot.end.x - 94.0, plot.end.y - 2.0), "开局→当前", HORIZONTAL_ALIGNMENT_RIGHT, 90.0, 8, Vic3Theme.TEXT_DIM)


var main_ref
var vtheme: Vic3Theme

# Active transient hover state
var hover_key: String = ""
var hover_custom_data: Dictionary = {}
var hover_anchor_rect: Rect2 = Rect2()
var hover_source: Control = null
var hover_elapsed: float = 0.0
var preview_shown: bool = false
var shift_held: bool = false
var grace_elapsed: float = 0.0

# Stack of visible native card entries:
# [{"key": String, "data": Dictionary, "locked": bool, "panel": PanelContainer, "ring": LockRingBadge}]
var stack: Array = []


func _init(p_main = null, p_theme: Vic3Theme = null) -> void:
	main_ref = p_main
	vtheme = p_theme
	name = "TooltipOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 90
	z_as_relative = false


func is_active() -> bool:
	return not stack.is_empty()


func has_locked() -> bool:
	return not stack.is_empty() and bool((stack[0] as Dictionary).get("locked", false))


func get_card_rects() -> Array[Rect2]:
	_clamp_cards_to_viewport()
	var out: Array[Rect2] = []
	for entry_v in stack:
		var entry: Dictionary = entry_v
		var pnl: PanelContainer = entry.get("panel", null)
		if pnl != null and is_instance_valid(pnl):
			out.append(pnl.get_global_rect())
	return out


func is_point_over_locked_card(pt: Vector2) -> bool:
	if not has_locked():
		return false
	for entry_v in stack:
		var entry: Dictionary = entry_v
		var pnl: PanelContainer = entry.get("panel", null)
		if pnl != null and is_instance_valid(pnl) and pnl.get_global_rect().grow(4.0).has_point(pt):
			return true
	return false


func begin_hover(tip_key: String, anchor_rect: Rect2, source: Control = null, custom_data: Dictionary = {}, immediate: bool = false) -> void:
	if tip_key == "" and custom_data.is_empty():
		return
	# If locked and hovering an unrelated target, keep locked until pointer leaves or user clicks elsewhere
	if has_locked():
		var root_key: String = str((stack[0] as Dictionary).get("key", ""))
		if tip_key == root_key:
			grace_elapsed = 0.0
		return
	if tip_key == hover_key and source == hover_source and not immediate:
		hover_anchor_rect = anchor_rect
		return
	_clear_unlocked_only()
	hover_key = tip_key
	hover_custom_data = custom_data
	hover_anchor_rect = anchor_rect
	hover_source = source
	hover_elapsed = SHOW_DELAY if immediate else 0.0
	preview_shown = false
	grace_elapsed = 0.0
	if immediate:
		_show_preview_card()


func end_hover(source: Control = null) -> void:
	if has_locked():
		return
	if source != null and source != hover_source:
		return
	hover_key = ""
	hover_custom_data = {}
	hover_source = null
	hover_elapsed = 0.0
	preview_shown = false
	_clear_all_cards()


func preview_now(tip_key: String, anchor_rect: Rect2, custom_data: Dictionary = {}) -> void:
	begin_hover(tip_key, anchor_rect, null, custom_data, true)


func update_cursor_anchor(anchor_rect: Rect2) -> void:
	if hover_source != null or has_locked():
		return
	hover_anchor_rect = anchor_rect
	if preview_shown and not stack.is_empty():
		var entry: Dictionary = stack[0]
		entry["anchor"] = anchor_rect
		var pnl: PanelContainer = entry.get("panel", null)
		if pnl != null and is_instance_valid(pnl):
			var csz: Vector2 = pnl.size
			if csz.x < 10.0 or csz.y < 10.0:
				csz = pnl.get_combined_minimum_size()
			pnl.position = _compute_non_overlapping_pos(csz, anchor_rect, 0)


func quick_lock_at(tip_key: String, anchor_rect: Rect2) -> bool:
	if tip_key == "":
		return false
	clear_all()
	preview_now(tip_key, anchor_rect)
	return lock_current()


func lock_current() -> bool:
	if stack.is_empty():
		if hover_key != "" or not hover_custom_data.is_empty():
			_show_preview_card()
		else:
			return false
	if stack.is_empty():
		return false
	var root: Dictionary = stack[0]
	if bool(root.get("locked", false)):
		return true
	root["locked"] = true
	var pnl: PanelContainer = root.get("panel", null)
	if pnl != null and is_instance_valid(pnl):
		pnl.mouse_filter = Control.MOUSE_FILTER_STOP
		pnl.add_theme_stylebox_override("panel", vtheme.tooltip_style(true) if vtheme != null else Vic3Theme.tooltip_card_style(true))
	var ring: LockRingBadge = root.get("ring", null)
	if ring != null and is_instance_valid(ring):
		ring.locked = true
		ring.progress = 1.0
		ring.queue_redraw()
	var foot: Label = root.get("footer_lbl", null)
	if foot != null and is_instance_valid(foot):
		foot.text = "已锁定 · 悬停/点击暖金词条嵌套查看 · 点天青词条跳转 · Esc 关闭"
		foot.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	grace_elapsed = 0.0
	return true


func open_nested(tip_key: String, parent_idx: int) -> bool:
	if tip_key == "" or stack.size() >= MAX_DEPTH:
		return false
	var clamped_parent: int = clampi(parent_idx, 0, stack.size() - 1)
	# Trim deeper siblings first
	while stack.size() > clamped_parent + 1:
		_pop_top_card()
	if clamped_parent + 1 < stack.size() and str((stack[clamped_parent + 1] as Dictionary).get("key", "")) == tip_key:
		return true
	var data: Dictionary = TooltipFormatters.resolve(tip_key, main_ref)
	if data.is_empty():
		return false
	var parent_pnl: PanelContainer = (stack[clamped_parent] as Dictionary).get("panel", null)
	var anchor: Rect2 = parent_pnl.get_global_rect() if (parent_pnl != null and is_instance_valid(parent_pnl)) else hover_anchor_rect
	_spawn_card(tip_key, data, anchor, true, stack.size())
	grace_elapsed = 0.0
	return true


func clear_all() -> void:
	hover_key = ""
	hover_custom_data = {}
	hover_source = null
	hover_elapsed = 0.0
	preview_shown = false
	grace_elapsed = 0.0
	_clear_all_cards()


func _process(delta: float) -> void:
	if not stack.is_empty():
		_clamp_cards_to_viewport()
	var mid_drag_active: bool = bool(main_ref.get("_mid_click_candidate")) and not bool(main_ref.get("_drag_moved")) if main_ref != null else false
	if main_ref != null and ((bool(main_ref.get("dragging")) and not mid_drag_active) or bool(main_ref.get("_box_selecting"))):
		if is_active() or hover_key != "":
			clear_all()
		return

	var pt: Vector2 = get_global_mouse_position()

	# Locked stack lifecycle
	if has_locked():
		var in_any := false
		if hover_anchor_rect.grow(8.0).has_point(pt):
			in_any = true
		else:
			for entry_v in stack:
				var entry: Dictionary = entry_v
				var pnl: PanelContainer = entry.get("panel", null)
				if pnl != null and is_instance_valid(pnl) and pnl.get_global_rect().grow(14.0).has_point(pt):
					in_any = true
					break
		if in_any or shift_held:
			grace_elapsed = 0.0
		else:
			grace_elapsed += delta
			if grace_elapsed >= GRACE_TIME:
				clear_all()
		return

	# Transient preview dwell + gold lock ring progression
	if hover_key == "" and hover_custom_data.is_empty():
		return
	if hover_source != null and (not is_instance_valid(hover_source) or not hover_source.is_visible_in_tree()):
		end_hover(hover_source)
		return
	if hover_source != null and is_instance_valid(hover_source):
		hover_anchor_rect = hover_source.get_global_rect()
		if not hover_anchor_rect.grow(6.0).has_point(pt):
			end_hover(hover_source)
			return

	hover_elapsed += delta
	if not preview_shown and (hover_elapsed >= SHOW_DELAY or shift_held):
		_show_preview_card()
	if preview_shown and not stack.is_empty():
		var lock_prog: float = clampf((hover_elapsed - SHOW_DELAY) / maxf(0.05, LOCK_DELAY), 0.0, 1.0)
		var ring: LockRingBadge = (stack[0] as Dictionary).get("ring", null)
		if ring != null and is_instance_valid(ring):
			ring.progress = lock_prog
			ring.queue_redraw()
		if shift_held or lock_prog >= 1.0:
			lock_current()


func handle_key_event(event: InputEventKey) -> bool:
	if event.keycode == KEY_SHIFT:
		shift_held = event.pressed
		if event.pressed and not event.echo and (is_active() or hover_key != "" or not hover_custom_data.is_empty()):
			lock_current()
		return false
	var is_esc: bool = (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)
	if event.pressed and not event.echo and is_esc:
		# 仅在用户主动锁定提示卡（Shift / 中键 / 长悬停锁环）时才由 ESC 优先消费关闭提示卡；
		# 普通未锁定的悬停预览不应吞掉 ESC，避免鼠标刚好停在按钮/地块上时按 ESC 无法返回或关页。
		if has_locked():
			clear_all()
			return true
		if is_active() or hover_key != "" or not hover_custom_data.is_empty():
			clear_all()
	return false


func handle_mouse_button(event: InputEventMouseButton) -> bool:
	if not event.pressed:
		return false
	var pt: Vector2 = event.position
	# Middle-click over the open map: let main.gd distinguish quick-lock click vs camera drag pan
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		var on_locked: bool = is_point_over_locked_card(pt)
		var on_map_surface: bool = (not on_locked) and (
			hover_key.begins_with("tip:region:")
			or hover_key.begins_with("tip:country:")
			or hover_source == null
			or (main_ref != null and main_ref.has_method("_map_surface") and bool(main_ref._map_surface(pt)))
		)
		if on_map_surface:
			return false
		if is_active() or hover_key != "" or not hover_custom_data.is_empty():
			lock_current()
			return true
		return false
	if event.button_index == MOUSE_BUTTON_LEFT and has_locked():
		if not is_point_over_locked_card(pt):
			clear_all()
	return false


func _show_preview_card() -> void:
	preview_shown = true
	var data: Dictionary = hover_custom_data if not hover_custom_data.is_empty() else TooltipFormatters.resolve(hover_key, main_ref)
	if data.is_empty():
		return
	_clear_all_cards()
	_spawn_card(hover_key, data, hover_anchor_rect, false, 0)


func _spawn_card(tip_key: String, data: Dictionary, anchor: Rect2, locked: bool, depth: int) -> void:
	var pnl := PanelContainer.new()
	pnl.mouse_filter = Control.MOUSE_FILTER_STOP if locked else Control.MOUSE_FILTER_IGNORE
	pnl.add_theme_stylebox_override("panel", vtheme.tooltip_style(locked) if vtheme != null else Vic3Theme.tooltip_card_style(locked))
	pnl.custom_minimum_size = Vector2(CARD_MIN_W, 0.0)
	if vtheme != null:
		pnl.theme = vtheme.godot_theme

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.custom_minimum_size = Vector2(CARD_MIN_W - 28.0, 0.0)
	pnl.add_child(vbox)

	# Sleek Burgundy Damask Top Header Strip with Icon + Title + Lock Ring
	var damask_tex: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	var hdr_band := V3Ornaments.DamaskBurgundyHeader.new(damask_tex, null, true)
	hdr_band.mouse_filter = Control.MOUSE_FILTER_STOP if locked else Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hdr_band)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 7)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS if locked else Control.MOUSE_FILTER_IGNORE
	hdr_band.add_child(hdr)

	var icon_k: String = str(data.get("icon", ""))
	if icon_k != "" and vtheme != null and vtheme.icon_texture(icon_k) != null:
		hdr.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_k, 20.0))

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(title_col)

	var title_lbl := Label.new()
	title_lbl.text = str(data.get("title", tip_key))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.custom_minimum_size = Vector2(190.0, 0.0)
	var accent: Color = data.get("accent", Vic3Theme.BRASS_BRIGHT)
	title_lbl.add_theme_color_override("font_color", accent)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	if vtheme != null:
		title_lbl.add_theme_font_override("font", vtheme.font("display"))
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_col.add_child(title_lbl)

	var sub_str: String = str(data.get("subtitle", ""))
	if sub_str != "":
		var sub_lbl := Label.new()
		sub_lbl.text = sub_str
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		sub_lbl.add_theme_font_size_override("font_size", 11)
		title_col.add_child(sub_lbl)

	var ring := LockRingBadge.new()
	ring.locked = locked
	ring.progress = 1.0 if locked else 0.0
	hdr.add_child(ring)

	if depth > 0:
		var close_btn := Button.new()
		close_btn.text = "" if (vtheme != null and vtheme.ui_texture("close_button") != null) else "×"
		close_btn.theme_type_variation = "CloseMedallionButton" if (vtheme != null and vtheme.ui_texture("close_button") != null) else "GhostButton"
		close_btn.custom_minimum_size = Vector2(22.0, 22.0)
		close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var captured_depth: int = depth
		close_btn.pressed.connect(func():
			while stack.size() > captured_depth:
				_pop_top_card()
		)
		hdr.add_child(close_btn)

	# Body paragraph (RichTextLabel supporting BBCode & inline concept/entity links)
	var body_str: String = str(data.get("body", ""))
	if body_str != "":
		var body_rtl := RichTextLabel.new()
		body_rtl.bbcode_enabled = true
		body_rtl.fit_content = true
		body_rtl.scroll_active = false
		body_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# 以卡片最小宽度而非最大宽度布局，避免正文把浮窗顶到 420px 后在屏幕边缘被裁切。
		body_rtl.custom_minimum_size = Vector2(CARD_MIN_W - 28.0, 0.0)
		body_rtl.mouse_filter = Control.MOUSE_FILTER_PASS
		body_rtl.add_theme_font_size_override("normal_font_size", 12)
		body_rtl.add_theme_color_override("default_color", Vic3Theme.TEXT_BODY)
		body_rtl.text = _format_bbcode_links(body_str)
		var d_idx: int = depth
		body_rtl.meta_hover_started.connect(func(meta):
			var ms: String = str(meta)
			if ms.begins_with("concept:") or ms.begins_with("tip:"):
				open_nested(ms, d_idx)
		)
		body_rtl.meta_clicked.connect(func(meta):
			_handle_link_click(str(meta), {}, d_idx)
		)
		vbox.add_child(body_rtl)

	# Structured breakdown rows (Victoria 3 flat borderless left-label / right-value)
	var rows: Array = Array(data.get("rows", []))
	if not rows.is_empty():
		var rows_box := VBoxContainer.new()
		rows_box.add_theme_constant_override("separation", 4)
		vbox.add_child(rows_box)
		for r_idx in range(rows.size()):
			var r: Dictionary = rows[r_idx]
			var row_wrap := PanelContainer.new()
			row_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
			row_wrap.add_theme_stylebox_override("panel", Vic3Theme.flat_box(
				Color(1.0, 1.0, 1.0, 0.028) if (r_idx % 2 == 1) else Color.TRANSPARENT,
				Color.TRANSPARENT, 0, 3, 5, 2
			))
			rows_box.add_child(row_wrap)

			var row_h := HBoxContainer.new()
			row_h.add_theme_constant_override("separation", 8)
			row_wrap.add_child(row_h)

			var lk_id: String = str(r.get("link", ""))
			var ent_d: Dictionary = r.get("entity", {}) if r.get("entity") is Dictionary else {}
			var lbl_text: String = str(r.get("label", ""))
			if lk_id != "":
				var lk_btn := Button.new()
				lk_btn.text = lbl_text
				lk_btn.flat = true
				lk_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				lk_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				lk_btn.add_theme_font_size_override("font_size", 12)
				lk_btn.add_theme_color_override("font_color", Vic3Theme.ENTITY_CYAN if not ent_d.is_empty() else Vic3Theme.CONCEPT_GOLD)
				lk_btn.add_theme_color_override("font_hover_color", Color.WHITE)
				var r_depth: int = depth
				lk_btn.mouse_entered.connect(func():
					if has_locked() and ent_d.is_empty():
						open_nested(lk_id, r_depth)
				)
				lk_btn.pressed.connect(func():
					_handle_link_click(lk_id, ent_d, r_depth)
				)
				row_h.add_child(lk_btn)
			else:
				var rl := Label.new()
				rl.text = lbl_text
				rl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				rl.add_theme_font_size_override("font_size", 12)
				rl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
				row_h.add_child(rl)

			var rv := Label.new()
			rv.text = str(r.get("value", ""))
			rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			rv.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rv.custom_minimum_size = Vector2(0.0, 0.0)
			rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rv.add_theme_font_size_override("font_size", 12)
			rv.add_theme_color_override("font_color", r.get("color", Vic3Theme.TEXT_TITLE))
			if vtheme != null:
				rv.add_theme_font_override("font", vtheme.font("numbers"))
			row_h.add_child(rv)

	# Embedded Sparkline Chart (e.g., GDP history)
	var chart: Dictionary = data.get("chart", {}) if data.get("chart") is Dictionary else {}
	if not chart.is_empty():
		var spark := SparklineChart.new(vtheme, chart)
		vbox.add_child(spark)

	# Interactive Concept (Amber) & Entity Jump (Cyan) Link Pills
	var links: Array = Array(data.get("links", []))
	if not links.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 4)
		vbox.add_child(flow)
		for l_v in links:
			var lk: Dictionary = l_v
			var is_ent: bool = lk.get("entity") is Dictionary and not (lk.get("entity") as Dictionary).is_empty()
			var pill := Button.new()
			pill.text = str(lk.get("label", ""))
			pill.add_theme_font_size_override("font_size", 10)
			var col_pill: Color = Vic3Theme.ENTITY_CYAN if is_ent else Vic3Theme.CONCEPT_GOLD
			pill.add_theme_color_override("font_color", col_pill)
			pill.add_theme_color_override("font_hover_color", Color.WHITE)
			pill.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(col_pill.r, col_pill.g, col_pill.b, 0.12), Color(col_pill.r, col_pill.g, col_pill.b, 0.45), 1, 3, 7, 2))
			pill.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(col_pill.r, col_pill.g, col_pill.b, 0.25), col_pill, 1, 3, 7, 2))
			var cap_id: String = str(lk.get("id", ""))
			var cap_ent: Dictionary = lk.get("entity", {}) if is_ent else {}
			var cap_d: int = depth
			pill.mouse_entered.connect(func():
				if has_locked() and not is_ent and cap_id != "":
					open_nested(cap_id, cap_d)
			)
			pill.pressed.connect(func():
				_handle_link_click(cap_id, cap_ent, cap_d)
			)
			flow.add_child(pill)

	# Footer guidance
	var footer_str: String = str(data.get("footer", ""))
	if footer_str == "":
		footer_str = "已锁定 · 悬停暖金词条嵌套查看 · 点天青词条跳转" if locked else "停顿 / Shift / 中键 锁定并深入查看词条"
	vbox.add_child(HSeparator.new())
	var foot_lbl := Label.new()
	foot_lbl.text = footer_str
	foot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot_lbl.custom_minimum_size = Vector2(CARD_MIN_W - 28.0, 0.0)
	foot_lbl.add_theme_font_size_override("font_size", 10)
	foot_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD if locked else Vic3Theme.TEXT_DIM)
	vbox.add_child(foot_lbl)

	add_child(pnl)
	pnl.size = Vector2(CARD_MAX_W, 0.0)
	pnl.reset_size()
	var card_sz: Vector2 = pnl.get_combined_minimum_size()
	card_sz.x = clampf(card_sz.x, CARD_MIN_W, CARD_MAX_W)
	pnl.size = card_sz
	pnl.position = _compute_non_overlapping_pos(card_sz, anchor, depth)
	pnl.modulate.a = 0.80
	var tw := pnl.create_tween()
	tw.tween_property(pnl, "modulate:a", 1.0, 0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	call_deferred("_clamp_cards_to_viewport")

	stack.append({
		"key": tip_key,
		"data": data,
		"locked": locked,
		"panel": pnl,
		"ring": ring,
		"footer_lbl": foot_lbl,
		"anchor": anchor,
		"depth": depth,
		"laid_sz": card_sz,
	})


func _effective_viewport_size() -> Vector2:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		if main_ref != null and main_ref.size.x >= 100.0 and main_ref.size.y >= 100.0:
			return main_ref.size
		return Vector2(1600.0, 1000.0)
	return vp


func _clamp_cards_to_viewport() -> void:
	var vp: Vector2 = _effective_viewport_size()
	var pad := 8.0
	var top_clear := hover_anchor_rect.position.y < 72.0
	for i in range(stack.size()):
		var entry: Dictionary = stack[i]
		var pnl: PanelContainer = entry.get("panel", null)
		if pnl == null or not is_instance_valid(pnl):
			continue
		var min_sz: Vector2 = pnl.get_combined_minimum_size()
		var max_w: float = maxf(120.0, vp.x - pad * 2.0)
		var target_w: float = minf(clampf(min_sz.x, minf(CARD_MIN_W, max_w), CARD_MAX_W), max_w)
		# 浮窗高度不再被强制压到小于内容最小高度：此前 pnl.size 小于 min_sz 会让
		# 标题/正文溢出卡片边框，开局页签悬停时看起来只显示了一行（显示不完全）。
		var min_y: float = 72.0 if ((pnl.position.y >= 72.0 or top_clear) and min_sz.y <= vp.y - 72.0 - pad) else pad
		var target_h: float = maxf(min_sz.y, 100.0)
		if target_h > vp.y - min_y - pad and min_y > pad:
			min_y = pad
		# 极端超长内容才允许收缩，并给卡片内文字自动换行留足空间
		if target_h > vp.y - pad * 2.0:
			target_h = maxf(100.0, vp.y - pad * 2.0)
		var target_sz := Vector2(target_w, target_h)
		var prev_sz: Vector2 = entry.get("laid_sz", target_sz)
		if target_sz.distance_squared_to(prev_sz) > 9.0:
			var cur_anchor: Rect2 = entry.get("anchor", hover_anchor_rect)
			if i > 0:
				var p_pnl: PanelContainer = (stack[i - 1] as Dictionary).get("panel", null)
				if p_pnl != null and is_instance_valid(p_pnl):
					cur_anchor = p_pnl.get_global_rect()
			elif hover_source != null and is_instance_valid(hover_source):
				cur_anchor = hover_source.get_global_rect()
			pnl.position = _compute_non_overlapping_pos(target_sz, cur_anchor, int(entry.get("depth", i)))
			entry["laid_sz"] = target_sz
			entry["anchor"] = cur_anchor
			min_y = 72.0 if ((pnl.position.y >= 72.0 or cur_anchor.position.y < 72.0) and min_sz.y <= vp.y - 72.0 - pad) else pad
		var max_x: float = maxf(pad, vp.x - target_w - pad)
		var max_y: float = maxf(min_y, vp.y - target_h - pad)
		pnl.position = Vector2(clampf(pnl.position.x, pad, max_x), clampf(pnl.position.y, min_y, max_y))
		pnl.size = target_sz


func _handle_link_click(link_id: String, ent: Dictionary, parent_depth: int) -> void:
	if not ent.is_empty():
		var etype: String = str(ent.get("type", ""))
		var eid: String = str(ent.get("id", ""))
		clear_all()
		if etype != "":
			entity_activated.emit(etype, eid)
		return
	if link_id.begins_with("entity:"):
		var parts: PackedStringArray = link_id.split(":")
		if parts.size() >= 3:
			clear_all()
			entity_activated.emit(parts[1], parts[2])
			return
	if link_id != "":
		lock_current()
		open_nested(link_id, parent_depth)


func _compute_non_overlapping_pos(card_sz: Vector2, anchor: Rect2, depth: int) -> Vector2:
	var vp: Vector2 = _effective_viewport_size()
	var pad := 10.0
	var gap := 10.0 if depth == 0 else 6.0

	# Candidate placements: Top-bar anchors drop cleanly below first; bottom-dock/map-hub anchors go above first; nested cards go right/left/below/above
	var candidates: Array[Vector2]
	if depth == 0 and anchor.position.y < 68.0:
		candidates = [
			Vector2(anchor.position.x, anchor.end.y + gap),
			Vector2(anchor.end.x + gap, anchor.end.y + gap),
			Vector2(anchor.position.x - card_sz.x - gap, anchor.end.y + gap),
			Vector2(anchor.position.x, anchor.position.y - card_sz.y - gap),
		]
	elif depth == 0 and anchor.position.y > vp.y - 220.0:
		candidates = [
			Vector2(anchor.position.x, anchor.position.y - card_sz.y - gap),
			Vector2(anchor.end.x - card_sz.x, anchor.position.y - card_sz.y - gap),
			Vector2(anchor.position.x - card_sz.x - gap, anchor.end.y - card_sz.y),
			Vector2(anchor.end.x + gap, anchor.end.y - card_sz.y),
		]
	else:
		candidates = [
			Vector2(anchor.end.x + gap, anchor.position.y),
			Vector2(anchor.position.x - card_sz.x - gap, anchor.position.y),
			Vector2(anchor.position.x, anchor.end.y + gap),
			Vector2(anchor.position.x, anchor.position.y - card_sz.y - gap),
		]
	var top_min_y: float = 72.0 if ((anchor.position.y < 72.0 or (depth > 0 and anchor.position.y >= 72.0)) and card_sz.y <= vp.y - 72.0 - pad) else pad
	for cand in candidates:
		var clamped := Vector2(
			clampf(cand.x, pad, maxf(pad, vp.x - card_sz.x - pad)),
			clampf(cand.y, top_min_y, maxf(top_min_y, vp.y - card_sz.y - pad))
		)
		var crect := Rect2(clamped, card_sz)
		if not crect.intersects(anchor.grow(-2.0)):
			return clamped
	# Fallback: clamped near anchor right/bottom
	return Vector2(
		clampf(anchor.end.x + gap, pad, maxf(pad, vp.x - card_sz.x - pad)),
		clampf(anchor.position.y, top_min_y, maxf(top_min_y, vp.y - card_sz.y - pad))
	)


static func _format_bbcode_links(raw: String) -> String:
	# Convert simple inline markup [c=concept:id]Label[/c] and [e=type:id]Label[/e] to BBCode
	var out: String = raw
	var re_c := RegEx.new()
	re_c.compile("\\[c=([^\\]]+)\\]([^\\[]+)\\[/c\\]")
	out = re_c.sub(out, "[color=#e8c474][u][url=$1]$2[/url][/u][/color]", true)
	var re_e := RegEx.new()
	re_e.compile("\\[e=([^\\]]+)\\]([^\\[]+)\\[/e\\]")
	out = re_e.sub(out, "[color=#7ec6e0][u][url=entity:$1]$2[/url][/u][/color]", true)
	return out


func _pop_top_card() -> void:
	if stack.is_empty():
		return
	var entry: Dictionary = stack.pop_back()
	var pnl: PanelContainer = entry.get("panel", null)
	if pnl != null and is_instance_valid(pnl):
		pnl.queue_free()


func _clear_unlocked_only() -> void:
	if not has_locked():
		_clear_all_cards()


func _clear_all_cards() -> void:
	for entry_v in stack:
		var entry: Dictionary = entry_v
		var pnl: PanelContainer = entry.get("panel", null)
		if pnl != null and is_instance_valid(pnl):
			pnl.queue_free()
	stack.clear()

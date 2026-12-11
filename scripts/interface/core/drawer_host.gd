extends Control
## Authentic Victoria 3 Multi-Tier Drawer Host & Navigation History Stack (← Back).
## Implements the exact 3 width tiers observed across official Victoria 3 screenshots:
## - TIER_S (~30% vw, 440-560px, ~65%+ live 3D map visible): State, Budget, Market, Country, Military, IG, Journal, Construction
## - TIER_M (~50% vw, 740-880px, ~45%+ live 3D map visible): Dual-column / Master+SubInspector / Population 2-col
## - TIER_L (~95% vw right of LeftNavRail): Politics Government, 3-Column 21-Slot Law Matrix, Tech Tree, Statistics Ledger
## - TIER_TREATY (centered 3-panel Treaty Drafting Workbench, matching v3_ref_tier_m_treaty_workbench.jpg)

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")

signal drawer_changed(view_id: String, tier: int)
signal back_requested(target_entry: Dictionary)

enum WidthTier {
	TIER_S = 0,
	TIER_M = 1,
	TIER_L = 2,
	TIER_TREATY = 3,
	TIER_CENTER = 4,
	TIER_STATE_CENTER = 5,
}

const LEFT_RAIL_OFFSET := 56.0
const TOP_HUD_OFFSET := 66.0
const BOTTOM_MARGIN := 10.0
const RIGHT_MARGIN := 12.0
const SUB_GAP := 6.0

# ── Entrance motion (Victoria 3 drawers slide in from the right edge) ──
## Horizontal offset the main drawer starts from before settling into place.
const DRAWER_SLIDE_PX := 26.0
const DRAWER_IN_TIME := 0.18
## Sub-inspector slides a shorter distance, slightly faster.
const SUB_SLIDE_PX := 18.0
const SUB_IN_TIME := 0.15

var vtheme: Vic3Theme
var tooltip_overlay: TooltipOverlay

var current_view_id: String = ""
var current_tier: int = WidthTier.TIER_S
var current_context: Dictionary = {}
var history_stack: Array = [] # Array of {"view_id": String, "tier": int, "context": Dictionary}

var main_panel: PanelContainer
var main_vbox: VBoxContainer
var header_slot: Control
var content_slot: Control

var sub_panel: PanelContainer
var sub_vbox: VBoxContainer
var sub_header_slot: Control
var sub_content_slot: Control
var sub_open: bool = false
var sub_id: String = ""

var _main_tween: Tween
var _sub_tween: Tween
var filigree_overlay: V3Ornaments.DrawerFiligreeOverlay


func _init(p_theme: Vic3Theme = null, p_overlay: TooltipOverlay = null) -> void:
	vtheme = p_theme
	tooltip_overlay = p_overlay
	name = "DrawerHost"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_shells()


func _build_shells() -> void:
	main_panel = PanelContainer.new()
	main_panel.name = "MainDrawerPanel"
	main_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	main_panel.add_theme_stylebox_override("panel", vtheme.drawer_shell_style() if vtheme != null else Vic3Theme.drawer_panel_style())
	main_panel.visible = false
	if vtheme != null:
		main_panel.theme = vtheme.godot_theme
	add_child(main_panel)

	main_vbox = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 0)
	main_panel.add_child(main_vbox)

	header_slot = VBoxContainer.new()
	header_slot.name = "HeaderSlot"
	main_vbox.add_child(header_slot)

	content_slot = MarginContainer.new()
	content_slot.name = "ContentSlot"
	content_slot.clip_contents = true
	content_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(content_slot as MarginContainer).add_theme_constant_override("margin_left", 10)
	(content_slot as MarginContainer).add_theme_constant_override("margin_right", 10)
	(content_slot as MarginContainer).add_theme_constant_override("margin_top", 8)
	(content_slot as MarginContainer).add_theme_constant_override("margin_bottom", 8)
	main_vbox.add_child(content_slot)

	# Secondary Slide-Out Sub-Inspector (turns Tier S smoothly into Master+Detail Tier M)
	sub_panel = PanelContainer.new()
	sub_panel.name = "SubInspectorPanel"
	sub_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	sub_panel.add_theme_stylebox_override("panel", vtheme.drawer_shell_style() if vtheme != null else Vic3Theme.drawer_panel_style())
	sub_panel.visible = false
	if vtheme != null:
		sub_panel.theme = vtheme.godot_theme
	add_child(sub_panel)

	sub_vbox = VBoxContainer.new()
	sub_vbox.add_theme_constant_override("separation", 0)
	sub_panel.add_child(sub_vbox)

	sub_header_slot = VBoxContainer.new()
	sub_vbox.add_child(sub_header_slot)

	sub_content_slot = MarginContainer.new()
	sub_content_slot.clip_contents = true
	sub_content_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_content_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(sub_content_slot as MarginContainer).add_theme_constant_override("margin_left", 10)
	(sub_content_slot as MarginContainer).add_theme_constant_override("margin_right", 10)
	(sub_content_slot as MarginContainer).add_theme_constant_override("margin_top", 8)
	(sub_content_slot as MarginContainer).add_theme_constant_override("margin_bottom", 8)
	sub_vbox.add_child(sub_content_slot)

	filigree_overlay = V3Ornaments.DrawerFiligreeOverlay.new()
	filigree_overlay.set_targets([main_panel, sub_panel])
	add_child(filigree_overlay)
	for pnl_s in [main_panel, sub_panel]:
		pnl_s.item_rect_changed.connect(filigree_overlay.queue_redraw)
		pnl_s.visibility_changed.connect(filigree_overlay.queue_redraw)


static func compute_tier_rect(tier: int, viewport_size: Vector2) -> Rect2:
	var vw: float = viewport_size.x if viewport_size.x > 100.0 else 1600.0
	var vh: float = viewport_size.y if viewport_size.y > 100.0 else 1000.0
	var top_y: float = TOP_HUD_OFFSET
	var bottom_pad: float = BOTTOM_MARGIN if tier == WidthTier.TIER_L else 76.0
	var avail_h: float = maxf(320.0, vh - top_y - bottom_pad)
	match tier:
		WidthTier.TIER_S:
			var w_s: float = clampf(vw * 0.30, 440.0, 560.0)
			return Rect2(LEFT_RAIL_OFFSET, top_y, minf(w_s, vw - LEFT_RAIL_OFFSET - RIGHT_MARGIN), avail_h)
		WidthTier.TIER_M:
			var w_m: float = clampf(vw * 0.50, 740.0, 880.0)
			return Rect2(LEFT_RAIL_OFFSET, top_y, minf(w_m, vw - LEFT_RAIL_OFFSET - RIGHT_MARGIN), avail_h)
		WidthTier.TIER_L:
			return Rect2(LEFT_RAIL_OFFSET, top_y, maxf(600.0, vw - LEFT_RAIL_OFFSET - RIGHT_MARGIN), avail_h)
		WidthTier.TIER_TREATY:
			var w_t: float = clampf(vw * 0.88, 960.0, 1480.0)
			var h_t: float = clampf(vh * 0.82, 520.0, 820.0)
			var x_t: float = maxf(LEFT_RAIL_OFFSET + 8.0, (vw - w_t) * 0.5)
			var y_t: float = maxf(top_y + 12.0, (vh - h_t) * 0.48)
			return Rect2(x_t, y_t, minf(w_t, vw - x_t - RIGHT_MARGIN), minf(h_t, vh - y_t - 68.0))
		WidthTier.TIER_CENTER:
			var w_c: float = clampf(vw * 0.56, 560.0, 780.0)
			var h_c: float = clampf(vh * 0.80, 520.0, 820.0)
			var x_c: float = clampf((vw - w_c) * 0.5, LEFT_RAIL_OFFSET + 8.0, maxf(LEFT_RAIL_OFFSET + 8.0, vw - w_c - RIGHT_MARGIN))
			var y_c: float = maxf(top_y + 10.0, (vh - h_c) * 0.46)
			return Rect2(x_c, y_c, minf(w_c, vw - x_c - RIGHT_MARGIN), minf(h_c, vh - y_c - 64.0))
		WidthTier.TIER_STATE_CENTER:
			var w_sc: float = clampf(vw * 0.71, 820.0, 1180.0)
			var h_sc: float = clampf(vh * 0.82, 540.0, 860.0)
			var max_w_sc: float = maxf(540.0, vw - LEFT_RAIL_OFFSET - RIGHT_MARGIN - 16.0)
			w_sc = minf(w_sc, max_w_sc)
			var x_sc: float = clampf((vw - w_sc) * 0.5, LEFT_RAIL_OFFSET + 8.0, maxf(LEFT_RAIL_OFFSET + 8.0, vw - w_sc - RIGHT_MARGIN))
			var y_sc: float = maxf(top_y + 8.0, (vh - h_sc) * 0.47)
			return Rect2(x_sc, y_sc, minf(w_sc, vw - x_sc - RIGHT_MARGIN), minf(h_sc, vh - y_sc - 64.0))
	return Rect2(LEFT_RAIL_OFFSET, top_y, 500.0, avail_h)


static func compute_sub_rect(main_rect: Rect2, viewport_size: Vector2) -> Rect2:
	var vw: float = viewport_size.x if viewport_size.x > 100.0 else 1600.0
	var sub_w: float = clampf(vw * 0.295, 420.0, 500.0)
	var sx: float = main_rect.end.x + SUB_GAP
	if sx + 320.0 > vw - RIGHT_MARGIN:
		# Centered/wide drawers (e.g., TIER_STATE_CENTER / TIER_L): dock sub-inspector cleanly inside right flank
		var dock_w: float = clampf(main_rect.size.x * 0.36, 340.0, 440.0)
		var dock_x: float = maxf(main_rect.position.x + 12.0, main_rect.end.x - dock_w - 10.0)
		return Rect2(dock_x, main_rect.position.y + 58.0, dock_w, maxf(280.0, main_rect.size.y - 68.0))
	if sx + sub_w > vw - RIGHT_MARGIN:
		sub_w = maxf(300.0, vw - RIGHT_MARGIN - sx)
	return Rect2(sx, main_rect.position.y + 12.0, sub_w, maxf(280.0, main_rect.size.y - 24.0))


func is_drawer_open() -> bool:
	return current_view_id != "" and main_panel.visible


func open_view(
	view_id: String,
	tier: int,
	title: String,
	subtitle: String,
	content_node: Control,
	context: Dictionary = {},
	push_history: bool = true,
	extra_header_controls: Array = []
) -> void:
	if push_history and current_view_id != "" and (current_view_id != view_id or current_context != context):
		var hist_entry := {
			"view_id": current_view_id,
			"tier": current_tier,
			"context": current_context.duplicate(true),
		}
		var dup_top: bool = not history_stack.is_empty() and str(history_stack[history_stack.size() - 1].get("view_id", "")) == current_view_id and Dictionary(history_stack[history_stack.size() - 1].get("context", {})) == current_context
		if not dup_top:
			history_stack.append(hist_entry)
			if history_stack.size() > 16:
				history_stack.remove_at(0)
	elif not push_history:
		# 面板内按钮直接切回历史栈顶同一页面时，清理重复栈顶，避免下次按 ESC 停在原页。
		while not history_stack.is_empty() and str(history_stack[history_stack.size() - 1].get("view_id", "")) == view_id and Dictionary(history_stack[history_stack.size() - 1].get("context", {})) == context:
			history_stack.pop_back()

	var was_open: bool = is_drawer_open()
	# 数据刷新（暂停/变速触发的 refresh_current_drawer）会用同一 view_id 重开抽屉，
	# 此时不能把已经打开的二级子面板一并关掉——用户要求「暂停不要关闭窗口」。
	var same_view: bool = was_open and view_id == current_view_id and current_context == context
	current_view_id = view_id
	current_tier = tier
	current_context = context.duplicate(true)
	if not same_view:
		close_sub_inspector(false)

	_clear_children(header_slot)
	var hdr: Control = UIComponents.make_v3_header(
		vtheme,
		title,
		subtitle,
		not history_stack.is_empty(),
		Callable(self, "go_back"),
		Callable(self, "close_all"),
		extra_header_controls
	)
	header_slot.add_child(hdr)

	var target_r: Rect2 = compute_tier_rect(tier, _viewport_size())
	main_panel.visible = true
	main_panel.position = target_r.position
	main_panel.size = target_r.size

	_clear_children(content_slot)
	if content_node != null:
		content_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_node.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content_slot.add_child(content_node)

	main_panel.size = target_r.size
	main_panel.position = target_r.position
	if _main_tween != null and _main_tween.is_running():
		_main_tween.kill()
	if not was_open:
		# Victoria 3 drawer entrance: slide in from the right while fading up.
		var slide: float = DRAWER_SLIDE_PX
		main_panel.position = target_r.position + Vector2(slide, 0.0)
		main_panel.modulate.a = 0.0
		_main_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_main_tween.tween_property(main_panel, "position", target_r.position, DRAWER_IN_TIME)
		_main_tween.tween_property(main_panel, "modulate:a", 1.0, DRAWER_IN_TIME * 0.8)
	else:
		main_panel.modulate.a = 1.0
		if push_history and content_node != null:
			# View swap inside an open drawer: content cross-fades with a slight rise.
			content_node.modulate.a = 0.0
			var base_pos: Vector2 = content_node.position
			content_node.position = base_pos + Vector2(0.0, 6.0)
			var tw_c := content_node.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw_c.tween_property(content_node, "modulate:a", 1.0, 0.14)
			tw_c.tween_property(content_node, "position", base_pos, 0.16)

	drawer_changed.emit(current_view_id, current_tier)


func open_sub_inspector(p_sub_id: String, title: String, subtitle: String, content_node: Control) -> void:
	if not is_drawer_open():
		return
	sub_id = p_sub_id
	sub_open = true

	_clear_children(sub_header_slot)
	var hdr: Control = UIComponents.make_v3_header(
		vtheme,
		title,
		subtitle,
		false,
		Callable(),
		Callable(self, "close_sub_inspector")
	)
	sub_header_slot.add_child(hdr)

	_clear_children(sub_content_slot)
	if content_node != null:
		content_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_node.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sub_content_slot.add_child(content_node)

	var main_r: Rect2 = compute_tier_rect(current_tier, _viewport_size())
	var sub_r: Rect2 = compute_sub_rect(main_r, _viewport_size())
	sub_panel.visible = true
	sub_panel.size = sub_r.size
	sub_panel.position = sub_r.position + Vector2(SUB_SLIDE_PX, 0.0)
	sub_panel.modulate.a = 0.0
	if _sub_tween != null and _sub_tween.is_running():
		_sub_tween.kill()
	_sub_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sub_tween.tween_property(sub_panel, "position", sub_r.position, SUB_IN_TIME)
	_sub_tween.tween_property(sub_panel, "modulate:a", 1.0, SUB_IN_TIME * 0.8)


func close_sub_inspector(animate: bool = true) -> void:
	if not sub_open:
		return
	sub_open = false
	sub_id = ""
	if _sub_tween != null and _sub_tween.is_running():
		_sub_tween.kill()
	if not animate:
		sub_panel.visible = false
		_clear_children(sub_content_slot)
		return
	sub_panel.visible = false
	_clear_children(sub_content_slot)


func go_back() -> bool:
	while not history_stack.is_empty():
		var prev: Dictionary = history_stack.pop_back()
		if str(prev.get("view_id", "")) == current_view_id and Dictionary(prev.get("context", {})) == current_context:
			continue
		back_requested.emit(prev)
		return true
	return false


func close_all() -> void:
	close_sub_inspector(false)
	if _main_tween != null and _main_tween.is_running():
		_main_tween.kill()
	current_view_id = ""
	current_context = {}
	history_stack.clear()
	main_panel.visible = false
	_clear_children(content_slot)
	drawer_changed.emit("", WidthTier.TIER_S)


func handle_escape() -> bool:
	if sub_open:
		close_sub_inspector()
		return true
	if is_drawer_open():
		# ESC 逐层返回：外交条约起草台回到「万国关系」，仅在无历史时整体关闭。
		if go_back():
			return true
		close_all()
		return true
	return false


func sync_layout(viewport_size: Vector2) -> void:
	if is_drawer_open():
		var mr: Rect2 = compute_tier_rect(current_tier, viewport_size)
		main_panel.position = mr.position
		main_panel.size = mr.size
		if sub_open and sub_panel.visible:
			var sr: Rect2 = compute_sub_rect(mr, viewport_size)
			sub_panel.position = sr.position
			sub_panel.size = sr.size


func get_occupied_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if is_drawer_open():
		rects.append(main_panel.get_global_rect())
	if sub_open and sub_panel.visible:
		rects.append(sub_panel.get_global_rect())
	return rects


func is_point_inside(pt: Vector2) -> bool:
	for r in get_occupied_rects():
		if r.has_point(pt):
			return true
	return false


func _viewport_size() -> Vector2:
	var vs: Vector2 = get_viewport_rect().size
	if vs.x < 100.0 or vs.y < 100.0:
		return Vector2(1600.0, 1000.0)
	return vs


static func _clear_children(node: Node) -> void:
	if node == null:
		return
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

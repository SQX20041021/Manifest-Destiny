extends Control
## Independent Victoria 3 Map Modes Hub ("地图平面图") & Location Finder.
## STRICT SEPARATION RULE:
## - Completely decoupled from LeftNavRail (0 map modes in LeftNavRail)
## - Distinct from BottomActionLensDock (Lenses perform actions; MapModeHub visualizes data layers)
## - Anchored cleanly on the right flank of the bottom lens dock (and Location Finder on left flank),
##   matching official Victoria 3 1.7-1.9 placement.
## - Includes Lock-Pin toggle (prevents drawers from overriding manual map mode) & 2D/3D view toggle!

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")

const MAP_MODE_GROUPS := [
	{
		"title": "政治与外交",
		"modes": [
			{"id": "political", "label": "政治版图"},
			{"id": "diplomacy", "label": "外交态度"},
			{"id": "state_infamy", "label": "吞并恶名"},
			{"id": "state_value", "label": "州域估值"},
		],
	},
	{
		"title": "经济与贸易",
		"modes": [
			{"id": "gdp", "label": "GDP 产值"},
			{"id": "industry", "label": "工业分布"},
		],
	},
	{
		"title": "社会与人口",
		"modes": [
			{"id": "population", "label": "人口密度"},
			{"id": "sol", "label": "生活水平"},
			{"id": "culture", "label": "主体文化"},
			{"id": "religion", "label": "宗教信仰"},
			{"id": "migration", "label": "移民引力"},
		],
	},
]

const QUICK_MODES := [
	{"id": "political", "label": "政治"},
	{"id": "gdp", "label": "GDP"},
	{"id": "population", "label": "人口"},
	{"id": "industry", "label": "工业"},
]

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay
var lens_dock_ref

# Right flank: Map Modes Bar + Popover
var mode_bar: V3Ornaments.ShapedSlabContainer
var mode_toggle_btn: Button
var lock_btn: Button
var mode_popover: PanelContainer
var _mode_buttons: Dictionary = {}

# Left flank: Location Finder
var finder_btn: Button
var finder_popover: PanelContainer
var finder_input: LineEdit
var finder_results: VBoxContainer

var mode_locked: bool = false
var _popover_open: bool = false
var _finder_open: bool = false
var _last_hub_sig: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay, p_lens_dock = null) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	lens_dock_ref = p_lens_dock
	name = "MapModeHub"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme
	_build_finder()
	_build_mode_hub()


func _build_finder() -> void:
	finder_btn = Button.new()
	finder_btn.name = "LocationFinderBtn"
	finder_btn.text = ""
	finder_btn.custom_minimum_size = Vector2(46.0, 46.0)
	finder_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	finder_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if vtheme != null:
		finder_btn.add_theme_stylebox_override("normal", vtheme.medallion_style(false, false))
		finder_btn.add_theme_stylebox_override("hover", vtheme.medallion_style(true, false))
		finder_btn.add_theme_stylebox_override("focus", vtheme.medallion_style(true, false))
	else:
		finder_btn.add_theme_stylebox_override("normal", Vic3Theme.round_button_style(Color(0.09, 0.14, 0.15, 0.95), Vic3Theme.BRASS_FRAME, 1))
	finder_btn.pressed.connect(toggle_finder)
	UIFeedback.bind_tactile(finder_btn, ui_root.feedback if ui_root != null else null, "click", 1.07, 0.94)
	TooltipBinder.bind_custom(finder_btn, overlay, "搜索国家与地区 [快捷键 F]", "输入任意地区名或国名，立即定位至目标区域。")
	add_child(finder_btn)
	if ui_root != null:
		ui_root.register_blocker(finder_btn)

	var fb_vb := VBoxContainer.new()
	fb_vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fb_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	fb_vb.add_theme_constant_override("separation", 0)
	fb_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finder_btn.add_child(fb_vb)
	if vtheme != null and vtheme.icon_texture("spyglass") != null:
		var fic: TextureRect = Vic3Theme.make_tinted_icon(vtheme, "spyglass", 17.0)
		fic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fb_vb.add_child(fic)
	var flb := Label.new()
	flb.text = "定位"
	flb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flb.add_theme_font_size_override("font_size", 9)
	flb.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	flb.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	flb.add_theme_constant_override("shadow_offset_y", 1)
	flb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fb_vb.add_child(flb)

	finder_popover = PanelContainer.new()
	finder_popover.name = "LocationFinderPopover"
	finder_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	finder_popover.add_theme_stylebox_override("panel", vtheme.tooltip_style(true) if vtheme != null else Vic3Theme.tooltip_card_style(true))
	finder_popover.custom_minimum_size = Vector2(268.0, 232.0)
	finder_popover.visible = false
	add_child(finder_popover)
	if ui_root != null:
		ui_root.register_blocker(finder_popover)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	finder_popover.add_child(fv)

	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	var fp_hdr := V3Ornaments.DamaskBurgundyHeader.new(damask, null, true)
	var fp_hl := Label.new()
	fp_hl.text = "地名与国家定位器"
	fp_hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fp_hl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	if vtheme != null:
		fp_hl.add_theme_font_override("font", vtheme.font("display"))
	fp_hl.add_theme_font_size_override("font_size", 12)
	fp_hdr.add_child(fp_hl)
	fv.add_child(fp_hdr)

	finder_input = LineEdit.new()
	finder_input.name = "FinderSearchInput"
	finder_input.placeholder_text = "搜索国家或州域..."
	finder_input.clear_button_enabled = true
	finder_input.text_changed.connect(_populate_finder)
	fv.add_child(finder_input)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fv.add_child(sc)

	finder_results = VBoxContainer.new()
	finder_results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finder_results.add_theme_constant_override("separation", 2)
	sc.add_child(finder_results)


func _build_mode_hub() -> void:
	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	mode_bar = V3Ornaments.ShapedSlabContainer.new(12.0, 12.0, 0.0, 0.0, damask)
	mode_bar.name = "MapModeBar"
	mode_bar.add_theme_constant_override("margin_left", 8)
	mode_bar.add_theme_constant_override("margin_right", 8)
	mode_bar.add_theme_constant_override("margin_top", 5)
	mode_bar.add_theme_constant_override("margin_bottom", 5)
	add_child(mode_bar)
	if ui_root != null:
		ui_root.register_blocker(mode_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_bar.add_child(hb)

	# Quick 4 map mode pills directly accessible (crisp flat-bevel pills)
	for q_v in QUICK_MODES:
		var q: Dictionary = q_v
		var qid: String = str(q.get("id", ""))
		var qb := Button.new()
		qb.name = "QuickMap_" + qid
		qb.text = str(q.get("label", qid))
		qb.theme_type_variation = "CompactPillButton"
		qb.custom_minimum_size = Vector2(36.0, 28.0)
		qb.add_theme_font_size_override("font_size", 10)
		var cap_q: String = qid
		qb.pressed.connect(func():
			if ui_root != null:
				ui_root.play_sfx("click")
			select_map_mode(cap_q)
		)
		TooltipBinder.bind(qb, overlay, "tip:map_mode:" + qid)
		if ui_root != null:
			ui_root._action_controls.append({"ctrl": qb, "action": "set_layer", "args": [qid], "tip": "tip:map_mode:" + qid})
		hb.add_child(qb)
		_mode_buttons[qid + "_quick"] = qb

	# Full Map Modes Popover Trigger
	mode_toggle_btn = Button.new()
	mode_toggle_btn.name = "MapModesMenuBtn"
	mode_toggle_btn.text = "地图模式 ▴"
	mode_toggle_btn.theme_type_variation = "TimberButton"
	mode_toggle_btn.custom_minimum_size = Vector2(78.0, 28.0)
	mode_toggle_btn.add_theme_font_size_override("font_size", 11)
	mode_toggle_btn.pressed.connect(toggle_mode_popover)
	UIFeedback.bind_tactile(mode_toggle_btn, ui_root.feedback if ui_root != null else null, "click", 1.03, 0.96)
	TooltipBinder.bind_concept(mode_toggle_btn, overlay, "map_modes")
	hb.add_child(mode_toggle_btn)

	# Independent Pin-Lock button
	lock_btn = Button.new()
	lock_btn.name = "MapModeLockBtn"
	lock_btn.text = "解锁"
	lock_btn.theme_type_variation = "CompactPillButton"
	lock_btn.custom_minimum_size = Vector2(38.0, 28.0)
	lock_btn.add_theme_font_size_override("font_size", 10)
	lock_btn.pressed.connect(toggle_lock)
	TooltipBinder.bind_custom(lock_btn, overlay, "锁定地图模式", "开启锁定后，切换政务界面或地图透镜时不会自动重置当前地图模式。", "锁定当前图层")
	hb.add_child(lock_btn)

	# Categorized Full Map Modes Popover
	mode_popover = PanelContainer.new()
	mode_popover.name = "MapModesPopover"
	mode_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	mode_popover.add_theme_stylebox_override("panel", vtheme.tooltip_style(true) if vtheme != null else Vic3Theme.tooltip_card_style(true))
	mode_popover.custom_minimum_size = Vector2(348.0, 0.0)
	mode_popover.visible = false
	add_child(mode_popover)
	if ui_root != null:
		ui_root.register_blocker(mode_popover)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	mode_popover.add_child(pv)

	var mp_hdr := V3Ornaments.DamaskBurgundyHeader.new(damask, null, true)
	var ph := Label.new()
	ph.text = "地图模式切换"
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ph.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	if vtheme != null:
		ph.add_theme_font_override("font", vtheme.font("display"))
	ph.add_theme_font_size_override("font_size", 13)
	mp_hdr.add_child(ph)
	pv.add_child(mp_hdr)

	var grp_idx: int = 0
	for grp_v in MAP_MODE_GROUPS:
		if grp_idx > 0:
			pv.add_child(UIComponents.make_ornamental_divider(vtheme))
		grp_idx += 1
		var grp: Dictionary = grp_v
		var gl := Label.new()
		gl.text = str(grp.get("title", ""))
		gl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
		if vtheme != null:
			gl.add_theme_font_override("font", vtheme.font("display"))
		gl.add_theme_font_size_override("font_size", 11)
		pv.add_child(gl)

		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 4)
		pv.add_child(grid)

		for m_v in Array(grp.get("modes", [])):
			var m: Dictionary = m_v
			var mid: String = str(m.get("id", ""))
			var mb := Button.new()
			mb.text = str(m.get("label", mid))
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mb.custom_minimum_size = Vector2(148.0, 26.0)
			mb.add_theme_font_size_override("font_size", 11)
			var cap_m: String = mid
			mb.pressed.connect(func():
				select_map_mode(cap_m)
			)
			TooltipBinder.bind(mb, overlay, "tip:map_mode:" + mid)
			grid.add_child(mb)
			_mode_buttons[mid] = mb


func toggle_finder() -> void:
	_finder_open = not _finder_open
	finder_popover.visible = _finder_open
	if _finder_open:
		_popover_open = false
		mode_popover.visible = false
		finder_input.text = ""
		_populate_finder("")
		finder_input.grab_focus()
	_layout()
	if _finder_open:
		var ty: float = finder_popover.position.y
		finder_popover.position.y = ty + 8.0
		finder_popover.modulate.a = 0.0
		var tw := finder_popover.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(finder_popover, "position:y", ty, 0.13)
		tw.tween_property(finder_popover, "modulate:a", 1.0, 0.12)


func toggle_mode_popover() -> void:
	_popover_open = not _popover_open
	mode_popover.visible = _popover_open
	if _popover_open:
		_finder_open = false
		finder_popover.visible = false
	_layout()
	if _popover_open:
		var ty: float = mode_popover.position.y
		mode_popover.position.y = ty + 8.0
		mode_popover.modulate.a = 0.0
		var tw := mode_popover.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(mode_popover, "position:y", ty, 0.13)
		tw.tween_property(mode_popover, "modulate:a", 1.0, 0.12)


func select_map_mode(mode_id: String, force: bool = true) -> void:
	if not force and mode_locked:
		return
	if main_ref != null and main_ref.has_method("set_layer"):
		main_ref.set_layer(mode_id)
	refresh()


func toggle_lock() -> void:
	mode_locked = not mode_locked
	refresh()


func is_any_popover_open() -> bool:
	return (_popover_open and mode_popover != null and mode_popover.visible) or (_finder_open and finder_popover != null and finder_popover.visible)


func contains_popover_point(pt: Vector2) -> bool:
	if _popover_open and mode_popover != null and mode_popover.visible and mode_popover.get_global_rect().has_point(pt):
		return true
	if _finder_open and finder_popover != null and finder_popover.visible and finder_popover.get_global_rect().has_point(pt):
		return true
	for b in [mode_toggle_btn, finder_btn]:
		if b != null and is_instance_valid(b) and b.visible and b.get_global_rect().has_point(pt):
			return true
	return false


func close_popovers() -> void:
	_popover_open = false
	_finder_open = false
	if mode_popover != null:
		mode_popover.visible = false
	if finder_popover != null:
		finder_popover.visible = false


func handle_escape() -> bool:
	if _popover_open or _finder_open:
		_popover_open = false
		_finder_open = false
		mode_popover.visible = false
		finder_popover.visible = false
		return true
	return false


func _populate_finder(query: String) -> void:
	for ch in finder_results.get_children():
		ch.queue_free()
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var q: String = query.strip_edges().to_lower()
	var shown: int = 0
	# Countries first
	for cid_v in sim.countries.keys():
		var cid: String = str(cid_v)
		var cname: String = sim.country_name(cid)
		if q != "" and not cname.to_lower().contains(q) and not cid.to_lower().contains(q):
			continue
		var btn := Button.new()
		btn.text = "⚑ %s (%s)" % [cname, cid]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.theme_type_variation = "GhostButton"
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		var cap_c: String = cid
		btn.pressed.connect(func():
			if main_ref.atlas != null:
				main_ref.atlas.focus_country(cap_c)
			_finder_open = false
			finder_popover.visible = false
		)
		finder_results.add_child(btn)
		shown += 1
		if shown >= 12:
			break
	# Regions
	if shown < 20:
		for rid_v in sim.regions_meta.keys():
			var rid: String = str(rid_v)
			var rname: String = str(sim.regions_meta[rid].get("name", rid))
			if q != "" and not rname.to_lower().contains(q):
				continue
			var rbtn := Button.new()
			rbtn.text = "◎ %s" % rname
			rbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			rbtn.theme_type_variation = "GhostButton"
			rbtn.add_theme_font_size_override("font_size", 11)
			rbtn.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
			var cap_r: String = rid
			rbtn.pressed.connect(func():
				if main_ref.atlas != null:
					main_ref.atlas.smooth_focus_region(cap_r)
				_finder_open = false
				finder_popover.visible = false
			)
			finder_results.add_child(rbtn)
			shown += 1
			if shown >= 22:
				break


func get_mode_bar_width() -> float:
	mode_bar.reset_size()
	return maxf(290.0, mode_bar.get_combined_minimum_size().x)


func refresh(force: bool = false) -> void:
	if main_ref == null or main_ref.atlas == null:
		return
	var hide_for_full_drawer: bool = (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open() and ui_root.drawer_host.current_tier in [2, 3])
	visible = bool(main_ref.campaign_started) and str(main_ref.modal) != "country_select" and not hide_for_full_drawer
	if not visible:
		_popover_open = false
		_finder_open = false
		mode_popover.visible = false
		finder_popover.visible = false
		_last_hub_sig = ""
		return
	var cur_layer: String = str(main_ref.atlas.layer)
	var vpsz: Vector2 = get_viewport_rect().size
	var outliner_vis: bool = (ui_root != null and ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.panel.visible)
	var ticker_vis: bool = (ui_root != null and ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.ticker_panel.visible)
	var h_sig: String = "%s|%s|%s|%s|%s|%s|%.0fx%.0f" % [
		cur_layer, str(mode_locked),
		str(_popover_open), str(_finder_open), str(outliner_vis), str(ticker_vis), vpsz.x, vpsz.y
	]
	if not force and h_sig == _last_hub_sig:
		return
	_last_hub_sig = h_sig
	for k_v in _mode_buttons.keys():
		var k: String = str(k_v)
		var is_q: bool = k.ends_with("_quick")
		var mid: String = k.replace("_quick", "")
		var is_act: bool = (mid == cur_layer)
		var b: Button = _mode_buttons[k]
		if is_q:
			b.theme_type_variation = "CompactPillActive" if is_act else "CompactPillButton"
			b.remove_theme_stylebox_override("normal")
		else:
			b.theme_type_variation = "ActiveButton" if is_act else "Button"
			if vtheme != null:
				b.add_theme_stylebox_override("normal", vtheme.tab_textured_style(is_act))
		b.add_theme_color_override("font_color", Color("#fff6d4") if is_act else Vic3Theme.TEXT_BODY)

	lock_btn.text = "已锁" if mode_locked else "解锁"
	lock_btn.theme_type_variation = "CompactPillActive" if mode_locked else "CompactPillButton"
	_layout()


func _layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1600.0, 1000.0)
	var dock_r: Rect2 = lens_dock_ref.get_dock_global_rect() if (lens_dock_ref != null and lens_dock_ref.has_method("get_dock_global_rect")) else Rect2((vp.x - 320.0) * 0.5, vp.y - 64.0, 320.0, 64.0)
	var base_y: float = dock_r.end.y

	# Left flank: Location Finder
	finder_btn.position = Vector2(maxf(62.0, dock_r.position.x - 54.0), base_y - 48.0)
	if finder_popover.visible:
		var find_top_y: float = minf(finder_btn.position.y, dock_r.position.y)
		finder_popover.position = Vector2(maxf(62.0, finder_btn.position.x - 40.0), find_top_y - finder_popover.size.y - 8.0)

	# Right flank: Independent Map Mode Hub (clamped strictly left of ChronicleTicker)
	mode_bar.reset_size()
	var mb_w: float = mode_bar.get_combined_minimum_size().x
	var mb_h: float = mode_bar.get_combined_minimum_size().y
	var ticker_vis: bool = (ui_root != null and ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.ticker_panel.visible)
	var ticker_wall: float = (vp.x - 298.0) if ticker_vis else (vp.x - 8.0)
	var mb_x: float = minf(dock_r.end.x + 8.0, ticker_wall - mb_w)
	mb_x = maxf(dock_r.end.x + 4.0, mb_x)
	mode_bar.position = Vector2(mb_x, base_y - mb_h)
	mode_bar.size = Vector2(mb_w, mb_h)
	if mode_popover.visible:
		mode_popover.reset_size()
		var mp_w: float = mode_popover.get_combined_minimum_size().x
		var mp_h: float = mode_popover.get_combined_minimum_size().y
		var outliner_vis: bool = (ui_root != null and ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.panel.visible)
		var outliner_wall: float = (vp.x - 298.0) if outliner_vis else (vp.x - 8.0)
		var pop_top_y: float = minf(mode_bar.position.y, dock_r.position.y)
		mode_popover.position = Vector2(clampf(mb_x, 62.0, maxf(62.0, outliner_wall - mp_w)), pop_top_y - mp_h - 8.0)

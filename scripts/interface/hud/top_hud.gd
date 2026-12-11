extends Control
## Authentic Victoria 3 Top HUD (strictly calibrated to v3_ref_chrome_lens_outliner.jpg):
## - Top-Left Two-Row Bar: Flag + Circular Rank Badge | Row 1 (Bureaucracy/Authority/Influence/Convoys/Treasury) | Row 2 (GDP/Lit/SoL/Pop/Radicals/Loyalists/Infamy)
## - Single Circular Current-Situation Alert Medallion right beside Top-Left Bar (with 1-click jump popover)
## - Top-Right Clockwork (Date + Pause/Play + 5-Speed Roman I-V + Observer AI + Help/Menu)
## - Under-Clock Construction Capacity Capsule (click opens Construction Queue)
## Every metric binds directly to Phase 1 TooltipBinder for deep causal formula breakdowns.

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const FlagBadge = preload("res://scripts/interface/hud/flag_badge.gd")

const ROMAN := ["I", "II", "III", "IV", "V"]

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay
var _last_hud_sig: String = ""

# Top-Left Bar widgets
var left_bar: V3Ornaments.ShapedSlabContainer
var flag_btn: Button
var flag_badge: FlagBadge
var rank_lbl: Label
var val_bureau: Label
var val_auth: Label
var val_infl: Label
var val_convoy: Label
var val_innov: Label
var val_balance: Label
var treasury_bar: V3Ornaments.MetallicReserveBar
var val_gdp: Label
var val_lit: Label
var val_sol: Label
var val_pop: Label
var val_rad: Label
var val_loy: Label
var val_infamy: Label

# Alert Medallion + Popover
var alert_btn: Button
var alert_badge_lbl: Label
var alert_popover: PanelContainer
var alert_list_box: VBoxContainer
var _alerts_open: bool = false
var _last_alerts: Array = []

# Top-Right Clockwork + Construction Capsule
var right_bar: V3Ornaments.ShapedSlabContainer
var date_lbl: Label
var weekday_lbl: Label
var week_day_bar: ProgressBar
var clock_dial: V3Ornaments.ClockworkSpeedDial
var pause_btn: Button
var speed_btns: Array[Button] = []
var obs_btn: Button
var construction_capsule: V3Ornaments.ShapedSlabContainer
var cp_prog_bar: ProgressBar
var _alerts_sig := ""
var _toast_lbl: Label
var _banner_pill: PanelContainer
var _banner_lbl: Label
var pause_banner: V3Ornaments.PauseMedallionBanner
var cp_val_lbl: Label
var cp_queue_lbl: Label

# Week-over-week trend tracking for HUD metric coloring & micro-arrows
var _prev_hud_week: int = -1
var _prev_gdp: float = -1.0
var _prev_sol: float = -1.0
var _prev_rad: float = -1.0
var _prev_loy: float = -1.0
var _trend_gdp: int = 0
var _trend_sol: int = 0
var _trend_rad: int = 0
var _trend_loy: int = 0


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	name = "TopHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme
	_build_top_left()
	_build_alert_medallion()
	_build_top_right()
	_build_pause_banner()


func _build_top_left() -> void:
	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	left_bar = V3Ornaments.ShapedSlabContainer.new(0.0, 0.0, 0.0, 18.0, damask)
	left_bar.name = "TopLeftBar"
	left_bar.add_theme_constant_override("margin_left", 8)
	left_bar.add_theme_constant_override("margin_right", 16)
	left_bar.add_theme_constant_override("margin_top", 4)
	left_bar.add_theme_constant_override("margin_bottom", 5)
	left_bar.position = Vector2(0.0, 0.0)
	add_child(left_bar)
	if ui_root != null:
		ui_root.register_blocker(left_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	left_bar.add_child(hbox)

	# Flag + Circular Brass/Burgundy Rank Shield
	var flag_holder := Control.new()
	flag_holder.custom_minimum_size = Vector2(74.0, 48.0)
	hbox.add_child(flag_holder)

	flag_btn = Button.new()
	flag_btn.flat = true
	flag_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flag_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	flag_btn.pressed.connect(func():
		if ui_root != null:
			ui_root.play_sfx("click")
		if main_ref != null and main_ref.sim != null:
			main_ref.open_country_modal(main_ref.sim.player)
	)
	UIFeedback.bind_tactile(flag_btn, null, "", 1.04, 0.96)
	TooltipBinder.bind_metric(flag_btn, overlay, "prestige")
	flag_holder.add_child(flag_btn)

	flag_badge = FlagBadge.new("USA", Vector2(60.0, 40.0), true)
	flag_badge.position = Vector2(9.0, 3.0)
	flag_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag_holder.add_child(flag_badge)

	var rank_pill := PanelContainer.new()
	if vtheme != null:
		rank_pill.add_theme_stylebox_override("panel", vtheme.tex_box("round_button_wood", 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, Color(1.38, 0.56, 0.54, 1.0), true))
	else:
		rank_pill.add_theme_stylebox_override("panel", Vic3Theme.round_button_style(Vic3Theme.BURGUNDY_HEADER, Vic3Theme.BRASS_BRIGHT, 1))
	rank_pill.position = Vector2(1.0, 25.0)
	rank_pill.custom_minimum_size = Vector2(23.0, 23.0)
	rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag_holder.add_child(rank_pill)

	rank_lbl = Label.new()
	rank_lbl.text = "1"
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	rank_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	rank_lbl.add_theme_constant_override("shadow_offset_y", 1)
	rank_lbl.add_theme_font_size_override("font_size", 11)
	if vtheme != null:
		rank_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	rank_pill.add_child(rank_lbl)

	# Right side: Two cleanly grouped rows within 58px height budget
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(rows)

	# Row 1: Governance Capacities | Innovation | Treasury & Weekly Net Balance
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(row1)

	val_bureau = _add_metric_chip(row1, "scroll", "+0", Vic3Theme.TEXT_TITLE, "tip:bureaucracy", 14, func():
		if main_ref != null:
			main_ref.switch_tab("construction")
	)
	val_auth = _add_metric_chip(row1, "crown", "+0", Vic3Theme.BLUE, "tip:authority", 14, func():
		if main_ref != null:
			main_ref.politics_view = "laws"
			main_ref.switch_tab("politics")
	)
	val_infl = _add_metric_chip(row1, "diplomacy", "+0", Vic3Theme.GREEN, "tip:influence", 14, func():
		if main_ref != null:
			main_ref.switch_tab("diplomacy")
	)
	val_convoy = _add_metric_chip(row1, "ship", "+0", Vic3Theme.BLUE, "tip:convoys", 14, func():
		if main_ref != null:
			main_ref.market_view = "partners"
			main_ref.switch_tab("market")
	)
	val_innov = _add_metric_chip(row1, "book", "+0", Vic3Theme.BLUE, "tip:innovation", 14, func():
		if main_ref != null:
			main_ref.switch_tab("technology")
	)

	row1.add_child(Vic3Theme.make_vsep(18.0))

	# Treasury clickable chip (auto-measured width prevents overlap!)
	var treas_v := VBoxContainer.new()
	treas_v.add_theme_constant_override("separation", 2)
	treas_v.alignment = BoxContainer.ALIGNMENT_CENTER
	treas_v.custom_minimum_size = Vector2(98.0, 0.0)
	treas_v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	val_balance = Label.new()
	val_balance.text = "£ +0"
	val_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_balance.add_theme_font_size_override("font_size", 14)
	val_balance.add_theme_color_override("font_color", Vic3Theme.GREEN)
	if vtheme != null:
		val_balance.add_theme_font_override("font", vtheme.font("numbers"))
	val_balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	treas_v.add_child(val_balance)

	treasury_bar = V3Ornaments.MetallicReserveBar.new()
	treas_v.add_child(treasury_bar)

	var treas_chip := _wrap_clickable_chip(treas_v, "tip:treasury", func():
		if main_ref != null:
			main_ref.market_view = "budget"
			main_ref.switch_tab("market")
	)
	row1.add_child(treas_chip)

	# Row 2: Grouped Macro Economy | Society & Demographics | Political Stability
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(row2)

	# Group A: Economy
	val_gdp = _add_metric_chip(row2, "coin", "£0", Vic3Theme.BRASS_BRIGHT, "tip:gdp", 12, func():
		if main_ref != null:
			main_ref.market_view = "budget"
			main_ref.switch_tab("market")
	)

	row2.add_child(Vic3Theme.make_vsep(14.0))

	# Group B: Society
	val_lit = _add_metric_chip(row2, "book", "0%", Vic3Theme.TEXT_BODY, "tip:lit", 12, func():
		if main_ref != null:
			main_ref.switch_tab("population")
	)
	val_sol = _add_metric_chip(row2, "scales", "10.0", Vic3Theme.TEXT_BODY, "tip:sol", 12, func():
		if main_ref != null:
			main_ref.switch_tab("population")
	)
	val_pop = _add_metric_chip(row2, "people", "0M", Vic3Theme.TEXT_BODY, "tip:pop", 12, func():
		if main_ref != null:
			main_ref.switch_tab("population")
	)

	row2.add_child(Vic3Theme.make_vsep(14.0))

	# Group C: Stability & Infamy
	val_rad = _add_metric_chip(row2, "warning", "0K", Vic3Theme.RED, "tip:radicals", 12, func():
		if main_ref != null:
			main_ref.politics_view = "movements"
			main_ref.switch_tab("politics")
	)
	val_loy = _add_metric_chip(row2, "laurel", "0K", Vic3Theme.GREEN, "tip:loyalists", 12, func():
		if main_ref != null:
			main_ref.politics_view = "coalition"
			main_ref.switch_tab("politics")
	)
	val_infamy = _add_metric_chip(row2, "sword", "0", Vic3Theme.AMBER, "tip:infamy", 12, func():
		if main_ref != null:
			main_ref.switch_tab("diplomacy")
	)


func _wrap_clickable_chip(inner: Control, tip_key: String, on_click: Callable) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.mouse_filter = Control.MOUSE_FILTER_STOP
	pnl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb_idle := Vic3Theme.flat_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 4, 4, 1)
	var sb_hov := Vic3Theme.flat_box(Vic3Theme.CHIP_HOVER, Vic3Theme.BRASS_DIM, 1, 4, 4, 1)
	pnl.add_theme_stylebox_override("panel", sb_idle)
	pnl.mouse_entered.connect(func(): pnl.add_theme_stylebox_override("panel", sb_hov))
	pnl.mouse_exited.connect(func(): pnl.add_theme_stylebox_override("panel", sb_idle))
	pnl.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if ui_root != null:
				ui_root.play_sfx("click")
			if on_click.is_valid():
				on_click.call()
			pnl.accept_event()
	)
	pnl.add_child(inner)
	if tip_key != "":
		TooltipBinder.bind(pnl, overlay, tip_key)
	return pnl


func _add_metric_chip(parent: HBoxContainer, icon_k: String, init_txt: String, col: Color, tip_key: String, fsize: int, on_click: Callable = Callable()) -> Label:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if vtheme != null and vtheme.icon_texture(icon_k) != null:
		hb.add_child(Vic3Theme.make_tinted_icon(vtheme, icon_k, 16.0 if fsize >= 13 else 13.0))

	var lbl := Label.new()
	lbl.text = init_txt
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_font_size_override("font_size", fsize)
	if vtheme != null:
		lbl.add_theme_font_override("font", vtheme.font("numbers"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	if on_click.is_valid():
		parent.add_child(_wrap_clickable_chip(hb, tip_key, on_click))
	else:
		hb.mouse_filter = Control.MOUSE_FILTER_PASS
		if tip_key != "":
			TooltipBinder.bind(hb, overlay, tip_key)
		parent.add_child(hb)
	return lbl


func _build_alert_medallion() -> void:
	alert_btn = Button.new()
	alert_btn.name = "AlertMedallion"
	alert_btn.text = ""
	alert_btn.custom_minimum_size = Vector2(46.0, 46.0)
	if vtheme != null:
		alert_btn.add_theme_stylebox_override("normal", vtheme.tex_box("round_button_wood_hover", 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, Color(1.22, 0.96, 0.56, 1.0), true))
		alert_btn.add_theme_stylebox_override("hover", vtheme.tex_box("round_button_wood_hover", 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, Color(1.36, 1.08, 0.66, 1.0), true))
	else:
		alert_btn.add_theme_stylebox_override("normal", Vic3Theme.round_button_style(Color("#6b4c1f"), Vic3Theme.BRASS_BRIGHT, 2))
	alert_btn.visible = false
	alert_btn.pressed.connect(func():
		_alerts_open = not _alerts_open
		alert_popover.visible = _alerts_open and not _last_alerts.is_empty()
		_layout_top_bars()
	)
	TooltipBinder.bind_custom(alert_btn, overlay, "当前局势告警", "点击展开所有待处理国家事务与危机提示。", "一键直达处理面板")
	UIFeedback.bind_tactile(alert_btn, ui_root.feedback if ui_root != null else null, "click", 1.07, 0.93)
	add_child(alert_btn)
	if ui_root != null:
		ui_root.register_blocker(alert_btn)

	var a_hb := HBoxContainer.new()
	a_hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	a_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	a_hb.add_theme_constant_override("separation", 2)
	a_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alert_btn.add_child(a_hb)

	if vtheme != null and vtheme.icon_texture("alert") != null:
		a_hb.add_child(Vic3Theme.make_tinted_icon(vtheme, "alert", 15.0, Color("#fff3be")))

	alert_badge_lbl = Label.new()
	alert_badge_lbl.text = "0"
	alert_badge_lbl.add_theme_color_override("font_color", Color("#fff7dc"))
	alert_badge_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	alert_badge_lbl.add_theme_constant_override("shadow_offset_y", 1)
	alert_badge_lbl.add_theme_font_size_override("font_size", 13)
	if vtheme != null:
		alert_badge_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	alert_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	a_hb.add_child(alert_badge_lbl)

	alert_popover = PanelContainer.new()
	alert_popover.name = "AlertPopover"
	alert_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	alert_popover.add_theme_stylebox_override("panel", vtheme.tooltip_style(true) if vtheme != null else Vic3Theme.tooltip_card_style(true))
	alert_popover.custom_minimum_size = Vector2(310.0, 0.0)
	alert_popover.visible = false
	add_child(alert_popover)
	if ui_root != null:
		ui_root.register_blocker(alert_popover)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	alert_popover.add_child(v)

	var h := Label.new()
	h.text = "当前待办与告警"
	h.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	if vtheme != null:
		h.add_theme_font_override("font", vtheme.font("display"))
	h.add_theme_font_size_override("font_size", 13)
	v.add_child(h)
	v.add_child(HSeparator.new())

	alert_list_box = VBoxContainer.new()
	alert_list_box.add_theme_constant_override("separation", 3)
	v.add_child(alert_list_box)


func _build_top_right() -> void:
	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	right_bar = V3Ornaments.ShapedSlabContainer.new(0.0, 0.0, 18.0, 0.0, damask)
	right_bar.name = "TopRightClock"
	right_bar.add_theme_constant_override("margin_left", 16)
	right_bar.add_theme_constant_override("margin_right", 10)
	right_bar.add_theme_constant_override("margin_top", 5)
	right_bar.add_theme_constant_override("margin_bottom", 6)
	add_child(right_bar)
	if ui_root != null:
		ui_root.register_blocker(right_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 9)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	right_bar.add_child(hb)

	# Date + Weekday
	var date_col := VBoxContainer.new()
	date_col.add_theme_constant_override("separation", 0)
	date_col.custom_minimum_size = Vector2(106.0, 0.0)
	hb.add_child(date_col)

	date_lbl = Label.new()
	date_lbl.text = "1836年1月1日"
	date_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	date_lbl.add_theme_font_size_override("font_size", 14)
	if vtheme != null:
		date_lbl.add_theme_font_override("font", vtheme.font("display"))
	date_col.add_child(date_lbl)

	weekday_lbl = Label.new()
	weekday_lbl.text = "已暂停"
	weekday_lbl.add_theme_color_override("font_color", Vic3Theme.AMBER)
	weekday_lbl.add_theme_font_size_override("font_size", 10)
	date_col.add_child(weekday_lbl)

	week_day_bar = ProgressBar.new()
	week_day_bar.min_value = 0.0
	week_day_bar.max_value = 7.0
	week_day_bar.value = 1.0
	week_day_bar.show_percentage = false
	week_day_bar.custom_minimum_size = Vector2(102.0, 3.5)
	week_day_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	week_day_bar.add_theme_stylebox_override("background", Vic3Theme.flat_box(Color(0.05, 0.08, 0.09, 0.9), Color(0, 0, 0, 0), 0, 1, 0, 0))
	week_day_bar.add_theme_stylebox_override("fill", Vic3Theme.flat_box(Vic3Theme.BRASS_BRIGHT, Color(0, 0, 0, 0), 0, 1, 0, 0))
	date_col.add_child(week_day_bar)

	# Victoria 3 Clockwork Pause/Play Medallion + 5 Stepped Luminous Speed Bars
	clock_dial = V3Ornaments.ClockworkSpeedDial.new(vtheme)
	hb.add_child(clock_dial)
	pause_btn = clock_dial.pause_btn
	speed_btns = clock_dial.speed_btns
	if ui_root != null:
		ui_root.register_action_button(pause_btn, "toggle_pause", [], "tip:pause")
		for i in range(speed_btns.size()):
			ui_root.register_action_button(speed_btns[i], "set_speed", [i + 1], "tip:speed")

	# Observer AI compact toggle
	obs_btn = Button.new()
	obs_btn.text = "亲政"
	obs_btn.custom_minimum_size = Vector2(54.0, 28.0)
	obs_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	obs_btn.add_theme_font_size_override("font_size", 11)
	if ui_root != null:
		ui_root.register_action_button(obs_btn, "toggle_observer_mode", [], "")
	TooltipBinder.bind_custom(obs_btn, overlay, "观战模式 / AI 托管", "开启后本国由 AI 自动经营经济、立法与外交；随时可点击关闭恢复亲政。", "点击切换")
	hb.add_child(obs_btn)

	# Menu icon medallion button
	var menu_btn := Button.new()
	menu_btn.name = "SettingsMenuBtn"
	menu_btn.text = "" if (vtheme != null and vtheme.icon_texture("gear") != null) else "≡"
	menu_btn.theme_type_variation = "RoundNavButton"
	menu_btn.custom_minimum_size = Vector2(32.0, 32.0)
	menu_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	menu_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if vtheme != null and vtheme.icon_texture("gear") != null:
		var g_center := CenterContainer.new()
		g_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		g_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		menu_btn.add_child(g_center)
		var g_ic: TextureRect = Vic3Theme.make_tinted_icon(vtheme, "gear", 16.0)
		g_ic.name = "SettingsGearIcon"
		g_center.add_child(g_ic)
	if ui_root != null:
		ui_root.register_action_button(menu_btn, "open_modal", ["menu"], "")
	UIFeedback.bind_tactile(menu_btn, ui_root.feedback if ui_root != null else null, "click", 1.07, 0.93)
	TooltipBinder.bind_custom(menu_btn, overlay, "游戏菜单", "保存/读取存档、更换国家、音效设置或查看快捷键（Esc）。")
	hb.add_child(menu_btn)

	# Under-Clock V3 Construction Capacity Capsule (sculpted beveled brass slab!)
	construction_capsule = V3Ornaments.ShapedSlabContainer.new(0.0, 0.0, 12.0, 0.0, damask)
	construction_capsule.name = "ConstructionCapsule"
	construction_capsule.add_theme_constant_override("margin_left", 14)
	construction_capsule.add_theme_constant_override("margin_right", 10)
	construction_capsule.add_theme_constant_override("margin_top", 3)
	construction_capsule.add_theme_constant_override("margin_bottom", 3)
	TooltipBinder.bind_metric(construction_capsule, overlay, "construction")
	add_child(construction_capsule)
	if ui_root != null:
		ui_root.register_blocker(construction_capsule)

	var c_btn := Button.new()
	c_btn.theme_type_variation = "GhostButton"
	c_btn.custom_minimum_size = Vector2(214.0, 26.0)
	if ui_root != null:
		ui_root.register_action_button(c_btn, "switch_tab", ["construction"], "tip:construction")
	construction_capsule.add_child(c_btn)

	var c_v := VBoxContainer.new()
	c_v.add_theme_constant_override("separation", 2)
	c_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_btn.add_child(c_v)

	var c_hb := HBoxContainer.new()
	c_hb.add_theme_constant_override("separation", 8)
	c_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	c_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_v.add_child(c_hb)

	if vtheme != null and vtheme.icon_texture("factory") != null:
		c_hb.add_child(Vic3Theme.make_tinted_icon(vtheme, "factory", 14.0))

	cp_val_lbl = Label.new()
	cp_val_lbl.text = "建造 10"
	cp_val_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	cp_val_lbl.add_theme_font_size_override("font_size", 11)
	if vtheme != null:
		cp_val_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	cp_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_hb.add_child(cp_val_lbl)

	cp_queue_lbl = Label.new()
	cp_queue_lbl.text = "队列 0"
	cp_queue_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
	cp_queue_lbl.add_theme_font_size_override("font_size", 11)
	cp_queue_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_hb.add_child(cp_queue_lbl)

	cp_prog_bar = ProgressBar.new()
	cp_prog_bar.min_value = 0.0
	cp_prog_bar.max_value = 100.0
	cp_prog_bar.value = 0.0
	cp_prog_bar.show_percentage = false
	cp_prog_bar.custom_minimum_size = Vector2(180.0, 3.0)
	cp_prog_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cp_prog_bar.add_theme_stylebox_override("background", Vic3Theme.flat_box(Color(0.05, 0.08, 0.09, 0.9), Color(0, 0, 0, 0), 0, 1, 0, 0))
	cp_prog_bar.add_theme_stylebox_override("fill", Vic3Theme.flat_box(Vic3Theme.GREEN, Color(0, 0, 0, 0), 0, 1, 0, 0))
	c_v.add_child(cp_prog_bar)

	# Fallback toast hidden when UIFeedback toast stack is mounted; polished migration banner pill
	_toast_lbl = Label.new()
	_toast_lbl.name = "NativeToast"
	_toast_lbl.visible = false
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_lbl)

	var b_center := CenterContainer.new()
	b_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	b_center.offset_top = 74.0
	b_center.offset_bottom = 110.0
	add_child(b_center)

	_banner_pill = PanelContainer.new()
	_banner_pill.name = "NativeMigrationBanner"
	_banner_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_pill.visible = false
	_banner_pill.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.14, 0.18, 0.92), Vic3Theme.ENTITY_CYAN, 1, 14, 14, 4))
	b_center.add_child(_banner_pill)

	_banner_lbl = Label.new()
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.add_theme_font_size_override("font_size", 12)
	_banner_lbl.add_theme_color_override("font_color", Color("#d8f0ff"))
	_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_pill.add_child(_banner_lbl)


func _build_pause_banner() -> void:
	pause_banner = V3Ornaments.PauseMedallionBanner.new(vtheme)
	pause_banner.visible = false
	add_child(pause_banner)
	if ui_root != null:
		ui_root.register_blocker(pause_banner)
		ui_root.register_action_button(pause_banner, "toggle_pause", [], "")
	TooltipBinder.bind_custom(pause_banner, overlay, "游戏已暂停", "时间已暂停流逝；点击此徽章或按空格键可立即恢复运行。", "点击继续")


func refresh_date_only() -> void:
	if main_ref == null or main_ref.sim == null or not visible:
		return
	var sim = main_ref.sim
	if date_lbl != null:
		date_lbl.text = sim.date_text() if sim.has_method("date_text") else ("第 %d 周" % int(sim.week))
	if week_day_bar != null:
		var diw: float = float(sim.day_in_week()) if sim.has_method("day_in_week") else float(posmod(int(sim.day), 7))
		week_day_bar.value = diw + 1.0


func refresh(force: bool = false) -> void:
	# 旧版单行 toast 让位给 UIFeedback 多卡片栈；仅在无 feedback 时兜底显示。
	if _toast_lbl != null:
		var use_fb: bool = (ui_root != null and ui_root.get("feedback") != null)
		var t_t: float = float(main_ref.toast_time) if main_ref.get("toast_time") != null else 0.0
		var t_s: String = str(main_ref.toast) if main_ref.get("toast") != null else ""
		var show_t: bool = (not use_fb) and t_t > 0.0 and t_s != ""
		_toast_lbl.visible = show_t
		if show_t:
			_toast_lbl.text = t_s
			_toast_lbl.modulate.a = clampf(t_t / 0.35, 0.0, 1.0) if t_t < 0.35 else 1.0
	if _banner_lbl != null and _banner_pill != null:
		var mb_t: float = float(main_ref.get("migration_banner_time")) if main_ref.get("migration_banner_time") != null else 0.0
		var mb: Dictionary = main_ref.get("migration_banner") if main_ref.get("migration_banner") is Dictionary else {}
		var mb_txt: String = str(mb.get("text", "")) if mb.has("text") else str(mb.get("title", ""))
		var show_b: bool = mb_t > 0.0 and mb_txt != ""
		_banner_pill.visible = show_b
		if show_b:
			_banner_lbl.text = "⚓ " + mb_txt
	if main_ref == null or main_ref.sim == null:
		return
	visible = bool(main_ref.campaign_started) and str(main_ref.modal) != "country_select"
	if not visible:
		_last_hud_sig = ""
		return
	var sim = main_ref.sim
	var drawer_tier: int = int(ui_root.drawer_host.current_tier) if (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open()) else -1
	var vpsz: Vector2 = get_viewport_rect().size
	var modal_name: String = str(main_ref.modal) if main_ref.get("modal") != null else ""
	var hud_sig: String = "%d|%d|%d|%s|%s|%s|%s|%d|%s|%d|%d|%s|%s|%.0f|%.0f|%s|%s|%.0fx%.0f" % [
		int(sim.day), int(sim.week), int(sim.world_state_rev), str(sim.player),
		str(bool(main_ref.paused)), str(int(main_ref.sim_speed)), modal_name,
		int(bool(main_ref.observer_mode)), str(drawer_tier),
		sim.queue.size(), int(bool(sim.gov_construction_paused)),
		str(sim.research), str(sim.bureaucracy_upkeep),
		float(sim.treasury), float(sim.balance),
		str(sim.active_event.is_empty()), str(sim.conflict.state.is_empty()),
		vpsz.x, vpsz.y
	]
	if not force and hud_sig == _last_hud_sig:
		return
	_last_hud_sig = hud_sig

	var cur_wk: int = int(sim.week)
	if _prev_hud_week < 0:
		_prev_gdp = float(sim.gdp)
		_prev_sol = float(sim.sol)
		_prev_rad = float(sim.radicals)
		_prev_loy = float(sim.loyalists)
		_prev_hud_week = cur_wk
	elif cur_wk != _prev_hud_week:
		_trend_gdp = 1 if float(sim.gdp) > _prev_gdp * 1.001 else (-1 if float(sim.gdp) < _prev_gdp * 0.999 else 0)
		_trend_sol = 1 if float(sim.sol) > _prev_sol + 0.04 else (-1 if float(sim.sol) < _prev_sol - 0.04 else 0)
		_trend_rad = 1 if float(sim.radicals) > _prev_rad + 500.0 else (-1 if float(sim.radicals) < _prev_rad - 500.0 else 0)
		_trend_loy = 1 if float(sim.loyalists) > _prev_loy + 500.0 else (-1 if float(sim.loyalists) < _prev_loy - 500.0 else 0)
		_prev_gdp = float(sim.gdp)
		_prev_sol = float(sim.sol)
		_prev_rad = float(sim.radicals)
		_prev_loy = float(sim.loyalists)
		_prev_hud_week = cur_wk

	# Flag + Rank
	var cmeta: Dictionary = sim.countries.get(sim.player, {})
	flag_badge.set_country(sim.player, cmeta)
	var rk: Dictionary = sim.country_rank_info() if sim.has_method("country_rank_info") else {}
	rank_lbl.text = str(int(rk.get("rank", 1)))

	# Row 1 capacities
	var net_b: int = int(round(float(sim.bureaucracy) - float(sim.bureaucracy_upkeep)))
	val_bureau.text = "%+d" % net_b
	val_bureau.add_theme_color_override("font_color", Vic3Theme.GREEN if net_b >= 0 else Vic3Theme.RED)

	val_auth.text = "%d" % int(round(float(sim.authority)))
	var net_inf: int = int(round(float(sim.influence_net))) if sim.get("influence_net") != null else int(round(float(sim.influence)))
	val_infl.text = "%+d" % net_inf
	val_infl.add_theme_color_override("font_color", Vic3Theme.GREEN if net_inf >= 0 else Vic3Theme.RED)

	var net_c: int = int(round(float(sim.convoys) - float(sim.convoys_used)))
	val_convoy.text = "%+d" % net_c
	val_convoy.add_theme_color_override("font_color", Vic3Theme.GREEN if net_c >= 0 else Vic3Theme.RED)

	if val_innov != null:
		var w_res: float = float(sim.weekly_research_rate()) if sim.has_method("weekly_research_rate") else float(sim.innovation)
		val_innov.text = "+%.0f" % w_res
		val_innov.add_theme_color_override("font_color", Vic3Theme.AMBER if str(sim.research) == "" else Vic3Theme.BLUE)

	var bal: float = float(sim.balance)
	val_balance.text = Vic3Theme.money(bal, true)
	val_balance.add_theme_color_override("font_color", Vic3Theme.GREEN if bal >= 0.0 else Vic3Theme.RED)
	var cred: float = maxf(1.0, float(sim.credit_limit))
	var treas_ratio: float = clampf(float(sim.treasury) / cred, 0.0, 1.0) if float(sim.treasury) >= 0.0 else clampf(1.0 + float(sim.treasury) / cred, 0.0, 1.0)
	treasury_bar.set_ratio(treas_ratio, float(sim.treasury) < 0.0)

	# Row 2 national metrics with trend coloring & subtle delta arrows
	val_gdp.text = Vic3Theme.money(float(sim.gdp)) + ("▲" if _trend_gdp > 0 else ("▼" if _trend_gdp < 0 else ""))
	val_gdp.add_theme_color_override("font_color", Vic3Theme.GREEN if _trend_gdp > 0 else (Vic3Theme.RED if _trend_gdp < 0 else Vic3Theme.BRASS_BRIGHT))
	val_lit.text = "%.1f%%" % float(sim.literacy)
	var sol_v: float = float(sim.sol)
	val_sol.text = "%.1f" % sol_v + ("▲" if _trend_sol > 0 else ("▼" if _trend_sol < 0 else ""))
	val_sol.add_theme_color_override("font_color", Vic3Theme.GREEN if (_trend_sol > 0 or sol_v >= 15.0) else (Vic3Theme.RED if (_trend_sol < 0 or sol_v < 8.5) else Vic3Theme.TEXT_BODY))
	val_pop.text = Vic3Theme.pop_str(float(sim.population))
	val_rad.text = "%.0fK" % (float(sim.radicals) / 1000.0) + ("▲" if _trend_rad > 0 else ("▼" if _trend_rad < 0 else ""))
	val_rad.add_theme_color_override("font_color", Vic3Theme.GREEN if _trend_rad < 0 else Vic3Theme.RED)
	val_loy.text = "%.0fK" % (float(sim.loyalists) / 1000.0) + ("▲" if _trend_loy > 0 else ("▼" if _trend_loy < 0 else ""))
	val_loy.add_theme_color_override("font_color", Vic3Theme.AMBER if _trend_loy < 0 else Vic3Theme.GREEN)
	val_infamy.text = "%.0f" % float(sim.infamy)
	val_infamy.add_theme_color_override("font_color", Vic3Theme.RED if float(sim.infamy) >= 50.0 else (Vic3Theme.AMBER if float(sim.infamy) >= 25.0 else Vic3Theme.TEXT_MUTED))

	# Alerts
	_refresh_alerts(sim)

	# Clock & speed
	date_lbl.text = sim.date_text() if sim.has_method("date_text") else ("第 %d 周" % int(sim.week))
	var is_paused: bool = bool(main_ref.paused)
	weekday_lbl.text = "已暂停" if is_paused else ("运行中 · %d×" % int(main_ref.sim_speed))
	weekday_lbl.add_theme_color_override("font_color", Vic3Theme.AMBER if is_paused else Vic3Theme.GREEN)
	var cur_spd: int = int(main_ref.sim_speed)
	if clock_dial != null:
		clock_dial.sync_state(is_paused, cur_spd)
	if week_day_bar != null:
		var diw: float = float(sim.day_in_week()) if sim.has_method("day_in_week") else float(posmod(int(sim.day), 7))
		week_day_bar.value = diw + 1.0

	var obs_on: bool = bool(main_ref.observer_mode)
	obs_btn.text = "观战中" if obs_on else "亲政"
	obs_btn.theme_type_variation = "ActiveButton" if obs_on else "Button"

	# Construction Capsule (hidden during full-width Tier L / Treaty panels so header bar never collides)
	var hide_for_full_drawer: bool = (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open() and ui_root.drawer_host.current_tier in [2, 3])
	construction_capsule.visible = not hide_for_full_drawer
	if pause_banner != null:
		pause_banner.visible = is_paused and modal_name == ""
	var cp_tot: float = float(sim.construction_capacity()) if sim.has_method("construction_capacity") else 10.0
	var q_cnt: int = sim.queue.size()
	cp_val_lbl.text = "建造 %.0f · 池%s" % [cp_tot, Vic3Theme.money(float(sim.investment_pool))]
	cp_queue_lbl.text = ("暂停 · %d" % q_cnt) if bool(sim.gov_construction_paused) else ("在建 %d" % q_cnt)
	cp_queue_lbl.add_theme_color_override("font_color", Vic3Theme.AMBER if bool(sim.gov_construction_paused) else (Vic3Theme.GREEN if q_cnt > 0 else Vic3Theme.TEXT_MUTED))
	if cp_prog_bar != null:
		if q_cnt > 0 and sim.queue[0] is Dictionary:
			var q0: Dictionary = sim.queue[0]
			cp_prog_bar.value = clampf(float(q0.get("cp_done", 0.0)) / maxf(1.0, float(q0.get("cp_cost", 1.0))) * 100.0, 0.0, 100.0)
		else:
			cp_prog_bar.value = 0.0

	_layout_top_bars()


func _refresh_alerts(sim) -> void:
	var alerts: Array = []
	if str(sim.research) == "":
		alerts.append({"label": "未选定科研课题", "color": Vic3Theme.BLUE, "action": "switch_tab", "args": ["technology"]})
	if float(sim.bureaucracy) < float(sim.bureaucracy_upkeep):
		alerts.append({"label": "官僚容量赤字（正在损耗税收）", "color": Vic3Theme.RED, "action": "switch_tab", "args": ["construction"]})
	if float(sim.balance) < -5000.0 and float(sim.treasury) < 0.0:
		alerts.append({"label": "国库赤字与债务上升", "color": Vic3Theme.RED, "action": "set_market_view", "args": ["budget"]})
	if not sim.active_event.is_empty():
		alerts.append({"label": "待决国家事件", "color": Vic3Theme.BRASS_BRIGHT, "action": "open_modal", "args": ["event"]})
	if not sim.conflict.state.is_empty():
		alerts.append({"label": "进行中的外交博弈 / 战争", "color": Vic3Theme.RED, "action": "switch_tab", "args": ["military"]})
	# Check severe goods shortages (> +50% base price)
	var short_goods: Array[String] = []
	if sim.goods is Dictionary:
		for gid_v in sim.goods:
			var gid: String = str(gid_v)
			if not Data.GOODS.has(gid):
				continue
			var base_p: float = float(Data.GOODS[gid].get("base", 20.0))
			var gd: Dictionary = sim.goods[gid]
			if float(gd.get("demand", 0.0)) > 1.0 and float(gd.get("price", base_p)) >= base_p * 1.48:
				short_goods.append(str(Data.GOODS[gid].get("name", gid)))
	if not short_goods.is_empty():
		alerts.append({"label": "严重缺料: %s" % "、".join(short_goods.slice(0, 3)), "color": Vic3Theme.AMBER, "action": "switch_tab", "args": ["market"]})

	_last_alerts = alerts
	alert_btn.visible = not alerts.is_empty()
	if alert_badge_lbl != null:
		alert_badge_lbl.text = str(alerts.size())
	if alerts.is_empty():
		_alerts_open = false
		alert_popover.visible = false
		_alerts_sig = ""
		return

	# 签名门控：警报内容未变时跳过整表重建（refresh 每帧多次触发，重建会闪烁）。
	var sig: String = ",".join(alerts.map(func(a_v): return str(a_v.get("label", ""))))
	if sig == _alerts_sig:
		return
	_alerts_sig = sig

	for ch in alert_list_box.get_children():
		ch.queue_free()
	for a_v in alerts:
		var a: Dictionary = a_v
		var b := Button.new()
		b.text = "• " + str(a.get("label", ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.theme_type_variation = "GhostButton"
		b.add_theme_color_override("font_color", a.get("color", Vic3Theme.TEXT_TITLE))
		b.add_theme_font_size_override("font_size", 11)
		var act: String = str(a.get("action", ""))
		var args: Array = Array(a.get("args", []))
		b.pressed.connect(func():
			_alerts_open = false
			alert_popover.visible = false
			if act == "set_market_view" and main_ref != null:
				main_ref.market_view = str(args[0])
				main_ref.switch_tab("market")
			elif ui_root != null:
				ui_root.dispatch_action(act, args)
		)
		alert_list_box.add_child(b)


func is_alerts_open() -> bool:
	return _alerts_open and alert_popover != null and alert_popover.visible


func close_alerts() -> void:
	_alerts_open = false
	if alert_popover != null:
		alert_popover.visible = false


func contains_alert_point(pt: Vector2) -> bool:
	if alert_popover != null and alert_popover.visible and alert_popover.get_global_rect().has_point(pt):
		return true
	if alert_btn != null and alert_btn.visible and alert_btn.get_global_rect().has_point(pt):
		return true
	return false


func _layout_top_bars() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1600.0, 1000.0)
	left_bar.reset_size()
	left_bar.position = Vector2(0.0, 0.0)
	var lb_end: float = left_bar.position.x + left_bar.get_combined_minimum_size().x
	alert_btn.position = Vector2(lb_end + 8.0, 8.0)
	alert_popover.position = Vector2(lb_end + 8.0, 58.0)

	right_bar.reset_size()
	var rb_w: float = right_bar.get_combined_minimum_size().x
	var rb_h: float = right_bar.get_combined_minimum_size().y
	right_bar.position = Vector2(vp.x - rb_w, 0.0)

	construction_capsule.reset_size()
	var cc_w: float = construction_capsule.get_combined_minimum_size().x
	construction_capsule.position = Vector2(vp.x - cc_w - 6.0, rb_h - 1.0)

	if pause_banner != null:
		var pb_sz: Vector2 = pause_banner.custom_minimum_size
		pause_banner.size = pb_sz
		var drawer_open: bool = (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open())
		var drawer_tier: int = int(ui_root.drawer_host.current_tier) if drawer_open else -1
		var modal_name: String = str(main_ref.modal) if (main_ref != null and main_ref.get("modal") != null) else ""
		var is_paused_now: bool = bool(main_ref.paused) if main_ref != null else false
		var want_pause_vis: bool = is_paused_now and modal_name == ""
		var center_x: float = vp.x * 0.5
		var pb_y: float = clampf(vp.y * 0.145, 90.0, 146.0)
		if drawer_open and drawer_tier >= 2:
			# Wide/centered drawer open (Tech/Laws/Treaty/State Inspector): seat neatly in the top HUD center gap if wide enough
			var safe_l: float = (alert_btn.position.x + alert_btn.size.x + 8.0) if (alert_btn != null and alert_btn.visible) else (lb_end + 10.0)
			var safe_r: float = right_bar.position.x - 10.0
			if safe_r - safe_l >= pb_sz.x + 6.0:
				center_x = (safe_l + safe_r) * 0.5
				pb_y = 4.0
			else:
				want_pause_vis = false
		elif drawer_open and drawer_tier in [0, 1]:
			var mp: Control = ui_root.drawer_host.main_panel
			var left_edge: float = (mp.position.x + mp.size.x) if (mp != null and mp.visible and mp.size.x > 80.0) else 500.0
			if left_edge < vp.x - pb_sz.x - 40.0:
				center_x = left_edge + (vp.x - left_edge) * 0.5
		pause_banner.visible = want_pause_vis
		pause_banner.position = Vector2(roundf(center_x - pb_sz.x * 0.5), roundf(pb_y))

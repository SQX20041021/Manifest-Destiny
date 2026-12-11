extends Control
## Root game controller coordinating Simulation, MapPainter, HUD, Outliner, Tabs, and Modals.

const Data = preload("res://scripts/game_data.gd")
const Simulation = preload("res://scripts/simulation.gd")
const MapPainter = preload("res://scripts/map_painter.gd")
const MapCamera = preload("res://scripts/map/map_camera.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const FlagsScript = preload("res://scripts/ui/flags.gd")
const HUD = preload("res://scripts/ui/hud.gd")
const Outliner = preload("res://scripts/ui/outliner.gd")
const Modals = preload("res://scripts/ui/modals.gd")
const TooltipManager = preload("res://scripts/ui/tooltip_manager.gd")
const CursorManager = preload("res://scripts/ui/cursor_manager.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")
const TabEconomy = preload("res://scripts/ui/tabs/tab_economy.gd")
const TabSociety = preload("res://scripts/ui/tabs/tab_society.gd")
const TabProgress = preload("res://scripts/ui/tabs/tab_progress.gd")
const TabForeign = preload("res://scripts/ui/tabs/tab_foreign.gd")
const UIRootV2 = preload("res://scripts/interface/core/ui_root.gd")
const MainActionDispatcher = preload("res://scripts/main_action_dispatcher.gd")

class UICanvasLayer extends Control:
	var draw_cb: Callable

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if draw_cb.is_valid():
			draw_cb.call()


const NAV_ORDER := ["overview", "construction", "market", "population", "politics", "technology", "diplomacy", "military", "journal"]
# 五档倍速仪表盘：1x/2x/3x/4x/5x（与 SPEED_MULTIPLIERS 一致）
const SPEED_MULTIPLIERS := [1.0, 2.0, 3.0, 4.0, 5.0]
# 远景缩放阈值（与州界淡出阈值 3.05 对齐）：远景及洲际/国家视野下悬停/点选均以国家为单位，深入州级视图后才切入选州
const MACRO_COUNTRY_SELECT_ZOOM := 3.20

var sim = Simulation.new()
var atlas
var ui_theme: UITheme
var prim: UIPrimitives
var hud := HUD.new()
var outliner := Outliner.new()

var buttons: Array = []
var tab := "overview"
var paused: bool = true
var sim_speed: int = 1
var speed: int = 0
var elapsed: float = 0.0
var modal := ""
var modal_strait_id: String = ""
var campaign_started: bool = false
var opening_brief_dismissed: bool = false
var observer_mode: bool = false
var preview_country := "USA"
var tooltips
var cursors: CursorManager
var toast := ""
var toast_time: float = 0.0
var migration_banner: Dictionary = {}
var migration_banner_time: float = 0.0
var dragging := false
var focused_button: int = -1
var right_panel_open := true

var build_filter := "全部"
var tech_filter := "生产"
var tech_scroll_x: float = 0.0
var tech_scroll_y: float = 0.0
var selected_tech_id: String = "mechanization"
var _tech_dragging := false
var dip_filter := "majors"
var politics_filter := "全部"
var politics_view := "laws"
var market_view := "goods"
var market_filter := "全部"
var market_sort := "price"
var market_sort_desc := true
var forex_page: int = 0
var zone_page: int = 0
var forex_filter := "all"
var society_view := "overview"
var progress_view := "tech"
var dip_view := "countries"
var military_view := "front"
var journal_view := "chronicle"
var country_filter := "playable"
var selected_army_idx: int = 0
var selected_fleet_idx: int = 0
var march_target_page: int = 0
var battle_detail_idx: int = 0
var fleet_node_page: int = 0
var build_view := "state"
var macro_bid := "textile"
var macro_cat := "工业"
var macro_state_page: int = 0
var national_bld_page: int = 0
var build_page: int = 0
var build_queue_filter := "all"
var build_queue_page: int = 0
var inspected_country := ""
var inspected_region := ""
var modal_country_tab := "overview"
var modal_state_tab := "buildings"
var modal_state_bld_filter := "all"
var modal_list_page: int = 0
# 州弹窗各分页标签的页码独立计数，避免页码在 产业/市场 两个上下文间串位。
var modal_buildings_page: int = 0
var modal_market_page: int = 0
# 非空时州详情弹窗显示该建筑的独立详情页（生产方式 / 投入产出 / 工资）。
var modal_state_detail_bid := ""
var market_page: int = 0
var politics_page: int = 0
var decree_state_page: int = 0
var tech_page: int = 0
var company_page: int = 0
var decision_page: int = 0
var dip_page: int = 0
var sub_page: int = 0
var fdi_page: int = 0
var colony_page: int = 0
var journal_page: int = 0
var country_page: int = 0
var budget_page: int = 0
var agitator_page: int = 0
var active_ag_page: int = 0
var pop_ig_page: int = 0
var inst_page: int = 0
var bloc_prin_page: int = 0
var bloc_cand_page: int = 0
var hotspot_page: int = 0
# 外交页各热点分页（战争目标 / 拉拢盟友 / 指挥官名录）独立计数，切换视图不串页。
var ally_page: int = 0
var commander_page: int = 0
var rank_sort_by: String = "gdp"
var rank_sort_desc: bool = true
var rank_mode: String = "countries"
var rank_page: int = 0
var treaty_target_cid: String = ""
var treaty_draft_clauses: Array = []
# 条约「每周支付金额」由外交工作台滑块统一写入，旧版条约台与签署流程共用同一金额。
var treaty_weekly_payment: float = 1000.0
var treaty_partner_page: int = 0

var _drag_candidate := false
var _mid_click_candidate := false
var _drag_origin := Vector2.ZERO
var _last_drag_pos := Vector2.ZERO
var _drag_moved := false
var _drag_start_usec: int = 0
var _last_move_usec: int = 0
var _drag_vel := Vector2.ZERO
var _drag_sync_needed := false
var _last_click_shift := false
var _last_macro_country_mode: bool = false
# 左键拖动画框选择军团 / 舰队：与右键平移地图、左键点击选地块三者互斥。
var _box_selecting := false
var _box_start := Vector2.ZERO
var _box_end := Vector2.ZERO
var selected_army_ids: Array[String] = []
var selected_fleet_ids: Array[String] = []
var _awaiting_deploy_target := false
var _awaiting_colony_target := false
var colony_targets: Dictionary = {}
var lens_overlay: Dictionary = {}
var _last_cam_sig := ""
var _last_pan_sig := ""
var _last_ui_sig := ""
var _hover_btn_idx: int = -1
var _hover_last_usec: int = 0
var _hover_last_pos := Vector2(-999.0, -999.0)
var _ui_redraw_accum: float = 0.0
var _last_sim_day: int = -1
var ui_time: float = 0.0

var _hud_layer: UICanvasLayer
var _outliner_layer: UICanvasLayer
var _drawer_layer: UICanvasLayer
var _modal_layer: UICanvasLayer
var _tooltip_layer: UICanvasLayer
var use_ui_v2: bool = true
var ui_v2: UIRootV2
var _layer_buttons: Dictionary = {"hud": [], "outliner": [], "drawer": [], "modal": []}
var _layer_disabled: Dictionary = {"hud": [], "outliner": [], "drawer": [], "modal": []}
var disabled_rects: Array = []
var _active_button_layer := ""

var _drawer_anim: float = 0.0
var _drawer_tab_fade: float = 1.0
var _drawer_render_tab := "overview"
var _outliner_anim: float = 1.0
var _modal_anim: float = 0.0
var _closing_modal := ""


func _ready() -> void:
	if get_window() != null:
		get_window().min_size = Vector2i(1120, 700)
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		# 真实启动默认全屏并锁定 60 FPS 上限降低 GPU 负载；-s 测试脚本需自行控制窗口尺寸及极限帧率采样，故不强制。
		if not OS.get_cmdline_args().has("-s"):
			get_window().mode = Window.MODE_FULLSCREEN
			Engine.max_fps = 60
	if DisplayServer.get_name() != "headless":
		var logo_path := ProjectSettings.globalize_path("res://assets/ui/game_logo.png")
		if FileAccess.file_exists(logo_path):
			var logo_img := Image.load_from_file(logo_path)
			if logo_img != null and not logo_img.is_empty():
				DisplayServer.set_icon(logo_img)
	ui_theme = UITheme.new()
	prim = UIPrimitives.new(self, ui_theme)
	prim.button_target = self
	tooltips = TooltipManager.new()
	cursors = CursorManager.new()
	cursors.install(self)
	sim.reset("USA")
	observer_mode = true
	sim.observer_mode = true
	preview_country = "USA"
	campaign_started = false
	opening_brief_dismissed = false
	paused = true
	sim_speed = 1
	speed = 0
	modal = "country_select"
	_modal_anim = 1.0
	atlas = MapPainter.new(self, ui_theme)
	atlas.selected_id = ""
	atlas.selected_country = preview_country
	atlas.hover_id = ""
	atlas.hover_country = ""
	_init_ui_layers()
	_sync_viewport_layout()
	_last_cam_sig = _map_sig()
	resized.connect(func():
		_sync_viewport_layout()
		if atlas != null:
			_last_cam_sig = _map_sig()
			atlas.sync_stage()
		_queue_ui_redraw()
	)
	_queue_ui_redraw()


func _map_sig() -> String:
	var tilt_val: float = atlas.tilt_offset_deg if atlas != null else 0.0
	var wk_sig: int = int(sim.week) if not (atlas.layer in ["political", "diplomacy", "culture", "religion"]) else 0
	# 归属与建筑拓扑变更均纳入签名：任何割地/建厂/拆厂都会立即同步 3D 沙盘建筑。
	return "%s|%.4f|%.2f|%s|%s|%s|%s|%s|%d|%d|%d|%s|%d|%s" % [
		atlas.layer, atlas.zoom, tilt_val,
		atlas.selected_id, atlas.hover_id, atlas.selected_country, atlas.hover_country, sim.player, wk_sig, int(sim.world_state_rev),
		int(sim.topology_rev), str(sim.conflict.state.get("target", "")), int(atlas.layers._last_owner_hash), sim.colony_map_signature()
	]


func _ui_redraw_sig() -> String:
	return "%s|%s|%s|%s|%s|%s|%d|%d|%d|%s|%.0f|%d" % [
		atlas.layer, atlas.selected_id, atlas.hover_id, atlas.selected_country, atlas.hover_country,
		sim.player, sim.week, int(sim.world_state_rev), int(sim.topology_rev),
		str(sim.conflict.state.get("target", "")), sim.jobs, int(atlas.layers._last_owner_hash)
	]


func _pan_sig() -> String:
	return "%.2f|%.2f" % [atlas.pan.x, atlas.pan.y]


func _init_ui_layers() -> void:
	_hud_layer = _make_ui_layer(10, _draw_hud_layer)
	_outliner_layer = _make_ui_layer(11, _draw_outliner_layer)
	_drawer_layer = _make_ui_layer(12, _draw_drawer_layer)
	_modal_layer = _make_ui_layer(20, _draw_modal_layer)
	_tooltip_layer = _make_ui_layer(30, _draw_tooltip_layer)
	if use_ui_v2:
		ui_v2 = UIRootV2.new(self, ui_theme)
		add_child(ui_v2)


func _make_ui_layer(z: int, cb: Callable) -> UICanvasLayer:
	var layer := UICanvasLayer.new()
	layer.z_index = z
	layer.z_as_relative = false
	layer.draw_cb = cb
	add_child(layer)
	return layer


func _sync_viewport_layout() -> void:
	var vw: float = size.x if size.x > 0.0 else 1600.0
	var vh: float = size.y if size.y > 0.0 else 1000.0
	var v := Vector2(vw, vh)
	if atlas != null:
		atlas.set_viewport_size(v)
	for layer in [_hud_layer, _outliner_layer, _drawer_layer, _modal_layer, _tooltip_layer]:
		if layer != null:
			layer.size = v
	if ui_v2 != null:
		ui_v2.sync_viewport_layout(v)
	_apply_layer_transforms(v)


func _apply_layer_transforms(v: Vector2) -> void:
	if _outliner_layer != null:
		var oe := 1.0 - pow(1.0 - _outliner_anim, 3.0)
		_outliner_layer.position = Vector2((1.0 - oe) * 340.0, 0.0)
		_outliner_layer.modulate.a = clampf(oe, 0.0, 1.0)
		_outliner_layer.visible = right_panel_open or _outliner_anim > 0.01
	if _drawer_layer != null:
		var de := 1.0 - pow(1.0 - _drawer_anim, 3.0)
		var te := 1.0 - pow(1.0 - _drawer_tab_fade, 2.0)
		_drawer_layer.position = Vector2(-(1.0 - de) * 48.0, (1.0 - te) * 8.0)
		_drawer_layer.modulate.a = clampf(de * te, 0.0, 1.0)
		_drawer_layer.visible = tab != "overview" or _drawer_anim > 0.01
	if _modal_layer != null:
		var me := 1.0 - pow(1.0 - _modal_anim, 3.0)
		_modal_layer.pivot_offset = v * 0.5
		_modal_layer.scale = Vector2.ONE * lerpf(0.95, 1.0, me)
		_modal_layer.modulate.a = clampf(me, 0.0, 1.0)
		_modal_layer.visible = modal != "" or _closing_modal != ""


func _queue_ui_redraw() -> void:
	if _hud_layer == null:
		queue_redraw()
		return
	var v := size if size.x > 0.0 else Vector2(1600.0, 1000.0)
	_apply_layer_transforms(v)
	_hud_layer.queue_redraw()
	if _outliner_layer.visible:
		_outliner_layer.queue_redraw()
	else:
		_layer_buttons["outliner"] = []
		_layer_disabled["outliner"] = []
	if _drawer_layer.visible:
		_drawer_layer.queue_redraw()
	else:
		_layer_buttons["drawer"] = []
		_layer_disabled["drawer"] = []
	if _modal_layer.visible:
		_modal_layer.queue_redraw()
	else:
		_layer_buttons["modal"] = []
		_layer_disabled["modal"] = []
	if _tooltip_layer != null:
		_tooltip_layer.queue_redraw()
	if ui_v2 != null:
		ui_v2.sync_modal(modal)
		ui_v2.refresh_chrome()
	_rebuild_buttons()


func _register_layer_button(entry: Dictionary) -> int:
	if _active_button_layer == "" or not _layer_buttons.has(_active_button_layer):
		buttons.append(entry)
		return buttons.size() - 1
	var arr: Array = _layer_buttons[_active_button_layer]
	arr.append(entry)
	return arr.size() - 1


func _note_disabled_rect(rect: Rect2) -> void:
	if _active_button_layer == "" or not _layer_disabled.has(_active_button_layer):
		disabled_rects.append(rect)
		return
	var arr: Array = _layer_disabled[_active_button_layer]
	arr.append(rect)


func _rebuild_buttons() -> void:
	buttons.clear()
	disabled_rects.clear()
	if modal != "":
		buttons.append_array(_layer_buttons.get("modal", []))
		disabled_rects.append_array(_layer_disabled.get("modal", []))
		if ui_v2 != null and ui_v2.native_modals_active:
			buttons.append_array(ui_v2.export_visible_action_buttons())
		_sync_cursor()
		return
	if _closing_modal != "":
		# 关闭淡出期间模态层仍在绘制：按钮保持可命中但点击落空（noop），
		# 防止残留的视觉按钮把点击穿透到底下的地图/HUD 控件。
		for mb_v in _layer_buttons.get("modal", []):
			var mb: Dictionary = (mb_v as Dictionary).duplicate(true)
			mb["action"] = "noop"
			mb["args"] = []
			mb["callback"] = _dispatch_action.bind("noop", [])
			mb["tip"] = ""
			buttons.append(mb)
		disabled_rects.append_array(_layer_disabled.get("modal", []))
		_sync_cursor()
		return
	var page_open: bool = tab != "overview"
	var view_sz: Vector2 = size if size.x > 0.0 else Vector2(1600.0, 1000.0)
	var page_r: Rect2 = TabHelpers.page_rect(view_sz) if page_open else Rect2()
	for hb in _layer_buttons.get("hud", []):
		if page_open and page_r.has_point((hb.rect as Rect2).get_center()):
			continue
		buttons.append(hb)
	for hd in _layer_disabled.get("hud", []):
		if page_open and page_r.has_point((hd as Rect2).get_center()):
			continue
		disabled_rects.append(hd)
	var out_r: Rect2 = Outliner.panel_rect(view_sz.x, view_sz.y)
	if right_panel_open and (not page_open or not page_r.intersects(out_r)):
		buttons.append_array(_layer_buttons.get("outliner", []))
		disabled_rects.append_array(_layer_disabled.get("outliner", []))
	if page_open:
		buttons.append_array(_layer_buttons.get("drawer", []))
		disabled_rects.append_array(_layer_disabled.get("drawer", []))
	if ui_v2 != null and ui_v2.native_hud_active and modal == "":
		for nb in ui_v2.export_visible_action_buttons():
			var nrect: Rect2 = nb.get("rect", Rect2())
			if page_open and page_r.has_point(nrect.get_center()):
				continue
			buttons.append(nb)
	_sync_cursor()


func _sync_cursor(point: Vector2 = Vector2(-100000.0, -100000.0)) -> void:
	if cursors == null:
		return
	var probe := point
	if probe.x < -50000.0:
		if prim != null and prim.hover_pos.x > -5000.0:
			probe = prim.hover_pos
		else:
			probe = get_local_mouse_position()
	cursors.sync(self, probe)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_ENTER and cursors != null:
		var pt := get_local_mouse_position()
		if prim != null:
			prim.hover_pos = pt
		_sync_cursor(pt)
		cursors.apply_shape(self, cursors.current_shape, true)
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		# 光标离开窗口后没有 motion 事件能再清除悬停：立即清掉，
		# 否则最后一个区域的高亮会在地图上永久残留。
		if atlas != null and (atlas.hover_id != "" or atlas.hover_country != ""):
			atlas.hover_id = ""
			atlas.hover_country = ""
			atlas.queue_overlay_redraw()
		if prim != null:
			prim.hover_pos = Vector2(-1000.0, -1000.0)


func _exit_tree() -> void:
	SaveCodec.flush_async_save()
	if cursors != null:
		cursors.uninstall(self)


func _process(delta: float) -> void:
	ui_time += delta
	if sim != null:
		var async_save_error: String = SaveCodec.poll_async_save(sim)
		if async_save_error != "":
			notify(async_save_error)
	if prim != null:
		prim.anim_time = ui_time
		prim.step_animations(delta)
	var anim_moved := false
	var target_drawer := 1.0 if tab != "overview" else 0.0
	if absf(_drawer_anim - target_drawer) > 0.005:
		_drawer_anim = lerpf(_drawer_anim, target_drawer, 1.0 - exp(-24.0 * delta))
		if absf(_drawer_anim - target_drawer) <= 0.01:
			_drawer_anim = target_drawer
			if tab == "overview":
				_drawer_render_tab = "overview"
		anim_moved = true
	if _drawer_tab_fade < 0.995:
		_drawer_tab_fade = lerpf(_drawer_tab_fade, 1.0, 1.0 - exp(-26.0 * delta))
		if _drawer_tab_fade >= 0.992:
			_drawer_tab_fade = 1.0
		anim_moved = true
	var target_out := 1.0 if right_panel_open else 0.0
	if absf(_outliner_anim - target_out) > 0.005:
		_outliner_anim = lerpf(_outliner_anim, target_out, 1.0 - exp(-22.0 * delta))
		if absf(_outliner_anim - target_out) <= 0.01:
			_outliner_anim = target_out
		anim_moved = true
	var target_modal := 1.0 if modal != "" else 0.0
	if absf(_modal_anim - target_modal) > 0.005:
		_modal_anim = lerpf(_modal_anim, target_modal, 1.0 - exp(-24.0 * delta))
		if absf(_modal_anim - target_modal) <= 0.01:
			_modal_anim = target_modal
			if modal == "":
				_closing_modal = ""
		anim_moved = true

	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			toast_time = 0.0
		anim_moved = true
	if migration_banner_time > 0.0:
		migration_banner_time -= delta
		if migration_banner_time <= 0.0:
			migration_banner_time = 0.0
			migration_banner = {}
		anim_moved = true
	var modal_allows_sim: bool = modal in ["", "country_overview", "state_overview", "strait_detail"]
	var settled_this_frame := false
	var sim_step_ms := 0.0
	if not paused and sim_speed > 0 and modal_allows_sim:
		speed = sim_speed
		elapsed += minf(delta, 0.5)
		var day_interval: float = 2.5 / (7.0 * speed_multiplier())
		var steps: int = 0
		var sim_t0 := Time.get_ticks_usec()
		const SIM_FRAME_BUDGET_USEC := 10000
		while elapsed + 1e-5 >= day_interval and steps < 4 and not paused and sim_speed > 0 and (modal in ["", "country_overview", "state_overview", "strait_detail"]):
			if steps >= 1 and (Time.get_ticks_usec() - sim_t0) >= SIM_FRAME_BUDGET_USEC:
				elapsed = minf(elapsed, day_interval * 2.0)
				break
			elapsed -= day_interval
			steps += 1
			if _step_day(true):
				settled_this_frame = true
				elapsed = minf(elapsed, day_interval)
				break
		sim_step_ms = float(Time.get_ticks_usec() - sim_t0) / 1000.0
	else:
		speed = 0
	var use_native_tips: bool = ui_v2 != null and ui_v2.native_tooltips_active
	var tip_changed: bool = (not use_native_tips) and tooltips != null and bool(tooltips.step(delta, self))
	if use_native_tips and tooltips != null and (tooltips.hover_key != "" or not tooltips.stack.is_empty()):
		tooltips.clear()
		if _tooltip_layer != null:
			_tooltip_layer.queue_redraw()
	if tip_changed and _tooltip_layer != null:
		_tooltip_layer.queue_redraw()
	var cam_moving := false
	if atlas != null:
		if modal == "" and tab == "overview" and campaign_started:
			var kpan := Vector2.ZERO
			if Input.is_key_pressed(KEY_LEFT):
				kpan.x += 1.0
			if Input.is_key_pressed(KEY_RIGHT):
				kpan.x -= 1.0
			if Input.is_key_pressed(KEY_UP):
				kpan.y += 1.0
			if Input.is_key_pressed(KEY_DOWN):
				kpan.y -= 1.0
			if not kpan.is_zero_approx():
				atlas.pan_by(kpan.normalized() * 640.0 * delta)
				cam_moving = true
		var cam_pan_sync := false
		if _drag_sync_needed:
			_drag_sync_needed = false
			atlas.sync_stage()
			_last_pan_sig = _pan_sig()
			_last_cam_sig = _map_sig()
			cam_moving = true
			cam_pan_sync = true
		var adv_map: bool = (not paused and sim_speed > 0) or atlas.layer == "trade" or not sim.conflict.state.is_empty() or atlas.is_diorama_active()
		atlas.step(delta, adv_map)
		cam_moving = cam_moving or atlas.is_camera_smoothing()
		if modal == "" and _closing_modal == "" and not dragging and not _box_selecting:
			var cur_macro := _is_macro_country_mode()
			if cur_macro != _last_macro_country_mode:
				_last_macro_country_mode = cur_macro
				if (atlas.hover_id != "" or atlas.hover_country != "") and _map_surface(prim.hover_pos):
					_apply_map_hover_at(prim.hover_pos, true)
		var defer_map_sync: bool = cam_pan_sync or (settled_this_frame and sim_speed >= 4 and (not cam_moving) and sim_step_ms >= 18.0)
		if not defer_map_sync:
			var sig := _map_sig()
			if sig != _last_cam_sig:
				_last_cam_sig = sig
				atlas.sync_stage()
			elif _pan_sig() != _last_pan_sig:
				_last_pan_sig = _pan_sig()
				if not cam_moving:
					atlas.sync_stage()
		var uisig := _ui_redraw_sig()
		if uisig != _last_ui_sig:
			_last_ui_sig = uisig
			anim_moved = true
	var ui_fading := prim != null and ((prim.mouse_down and not dragging) or prim.is_fading())
	_sync_waving_flags()
	var day_advanced: bool = (sim != null and int(sim.day) != _last_sim_day)
	if day_advanced:
		_last_sim_day = int(sim.day)
	_ui_redraw_accum += delta
	var week_settled_now: bool = day_advanced and sim != null and posmod(int(sim.day), 7) == 0
	var ui_accum_lim: float = 0.40 if sim_speed >= 4 else 0.12
	var unpaused_tick_ui: bool = (not paused and sim_speed > 0) and (week_settled_now or _ui_redraw_accum >= ui_accum_lim or (day_advanced and sim_speed < 4))
	var cam_ui_needed: bool = (not use_ui_v2) and cam_moving
	if unpaused_tick_ui or cam_ui_needed or ui_fading or anim_moved:
		_ui_redraw_accum = 0.0
		_queue_ui_redraw()
	elif day_advanced and not paused and sim_speed >= 4:
		if ui_v2 != null and ui_v2.top_hud != null and ui_v2.top_hud.has_method("refresh_date_only"):
			ui_v2.top_hud.refresh_date_only()
		elif not use_ui_v2:
			_queue_ui_redraw()


func _sync_waving_flags() -> void:
	if use_ui_v2 and (not has_meta("_flag_slot_hud") or get_meta("_flag_slot_hud") == null) and (not has_meta("_flag_slot_dossier") or get_meta("_flag_slot_dossier") == null) and (not has_meta("_flag_slot_drawer") or get_meta("_flag_slot_drawer") == null):
		return
	var hud_slot = get_meta("_flag_slot_hud") if has_meta("_flag_slot_hud") else null
	if hud_slot is Dictionary and campaign_started and modal == "":
		FlagsScript.sync_waving_slot(self, _hud_layer, "hud", true, str(hud_slot.get("cid", "")), hud_slot.get("rect", Rect2()), hud_slot.get("meta", {}), ui_time)
	else:
		FlagsScript.sync_waving_slot(self, _hud_layer, "hud", false, "", Rect2(), {}, ui_time)

	var dos_slot = get_meta("_flag_slot_dossier") if has_meta("_flag_slot_dossier") else null
	if dos_slot is Dictionary and modal == "country_select":
		FlagsScript.sync_waving_slot(self, _modal_layer, "dossier", true, str(dos_slot.get("cid", "")), dos_slot.get("rect", Rect2()), dos_slot.get("meta", {}), ui_time)
	else:
		FlagsScript.sync_waving_slot(self, _modal_layer, "dossier", false, "", Rect2(), {}, ui_time)

	var drw_slot = get_meta("_flag_slot_drawer") if has_meta("_flag_slot_drawer") else null
	if drw_slot is Dictionary and tab != "overview" and modal == "" and _drawer_anim > 0.25:
		FlagsScript.sync_waving_slot(self, _drawer_layer, "drawer", true, str(drw_slot.get("cid", "")), drw_slot.get("rect", Rect2()), drw_slot.get("meta", {}), ui_time)
	else:
		FlagsScript.sync_waving_slot(self, _drawer_layer, "drawer", false, "", Rect2(), {}, ui_time)


func _draw() -> void:
	# If tests or external code call queue_redraw() directly on root, keep UI layers synced cleanly
	if _hud_layer != null:
		_queue_ui_redraw()


func _draw_hud_layer() -> void:
	if prim == null or ui_theme == null:
		return
	set_meta("_flag_slot_hud", null)
	_layer_buttons["hud"].clear()
	_layer_disabled["hud"].clear()
	_active_button_layer = "hud"
	prim.host = _hud_layer
	if ui_v2 == null or not ui_v2.native_hud_active:
		hud.draw(self, prim, ui_theme)
	_draw_selection_overlay(prim)
	prim.flush_glides()
	_active_button_layer = ""
	prim.host = self
	_rebuild_buttons()
	_sync_waving_flags()


func _draw_outliner_layer() -> void:
	if prim == null or ui_theme == null:
		return
	_layer_buttons["outliner"].clear()
	_layer_disabled["outliner"].clear()
	if ui_v2 != null and ui_v2.native_outliner_active:
		return
	_active_button_layer = "outliner"
	prim.host = _outliner_layer
	outliner.draw(self, prim, ui_theme)
	prim.flush_glides()
	_active_button_layer = ""
	prim.host = self
	_rebuild_buttons()


func _draw_drawer_layer() -> void:
	if prim == null or ui_theme == null:
		return
	set_meta("_flag_slot_drawer", null)
	_layer_buttons["drawer"].clear()
	_layer_disabled["drawer"].clear()
	if ui_v2 != null and ui_v2.drawer_host != null and (ui_v2.drawer_host.is_drawer_open() or ui_v2.drawer_host.main_panel.visible):
		return
	_active_button_layer = "drawer"
	prim.host = _drawer_layer
	_draw_active_drawer()
	prim.flush_glides()
	_active_button_layer = ""
	prim.host = self
	_rebuild_buttons()
	_sync_waving_flags()


func _draw_modal_layer() -> void:
	if prim == null or ui_theme == null:
		return
	set_meta("_flag_slot_dossier", null)
	_layer_buttons["modal"].clear()
	_layer_disabled["modal"].clear()
	if ui_v2 != null and ui_v2.native_modals_active and ui_v2.modal_manager != null and (ui_v2.modal_manager.handles_modal(modal) or ui_v2.modal_manager.handles_modal(_closing_modal)):
		return
	_active_button_layer = "modal"
	prim.host = _modal_layer
	Modals.draw(self, prim, ui_theme)
	prim.flush_glides()
	_active_button_layer = ""
	prim.host = self
	_rebuild_buttons()
	_sync_waving_flags()


func _draw_tooltip_layer() -> void:
	if prim == null or ui_theme == null:
		return
	prim.host = _tooltip_layer
	_draw_tooltip()
	prim.host = self


func _draw_active_drawer() -> void:
	var draw_tab: String = tab if tab != "overview" else _drawer_render_tab
	match draw_tab:
		"construction":
			TabEconomy.draw_construction(self, prim, ui_theme)
		"market":
			TabEconomy.draw_market(self, prim, ui_theme)
		"population":
			TabSociety.draw_population(self, prim, ui_theme)
		"politics":
			TabSociety.draw_politics(self, prim, ui_theme)
		"technology":
			TabProgress.draw_technology(self, prim, ui_theme)
		"diplomacy":
			TabForeign.draw_diplomacy(self, prim, ui_theme)
		"military":
			TabForeign.draw_military(self, prim, ui_theme)
		"journal":
			TabForeign.draw_journal(self, prim, ui_theme)
		"statistics":
			TabForeign.draw_statistics(self, prim, ui_theme)


func add_button(rect: Rect2, title: String, callback: Callable, active: bool = false, enabled: bool = true, tip: String = "", compact: bool = false) -> void:
	if prim == null:
		return
	var hovered := rect.has_point(get_local_mouse_position()) or buttons.size() == focused_button
	prim.draw_button_visual(rect, title, active, hovered, "", 12 if compact else 14)
	buttons.append({"rect": rect, "callback": callback, "enabled": enabled, "tip": tip})


func _draw_tooltip() -> void:
	if tooltips == null:
		return
	if ui_v2 != null and ui_v2.native_tooltips_active:
		return
	if ui_v2 != null and ui_v2.tooltip_overlay != null and ui_v2.tooltip_overlay.is_active():
		return
	var view := size if size.x > 0.0 else Vector2(1600.0, 1000.0)
	tooltips.draw(self, prim, ui_theme, view)


func _input(event: InputEvent) -> void:
	if prim == null:
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		var is_esc_k: bool = (kev.keycode == KEY_ESCAPE or kev.physical_keycode == KEY_ESCAPE)
		if ui_v2 != null and ui_v2.handle_key_event(kev):
			if is_esc_k and kev.pressed and not kev.echo:
				if tooltips != null:
					tooltips.clear()
				var vp_esc := get_viewport()
				if vp_esc != null:
					vp_esc.set_input_as_handled()
				_sync_cursor()
			return
		var use_native_tips_k: bool = ui_v2 != null and ui_v2.native_tooltips_active
		if event.keycode == KEY_SHIFT and tooltips != null and not use_native_tips_k:
			var keep_unlocked_tech: bool = str(tooltips.hover_key).begins_with("tip:tech:")
			tooltips.shift_held = event.pressed and not keep_unlocked_tech
			if event.pressed and not event.echo and not keep_unlocked_tech:
				tooltips.lock_current(self)
				if _tooltip_layer != null:
					_tooltip_layer.queue_redraw()
			return
		if event.pressed and not event.echo:
			_handle_key(event)
			queue_redraw()
			_sync_cursor()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if ui_v2 != null and ui_v2.handle_mouse_button(mb):
			return
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if modal == "" and tab == "technology" and progress_view == "tech":
				var local_ev := make_input_local(mb) as InputEventMouse
				var pt: Vector2 = local_ev.position if local_ev != null else get_local_mouse_position()
				var vw_s := size if size.x > 0.0 else Vector2(1600.0, 1000.0)
				if TabHelpers.drawer_rect(vw_s).has_point(pt):
					var step_v: float = -72.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 72.0
					if mb.shift_pressed:
						tech_scroll_x = clampf(tech_scroll_x + step_v, 0.0, 1400.0)
					else:
						tech_scroll_y = clampf(tech_scroll_y + step_v * 0.65, 0.0, 2600.0)
					_queue_ui_redraw()
					return
		_handle_mouse_button(event)
		var mb_ev := make_input_local(mb) as InputEventMouse
		_sync_cursor(mb_ev.position if mb_ev != null else get_local_mouse_position())
		return
	if event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _handle_key(event: InputEventKey) -> void:
	if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
		var vp_k := get_viewport()
		if vp_k != null:
			vp_k.set_input_as_handled()
		if tooltips != null and tooltips.has_locked():
			tooltips.clear()
			if _tooltip_layer != null:
				_tooltip_layer.queue_redraw()
			return
		# Esc 优先取消框选 / 目标指定模式，再考虑关弹窗与切标签。
		if modal == "" and (_awaiting_deploy_target or _awaiting_colony_target or _box_selecting or not selected_army_ids.is_empty() or not selected_fleet_ids.is_empty()):
			_awaiting_deploy_target = false
			_awaiting_colony_target = false
			colony_targets = {}
			_box_selecting = false
			selected_army_ids.clear()
			selected_fleet_ids.clear()
			_queue_ui_redraw()
			return
		if modal != "":
			close_modal()
		elif tab != "overview":
			# ESC 优先逐层返回上一级（外交工作台 → 万国关系），而不是整块关闭抽屉。
			if not (ui_v2 != null and ui_v2.drawer_host != null and ui_v2.drawer_host.go_back()):
				switch_tab("overview")
		else:
			open_modal("menu")
	elif event.keycode == KEY_F1:
		open_modal("help")
	elif modal == "" and event.keycode == KEY_SPACE:
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif modal == "" and event.keycode == KEY_N:
		if event.shift_pressed:
			advance_week()
		else:
			advance_day()
	elif event.keycode == KEY_F5 or (modal == "" and event.keycode == KEY_S):
		save_campaign()
	elif event.keycode == KEY_F9:
		open_modal("load")
	elif modal == "" and event.keycode == KEY_R:
		reset_camera()
	elif modal == "" and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		change_zoom(1.30)
	elif modal == "" and event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		change_zoom(1.0 / 1.30)
	elif modal == "" and event.keycode == KEY_Q:
		if atlas != null:
			atlas.smooth_tilt_by(-4.5)
	elif modal == "" and event.keycode == KEY_E:
		if atlas != null:
			atlas.smooth_tilt_by(4.5)
	elif event.keycode == KEY_TAB:
		if modal != "":
			return
		focused_button = posmod(focused_button + (-1 if event.shift_pressed else 1), maxi(1, buttons.size()))
	elif event.keycode == KEY_ENTER:
		if modal != "":
			return
		if focused_button >= 0 and focused_button < buttons.size():
			if buttons[focused_button].get("enabled", true) and buttons[focused_button].has("callback"):
				var cb: Callable = buttons[focused_button].callback
				if cb.is_valid():
					cb.call()
	elif modal == "" and event.keycode >= KEY_1 and event.keycode <= KEY_5:
		set_speed(event.keycode - KEY_1 + 1)
	elif modal == "" and event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_5:
		set_speed(event.keycode - KEY_KP_1 + 1)
	elif modal == "" and campaign_started and ui_v2 != null:
		var handled_nav := false
		if ui_v2.left_nav != null:
			match event.keycode:
				KEY_F2:
					handled_nav = ui_v2.left_nav.trigger_nav("politics")
				KEY_F3:
					handled_nav = ui_v2.left_nav.trigger_nav("budget")
				KEY_F4:
					handled_nav = ui_v2.left_nav.trigger_nav("construction")
				KEY_F6:
					handled_nav = ui_v2.left_nav.trigger_nav("market")
				KEY_F7:
					handled_nav = ui_v2.left_nav.trigger_nav("military")
				KEY_F8:
					handled_nav = ui_v2.left_nav.trigger_nav("diplomacy")
				KEY_T:
					handled_nav = ui_v2.left_nav.trigger_nav("technology")
				KEY_P:
					handled_nav = ui_v2.left_nav.trigger_nav("population")
				KEY_J:
					handled_nav = ui_v2.left_nav.trigger_nav("journal")
				KEY_K:
					handled_nav = ui_v2.left_nav.trigger_nav("companies")
				KEY_L:
					handled_nav = ui_v2.left_nav.trigger_nav("statistics")
		if handled_nav:
			return
		if ui_v2.bottom_lens != null:
			match event.keycode:
				KEY_Z:
					ui_v2.bottom_lens.toggle_lens("production")
					ui_v2.play_sfx("click")
					return
				KEY_X:
					ui_v2.bottom_lens.toggle_lens("political")
					ui_v2.play_sfx("click")
					return
				KEY_C:
					ui_v2.bottom_lens.toggle_lens("diplomatic")
					ui_v2.play_sfx("click")
					return
				KEY_V:
					ui_v2.bottom_lens.toggle_lens("military")
					ui_v2.play_sfx("click")
					return
				KEY_B:
					ui_v2.bottom_lens.toggle_lens("trade")
					ui_v2.play_sfx("click")
					return
		if ui_v2.map_mode_hub != null:
			if event.keycode == KEY_F:
				ui_v2.map_mode_hub.toggle_finder()
				ui_v2.play_sfx("click")
				return
			elif event.keycode == KEY_M:
				ui_v2.map_mode_hub.toggle_mode_popover()
				ui_v2.play_sfx("click")
				return
		if event.keycode == KEY_O:
			toggle_right_panel()
			ui_v2.play_sfx("click")
			return
	if modal == "" and tab == "overview" and atlas != null and event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		var dir := Vector2.ZERO
		if event.keycode == KEY_LEFT:
			dir.x = 1.0
		elif event.keycode == KEY_RIGHT:
			dir.x = -1.0
		elif event.keycode == KEY_UP:
			dir.y = 1.0
		elif event.keycode == KEY_DOWN:
			dir.y = -1.0
		atlas.pan_by(dir * 56.0)
		_queue_ui_redraw()


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	var local_ev := make_input_local(event) as InputEventMouse
	var point: Vector2 = local_ev.position if local_ev != null else get_local_mouse_position()
	prim.hover_pos = point
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var click_shift: bool = event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
			var use_native_tips_m: bool = ui_v2 != null and ui_v2.native_tooltips_active
			if not use_native_tips_m and not (click_shift and tab == "technology") and tooltips != null and tooltips.handle_click(point, self):
				if _tooltip_layer != null:
					_tooltip_layer.queue_redraw()
				return
			focused_button = -1
			for i in range(buttons.size() - 1, -1, -1):
				var item: Dictionary = buttons[i]
				if item.rect.has_point(point):
					if bool(item.get("native", false)):
						# Native UI v2 Button handles its own pressed signal via Godot GUI pipeline
						return
					prim.mouse_down = true
					if item.get("enabled", true):
						_last_click_shift = click_shift
						var cb: Callable = item.get("callback", Callable())
						if cb.is_valid():
							cb.call()
						elif item.has("action"):
							_dispatch_action(item.action, item.get("args", []))
						_last_click_shift = false
					queue_redraw()
					return
			# 开局选国：直接点击地图上的国家预览，高亮整个国家而非单个地块。
			if modal == "country_select" and _map_surface(point) and atlas != null:
				var sel_r: String = atlas.hit_region(point)
				if sel_r != "":
					var own: String = str(sim.owners.get(sel_r, ""))
					if own != "" and sim.countries.has(own) and not bool(sim.countries[own].get("decentralized", false)):
						preview_country = own
						atlas.selected_id = ""
						atlas.selected_country = own
						atlas.hover_id = ""
						atlas.queue_overlay_redraw(true)
						_queue_ui_redraw()
				return
			if modal == "" and _map_surface(point) and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)):
				prim.mouse_down = false
				_drag_candidate = true
				_drag_origin = point
				_last_drag_pos = point
				_drag_moved = false
				_drag_start_usec = Time.get_ticks_usec()
				_last_move_usec = _drag_start_usec
				_drag_vel = Vector2.ZERO
			else:
				prim.mouse_down = true
		else:
			prim.mouse_down = false
			# 右键/中键正在平移地图时，左键的按下/释放完全不参与，也不打断拖动。
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
				_drag_candidate = false
				queue_redraw()
				return
			# 左键拖动画框：结算选中的军团 / 舰队，不再触发点击选地块。
			if _box_selecting:
				_box_selecting = false
				_box_end = point
				_resolve_box_selection()
				_drag_candidate = false
				_drag_moved = false
				queue_redraw()
				return
			# 殖民瞄准：左键点击未建制领地即按完整州派遣拓殖远征队。
			if _awaiting_colony_target and _map_surface(point) and atlas != null:
				var col_rid: String = atlas.hit_region(point)
				if col_rid != "":
					if sim.start_colonization(col_rid):
						var sum_a: Dictionary = DiplomacyEngine.state_colony_summary(sim, col_rid)
						notify_routine("殖民远征队已派往 %s 整州。" % str(sum_a.get("state_name", sim.regions_meta.get(col_rid, {}).get("name", col_rid))))
						_awaiting_colony_target = false
						colony_targets = {}
					else:
						notify(sim.last_error)
					_drag_candidate = false
					_drag_moved = false
					queue_redraw()
					return
			# 框选后进入「指定进军目标」模式：下一次左键点击地块即为全军下达目的地。
			if _awaiting_deploy_target and _map_surface(point) and atlas != null:
				var target_region: String = atlas.hit_region(point)
				if target_region != "":
					_deploy_to_target(target_region)
					_awaiting_deploy_target = false
					_drag_candidate = false
					_drag_moved = false
					queue_redraw()
					return
			if _drag_candidate and not _drag_moved and modal == "" and _map_surface(point) and atlas != null:
				var hit_st_id: String = atlas.hit_strait(point)
				if hit_st_id != "":
					modal_strait_id = hit_st_id
					atlas.selected_id = ""
					atlas.selected_country = ""
					open_modal("strait_detail")
					_drag_candidate = false
					_drag_moved = false
					queue_redraw()
					return
				var region: String = atlas.hit_region(point)
				if region != "":
					var shift_rel: bool = event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
					if ui_v2 != null and ui_v2.handle_map_left_click(region, shift_rel):
						_drag_candidate = false
						_drag_moved = false
						queue_redraw()
						return
					var owner_cid: String = _sovereign_owner_for_region(region)
					if _is_macro_country_mode() and owner_cid != "":
						atlas.selected_id = ""
						atlas.selected_country = owner_cid
						atlas.hover_id = ""
						atlas.hover_country = owner_cid
						atlas.queue_overlay_redraw(true)
						open_country_modal(owner_cid)
					elif sim.regions_meta.has(region):
						atlas.selected_country = ""
						if region != atlas.selected_id:
							atlas.selected_id = region
							atlas.queue_overlay_redraw(true)
						open_state_modal(region)
					queue_redraw()
				else:
					# 点击海洋或无归属空域：重置为不选中任何地块或国家，并回退右侧栏。
					if atlas.selected_id != "" or atlas.selected_country != "":
						atlas.selected_id = ""
						atlas.selected_country = ""
						_last_cam_sig = _map_sig()
						atlas.queue_overlay_redraw(true)
						atlas.sync_stage()
					_queue_ui_redraw()
					queue_redraw()
			elif dragging and _drag_moved and modal == "" and atlas != null:
				if _drag_sync_needed:
					_drag_sync_needed = false
					atlas.sync_stage()
				var now_u := Time.get_ticks_usec()
				var elapsed_s := float(now_u - _drag_start_usec) * 1e-6
				var idle_s := float(now_u - _last_move_usec) * 1e-6
				if elapsed_s > 0.015 and idle_s < 0.09 and _drag_vel.length() > 55.0:
					atlas.smooth_glide(_drag_vel)
					_last_cam_sig = _map_sig()
				else:
					atlas.finish_pan()
			_drag_sync_needed = false
			_drag_candidate = false
			_drag_vel = Vector2.ZERO
			dragging = false
			if atlas != null and not atlas.is_camera_smoothing():
				atlas.pan_dragging = false
			queue_redraw()
		return

	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _handle_ui_wheel(point, -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1):
			return

	if (modal == "" or modal == "country_select") and _map_surface(point) and atlas != null:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			# 殖民瞄准时右键取消，不触发地图平移。
			if event.button_index == MOUSE_BUTTON_RIGHT and _awaiting_colony_target:
				_awaiting_colony_target = false
				colony_targets = {}
				notify_routine("已取消殖民瞄准。")
				queue_redraw()
				return
			# 选中军团/舰队后右键点击州 = 下达进军/航渡命令（而非平移）。
			if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and (not selected_army_ids.is_empty() or not selected_fleet_ids.is_empty()):
				var march_rid: String = atlas.hit_region(point)
				if march_rid != "":
					_deploy_to_target(march_rid)
					_drag_candidate = false
					queue_redraw()
					return
			dragging = event.pressed
			if dragging:
				# 右键平移与左键框选严格互斥。
				_box_selecting = false
				_drag_candidate = false
				_mid_click_candidate = (event.button_index == MOUSE_BUTTON_MIDDLE)
				atlas.pan_dragging = not _mid_click_candidate
				_drag_origin = point
				_last_drag_pos = point
				_drag_moved = false
				_drag_start_usec = Time.get_ticks_usec()
				_last_move_usec = _drag_start_usec
				_drag_vel = Vector2.ZERO
				atlas.snap_camera()
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.shift_pressed:
				atlas.smooth_tilt_by(-3.5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 3.5)
			else:
				atlas.smooth_zoom_at(1.22 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.22, point)
			_last_cam_sig = _map_sig()
			queue_redraw()
	if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE] and not event.pressed:
		if dragging and _drag_moved and (modal == "" or modal == "country_select") and atlas != null:
			if _drag_sync_needed:
				_drag_sync_needed = false
				atlas.sync_stage()
			var now_u2 := Time.get_ticks_usec()
			var elapsed_s2 := float(now_u2 - _drag_start_usec) * 1e-6
			var idle_s2 := float(now_u2 - _last_move_usec) * 1e-6
			if elapsed_s2 > 0.015 and idle_s2 < 0.09 and _drag_vel.length() > 55.0:
				atlas.smooth_glide(_drag_vel)
				_last_cam_sig = _map_sig()
			else:
				atlas.finish_pan()
			if _map_surface(point):
				_apply_map_hover_at(point, false)
		elif atlas != null:
			_drag_sync_needed = false
			atlas.pan_dragging = false
			if event.button_index == MOUSE_BUTTON_MIDDLE and _mid_click_candidate and not _drag_moved and _map_surface(point):
				if use_ui_v2 and ui_v2 != null and ui_v2.quick_lock_map_hover(point):
					_mid_click_candidate = false
					_drag_vel = Vector2.ZERO
					dragging = false
					return
			if event.button_index == MOUSE_BUTTON_RIGHT and not _drag_moved and modal == "" and _map_surface(point):
				var r_rid: String = atlas.hit_region(point)
				if ui_v2 != null and ui_v2.handle_map_right_click(r_rid, point):
					_mid_click_candidate = false
					_drag_vel = Vector2.ZERO
					dragging = false
					return
		_mid_click_candidate = false
		_drag_vel = Vector2.ZERO
		dragging = false


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	var local_ev := make_input_local(event) as InputEventMouse
	var point: Vector2 = local_ev.position if local_ev != null else get_local_mouse_position()
	prim.hover_pos = point
	if _drag_candidate and not _drag_moved and point.distance_to(_drag_origin) > 6.0:
		# 左键拖动不移动地图（平移只由右键 / 中键驱动），而是拉出框选矩形。
		_drag_moved = true
		prim.mouse_down = false
		if not dragging and modal == "":
			_box_selecting = true
			_box_start = _drag_origin
			_box_end = point
			_queue_ui_redraw()
	if _box_selecting:
		_box_end = point
		_queue_ui_redraw()
	if dragging and (modal == "" or modal == "country_select") and atlas != null:
		var delta_pos := point - _last_drag_pos
		if delta_pos.length_squared() < 0.0001 and event.relative.length_squared() > 0.0001:
			delta_pos = event.relative
		if _mid_click_candidate and not _drag_moved:
			if point.distance_to(_drag_origin) <= 6.0 and delta_pos.length() <= 6.0:
				return
			_drag_moved = true
			_mid_click_candidate = false
			atlas.pan_dragging = true
			_last_drag_pos = point
		elif delta_pos.length_squared() > 0.01:
			_drag_moved = true
		var now_m := Time.get_ticks_usec()
		var move_dt := maxf(float(now_m - _last_move_usec) * 1e-6, 0.004)
		_last_move_usec = now_m
		_drag_vel = _drag_vel.lerp(delta_pos / move_dt, 0.45)
		_last_drag_pos = point
		# Coalesce high-polling-rate (500-1000Hz) mouse drags to ONE stage/3D sync per rendered frame
		# and skip mid-drag polygon raycasts + 2K highlight rebuilds until drag release!
		atlas.pan_by(delta_pos, true)
		_drag_sync_needed = true
		return
	var hit_btn := -1
	for i in range(buttons.size() - 1, -1, -1):
		if buttons[i].rect.has_point(point):
			hit_btn = i
			break
	var btn_changed := hit_btn != _hover_btn_idx
	_hover_btn_idx = hit_btn
	var has_tip := hit_btn >= 0 and str(buttons[hit_btn].get("tip", "")) != ""
	var need_ui_redraw := btn_changed or has_tip

	# 关闭淡出期间面板仍视觉覆盖地图：悬停暂不更新，防止高亮跑到正在消失的面板底下。
	# 框选/部署/殖民瞄准模式下地图视觉由瞄准系统接管：暂停 hover 避免黄色悬停框乱跳。
	if (modal == "" and _closing_modal == "" or modal == "country_select") and hit_btn < 0 \
			and not _box_selecting and not bool(_awaiting_deploy_target) and not bool(_awaiting_colony_target) \
			and _map_surface(point) and atlas != null:
		var now_hv := Time.get_ticks_usec()
		if now_hv - _hover_last_usec >= 25000 or point.distance_squared_to(_hover_last_pos) >= 16.0:
			_hover_last_usec = now_hv
			_hover_last_pos = point
			if _apply_map_hover_at(point, modal == ""):
				need_ui_redraw = true
	elif atlas != null and (atlas.hover_id != "" or atlas.hover_country != ""):
		atlas.hover_id = ""
		atlas.hover_country = ""
		if ui_v2 != null:
			ui_v2.update_map_hover("", point)
		atlas.queue_overlay_redraw()
		need_ui_redraw = true
	if need_ui_redraw:
		_queue_ui_redraw()
	_sync_cursor(point)


func _is_macro_country_mode() -> bool:
	if atlas == null or atlas.zoom > MACRO_COUNTRY_SELECT_ZOOM:
		return false
	if _awaiting_colony_target or _awaiting_deploy_target:
		return false
	if ui_v2 != null and ui_v2.bottom_lens != null and ui_v2.bottom_lens.is_tool_armed():
		return false
	return true


func _sovereign_owner_for_region(rid: String) -> String:
	if rid == "":
		return ""
	var own: String = str(sim.owners.get(rid, ""))
	if own != "" and sim.countries.has(own) and not bool(sim.countries[own].get("decentralized", false)):
		return own
	return ""


func _apply_map_hover_at(point: Vector2, update_tooltip: bool = true) -> bool:
	if atlas == null:
		return false
	var hs: String = atlas.hit_strait(point) if modal == "" else ""
	if hs != "":
		if update_tooltip and ui_v2 != null:
			ui_v2.update_map_hover_strait(hs, point)
		if atlas.hover_strait_id != hs or atlas.hover_id != "" or atlas.hover_country != "":
			atlas.hover_strait_id = hs
			atlas.hover_id = ""
			atlas.hover_country = ""
			atlas.queue_overlay_redraw()
			return true
		return false
	var h_strait_cleared := false
	if atlas.hover_strait_id != "":
		atlas.hover_strait_id = ""
		h_strait_cleared = true
	var h: String = atlas.hit_region(point)
	var macro_country: bool = (modal == "country_select") or _is_macro_country_mode()
	_last_macro_country_mode = _is_macro_country_mode()
	if macro_country:
		var h_own: String = _sovereign_owner_for_region(h)
		if h_own != "":
			if update_tooltip and ui_v2 != null:
				ui_v2.update_map_hover_country(h_own, point)
			if atlas.hover_id != "" or atlas.hover_country != h_own:
				atlas.hover_id = ""
				atlas.hover_country = h_own
				atlas.queue_overlay_redraw()
				return true
			if h_strait_cleared:
				atlas.queue_overlay_redraw()
			return h_strait_cleared
		if modal == "" and h != "":
			# 未建制/未殖民边疆无主权国：远景下仍允许悬停该边疆州以查看殖民与地形信息
			if update_tooltip and ui_v2 != null:
				ui_v2.update_map_hover(h, point)
			if h != atlas.hover_id or atlas.hover_country != "":
				atlas.hover_id = h
				atlas.hover_country = ""
				atlas.queue_overlay_redraw()
				return true
			if h_strait_cleared:
				atlas.queue_overlay_redraw()
			return h_strait_cleared
		if update_tooltip and ui_v2 != null:
			ui_v2.update_map_hover("", point)
		if atlas.hover_id != "" or atlas.hover_country != "" or h_strait_cleared:
			atlas.hover_id = ""
			atlas.hover_country = ""
			atlas.queue_overlay_redraw()
			return true
		return false
	if update_tooltip and ui_v2 != null:
		ui_v2.update_map_hover(h, point)
	if h != atlas.hover_id or atlas.hover_country != "" or h_strait_cleared:
		atlas.hover_id = h
		atlas.hover_country = ""
		# 不消费签名：_map_sig 含 hover_id，交给 _process 的签名路径触发
		# sync_stage 重建高亮网格；在原处消费会让高亮卡死在旧区域。
		atlas.queue_overlay_redraw()
		return true
	return false


# ── 左键框选军团 / 舰队，并批量部署动员 ─────────────────────────

func _selection_projection() -> Array:
	var proj_fn := Callable()
	var offsets: Array = []
	if atlas == null:
		return [proj_fn, offsets]
	if atlas.diorama != null and atlas.diorama.is_perspective_active():
		# 3D 沙盘：与地图徽章使用同一个投影函数，保证框选与显示位置一致。
		proj_fn = Callable(atlas.diorama, "project_base_to_screen")
	else:
		offsets = atlas.camera.tile_offsets(size.x if size.x > 0.0 else 1600.0)
	return [proj_fn, offsets]


func _unit_screen_positions(geo: Vector2, proj_fn: Callable, offsets: Array, extra: Vector2) -> Array:
	var pts: Array = []
	if proj_fn.is_valid():
		var b := MapCamera.geo_to_base(geo)
		var p: Vector2 = proj_fn.call(b.x, b.y, 0.0)
		if p.x > -9000.0 and p.y > -9000.0:
			pts.append(p + extra)
		return pts
	if atlas == null:
		return pts
	var base_p: Vector2 = atlas.camera.project(geo)
	for ox in offsets:
		pts.append(base_p + atlas.camera.screen_pan(float(ox)) + extra)
	return pts


func _resolve_box_selection() -> void:
	selected_army_ids.clear()
	selected_fleet_ids.clear()
	if atlas == null or sim == null:
		return
	var box := Rect2(_box_start, _box_end - _box_start).abs()
	if box.size.x < 8.0 or box.size.y < 8.0:
		return
	var pr: Array = _selection_projection()
	var proj_fn: Callable = pr[0]
	var offsets: Array = pr[1]
	# 命中形状与 map_decorations.draw_conflict_badge 的徽章偏移保持一致。
	for ai in range(sim.armies.size()):
		var army: Dictionary = sim.armies[ai]
		var rid: String = str(army.get("state", ""))
		if not sim.regions_meta.has(rid):
			continue
		var c: Array = sim.regions_meta[rid].get("center", [])
		if c.size() < 2:
			continue
		var extra := Vector2(float(ai % 2) * 24.0 - 12.0, -20.0 - float(int(ai / 2)) * 16.0)
		for p in _unit_screen_positions(Vector2(float(c[0]), float(c[1])), proj_fn, offsets, extra):
			if box.has_point(p):
				selected_army_ids.append(str(army.get("id", "")))
				break
	for fi in range(sim.fleets.size()):
		var fleet: Dictionary = sim.fleets[fi]
		var node: String = str(fleet.get("node", ""))
		if not MilitaryEngine.SEA_NODES.has(node):
			continue
		for p2 in _unit_screen_positions(MilitaryEngine.SEA_NODES[node], proj_fn, offsets, Vector2.ZERO):
			if box.has_point(p2):
				selected_fleet_ids.append(str(fleet.get("id", "")))
				break
	if not selected_army_ids.is_empty():
		for i in range(sim.armies.size()):
			if str(sim.armies[i].get("id", "")) == selected_army_ids[0]:
				selected_army_idx = i
				break
	if not selected_fleet_ids.is_empty():
		for i in range(sim.fleets.size()):
			if str(sim.fleets[i].get("id", "")) == selected_fleet_ids[0]:
				selected_fleet_idx = i
				break
	notify("已框选 %d 支军团、%d 支舰队。" % [selected_army_ids.size(), selected_fleet_ids.size()])


func _deploy_selected(mode: String) -> void:
	if selected_army_ids.is_empty() and selected_fleet_ids.is_empty():
		notify("请先用左键拖动框选军团或舰队。")
		return
	if mode == "mobilize":
		sim.mobilize()
		for aid in selected_army_ids:
			sim.set_army_posture(aid, "advance")
		for fid in selected_fleet_ids:
			for f in sim.fleets:
				if str(f.get("id", "")) == fid:
					sim.order_fleet(fid, str(f.get("node", "nyc")), "escort_convoys")
					break
		notify("已总动员：所选军团转入进攻姿态，舰队执行护航任务。")
	elif mode == "defend":
		for aid in selected_army_ids:
			sim.set_army_posture(aid, "defend")
		for fid in selected_fleet_ids:
			for f in sim.fleets:
				if str(f.get("id", "")) == fid:
					sim.order_fleet(fid, str(f.get("node", "nyc")), "patrol")
					break
		notify("所选部队已就地转入防御 / 巡航姿态。")
	elif mode == "reinforce":
		var n := 0
		for aid in selected_army_ids:
			if sim.expand_formation_unit(aid, "infantry"):
				n += 1
		notify("已为 %d 支军团补充步兵营。" % n)
	_queue_ui_redraw()


func _deploy_to_target(rid: String) -> void:
	var moved := 0
	for aid in selected_army_ids:
		if sim.march_army(aid, rid):
			moved += 1
	if not selected_fleet_ids.is_empty():
		var node: String = MilitaryEngine.nearest_sea_node(sim, rid)
		for fid in selected_fleet_ids:
			if sim.order_fleet(fid, node, "patrol"):
				moved += 1
	var rn: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	notify("已向所选 %d 支部队下达前往 %s 的指令。" % [moved, rn])
	selected_army_ids.clear()
	selected_fleet_ids.clear()


func _draw_selection_overlay(prim: UIPrimitives) -> void:
	if prim == null or prim.host == null:
		return
	var host := prim.host
	if _box_selecting:
		var box := Rect2(_box_start, _box_end - _box_start).abs()
		host.draw_rect(box, Color(0.90, 0.75, 0.40, 0.12))
		host.draw_rect(box, UITheme.BRASS_BRIGHT, false, 1.6)
		for c in [box.position, Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), box.end]:
			host.draw_rect(Rect2((c as Vector2) - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), UITheme.BRASS_BRIGHT)
	var total: int = selected_army_ids.size() + selected_fleet_ids.size()
	if total > 0:
		var pr: Array = _selection_projection()
		var proj_fn: Callable = pr[0]
		var offsets: Array = pr[1]
		for ai in range(sim.armies.size()):
			var aid: String = str(sim.armies[ai].get("id", ""))
			if not (aid in selected_army_ids):
				continue
			var rid: String = str(sim.armies[ai].get("state", ""))
			if not sim.regions_meta.has(rid):
				continue
			var c: Array = sim.regions_meta[rid].get("center", [])
			if c.size() < 2:
				continue
			var extra := Vector2(float(ai % 2) * 24.0 - 12.0, -20.0 - float(int(ai / 2)) * 16.0)
			for p in _unit_screen_positions(Vector2(float(c[0]), float(c[1])), proj_fn, offsets, extra):
				host.draw_rect(Rect2((p as Vector2) - Vector2(21.0, 12.0), Vector2(42.0, 23.0)), UITheme.BRASS_BRIGHT, false, 1.8)
		for fi in range(sim.fleets.size()):
			var fid: String = str(sim.fleets[fi].get("id", ""))
			if not (fid in selected_fleet_ids):
				continue
			var node: String = str(sim.fleets[fi].get("node", ""))
			if not MilitaryEngine.SEA_NODES.has(node):
				continue
			for p2 in _unit_screen_positions(MilitaryEngine.SEA_NODES[node], proj_fn, offsets, Vector2.ZERO):
				host.draw_circle(p2, 14.0, UITheme.BLUE, false, 1.8)
	if total > 0 or _awaiting_deploy_target:
		var vw := size.x if size.x > 0.0 else 1600.0
		var vh := size.y if size.y > 0.0 else 1000.0
		var bar := Rect2(vw * 0.5 - 318.0, vh - 122.0, 636.0, 44.0)
		prim.panel(bar, UITheme.PANEL_GLASS, UITheme.BRASS)
		var lbl: String = "已框选 %d 军团 / %d 舰队" % [selected_army_ids.size(), selected_fleet_ids.size()]
		if _awaiting_deploy_target:
			lbl = "指定进军目标：点击地图上的州（Esc 取消）"
		prim.text(lbl, bar.position + Vector2(12.0, 27.0), 11, UITheme.BRASS_BRIGHT, "display")
		var bx := bar.position.x + 208.0
		var by := bar.position.y + 8.0
		prim.button(Rect2(bx, by, 100.0, 28.0), "动员出征", false, "deploy_selected", ["mobilize"], "所选军团转入进攻姿态、舰队护航", "", 10, "primary")
		prim.button(Rect2(bx + 106.0, by, 100.0, 28.0), "就地驻防", false, "deploy_selected", ["defend"], "所选部队就地转入防御 / 巡航", "", 10, "secondary")
		prim.button(Rect2(bx + 212.0, by, 100.0, 28.0), "补充兵员", false, "deploy_selected", ["reinforce"], "为所选军团补充步兵营", "", 10, "secondary")
		prim.button(Rect2(bx + 318.0, by, 100.0, 28.0), "指定目标", _awaiting_deploy_target, "arm_deploy_target", [], "随后点击地图州域下达进军指令", "", 10, "default" if _awaiting_deploy_target else "secondary")


func _map_surface(point: Vector2) -> bool:
	if ui_v2 != null and ui_v2.is_point_blocked(point):
		return false
	var vw := size.x if size.x > 0.0 else 1600.0
	var vh := size.y if size.y > 0.0 else 1000.0
	if ui_v2 != null and ui_v2.native_hud_active:
		if not ui_v2.native_drawers_active and tab != "overview" and TabHelpers.drawer_rect(Vector2(vw, vh)).has_point(point):
			return false
		return true
	if point.y < 78.0 or point.x < 56.0:
		return false
	if HUD.outliner_toggle_rect(vw).grow(2.0).has_point(point):
		return false
	var drawer_open: bool = tab != "overview"
	if HUD.lens_dock_rect(vw, vh, right_panel_open, drawer_open).grow(2.0).has_point(point):
		return false
	var st := HUD.status_rect(vw, vh, right_panel_open, drawer_open)
	if Rect2(st.position.x, st.position.y - 2.0, st.size.x, st.size.y + 12.0).has_point(point):
		return false
	if toast_time > 0.0 and toast != "" and Rect2(st.position.x, st.position.y - 44.0, st.size.x, 44.0).has_point(point):
		return false
	if tab != "overview" and TabHelpers.drawer_rect(Vector2(vw, vh)).has_point(point):
		return false
	if right_panel_open and Outliner.panel_rect(vw, vh).has_point(point):
		return false
	return true


func _dispatch_action(action: String, args: Array) -> void:
	MainActionDispatcher.dispatch(self, action, args)


func switch_tab(value: String) -> void:
	var prev := tab
	tab = value
	if ui_v2 != null and ui_v2.sync_tab_drawer(value):
		focused_button = -1
		_queue_ui_redraw()
		return
	if value != "overview":
		_drawer_render_tab = value
		if prev == "overview":
			_drawer_anim = maxf(_drawer_anim, 0.35)
			_drawer_tab_fade = 0.65
		elif prev != value:
			_drawer_anim = maxf(_drawer_anim, 0.90)
			_drawer_tab_fade = 0.30
	focused_button = -1
	_queue_ui_redraw()


func set_layer(value: String) -> void:
	if atlas != null:
		atlas.layer = value
		_last_cam_sig = _map_sig()
		atlas.sync_stage()
	queue_redraw()


func change_zoom(amount: float) -> void:
	if atlas != null:
		var ctr := size * 0.5 if size.x > 0.0 else Vector2(800.0, 500.0)
		atlas.smooth_zoom_at(amount, ctr)
		_last_cam_sig = _map_sig()
	queue_redraw()


func reset_camera() -> void:
	if atlas != null:
		atlas.smooth_reset_camera()
		_last_cam_sig = _map_sig()
	queue_redraw()


func toggle_right_panel() -> void:
	right_panel_open = not right_panel_open
	if atlas != null:
		atlas.invalidate_labels()
	_queue_ui_redraw()
	queue_redraw()


func toggle_observer_mode() -> void:
	observer_mode = not observer_mode
	sim.observer_mode = observer_mode
	if observer_mode:
		sim.tick_observer_ai()
		if modal in ["event", "civil_war_crisis", "war_treaty"]:
			modal = ""
			_closing_modal = ""
			_modal_anim = 0.0
		notify_routine("已开启观战模式：AI 将自动处理研发、建造、立法与事件。")
	else:
		notify_routine("已关闭观战模式：恢复玩家手动全面执政。")
	_queue_ui_redraw()


func _has_pending_crisis() -> bool:
	return sim.get("civil_war_crisis") is Dictionary and bool(sim.civil_war_crisis.get("pending_choice", false))


## 有二级页面/模态打开时，暂停与变速只改变时间状态，绝不能用自动事件弹窗替换掉当前窗口。
func _auto_modal_allowed() -> bool:
	if modal != "":
		return false
	if ui_v2 != null and ui_v2.drawer_host != null and ui_v2.drawer_host.is_drawer_open():
		return false
	return true


func _defer_pending_modal() -> void:
	paused = true
	speed = 0
	elapsed = 0.0
	notify("待决国政事件已挂起；关闭当前窗口后再处理，不会打断已打开的页面。")
	_queue_ui_redraw()


func set_speed(value: int) -> void:
	if observer_mode and (not sim.active_event.is_empty() or _has_pending_crisis()):
		sim.observer_mode = true
		sim.tick_observer_ai()
	if not sim.active_event.is_empty() or _has_pending_crisis():
		if _auto_modal_allowed():
			open_modal("event" if not sim.active_event.is_empty() else "civil_war_crisis")
		else:
			_defer_pending_modal()
		return
	if value <= 0:
		paused = true
	else:
		sim_speed = clampi(value, 1, SPEED_MULTIPLIERS.size())
	speed = 0 if paused else sim_speed
	elapsed = 0.0
	_queue_ui_redraw()


func speed_multiplier() -> float:
	return float(SPEED_MULTIPLIERS[clampi(sim_speed, 1, SPEED_MULTIPLIERS.size()) - 1])


func toggle_pause() -> void:
	if observer_mode and (not sim.active_event.is_empty() or _has_pending_crisis()):
		sim.observer_mode = true
		sim.tick_observer_ai()
	if not sim.active_event.is_empty() or _has_pending_crisis():
		if _auto_modal_allowed():
			open_modal("event" if not sim.active_event.is_empty() else "civil_war_crisis")
		else:
			_defer_pending_modal()
		return
	paused = not paused
	speed = 0 if paused else sim_speed
	if not paused:
		opening_brief_dismissed = true
	elapsed = 0.0
	_queue_ui_redraw()


func advance_day() -> void:
	if observer_mode and (not sim.active_event.is_empty() or _has_pending_crisis()):
		sim.observer_mode = true
		sim.tick_observer_ai()
	if not sim.active_event.is_empty():
		open_modal("event")
		return
	if _has_pending_crisis():
		open_modal("civil_war_crisis")
		return
	paused = true
	speed = 0
	elapsed = 0.0
	_step_day()
	if atlas != null:
		var sig_d := _map_sig()
		if sig_d != _last_cam_sig:
			_last_cam_sig = sig_d
			atlas.sync_stage()
	_queue_ui_redraw()


func advance_week() -> void:
	if observer_mode and (not sim.active_event.is_empty() or _has_pending_crisis()):
		sim.observer_mode = true
		sim.tick_observer_ai()
	if not sim.active_event.is_empty():
		open_modal("event")
		return
	if _has_pending_crisis():
		open_modal("civil_war_crisis")
		return
	paused = true
	speed = 0
	elapsed = 0.0
	_step_week()
	if atlas != null:
		var sig_w := _map_sig()
		if sig_w != _last_cam_sig:
			_last_cam_sig = sig_w
			atlas.sync_stage()
	_queue_ui_redraw()


func _on_week_settled() -> void:
	if not sim.pending_migration_notices.is_empty():
		var notice: Dictionary = sim.pending_migration_notices[sim.pending_migration_notices.size() - 1]
		sim.pending_migration_notices.clear()
		migration_banner = notice
		migration_banner_time = 9.0
		notify("大规模移民潮：源自%s的%s民众涌入【%s】(+%.1f千/周 · %d周)" % [str(notice.get("origin_name", "")), str(notice.get("culture_zh", "")), str(notice.get("target_name", "")), float(notice.get("weekly_k", 0.0)), int(notice.get("weeks", 12))])
	if not sim.active_event.is_empty():
		open_modal("event")
	elif _has_pending_crisis():
		open_modal("civil_war_crisis")


func _step_day(defer_ui: bool = false) -> bool:
	if observer_mode:
		sim.observer_mode = true
	var settled: bool = sim.tick_day()
	if settled:
		_on_week_settled()
		if sim.week > 0 and sim.week % 13 == 0:
			if not sim.save_game_async("user://autosave.json", true):
				notify(sim.last_error)
	if observer_mode and (not sim.active_event.is_empty() or _has_pending_crisis() or not sim.pending_treaty.is_empty()):
		sim.tick_observer_ai()
	if not sim.pending_treaty.is_empty() and modal == "":
		open_modal("war_treaty")
	if not defer_ui:
		_queue_ui_redraw()
	return settled


func _step_week() -> void:
	for _i in range(7):
		if not sim.active_event.is_empty() or _has_pending_crisis() or not sim.pending_treaty.is_empty() or modal not in ["", "country_overview", "state_overview", "strait_detail"]:
			break
		_step_day(true)
	_queue_ui_redraw()
	if ui_v2 != null and ui_v2.has_method("on_week_tick"):
		# 打开中的抽屉面板随周结算刷新数据行（签名门控在 ui_root 内）。
		ui_v2.on_week_tick(int(sim.week))


func notify(message: String) -> void:
	toast = message
	toast_time = 4.5
	if ui_v2 != null and ui_v2.has_method("push_toast") and message.strip_edges() != "":
		ui_v2.push_toast(message, "auto", 3.4)
	queue_redraw()


func notify_routine(message: String) -> void:
	if ui_v2 != null and ui_v2.has_method("push_toast") and message.strip_edges() != "":
		ui_v2.push_toast(message, "success", 2.2)
	queue_redraw()


func save_campaign() -> void:
	if not campaign_started:
		notify("游戏尚未开始，无可保存。")
		return
	notify("游戏已保存 · " + sim.date_text() if sim.save_game() else sim.last_error)


func _reset_pagination() -> void:
	build_page = 0
	market_page = 0
	politics_page = 0
	decree_state_page = 0
	tech_page = 0
	tech_scroll_x = 0.0
	tech_scroll_y = 0.0
	selected_tech_id = _default_tech_for_branch(tech_filter)
	company_page = 0
	decision_page = 0
	dip_page = 0
	sub_page = 0
	fdi_page = 0
	colony_page = 0
	journal_page = 0
	country_page = 0
	budget_page = 0
	agitator_page = 0
	active_ag_page = 0
	pop_ig_page = 0
	inst_page = 0
	bloc_prin_page = 0
	bloc_cand_page = 0
	hotspot_page = 0
	macro_state_page = 0
	national_bld_page = 0
	build_queue_page = 0
	forex_page = 0
	zone_page = 0
	march_target_page = 0
	fleet_node_page = 0
	modal_list_page = 0
	modal_buildings_page = 0
	modal_market_page = 0
	ally_page = 0
	commander_page = 0
	rank_page = 0
	build_view = "state"


func load_campaign(path: String = "user://campaign.json") -> void:
	if sim.load_game(path):
		_reset_pagination()
		selected_army_ids.clear()
		selected_fleet_ids.clear()
		_awaiting_deploy_target = false
		_awaiting_colony_target = false
		colony_targets.clear()
		_box_selecting = false
		inspected_country = ""
		inspected_region = ""
		campaign_started = true
		opening_brief_dismissed = true
		preview_country = sim.player
		modal = ""
		_closing_modal = ""
		_modal_anim = 0.0
		migration_banner = {}
		migration_banner_time = 0.0
		paused = true
		speed = 0
		if tooltips != null:
			tooltips.clear()
		if atlas != null:
			atlas.selected_id = ""
			atlas.selected_country = ""
			atlas.hover_id = ""
			atlas.hover_country = ""
			atlas.countries = sim.countries
			atlas.invalidate_territory()
			_last_cam_sig = _map_sig()
			atlas.sync_stage()
		if ui_v2 != null and ui_v2.drawer_host != null:
			ui_v2.drawer_host.close_all()
		if not sim.active_event.is_empty():
			open_modal("event")
		elif _has_pending_crisis():
			open_modal("civil_war_crisis")
		elif not sim.pending_treaty.is_empty():
			open_modal("war_treaty")
		notify("已读取存档 · " + sim.country_name() + " · " + sim.date_text())
	else:
		notify(sim.last_error)


func open_modal(value: String) -> void:
	if not (value in ["country_overview", "state_overview", "strait_detail"]):
		paused = true
		speed = 0
	var viewport := get_viewport()
	var focus_owner: Control = viewport.gui_get_focus_owner() if viewport != null else null
	if focus_owner != null:
		focus_owner.release_focus()
	if tooltips != null:
		tooltips.clear()
	if value == "country_select":
		if ui_v2 != null and ui_v2.drawer_host != null:
			ui_v2.drawer_host.close_all()
		if preview_country == "" or not sim.countries.has(preview_country):
			preview_country = sim.player
	if atlas != null and (atlas.hover_id != "" or atlas.hover_country != "" or value == "country_select"):
		# 弹窗遮住地图后悬停高亮不再有意义；选国弹窗时改为全国高亮。
		atlas.hover_id = ""
		atlas.hover_country = ""
		if value == "country_select":
			atlas.selected_id = ""
			atlas.selected_country = preview_country
		atlas.queue_overlay_redraw(value == "country_select")
	var was_open := modal != ""
	modal = value
	_closing_modal = ""
	_modal_anim = 0.85 if was_open else maxf(_modal_anim, 0.42)
	focused_button = -1
	_queue_ui_redraw()


func open_country_modal(cid: String) -> void:
	if cid == "" or not sim.countries.has(cid):
		return
	inspected_country = cid
	modal_country_tab = "overview"
	modal_list_page = 0
	modal_state_detail_bid = ""
	if atlas != null:
		atlas.selected_id = ""
		atlas.selected_country = cid
		atlas.queue_overlay_redraw(true)
	if ui_v2 != null and ui_v2.native_drawers_active:
		ui_v2.open_country_panel(cid, true)
		_queue_ui_redraw()
		return
	open_modal("country_overview")


func open_state_modal(rid: String) -> void:
	if rid == "" or not sim.regions_meta.has(rid):
		return
	inspected_region = rid
	modal_state_tab = "buildings"
	modal_state_bld_filter = "all"
	modal_list_page = 0
	modal_buildings_page = 0
	modal_market_page = 0
	modal_state_detail_bid = ""
	if atlas != null and (rid != atlas.selected_id or atlas.selected_country != ""):
		atlas.selected_country = ""
		atlas.selected_id = rid
		# 不消费签名：让 _process 的签名路径触发 sync_stage 重建选中高亮。
		atlas.queue_overlay_redraw(true)
	if ui_v2 != null and ui_v2.native_drawers_active:
		ui_v2.open_state_panel(rid, true)
		_queue_ui_redraw()
		return
	open_modal("state_overview")


func _batch_build_count() -> int:
	return 5 if Input.is_key_pressed(KEY_SHIFT) else 1


func _handle_ui_wheel(point: Vector2, delta: int) -> bool:
	if modal in ["state_overview", "country_overview"]:
		if modal == "country_overview" or modal_state_detail_bid == "":
			# 按当前可见的分页上下文滚动对应页码（页码在滚动处就地钳制，不在绘制中改写）。
			if modal == "state_overview" and str(modal_state_tab) == "market":
				modal_market_page = maxi(0, modal_market_page + delta * 2)
			elif modal == "state_overview" and str(modal_state_tab) == "buildings":
				modal_buildings_page = maxi(0, modal_buildings_page + delta)
			else:
				modal_list_page = maxi(0, modal_list_page + delta * 2)
			_queue_ui_redraw()
		return true
	if modal == "country_select":
		if point.x < 460.0:
			country_page = maxi(0, country_page + delta)
			_queue_ui_redraw()
			return true
		return false
	if modal != "":
		return true
	var vw_s := size if size.x > 0.0 else Vector2(1600.0, 1000.0)
	if tab != "overview" and TabHelpers.page_rect(vw_s).has_point(point):
		var sr := TabHelpers.side_rect(vw_s)
		var in_side := sr.size.x > 10.0 and sr.has_point(point)
		match tab:
			"construction":
				if in_side:
					build_queue_page = maxi(0, build_queue_page + delta)
				elif build_view == "macro":
					macro_state_page = maxi(0, macro_state_page + delta)
				elif build_view == "national":
					national_bld_page = maxi(0, national_bld_page + delta)
				else:
					build_page = maxi(0, build_page + delta)
			"market":
				if market_view == "goods":
					market_page = maxi(0, market_page + delta * 2)
				elif market_view == "partners":
					market_page = maxi(0, market_page + delta)
				elif market_view == "forex":
					if in_side:
						zone_page = maxi(0, zone_page + delta)
					else:
						forex_page = maxi(0, forex_page + delta)
				elif market_view in ["budget", "monetary"]:
					budget_page = maxi(0, budget_page + delta)
			"politics":
				if politics_view == "laws":
					politics_page = maxi(0, politics_page + delta)
				elif politics_view == "coalition":
					inst_page = maxi(0, inst_page + delta)
				elif politics_view == "decrees":
					if in_side:
						decree_state_page = maxi(0, decree_state_page + delta * 2)
					else:
						politics_page = maxi(0, politics_page + delta)
				elif politics_view == "parties":
					politics_page = maxi(0, politics_page + delta)
			"population":
				if society_view == "agitators":
					agitator_page = maxi(0, agitator_page + delta)
				else:
					pop_ig_page = maxi(0, pop_ig_page + delta)
			"technology":
				if progress_view == "tech":
					tech_scroll_y = clampf(tech_scroll_y + float(delta) * 90.0, 0.0, 2600.0)
				elif progress_view == "companies":
					company_page = maxi(0, company_page + delta)
				elif progress_view == "decisions":
					decision_page = maxi(0, decision_page + delta)
			"diplomacy":
				if dip_view == "countries":
					dip_page = maxi(0, dip_page + delta * 2)
				elif dip_view == "subjects":
					if in_side:
						fdi_page = maxi(0, fdi_page + delta)
					else:
						sub_page = maxi(0, sub_page + delta)
				elif dip_view == "colonies":
					colony_page = maxi(0, colony_page + delta)
				elif dip_view == "treaty_desk" and not in_side:
					treaty_partner_page = maxi(0, treaty_partner_page + delta)
				elif dip_view == "blocs" or dip_view == "bloc":
					if in_side:
						bloc_cand_page = maxi(0, bloc_cand_page + delta)
					else:
						bloc_prin_page = maxi(0, bloc_prin_page + delta)
			"military":
				if military_view == "commanders":
					commander_page = maxi(0, commander_page + delta)
				elif military_view == "fleets":
					fleet_node_page = maxi(0, fleet_node_page + delta)
				elif military_view == "armies":
					march_target_page = maxi(0, march_target_page + delta)
				else:
					if not sim.conflict.state.is_empty():
						ally_page = maxi(0, ally_page + delta)
					else:
						hotspot_page = maxi(0, hotspot_page + delta)
			"journal":
				journal_page = maxi(0, journal_page + delta * (2 if journal_view == "chronicle" else 1))
			"statistics":
				if rank_mode == "goods_crowns":
					var g_max: int = int(get_meta("_goods_max_page")) if has_meta("_goods_max_page") else 10
					rank_page = clampi(rank_page + delta, 0, g_max)
				else:
					var r_max: int = int(get_meta("_stats_max_row")) if has_meta("_stats_max_row") else maxi(0, sim.countries.size() - 10)
					rank_page = clampi(rank_page + delta * 5, 0, r_max)
		_drawer_tab_fade = minf(_drawer_tab_fade, 0.85)
		_queue_ui_redraw()
		return true
	return false


func modal_build(rid: String, bid: String) -> void:
	build_in_region(rid, bid)


func build_in_region(rid: String, bid: String) -> void:
	var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	var want: int = _batch_build_count()
	var queued_cnt: int = 0
	for _i in range(want):
		if sim.enqueue(rid, bid, rname):
			queued_cnt += 1
		else:
			break
	if queued_cnt > 1:
		notify_routine("已将 %s ×%d 加入建造队列 (%s)。" % [bname, queued_cnt, rname])
	elif queued_cnt == 1:
		notify_routine("已将 " + bname + " 加入建造队列 (" + rname + ")。")
	else:
		notify(sim.last_error)


func _notify_pm_change(rid: String, bid: String, method: String) -> void:
	var spm: Dictionary = Data.sector_pm_info(bid, method)
	var pname: String = str(spm.get("name", Data.PRODUCTION_METHODS.get(method, {}).get("name", method)))
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	var rq: Dictionary = sim.queued_refit_project(rid, bid) if sim.has_method("queued_refit_project") else {}
	if not rq.is_empty() and str(rq.get("target_pm", "")) == method:
		var wk: int = int(rq.get("weeks", 1))
		var rcost: float = float(rq.get("cost", 0.0))
		var cost_s: String = (" · 改装费 %s" % UITheme.money(rcost)) if rcost > 0.0 else ""
		notify_routine("已将 %s 的 %s 列入「改装」队列 → %s（约 %d 周%s）。" % [rname, bname, pname, wk, cost_s])
	elif int(sim.buildings.get(rid, {}).get(bid, 0)) <= 0:
		notify_routine("%s 的 %s 默认生产方式已设为「%s」。" % [rname, bname, pname])
	else:
		notify_routine("已取消 %s 的 %s 改装排期，维持现行「%s」。" % [rname, bname, pname])
	if ui_v2 != null:
		ui_v2.refresh_chrome(true)


func batch_set_method(bid: String, method: String) -> void:
	var spm: Dictionary = Data.sector_pm_info(bid, method)
	var pname: String = str(spm.get("name", Data.PRODUCTION_METHODS.get(method, {}).get("name", method)))
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	var queued_cnt: int = 0
	var cancelled_cnt: int = 0
	var last_err: String = ""
	for rid_v in sim.owners:
		var rid: String = str(rid_v)
		if str(sim.owners[rid]) != sim.player:
			continue
		if int(sim.buildings.get(rid, {}).get(bid, 0)) <= 0:
			continue
		var had_refit: bool = sim.queued_refit_index(rid, bid) >= 0 if sim.has_method("queued_refit_index") else false
		var cur_pm: String = str(sim.production_methods.get(rid, {}).get(bid, "basic"))
		if sim.set_production_method(rid, bid, method, false, true):
			if method == cur_pm and had_refit:
				cancelled_cnt += 1
			else:
				queued_cnt += 1
		elif sim.last_error != "":
			last_err = sim.last_error
	if queued_cnt > 0 or cancelled_cnt > 0:
		sim.recalculate(false, false)
		if ui_v2 != null:
			ui_v2.refresh_chrome(true)
		if queued_cnt > 0:
			notify_routine("已将全国 %d 个州的 %s 列入「改装」队列 →「%s」。" % [queued_cnt, bname, pname])
		else:
			notify_routine("已取消全国 %d 个州的 %s 改装排期，维持「%s」。" % [cancelled_cnt, bname, pname])
	else:
		notify(last_err if last_err != "" else "当前没有在役的%s需要改装。" % bname)


func _first_macro_building_for_cat(cat: String) -> String:
	var fallback := ""
	for bid in Data.BUILDINGS:
		var spec: Dictionary = Data.BUILDINGS[bid]
		if str(spec.get("group", "")) != cat:
			continue
		if str(bid) == "monument_canal":
			continue
		if bool(spec.get("monument", false)) and not Data.wonder_eligible(sim, str(bid), spec):
			continue
		if fallback == "":
			fallback = str(bid)
		var req_t: String = str(spec.get("tech", ""))
		if req_t == "" or sim.completed_tech.has(req_t):
			return str(bid)
	return fallback


func open_macro_for_good(gid: String) -> void:
	var best_bid := ""
	var best_score := -1.0
	for bid in Data.BUILDINGS:
		var spec: Dictionary = Data.BUILDINGS[bid]
		var out_d: Dictionary = spec.get("out", {})
		if not out_d.has(gid):
			continue
		var amt: float = float(out_d[gid])
		var req_t: String = str(spec.get("tech", ""))
		var unlocked: bool = req_t == "" or sim.completed_tech.has(req_t)
		var score: float = amt + (1000.0 if unlocked else 0.0)
		if score > best_score:
			best_score = score
			best_bid = str(bid)
	if best_bid == "":
		notify("「%s」暂无可直接新建的专属产线建筑。" % str(Data.GOODS.get(gid, {}).get("name", gid)))
		return
	macro_bid = best_bid
	macro_cat = str(Data.BUILDINGS[best_bid].get("group", "工业"))
	build_view = "macro"
	macro_state_page = 0
	if tab != "construction":
		switch_tab("construction")
	else:
		_drawer_tab_fade = minf(_drawer_tab_fade, 0.45)
		_queue_ui_redraw()
	var gname: String = str(Data.GOODS.get(gid, {}).get("name", gid))
	var bname: String = str(Data.BUILDINGS[best_bid].get("name", best_bid))
	notify_routine("已定位「%s」主产建筑：%s — 请直接点州右侧「+ 建造」扩产" % [gname, bname])


func modal_demolish(rid: String, bid: String) -> void:
	var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	var cur_lvl := int(sim.buildings.get(rid, {}).get(bid, 0))
	if cur_lvl > 0:
		if sim.demolish_building(rid, bid):
			notify_routine("已拆除 1 级 " + bname + " (" + rname + ")。")
		else:
			notify(sim.last_error)
	elif sim.cancel_latest_building_queue(rid, bid):
		notify_routine("已撤回 1 项 " + bname + " 建造排期 (" + rname + ")。")
	else:
		notify(sim.last_error if sim.last_error != "" else "当前无已建成等级或排队工程可拆除。")


func modal_cancel_queue(rid: String, bid: String) -> void:
	var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	if sim.cancel_latest_building_queue(rid, bid):
		notify_routine("已撤回 1 项 " + bname + " 建造排期（80% 未耗资金按原付款方退还）(" + rname + ")。")
	else:
		notify("未找到可撤回的施工排期。")


func modal_privatize(rid: String, bid: String) -> void:
	if sim.privatize(rid, bid):
		notify_routine("已于 " + str(sim.regions_meta.get(rid, {}).get("name", rid)) + " 私有化 1 级国有产业。")
	else:
		notify(sim.last_error)


func modal_toggle_subsidy(rid: String, bid: String) -> void:
	if sim.toggle_subsidy(rid, bid):
		var on: bool = sim.is_building_subsidized(rid, bid)
		notify_routine(("已开启" if on else "已取消") + str(Data.BUILDINGS.get(bid, {}).get("name", bid)) + "财政补贴")
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func modal_toggle_subsidy_all(bid: String) -> void:
	var changed: int = sim.toggle_subsidy_all(bid)
	var bname: String = str(Data.BUILDINGS.get(bid, {}).get("name", bid))
	if changed > 0:
		notify_routine("已为全国 %d 州『%s』开启财政补贴" % [changed, bname])
		_queue_ui_redraw()
	elif changed < 0:
		notify_routine("已取消全国 %d 州『%s』的财政补贴" % [-changed, bname])
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func modal_nationalize(rid: String, bid: String, compensate: bool = true) -> void:
	if sim.nationalize(rid, bid, compensate):
		notify_routine(("已赎买国有化 1 级" if compensate else "已强制没收 1 级") + str(Data.BUILDINGS.get(bid, {}).get("name", bid)))
	else:
		notify(sim.last_error)


func set_gov_wage(level: int) -> void:
	if sim.set_gov_wage_level(level):
		notify_routine("公务人员薪资已调至：" + str(sim.gov_wage_spec().get("name", "")))
	else:
		notify(sim.last_error)


func set_mil_wage(level: int) -> void:
	if sim.set_mil_wage_level(level):
		notify_routine("军事人员军饷已调至：" + str(sim.mil_wage_spec().get("name", "")))
	else:
		notify(sim.last_error)


func toggle_party_gov(party_id: String) -> void:
	if sim.toggle_party_in_government(party_id):
		notify_routine("执政党派联盟已调整 · 合法性 %d%%" % sim.legitimacy())
	else:
		notify(sim.last_error)


func campaign_boost(party_id: String) -> void:
	if sim.campaign_boost_party(party_id):
		notify_routine("竞选造势已展开（-10 权威，政党选战势头 +12%）。")
	else:
		notify(sim.last_error)


func replace_ig_leader(group_name: String) -> void:
	if sim.replace_ig_leader(group_name):
		notify_routine("已更换『%s』集团领袖（-20 权威）。" % group_name)
	else:
		notify(sim.last_error)


func resolve_civil_war(choice: String) -> void:
	var res: Dictionary = sim.resolve_civil_war_crisis(choice)
	if bool(res.get("success", false)):
		if modal == "civil_war_crisis":
			_closing_modal = modal
			modal = ""
			focused_button = -1
		if atlas != null:
			atlas.countries = sim.countries
			atlas.invalidate_territory()
			atlas.sync_stage()
		_queue_ui_redraw()
		notify(str(res.get("message", "危机已处置。")))
	else:
		notify(str(res.get("message", sim.last_error)))


func modal_set_method(rid: String, bid: String, method: String) -> void:
	if sim.set_production_method(rid, bid, method):
		_notify_pm_change(rid, bid, method)
	else:
		notify(sim.last_error)


func modal_foreign_invest(target_cid: String, rid: String, bid: String) -> void:
	if sim.foreign_invest(target_cid, rid, bid):
		notify_routine("已向 " + str(sim.regions_meta.get(rid, {}).get("name", rid)) + " 跨境直接投资 1 级" + str(Data.BUILDINGS.get(bid, {}).get("name", bid)) + "。")
	else:
		notify(sim.last_error)


func close_modal() -> void:
	if modal == "country_select" and not campaign_started:
		notify("请先选择一个国家以开始游戏")
		return
	if modal == "civil_war_crisis" and _has_pending_crisis():
		notify("请先对革命或分离主义危机做出抉择")
		return
	if modal == "war_treaty":
		# 背景/ESC 关闭 = 拒绝条款。内联与 reject_treaty 完全一致的拒绝逻辑
		#（含敌战支持地板与通知）。绝不能在此调 reject_treaty()——其收尾回关
		# close_modal 会与本分支形成 close_modal ↔ reject_treaty 无限递归，
		# 且签署和约的收尾同样经过 close_modal（会把刚签的和约误拒）。
		if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "settlement":
			sim.conflict.state["phase"] = "war"
			sim.conflict.state["escalation_phase"] = "war"
			sim.conflict.state["enemy_support"] = maxf(float(sim.conflict.state.get("enemy_support", 0.0)), 18.0)
		sim.pending_treaty = {}
		_closing_modal = modal
		modal = ""
		focused_button = -1
		if tooltips != null:
			tooltips.clear()
		notify_routine("拒绝和约条款，战争继续。")
		_queue_ui_redraw()
		return
	if modal == "state_overview" and modal_state_detail_bid != "":
		modal_state_detail_bid = ""
		_queue_ui_redraw()
		return
	if modal != "":
		_closing_modal = modal
	modal = ""
	focused_button = -1
	if tooltips != null:
		tooltips.clear()
	if ui_v2 != null:
		ui_v2.sync_modal("")
	if atlas != null and (atlas.hover_id != "" or atlas.selected_country != "" or atlas.hover_country != ""):
		# 关闭动画期间面板仍在视觉上遮住地图：先清掉悬停与选国高亮，
		# 待淡出结束、面板消失后再由鼠标移动重新拾取。
		atlas.hover_id = ""
		atlas.selected_country = ""
		atlas.hover_country = ""
		atlas.queue_overlay_redraw(true)
	_queue_ui_redraw()


func start_country(id: String) -> void:
	if bool(sim.countries.get(id, {}).get("decentralized", false)):
		notify("松散部落不可直接执政，请选择主权国家开局。")
		return
	sim.reset(id)
	sim.observer_mode = observer_mode
	_reset_pagination()
	selected_army_ids.clear()
	selected_fleet_ids.clear()
	_awaiting_deploy_target = false
	_awaiting_colony_target = false
	colony_targets.clear()
	_box_selecting = false
	inspected_country = ""
	inspected_region = ""
	campaign_started = true
	opening_brief_dismissed = true
	preview_country = id
	paused = true
	speed = 0
	elapsed = 0.0
	if ui_v2 != null and ui_v2.drawer_host != null:
		ui_v2.drawer_host.close_all()
	if atlas != null:
		atlas.countries = sim.countries
		atlas.selected_id = ""
		atlas.selected_country = ""
		atlas.hover_id = ""
		atlas.hover_country = ""
		atlas.invalidate_territory()
		atlas.focus_country(id)
		atlas.queue_overlay_redraw(true)
		_last_cam_sig = _map_sig()
	tab = "overview"
	_drawer_render_tab = "overview"
	_drawer_anim = 0.0
	modal = ""
	_closing_modal = ""
	_modal_anim = 0.0
	migration_banner = {}
	migration_banner_time = 0.0
	focused_button = -1
	if tooltips != null:
		tooltips.clear()
	_queue_ui_redraw()


func new_campaign() -> void:
	start_country(sim.player)


func _target_owned_region() -> String:
	return TabHelpers.target_region_id(sim, atlas)


func build(building: String) -> void:
	var rid := _target_owned_region()
	var region: Dictionary = atlas.find_region(rid) if atlas != null else {"id": rid, "name": rid}
	if region.is_empty():
		notify("请先在地图上选择一个本国地区。")
		return
	var want: int = _batch_build_count()
	var queued_cnt: int = 0
	for _i in range(want):
		if sim.enqueue(region.id, building, region.name):
			queued_cnt += 1
		else:
			break
	if queued_cnt > 1:
		notify_routine("%s · %s ×%d 已加入建造队列" % [region.name, Data.BUILDINGS[building].name, queued_cnt])
	elif queued_cnt == 1:
		notify_routine(region.name + " · " + Data.BUILDINGS[building].name + " 已加入建造队列")
	else:
		notify(sim.last_error)


func cancel_build(index: int) -> void:
	if sim.cancel_project(index):
		notify_routine("工程已取消，未消耗资金的80%已退还。")
	elif sim.last_error != "":
		notify(sim.last_error)


func toggle_gov_construction() -> void:
	var paused_now: bool = sim.toggle_gov_construction()
	notify_routine("政府建造队列已暂停（节省建材与预算支出）。" if paused_now else "政府建造队列已恢复施工。")


func move_build(index: int, delta: int, to_extreme: bool = false) -> void:
	if sim.move_build(index, delta, to_extreme):
		if to_extreme:
			notify_routine("已将该工程移至施工队列最前。" if delta < 0 else "已将该工程移至施工队列最后。")
		else:
			notify_routine("已调整施工队列优先级排序。")
		if ui_v2 != null:
			ui_v2.refresh_chrome(true)
			if ui_v2.drawer_host != null and ui_v2.drawer_host.is_drawer_open() and ui_v2.drawer_host.current_view_id == "construction" and ui_v2.construction_panel != null:
				ui_v2.construction_panel.open(false)
	elif sim.last_error != "":
		notify(sim.last_error)


func set_tariff(good: String, index: int) -> void:
	if sim.set_tariff(good, index):
		notify_routine(Data.GOODS[good].name + " 关税调整为 " + Data.TARIFF_NAMES[index])
	elif sim.last_error != "":
		notify(sim.last_error)


func privatize(building: String) -> void:
	var rid := _target_owned_region()
	if sim.privatize(rid, building):
		notify_routine("已出售一级国有产权，国库进账£%.0f，产权转入私人经营。" % (float(Data.BUILDINGS.get(building, {}).get("cost", 0.0)) * 0.5))
	else:
		notify(sim.last_error)


func set_method(building: String, method: String) -> void:
	var rid := _target_owned_region()
	if sim.set_production_method(rid, building, method):
		_notify_pm_change(rid, building, method)
	else:
		notify(sim.last_error)


func found_company(id: String) -> void:
	if sim.establish_company(id):
		notify_routine(Data.COMPANIES[id].name + " 已成立。")
	else:
		notify(sim.last_error)


func found_exchange(rid: String) -> void:
	_dispatch_action("found_exchange", [rid])


func toggle_exchange_foreign_open(ex_id: String) -> void:
	_dispatch_action("toggle_exchange_foreign_open", [ex_id])


func ipo_company(company_id: String, ex_id: String = "") -> void:
	_dispatch_action("ipo_company", [company_id, ex_id])


func buy_stock(ticker: String, shares: int) -> void:
	_dispatch_action("buy_stock", [ticker, shares])


func sell_stock(ticker: String, shares: int) -> void:
	_dispatch_action("sell_stock", [ticker, shares])


func disband_company(company_id: String) -> void:
	_dispatch_action("disband_company", [company_id])


func research_tech(tech: String) -> void:
	if sim.start_research(tech):
		selected_tech_id = tech
		notify_routine("已开始研究：" + Data.TECHS[tech].name)
	elif sim.last_error != "":
		notify(sim.last_error)


func switch_research_tech(tech: String) -> void:
	if sim.switch_research(tech):
		selected_tech_id = tech
		notify_routine("已切换主导课题：" + Data.TECHS[tech].name)
	elif sim.last_error != "":
		notify(sim.last_error)


func click_research_tech(tech: String) -> void:
	if sim.click_research(tech):
		selected_tech_id = tech
		var act_nm: String = str(Data.TECHS.get(sim.research, {}).get("name", sim.research))
		if sim.research == tech:
			notify_routine("立即开始研发：" + act_nm)
		else:
			var tgt_nm: String = str(Data.TECHS.get(tech, {}).get("name", tech))
			notify_routine("已优先研发前置 %s（并排队至 %s）" % [act_nm, tgt_nm])
	elif sim.last_error != "":
		notify(sim.last_error)


func queue_research_tech(tech: String) -> void:
	var was_empty: bool = sim.research == ""
	if sim.enqueue_research(tech):
		selected_tech_id = tech
		var tgt_nm: String = str(Data.TECHS.get(tech, {}).get("name", tech))
		if was_empty and sim.research == tech:
			notify_routine("已投入研发：" + tgt_nm)
		else:
			var q_idx: int = sim.research_queue.find(tech)
			if q_idx >= 0:
				notify_routine("已加入研究队列 #%d：%s" % [q_idx + 1, tgt_nm])
			elif sim.research == tech:
				notify_routine("当前正在研发：" + tgt_nm)
			else:
				notify_routine("已将 %s 及其前置加入研究队列" % tgt_nm)
	elif sim.last_error != "":
		notify(sim.last_error)


func _default_tech_for_branch(br: String) -> String:
	for tid in Data.TECHS:
		var spec: Dictionary = Data.TECHS[tid]
		if str(spec.get("branch", spec.get("field", ""))) == br and int(spec.get("era", 1)) == 1:
			return str(tid)
	return "mechanization"


func set_monetary_standard_action(std_id: String) -> void:
	if sim.set_monetary_standard(std_id):
		var sp: Dictionary = Data.MONETARY_STANDARDS.get(std_id, {})
		notify_routine("币制改革已颁行：" + str(sp.get("name", std_id)))
	elif sim.last_error != "":
		notify(sim.last_error)


func set_monetary_stance_action(stance_id: int) -> void:
	if sim.set_monetary_stance(stance_id):
		var sp: Dictionary = sim.monetary_stance_spec(stance_id)
		notify_routine("央行发行立场调整为：" + str(sp.get("name", stance_id)))
	elif sim.last_error != "":
		notify(sim.last_error)


func buy_forex_action(code: String, amount: float = 25000.0) -> void:
	if sim.buy_forex(code, amount):
		notify_routine("央行购汇成功：" + str(Data.WORLD_CURRENCIES.get(code, {}).get("name", code)))
	elif sim.last_error != "":
		notify(sim.last_error)


func sell_forex_action(code: String, amount: float = 25000.0) -> void:
	if sim.sell_forex(code, amount):
		notify_routine("外汇结汇入库：" + str(Data.WORLD_CURRENCIES.get(code, {}).get("name", code)))
	elif sim.last_error != "":
		notify(sim.last_error)


func redeem_forex_gold_action(code: String, amount: float = 25000.0) -> void:
	if sim.redeem_forex_gold(code, amount):
		notify_routine("外汇兑金入库：" + str(Data.WORLD_CURRENCIES.get(code, {}).get("name", code)))
	elif sim.last_error != "":
		notify(sim.last_error)


func create_currency_zone_action() -> void:
	if sim.create_currency_zone():
		var pz: Dictionary = sim.player_currency_zone()
		notify_routine("创立货币区：" + str(pz.get("name", "本国货币区")))
	elif sim.last_error != "":
		notify(sim.last_error)


func invite_currency_zone_action(target_cid: String) -> void:
	if sim.invite_currency_zone(target_cid):
		notify_routine("%s 已加入我国货币区" % sim.country_name(target_cid))
	elif sim.last_error != "":
		notify(sim.last_error)


func join_currency_zone_action(zid: String) -> void:
	if sim.join_currency_zone(zid):
		var zname: String = str(sim.currency_zones.get(zid, {}).get("name", zid))
		notify_routine("我国已加入「%s」" % zname)
	elif sim.last_error != "":
		notify(sim.last_error)


func leave_currency_zone_action() -> void:
	if sim.leave_currency_zone():
		notify_routine("已退出货币区，恢复货币独立")
	elif sim.last_error != "":
		notify(sim.last_error)


func enact(law: String) -> void:
	if sim.start_law(law):
		notify_routine("已提交议会审议：" + Data.LAWS[law].name)
	elif sim.last_error != "":
		notify(sim.last_error)


func amend_law(amendment: String) -> void:
	if sim.negotiate_law(amendment):
		notify_routine("修正案已纳入审议，支持度上升。")
	else:
		notify(sim.last_error)


func cancel_law_action() -> void:
	if sim.cancel_law():
		notify_routine("已撤回当前议案，暂停立法审议。")
	elif sim.last_error != "":
		notify(sim.last_error)


func diplomatic_action(country: String) -> void:
	var was_active: bool = str(sim.ongoing_diplomacy.get(country, {}).get("kind", "")) == "improve"
	if sim.diplomacy(country):
		notify_routine(("已撤回对 %s 的改善关系使节。" if was_active else "已向 %s 派遣持续改善关系使节（每日推进，上限+50）。") % sim.country_name(country))
	else:
		notify(sim.last_error)


func damage_relations_action(country: String) -> void:
	var was_active: bool = str(sim.ongoing_diplomacy.get(country, {}).get("kind", "")) == "damage"
	if sim.damage_relations(country):
		notify_routine(("已停止对 %s 的恶化关系行动。" if was_active else "已对 %s 启动持续恶化关系行动（每日降低好感，下限-50）。") % sim.country_name(country))
	else:
		notify(sim.last_error)


func expel_diplomats_action(country: String) -> void:
	if sim.expel_diplomats(country):
		notify_routine("已驱逐 %s 驻外使节，双边关系-20且5年内禁止改善关系。" % sim.country_name(country))
	else:
		notify(sim.last_error)


func toggle_rival_action(country: String) -> void:
	var was_rival: bool = country in sim.rivals
	if sim.toggle_rival(country):
		notify_routine(("已解除与 %s 的宿敌关系。" if was_rival else "已宣称 %s 为宿敌（+15 影响力容量上限）。") % sim.country_name(country))
	else:
		notify(sim.last_error)


func begin_play(target: String, goal: String) -> void:
	if sim.start_play(target, goal):
		notify("外交博弈已开始，四周谈判期。")
		switch_tab("military")
	else:
		notify(sim.last_error)


func mobilize() -> void:
	if sim.mobilize():
		notify_routine("军队已动员，军费上升。")
	elif sim.last_error != "":
		notify(sim.last_error)


func set_stance(stance: String) -> void:
	if sim.set_stance(stance):
		notify_routine("作战姿态已调整。")
	elif sim.last_error != "":
		notify(sim.last_error)


func set_blockade(enabled: bool) -> void:
	if sim.set_blockade(enabled):
		# 封锁标志由舰队任务支撑（tick_military 每周按任务重算）：开关须联动舰队部署，
		# 开启时把待命舰队调往封锁任务，关闭时把封锁舰队收回巡航，否则手动开关会被
		# 下一周的舰队任务重算清除。
		var deployed := 0
		for f in sim.fleets:
			var fid := str(f.get("id", ""))
			var node := str(f.get("node", "channel"))
			var on_path := not (f.get("path", []) as Array).is_empty()
			if enabled and str(f.get("mission", "")) != "blockade" and not on_path:
				if sim.order_fleet(fid, node, "blockade"):
					deployed += 1
			elif not enabled and str(f.get("mission", "")) == "blockade":
				if sim.order_fleet(fid, node, "patrol"):
					deployed += 1
		if deployed > 0:
			_queue_ui_redraw()
		if enabled:
			notify_routine("海上封锁已部署：%d支舰队执行封锁任务" % deployed)
		else:
			notify_routine("海上封锁已解除")
	elif sim.last_error != "":
		notify(sim.last_error)


func enforce_goal() -> void:
	var result = sim.enforce_goal()
	if bool(result.get("success", false)):
		_refresh_map_stage(true)
	notify(result.get("message", sim.last_error))


func make_peace() -> void:
	if sim.conflict.state.is_empty():
		notify("当前没有进行中的战争，无需缔结和约。")
		return
	if sim.pending_treaty.is_empty():
		sim.pending_treaty = sim.build_play_treaty()
	open_modal("war_treaty")


func sign_war_treaty() -> void:
	var result = sim.sign_war_treaty()
	if bool(result.get("success", false)):
		_refresh_map_stage(true)
		# 先解除 war_treaty 模态再关闭：close_modal 的 war_treaty 分支是
		# "拒绝条款"语义，签署后直接关会误拒刚签的和约。
		modal = ""
		close_modal()
	notify(result.get("message", "签订失败。"))


func reject_treaty() -> void:
	if not sim.conflict.state.is_empty() and str(sim.conflict.state.get("phase", "")) == "settlement":
		sim.conflict.state["phase"] = "war"
		sim.conflict.state["enemy_support"] = maxf(float(sim.conflict.state.get("enemy_support", 0.0)), 18.0)
	sim.pending_treaty = {}
	# 先解除 war_treaty 模态：close_modal 的 war_treaty 分支会内联拒绝，
	# 模态未解除时会双重拒绝/双重通知。
	modal = ""
	close_modal()
	notify_routine("拒绝和约条款，战争继续。")


func concede() -> void:
	var result = sim.concede()
	if bool(result.get("resolved", false)):
		_refresh_map_stage()
	notify(result.get("message", ""))


func back_down() -> void:
	var result = sim.back_down()
	if bool(result.get("success", false)):
		_refresh_map_stage()
	notify(result.get("message", ""))
	_queue_ui_redraw()


func expand_army() -> void:
	if sim.expand_army():
		notify_routine("已拨款征募 4 个旅，征兵与训练约需 4 周后成军。")
	else:
		notify(sim.last_error)


func expand_navy() -> void:
	if sim.expand_navy():
		notify_routine("已拨款订造 4 艘主力舰，约需 6 周后交付入列。")
	else:
		notify(sim.last_error)


func choose_event(option: int) -> void:
	if sim.choose_event(option):
		close_modal()
		notify_routine("决议已执行，结果已记入国家日志。")
	else:
		notify(sim.last_error)


func tax(value: int) -> void:
	var clamped: int = clampi(value, 0, Data.TAX_TIERS.size() - 1)
	sim.tax_level = clamped
	sim.recalculate()
	notify_routine("税率档位已调整为：" + str(Data.TAX_TIERS[clamped].name))


func save_and_quit() -> void:
	if sim.save_game():
		get_tree().quit()
	else:
		notify(sim.last_error)


func _refresh_map_stage(territory_changed: bool = false) -> void:
	if atlas != null:
		# 领土变动后先清掉按 owner 缓存的边界/政治色/标签，再整体同步舞台，
		# 否则割地后旧国境线与旧国旗色会一直残留。
		if territory_changed:
			atlas.invalidate_territory()
		_last_cam_sig = _map_sig()
		atlas.sync_stage()
	_queue_ui_redraw()


func set_subvention(good: String, mode: int) -> void:
	if sim.set_subvention(good, mode):
		var lbl: String = "出口补贴" if mode == 1 else ("进口补贴" if mode == -1 else "正常结算")
		notify_routine("%s 贸易调节：%s" % [Data.GOODS.get(good, {}).get("name", good), lbl])
	else:
		notify(sim.last_error)


func invite_agitator(ag_id: String) -> void:
	if sim.invite_agitator(ag_id):
		notify_routine("煽动者已入境展开社会游说。")
	else:
		notify(sim.last_error)


func exile_agitator(ag_id: String) -> void:
	if sim.exile_agitator(ag_id):
		notify_routine("已驱逐该名煽动者出境。")
	else:
		notify(sim.last_error)


func grant_agitator_leadership(ag_id: String) -> void:
	if sim.grant_agitator_leadership(ag_id):
		notify_routine("已任命煽动者为利益集团核心领袖。")
	else:
		notify(sim.last_error)


func bolster_ig(group_name: String, mode: int) -> void:
	if sim.bolster_or_suppress_ig(group_name, mode):
		notify_routine("已调整『%s』的政府政治姿态。" % group_name)
	else:
		notify(sim.last_error)


func grant_charter(company_id: String, charter_type: String) -> void:
	if sim.grant_company_charter(company_id, charter_type):
		notify_routine("商业宪章已正式颁授。")
	else:
		notify(sim.last_error)


func enact_decision(decision_id: String) -> void:
	if sim.enact_decision(decision_id):
		_refresh_map_stage()
		notify_routine("国家历史决议已付诸实施。")
	else:
		notify(sim.last_error)


func sign_treaty(target_cid: String, kind: String) -> void:
	if sim.sign_treaty(target_cid, kind):
		_refresh_map_stage()
		notify_routine("双边条约与商贸协定已更新。")
	else:
		notify(sim.last_error)


func create_bloc(identity: String) -> void:
	if sim.create_power_bloc(identity):
		_refresh_map_stage()
		notify("势力集团已成立：" + Data.BLOC_IDENTITIES.get(identity, {}).get("name", identity))
	else:
		notify(sim.last_error)


func set_bloc_principle(principle_id: String) -> void:
	if sim.set_bloc_principle(principle_id):
		_refresh_map_stage()
		notify_routine("势力集团核心信条已调整。")
	else:
		notify(sim.last_error)


func build_leverage(target_cid: String) -> void:
	if sim.build_leverage(target_cid):
		notify_routine("对%s外交杠杆增至 %.0f%%" % [sim.country_name(target_cid), float(sim.country_leverage.get(target_cid, 0.0))])
	else:
		notify(sim.last_error)


func invite_to_bloc(target_cid: String) -> void:
	if sim.invite_to_bloc(target_cid):
		_refresh_map_stage()
		notify_routine("%s已正式加入我方势力集团。" % sim.country_name(target_cid))
	else:
		notify(sim.last_error)


func change_autonomy(sub_cid: String, delta: int) -> void:
	if sim.change_subject_autonomy(sub_cid, delta):
		_refresh_map_stage()
		notify_routine("属国体制层级已更新。")
	else:
		notify(sim.last_error)


func start_colony(region_id: String) -> void:
	if sim.start_colonization(region_id):
		var sum_s: Dictionary = DiplomacyEngine.state_colony_summary(sim, region_id)
		var st_nm: String = str(sum_s.get("state_name", sim.regions_meta.get(region_id, {}).get("name", region_id)))
		var p_n: int = int(sum_s.get("parts_count", 1))
		notify_routine("殖民开拓远征队已开赴 %s 整州%s。" % [st_nm, ("（含 %d 处部落地）" % p_n) if p_n > 1 else ""])
	else:
		notify(sim.last_error)


func abandon_colony(region_id: String) -> void:
	var sum_b: Dictionary = DiplomacyEngine.state_colony_summary(sim, region_id)
	var st_nm: String = str(sum_b.get("state_name", sim.regions_meta.get(region_id, {}).get("name", region_id)))
	if sim.abandon_colony(region_id):
		notify_routine("已主动撤出 %s 整州殖民据点。" % st_nm)
	else:
		notify(sim.last_error)


func declare_interest(sr_id: String) -> void:
	if sim.declare_interest(sr_id):
		notify_routine("已在【%s】宣告国家利益（约 4 周激活）。" % Data.strategic_region_name(sr_id))
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func remove_interest(sr_id: String) -> void:
	if sim.remove_interest(sr_id):
		notify_routine("已从【%s】撤回国家战略利益。" % Data.strategic_region_name(sr_id))
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func foreign_invest_action(target_cid: String, building_id: String) -> void:
	var target_reg: String = str(sim.countries.get(target_cid, {}).get("default_region", ""))
	if sim.owners.get(target_reg, "") != target_cid:
		target_reg = ""
		for rid in sim.owners:
			if sim.owners[rid] == target_cid:
				target_reg = rid
				break
	if target_reg == "":
		notify("目标国家无可用直投地区。")
		return
	if sim.foreign_invest(target_cid, target_reg, building_id):
		notify_routine("已在%s投资兴建%s。" % [sim.country_name(target_cid), Data.BUILDINGS.get(building_id, {}).get("name", building_id)])
	else:
		notify(sim.last_error)


func toggle_gov_ig(group_name: String) -> void:
	if sim.toggle_government_ig(group_name):
		notify_routine("内阁已改组 · 合法性 %d%% (%s)" % [sim.legitimacy(), sim.legitimacy_tier()])
	else:
		notify(sim.last_error)


func change_institution(inst_id: String, delta: int) -> void:
	if sim.change_institution_level(inst_id, delta):
		var nm: String = str(Data.INSTITUTIONS.get(inst_id, {}).get("name", inst_id))
		notify_routine("%s经费已调整为 %d 档" % [nm, int(sim.institution_levels.get(inst_id, 0))])
	else:
		notify(sim.last_error)


func toggle_consumption_tax(good_id: String) -> void:
	var enabled: bool = not (good_id in sim.consumption_taxes)
	if sim.set_consumption_tax(good_id, enabled):
		var gname: String = str(Data.GOODS.get(good_id, {}).get("name", good_id))
		notify_routine(("开征" if enabled else "停征") + gname + "消费税")
	else:
		notify(sim.last_error)


func set_play_wargoal(wargoal_id: String) -> void:
	if sim.set_play_wargoal(wargoal_id):
		notify_routine("已设定外交博弈主要诉求：%s" % str(Data.WARGOALS.get(wargoal_id, {}).get("name", wargoal_id)))
	else:
		notify(sim.last_error)


func add_play_wargoal(wargoal_id: String, region: String = "") -> void:
	if sim.add_play_wargoal(wargoal_id, region):
		notify_routine("已追加战争目标：%s（恶名上升）" % sim.play_wargoal_label(sim.play_wargoals[sim.play_wargoals.size() - 1]))
	else:
		notify(sim.last_error)


func remove_play_wargoal(index: int) -> void:
	if sim.remove_play_wargoal(index):
		notify_routine("已撤回该附加战争目标。")
	else:
		notify(sim.last_error)


# 州详情弹窗里的入口：无博弈时照旧发起博弈，已有博弈则把该州追加为割地目标。
func add_state_to_play(rid: String) -> void:
	if sim.conflict.state.is_empty():
		begin_play(str(sim.owners.get(rid, "")), rid)
		return
	if sim.add_play_wargoal("conquer", rid):
		close_modal()
		notify_routine("已将该州加入本场外交博弈的割地目标。")
	else:
		notify(sim.last_error)


func sway_ally(ally_cid: String) -> void:
	if sim.sway_play_ally(ally_cid):
		notify_routine("%s已响应游说加入我方阵营。" % sim.country_name(ally_cid))
	else:
		notify(sim.last_error)


func intimidate_play() -> void:
	var res: Dictionary = sim.intimidate_play()
	_refresh_map_stage(true)
	notify(str(res.get("message", sim.last_error)))


func annex_subject(sub_cid: String) -> void:
	if sim.annex_subject(sub_cid):
		_refresh_map_stage(true)
		notify("已和平兼并附庸国 %s！" % sim.country_name(sub_cid))
	else:
		notify(sim.last_error)


func toggle_decree(region_id: String, decree_id: String) -> void:
	if sim.toggle_decree(region_id, decree_id):
		var nm: String = str(Data.DECREES.get(decree_id, {}).get("name", decree_id))
		notify("地方政令《%s》已更新。" % nm)
	else:
		notify(sim.last_error)


func march_army(army_id: String, target_rid: String) -> void:
	if sim.march_army(army_id, target_rid):
		var rname: String = str(sim.regions_meta.get(target_rid, {}).get("name", target_rid))
		var eta_days: float = 0.0
		for a in sim.armies:
			if str(a.get("id", "")) == army_id:
				eta_days = maxf(0.0, float(a.get("march_days_left", 0.0)))
				break
		notify("已下达进军指令：前往 %s，预计行军 %d 天（%.1f 周）。" % [rname, int(ceil(eta_days)), eta_days / 7.0])
	else:
		notify(sim.last_error)


func set_army_posture(army_id: String, posture: String) -> void:
	if sim.set_army_posture(army_id, posture):
		notify("军团战区姿态已切换。")
	else:
		notify(sim.last_error)


func order_fleet(fleet_id: String, target_node: String, mission: String, inv_rid: String = "") -> void:
	if sim.order_fleet(fleet_id, target_node, mission, inv_rid):
		notify("已向远洋舰队下达战略任务与航线指令。")
	else:
		notify(sim.last_error)


func launch_naval_invasion(army_id: String, fleet_id: String = "", target_rid: String = "") -> void:
	if sim.launch_naval_invasion(army_id, fleet_id, target_rid):
		notify("已下达联合两栖登陆作战令！舰队将护航掩护陆军跨海抢滩。")
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func recruit_commander(cmd_id: String) -> void:
	if sim.recruit_commander(cmd_id):
		notify("已授衔任命历史名将。")
	else:
		notify(sim.last_error)


func assign_commander(formation_id: String, cmd_id: String) -> void:
	if sim.assign_commander(formation_id, cmd_id):
		notify("统帅指派已生效，军团战力属性已重算。")
	else:
		notify(sim.last_error)


func move_capital(rid: String) -> void:
	if sim.move_capital(rid):
		var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
		notify("迁都大典告成！国家首都已迁至 %s。" % rname)
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func move_market_capital(rid: String) -> void:
	if sim.move_market_capital(rid):
		var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
		var iso_n: int = sim.isolated_regions.size()
		if iso_n > 0:
			notify("市场中心已迁至 %s（⚠ %d 个州无法抵达，接入度降为 0%%）" % [rname, iso_n])
		else:
			notify("国家市场中心已迁至 %s，全国市场已重新接驳。" % rname)
		_queue_ui_redraw()
	else:
		notify(sim.last_error)


func expand_formation_unit(formation_id: String, unit_type: String) -> void:
	if sim.expand_formation_unit(formation_id, unit_type):
		if unit_type in ["frigates", "ironclads"]:
			notify("已下达造船订单，约 4 周后下水交付舰队。")
		else:
			notify("新编成军种已交付列装。")
	else:
		notify(sim.last_error)


func transfer_formation_units(from_id: String, to_id: String, unit_type: String, count: int = 1) -> void:
	if sim.transfer_formation_units(from_id, to_id, unit_type, count):
		notify("跨编队兵力调拨已完成。")
	else:
		notify(sim.last_error)

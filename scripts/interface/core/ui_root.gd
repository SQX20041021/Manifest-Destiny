extends Control
## Root Native Control Container for Victoria 3 UI v2 (mounted under ManifestDestiny).
## Orchestrates the 9 ordered UI layers, Phase 1 Nested Tooltip & Concept/Entity Bus,
## Multi-Tier DrawerHost (Tier S / M / L / Treaty), Phase 2 Screen Chrome (TopHUD,
## Pure-Governance LeftNavRail, BottomActionLens, Independent MapModeHub, RightOutliner,
## MapContextMenu), LineEdit focus guard, live map hit-blocking, and UIActionBridge.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const TopHUD = preload("res://scripts/interface/hud/top_hud.gd")
const LeftNavRail = preload("res://scripts/interface/hud/left_nav_rail.gd")
const BottomActionLens = preload("res://scripts/interface/hud/bottom_action_lens.gd")
const MapModeHub = preload("res://scripts/interface/hud/map_mode_hub.gd")
const RightOutliner = preload("res://scripts/interface/hud/right_outliner.gd")
const MapContextMenu = preload("res://scripts/interface/hud/map_context_menu.gd")
const StateInspectorPanel = preload("res://scripts/interface/panels/state_inspector_panel.gd")
const BudgetPanel = preload("res://scripts/interface/panels/budget_panel.gd")
const ConstructionPanel = preload("res://scripts/interface/panels/construction_panel.gd")
const MarketPanel = preload("res://scripts/interface/panels/market_panel.gd")
const PoliticsPanel = preload("res://scripts/interface/panels/politics_panel.gd")
const PopulationPanel = preload("res://scripts/interface/panels/population_panel.gd")
const DiplomacyPanel = preload("res://scripts/interface/panels/diplomacy_panel.gd")
const MilitaryPanel = preload("res://scripts/interface/panels/military_panel.gd")
const ProgressPanel = preload("res://scripts/interface/panels/progress_panel.gd")
const StatisticsLedger = preload("res://scripts/interface/panels/statistics_ledger.gd")
const ModalManagerV2 = preload("res://scripts/interface/modals/modal_manager.gd")

signal entity_navigation_requested(entity_type: String, entity_id: String)

var main_ref
var vtheme: Vic3Theme

# Ordered UI v2 Layers
var hud_layer: Control
var left_nav_layer: Control
var drawer_host: DrawerHost
var outliner_layer: Control
var bottom_lens_layer: Control
var map_mode_layer: Control
var context_menu_layer: Control
var modal_layer: Control
var feedback: UIFeedback
var tooltip_overlay: TooltipOverlay

# Phase 2 Screen Chrome Components
var top_hud: TopHUD
var left_nav: LeftNavRail
var bottom_lens: BottomActionLens
var map_mode_hub: MapModeHub
var right_outliner: RightOutliner
var context_menu: MapContextMenu

# Phase 3–5 Native Panel & Modal Controllers
var state_panel: StateInspectorPanel
var budget_panel: BudgetPanel
var construction_panel: ConstructionPanel
var market_panel: MarketPanel
var politics_panel: PoliticsPanel
var population_panel: PopulationPanel
var diplomacy_panel: DiplomacyPanel
var military_panel: MilitaryPanel
var progress_panel: ProgressPanel
var statistics_ledger: StatisticsLedger
var modal_manager: ModalManagerV2

# Active Phase takeover flags (ALL 5 Phases live!)
var native_hud_active: bool = true
var native_drawers_active: bool = true
var native_outliner_active: bool = true
var native_modals_active: bool = true
var native_tooltips_active: bool = true

var _blocker_controls: Array[Control] = []
var _action_controls: Array = [] # [{"ctrl": Control, "action": String, "args": Array, "tip": String}]
var _last_map_hover_rid: String = ""

# Outliner player pinned watchlist
var pinned_states: Array[String] = []
var pinned_goods: Array[String] = []
var pinned_countries: Array[String] = []


func _init(p_main = null, p_legacy_theme = null) -> void:
	main_ref = p_main
	vtheme = Vic3Theme.new(p_legacy_theme)
	name = "UIRootV2"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 15
	z_as_relative = false
	theme = vtheme.godot_theme
	_init_layers()


func _init_layers() -> void:
	hud_layer = _make_layer("HUDLayer", 10)
	left_nav_layer = _make_layer("LeftNavLayer", 12)
	outliner_layer = _make_layer("OutlinerLayer", 14)
	bottom_lens_layer = _make_layer("BottomLensLayer", 16)
	map_mode_layer = _make_layer("MapModeLayer", 18)

	tooltip_overlay = TooltipOverlay.new(main_ref, vtheme)
	tooltip_overlay.entity_activated.connect(_on_tooltip_entity_activated)

	drawer_host = DrawerHost.new(vtheme, tooltip_overlay)
	drawer_host.z_index = 25
	drawer_host.z_as_relative = false
	drawer_host.drawer_changed.connect(func(vid: String, tier: int):
		if feedback != null:
			feedback.play("close" if vid == "" else "tab")
			feedback.set_drawer_anchor_mode(vid != "" and tier >= DrawerHost.WidthTier.TIER_M)
		if vid == "":
			if main_ref != null and str(main_ref.tab) != "overview":
				main_ref.tab = "overview"
			if main_ref != null and main_ref.atlas != null:
				var dirty_sel: bool = false
				if main_ref.atlas.selected_id != "":
					main_ref.atlas.selected_id = ""
					dirty_sel = true
				if str(main_ref.modal) != "country_select" and main_ref.atlas.selected_country != "":
					main_ref.atlas.selected_country = ""
					dirty_sel = true
				if dirty_sel:
					main_ref.atlas.queue_overlay_redraw(true)
		else:
			if bottom_lens != null and bottom_lens.is_lens_open():
				bottom_lens.close_lens()
			if map_mode_hub != null:
				map_mode_hub.handle_escape()
		refresh_chrome(true)
	)
	drawer_host.back_requested.connect(_on_drawer_back_requested)
	add_child(drawer_host)

	# Initialize Phase 3–4 Native Panel Controllers
	state_panel = StateInspectorPanel.new(self, main_ref, vtheme)
	budget_panel = BudgetPanel.new(self, main_ref, vtheme)
	construction_panel = ConstructionPanel.new(self, main_ref, vtheme)
	market_panel = MarketPanel.new(self, main_ref, vtheme)
	politics_panel = PoliticsPanel.new(self, main_ref, vtheme)
	population_panel = PopulationPanel.new(self, main_ref, vtheme)
	diplomacy_panel = DiplomacyPanel.new(self, main_ref, vtheme)
	military_panel = MilitaryPanel.new(self, main_ref, vtheme)
	progress_panel = ProgressPanel.new(self, main_ref, vtheme)
	statistics_ledger = StatisticsLedger.new(self, main_ref, vtheme)

	context_menu_layer = _make_layer("ContextMenuLayer", 40)
	modal_layer = _make_layer("ModalLayer", 60)
	modal_manager = ModalManagerV2.new(self, main_ref, vtheme, tooltip_overlay)
	modal_layer.add_child(modal_manager)

	# Mount Phase 2 Chrome
	top_hud = TopHUD.new(self, main_ref, vtheme, tooltip_overlay)
	hud_layer.add_child(top_hud)

	left_nav = LeftNavRail.new(self, main_ref, vtheme, tooltip_overlay)
	left_nav_layer.add_child(left_nav)

	bottom_lens = BottomActionLens.new(self, main_ref, vtheme, tooltip_overlay)
	bottom_lens_layer.add_child(bottom_lens)

	map_mode_hub = MapModeHub.new(self, main_ref, vtheme, tooltip_overlay, bottom_lens)
	map_mode_layer.add_child(map_mode_hub)
	right_outliner = RightOutliner.new(self, main_ref, vtheme, tooltip_overlay)
	outliner_layer.add_child(right_outliner)
	bottom_lens.lens_state_changed.connect(func(_l: String, _a: String):
		bottom_lens._layout()
		if map_mode_hub != null:
			map_mode_hub._layout()
		if right_outliner != null:
			right_outliner._layout()
	)

	context_menu = MapContextMenu.new(self, main_ref, vtheme)
	context_menu_layer.add_child(context_menu)

	feedback = UIFeedback.new(vtheme)
	add_child(feedback)

	# TooltipOverlay sits above ALL layers (including modals, feedback & drawers)
	add_child(tooltip_overlay)


func play_sfx(kind: String = "click") -> void:
	if feedback != null:
		feedback.play(kind)


func push_toast(message: String, severity: String = "auto", duration: float = 3.2) -> void:
	if feedback != null:
		feedback.push_toast(message, severity, duration)


func _make_layer(p_name: String, p_z: int) -> Control:
	var c := Control.new()
	c.name = p_name
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.z_index = p_z
	c.z_as_relative = false
	add_child(c)
	return c


func register_blocker(ctrl: Control) -> void:
	if ctrl != null and not (ctrl in _blocker_controls):
		_blocker_controls.append(ctrl)


func unregister_blocker(ctrl: Control) -> void:
	_blocker_controls.erase(ctrl)


func register_action_button(btn: BaseButton, action: String, args: Array = [], tip_key: String = "") -> void:
	if btn == null:
		return
	btn.set_meta("_v3_action", action)
	btn.set_meta("_v3_args", args)
	if tip_key != "":
		TooltipBinder.bind(btn, tooltip_overlay, tip_key)
	btn.pressed.connect(func():
		dispatch_action(action, args)
	)
	_action_controls.append({"ctrl": btn, "action": action, "args": args, "tip": tip_key})


func prune_action_buttons() -> void:
	var alive: Array = []
	for item_v in _action_controls:
		var item: Dictionary = item_v
		var c = item.get("ctrl", null)
		if c != null and is_instance_valid(c):
			alive.append(item)
	_action_controls = alive


func export_visible_action_buttons() -> Array:
	prune_action_buttons()
	var out: Array = []
	for item_v in _action_controls:
		var item: Dictionary = item_v
		var c: Control = item.get("ctrl", null)
		if c != null and is_instance_valid(c) and c.is_visible_in_tree():
			var act: String = str(item.get("action", ""))
			var args: Array = Array(item.get("args", []))
			out.append({
				"rect": c.get_global_rect(),
				"action": act,
				"args": args,
				"callback": Callable(main_ref, "_dispatch_action").bind(act, args) if main_ref != null else Callable(),
				"tip": str(item.get("tip", "")),
				"enabled": not (c is BaseButton and (c as BaseButton).disabled),
				"native": true,
			})
	return out


func dispatch_action(action: String, args: Array = []) -> void:
	if main_ref != null and main_ref.has_method("_dispatch_action"):
		main_ref._dispatch_action(action, args)


func refresh_chrome(force: bool = false) -> void:
	if main_ref != null and main_ref.sim != null:
		var sim_day: int = int(main_ref.sim.day)
		if sim_day != _drawer_day:
			on_day_tick(sim_day)
		var sim_wk: int = int(main_ref.sim.week)
		if sim_wk != _drawer_week:
			on_week_tick(sim_wk)
	if top_hud != null:
		top_hud.refresh(force)
	if left_nav != null:
		left_nav.refresh(force)
	if bottom_lens != null:
		bottom_lens.refresh(force)
	if map_mode_hub != null:
		map_mode_hub.refresh(force)
	if right_outliner != null:
		right_outliner.refresh(force)


func toggle_pin_state(rid: String) -> void:
	if rid == "":
		return
	if rid in pinned_states:
		pinned_states.erase(rid)
	else:
		pinned_states.append(rid)
	refresh_chrome(true)


func toggle_pin_good(gid: String) -> void:
	if gid == "":
		return
	if gid in pinned_goods:
		pinned_goods.erase(gid)
	else:
		pinned_goods.append(gid)
	refresh_chrome(true)


func toggle_pin_country(cid: String) -> void:
	if cid == "":
		return
	if cid in pinned_countries:
		pinned_countries.erase(cid)
	else:
		pinned_countries.append(cid)
	refresh_chrome(true)


func is_pinned_state(rid: String) -> bool:
	return rid in pinned_states


func is_pinned_good(gid: String) -> bool:
	return gid in pinned_goods


func is_pinned_country(cid: String) -> bool:
	return cid in pinned_countries


# 周更轻刷新：活动抽屉的数据行随周结算重建（面板 open(false) 会整体重开并重挂
# 内容，push_history=false 不压栈）。静态快照类 UI 漂移由此消除；签名门控防止
# 暂停期间重复重建。
var _drawer_week: int = -1
var _drawer_day: int = -1
var _last_drawer_week_ms: int = 0

func on_day_tick(day: int) -> void:
	if drawer_host == null:
		return
	if not drawer_host.is_drawer_open():
		_drawer_day = day
		return
	if day == _drawer_day or is_text_input_focused():
		return
	_drawer_day = day
	if drawer_host.current_view_id == "construction":
		refresh_current_drawer(false)

func on_week_tick(week: int) -> void:
	if drawer_host == null:
		return
	if not drawer_host.is_drawer_open():
		_drawer_week = week
		return
	if week == _drawer_week:
		return
	if is_text_input_focused():
		return
	var now_ms := Time.get_ticks_msec()
	if main_ref != null and (not main_ref.paused) and int(main_ref.sim_speed) >= 4 and (now_ms - _last_drawer_week_ms) < 600:
		return
	_drawer_week = week
	_last_drawer_week_ms = now_ms
	refresh_current_drawer(false)


func refresh_current_drawer(push_history: bool = false) -> void:
	if drawer_host == null or not drawer_host.is_drawer_open():
		return
	var vid: String = drawer_host.current_view_id
	var ctx: Dictionary = drawer_host.current_context
	match vid:
		"state_inspector":
			var rid: String = str(ctx.get("rid", ""))
			if rid != "" and state_panel != null:
				state_panel.open(rid, push_history)
		"country_inspector":
			var cid: String = str(ctx.get("cid", ""))
			if cid != "" and diplomacy_panel != null:
				diplomacy_panel.open_country_direct(cid, push_history)
		"treaty_workbench":
			if diplomacy_panel != null:
				diplomacy_panel.open(push_history, "treaty_desk")
		_:
			if vid != "" and main_ref != null:
				sync_tab_drawer(vid, push_history)


func is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner: Control = vp.gui_get_focus_owner()
	return owner != null and (owner is LineEdit or owner is TextEdit)


func release_text_focus() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner: Control = vp.gui_get_focus_owner()
	if owner != null and (owner is LineEdit or owner is TextEdit):
		owner.release_focus()
		return true
	return false


func is_point_blocked(pt: Vector2) -> bool:
	if tooltip_overlay != null and tooltip_overlay.is_point_over_locked_card(pt):
		return true
	if context_menu != null and context_menu.is_open and context_menu.menu_panel.get_global_rect().has_point(pt):
		return true
	if drawer_host != null and drawer_host.is_point_inside(pt):
		return true
	for i in range(_blocker_controls.size() - 1, -1, -1):
		var c: Control = _blocker_controls[i]
		if c == null or not is_instance_valid(c):
			_blocker_controls.remove_at(i)
			continue
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pt):
			return true
	if modal_manager != null and modal_manager.active_modal != "":
		if modal_manager.backdrop.visible:
			return true
		for mc in modal_manager.card_holder.get_children():
			if mc is Control and (mc as Control).is_visible_in_tree() and (mc as Control).get_global_rect().has_point(pt):
				return true
	return false


func sync_viewport_layout(viewport_size: Vector2) -> void:
	if drawer_host != null:
		drawer_host.sync_layout(viewport_size)
	refresh_chrome(true)


func handle_key_event(event: InputEventKey) -> bool:
	var is_esc: bool = (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)
	if event.pressed and not event.echo and is_esc:
		# 地点搜索浮窗打开时其输入框会自动获焦：按一次 ESC 即释放焦点并直接关闭浮窗，无需按两次。
		if map_mode_hub != null and map_mode_hub._finder_open:
			release_text_focus()
			map_mode_hub.handle_escape()
			return true
		if release_text_focus():
			return true
		if tooltip_overlay != null and tooltip_overlay.handle_key_event(event):
			return true
		if context_menu != null and context_menu.handle_escape():
			return true
		# 有模态打开时 ESC 先关模态（此前 drawer 先吃掉 ESC，导致模态开着
		# 却先关了后面的抽屉）。同时覆盖 modal_manager.active_modal 防状态漂移。
		var modal_open: bool = (main_ref != null and str(main_ref.modal) != "") or (modal_manager != null and str(modal_manager.active_modal) != "")
		if modal_open:
			# 模态自身守卫（选国未开始/危机待抉择会 notify 并保持打开）。
			if main_ref != null and str(main_ref.modal) != "":
				main_ref.close_modal()
			elif modal_manager != null:
				modal_manager.sync_modal("")
			return true
		if map_mode_hub != null and map_mode_hub.handle_escape():
			return true
		if top_hud != null and top_hud.is_alerts_open():
			top_hud.close_alerts()
			return true
		if bottom_lens != null and bottom_lens.handle_escape():
			return true
		# 州界面「+ 新建建筑」选择器子页：按 ESC 先退回本州已建产业网格，而非直接关掉整个州页面。
		if drawer_host != null and drawer_host.is_drawer_open() and not drawer_host.sub_open and drawer_host.current_view_id == "state_inspector" and state_panel != null and state_panel.new_bld_picker_open:
			state_panel.new_bld_picker_open = false
			state_panel.open(state_panel.region_id, false)
			return true
		if drawer_host != null and drawer_host.handle_escape():
			return true
		return false
	if is_text_input_focused():
		return true
	if tooltip_overlay != null and tooltip_overlay.handle_key_event(event):
		return true
	return false


func handle_mouse_button(event: InputEventMouseButton) -> bool:
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pt: Vector2 = get_global_mouse_position()
		if context_menu != null and context_menu.is_open and not context_menu.menu_panel.get_global_rect().has_point(pt):
			context_menu.close_menu()
		if top_hud != null and top_hud.is_alerts_open() and not top_hud.contains_alert_point(pt):
			top_hud.close_alerts()
		if map_mode_hub != null and map_mode_hub.is_any_popover_open() and not map_mode_hub.contains_popover_point(pt):
			map_mode_hub.close_popovers()
	if tooltip_overlay != null and tooltip_overlay.handle_mouse_button(event):
		return true
	return false


func handle_map_left_click(rid: String, shift_held: bool) -> bool:
	if bottom_lens != null and bottom_lens.is_tool_armed():
		return bottom_lens.handle_map_click(rid, shift_held)
	return false


func handle_map_right_click(rid: String, screen_pos: Vector2) -> bool:
	if bottom_lens != null and bottom_lens.is_tool_armed():
		bottom_lens.handle_escape()
		return true
	if context_menu != null and rid != "":
		context_menu.open_for_region(rid, screen_pos)
		return true
	return false


func update_map_hover(rid: String, screen_pos: Vector2) -> void:
	if not native_tooltips_active or tooltip_overlay == null:
		return
	if rid == "":
		if _last_map_hover_rid != "":
			_last_map_hover_rid = ""
			if tooltip_overlay.hover_source == null and not tooltip_overlay.has_locked():
				tooltip_overlay.end_hover(null)
		return
	if tooltip_overlay.hover_key == "" and not tooltip_overlay.has_locked():
		_last_map_hover_rid = ""
	var key := "tip:region:" + rid
	var anchor := Rect2(screen_pos - Vector2(14.0, 14.0), Vector2(28.0, 28.0))
	if key != _last_map_hover_rid:
		_last_map_hover_rid = key
		tooltip_overlay.begin_hover(key, anchor, null)
	elif not tooltip_overlay.has_locked():
		tooltip_overlay.update_cursor_anchor(anchor)


func update_map_hover_strait(strait_id: String, screen_pos: Vector2) -> void:
	if not native_tooltips_active or tooltip_overlay == null:
		return
	if strait_id == "":
		update_map_hover("", screen_pos)
		return
	if tooltip_overlay.hover_key == "" and not tooltip_overlay.has_locked():
		_last_map_hover_rid = ""
	var key := "tip:strait:" + strait_id
	var anchor := Rect2(screen_pos - Vector2(14.0, 14.0), Vector2(28.0, 28.0))
	if key != _last_map_hover_rid:
		_last_map_hover_rid = key
		tooltip_overlay.begin_hover(key, anchor, null)
	elif not tooltip_overlay.has_locked():
		tooltip_overlay.update_cursor_anchor(anchor)


func update_map_hover_country(cid: String, screen_pos: Vector2) -> void:
	if not native_tooltips_active or tooltip_overlay == null:
		return
	if cid == "":
		update_map_hover("", screen_pos)
		return
	if tooltip_overlay.hover_key == "" and not tooltip_overlay.has_locked():
		_last_map_hover_rid = ""
	var key := "tip:country:" + cid
	var anchor := Rect2(screen_pos - Vector2(14.0, 14.0), Vector2(28.0, 28.0))
	if key != _last_map_hover_rid:
		_last_map_hover_rid = key
		tooltip_overlay.begin_hover(key, anchor, null)
	elif not tooltip_overlay.has_locked():
		tooltip_overlay.update_cursor_anchor(anchor)


func quick_lock_map_hover(screen_pos: Vector2) -> bool:
	if not native_tooltips_active or tooltip_overlay == null or main_ref == null or main_ref.atlas == null:
		return false
	var rid: String = main_ref.atlas.hit_region(screen_pos)
	if rid == "":
		rid = str(main_ref.atlas.hover_id)
	var key := ""
	if str(main_ref.modal) == "country_select":
		var cid: String = str(main_ref.sim.owners.get(rid, "")) if rid != "" else str(main_ref.atlas.hover_country)
		if cid != "" and main_ref.sim.countries.has(cid):
			key = "tip:country:" + cid
	elif rid != "":
		key = "tip:region:" + rid
	if key == "":
		return false
	_last_map_hover_rid = key
	return tooltip_overlay.quick_lock_at(key, Rect2(screen_pos - Vector2(14.0, 14.0), Vector2(28.0, 28.0)))


func open_state_panel(rid: String, push_history: bool = true) -> void:
	if state_panel != null:
		state_panel.open(rid, push_history)


func open_country_panel(cid: String, push_history: bool = true) -> void:
	if diplomacy_panel != null:
		diplomacy_panel.open_country_direct(cid, push_history)


func switch_to_military() -> void:
	if main_ref != null:
		main_ref.switch_tab("military")


func sync_modal(modal_id: String, force: bool = false) -> bool:
	if not native_modals_active or modal_manager == null:
		return false
	return modal_manager.sync_modal(modal_id, force)


func sync_tab_drawer(tab_id: String, push_history: bool = true) -> bool:
	## Routes ALL migrated native tabs to Tier S / Tier M / Tier L / Tier Treaty DrawerHost.
	if not native_drawers_active or drawer_host == null:
		return false
	match tab_id:
		"overview":
			drawer_host.close_all()
			return true
		"construction":
			construction_panel.open(push_history)
			return true
		"market":
			if main_ref != null and str(main_ref.market_view) == "budget":
				budget_panel.open(push_history)
			else:
				# monetary 视图本质是财政面板（汇率/储备/金银），路由到 budget。
				var mv: String = str(main_ref.market_view) if main_ref != null else "goods"
				if mv == "monetary":
					budget_panel.open(push_history)
					return true
				market_panel.active_tab = mv if mv in ["goods", "partners", "forex", "straits", "shortages"] else "goods"
				market_panel.open(push_history)
			return true
		"budget":
			budget_panel.open(push_history)
			return true
		"politics":
			var pv: String = str(main_ref.politics_view) if main_ref != null else "laws"
			politics_panel.open(push_history, pv if pv in ["coalition", "laws", "institutions", "movements"] else "laws")
			return true
		"population":
			population_panel.open(push_history)
			return true
		"diplomacy":
			var dv: String = str(main_ref.dip_view) if main_ref != null else "countries"
			diplomacy_panel.open(push_history, dv if dv in ["countries", "treaty_desk", "colonies", "blocs"] else "countries")
			return true
		"military":
			var mv: String = str(main_ref.military_view) if main_ref != null else "front"
			military_panel.open(push_history, mv if mv in ["front", "armies", "fleets", "commanders"] else "front")
			return true
		"technology":
			if main_ref != null and str(main_ref.progress_view) == "companies":
				progress_panel.open_companies(push_history)
			else:
				progress_panel.open_tech_tree(push_history)
			return true
		"companies":
			progress_panel.open_companies(push_history)
			return true
		"journal":
			progress_panel.open_journal(push_history)
			return true
		"statistics":
			var rank_tab: String = str(main_ref.rank_mode) if main_ref != null else "countries"
			if rank_tab == "goods_crowns":
				market_panel.active_tab = "goods"
				market_panel.open(push_history)
				return true
			statistics_ledger.active_tab = rank_tab if rank_tab in ["countries", "states"] else "countries"
			statistics_ledger.open(push_history)
			return true
	drawer_host.close_all()
	return false


func _on_drawer_back_requested(prev: Dictionary) -> void:
	var vid: String = str(prev.get("view_id", ""))
	var ctx: Dictionary = prev.get("context", {}) if prev.get("context") is Dictionary else {}
	match vid:
		"state_inspector":
			var rid_b: String = str(ctx.get("rid", ""))
			if rid_b != "" and main_ref != null and main_ref.sim != null and main_ref.sim.regions_meta.has(rid_b):
				state_panel.open(rid_b, false)
			elif drawer_host != null:
				drawer_host.handle_escape()
		"country_inspector":
			var cid_b: String = str(ctx.get("cid", ""))
			if cid_b != "" and main_ref != null and main_ref.sim != null and main_ref.sim.countries.has(cid_b):
				diplomacy_panel.open_country_direct(cid_b, false)
			elif drawer_host != null:
				drawer_host.handle_escape()
		"budget":
			budget_panel.active_tab = str(ctx.get("tab", "overview"))
			if main_ref != null:
				main_ref.tab = "budget"
			budget_panel.open(false)
		"construction":
			construction_panel.active_tab = str(ctx.get("tab", "queue"))
			if main_ref != null:
				main_ref.tab = "construction"
			construction_panel.open(false)
		"market":
			var m_tab: String = str(ctx.get("tab", "goods"))
			market_panel.active_tab = m_tab
			if main_ref != null:
				main_ref.tab = "market"
				main_ref.market_view = m_tab
			market_panel.open(false, str(ctx.get("good", "")))
		"politics":
			var p_tab: String = str(ctx.get("tab", "laws"))
			if main_ref != null:
				main_ref.tab = "politics"
				main_ref.politics_view = p_tab
			politics_panel.open(false, p_tab, str(ctx.get("law_group", "")))
		"population":
			population_panel.right_tab = str(ctx.get("tab", "culture"))
			if main_ref != null:
				main_ref.tab = "population"
			population_panel.open(false)
		"diplomacy":
			var d_tab: String = str(ctx.get("tab", "countries"))
			if d_tab == "treaty_desk":
				d_tab = "countries"
			if main_ref != null:
				main_ref.tab = "diplomacy"
				main_ref.dip_view = d_tab
			diplomacy_panel.open(false, d_tab, str(ctx.get("cid", "")))
		"treaty_workbench":
			diplomacy_panel.treaty_partner = str(ctx.get("partner", ""))
			if main_ref != null:
				main_ref.tab = "diplomacy"
				main_ref.dip_view = "treaty_desk"
			diplomacy_panel.open(false, "treaty_desk")
		"military":
			var mil_tab: String = str(ctx.get("tab", "front"))
			if main_ref != null:
				main_ref.tab = "military"
				main_ref.military_view = mil_tab
			military_panel.open(false, mil_tab)
		"technology":
			progress_panel.tech_branch = str(ctx.get("branch", "生产"))
			if main_ref != null:
				main_ref.tab = "technology"
				main_ref.progress_view = "tech"
			progress_panel.open_tech_tree(false)
		"companies":
			progress_panel.companies_tab = str(ctx.get("tab", "companies"))
			if main_ref != null:
				main_ref.tab = "companies"
				main_ref.progress_view = "companies"
			progress_panel.open_companies(false)
		"journal":
			progress_panel.journal_tab = str(ctx.get("tab", "entries"))
			if main_ref != null:
				main_ref.tab = "journal"
			progress_panel.open_journal(false)
		"statistics":
			var st_tab: String = str(ctx.get("tab", "countries"))
			statistics_ledger.active_tab = st_tab
			if main_ref != null:
				main_ref.tab = "statistics"
				main_ref.rank_mode = st_tab
			statistics_ledger.open(false)


func _on_tooltip_entity_activated(entity_type: String, entity_id: String) -> void:
	entity_navigation_requested.emit(entity_type, entity_id)
	if main_ref == null:
		return
	match entity_type:
		"state":
			open_state_panel(entity_id, true)
		"country":
			open_country_panel(entity_id)
		"good":
			market_panel.active_tab = "goods"
			market_panel.open(true, entity_id)
		"law_group":
			politics_panel.open(true, "laws", entity_id)
		"ig":
			politics_panel.open(true, "coalition")
		"build_lens":
			if bottom_lens != null:
				bottom_lens.arm_build_tool(entity_id)
		"panel":
			if entity_id == "budget":
				budget_panel.open(true)
			elif entity_id == "politics_laws":
				politics_panel.open(true, "laws")
			elif entity_id == "politics":
				politics_panel.open(true, "coalition")
			elif main_ref.has_method("switch_tab"):
				main_ref.switch_tab(entity_id)

extends Control
## Authentic Victoria 3 Left Vertical Governance Navigation Rail with Horizontal Gradient Ribbons.
## STRICT SEPARATION RULE: Contains ONLY Empire Management views (3 ornate groups, 11 registered nav IDs).
## When viewing the live map, each button displays a circular embossed medallion + smooth horizontal
## dark-to-transparent gradient ribbon with brass hairlines; when any drawer opens, it retracts cleanly
## to a 54px medallion column so it never overlaps drawer content or intercepts clicks.

const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")

const GROUP_CORE := [
	{"id": "politics", "label": "政治", "icon": "politics", "tint": Color("#d8dce6"), "hotkey": "F2", "action": "switch_tab", "args": ["politics"], "tip_title": "政治与国家法典 [F2]", "tip_body": "执政内阁、利益集团、行政机构与国家法律改革。"},
	{"id": "budget", "label": "财政", "icon": "budget", "tint": Color("#e8c87a"), "hotkey": "F3", "action": "open_budget", "args": [], "tip_title": "国家财政与预算 [F3]", "tip_body": "税率与薪资调节、国债信贷、消费税与货币本位。"},
	{"id": "construction", "label": "建造", "icon": "factory", "tint": Color("#e4a678"), "hotkey": "F4", "action": "switch_tab", "args": ["construction"], "tip_title": "建筑与施工队列 [F4]", "tip_body": "官办与私资施工队列、全国生产方式切换与按州扩建。"},
	{"id": "market", "label": "市场", "icon": "market", "tint": Color("#dfb97c"), "hotkey": "F6", "action": "switch_tab", "args": ["market"], "tip_title": "国内与世界市场 [F6]", "tip_body": "商品供需行情、关税与补贴调节以及各地主产区分布。"},
	{"id": "military", "label": "军事", "icon": "military", "tint": Color("#d6dde2"), "hotkey": "F7", "action": "switch_tab", "args": ["military"], "tip_title": "陆海军与战区前线 [F7]", "tip_body": "常备军团、远洋舰队、战报详情与统帅任命。"},
]

const GROUP_SOCIETY := [
	{"id": "diplomacy", "label": "外交", "icon": "diplomacy", "tint": Color("#eef1f5"), "hotkey": "F8", "action": "switch_tab", "args": ["diplomacy"], "tip_title": "外交总署与条约 [F8]", "tip_body": "列国关系、外交条约拟定、势力集团、属国与海外殖民。"},
	{"id": "technology", "label": "科技", "icon": "book", "tint": Color("#f2d57c"), "hotkey": "T", "action": "switch_tab", "args": ["technology"], "tip_title": "科技树 [T]", "tip_body": "生产、军事、社会三大领域 106 项科技研发与自然传播。"},
	{"id": "population", "label": "人口", "icon": "population", "tint": Color("#dcb896"), "hotkey": "P", "action": "switch_tab", "args": ["population"], "tip_title": "人口与社会阶层 [P]", "tip_body": "社会阶层结构、文化与宗教接纳度、移民潮与煽动者。"},
	{"id": "journal", "label": "日志", "icon": "journal", "tint": Color("#d4927a"), "hotkey": "J", "action": "switch_tab", "args": ["journal"], "tip_title": "国家日志与决议 [J]", "tip_body": "历史目标日志、国家决议与帝国编年史。"},
	{"id": "companies", "label": "公司", "icon": "bank", "tint": Color("#dfa868"), "hotkey": "K", "action": "open_companies", "args": [], "tip_title": "特许公司与证券交易所 [K]", "tip_body": "特许公司经营与上市募资、全球证券交易所及主权持股分红。"},
]

const GROUP_LEDGER := [
	{"id": "statistics", "label": "统计报表", "icon": "scales", "tint": Color("#86c8e0"), "hotkey": "L", "action": "switch_tab", "args": ["statistics"], "tip_title": "全球统计总表 [L]", "tip_body": "列国综合实力排名与全球大宗商品主产国榜单。"},
]

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay

var rail_panel: Control
var spine_bg: V3Ornaments.GradientNavSpine
var _group_boxes: Array[VBoxContainer] = []
var _item_buttons: Dictionary = {} # id -> {"btn": GradientNavButton, "badge": Label, "badge_pill": PanelContainer, "accent": ColorRect, "major": bool, "spec": Dictionary, "holder": Control}
var _last_nav_sig: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	name = "LeftNavRail"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme
	_build_rail()


func _build_rail() -> void:
	rail_panel = Control.new()
	rail_panel.name = "LeftRailPanel"
	rail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_panel.position = Vector2(0.0, 68.0)
	rail_panel.custom_minimum_size = Vector2(158.0, 520.0)
	rail_panel.size = Vector2(158.0, 540.0)
	add_child(rail_panel)

	spine_bg = V3Ornaments.GradientNavSpine.new()
	spine_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rail_panel.add_child(spine_bg)

	var main_col := VBoxContainer.new()
	main_col.name = "NavGroups"
	main_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.position = Vector2(0.0, 4.0)
	main_col.add_theme_constant_override("separation", 14)
	rail_panel.add_child(main_col)

	for grp_pair in [[GROUP_CORE, true], [GROUP_SOCIETY, false], [GROUP_LEDGER, false]]:
		var items: Array = grp_pair[0]
		var is_maj: bool = bool(grp_pair[1])
		var gbox := VBoxContainer.new()
		gbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gbox.add_theme_constant_override("separation", 2)
		main_col.add_child(gbox)
		_group_boxes.append(gbox)
		for item_v in items:
			_add_nav_button(gbox, item_v as Dictionary, is_maj)

	call_deferred("_sync_spine_geometry")


func _sync_spine_geometry() -> void:
	if spine_bg == null or not is_instance_valid(spine_bg):
		return
	var rects: Array = []
	var max_y: float = 64.0
	for gbox in _group_boxes:
		if gbox == null or not is_instance_valid(gbox):
			continue
		var r := Rect2(gbox.position + Vector2(0.0, 4.0), gbox.size)
		if r.size.y < 10.0:
			var est_h: float = 0.0
			for ch in gbox.get_children():
				if ch is Control:
					est_h += (ch as Control).custom_minimum_size.y + 2.0
			r.size = Vector2(52.0, maxf(36.0, est_h))
		rects.append(r)
		max_y = maxf(max_y, r.position.y + r.size.y + 12.0)
	spine_bg.group_rects = rects
	spine_bg.queue_redraw()
	if rail_panel != null:
		rail_panel.size.y = max_y


func _add_nav_button(parent: VBoxContainer, spec: Dictionary, is_major: bool) -> void:
	var item_id: String = str(spec.get("id", ""))
	var h: float = 42.0 if is_major else 37.0
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2(156.0, h)
	parent.add_child(holder)

	var icon_k: String = str(spec.get("icon", ""))
	var ic_tex: Texture2D = vtheme.icon_texture(icon_k) if vtheme != null else null
	var fnt: Font = vtheme.font("body") if vtheme != null else null
	var btn := V3Ornaments.GradientNavButton.new(str(spec.get("label", "")), ic_tex, fnt, is_major)
	btn.name = "Nav_" + item_id
	btn.icon_tint = spec.get("tint", Color(0.95, 0.90, 0.78, 1.0))
	btn.position = Vector2(0.0, 0.0)
	btn.custom_minimum_size = Vector2(156.0, h)
	btn.size = Vector2(156.0, h)
	btn.set_meta("_v3_nav_id", item_id)
	btn.set_meta("_v3_action", str(spec.get("action", "")))
	btn.set_meta("_v3_args", Array(spec.get("args", [])))
	var cap_spec: Dictionary = spec
	btn.pressed.connect(func():
		_on_nav_pressed(cap_spec)
	)
	UIFeedback.bind_tactile(btn, ui_root.feedback if ui_root != null else null, "tab", 1.02, 0.98)
	var hk_s: String = str(spec.get("hotkey", ""))
	TooltipBinder.bind_custom(btn, overlay, str(spec.get("tip_title", "")), str(spec.get("tip_body", "")), ("帝国政务导航 · 快捷键 %s（再按关闭）" % hk_s) if hk_s != "" else "帝国政务导航")
	holder.add_child(btn)

	if ui_root != null:
		ui_root.register_blocker(btn)
		var act_s: String = str(spec.get("action", ""))
		if act_s != "":
			ui_root._action_controls.append({"ctrl": btn, "action": act_s, "args": Array(spec.get("args", [])), "tip": ""})

	# Active gold indicator strip on far-left edge (preserved for interface tests & crisp active feedback)
	var accent := ColorRect.new()
	accent.color = Vic3Theme.BRASS_BRIGHT
	accent.position = Vector2(0.0, 5.0)
	accent.size = Vector2(3.5, h - 10.0)
	accent.visible = false
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(accent)

	# Dark circular embossed numeric notification badge at top-right rim of medallion (matching Image 6!)
	var badge_pill := PanelContainer.new()
	badge_pill.visible = false
	badge_pill.position = Vector2(31.0, 0.0)
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.11, 0.12, 0.14, 0.96), Color("#bfa264"), 1, 9, 5, 0))
	holder.add_child(badge_pill)

	var badge := Label.new()
	badge.text = ""
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", Color("#f2ebd8"))
	if vtheme != null:
		badge.add_theme_font_override("font", vtheme.font("numbers"))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_child(badge)

	_item_buttons[item_id] = {
		"btn": btn, "badge": badge, "badge_pill": badge_pill,
		"accent": accent, "major": is_major, "spec": spec, "holder": holder
	}


func trigger_nav(item_id: String) -> bool:
	if not _item_buttons.has(item_id):
		return false
	var spec: Dictionary = _item_buttons[item_id].get("spec", {})
	if spec.is_empty():
		return false
	if ui_root != null:
		ui_root.play_sfx("tab")
	_on_nav_pressed(spec)
	return true


func _on_nav_pressed(spec: Dictionary) -> void:
	if main_ref == null:
		return
	var act: String = str(spec.get("action", ""))
	var args: Array = Array(spec.get("args", []))
	match act:
		"open_budget":
			if str(main_ref.tab) == "market" and str(main_ref.market_view) == "budget":
				main_ref.switch_tab("overview")
			else:
				main_ref.market_view = "budget"
				main_ref.switch_tab("market")
		"open_companies":
			if str(main_ref.tab) == "technology" and str(main_ref.progress_view) == "companies":
				main_ref.switch_tab("overview")
			else:
				main_ref.progress_view = "companies"
				main_ref.switch_tab("technology")
		"switch_tab":
			var target: String = str(args[0])
			if str(main_ref.tab) == target:
				main_ref.switch_tab("overview")
			else:
				if target == "market" and str(main_ref.market_view) == "budget":
					main_ref.market_view = "goods"
				elif target == "technology" and str(main_ref.progress_view) == "companies":
					main_ref.progress_view = "tech"
				main_ref.switch_tab(target)


func get_registered_nav_ids() -> Array[String]:
	var ids: Array[String] = []
	for k in _item_buttons.keys():
		ids.append(str(k))
	return ids


func refresh(force: bool = false) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	visible = bool(main_ref.campaign_started) and str(main_ref.modal) != "country_select"
	if not visible:
		_last_nav_sig = ""
		return
	var sim = main_ref.sim
	var cur_tab: String = str(main_ref.tab)
	var active_id: String = cur_tab
	if cur_tab == "market" and str(main_ref.market_view) == "budget":
		active_id = "budget"
	elif cur_tab == "technology" and str(main_ref.progress_view) == "companies":
		active_id = "companies"
	var drawer_open: bool = false
	if ui_root != null and ui_root.drawer_host != null:
		drawer_open = ui_root.drawer_host.is_drawer_open()
		if drawer_open:
			var dvid: String = str(ui_root.drawer_host.current_view_id)
			if dvid == "treaty_workbench":
				dvid = "diplomacy"
			if _item_buttons.has(dvid):
				active_id = dvid
		else:
			active_id = ""
	var j_cnt: int = sim.active_journal_entries().size() if sim.has_method("active_journal_entries") else 0
	var nav_sig: String = "%s|%s|%d|%d|%d|%d|%s|%s|%s" % [
		active_id, str(drawer_open), int(sim.week), int(sim.world_state_rev), sim.queue.size(), j_cnt,
		str(sim.reform), str(sim.active_event.is_empty()), str(sim.conflict.state.is_empty())
	]
	if not force and nav_sig == _last_nav_sig:
		return
	_last_nav_sig = nav_sig

	if rail_panel != null:
		var want_rw: float = 54.0 if drawer_open else 158.0
		rail_panel.custom_minimum_size.x = want_rw
		rail_panel.size.x = want_rw

	for item_id_v in _item_buttons.keys():
		var item_id: String = str(item_id_v)
		var rec: Dictionary = _item_buttons[item_id]
		var is_act: bool = (item_id == active_id)
		var is_maj: bool = bool(rec.get("major", true))
		var btn = rec.get("btn", null)
		var holder: Control = rec.get("holder", null)
		var acc: ColorRect = rec.get("accent", null)
		var bdg: Label = rec.get("badge", null)
		var bdg_pill: PanelContainer = rec.get("badge_pill", null)
		if acc != null:
			acc.visible = is_act
		if holder != null:
			var hh: float = 42.0 if is_maj else 37.0
			holder.custom_minimum_size = Vector2(52.0 if drawer_open else 156.0, hh)
		if btn is V3Ornaments.GradientNavButton:
			(btn as V3Ornaments.GradientNavButton).set_nav_state(is_act, drawer_open)
		if bdg != null:
			var btxt := ""
			if item_id == "construction" and sim.queue.size() > 0:
				btxt = str(sim.queue.size())
			elif item_id == "politics" and str(sim.reform) != "":
				btxt = "●"
			elif item_id == "military" and not sim.conflict.state.is_empty():
				btxt = "!"
			elif item_id == "journal" and j_cnt > 0:
				btxt = str(j_cnt)
			bdg.text = btxt
			bdg.visible = btxt != ""
			if bdg_pill != null:
				bdg_pill.visible = btxt != ""
	call_deferred("_sync_spine_geometry")

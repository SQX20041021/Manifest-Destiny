extends Control
## Authentic Victoria 3 Bottom-Center 5 Action Lenses Dock & Unfolding Action Tray.
## Strictly calibrated to v3_ref_chrome_lens_outliner.jpg:
## - 5 circular brass medallions centered at bottom: Production | Political | Diplomatic | Military | Trade
## - Clicking a lens unfolds the sleek dark-slate horizontal action tray underneath with sub-tabs,
##   action tiles (with live count badges), and far-right × close button.
## - Selecting an action activates live Map Lens Aiming (`main.lens_overlay`) so left-clicking states
##   directly on the 3D/2D map executes Build (+1 / Shift=+5), Decrees, Colonization, Diplomacy, or March!
## - Strictly separate from MapModeHub (Map Modes live in map_mode_hub.gd, NOT inside lenses).

const Data = preload("res://scripts/game_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const TooltipOverlay = preload("res://scripts/interface/core/tooltip_overlay.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")

signal lens_state_changed(active_lens: String, active_action: String)

const LENSES := [
	{"id": "production", "label": "建造", "hotkey": "Z", "icon": "factory", "tint": Color("#ecc064"), "tip": "tip:lens:production"},
	{"id": "political", "label": "政令", "hotkey": "X", "icon": "politics", "tint": Color("#74d4a2"), "tip": "tip:lens:political"},
	{"id": "diplomatic", "label": "外交", "hotkey": "C", "icon": "diplomacy", "tint": Color("#84cce4"), "tip": "tip:lens:diplomatic"},
	{"id": "military", "label": "军事", "hotkey": "V", "icon": "military", "tint": Color("#e88270"), "tip": "tip:lens:military"},
	{"id": "trade", "label": "贸易", "hotkey": "B", "icon": "market", "tint": Color("#eab458"), "tip": "tip:lens:trade"},
]

var ui_root
var main_ref
var vtheme: Vic3Theme
var overlay: TooltipOverlay

var dock_panel: V3Ornaments.ShapedSlabContainer
var tray_panel: V3Ornaments.ShapedSlabContainer
var subtab_row: HBoxContainer
var tile_scroll: ScrollContainer
var tile_row: HBoxContainer
var status_banner: PanelContainer
var status_lbl: Label

var active_lens: String = ""
var active_subtab: String = ""
var active_tool_kind: String = ""   # "build" | "decree" | "prospect" | "colonize" | "improve" | "play" | "march" | "trade_focus"
var active_tool_id: String = ""
var _lens_btns: Dictionary = {}
var _last_lens_sig: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme, p_overlay: TooltipOverlay) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	overlay = p_overlay
	name = "BottomActionLens"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme
	_build_ui()


func _build_ui() -> void:
	# Compact aim-mode status pill above dock when a direct-map tool is armed
	status_banner = PanelContainer.new()
	status_banner.name = "LensStatusBanner"
	status_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_banner.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.14, 0.15, 0.94), Vic3Theme.BRASS_BRIGHT, 1, 12, 12, 4))
	status_banner.visible = false
	add_child(status_banner)

	status_lbl = Label.new()
	status_lbl.text = ""
	status_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_banner.add_child(status_lbl)

	# Bottom-Center 5-Lens Arched Brass & Damask Medallion Dock
	var damask: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	dock_panel = V3Ornaments.ShapedSlabContainer.new(22.0, 22.0, 0.0, 0.0, damask)
	dock_panel.name = "LensDockPanel"
	dock_panel.add_theme_constant_override("margin_left", 18)
	dock_panel.add_theme_constant_override("margin_right", 18)
	dock_panel.add_theme_constant_override("margin_top", 6)
	dock_panel.add_theme_constant_override("margin_bottom", 6)
	add_child(dock_panel)
	if ui_root != null:
		ui_root.register_blocker(dock_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_panel.add_child(hb)

	for ls_v in LENSES:
		var ls: Dictionary = ls_v
		var lid: String = str(ls.get("id", ""))
		var btn := Button.new()
		btn.name = "Lens_" + lid
		btn.custom_minimum_size = Vector2(52.0, 52.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if vtheme != null:
			btn.add_theme_stylebox_override("normal", vtheme.medallion_style(false, false))
			btn.add_theme_stylebox_override("hover", vtheme.medallion_style(true, false))
			btn.add_theme_stylebox_override("focus", vtheme.medallion_style(true, false))
		else:
			btn.add_theme_stylebox_override("normal", Vic3Theme.round_button_style(Color(0.11, 0.18, 0.19, 0.96), Vic3Theme.BRASS_FRAME, 2))
			btn.add_theme_stylebox_override("hover", Vic3Theme.round_button_style(Color(0.18, 0.28, 0.30, 0.98), Vic3Theme.BRASS_BRIGHT, 2))
		var cap_id: String = lid
		btn.pressed.connect(func(): toggle_lens(cap_id))
		UIFeedback.bind_tactile(btn, ui_root.feedback if ui_root != null else null, "click", 1.07, 0.94)
		TooltipBinder.bind(btn, overlay, str(ls.get("tip", "")))

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 0)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var icon_k: String = str(ls.get("icon", ""))
		if vtheme != null and vtheme.icon_texture(icon_k) != null:
			var l_tint: Color = ls.get("tint", Vic3Theme.BRASS_BRIGHT)
			var ic: TextureRect = Vic3Theme.make_tinted_icon(vtheme, icon_k, 21.0, l_tint)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			vb.add_child(ic)

		var lb := Label.new()
		lb.text = str(ls.get("label", ""))
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 10)
		lb.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		lb.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		lb.add_theme_constant_override("shadow_offset_y", 1)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lb)

		var hk_l := Label.new()
		hk_l.text = str(ls.get("hotkey", ""))
		hk_l.position = Vector2(37.0, 2.0)
		hk_l.add_theme_font_size_override("font_size", 8)
		hk_l.add_theme_color_override("font_color", Color(0.90, 0.78, 0.48, 0.72))
		hk_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hk_l)

		hb.add_child(btn)
		_lens_btns[lid] = btn

	# Unfolding Full-Width Horizontal Action Tray (matches steam_v3_17!)
	tray_panel = V3Ornaments.ShapedSlabContainer.new(0.0, 0.0, 0.0, 0.0, damask)
	tray_panel.name = "LensActionTray"
	tray_panel.add_theme_constant_override("margin_left", 14)
	tray_panel.add_theme_constant_override("margin_right", 14)
	tray_panel.add_theme_constant_override("margin_top", 6)
	tray_panel.add_theme_constant_override("margin_bottom", 8)
	tray_panel.visible = false
	add_child(tray_panel)
	if ui_root != null:
		ui_root.register_blocker(tray_panel)

	var tray_v := VBoxContainer.new()
	tray_v.add_theme_constant_override("separation", 6)
	tray_panel.add_child(tray_v)

	# Sub-tab bar + far-right sculpted × close medallion
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	tray_v.add_child(top_bar)

	subtab_row = HBoxContainer.new()
	subtab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	subtab_row.add_theme_constant_override("separation", 4)
	top_bar.add_child(subtab_row)

	var close_btn := Button.new()
	var has_close: bool = (vtheme != null and vtheme.ui_texture("close_button") != null)
	close_btn.text = "" if has_close else "×"
	close_btn.theme_type_variation = "CloseMedallionButton" if has_close else "RoundNavButton"
	close_btn.custom_minimum_size = Vector2(28.0, 28.0)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(close_lens)
	top_bar.add_child(close_btn)

	# Horizontally scrollable action tile strip
	tile_scroll = ScrollContainer.new()
	tile_scroll.custom_minimum_size = Vector2(0.0, 82.0)
	tile_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tile_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tray_v.add_child(tile_scroll)

	tile_row = HBoxContainer.new()
	tile_row.add_theme_constant_override("separation", 6)
	tile_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tile_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile_scroll.add_child(tile_row)


func is_lens_open() -> bool:
	return active_lens != ""


func is_tool_armed() -> bool:
	return active_tool_kind != ""


func get_dock_global_rect() -> Rect2:
	return dock_panel.get_global_rect()


func toggle_lens(lens_id: String) -> void:
	if active_lens == lens_id:
		close_lens()
		return
	var was_open: bool = (active_lens != "")
	if ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open():
		ui_root.drawer_host.close_all()
	active_lens = lens_id
	active_tool_kind = ""
	active_tool_id = ""
	status_banner.visible = false
	match lens_id:
		"production":
			active_subtab = "工业"
		"political":
			active_subtab = "decrees"
		"diplomatic":
			active_subtab = "diplomacy"
		"military":
			active_subtab = "armies"
		"trade":
			active_subtab = "trade"
	_clear_map_overlay()
	_rebuild_tray()
	_layout()
	if not was_open and tray_panel.visible:
		var ty: float = tray_panel.position.y
		tray_panel.position.y = ty + 14.0
		tray_panel.modulate.a = 0.0
		var tw := tray_panel.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(tray_panel, "position:y", ty, 0.15)
		tw.tween_property(tray_panel, "modulate:a", 1.0, 0.13)
	lens_state_changed.emit(active_lens, active_tool_id)


func arm_build_tool(bid: String, close_drawers: bool = true) -> void:
	if close_drawers and ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open():
		ui_root.drawer_host.close_all()
	active_lens = "production"
	active_subtab = str(Data.BUILDINGS.get(bid, {}).get("group", "工业"))
	_select_tool("build", bid)
	_rebuild_tray()
	_layout()
	lens_state_changed.emit(active_lens, active_tool_id)


func arm_colonize_tool(close_drawers: bool = true) -> void:
	if close_drawers and ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open():
		ui_root.drawer_host.close_all()
	active_lens = "diplomatic"
	active_subtab = "diplomacy"
	_select_tool("colonize", "colonize")
	_rebuild_tray()


func arm_interest_tool(close_drawers: bool = true) -> void:
	if close_drawers and ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open():
		ui_root.drawer_host.close_all()
	active_lens = "diplomatic"
	active_subtab = "diplomacy"
	_select_tool("interest", "interest")
	_rebuild_tray()
	_layout()
	lens_state_changed.emit(active_lens, active_tool_id)


func close_lens() -> void:
	if active_lens == "" and active_tool_kind == "":
		return
	active_lens = ""
	active_subtab = ""
	active_tool_kind = ""
	active_tool_id = ""
	tray_panel.visible = false
	status_banner.visible = false
	_clear_map_overlay()
	_sync_medallion_styles()
	_layout()
	lens_state_changed.emit("", "")


func handle_escape() -> bool:
	if is_tool_armed():
		active_tool_kind = ""
		active_tool_id = ""
		status_banner.visible = false
		_clear_map_overlay()
		_rebuild_tray()
		return true
	if is_lens_open():
		close_lens()
		return true
	return false


func handle_map_click(rid: String, shift_held: bool) -> bool:
	if not is_tool_armed() or main_ref == null or main_ref.sim == null or rid == "":
		return false
	var sim = main_ref.sim
	var owner: String = str(sim.owners.get(rid, ""))
	var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
	match active_tool_kind:
		"build":
			if owner != sim.player:
				main_ref.notify("只能在本国领土上建造该建筑。")
				return true
			var cnt: int = 5 if shift_held else 1
			var built: int = 0
			for _i in range(cnt):
				if sim.enqueue(rid, active_tool_id, rname):
					built += 1
				else:
					break
			if built > 0:
				var bname: String = str(Data.BUILDINGS.get(active_tool_id, {}).get("name", active_tool_id))
				main_ref.notify_routine("已在 %s 排建 %s ×%d。" % [rname, bname, built])
			else:
				main_ref.notify(sim.last_error)
			_refresh_map_overlay()
			_rebuild_tray()
			return true
		"decree":
			if owner != sim.player:
				main_ref.notify("只能在本国州域颁布或撤销政令。")
				return true
			if sim.toggle_decree(rid, active_tool_id):
				main_ref.notify_routine("已更新 %s 的行政政令。" % rname)
			else:
				main_ref.notify(sim.last_error)
			_refresh_map_overlay()
			_rebuild_tray()
			return true
		"prospect":
			if owner != sim.player:
				main_ref.notify("只能在本国州域开展地质勘探。")
				return true
			if sim.prospect_region(rid):
				main_ref.notify("已完成 %s 地质勘探！" % rname)
			else:
				main_ref.notify(sim.last_error)
			_refresh_map_overlay()
			return true
		"colonize":
			if sim.start_colonization(rid):
				var sum_st: Dictionary = DiplomacyEngine.state_colony_summary(sim, rid)
				var st_nm: String = str(sum_st.get("state_name", rname))
				var clm_st: int = int(sum_st.get("claimed_provinces", 1))
				var tot_st: int = int(sum_st.get("total_provinces", 4))
				var parts_n: int = int(sum_st.get("parts_count", 1))
				var parts_note: String = (" · 涵盖 %d 处部落地" % parts_n) if parts_n > 1 else ""
				main_ref.notify("殖民远征队已在 %s 整州落脚（%d/%d 微地块%s），将自动按完整州推进。" % [st_nm, clm_st, tot_st, parts_note])
			else:
				main_ref.notify(sim.last_error)
			_refresh_map_overlay()
			_rebuild_tray()
			return true
		"interest":
			var rmeta_i: Dictionary = sim.regions_meta.get(rid, {})
			var sr_i: String = Data.strategic_region_for(rmeta_i)
			var sr_i_nm: String = Data.strategic_region_name(sr_i)
			var st_i: String = sim.interest_status(sr_i) if sim.has_method("interest_status") else "none"
			if st_i == "native":
				main_ref.notify("【%s】已有本国领土或属国，享有固有利益（不占名额）。" % sr_i_nm)
			elif st_i == "active" or st_i == "activating":
				main_ref.remove_interest(sr_i)
			else:
				main_ref.declare_interest(sr_i)
			_refresh_map_overlay()
			_rebuild_tray()
			return true
		"improve":
			if owner != "" and owner != sim.player and sim.countries.has(owner):
				main_ref.diplomatic_action(owner)
				_refresh_map_overlay()
				return true
			return true
		"play":
			if owner != "" and owner != sim.player and sim.countries.has(owner):
				main_ref.begin_play(owner, rid)
				close_lens()
				return true
			return true
		"march":
			if active_tool_id != "":
				if sim.march_army(active_tool_id, rid):
					main_ref.notify_routine("军团已受命开赴 %s。" % rname)
				else:
					main_ref.notify(sim.last_error)
				_refresh_map_overlay()
				return true
	return false


func _select_tool(kind: String, tool_id: String) -> void:
	if active_tool_kind == kind and active_tool_id == tool_id:
		active_tool_kind = ""
		active_tool_id = ""
		status_banner.visible = false
		_clear_map_overlay()
		_rebuild_tray()
		return
	active_tool_kind = kind
	active_tool_id = tool_id
	_refresh_map_overlay()
	_rebuild_tray()
	_layout()


func _refresh_map_overlay() -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var ov: Dictionary = {}
	match active_tool_kind:
		"build":
			var bspec: Dictionary = Data.BUILDINGS.get(active_tool_id, {})
			var bname: String = str(bspec.get("name", active_tool_id))
			status_lbl.text = "生产透镜：%s — 左键点击高亮州建造 1 级 · Shift+左键 5 级 · 右键/Esc 退出" % bname
			status_banner.visible = true
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				var rmeta: Dictionary = sim.regions_meta.get(rid, {})
				var lv: int = int(sim.buildings.get(rid, {}).get(active_tool_id, 0))
				if active_tool_id in Data.ARABLE_BUILDINGS and Data.crop_suitability_error(rmeta, active_tool_id, lv) != "":
					continue
				var dep_k: String = sim.deposit_key_for_building(active_tool_id) if sim.has_method("deposit_key_for_building") else ""
				if dep_k != "" and int(sim.effective_deposit_cap(rid, dep_k)) <= 0 and lv == 0:
					continue
				var cap_err: String = sim._construction_capacity_error(rid, active_tool_id) if sim.has_method("_construction_capacity_error") else ""
				var aff: bool = Data.has_resource_affinity(str(rmeta.get("resource", "")), active_tool_id)
				var q: int = int(sim.queued_building_count(rid, active_tool_id))
				var lbl: String = ("已满" if cap_err != "" else "Lv.%d%s%s" % [lv, (" +%d" % q) if q > 0 else "", " ★+25%" if aff else ""])
				ov[rid] = {
					"color": Vic3Theme.TEXT_DIM if cap_err != "" else (Vic3Theme.BRASS_BRIGHT if aff else Vic3Theme.GREEN),
					"alpha": 0.16 if cap_err != "" else (0.44 if aff else 0.30),
					"label": lbl,
					"eligible": cap_err == "",
				}
		"decree":
			var dname: String = str(Data.DECREES.get(active_tool_id, {}).get("name", active_tool_id))
			status_lbl.text = "政治透镜：%s — 左键点击本国州颁布/撤销 · 右键/Esc 退出" % dname
			status_banner.visible = true
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				var has_d: bool = active_tool_id in Array(sim.region_decrees.get(rid, []))
				ov[rid] = {
					"color": Vic3Theme.BRASS_BRIGHT if has_d else Vic3Theme.GREEN,
					"alpha": 0.46 if has_d else 0.24,
					"label": "已颁布 ✓" if has_d else "+ 颁布",
					"eligible": true,
				}
		"prospect":
			status_lbl.text = "地质勘探 — 左键点击本国州勘探矿藏 · 右键/Esc 退出"
			status_banner.visible = true
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != sim.player:
					continue
				var rid: String = str(rid_v)
				ov[rid] = {"color": Vic3Theme.ENTITY_CYAN, "alpha": 0.32, "label": "勘探", "eligible": true}
		"colonize":
			status_lbl.text = "殖民透镜（按完整州选取）— 金色：整州可立即殖民 · 琥珀：需先宣告该区战略利益 · 右键/Esc 退出"
			status_banner.visible = true
			var targets: Array = sim.colonizable_regions() if sim.has_method("colonizable_regions") else []
			for rid_v in targets:
				var item_l: Dictionary = rid_v if (rid_v is Dictionary) else {}
				var rid: String = str(item_l.get("id", rid_v))
				var ps_t: String = str(item_l.get("parent_state", DiplomacyEngine.state_parent_id(sim, rid)))
				var st_nm_t: String = str(item_l.get("name", sim.regions_meta.get(rid, {}).get("name", rid)))
				var parts_t: Array = Array(item_l.get("parts", [rid]))
				if parts_t.is_empty():
					parts_t = [rid]
				for p_v in parts_t:
					var p_rid: String = str(p_v)
					ov[p_rid] = {
						"color": Vic3Theme.BRASS_BRIGHT,
						"alpha": 0.48,
						"label": ("可殖民 ★ · %s" % st_nm_t) if p_rid == rid else "",
						"eligible": true,
						"suppress_dot": p_rid != rid,
						"state_group": ps_t,
					}
			for sum_ov in DiplomacyEngine.active_state_colony_summaries(sim):
				var pri_rid: String = str(sum_ov.get("primary_rid", ""))
				if pri_rid == "":
					continue
				var ps_c: String = str(sum_ov.get("parent_state", ""))
				var st_nm_c: String = str(sum_ov.get("state_name", sim.regions_meta.get(pri_rid, {}).get("name", pri_rid)))
				var tot_ov: int = int(sum_ov.get("total_provinces", 4))
				var clm_ov: int = int(sum_ov.get("claimed_provinces", 1))
				var paused_ov: bool = bool(sum_ov.get("paused_interest", false))
				var act_parts: Array = Array(sum_ov.get("active_rids", [pri_rid]))
				for ap_v in act_parts:
					var ap_rid: String = str(ap_v)
					ov[ap_rid] = {
						"color": Vic3Theme.AMBER if paused_ov else Vic3Theme.GREEN,
						"alpha": 0.44,
						"label": ("%s %d/%d格" % [st_nm_c, clm_ov, tot_ov]) if ap_rid == pri_rid else "",
						"eligible": false,
						"suppress_dot": true,
						"state_group": ps_c,
					}
			var need_list: Array = sim.colonizable_regions_needing_interest() if sim.has_method("colonizable_regions_needing_interest") else []
			for ni_v in need_list:
				var ni: Dictionary = ni_v
				var nrid: String = str(ni.get("id", ""))
				var ps_n: String = str(ni.get("parent_state", DiplomacyEngine.state_parent_id(sim, nrid)))
				var parts_n: Array = Array(ni.get("parts", [nrid]))
				if parts_n.is_empty():
					parts_n = [nrid]
				for np_v in parts_n:
					var np_rid: String = str(np_v)
					if not ov.has(np_rid):
						ov[np_rid] = {
							"color": Vic3Theme.AMBER,
							"alpha": 0.24,
							"label": ("需[%s]利益" % str(ni.get("sr_name", ""))) if np_rid == nrid else "",
							"eligible": false,
							"suppress_dot": true,
							"state_group": ps_n,
						}
		"interest":
			var used_i: int = sim.declared_interests.size()
			var max_i: int = sim.max_declared_interests() if sim.has_method("max_declared_interests") else 4
			status_lbl.text = "战略利益透镜 (%d/%d 已用) — 点击任意地区宣告或撤回该战略区利益 · 右键/Esc 退出" % [used_i, max_i]
			status_banner.visible = true
			for rid_v in sim.regions_meta:
				var rid: String = str(rid_v)
				var sr_k: String = Data.strategic_region_for(sim.regions_meta[rid_v])
				var st_k: String = sim.interest_status(sr_k) if sim.has_method("interest_status") else "none"
				if st_k == "native":
					ov[rid] = {"color": Vic3Theme.GREEN, "alpha": 0.28, "label": "", "eligible": true}
				elif st_k == "active":
					ov[rid] = {"color": Vic3Theme.BRASS_BRIGHT, "alpha": 0.45, "label": "已激活", "eligible": true}
				elif st_k == "activating":
					ov[rid] = {"color": Vic3Theme.AMBER, "alpha": 0.36, "label": "激活中", "eligible": true}
				else:
					var sr_col := Color(str(Data.STRATEGIC_REGIONS.get(sr_k, {}).get("color", "5c6870")))
					ov[rid] = {"color": sr_col, "alpha": 0.14, "label": "", "eligible": used_i < max_i}
		"improve", "play":
			var is_imp: bool = (active_tool_kind == "improve")
			status_lbl.text = ("外交透镜：改善关系 — 点击任意外国领土派遣使节" if is_imp else "外交透镜：领土博弈 — 点击外国目标州发起外交博弈") + " · 右键/Esc 退出"
			status_banner.visible = true
			for rid_v in sim.owners:
				var own: String = str(sim.owners[rid_v])
				if own == "" or own == sim.player or not sim.countries.has(own):
					continue
				if bool(sim.countries[own].get("decentralized", false)):
					continue
				var rel: int = int(sim.relations.get(own, 0))
				ov[str(rid_v)] = {
					"color": Vic3Theme.GREEN if is_imp else Vic3Theme.RED,
					"alpha": 0.28,
					"label": "",
					"eligible": true,
				}
		"march":
			status_lbl.text = "军事透镜：左键点击地图目标州下达军团进军指令 · 右键/Esc 退出"
			status_banner.visible = true
			for rid_v in sim.owners:
				var rid: String = str(rid_v)
				var own: String = str(sim.owners[rid_v])
				if own == sim.player:
					ov[rid] = {"color": Vic3Theme.BLUE, "alpha": 0.22, "label": "", "eligible": true}

	main_ref.lens_overlay = ov
	if main_ref.atlas != null:
		main_ref.atlas.sync_stage()


func _clear_map_overlay() -> void:
	if main_ref != null:
		main_ref.lens_overlay = {}
		if main_ref.atlas != null:
			main_ref.atlas.sync_stage()


func _rebuild_tray() -> void:
	_sync_medallion_styles()
	if active_lens == "" or main_ref == null or main_ref.sim == null:
		tray_panel.visible = false
		return
	tray_panel.visible = true
	var sim = main_ref.sim

	for c in subtab_row.get_children():
		c.queue_free()
	for c2 in tile_row.get_children():
		c2.queue_free()

	match active_lens:
		"production":
			_add_subtabs([
				{"id": "工业", "label": "城市工业"},
				{"id": "农业", "label": "农业种植"},
				{"id": "基建", "label": "基建与政务"},
				{"id": "奇观", "label": "帝国奇观"},
			])
			for bid_v in Data.BUILDINGS.keys():
				var bid: String = str(bid_v)
				var bspec: Dictionary = Data.BUILDINGS[bid]
				if str(bspec.get("group", "")) != active_subtab:
					continue
				var req_t: String = str(bspec.get("tech", ""))
				if req_t != "" and not (req_t in sim.completed_tech):
					continue
				var tot_lv: int = 0
				for rid_v in sim.owners:
					if str(sim.owners[rid_v]) == sim.player:
						tot_lv += int(sim.buildings.get(str(rid_v), {}).get(bid, 0))
				# 奇观：不满足国家 / 历史地区要求时不显示可建造磁贴。
				if not Data.wonder_eligible(sim, bid, bspec, tot_lv, 0):
					continue
				var selected: bool = (active_tool_kind == "build" and active_tool_id == bid)
				var btex: Texture2D = vtheme.building_texture(bid, active_subtab) if vtheme != null else null
				var cap_bid: String = bid
				_add_action_tile(str(bspec.get("name", bid)), btex, str(tot_lv), selected, func(): _select_tool("build", cap_bid), "tip:bld:%s:%s" % [sim.capital_region(), bid], Color.WHITE, true)
		"political":
			_add_subtabs([
				{"id": "decrees", "label": "州域政令"},
				{"id": "state_actions", "label": "州域行动"},
			])
			if active_subtab == "decrees":
				for did_v in Data.DECREES.keys():
					var did: String = str(did_v)
					var dspec: Dictionary = Data.DECREES[did]
					var act_cnt: int = 0
					for r_k in sim.region_decrees:
						if did in Array(sim.region_decrees[r_k]):
							act_cnt += 1
					var selected: bool = (active_tool_kind == "decree" and active_tool_id == did)
					var cap_did: String = did
					_add_action_tile(str(dspec.get("name", did)), vtheme.icon_texture("decree"), str(act_cnt), selected, func(): _select_tool("decree", cap_did), "tip:decree:" + did, Vic3Theme.tint_for_icon("decree"))
			else:
				_add_action_tile("地质勘探", vtheme.icon_texture("mine"), "", active_tool_kind == "prospect", func(): _select_tool("prospect", "prospect"), "", Vic3Theme.tint_for_icon("mine"))
		"diplomatic":
			_add_subtabs([{"id": "diplomacy", "label": "海外殖民与外交行动"}])
			var col_cnt: int = sim.colonies.size()
			var int_used: int = sim.declared_interests.size()
			var int_max: int = sim.max_declared_interests() if sim.has_method("max_declared_interests") else 4
			_add_action_tile("建立殖民地", vtheme.icon_texture("globe"), str(col_cnt), active_tool_kind == "colonize", func(): _select_tool("colonize", "colonize"), "concept:colonization", Vic3Theme.tint_for_icon("globe"))
			_add_action_tile("宣告战略利益", vtheme.icon_texture("spyglass"), "%d/%d" % [int_used, int_max], active_tool_kind == "interest", func(): _select_tool("interest", "interest"), "concept:colonization", Vic3Theme.tint_for_icon("diplomacy"))
			_add_action_tile("改善双边关系", vtheme.icon_texture("diplomacy"), str(sim.ongoing_diplomacy.size()), active_tool_kind == "improve", func(): _select_tool("improve", "improve"), "tip:influence", Vic3Theme.tint_for_icon("diplomacy"))
			_add_action_tile("发起领土博弈", vtheme.icon_texture("sword"), "", active_tool_kind == "play", func(): _select_tool("play", "play"), "concept:diplomatic_play", Vic3Theme.tint_for_icon("sword"))
			_add_action_tile("条约拟定", vtheme.icon_texture("scroll"), "", false, func():
				close_lens()
				main_ref.dip_view = "treaty_desk"
				main_ref.switch_tab("diplomacy")
			, "concept:treaties", Vic3Theme.tint_for_icon("scroll"))
		"military":
			_add_subtabs([{"id": "armies", "label": "陆军调度与总动员"}])
			# 总动员仅在博弈存续（谈判/战争）时有意义：和平期点击给出提示而非拒绝 toast。
			var ops_ok_lens: bool = str(sim.conflict.state.get("phase", "")) in ["negotiation", "war"]
			_add_action_tile("全国总动员", vtheme.icon_texture("military"), "", false, func():
				if ops_ok_lens:
					main_ref.mobilize()
				else:
					main_ref.notify("当前没有进行中的外交博弈或战争，无需动员。")
			, "tip:military", Vic3Theme.tint_for_icon("military"))
			for a_v in sim.armies:
				var a: Dictionary = a_v
				var aid: String = str(a.get("id", ""))
				var aname: String = str(a.get("name", aid))
				var au: Dictionary = a.get("units", {}) if a.get("units") is Dictionary else {}
				var cnt_str: String = "%d旅" % (int(au.get("infantry", 0)) + int(au.get("artillery", 0)) + int(au.get("cavalry", 0)))
				var cap_aid: String = aid
				_add_action_tile(aname, vtheme.icon_texture("sword"), cnt_str, active_tool_kind == "march" and active_tool_id == aid, func(): _select_tool("march", cap_aid), "tip:military", Vic3Theme.tint_for_icon("sword"))
		"trade":
			_add_subtabs([{"id": "trade", "label": "市场与贸易快捷操作"}])
			_add_action_tile("国内商品行情", vtheme.icon_texture("market"), "", false, func():
				close_lens()
				main_ref.market_view = "goods"
				main_ref.switch_tab("market")
			, "concept:tariffs", Vic3Theme.tint_for_icon("market"))
			_add_action_tile("贸易航线图层", vtheme.icon_texture("ship"), "", false, func():
				main_ref.set_layer("trade")
			, "tip:map_mode:trade", Vic3Theme.tint_for_icon("ship"))
			_add_action_tile("财政预算调节", vtheme.icon_texture("budget"), "", false, func():
				close_lens()
				main_ref.market_view = "budget"
				main_ref.switch_tab("market")
			, "tip:treasury", Vic3Theme.tint_for_icon("budget"))


func _add_subtabs(tabs: Array) -> void:
	for t_v in tabs:
		var t: Dictionary = t_v
		var tid: String = str(t.get("id", ""))
		var is_act: bool = (tid == active_subtab)
		var b := Button.new()
		b.text = str(t.get("label", tid))
		b.custom_minimum_size = Vector2(96.0, 28.0)
		b.theme_type_variation = "ActiveButton" if is_act else "Button"
		if vtheme != null:
			b.add_theme_stylebox_override("normal", vtheme.tab_textured_style(is_act))
		b.add_theme_color_override("font_color", Color("#fff4d4") if is_act else Vic3Theme.TEXT_MUTED)
		b.add_theme_font_size_override("font_size", 11)
		var cap_t: String = tid
		b.pressed.connect(func():
			active_subtab = cap_t
			_rebuild_tray()
		)
		subtab_row.add_child(b)


func _add_action_tile(title: String, tex: Texture2D, count_badge: String, selected: bool, on_click: Callable, tip_key: String, icon_tint: Color = Color.WHITE, is_plate: bool = false) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(82.0, 78.0)
	if vtheme != null:
		btn.add_theme_stylebox_override("normal", vtheme.card_style(selected, selected))
		btn.add_theme_stylebox_override("hover", vtheme.card_style(true, true))
	else:
		btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(
			Color("#254741") if selected else Color("#152023"),
			Vic3Theme.BRASS_BRIGHT if selected else Vic3Theme.HAIRLINE,
			2 if selected else 1, 5, 4, 4
		))
	btn.pressed.connect(on_click)
	UIFeedback.bind_tactile(btn, ui_root.feedback if ui_root != null else null, "click", 1.04, 0.96)
	if tip_key != "":
		TooltipBinder.bind(btn, overlay, tip_key)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	if tex != null:
		if is_plate:
			var art := Control.new()
			art.custom_minimum_size = Vector2(56.0, 38.0)
			art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art.add_child(ic)
			var f_tex: Texture2D = vtheme.ui_texture("card_frame") if vtheme != null else null
			if f_tex != null:
				var np := NinePatchRect.new()
				np.texture = f_tex
				np.patch_margin_left = 8
				np.patch_margin_top = 8
				np.patch_margin_right = 8
				np.patch_margin_bottom = 8
				np.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				np.mouse_filter = Control.MOUSE_FILTER_IGNORE
				art.add_child(np)
			vb.add_child(art)
		else:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(34.0, 32.0)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ic.modulate = icon_tint
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(ic)

	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.custom_minimum_size = Vector2(72.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if selected else Vic3Theme.TEXT_TITLE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lbl)

	if count_badge != "" and count_badge != "0":
		var bdg := PanelContainer.new()
		bdg.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.06, 0.09, 0.10, 0.90), Vic3Theme.BRASS_FRAME, 1, 8, 4, 0))
		bdg.position = Vector2(52.0, 2.0)
		bdg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bdg_l := Label.new()
		bdg_l.text = count_badge
		bdg_l.add_theme_font_size_override("font_size", 10)
		bdg_l.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		bdg_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bdg.add_child(bdg_l)
		btn.add_child(bdg)

	tile_row.add_child(btn)


func _sync_medallion_styles() -> void:
	for lid_v in _lens_btns.keys():
		var lid: String = str(lid_v)
		var btn: Button = _lens_btns[lid]
		var is_act: bool = (lid == active_lens)
		if vtheme != null:
			if is_act:
				btn.add_theme_stylebox_override("normal", vtheme.tex_box("round_button_wood_hover", 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, Color(1.22, 1.06, 0.78, 1.0), true))
			else:
				btn.add_theme_stylebox_override("normal", vtheme.medallion_style(false, false))
		else:
			btn.add_theme_stylebox_override("normal", Vic3Theme.round_button_style(
				Color("#275952") if is_act else Color(0.11, 0.18, 0.19, 0.96),
				Vic3Theme.BRASS_BRIGHT if is_act else Vic3Theme.BRASS_FRAME,
				2
			))


func refresh(force: bool = false) -> void:
	if main_ref == null:
		return
	var hide_for_full_drawer: bool = (ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.is_drawer_open() and ui_root.drawer_host.current_tier in [2, 3])
	visible = bool(main_ref.campaign_started) and str(main_ref.modal) != "country_select" and not hide_for_full_drawer
	if not visible:
		_last_lens_sig = ""
		return
	var ticker_on: bool = (ui_root != null and ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.ticker_panel.visible)
	var vpsz: Vector2 = get_viewport_rect().size
	var l_sig: String = "%s|%s|%s|%s|%s|%.0fx%.0f" % [
		str(tray_panel.visible), str(status_banner.visible), str(ticker_on),
		active_lens, active_tool_id, vpsz.x, vpsz.y
	]
	if not force and l_sig == _last_lens_sig:
		return
	_last_lens_sig = l_sig
	_layout()


func _layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1600.0, 1000.0)
	var tray_h: float = 124.0 if tray_panel.visible else 0.0
	if tray_panel.visible:
		tray_panel.position = Vector2(56.0, vp.y - tray_h)
		tray_panel.size = Vector2(maxf(400.0, vp.x - 56.0), tray_h)
	dock_panel.reset_size()
	var dw: float = dock_panel.get_combined_minimum_size().x
	var dh: float = dock_panel.get_combined_minimum_size().y
	var dock_x: float = (vp.x - dw) * 0.5
	if not tray_panel.visible and ui_root != null and ui_root.map_mode_hub != null:
		var mb_w: float = float(ui_root.map_mode_hub.get_mode_bar_width())
		var ticker_on: bool = (ui_root.right_outliner != null and ui_root.right_outliner.visible and ui_root.right_outliner.ticker_panel.visible)
		var right_lim: float = (vp.x - 298.0) if ticker_on else (vp.x - 8.0)
		var max_dock_x: float = right_lim - mb_w - 10.0 - dw
		dock_x = clampf(dock_x, 118.0, maxf(118.0, max_dock_x))
	dock_panel.position = Vector2(dock_x, vp.y - tray_h - dh)
	if status_banner.visible:
		status_banner.reset_size()
		var sw: float = status_banner.get_combined_minimum_size().x
		status_banner.position = Vector2((vp.x - sw) * 0.5, dock_panel.position.y - 34.0)

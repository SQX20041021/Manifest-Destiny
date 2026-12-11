extends Control
## Lightweight CK3 / Victoria 3 right-click map context menu for quick state/country/colony actions.

const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const UIFeedback = preload("res://scripts/interface/core/ui_feedback.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var menu_panel: PanelContainer
var menu_box: VBoxContainer
var is_open: bool = false
var _open_tween: Tween


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme
	name = "MapContextMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if vtheme != null:
		theme = vtheme.godot_theme

	menu_panel = PanelContainer.new()
	menu_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_panel.add_theme_stylebox_override("panel", vtheme.tooltip_style(true) if vtheme != null else Vic3Theme.tooltip_card_style(true))
	menu_panel.custom_minimum_size = Vector2(224.0, 0.0)
	menu_panel.visible = false
	add_child(menu_panel)

	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 3)
	menu_panel.add_child(menu_box)


func open_for_region(rid: String, screen_pos: Vector2) -> void:
	if main_ref == null or main_ref.sim == null or rid == "":
		close_menu()
		return
	var sim = main_ref.sim
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	if rmeta.is_empty():
		close_menu()
		return
	var rname: String = str(rmeta.get("name", rid))
	var own: String = str(sim.owners.get(rid, ""))
	var is_mine: bool = (own == sim.player)
	var is_decent: bool = (own == "" or bool(sim.countries.get(own, {}).get("decentralized", false)))

	for ch in menu_box.get_children():
		ch.queue_free()

	var damask_tex: Texture2D = vtheme.ui_texture("header_pattern") if vtheme != null else null
	var hdr_band := V3Ornaments.DamaskBurgundyHeader.new(damask_tex, null, true)
	menu_box.add_child(hdr_band)

	var hdr_h := HBoxContainer.new()
	hdr_h.add_theme_constant_override("separation", 8)
	hdr_h.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_band.add_child(hdr_h)

	if own != "":
		var flag_n := UIComponents.make_flag_node(own, sim.countries.get(own, {}), Vector2(26.0, 17.0))
		hdr_h.add_child(flag_n)

	var hdr_v := VBoxContainer.new()
	hdr_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_v.add_theme_constant_override("separation", 0)
	hdr_h.add_child(hdr_v)

	var hdr := Label.new()
	hdr.text = rname
	hdr.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	if vtheme != null:
		hdr.add_theme_font_override("font", vtheme.font("display"))
	hdr.add_theme_font_size_override("font_size", 14)
	hdr_v.add_child(hdr)

	var sub := Label.new()
	if is_mine:
		sub.text = "本国直辖州"
		sub.add_theme_color_override("font_color", Vic3Theme.GREEN)
	elif is_decent:
		sub.text = "未殖民地 / 部落领地"
		sub.add_theme_color_override("font_color", Vic3Theme.AMBER)
	else:
		sub.text = sim.country_name(own)
		sub.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	sub.add_theme_font_size_override("font_size", 10)
	hdr_v.add_child(sub)

	if is_mine:
		_add_item("查看地区与产业", func(): main_ref.open_state_modal(rid), "crown", Vic3Theme.BRASS_BRIGHT)
		_add_item("生产透镜：就地建造", func():
			if ui_root != null and ui_root.bottom_lens != null:
				ui_root.bottom_lens.toggle_lens("production")
		, "construction")
		_add_item("政治透镜：颁布政令", func():
			if ui_root != null and ui_root.bottom_lens != null:
				ui_root.bottom_lens.toggle_lens("political")
		, "scroll")
		_add_item("地质勘探", func():
			if sim.prospect_region(rid):
				main_ref.notify("已完成 %s 地质勘探！" % rname)
			else:
				main_ref.notify(sim.last_error)
		, "mine")
	elif is_decent:
		var sum_cm: Dictionary = DiplomacyEngine.state_colony_summary(sim, rid)
		var in_col_cm: bool = not (sum_cm.get("active_rids", []) as Array).is_empty()
		var st_nm_cm: String = str(sum_cm.get("state_name", rname))
		if in_col_cm:
			_add_item("撤回整州殖民：%s" % st_nm_cm, func():
				main_ref.abandon_colony(rid)
			, "flag", Vic3Theme.RED)
		else:
			var sibs_cm: Array[String] = DiplomacyEngine.colonizable_state_siblings(sim, rid)
			var col_lbl_cm: String = ("发起整州殖民：%s（%d处部落地）" % [st_nm_cm, sibs_cm.size()]) if sibs_cm.size() > 1 else ("发起整州殖民：%s" % st_nm_cm)
			_add_item(col_lbl_cm, func():
				main_ref.start_colony(rid)
			, "flag", Vic3Theme.BRASS_BRIGHT)
		_add_item("查看地区情报", func(): main_ref.open_state_modal(rid), "globe")
	else:
		var oname: String = sim.country_name(own)
		_add_item("查看国家：%s" % oname, func(): main_ref.open_country_modal(own), "crown", Vic3Theme.BRASS_BRIGHT)
		_add_item("改善双边关系", func(): main_ref.diplomatic_action(own), "diplomacy")
		_add_item("发起外交博弈", func(): main_ref.begin_play(own, rid), "military")
		_add_item("查看地区详情", func(): main_ref.open_state_modal(rid), "scroll")

	menu_box.add_child(HSeparator.new())
	_add_item("定位至该地区", func():
		if main_ref.atlas != null:
			main_ref.atlas.smooth_focus_region(rid)
	, "compass")

	is_open = true
	menu_panel.visible = true
	menu_panel.reset_size()
	var sz: Vector2 = menu_panel.get_combined_minimum_size()
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1600.0, 1000.0)
	menu_panel.position = Vector2(
		clampf(screen_pos.x + 4.0, 8.0, maxf(8.0, vp.x - sz.x - 8.0)),
		clampf(screen_pos.y + 4.0, 8.0, maxf(8.0, vp.y - sz.y - 8.0))
	)
	if _open_tween != null and _open_tween.is_running():
		_open_tween.kill()
	menu_panel.modulate.a = 0.78
	_open_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(menu_panel, "modulate:a", 1.0, 0.10)
	if ui_root != null and ui_root.has_method("play_sfx"):
		ui_root.play_sfx("open")


func _add_item(label: String, cb: Callable, icon_key: String = "", accent: Color = Vic3Theme.TEXT_TITLE) -> void:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.theme_type_variation = "GhostButton"
	b.custom_minimum_size = Vector2(204.0, 28.0)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", accent)
	if vtheme != null and icon_key != "":
		var tex: Texture2D = vtheme.icon_texture(icon_key)
		if tex != null:
			b.icon = tex
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 15)
			b.add_theme_constant_override("h_separation", 8)
			var ic_tint: Color = Vic3Theme.tint_for_icon(icon_key)
			b.add_theme_color_override("icon_normal_color", ic_tint)
			b.add_theme_color_override("icon_hover_color", Color.WHITE)
	var fb = ui_root.feedback if ui_root != null else null
	UIFeedback.bind_tactile(b, fb, "click", 1.02, 0.97)
	b.pressed.connect(func():
		close_menu()
		cb.call()
	)
	menu_box.add_child(b)


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	if _open_tween != null and _open_tween.is_running():
		_open_tween.kill()
	menu_panel.visible = false


func handle_escape() -> bool:
	if is_open:
		close_menu()
		return true
	return false

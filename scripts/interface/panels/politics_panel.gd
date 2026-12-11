extends RefCounted
## Commercial-Grade Victoria 3 Tier L Full-Width Politics & Constitution Panel.
## - Tab 'coalition': Ruler/Heir, Legitimacy + Upper House, Government vs Opposition Cabinet with Live IG Clouts, Leaders, Parties & Elections
## - Tab 'laws': 3-Column 21-Slot Constitutional Law Matrix + Live 4-Outcome Enactment Workbench & Upper House Amendments
## - Tab 'institutions': Capital Institution Construction + V3 5-Step Tier Selector + Bureaucracy/Wages Readout
## - Tab 'movements': Political Movements (Support & Activism), Separatist/Revolution Alerts & Active State Decrees

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")
const CharacterPortrait = preload("res://scripts/interface/core/character_portrait.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")

const LAW_GROUP_ICONS := {
	"governance": "crown",
	"distribution_of_power": "congress",
	"citizenship": "flag",
	"church_and_state": "laurel",
	"bureaucracy": "quill",
	"army_model": "sword",
	"economic_system": "factory",
	"trade_policy": "sail_ship",
	"taxation": "banknote",
	"land_reform": "wheat",
	"colonization": "compass",
	"banking": "treasury",
	"policing": "shield",
	"education_system": "book",
	"health_system": "medal",
	"free_speech": "newspaper",
	"labor_rights": "anvil",
	"womens_rights": "liberty",
	"welfare": "coin",
	"migration": "globe",
	"slavery": "lock",
}

const MOVEMENT_META := [
	{"id": "labor", "name": "劳工社会主义运动", "igs": "工会", "desc": "推动劳工法、社会福利、累进税与议会共和。"},
	{"id": "reform", "name": "立宪自由改革运动", "igs": "知识分子 · 小市民", "desc": "主张扩大选举权、言论出版自由、公立学校与关税自由化。"},
	{"id": "royalist", "name": "保皇正统护教运动", "igs": "地主 · 虔信者", "desc": "捍卫君主威权、国教地位与传统书报治安制度。"},
	{"id": "national", "name": "民族主义与拓展运动", "igs": "武装力量 · 小市民", "desc": "号召整军备战、海外殖民拓展与民族整合。"},
	{"id": "abolition", "name": "废奴与人权平权运动", "igs": "知识分子 · 工会", "desc": "强烈要求立刻废除奴隶制（已废奴后活跃度归零）。"},
]

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "laws"
var selected_law_group: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true, tab_override: String = "", law_group_override: String = "") -> void:
	if main_ref == null or main_ref.sim == null:
		return
	if tab_override != "" and tab_override in ["coalition", "laws", "institutions", "movements"]:
		active_tab = tab_override
	elif active_tab == "decrees":
		active_tab = "movements"
	if law_group_override != "":
		selected_law_group = law_group_override
		active_tab = "laws"
	var sim = main_ref.sim
	var leg: int = int(sim.legitimacy()) if sim.has_method("legitimacy") else 60
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"politics",
		DrawerHost.WidthTier.TIER_L,
		"政治、内阁与国家法典",
		"内阁合法性 %d%% 【%s】 · 现行法典 %d 项 · 权威 %.0f" % [leg, sim.legitimacy_tier() if sim.has_method("legitimacy_tier") else "合法", sim.passed_laws.size(), float(sim.authority)],
		body,
		{"tab": active_tab, "law_group": selected_law_group},
		push_history
	)


func _build_body() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)

	var tabs := UIComponents.make_tab_strip([
		{"id": "coalition", "label": "内阁、党派与政府"},
		{"id": "laws", "label": "国家法典 (21 槽矩阵)"},
		{"id": "institutions", "label": "行政机构筹建与评级"},
		{"id": "movements", "label": "社会运动与地方政令"},
	], active_tab, func(tid: String):
		active_tab = tid
		main_ref.politics_view = tid
		open(false)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"coalition":
			_fill_government_tab(root)
		"laws":
			_fill_laws_matrix_tab(root)
		"institutions":
			_fill_institutions_tab(root)
		"movements":
			_fill_movements_tab(root)
	return root


func _fill_laws_matrix_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim

	# Top Pinned Active Enacting Law Banner
	var cur_ref: String = str(sim.reform)
	if cur_ref != "" and Data.LAWS.has(cur_ref):
		var ref_card := PanelContainer.new()
		ref_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
		TooltipBinder.bind_metric(ref_card, ui_root.tooltip_overlay, "reform_active")
		parent.add_child(ref_card)

		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 6)
		ref_card.add_child(rv)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 12)
		rv.add_child(rh)

		if vtheme.icon_texture("law") != null:
			rh.add_child(Vic3Theme.make_tinted_icon(vtheme, "law", 26.0))

		var lspec: Dictionary = Data.LAWS[cur_ref]
		var ch: Dictionary = sim.law_enactment_chances(cur_ref) if sim.has_method("law_enactment_chances") else {}
		var succ_p: int = int(round(float(ch.get("success", 25.0))))
		var adv_p: int = int(round(float(ch.get("advance", 25.0))))
		var deb_p: int = int(round(float(ch.get("debate", 35.0))))
		var stall_p: int = int(round(float(ch.get("stall", 15.0))))
		var est_wks: int = int(round(float(ch.get("est_total_weeks", 54.0))))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 3)
		rh.add_child(info_v)

		var stage_names := ["一读立项", "委员会审议", "最终表决"]
		var st_i: int = clampi(int(sim.reform_stage), 0, 2)
		var t_l := Label.new()
		t_l.text = "议会正在审议：《%s》 · 第 %d/3 阶段（%s） · 挫折 %d/3 · 预计全案约 %d 周" % [str(lspec.get("name", cur_ref)), st_i + 1, stage_names[st_i], int(sim.reform_stalls), est_wks]
		t_l.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		t_l.add_theme_font_override("font", vtheme.font("display"))
		t_l.add_theme_font_size_override("font_size", 14)
		info_v.add_child(t_l)

		var odd_l := Label.new()
		odd_l.text = "通过 %d%%  ·  推进 %d%%  ·  辩论 %d%%  ·  受阻 %d%%  ·  周期进度 %.0f%%" % [succ_p, adv_p, deb_p, stall_p, clampf(float(sim.reform_progress), 0.0, 100.0)]
		odd_l.add_theme_color_override("font_color", Vic3Theme.GREEN if succ_p >= stall_p else Vic3Theme.RED)
		odd_l.add_theme_font_size_override("font_size", 12)
		info_v.add_child(odd_l)

		var p_bar := ProgressBar.new()
		p_bar.min_value = 0.0
		p_bar.max_value = 100.0
		p_bar.value = clampf(float(sim.reform_progress), 0.0, 100.0)
		p_bar.show_percentage = false
		p_bar.custom_minimum_size = Vector2(0.0, 6.0)
		info_v.add_child(p_bar)

		var blocker: String = str(ch.get("blocker_reason", ""))
		if blocker != "":
			var bl := Label.new()
			bl.text = "审议阻力：%s" % blocker
			bl.add_theme_color_override("font_color", Vic3Theme.AMBER)
			bl.add_theme_font_size_override("font_size", 11)
			info_v.add_child(bl)

		# All 3 Upper House Amendments + Cancel
		var amend_used: String = str(sim.reform_amendment)
		var btn_box := HBoxContainer.new()
		btn_box.add_theme_constant_override("separation", 6)
		rh.add_child(btn_box)

		for am in [
			{"id": "gradual", "lbl": "渐进过渡", "tip": "上院让步+18% · 受阻率×0.80"},
			{"id": "funded", "lbl": "专项拨款 £5K", "tip": "耗 £5,000 · 通过率+6% · 上院让步+24%"},
			{"id": "compromise", "lbl": "折衷妥协", "tip": "通过率+4% · 受阻率×0.72 · 上院让步+30%"},
		]:
			var aid: String = str(am.id)
			var ab := Button.new()
			ab.text = str(am.lbl) + (" ✓" if amend_used == aid else "")
			ab.theme_type_variation = "ActiveButton" if amend_used == aid else "TimberButton"
			ab.disabled = amend_used != "" or (aid == "funded" and float(sim.treasury) < 5000.0)
			ab.custom_minimum_size = Vector2(0.0, 30.0)
			ab.add_theme_font_size_override("font_size", 11)
			TooltipBinder.bind_custom(ab, ui_root.tooltip_overlay, str(am.lbl), str(am.tip), "上议院修正案（每部法案限用 1 次）")
			var cap_a: String = aid
			ab.pressed.connect(func():
				main_ref.amend_law(cap_a)
				open(false)
			)
			btn_box.add_child(ab)

		var cancel_b := Button.new()
		cancel_b.text = "撤回法案"
		cancel_b.theme_type_variation = "DangerButton"
		cancel_b.custom_minimum_size = Vector2(0.0, 30.0)
		cancel_b.add_theme_font_size_override("font_size", 11)
		cancel_b.pressed.connect(func():
			main_ref.cancel_law_action()
			open(false)
		)
		btn_box.add_child(cancel_b)

	# Main Split: 3-Column 21-Slot Constitutional Matrix + Candidate Laws Side Pane
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	parent.add_child(split)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)

	var cols_hb := HBoxContainer.new()
	cols_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols_hb.add_theme_constant_override("separation", 14)
	sc.add_child(cols_hb)

	var pillars := [
		{"title": "权力结构", "cats": ["权力结构"]},
		{"title": "经济法典", "cats": ["经济法典"]},
		{"title": "社会与人权", "cats": ["社会制度", "人权法案"]},
	]
	var enacting_grp: String = Data.law_group_id(cur_ref) if (cur_ref != "" and Data.LAWS.has(cur_ref)) else ""

	for p_v in pillars:
		var p: Dictionary = p_v
		var col_v := VBoxContainer.new()
		col_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_v.add_theme_constant_override("separation", 5)
		cols_hb.add_child(col_v)

		var chdr := V3Ornaments.DamaskBurgundyHeader.new(vtheme.ui_texture("header_pattern"), null, true)
		col_v.add_child(chdr)
		var chl := Label.new()
		chl.text = str(p.title)
		chl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		chl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
		chl.add_theme_constant_override("shadow_offset_y", 1)
		chl.add_theme_font_override("font", vtheme.font("display"))
		chl.add_theme_font_size_override("font_size", 14)
		chdr.add_child(chl)

		var p_cats: Array = Array(p.cats)
		for lg_v in Data.LAW_GROUPS:
			var lg: Dictionary = lg_v
			if not (str(lg.get("cat", "")) in p_cats):
				continue
			var lg_id: String = str(lg.get("id", ""))
			var cur_law: String = sim.active_law_in_group(lg_id) if sim.has_method("active_law_in_group") else _active_law_for_group(sim, lg_id)
			var cur_name: String = str(Data.LAWS.get(cur_law, {}).get("name", "未立项")) if cur_law != "" else "未立项"
			var alts: Array = _candidate_laws_for_group(sim, lg_id, cur_law)
			var is_sel: bool = (lg_id == selected_law_group)
			var is_enacting: bool = (lg_id == enacting_grp)

			var slot_btn := Button.new()
			slot_btn.name = "LawSlot_" + lg_id
			slot_btn.custom_minimum_size = Vector2(0.0, 52.0)
			slot_btn.add_theme_stylebox_override("normal", vtheme.card_style(is_sel or is_enacting, is_sel or is_enacting))
			slot_btn.add_theme_stylebox_override("hover", vtheme.card_style(true, true))
			var cap_lg: String = lg_id
			slot_btn.pressed.connect(func():
				selected_law_group = "" if selected_law_group == cap_lg else cap_lg
				open(false)
			)
			TooltipBinder.bind(slot_btn, ui_root.tooltip_overlay, "tip:law_group:" + lg_id)
			col_v.add_child(slot_btn)

			var shb := HBoxContainer.new()
			shb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			shb.offset_left = 10.0
			shb.offset_right = -10.0
			shb.offset_top = 3.0
			shb.offset_bottom = -3.0
			shb.add_theme_constant_override("separation", 9)
			shb.alignment = BoxContainer.ALIGNMENT_CENTER
			shb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_btn.add_child(shb)

			var lg_icon: String = str(LAW_GROUP_ICONS.get(lg_id, "law"))
			var badge_pnl := PanelContainer.new()
			badge_pnl.custom_minimum_size = Vector2(34.0, 34.0)
			badge_pnl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			badge_pnl.add_theme_stylebox_override("panel", vtheme.medallion_style(false, is_sel or is_enacting))
			badge_pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shb.add_child(badge_pnl)
			if vtheme.icon_texture(lg_icon) != null:
				var ic_wrap := CenterContainer.new()
				ic_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ic_wrap.add_child(Vic3Theme.make_tinted_icon(vtheme, lg_icon, 18.0))
				badge_pnl.add_child(ic_wrap)

			var tv := VBoxContainer.new()
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tv.alignment = BoxContainer.ALIGNMENT_CENTER
			tv.add_theme_constant_override("separation", 1)
			tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shb.add_child(tv)

			var gl_lbl := Label.new()
			gl_lbl.text = str(lg.get("name", lg_id)) + (" 【审议中】" if is_enacting else "")
			gl_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD if (is_sel or is_enacting) else Vic3Theme.TEXT_MUTED)
			gl_lbl.add_theme_font_size_override("font_size", 10)
			gl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tv.add_child(gl_lbl)

			var cn_lbl := Label.new()
			cn_lbl.text = cur_name
			cn_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
			cn_lbl.add_theme_font_override("font", vtheme.font("display"))
			cn_lbl.add_theme_font_size_override("font_size", 13)
			cn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tv.add_child(cn_lbl)

			var alt_lbl := Label.new()
			alt_lbl.text = "%d ⇄" % alts.size()
			alt_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if not alts.is_empty() else Vic3Theme.TEXT_DIM)
			alt_lbl.add_theme_font_size_override("font_size", 12)
			alt_lbl.add_theme_font_override("font", vtheme.font("numbers"))
			alt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shb.add_child(alt_lbl)

	# Right Candidate Laws Selector Panel
	if selected_law_group != "":
		var cand_pnl := PanelContainer.new()
		cand_pnl.name = "CandidateLawsPanel"
		cand_pnl.custom_minimum_size = Vector2(390.0, 0.0)
		cand_pnl.add_theme_stylebox_override("panel", vtheme.drawer_shell_style())
		split.add_child(cand_pnl)

		var cm_pad := MarginContainer.new()
		cm_pad.add_theme_constant_override("margin_left", 10)
		cm_pad.add_theme_constant_override("margin_right", 10)
		cm_pad.add_theme_constant_override("margin_top", 10)
		cm_pad.add_theme_constant_override("margin_bottom", 10)
		cand_pnl.add_child(cm_pad)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		cm_pad.add_child(cv)

		var grp_name: String = selected_law_group
		for lg_v in Data.LAW_GROUPS:
			if str((lg_v as Dictionary).get("id", "")) == selected_law_group:
				grp_name = str((lg_v as Dictionary).get("name", selected_law_group))
				break

		var top_h := HBoxContainer.new()
		cv.add_child(top_h)
		var ch := Label.new()
		ch.text = "候选法案：%s" % grp_name
		ch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		ch.add_theme_font_override("font", vtheme.font("display"))
		ch.add_theme_font_size_override("font_size", 14)
		top_h.add_child(ch)

		var xbtn := Button.new()
		xbtn.text = "" if vtheme.ui_texture("close_button") != null else "×"
		xbtn.theme_type_variation = "CloseMedallionButton" if vtheme.ui_texture("close_button") != null else "RoundNavButton"
		xbtn.custom_minimum_size = Vector2(28.0, 28.0)
		xbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		xbtn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		xbtn.pressed.connect(func():
			selected_law_group = ""
			open(false)
		)
		top_h.add_child(xbtn)
		cv.add_child(UIComponents.make_ornamental_divider(vtheme))

		var c_sc := UIComponents.make_smooth_scroll()
		cv.add_child(c_sc)
		var c_list := VBoxContainer.new()
		c_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c_list.add_theme_constant_override("separation", 6)
		c_sc.add_child(c_list)

		var cur_l: String = sim.active_law_in_group(selected_law_group) if sim.has_method("active_law_in_group") else _active_law_for_group(sim, selected_law_group)
		for lid_v in Data.LAWS.keys():
			var lid: String = str(lid_v)
			var lspec: Dictionary = Data.LAWS[lid]
			if str(lspec.get("law_group", "")) != selected_law_group:
				continue
			var is_cur: bool = (lid == cur_l)
			var is_act_en: bool = (lid == cur_ref)
			var req_t: String = str(lspec.get("tech", ""))
			var unlocked: bool = (req_t == "" or req_t in sim.completed_tech)
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", vtheme.card_style(is_cur or is_act_en, is_cur or is_act_en))
			TooltipBinder.bind(card, ui_root.tooltip_overlay, "tip:law:" + lid)
			c_list.add_child(card)

			var lv := VBoxContainer.new()
			lv.add_theme_constant_override("separation", 4)
			card.add_child(lv)

			var lhb := HBoxContainer.new()
			lv.add_child(lhb)
			var lnm := Label.new()
			lnm.text = str(lspec.get("name", lid)) + (" 【现行】" if is_cur else (" 【审议中】" if is_act_en else ""))
			lnm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lnm.add_theme_color_override("font_color", Vic3Theme.GREEN if is_cur else (Vic3Theme.BRASS_BRIGHT if is_act_en else Vic3Theme.TEXT_TITLE))
			lnm.add_theme_font_override("font", vtheme.font("display"))
			lnm.add_theme_font_size_override("font_size", 13)
			lhb.add_child(lnm)

			var ch_d: Dictionary = sim.law_enactment_chances(lid) if (not is_cur and unlocked and sim.has_method("law_enactment_chances")) else {}
			if not ch_d.is_empty():
				var s_i: int = int(round(float(ch_d.get("success", 20.0))))
				var a_i: int = int(round(float(ch_d.get("advance", 20.0))))
				var f_i: int = int(round(float(ch_d.get("stall", 20.0))))
				var odd_b := Label.new()
				odd_b.text = "通%d%% · 进%d%% · 阻%d%%" % [s_i, a_i, f_i]
				odd_b.add_theme_color_override("font_color", Vic3Theme.GREEN if s_i >= f_i else Vic3Theme.RED)
				odd_b.add_theme_font_size_override("font_size", 10)
				lhb.add_child(odd_b)

			var desc := Label.new()
			desc.text = str(lspec.get("desc", ""))
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			desc.add_theme_font_size_override("font_size", 11)
			lv.add_child(desc)

			# Supporting / Opposing IG Alignment Pills
			if not ch_d.is_empty():
				var st_flow := HFlowContainer.new()
				st_flow.add_theme_constant_override("h_separation", 4)
				st_flow.add_theme_constant_override("v_separation", 3)
				for sup_g in Array(ch_d.get("gov_support_igs", [])):
					st_flow.add_child(UIComponents.make_badge("✓朝:%s" % str(sup_g), Vic3Theme.GREEN, true, 9))
				for sup_o in Array(ch_d.get("out_support_igs", [])):
					st_flow.add_child(UIComponents.make_badge("+野:%s" % str(sup_o), Vic3Theme.GREEN, false, 9))
				for opp_g in Array(ch_d.get("gov_oppose_igs", [])):
					st_flow.add_child(UIComponents.make_badge("✕朝:%s" % str(opp_g), Vic3Theme.RED, true, 9))
				for opp_o in Array(ch_d.get("out_oppose_igs", [])):
					st_flow.add_child(UIComponents.make_badge("−野:%s" % str(opp_o), Vic3Theme.RED, false, 9))
				if st_flow.get_child_count() > 0:
					lv.add_child(st_flow)

			if not is_cur and unlocked and cur_ref == "":
				var cap_lid: String = lid
				var prop_b := Button.new()
				prop_b.text = "向议会提议该法案（约 %d 周）" % int(round(float(ch_d.get("est_total_weeks", 54.0))))
				prop_b.theme_type_variation = "PrimaryButton"
				prop_b.custom_minimum_size = Vector2(0.0, 34.0)
				prop_b.pressed.connect(func():
					main_ref.enact(cap_lid)
					open(false)
				)
				lv.add_child(prop_b)
			elif not unlocked:
				var lk_l := Label.new()
				lk_l.text = "需前置科技：%s" % str(Data.TECHS.get(req_t, {}).get("name", req_t))
				lk_l.add_theme_color_override("font_color", Vic3Theme.AMBER)
				lk_l.add_theme_font_size_override("font_size", 10)
				lv.add_child(lk_l)


func _fill_government_tab(parent: VBoxContainer) -> void:
	## Authentic 2-Column Politics -> Government Workbench with Live IG Clouts, Ruler/Heir, Upper House & Parties/Elections.
	var sim = main_ref.sim
	var leg: int = int(sim.legitimacy()) if sim.has_method("legitimacy") else 60
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	# LEFT COLUMN: Head of State / Heir + Legitimacy & Upper House + In-Gov Coalition
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	cols.add_child(left_v)

	# 1. Head of State & Heir Card
	var ruler_d: Dictionary = sim.ruler if sim.ruler is Dictionary else {}
	var r_card := PanelContainer.new()
	r_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	left_v.add_child(r_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	r_card.add_child(rv)

	var rhb := HBoxContainer.new()
	rhb.add_theme_constant_override("separation", 10)
	rv.add_child(rhb)
	rhb.add_child(CharacterPortrait.make_framed(vtheme, ruler_d, Vector2(58.0, 66.0), sim.player, "ruler", ui_root.tooltip_overlay))

	var rt_v := VBoxContainer.new()
	rt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhb.add_child(rt_v)
	var r_nm := Label.new()
	r_nm.text = "%s · %s（%d 岁）" % [str(ruler_d.get("title", "国家元首")), str(ruler_d.get("name", "执政官")), int(ruler_d.get("age", 42))]
	r_nm.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
	r_nm.add_theme_font_override("font", vtheme.font("display"))
	r_nm.add_theme_font_size_override("font_size", 14)
	rt_v.add_child(r_nm)

	var r_sub := Label.new()
	r_sub.text = "所属集团：%s  ·  意识形态：%s  ·  特质：%s  ·  权威%+.0f / 合法性%+d" % [
		str(ruler_d.get("ig", "-")),
		str(ruler_d.get("ideology", "稳健")),
		str(ruler_d.get("trait", "常规")),
		float(ruler_d.get("auth_mod", 0.0)),
		int(ruler_d.get("leg_mod", 0)),
	]
	r_sub.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
	r_sub.add_theme_font_size_override("font_size", 11)
	rt_v.add_child(r_sub)

	var heir_v = sim.get("heir")
	if heir_v is Dictionary and not (heir_v as Dictionary).is_empty():
		var hd: Dictionary = heir_v
		var heir_hb := HBoxContainer.new()
		heir_hb.add_theme_constant_override("separation", 8)
		heir_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		rv.add_child(heir_hb)
		heir_hb.add_child(CharacterPortrait.make_framed(vtheme, hd, Vector2(32.0, 36.0), sim.player, "heir", ui_root.tooltip_overlay))
		var h_lbl := Label.new()
		h_lbl.text = "顺位继承人：%s（%d 岁 · %s · %s）" % [str(hd.get("name", "王储")), int(hd.get("age", 18)), str(hd.get("ig", "-")), str(hd.get("ideology", "-"))]
		h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		h_lbl.add_theme_font_size_override("font_size", 11)
		heir_hb.add_child(h_lbl)

	# 2. Legitimacy & Upper House Bar
	var leg_card := PanelContainer.new()
	leg_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Vic3Theme.SLATE_SURFACE, Vic3Theme.BRASS_FRAME, 1, 5, 12, 8))
	TooltipBinder.bind_metric(leg_card, ui_root.tooltip_overlay, "legitimacy")
	left_v.add_child(leg_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	leg_card.add_child(lv)
	var leg_t := Label.new()
	leg_t.text = "执政内阁合法性：%d%% 【%s】" % [leg, sim.legitimacy_tier() if sim.has_method("legitimacy_tier") else "合法"]
	leg_t.add_theme_color_override("font_color", Vic3Theme.GREEN if leg >= 75 else (Vic3Theme.RED if leg < 25 else Vic3Theme.BRASS_BRIGHT))
	leg_t.add_theme_font_override("font", vtheme.font("display"))
	leg_t.add_theme_font_size_override("font_size", 14)
	lv.add_child(leg_t)

	var lbar := ProgressBar.new()
	lbar.min_value = 0.0
	lbar.max_value = 100.0
	lbar.value = float(leg)
	lbar.show_percentage = false
	lbar.custom_minimum_size = Vector2(0.0, 8.0)
	lv.add_child(lbar)

	if sim.has_method("upper_house_seats"):
		var uh: Dictionary = sim.upper_house_seats()
		var uh_flow := HFlowContainer.new()
		uh_flow.add_theme_constant_override("h_separation", 4)
		uh_flow.add_theme_constant_override("v_separation", 3)
		for ug_v in uh.keys():
			var ug: String = str(ug_v)
			uh_flow.add_child(UIComponents.make_badge("%s %d席" % [ug, int(uh[ug])], Vic3Theme.BRASS_BRIGHT if ug in sim.government_igs else Vic3Theme.TEXT_MUTED, ug in sim.government_igs, 10))
		lv.add_child(uh_flow)

	var gov_hdr := UIComponents.make_section_header(vtheme, "在朝执政联盟", "%d 个利益集团" % sim.government_igs.size())
	left_v.add_child(gov_hdr)

	var sc_l := UIComponents.make_smooth_scroll()
	left_v.add_child(sc_l)
	var gov_list := VBoxContainer.new()
	gov_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gov_list.add_theme_constant_override("separation", 6)
	sc_l.add_child(gov_list)

	# RIGHT COLUMN: Parties & Elections + Opposition + Marginalized IGs
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	cols.add_child(right_v)

	# Parties & Elections Box
	if PoliticsEngine.has_elections(sim):
		if (sim.parties as Array).is_empty():
			PoliticsEngine.refresh_parties(sim)
		var el: Dictionary = sim.election if sim.election is Dictionary else {}
		var el_act: bool = bool(el.get("active", false))
		var p_card := PanelContainer.new()
		p_card.add_theme_stylebox_override("panel", vtheme.card_style(el_act, el_act))
		right_v.add_child(p_card)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 5)
		p_card.add_child(pv)

		var ph_lbl := Label.new()
		if el_act:
			ph_lbl.text = "全国大选竞选进行中 · 距投票日尚余 %d 周" % int(el.get("weeks_left", 0))
			ph_lbl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
		else:
			var next_w: int = int(el.get("next_week", 208))
			var rem_w: int = maxi(0, next_w - int(sim.week))
			ph_lbl.text = "政党与定期大选议程 · 距下次大选约 %d 周（上届胜党：%s）" % [rem_w, str(el.get("last_winner", "待选"))]
			ph_lbl.add_theme_color_override("font_color", Vic3Theme.CONCEPT_GOLD)
		ph_lbl.add_theme_font_override("font", vtheme.font("display"))
		ph_lbl.add_theme_font_size_override("font_size", 13)
		pv.add_child(ph_lbl)

		for p_item in sim.parties:
			var pt: Dictionary = p_item
			var pid: String = str(pt.get("id", ""))
			var p_in_gov: bool = bool(pt.get("in_gov", false))
			var prows := HBoxContainer.new()
			prows.add_theme_constant_override("separation", 6)
			pv.add_child(prows)

			var p_col := Color.from_string("#" + str(pt.get("color", "b8a472")), Vic3Theme.BRASS_BRIGHT)
			prows.add_child(UIComponents.make_badge(str(pt.get("name", pid)), p_col, p_in_gov, 11))

			var pig_lbl := Label.new()
			pig_lbl.text = "%s  ·  势力%d%% · 得票%.1f%% · 势头%+.0f%%" % ["、".join(Array(pt.get("igs", []))), int(pt.get("clout", 0)), float(pt.get("votes", 0.0)), float(pt.get("momentum", 0.0))]
			pig_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pig_lbl.clip_text = true
			pig_lbl.add_theme_color_override("font_color", Vic3Theme.TEXT_BODY)
			pig_lbl.add_theme_font_size_override("font_size", 10)
			prows.add_child(pig_lbl)

			var cap_pid: String = pid
			var pgov_b := Button.new()
			pgov_b.text = "整党退阁" if p_in_gov else "整党入阁"
			pgov_b.theme_type_variation = "" if p_in_gov else "TimberButton"
			pgov_b.custom_minimum_size = Vector2(68.0, 24.0)
			pgov_b.add_theme_font_size_override("font_size", 10)
			pgov_b.pressed.connect(func():
				main_ref.toggle_party_gov(cap_pid)
				open(false)
			)
			prows.add_child(pgov_b)

			if el_act:
				var bst_b := Button.new()
				bst_b.text = "造势 -10权"
				bst_b.custom_minimum_size = Vector2(70.0, 24.0)
				bst_b.add_theme_font_size_override("font_size", 10)
				bst_b.pressed.connect(func():
					main_ref.campaign_boost(cap_pid)
					open(false)
				)
				prows.add_child(bst_b)
	else:
		right_v.add_child(UIComponents.make_badge("非选举政体：未设政党席位，内阁由元首直接任免利益集团", Vic3Theme.TEXT_MUTED, false, 11))

	right_v.add_child(UIComponents.make_section_header(vtheme, "在野与边缘利益集团"))

	var sc_r := UIComponents.make_smooth_scroll()
	right_v.add_child(sc_r)
	var opp_list := VBoxContainer.new()
	opp_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opp_list.add_theme_constant_override("separation", 6)
	sc_r.add_child(opp_list)

	var marg_sec: Dictionary = UIComponents.make_collapsible_section(vtheme, "边缘化利益集团 (<5%)", "", false)
	var marg_cnt := 0

	var weights: Dictionary = PoliticsEngine.political_weights(sim)
	var ig_rows: Array = []
	for g_v in Data.GROUPS:
		var g: Dictionary = g_v
		var gname: String = str(g.get("name", ""))
		var clout: int = int(sim.effective_group_clout(gname)) if sim.has_method("effective_group_clout") else int(g.get("clout", 0))
		var appr: int = int(sim.effective_ig_approval(gname)) if sim.has_method("effective_ig_approval") else int(sim.group_approval.get(gname, 0))
		var wt_pct: float = float(weights.get(gname, 0.0)) * 100.0
		ig_rows.append({
			"name": gname,
			"clout": clout,
			"appr": appr,
			"weight": wt_pct,
			"in_gov": gname in sim.government_igs,
			"desc": str(g.get("desc", "")),
		})
	ig_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.clout) > int(b.clout))

	for r_v in ig_rows:
		var r: Dictionary = r_v
		var card: PanelContainer = _make_ig_card(str(r.name), float(r.clout), int(r.appr), float(r.weight), bool(r.in_gov), str(r.desc))
		if bool(r.in_gov):
			gov_list.add_child(card)
		elif float(r.clout) < 5.0:
			(marg_sec.body as VBoxContainer).add_child(card)
			marg_cnt += 1
		else:
			opp_list.add_child(card)

	if marg_cnt > 0:
		(marg_sec.header as Button).text = "▸ 边缘化利益集团 (%d)" % marg_cnt
		opp_list.add_child(marg_sec.root)
	else:
		(marg_sec.root as Node).free()


func _make_ig_card(gname: String, clout: float, appr: int, weight_pct: float, in_gov: bool, desc: String) -> PanelContainer:
	var sim = main_ref.sim
	var stance: int = int(sim.ig_stance.get(gname, 0)) if sim.ig_stance is Dictionary else 0
	var ld: Dictionary = sim.ig_leaders.get(gname, {}) if sim.ig_leaders is Dictionary else {}
	var pnl := PanelContainer.new()
	pnl.add_theme_stylebox_override("panel", Vic3Theme.flat_box(
		Color(0.13, 0.21, 0.21, 0.94) if in_gov else Vic3Theme.ROW_ODD,
		Vic3Theme.BRASS_FRAME if in_gov else Vic3Theme.HAIRLINE,
		1, 4, 10, 7
	))
	TooltipBinder.bind(pnl, ui_root.tooltip_overlay, "tip:ig:" + gname)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pnl.add_child(vb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)

	var nm := Label.new()
	nm.text = gname
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if in_gov else Vic3Theme.TEXT_TITLE)
	nm.add_theme_font_override("font", vtheme.font("display"))
	nm.add_theme_font_size_override("font_size", 13)
	hb.add_child(nm)

	var cl := Label.new()
	cl.text = "政治势力 %.0f%% (议席权 %.1f%%)" % [clout, weight_pct]
	cl.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	cl.add_theme_font_override("font", vtheme.font("numbers"))
	cl.add_theme_font_size_override("font_size", 11)
	hb.add_child(cl)

	var ap := Label.new()
	ap.text = "好感 %+d" % appr
	ap.add_theme_color_override("font_color", Vic3Theme.GREEN if appr >= 5 else (Vic3Theme.RED if appr <= -5 else Vic3Theme.TEXT_MUTED))
	ap.add_theme_font_override("font", vtheme.font("numbers"))
	ap.add_theme_font_size_override("font_size", 11)
	hb.add_child(ap)

	if not ld.is_empty():
		var ld_hb := HBoxContainer.new()
		ld_hb.add_theme_constant_override("separation", 8)
		ld_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(ld_hb)
		var ld_copy: Dictionary = ld.duplicate()
		if not ld_copy.has("ig"):
			ld_copy["ig"] = gname
		ld_hb.add_child(CharacterPortrait.make_framed(vtheme, ld_copy, Vector2(32.0, 36.0), sim.player, "ig_leader", ui_root.tooltip_overlay))
		var ld_lbl := Label.new()
		ld_lbl.text = "领袖：%s（%d岁 · %s · %s）" % [str(ld.get("name", "代表")), int(ld.get("age", 40)), str(ld.get("ideology", "温和")), str(ld.get("trait", "实用主义"))]
		ld_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ld_lbl.add_theme_color_override("font_color", Vic3Theme.ENTITY_CYAN)
		ld_lbl.add_theme_font_size_override("font_size", 10)
		ld_hb.add_child(ld_lbl)

	var dl := Label.new()
	dl.text = desc
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	dl.add_theme_font_size_override("font_size", 10)
	vb.add_child(dl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 5)
	vb.add_child(btns)

	var cap_g: String = gname
	var gov_b := Button.new()
	gov_b.text = "移出内阁" if in_gov else "邀请入阁"
	gov_b.theme_type_variation = "" if in_gov else "TimberButton"
	gov_b.custom_minimum_size = Vector2(0.0, 26.0)
	gov_b.add_theme_font_size_override("font_size", 11)
	gov_b.pressed.connect(func():
		main_ref.toggle_gov_ig(cap_g)
		open(false)
	)
	btns.add_child(gov_b)

	var bol_b := Button.new()
	bol_b.text = "扶持中 ✓" if stance == 1 else "扶持"
	bol_b.custom_minimum_size = Vector2(0.0, 26.0)
	bol_b.add_theme_font_size_override("font_size", 11)
	bol_b.pressed.connect(func():
		main_ref.bolster_ig(cap_g, 0 if stance == 1 else 1)
		open(false)
	)
	btns.add_child(bol_b)

	var sup_b := Button.new()
	sup_b.text = "打压中 ✓" if stance == -1 else "打压"
	sup_b.custom_minimum_size = Vector2(0.0, 26.0)
	sup_b.add_theme_font_size_override("font_size", 11)
	sup_b.pressed.connect(func():
		main_ref.bolster_ig(cap_g, 0 if stance == -1 else -1)
		open(false)
	)
	btns.add_child(sup_b)

	var rep_b := Button.new()
	rep_b.text = "改选领袖 (-15权)"
	rep_b.custom_minimum_size = Vector2(0.0, 26.0)
	rep_b.disabled = float(sim.authority) < 15.0
	if rep_b.disabled:
		TooltipBinder.bind_custom(rep_b, ui_root.tooltip_overlay, "权威点不足", "改选利益集团领袖需要 15 点权威，当前余权 %.0f。" % float(sim.authority))
	rep_b.add_theme_font_size_override("font_size", 10)
	rep_b.pressed.connect(func():
		main_ref.replace_ig_leader(cap_g)
		open(false)
	)
	btns.add_child(rep_b)

	return pnl


func _fill_institutions_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim

	# Top Bureaucracy & Institution Cost Summary
	var sum_card := PanelContainer.new()
	sum_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	parent.add_child(sum_card)
	var sum_hb := HBoxContainer.new()
	sum_hb.add_theme_constant_override("separation", 14)
	sum_card.add_child(sum_hb)

	var bur_net: float = float(sim.bureaucracy) - float(sim.bureaucracy_upkeep)
	var b_lbl := Label.new()
	b_lbl.text = "官僚净余量 %+.0f（产出 %.0f / 机构消耗 %.0f）" % [bur_net, float(sim.bureaucracy), float(sim.bureaucracy_upkeep)]
	b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if bur_net >= 0.0 else Vic3Theme.RED)
	b_lbl.add_theme_font_override("font", vtheme.font("numbers"))
	b_lbl.add_theme_font_size_override("font_size", 13)
	sum_hb.add_child(b_lbl)

	sum_hb.add_child(UIComponents.make_badge("首都编制 %d 人" % int(sim.institution_jobs), Vic3Theme.TEXT_TITLE, false, 11))
	sum_hb.add_child(UIComponents.make_badge("机构周薪俸 %s" % Vic3Theme.money(float(sim.institution_wage_bill)), Vic3Theme.BRASS_BRIGHT, false, 11))

	var q_map: Dictionary = {}
	if sim.institution_build_queue is Array:
		for qv in sim.institution_build_queue:
			var qd: Dictionary = qv
			q_map[str(qd.get("inst_id", ""))] = int(qd.get("weeks_left", 0))

	var sc := UIComponents.make_smooth_scroll()
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	for iid_v in Data.INSTITUTIONS.keys():
		var iid: String = str(iid_v)
		var spec: Dictionary = Data.INSTITUTIONS[iid]
		var built: bool = bool(sim.institution_built.get(iid, false)) if sim.institution_built is Dictionary else false
		var cur_lv: int = int(sim.institution_levels.get(iid, 0))
		var max_lv: int = int(sim.institution_max_level(iid)) if sim.has_method("institution_max_level") else 5
		var lg_req: String = str(spec.get("law_group", ""))
		var cur_law_id: String = sim.active_law_in_group(lg_req) if sim.has_method("active_law_in_group") else ""
		var cur_law_nm: String = str(Data.LAWS.get(cur_law_id, {}).get("name", "未通过"))

		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Vic3Theme.SLATE_SURFACE, Vic3Theme.BRASS_FRAME if built else Vic3Theme.HAIRLINE, 1, 5, 12, 8))
		vb.add_child(row)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row.add_child(hb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		hb.add_child(info)

		var title_hb := HBoxContainer.new()
		title_hb.add_theme_constant_override("separation", 8)
		info.add_child(title_hb)
		var nm := Label.new()
		nm.text = "%s（%d / %d 档）" % [str(spec.get("name", iid)), cur_lv, max_lv] if built else "%s（上限 %d 档）" % [str(spec.get("name", iid)), max_lv]
		nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if built else Vic3Theme.TEXT_TITLE)
		nm.add_theme_font_override("font", vtheme.font("display"))
		nm.add_theme_font_size_override("font_size", 13)
		title_hb.add_child(nm)

		title_hb.add_child(UIComponents.make_badge("依托法案：%s" % cur_law_nm, Vic3Theme.GREEN if max_lv > 0 else Vic3Theme.RED, false, 10))
		title_hb.add_child(UIComponents.make_badge("每档 %.0f 行政 · %s/周" % [float(spec.get("cost", 12.0)), Vic3Theme.money(float(spec.get("weekly", 200.0)))], Vic3Theme.TEXT_MUTED, false, 10))

		var ds := Label.new()
		ds.text = str(spec.get("desc", ""))
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		ds.add_theme_font_size_override("font_size", 11)
		info.add_child(ds)

		var cap_i: String = iid
		if built:
			var step_hb := HBoxContainer.new()
			step_hb.add_theme_constant_override("separation", 4)
			step_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(step_hb)

			var dec_b := Button.new()
			dec_b.text = "−"
			dec_b.custom_minimum_size = Vector2(30.0, 28.0)
			dec_b.disabled = cur_lv <= 0
			dec_b.pressed.connect(func():
				main_ref.change_institution(cap_i, -1)
				open(false)
			)
			step_hb.add_child(dec_b)

			for lv_i in range(1, 6):
				var t_btn := Button.new()
				t_btn.text = "%d" % lv_i
				var is_filled: bool = lv_i <= cur_lv
				var over_cap: bool = lv_i > max_lv
				t_btn.theme_type_variation = "ActiveButton" if lv_i == cur_lv else ("TimberButton" if is_filled else "")
				t_btn.disabled = over_cap
				t_btn.custom_minimum_size = Vector2(30.0, 28.0)
				t_btn.add_theme_font_size_override("font_size", 11)
				var cap_lv: int = lv_i
				t_btn.pressed.connect(func():
					var cur_now: int = int(sim.institution_levels.get(cap_i, 0))
					var target_lv: int = 0 if cap_lv == cur_now else cap_lv
					var dir: int = 1 if target_lv > cur_now else -1
					var steps_n: int = absi(target_lv - cur_now)
					for _k in range(steps_n):
						var bef: int = int(sim.institution_levels.get(cap_i, 0))
						main_ref.change_institution(cap_i, dir)
						if int(sim.institution_levels.get(cap_i, 0)) == bef:
							break
					open(false)
				)
				step_hb.add_child(t_btn)

			var inc_b := Button.new()
			inc_b.text = "+"
			inc_b.theme_type_variation = "TimberButton"
			inc_b.custom_minimum_size = Vector2(30.0, 28.0)
			inc_b.disabled = cur_lv >= max_lv
			if inc_b.disabled:
				TooltipBinder.bind_custom(inc_b, ui_root.tooltip_overlay, "已达现行法案上限", "当前制度等级已达上限（%d / %d）。通过更高等级的相关法案可解锁更高上限。" % [cur_lv, max_lv])
			inc_b.pressed.connect(func():
				main_ref.change_institution(cap_i, 1)
				open(false)
			)
			step_hb.add_child(inc_b)
		elif q_map.has(iid):
			hb.add_child(UIComponents.make_badge("首都施工中 · 剩 %d 周" % int(q_map[iid]), Vic3Theme.BLUE, true, 11))
		else:
			var b_cost: float = float(spec.get("build_cost", 18000.0))
			var b_wks: int = int(spec.get("build_weeks", 10))
			var b_btn := Button.new()
			b_btn.text = ("首都筹建\n£%.0fK · %d周" % [b_cost / 1000.0, b_wks]) if max_lv > 0 else "现行法案禁止"
			b_btn.theme_type_variation = "PrimaryButton" if max_lv > 0 else ""
			b_btn.disabled = max_lv <= 0 or float(sim.treasury) < b_cost
			if b_btn.disabled:
				var rs: String = "需先通过允许设立该机构的对应法案。" if max_lv <= 0 else ("国库储备不足：筹建需 £%.0fK，当前国库 £%.0fK。" % [b_cost / 1000.0, float(sim.treasury) / 1000.0])
				TooltipBinder.bind_custom(b_btn, ui_root.tooltip_overlay, "暂无法设立制度机构", rs)
			b_btn.custom_minimum_size = Vector2(124.0, 42.0)
			b_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b_btn.add_theme_font_size_override("font_size", 11)
			b_btn.pressed.connect(func():
				main_ref._dispatch_action("build_institution", [cap_i])
				open(false)
			)
			hb.add_child(b_btn)


func _fill_movements_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	# LEFT COLUMN: Political Movements + Separatists
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	cols.add_child(left_v)

	left_v.add_child(UIComponents.make_section_header(vtheme, "全国五大政治运动监测", "活跃度 ≥75% 将爆发危机"))

	var crisis: Dictionary = sim.civil_war_crisis if sim.get("civil_war_crisis") is Dictionary else {}
	if not crisis.is_empty():
		var cr_b := Button.new()
		cr_b.text = "⚠ 爆发国家危机：%s — 点击立即处断" % str(crisis.get("title", "革命与分离危机"))
		cr_b.theme_type_variation = "DangerButton"
		cr_b.custom_minimum_size = Vector2(0.0, 34.0)
		cr_b.pressed.connect(func(): main_ref.open_modal("civil_war_crisis"))
		left_v.add_child(cr_b)

	var sc_m := UIComponents.make_smooth_scroll()
	left_v.add_child(sc_m)
	var mv_list := VBoxContainer.new()
	mv_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv_list.add_theme_constant_override("separation", 6)
	sc_m.add_child(mv_list)

	for m_v in MOVEMENT_META:
		var m: Dictionary = m_v
		var m_id: String = str(m.id)
		var sup_v: float = PoliticsEngine.movement_support(sim, m_id)
		var act_v: float = PoliticsEngine.movement_activism(sim, m_id)
		var danger: bool = act_v >= 75.0
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(
			Color(0.18, 0.09, 0.09, 0.94) if danger else Vic3Theme.SLATE_SURFACE,
			Vic3Theme.RED if danger else Vic3Theme.HAIRLINE,
			1, 4, 10, 8
		))
		mv_list.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)
		var thb := HBoxContainer.new()
		cv.add_child(thb)
		var mnm := Label.new()
		mnm.text = str(m.name)
		mnm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mnm.add_theme_color_override("font_color", Vic3Theme.RED if danger else Vic3Theme.TEXT_TITLE)
		mnm.add_theme_font_override("font", vtheme.font("display"))
		mnm.add_theme_font_size_override("font_size", 13)
		thb.add_child(mnm)
		thb.add_child(UIComponents.make_badge("关联：%s" % str(m.igs), Vic3Theme.CONCEPT_GOLD, false, 10))
		if danger:
			thb.add_child(UIComponents.make_badge("革命预警!", Vic3Theme.RED, true, 10))

		cv.add_child(UIComponents.make_progress_row(vtheme, "群众支持度", sup_v / 100.0, Vic3Theme.BLUE, "%.0f%%" % sup_v, 20.0))
		cv.add_child(UIComponents.make_progress_row(vtheme, "激进活跃度", act_v / 100.0, Vic3Theme.RED if act_v >= 50.0 else Vic3Theme.AMBER, "%.0f%%" % act_v, 20.0))

		var dsc := Label.new()
		dsc.text = str(m.desc)
		dsc.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		dsc.add_theme_font_size_override("font_size", 10)
		cv.add_child(dsc)

	if sim.separatist_movements is Array and not (sim.separatist_movements as Array).is_empty():
		mv_list.add_child(UIComponents.make_section_header(vtheme, "地方民族分离运动", "%d 股" % sim.separatist_movements.size()))
		for sm_v in sim.separatist_movements:
			var sm: Dictionary = sm_v
			var sm_lbl := str(sm.get("culture_name", sm.get("culture", "少数族裔"))) + " · " + str(sm.get("region_name", sm.get("region", "")))
			var sm_val := "活跃度 %.0f%%" % float(sm.get("activism", 0.0))
			mv_list.add_child(UIComponents.make_flat_row(vtheme, sm_lbl, sm_val, Vic3Theme.RED, false))

	# RIGHT COLUMN: Active State Decrees + Bottom Map Lens Launch
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	cols.add_child(right_v)

	right_v.add_child(UIComponents.make_section_header(vtheme, "州域地方政令总览", "剩余权威 %.0f" % float(sim.authority)))

	var cta := Button.new()
	cta.text = "◎ 启动「政治透镜」在地图点击各州颁布政令"
	cta.theme_type_variation = "PrimaryButton"
	cta.custom_minimum_size = Vector2(0.0, 36.0)
	cta.pressed.connect(func():
		ui_root.drawer_host.close_all()
		if ui_root.bottom_lens != null:
			ui_root.bottom_lens.toggle_lens("political")
	)
	right_v.add_child(cta)

	var sc_d := UIComponents.make_smooth_scroll()
	right_v.add_child(sc_d)
	var dec_list := VBoxContainer.new()
	dec_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dec_list.add_theme_constant_override("separation", 4)
	sc_d.add_child(dec_list)

	var any_dec := false
	if sim.region_decrees is Dictionary:
		for rid_v in sim.region_decrees.keys():
			var rid: String = str(rid_v)
			var arr: Array = Array(sim.region_decrees[rid_v])
			if arr.is_empty():
				continue
			var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
			for did_v in arr:
				var did: String = str(did_v)
				var dspec: Dictionary = Data.DECREES.get(did, {})
				var card_d := PanelContainer.new()
				card_d.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, true))
				dec_list.add_child(card_d)
				var dhb := HBoxContainer.new()
				dhb.add_theme_constant_override("separation", 6)
				card_d.add_child(dhb)

				var cap_r: String = rid
				var st_b := Button.new()
				st_b.text = rname
				st_b.theme_type_variation = "GhostButton"
				st_b.add_theme_color_override("font_color", Vic3Theme.ENTITY_CYAN)
				st_b.pressed.connect(func(): ui_root.open_state_panel(cap_r))
				dhb.add_child(st_b)

				var dn := Label.new()
				dn.text = "《%s》 (-%d权威)" % [str(dspec.get("name", did)), int(dspec.get("auth", 15))]
				dn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				dn.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
				dn.add_theme_font_size_override("font_size", 11)
				dhb.add_child(dn)

				var cap_did: String = did
				var rm_b := Button.new()
				rm_b.text = "撤销"
				rm_b.theme_type_variation = "DangerButton"
				rm_b.custom_minimum_size = Vector2(54.0, 24.0)
				rm_b.add_theme_font_size_override("font_size", 10)
				rm_b.pressed.connect(func():
					main_ref.toggle_decree(cap_r, cap_did)
					open(false)
				)
				dhb.add_child(rm_b)
				any_dec = true

	if not any_dec:
		var emp := Label.new()
		emp.text = "当前尚无已颁布的地方政令。可点击上方「政治透镜」在地图上逐州施政。"
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		dec_list.add_child(emp)


static func _active_law_for_group(sim, lg_id: String) -> String:
	for lid_v in sim.passed_laws:
		var lid: String = str(lid_v)
		if Data.LAWS.has(lid) and str(Data.LAWS[lid].get("law_group", "")) == lg_id:
			return lid
	return ""


static func _candidate_laws_for_group(sim, lg_id: String, cur_law: String) -> Array:
	var out: Array = []
	for lid_v in Data.LAWS.keys():
		var lid: String = str(lid_v)
		if lid == cur_law:
			continue
		var lspec: Dictionary = Data.LAWS[lid]
		if str(lspec.get("law_group", "")) != lg_id:
			continue
		var req_t: String = str(lspec.get("tech", ""))
		if req_t == "" or req_t in sim.completed_tech:
			out.append(lid)
	return out

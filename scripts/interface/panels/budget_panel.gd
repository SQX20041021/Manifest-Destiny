extends RefCounted
## Tier S National Budget Panel (~30% vw, leaving ~65% live 3D map visible).
## - 3-Row Victoria 3 Five-Coin Selector Stack: Taxation Tiers + Gov Wages + Mil Wages
## - Accurate Revenue & Expense Breakdowns (including Bureaucracy/Mil Wages, Subsidies, Relief, Bond Interest)
## - Consumption Tax Grid with Weekly Yield & Authority Cost
## - Assets, Bonds, Gold/Silver Bullion Reserves, Currency History Sparkline, Monetary Standards & Central Bank Stance

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme
var active_tab: String = "overview"


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


func open(push_history: bool = true) -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var bal_s: String = Vic3Theme.money(float(sim.balance), true)
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"budget",
		DrawerHost.WidthTier.TIER_L,
		"国家财政与预算",
		"周净额 %s · 国库 %s · 投资池 %s" % [bal_s, Vic3Theme.money(float(sim.treasury)), Vic3Theme.money(float(sim.investment_pool))],
		body,
		{"tab": active_tab},
		push_history
	)


func _build_body() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)

	var norm_tab: String = active_tab
	if norm_tab in ["taxes", "consumption"]:
		norm_tab = "overview"
	elif norm_tab == "assets":
		norm_tab = "monetary"
	active_tab = norm_tab

	var tabs := UIComponents.make_tab_strip([
		{"id": "overview", "label": "收支与消费税"},
		{"id": "monetary", "label": "债务与货币"},
	], active_tab, func(tid: String):
		active_tab = tid
		open(false)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"overview":
			_fill_overview(root)
		"monetary":
			_fill_monetary(root)
	return root


func _fill_overview(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 8)
	parent.add_child(kpi_row)
	var bal_now: float = float(sim.balance)
	kpi_row.add_child(UIComponents.make_stat_card(
		vtheme, "周财政净结余", Vic3Theme.money(bal_now, true),
		"国债利息 -%s" % Vic3Theme.money(float(sim.debt_interest)),
		Vic3Theme.GREEN if bal_now >= 0.0 else Vic3Theme.RED, "coin",
		ui_root.tooltip_overlay, "tip:treasury"
	))
	var tr_now: float = float(sim.treasury)
	kpi_row.add_child(UIComponents.make_stat_card(
		vtheme, "国库储备", Vic3Theme.money(tr_now),
		"授信 %s" % Vic3Theme.money(float(sim.credit_limit)),
		Vic3Theme.BRASS_BRIGHT if tr_now >= 0.0 else Vic3Theme.RED, "bank",
		ui_root.tooltip_overlay, "concept:credit"
	))
	var w_pct: int = int(round(float(sim.tax_waste_ratio) * 100.0))
	kpi_row.add_child(UIComponents.make_stat_card(
		vtheme, "周总入 / 总支", "%s / %s" % [Vic3Theme.money(float(sim.income)), Vic3Theme.money(float(sim.expenses))],
		"征税损耗 -%d%%" % w_pct,
		Vic3Theme.RED if w_pct >= 15 else Vic3Theme.BLUE, "market",
		ui_root.tooltip_overlay, "concept:tax_waste"
	))
	kpi_row.add_child(UIComponents.make_stat_card(
		vtheme, "民间投资池", Vic3Theme.money(float(sim.investment_pool)),
		"在发公债 %s" % Vic3Theme.money(float(sim.bond_debt)),
		Vic3Theme.CONCEPT_GOLD, "construction",
		ui_root.tooltip_overlay, "tip:investment_pool"
	))

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	var left_sc := UIComponents.make_smooth_scroll()
	left_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_sc.size_flags_stretch_ratio = 1.0
	cols.add_child(left_sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	left_sc.add_child(vb)

	var right_sc := UIComponents.make_smooth_scroll()
	right_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_sc.size_flags_stretch_ratio = 1.05
	cols.add_child(right_sc)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 5)
	right_sc.add_child(rvb)

	# ── 1. Summary Balance & Treasury Card ──
	var sum_card := PanelContainer.new()
	sum_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	TooltipBinder.bind_metric(sum_card, ui_root.tooltip_overlay, "treasury")
	vb.add_child(sum_card)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	sum_card.add_child(sv)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 8)
	sv.add_child(shb)

	var bal_v: float = float(sim.balance)
	var net_l := Label.new()
	net_l.text = "周净额 %s" % Vic3Theme.money(bal_v, true)
	net_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	net_l.add_theme_color_override("font_color", Vic3Theme.GREEN if bal_v >= 0.0 else Vic3Theme.RED)
	net_l.add_theme_font_override("font", vtheme.font("numbers"))
	net_l.add_theme_font_size_override("font_size", 14)
	shb.add_child(net_l)

	var tot_io: float = maxf(1.0, absf(float(sim.income)) + absf(float(sim.expenses)))
	shb.add_child(UIComponents.make_diverging_bar(clampf(bal_v / (tot_io * 0.5), -1.0, 1.0), Vic3Theme.RED, Vic3Theme.GREEN, Vector2(96.0, 10.0)))

	var pool_l := Label.new()
	pool_l.text = "投资池 %s" % Vic3Theme.money(float(sim.investment_pool))
	pool_l.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT)
	pool_l.add_theme_font_override("font", vtheme.font("numbers"))
	pool_l.add_theme_font_size_override("font_size", 11)
	shb.add_child(pool_l)

	var tax_grp: String = "taxation"
	var tax_lid: String = sim.active_law_in_group(tax_grp) if sim.has_method("active_law_in_group") else ""
	var tax_lname: String = str(Data.LAWS.get(tax_lid, {}).get("name", "传统混合税"))
	var waste_pct: int = int(round(float(sim.tax_waste_ratio) * 100.0))
	var info_hb := HBoxContainer.new()
	info_hb.add_theme_constant_override("separation", 4)
	sv.add_child(info_hb)
	info_hb.add_child(UIComponents.make_badge("税制：%s" % tax_lname, Vic3Theme.BRASS_BRIGHT, false, 10))
	info_hb.add_child(UIComponents.make_badge("税损 -%d%%" % waste_pct, Vic3Theme.RED if waste_pct > 0 else Vic3Theme.GREEN, waste_pct > 10, 10))
	info_hb.add_child(UIComponents.make_badge("授信 %s" % Vic3Theme.money(float(sim.credit_limit)), Vic3Theme.BLUE, false, 10))

	# ── 2. Authentic Victoria 3 3-Row Five-Coin Control Stack ──
	var t_idx: int = clampi(int(sim.tax_level), 0, maxi(0, Data.TAX_TIERS.size() - 1))
	vb.add_child(UIComponents.make_five_coin_row(
		vtheme, "国民税率", "coin", Data.TAX_TIERS, t_idx,
		func(_i: int, ts: Dictionary): return "%.0f%%" % (float(ts.get("rate", 0.13)) * 100.0),
		func(i: int, ts: Dictionary): return {
			"title": "第 %d 档税率 · %s" % [i + 1, str(ts.get("name", ""))],
			"body": "%s\n综合税率：%.1f%%" % [str(ts.get("desc", "")), float(ts.get("rate", 0.13)) * 100.0],
			"sub": "国家财税调控",
		},
		func(nlv: int):
			main_ref.tax(nlv)
			open(false),
		ui_root.tooltip_overlay
	))

	var gw_idx: int = clampi(int(sim.gov_wage_level), 0, maxi(0, Data.WAGE_TIERS.size() - 1))
	vb.add_child(UIComponents.make_five_coin_row(
		vtheme, "政务薪资", "scroll", Data.WAGE_TIERS, gw_idx,
		func(_i: int, ws: Dictionary): return "%d%%" % int(round(float(ws.get("mult", 1.0)) * 100.0)),
		func(i: int, ws: Dictionary): return {
			"title": "第 %d 档政务薪资 · %s" % [i + 1, str(ws.get("name", ""))],
			"body": "行政官僚效率 %+.0f%% · 威望 %+.0f%% · 权威 %+.0f" % [
				float(ws.get("bur_mod", 0.0)) * 100.0,
				float(ws.get("pres_mod", 0.0)) * 100.0,
				float(ws.get("auth_mod", 0.0)) * 100.0,
			],
			"sub": "公务员与机构编制",
		},
		func(nlv: int):
			main_ref.set_gov_wage(nlv)
			open(false),
		ui_root.tooltip_overlay
	))

	var mw_idx: int = clampi(int(sim.mil_wage_level), 0, maxi(0, Data.WAGE_TIERS.size() - 1))
	vb.add_child(UIComponents.make_five_coin_row(
		vtheme, "军事军饷", "sword", Data.WAGE_TIERS, mw_idx,
		func(_i: int, ws: Dictionary): return "%d%%" % int(round(float(ws.get("mult", 1.0)) * 100.0)),
		func(i: int, ws: Dictionary): return {
			"title": "第 %d 档军事军饷 · %s" % [i + 1, str(ws.get("name", ""))],
			"body": "部队战力 %+.0f%% · 士气恢复 %+.0f%% · 人力征召 %+.0f%%" % [
				float(ws.get("mil_pow", 0.0)) * 100.0,
				float(ws.get("morale_rec", 0.0)) * 100.0,
				float(ws.get("manpower_rec", 0.0)) * 100.0,
			],
			"sub": "常备陆海武装军饷",
		},
		func(nlv: int):
			main_ref.set_mil_wage(nlv)
			open(false),
		ui_root.tooltip_overlay
	))

	# ── 2b. Embedded Consumption Taxes (Inside Left Scroll Column) ──
	_fill_consumption_section(vb)

	# ── 3. Accurate Weekly Revenue Breakdown (Right Column) ──
	rvb.add_child(UIComponents.make_section_header(vtheme, "每周财政总收入", Vic3Theme.money(float(sim.income), true)))
	var tb: Dictionary = sim.tax_breakdown
	var direct_tax: float = float(tb.get("income", 0.0)) + float(tb.get("dividend", 0.0))
	var head_land: float = float(tb.get("per_capita", 0.0)) + float(tb.get("land", 0.0))
	var mint_zone: float = float(sim.minting_income) + float(sim.zone_seigniorage_income)
	var strait_canal: float = float(sim.strait_income) + float(sim.canal_income)
	var foreign_div: float = float(sim.foreign_investment_income) + float(sim.gov_dividend_income)
	var dip_in: float = float(sim.subject_tribute_received) + float(sim.reparation_received)

	var rev_items := [
		["所得与资本股息税", direct_tax, Vic3Theme.GREEN, "tip:treasury"],
		["人头税与传统土地税", head_land, Vic3Theme.GREEN, "tip:treasury"],
		["国内消费税 (%d项)" % sim.consumption_taxes.size(), float(sim.consumption_tax_revenue), Vic3Theme.GREEN, "tip:treasury"],
		["海关关税净征", float(sim.tariff_revenue), Vic3Theme.BRASS_BRIGHT, "concept:tariffs"],
		["铸币收入与货币区红利", mint_zone, Vic3Theme.BRASS_BRIGHT, "tip:treasury"],
		["主权持股股息收益", float(sim.stock_dividend_income), Vic3Theme.BRASS_BRIGHT, "tip:treasury"],
		["国企分红与境外股息", foreign_div, Vic3Theme.BLUE, "tip:treasury"],
		["海峡运河通行税", strait_canal, Vic3Theme.BLUE, "tip:treasury"],
		["属国岁贡与战争赔款", dip_in, Vic3Theme.GREEN, "tip:treasury"],
	]
	var ri_idx: int = 0
	for rv in rev_items:
		var amt: float = float(rv[1])
		if absf(amt) < 0.5 and ri_idx >= 6:
			continue
		rvb.add_child(UIComponents.make_flat_row(vtheme, str(rv[0]), Vic3Theme.money(amt, true), rv[2], ri_idx % 2 == 1, ui_root.tooltip_overlay, str(rv[3])))
		ri_idx += 1
	if float(sim.tax_waste_amount) > 1.0:
		rvb.add_child(UIComponents.make_flat_row(vtheme, "官僚缺额征税损耗 (-%d%%)" % waste_pct, "-" + Vic3Theme.money(float(sim.tax_waste_amount)), Vic3Theme.RED, ri_idx % 2 == 1, ui_root.tooltip_overlay, "concept:tax_waste"))

	# ── 4. Accurate Weekly Expense Breakdown (Right Column) ──
	rvb.add_child(UIComponents.make_section_header(vtheme, "每周财政总支出", "-" + Vic3Theme.money(float(sim.expenses))))
	var inst_w: float = float(sim.institution_wage_bill)
	var mil_w: float = float(sim.military_wage_bill)
	var sub_c: float = float(sim.subsidy_cost)
	var subv_c: float = float(sim.subvention_cost)
	var rel_c: float = float(sim.welfare_transfer) + float(sim.relief_cost)
	var debt_i: float = float(sim.debt_interest)
	var tot_exp: float = float(sim.expenses)
	var known_sum: float = inst_w + mil_w + sub_c + subv_c + rel_c + debt_i
	var mat_other: float = maxf(0.0, tot_exp - known_sum)

	var exp_items := [
		["官僚机构薪俸 (%d人)" % int(sim.institution_jobs), inst_w, Vic3Theme.TEXT_TITLE, "tip:bureaucracy"],
		["陆海军常备军饷", mil_w, Vic3Theme.TEXT_TITLE, "tip:military"],
		["国家营造建材与行政采购", mat_other, Vic3Theme.AMBER, "tip:construction"],
		["产业财政亏损补贴", sub_c, Vic3Theme.AMBER, "tip:treasury"],
		["进出口贸易财政补贴", subv_c, Vic3Theme.AMBER, "concept:tariffs"],
		["社会福利与平粜赈济", rel_c, Vic3Theme.BLUE, "tip:treasury"],
		["信贷及国债周利息", debt_i, Vic3Theme.RED, "concept:credit"],
	]
	var ei_idx: int = 0
	for ev in exp_items:
		var e_amt: float = float(ev[1])
		if e_amt < 0.5 and ei_idx >= 3:
			continue
		rvb.add_child(UIComponents.make_flat_row(vtheme, str(ev[0]), "-" + Vic3Theme.money(e_amt), ev[2], ei_idx % 2 == 1, ui_root.tooltip_overlay, str(ev[3])))
		ei_idx += 1


func _fill_consumption_section(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	parent.add_child(UIComponents.make_section_header(
		vtheme,
		"国内消费税 (%d/%d项)" % [sim.consumption_taxes.size(), Data.CONSUMPTION_TAX_GOODS.size()],
		"周入 %s · 余权 %d" % [Vic3Theme.money(float(sim.consumption_tax_revenue)), int(round(float(sim.authority)))]
	))

	var idx := 0
	for gid_v in Data.CONSUMPTION_TAX_GOODS:
		var gid: String = str(gid_v)
		if not Data.GOODS.has(gid):
			continue
		var gs: Dictionary = sim.goods.get(gid, Data.GOODS[gid]) if sim.goods is Dictionary else Data.GOODS[gid]
		var is_on: bool = gid in sim.consumption_taxes
		var dem_v: float = float(gs.get("demand", 0.0))
		var prc_v: float = float(gs.get("price", gs.get("base", 20.0)))
		var chg_v: float = float(gs.get("change", 0.0))
		var est_rev: float = maxf(10.0, dem_v) * prc_v * 0.95 * (1.0 - float(sim.tax_waste_ratio) * 0.5)

		var rpnl := PanelContainer.new()
		rpnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rpnl.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(idx % 2 == 1, is_on))
		TooltipBinder.bind(rpnl, ui_root.tooltip_overlay, "tip:good:" + gid)
		parent.add_child(rpnl)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		rpnl.add_child(hb)

		var tex: Texture2D = vtheme.good_texture(gid)
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(22.0, 22.0)
			hb.add_child(ic)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 1)
		hb.add_child(info_v)

		var nm := Label.new()
		nm.text = str(Data.GOODS[gid].get("name", gid))
		nm.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_on else Vic3Theme.TEXT_TITLE)
		nm.add_theme_font_size_override("font_size", 11)
		info_v.add_child(nm)

		var sub_l := Label.new()
		sub_l.text = "需 %.0f · £%.1f (%+d%%) · 约 %s/周" % [dem_v, prc_v, int(round(chg_v)), Vic3Theme.money(est_rev, true)]
		sub_l.add_theme_color_override("font_color", Vic3Theme.GREEN if is_on else Vic3Theme.TEXT_MUTED)
		sub_l.add_theme_font_size_override("font_size", 10)
		info_v.add_child(sub_l)

		var cap_g: String = gid
		var btn := Button.new()
		btn.text = "停征" if is_on else "开征·10权"
		btn.theme_type_variation = "ActiveButton" if is_on else "CompactPillButton"
		btn.custom_minimum_size = Vector2(78.0, 26.0)
		btn.add_theme_font_size_override("font_size", 10)
		btn.pressed.connect(func():
			main_ref.toggle_consumption_tax(cap_g)
			open(false)
		)
		hb.add_child(btn)
		idx += 1


func _fill_monetary(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	parent.add_child(cols)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	var right_sc := UIComponents.make_smooth_scroll()
	right_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right_sc)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 6)
	right_sc.add_child(rvb)

	# ── 1. National Bonds, Credit & Holders (Left) ──
	vb.add_child(UIComponents.make_section_header(vtheme, "国债与信贷融资", "年利率 %.1f%%" % (float(sim.bond_interest_rate()) * 100.0 if sim.has_method("bond_interest_rate") else 5.0)))
	var bond_card := PanelContainer.new()
	bond_card.add_theme_stylebox_override("panel", vtheme.card_style(true, false))
	vb.add_child(bond_card)
	var bcv := VBoxContainer.new()
	bcv.add_theme_constant_override("separation", 5)
	bond_card.add_child(bcv)

	var bh: Dictionary = sim.bond_holders if sim.bond_holders is Dictionary else {}
	var dom_b: float = float(bh.get("domestic", 0.0))
	var for_b: float = float(bh.get("foreign", 0.0))
	bcv.add_child(UIComponents.make_flat_row(vtheme, "在发行公债总额", Vic3Theme.money(float(sim.bond_debt)), Vic3Theme.RED if float(sim.bond_debt) > 0.0 else Vic3Theme.TEXT_TITLE, false, ui_root.tooltip_overlay, "concept:credit"))
	bcv.add_child(UIComponents.make_flat_row(vtheme, "债权结构（本国私资 / 外资）", "%s / %s" % [Vic3Theme.money(dom_b), Vic3Theme.money(for_b)], Vic3Theme.TEXT_BODY, true))
	var debt_used: float = maxf(0.0, -float(sim.treasury))
	bcv.add_child(UIComponents.make_progress_row(vtheme, "透支授信占用", clampf(debt_used / maxf(1.0, float(sim.credit_limit)), 0.0, 1.0), Vic3Theme.RED if debt_used > 0.0 else Vic3Theme.GREEN, "%s / %s" % [Vic3Theme.money(debt_used), Vic3Theme.money(float(sim.credit_limit))], 20.0))

	var b_row := HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 6)
	bcv.add_child(b_row)
	var iss_b := Button.new()
	iss_b.text = "发行 £50K 公债"
	iss_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iss_b.theme_type_variation = "PrimaryButton"
	iss_b.custom_minimum_size = Vector2(0.0, 32.0)
	iss_b.pressed.connect(func():
		main_ref._dispatch_action("issue_bond", [])
		open(false)
	)
	b_row.add_child(iss_b)

	var rep_b := Button.new()
	rep_b.text = "赎回 £50K 公债"
	rep_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep_b.custom_minimum_size = Vector2(0.0, 32.0)
	rep_b.disabled = float(sim.bond_debt) < 100.0 or float(sim.treasury) < 5000.0
	rep_b.pressed.connect(func():
		main_ref._dispatch_action("repay_bond", [])
		open(false)
	)
	b_row.add_child(rep_b)

	# ── 2. Bullion Reserves, Inflation & FX Sparkline (Left) ──
	vb.add_child(UIComponents.make_section_header(vtheme, "金银储备与本币平价", "汇率 %.2f×" % float(sim.currency_value)))
	var rr: float = clampf(float(sim.reserve_ratio), 0.0, 1.0)
	vb.add_child(UIComponents.make_progress_row(vtheme, "金银备付覆盖率 (金 %s / 银 %s)" % [Vic3Theme.money(float(sim.gold_reserve)), Vic3Theme.money(float(sim.silver_reserve))], rr, Vic3Theme.GREEN if rr >= 0.85 else (Vic3Theme.AMBER if rr >= 0.35 else Vic3Theme.RED), "%d%%" % int(round(float(sim.reserve_ratio) * 100.0)), 22.0))
	var inf_pct: float = float(sim.inflation_rate) * 100.0
	vb.add_child(UIComponents.make_flat_row(vtheme, "年化通胀率 / 周金银增产", "%+.1f%% · 金+%.0f / 银+%.0f" % [inf_pct, float(sim.bullion_weekly_gold), float(sim.bullion_weekly_silver)], Vic3Theme.RED if inf_pct >= 4.0 else Vic3Theme.GREEN, false))

	var fx_hist: Array = sim.currency_history if sim.currency_history is Array else [float(sim.currency_value)]
	var fx_dict: Dictionary = sim.forex_history if sim.get("forex_history") is Dictionary else {}
	var fx_series: Array = [
		{"label": "本币平价", "values": fx_hist, "color": Vic3Theme.BRASS_BRIGHT, "primary": true},
	]
	if fx_dict.has("GBP"):
		fx_series.append({"label": "GBP", "values": Array(fx_dict["GBP"]), "color": Color("5da8e8"), "primary": false})
	vb.add_child(UIComponents.make_fx_chart(vtheme, fx_series, int(sim.week), 144.0))
	var ex_jump := Button.new()
	ex_jump.text = "前往全球证券交易所与主权持股  ▸"
	ex_jump.theme_type_variation = "CompactPillActive"
	ex_jump.custom_minimum_size = Vector2(0.0, 30.0)
	ex_jump.pressed.connect(func():
		if ui_root.has_node("..") or ui_root.get("progress_panel") != null:
			ui_root.progress_panel.open_companies(true, "exchanges")
	)
	vb.add_child(ex_jump)

	# ── 3. Central Bank Stance (Right) ──
	rvb.add_child(UIComponents.make_section_header(vtheme, "央行货币调控立场", "切档 5 权威"))
	var cur_st: int = int(sim.monetary_stance) if sim.get("monetary_stance") != null else 0
	var st_row := HBoxContainer.new()
	st_row.add_theme_constant_override("separation", 3)
	rvb.add_child(st_row)
	for st_v in Data.MONETARY_STANCES:
		var st_d: Dictionary = st_v
		var st_id: int = int(st_d.get("id", 0))
		var act: bool = (st_id == cur_st)
		var sb := Button.new()
		sb.text = str(st_d.get("short", st_d.get("name", str(st_id))))
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.theme_type_variation = "CompactPillActive" if act else "CompactPillButton"
		sb.custom_minimum_size = Vector2(0.0, 28.0)
		sb.add_theme_font_size_override("font_size", 10)
		var cap_s: int = st_id
		sb.pressed.connect(func():
			main_ref.set_monetary_stance_action(cap_s)
			open(false)
		)
		TooltipBinder.bind_custom(sb, ui_root.tooltip_overlay, str(st_d.get("name", "")), str(st_d.get("desc", "")), "央行汇率与发行调控")
		st_row.add_child(sb)

	# ── 4. Monetary Standards (Right) ──
	rvb.add_child(UIComponents.make_section_header(vtheme, "法定货币本位制度", "改制 25 权威"))
	var cur_std: String = str(sim.monetary_standard) if sim.get("monetary_standard") != null else "bimetallism"
	for mid_v in Data.MONETARY_STD_ORDER:
		var mid: String = str(mid_v)
		var mspec: Dictionary = Data.MONETARY_STANDARDS.get(mid, {})
		var req_t: String = str(mspec.get("tech", ""))
		if mid != cur_std and req_t != "" and not (req_t in sim.completed_tech):
			continue
		var is_cur: bool = (mid == cur_std)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", vtheme.card_style(is_cur, is_cur))
		TooltipBinder.bind_custom(card, ui_root.tooltip_overlay, str(mspec.get("name", mid)), str(mspec.get("desc", "")), "货币本位制度")
		rvb.add_child(card)
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 6)
		card.add_child(chb)
		var cv_l := VBoxContainer.new()
		cv_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv_l.add_theme_constant_override("separation", 2)
		chb.add_child(cv_l)
		var mn := Label.new()
		mn.text = str(mspec.get("name", mid))
		mn.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if is_cur else Vic3Theme.TEXT_TITLE)
		mn.add_theme_font_size_override("font_size", 12)
		cv_l.add_child(mn)
		var msub := Label.new()
		msub.text = "金%d%%/银%d%% · 授信%.0f%% · 基础通胀%.1f%%" % [
			int(round(float(mspec.get("gold_weight", 0.0)) * 100.0)),
			int(round(float(mspec.get("silver_weight", 0.0)) * 100.0)),
			float(mspec.get("credit_mult", 1.0)) * 100.0,
			float(mspec.get("base_inflation", 0.0)) * 100.0,
		]
		msub.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		msub.add_theme_font_size_override("font_size", 10)
		cv_l.add_child(msub)
		var mbtn := Button.new()
		mbtn.text = "现行 ✓" if is_cur else "推行"
		mbtn.theme_type_variation = "CompactPillActive" if is_cur else "CompactPillButton"
		mbtn.custom_minimum_size = Vector2(56.0, 26.0)
		mbtn.disabled = is_cur
		var cap_m: String = mid
		mbtn.pressed.connect(func():
			main_ref.set_monetary_standard_action(cap_m)
			open(false)
		)
		chb.add_child(mbtn)

extends RefCounted
## Authentic Victoria 3 Market Drawer (Tier S, Image 8) + Slide-Out Good Detail Sub-Inspector (Image 7).
## - Top Tabs: 商品 | 贸易 | 海峡 | 粮食安全 | 成员 (市场成员与外汇货币区)
## - Collapsible 每月价格报告 & 过滤器 drawers
## - Rich Victoria 3 Goods Table: Circular Good Medallion | £ Price + Coin Tier + Mini Sparkline + ±% + Bar | Balance + Bar | Sell Orders + Bar | Buy Orders + Bar
## - Clicking any Good opens the Slide-Out Good Detail Sub-Inspector:
##   * 4 Sub-Tabs: 国际市场 | [本国]市场 | 本地价格 | 用途
##   * Hero Plaque (68x68 circular icon, price, coin tier, ±%, balance/sell/buy, world producer rank + prestige)
##   * Consumption Tax circular £ stamp button + 2-Track Import/Export Tariff & Subvention selectors
##   * Live Weekly Market Price History Grid Chart ("市场价格")
##   * 2-Column 出售 (销售订单 by building w/ +Lv quick build) vs 购买 (购买订单 w/ 贸易中心 + partner mini-flags, 人群需求, consuming buildings)

const Data = preload("res://scripts/game_data.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const V3Ornaments = preload("res://scripts/interface/core/ui_ornaments.gd")
const UIComponents = preload("res://scripts/interface/core/ui_components.gd")
const TooltipBinder = preload("res://scripts/interface/core/tooltip_binder.gd")
const DrawerHost = preload("res://scripts/interface/core/drawer_host.gd")

var ui_root
var main_ref
var vtheme: Vic3Theme

var active_tab: String = "goods" # "goods" | "partners" | "straits" | "shortages" | "forex"
var good_sub_tab: String = "market" # "world" | "market" | "local" | "usage"
var report_expanded: bool = false
var filter_expanded: bool = false
var search_query: String = ""
var cat_filter: String = "all"
var forex_filter: String = "all"
var show_dormant: bool = false
var sort_by: String = "sup" # "sup" | "dem" | "diff" | "price" | "balance"
var sort_desc: bool = true
var selected_good: String = ""


func _init(p_root, p_main, p_theme: Vic3Theme) -> void:
	ui_root = p_root
	main_ref = p_main
	vtheme = p_theme


static func _fmt_qty(v: float, signed: bool = false) -> String:
	var av: float = absf(v)
	var pfx: String = ("+" if v > 0.005 else ("-" if v < -0.005 else "")) if signed else ("-" if v < -0.005 else "")
	if av >= 1000000.0:
		return "%s%.2fM" % [pfx, av / 1000000.0]
	if av >= 1000.0:
		return "%s%.2fK" % [pfx, av / 1000.0]
	if av >= 100.0:
		return "%s%.0f" % [pfx, av]
	if av >= 10.0:
		return "%s%.1f" % [pfx, av]
	if av >= 0.05:
		return "%s%.2f" % [pfx, av]
	return "0"


func _cat_ring_color(gid: String) -> Color:
	match _goods_category(gid):
		"basic":
			return Color("#3e6a4c") # Emerald-olive ring (staples/fabric/grain)
		"industrial":
			return Color("#4e5a74") # Indigo-steel ring (iron/coal/tools/paper)
		"luxury":
			return Color("#724e70") # Royal plum ring (clothes/furniture/wine)
		"military":
			return Color("#7a463d") # Crimson-bronze ring (arms/artillery/ships)
	return Color("#5c6358")


func _coin_tier_label(diff_pct: float) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 11)
	if diff_pct >= 18.0:
		l.text = "●"
		l.add_theme_color_override("font_color", Color("#f0cb63")) # Gold coin (expensive)
	elif diff_pct <= -15.0:
		l.text = "●"
		l.add_theme_color_override("font_color", Color("#b86b44")) # Bronze coin (cheap)
	else:
		l.text = "●"
		l.add_theme_color_override("font_color", Color("#c2ccd4")) # Silver coin (balanced)
	return l


func _make_mini_fill_bar(frac: float, fill_col: Color) -> PanelContainer:
	var track := PanelContainer.new()
	track.custom_minimum_size = Vector2(0.0, 6.0)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.08, 0.09, 0.11, 0.90), Color(0.32, 0.30, 0.26, 0.55), 1, 3, 1, 1))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0.0, 4.0)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(holder)
	var fill := ColorRect.new()
	fill.color = fill_col
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(frac, 0.04, 1.0)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fill)
	return track


func open(push_history: bool = true, select_gid: String = "") -> void:
	if main_ref == null or main_ref.sim == null:
		return
	var sim = main_ref.sim
	var want_sub_open: bool = false
	if select_gid != "" and Data.GOODS.has(select_gid):
		selected_good = select_gid
		active_tab = "goods"
		want_sub_open = true
	elif ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.sub_open and str(ui_root.drawer_host.sub_id).begins_with("good_") and active_tab == "goods":
		want_sub_open = true

	var tier: int = DrawerHost.WidthTier.TIER_M if active_tab == "forex" else DrawerHost.WidthTier.TIER_S
	var body: Control = _build_body()
	ui_root.drawer_host.open_view(
		"market",
		tier,
		"市场",
		"" if active_tab != "forex" else ("%s 市场 · 通达 %d%% · 外汇总储 %s" % [sim.country_name(), int(round(float(sim.mapi_score) * 100.0)), Vic3Theme.money(float(sim.total_forex_value()) if sim.has_method("total_forex_value") else 0.0)]),
		body,
		{"tab": active_tab, "good": selected_good},
		push_history
	)
	if want_sub_open and selected_good != "" and Data.GOODS.has(selected_good):
		_open_good_sub_inspector(selected_good)


func _goods_category(gid: String) -> String:
	if gid in ["arms", "ammunition", "artillery", "explosives", "ships", "steamers"]:
		return "military"
	if gid in ["clothes", "furniture", "groceries", "wine", "liquor", "coffee", "tea", "porcelain", "fine_art", "tobacco", "sugar", "fruit", "opium", "automobiles", "telephones", "radios"]:
		return "luxury"
	if gid in ["tools", "steel", "engines", "coal", "iron", "copper", "lead", "sulfur", "oil", "rubber", "electricity", "fertilizer", "paper", "glass", "fabric", "dye", "silk", "wood"]:
		return "industrial"
	return "basic"


func _build_body() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)

	# Top 5 Victoria 3 Market Folder Tabs (Image 8 exact order!)
	var tabs := UIComponents.make_tab_strip([
		{"id": "goods", "label": "商品"},
		{"id": "partners", "label": "贸易"},
		{"id": "straits", "label": "海峡"},
		{"id": "shortages", "label": "粮食安全"},
		{"id": "forex", "label": "成员"},
	], active_tab, func(tid: String):
		active_tab = tid
		main_ref.market_view = tid
		if tid != "goods" and ui_root != null and ui_root.drawer_host != null:
			ui_root.drawer_host.close_sub_inspector(false)
		open(false)
	, vtheme)
	root.add_child(tabs)

	match active_tab:
		"goods":
			_fill_goods_tab(root)
		"partners":
			_fill_partners_tab(root)
		"straits":
			_fill_straits_tab(root)
		"shortages":
			_fill_shortages_tab(root)
		"forex":
			_fill_forex_tab(root)
	return root


func _fill_goods_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim

	# ── 1. Collapsible > 每月价格报告 Strip (Image 8!) ──
	var rep_btn := Button.new()
	rep_btn.custom_minimum_size = Vector2(0.0, 28.0)
	rep_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.20, 0.22, 0.21, 0.92), Color("#565042"), 1, 3, 8, 3))
	rep_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.26, 0.28, 0.26, 0.96), Color("#9d8858"), 1, 3, 8, 3))
	rep_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	rep_btn.text = ("▾  每月价格报告" if report_expanded else "▸  每月价格报告")
	rep_btn.add_theme_font_size_override("font_size", 13)
	rep_btn.add_theme_color_override("font_color", Color("#d8d1bf"))
	rep_btn.pressed.connect(func():
		report_expanded = not report_expanded
		open(false)
	)
	parent.add_child(rep_btn)

	if report_expanded:
		var rbox := PanelContainer.new()
		rbox.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.12, 0.14, 0.15, 0.94), Color("#4e4a3d"), 1, 4, 8, 6))
		parent.add_child(rbox)
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 4)
		rbox.add_child(rvb)
		var conv_free: float = float(sim.convoys) - float(sim.convoys_used)
		rvb.add_child(UIComponents.make_flat_row(vtheme, "市场通达 / 商船运力", "%d%% · %d/%d (%+d)" % [int(round(float(sim.mapi_score) * 100.0)), int(round(float(sim.convoys_used))), int(round(float(sim.convoys))), int(round(conv_free))], Vic3Theme.BRASS_BRIGHT if conv_free >= 0.0 else Vic3Theme.RED, false))
		rvb.add_child(UIComponents.make_flat_row(vtheme, "外贸净差 / 关税收入", "%s · 关税 %s" % [Vic3Theme.money(float(sim.trade_balance_val), true), Vic3Theme.money(float(sim.tariff_revenue))], Vic3Theme.GREEN if float(sim.trade_balance_val) >= 0.0 else Vic3Theme.RED, true))
		var rep_act := HBoxContainer.new()
		rep_act.add_theme_constant_override("separation", 6)
		rvb.add_child(rep_act)
		var warn_l := Label.new()
		warn_l.text = "紧缺预警: %d 项" % sim.shortage_warnings.size()
		warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		warn_l.add_theme_font_size_override("font_size", 11)
		warn_l.add_theme_color_override("font_color", Vic3Theme.RED if not sim.shortage_warnings.is_empty() else Vic3Theme.GREEN)
		rep_act.add_child(warn_l)
		var lb_btn := Button.new()
		lb_btn.text = "世界产冠榜 ▸"
		lb_btn.theme_type_variation = "CompactPillButton"
		lb_btn.custom_minimum_size = Vector2(88.0, 22.0)
		lb_btn.add_theme_font_size_override("font_size", 10)
		lb_btn.pressed.connect(func(): main_ref._dispatch_action("open_goods_leaderboard", []))
		rep_act.add_child(lb_btn)

	# ── 2. Collapsible > 过滤器 Strip (Image 8!) ──
	var cat_names := {"all": "全部商品", "shortage": "紧缺商品", "basic": "基础民生", "industrial": "工业原料", "luxury": "消费奢侈", "military": "军需物资"}
	var f_btn := Button.new()
	f_btn.name = "MarketFilterToggleBtn"
	f_btn.custom_minimum_size = Vector2(0.0, 28.0)
	f_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.20, 0.21, 0.20, 0.92), Color("#565042"), 1, 3, 8, 3))
	f_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.26, 0.27, 0.25, 0.96), Color("#9d8858"), 1, 3, 8, 3))
	f_btn.pressed.connect(func():
		filter_expanded = not filter_expanded
		open(false)
	)
	parent.add_child(f_btn)
	var f_hb := HBoxContainer.new()
	f_hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f_hb.offset_left = 8.0
	f_hb.offset_right = -8.0
	f_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_btn.add_child(f_hb)
	var f_left := Label.new()
	f_left.text = ("▾  过滤器" if filter_expanded else "▸  过滤器")
	f_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	f_left.add_theme_font_size_override("font_size", 13)
	f_left.add_theme_color_override("font_color", Color("#d8d1bf"))
	f_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_hb.add_child(f_left)
	var f_right := Label.new()
	f_right.text = str(cat_names.get(cat_filter, "全部商品")) + ((" · " + search_query) if search_query != "" else "")
	f_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	f_right.add_theme_font_size_override("font_size", 12)
	f_right.add_theme_color_override("font_color", Color("#e8d9a8") if (cat_filter != "all" or search_query != "") else Color("#d2ccc0"))
	f_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_hb.add_child(f_right)

	if filter_expanded:
		var fbox := PanelContainer.new()
		fbox.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.13, 0.14, 0.16, 0.96), Color("#585242"), 1, 4, 8, 6))
		parent.add_child(fbox)
		var fvb := VBoxContainer.new()
		fvb.add_theme_constant_override("separation", 5)
		fbox.add_child(fvb)
		var sbar := UIComponents.make_search_filter_bar(
			"搜索商品（如 织物 / 粮食 / 钢铁）...",
			search_query,
			func(nt: String):
				search_query = nt
				open(false),
			[
				{"id": "all", "label": "全部"},
				{"id": "shortage", "label": "紧缺(%d)" % sim.shortage_warnings.size()},
				{"id": "basic", "label": "基础"},
				{"id": "industrial", "label": "工业"},
				{"id": "luxury", "label": "奢侈"},
				{"id": "military", "label": "军需"},
			],
			cat_filter,
			func(fid: String):
				cat_filter = fid
				open(false)
		)
		fvb.add_child(sbar)
		var dorm_hb := HBoxContainer.new()
		dorm_hb.add_theme_constant_override("separation", 6)
		fvb.add_child(dorm_hb)
		var dorm_b := Button.new()
		dorm_b.text = "✓ 已显示休眠商品" if show_dormant else "显示未激活全品"
		dorm_b.theme_type_variation = "CompactPillActive" if show_dormant else "CompactPillButton"
		dorm_b.custom_minimum_size = Vector2(110.0, 22.0)
		dorm_b.add_theme_font_size_override("font_size", 10)
		dorm_b.pressed.connect(func():
			show_dormant = not show_dormant
			open(false)
		)
		dorm_hb.add_child(dorm_b)

	# ── 3. Sortable 5-Column Header Strip (Exact Image 8!) ──
	var hdr_bar := PanelContainer.new()
	hdr_bar.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.18, 0.19, 0.21, 0.96), Color("#565042"), 1, 3, 4, 2))
	parent.add_child(hdr_bar)
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 2)
	hdr_bar.add_child(hdr_hb)
	_add_sort_btn(hdr_hb, "⊞", "price", 42.0, false)
	_add_sort_btn(hdr_hb, "价格", "diff", 162.0, true)
	_add_sort_btn(hdr_hb, "◐ 平衡", "balance", 78.0, false)
	_add_sort_btn(hdr_hb, "出售", "sup", 72.0, false)
	_add_sort_btn(hdr_hb, "购买", "dem", 72.0, false)

	# ── 4. Goods Rows Table (Image 8!) ──
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)

	var q_lower: String = search_query.strip_edges().to_lower()
	var rows: Array = []
	var max_order_vol: float = 10.0
	for gid_v in Data.GOODS.keys():
		var gid: String = str(gid_v)
		var gspec: Dictionary = Data.GOODS[gid]
		var gstate: Dictionary = sim.goods.get(gid, {}) if sim.goods is Dictionary else {}
		var sup: float = float(gstate.get("supply", 0.0))
		var dem: float = float(gstate.get("demand", 0.0))
		var fl: Dictionary = sim.trade_flows.get(gid, {}) if sim.trade_flows is Dictionary else {}
		var imp: float = float(fl.get("import", 0.0))
		var exp: float = float(fl.get("export", 0.0))
		var sev: float = float(gstate.get("shortage", 0.0))
		if not show_dormant and sup < 0.5 and dem < 0.5 and imp < 0.5 and exp < 0.5:
			continue
		var base_p: float = float(gspec.get("base", 20.0))
		var cur_p: float = float(gstate.get("price", base_p))
		var diff_pct: float = float(gstate.get("change", ((cur_p - base_p) / maxf(base_p, 1.0)) * 100.0))
		var bal: float = sup - dem
		var gname: String = str(gspec.get("name", gid))
		if q_lower != "" and not gname.to_lower().contains(q_lower) and not gid.to_lower().contains(q_lower):
			continue
		if cat_filter == "shortage" and sev < 0.05 and diff_pct < 15.0:
			continue
		elif cat_filter not in ["all", "shortage"]:
			if _goods_category(gid) != cat_filter:
				continue
		max_order_vol = maxf(max_order_vol, maxf(sup, dem))
		rows.append({"gid": gid, "name": gname, "base": base_p, "price": cur_p, "diff": diff_pct, "bal": bal, "balance": bal, "sup": sup, "dem": dem, "sev": sev, "imp": imp, "exp": exp})

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(sort_by, 0.0))
		var vb_f: float = float(b.get(sort_by, 0.0))
		return (va > vb_f) if sort_desc else (va < vb_f)
	)

	if rows.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "market", "当前筛选条件下无匹配商品",
			"可清空关键词、切回『全部』或开启『显示未激活全品』。",
			"重置筛选条件", func():
				search_query = ""
				cat_filter = "all"
				show_dormant = true
				open(false)
		))
		return

	var num_f: Font = vtheme.font("numbers")
	var hist_map: Dictionary = sim.goods_price_history if sim.get("goods_price_history") is Dictionary else {}

	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var gid: String = str(r.gid)
		var is_sel: bool = (gid == selected_good and ui_root != null and ui_root.drawer_host != null and ui_root.drawer_host.sub_open)
		var diff_v: float = float(r.diff)
		var bal_v: float = float(r.bal)
		var sup_v: float = float(r.sup)
		var dem_v: float = float(r.dem)
		var ring_c: Color = _cat_ring_color(gid)

		# Dark plum/slate recessed row card with subtle category wash on left (Image 8!)
		var row_bg: Color = Color(0.21, 0.20, 0.25, 0.96) if is_sel else (Color(0.15, 0.16, 0.20, 0.94) if i % 2 == 0 else Color(0.13, 0.14, 0.18, 0.94))
		var row_bdr: Color = Color("#e2be6c") if is_sel else Color(0.32, 0.30, 0.34, 0.72)
		var row_btn := Button.new()
		row_btn.name = "MarketGoodRow_" + gid
		row_btn.custom_minimum_size = Vector2(0.0, 44.0)
		row_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(row_bg, row_bdr, 1, 5, 4, 2))
		row_btn.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.22, 0.22, 0.27, 0.98), Color("#bfa264"), 1, 5, 4, 2))
		row_btn.add_theme_stylebox_override("focus", Vic3Theme.flat_box(row_bg, Color("#e2be6c"), 1, 5, 4, 2))
		TooltipBinder.bind(row_btn, ui_root.tooltip_overlay, "tip:good:" + gid)
		var cap_g: String = gid
		row_btn.pressed.connect(func():
			selected_good = cap_g
			_open_good_sub_inspector(cap_g)
			open(false)
		)
		vb.add_child(row_btn)

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 4.0
		hb.offset_right = -6.0
		hb.add_theme_constant_override("separation", 5)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(hb)

		# 1. Circular Category-Framed Good Medallion (36x36)
		var med := PanelContainer.new()
		med.custom_minimum_size = Vector2(36.0, 36.0)
		med.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		med.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(ring_c.r * 0.38, ring_c.g * 0.38, ring_c.b * 0.38, 0.98), ring_c.lightened(0.22), 2, 18, 2, 2))
		hb.add_child(med)
		var tex: Texture2D = vtheme.good_texture(gid)
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			med.add_child(ic)

		# 2. Price Column (£11 + coin dot + mini sparkline + ±% & diverging bar)
		var price_hb := HBoxContainer.new()
		price_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		price_hb.add_theme_constant_override("separation", 4)
		price_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		price_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(price_hb)

		var p_lbl := Label.new()
		p_lbl.text = "£ %.0f" % float(r.price)
		p_lbl.custom_minimum_size = Vector2(36.0, 0.0)
		p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		p_lbl.add_theme_font_override("font", num_f)
		p_lbl.add_theme_font_size_override("font_size", 13)
		p_lbl.add_theme_color_override("font_color", Color("#f0e7d4"))
		p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_hb.add_child(p_lbl)

		price_hb.add_child(_coin_tier_label(diff_v))

		var g_hist: Array = Array(hist_map.get(gid, []))
		var spark_col := Color("#6ec4dc") if diff_v <= 0.0 else Color("#e3a857")
		price_hb.add_child(V3Ornaments.MiniPriceSparkline.new(g_hist, float(r.base), spark_col))

		var pct_v := VBoxContainer.new()
		pct_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pct_v.custom_minimum_size = Vector2(54.0, 0.0)
		pct_v.add_theme_constant_override("separation", 2)
		pct_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_hb.add_child(pct_v)
		var pct_l := Label.new()
		pct_l.text = "%+.0f%%" % diff_v
		pct_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pct_l.add_theme_font_override("font", num_f)
		pct_l.add_theme_font_size_override("font_size", 12)
		pct_l.add_theme_color_override("font_color", Color("#6cc4dc") if diff_v <= -8.0 else (Color("#e49d56") if diff_v >= 12.0 else Color("#d8d2c2")))
		pct_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pct_v.add_child(pct_l)
		pct_v.add_child(UIComponents.DivergingBar.new(clampf(diff_v / 75.0, -1.0, 1.0), Color("#dca454"), Color("#56aac4")))

		# 3. Balance Column (+1.62K / -832 + diverging bar)
		var bal_v_col := VBoxContainer.new()
		bal_v_col.custom_minimum_size = Vector2(72.0, 0.0)
		bal_v_col.add_theme_constant_override("separation", 2)
		bal_v_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(bal_v_col)
		var bal_l := Label.new()
		bal_l.text = _fmt_qty(bal_v, true)
		bal_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bal_l.add_theme_font_override("font", num_f)
		bal_l.add_theme_font_size_override("font_size", 12)
		bal_l.add_theme_color_override("font_color", Color("#e49d56") if bal_v >= 0.0 else Color("#6cc4dc"))
		bal_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bal_v_col.add_child(bal_l)
		var bal_ratio: float = clampf(bal_v / maxf(10.0, maxf(sup_v, dem_v)), -1.0, 1.0)
		bal_v_col.add_child(UIComponents.DivergingBar.new(bal_ratio, Color("#dca454"), Color("#56aac4")))

		# 4. Sell Orders Column (4.66K + subtle golden magnitude bar)
		var sell_col := VBoxContainer.new()
		sell_col.custom_minimum_size = Vector2(68.0, 0.0)
		sell_col.add_theme_constant_override("separation", 2)
		sell_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(sell_col)
		var sell_l := Label.new()
		sell_l.text = _fmt_qty(sup_v, false)
		sell_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sell_l.add_theme_font_override("font", num_f)
		sell_l.add_theme_font_size_override("font_size", 12)
		sell_l.add_theme_color_override("font_color", Color("#ece4d2"))
		sell_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sell_col.add_child(sell_l)
		sell_col.add_child(_make_mini_fill_bar(sqrt(sup_v / max_order_vol), Color("#c9a25e")))

		# 5. Buy Orders Column (3.03K + subtle golden magnitude bar)
		var buy_col := VBoxContainer.new()
		buy_col.custom_minimum_size = Vector2(68.0, 0.0)
		buy_col.add_theme_constant_override("separation", 2)
		buy_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(buy_col)
		var buy_l := Label.new()
		buy_l.text = _fmt_qty(dem_v, false)
		buy_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		buy_l.add_theme_font_override("font", num_f)
		buy_l.add_theme_font_size_override("font_size", 12)
		buy_l.add_theme_color_override("font_color", Color("#ece4d2"))
		buy_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		buy_col.add_child(buy_l)
		buy_col.add_child(_make_mini_fill_bar(sqrt(dem_v / max_order_vol), Color("#c9a25e")))


func _add_sort_btn(parent: HBoxContainer, label: String, key: String, min_w: float, expand: bool = false) -> void:
	var b := Button.new()
	var arrow: String = (" ▾" if sort_desc else " ▴") if sort_by == key else ""
	b.text = label + arrow
	b.theme_type_variation = "GhostButton"
	b.custom_minimum_size = Vector2(min_w, 24.0)
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Vic3Theme.BRASS_BRIGHT if sort_by == key else Color("#b8b2a6"))
	var cap_k: String = key
	b.pressed.connect(func():
		if sort_by == cap_k:
			sort_desc = not sort_desc
		else:
			sort_by = cap_k
			sort_desc = true
		open(false)
	)
	parent.add_child(b)


func _open_good_sub_inspector(gid: String) -> void:
	if not Data.GOODS.has(gid) or ui_root == null or ui_root.drawer_host == null:
		return
	var gspec: Dictionary = Data.GOODS[gid]
	var body := _build_good_detail_node(gid, false)
	ui_root.drawer_host.open_sub_inspector("good_" + gid, str(gspec.get("name", gid)), "", body)


func _compute_good_building_orders(sim, gid: String, total_sup: float, total_dem: float, pop_dem: float, imp_v: float, exp_v: float) -> Dictionary:
	# Compute live per-building sell & buy order breakdowns across all player states
	var prod_by_bid: Dictionary = {} # bid -> {"lv": int, "raw": float}
	var cons_by_bid: Dictionary = {} # bid -> {"lv": int, "raw": float}
	var raw_prod_sum: float = 0.0
	var raw_cons_sum: float = 0.0

	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var rid: String = str(rid_v)
		var rb: Dictionary = sim.buildings.get(rid, {})
		for bid_v in rb.keys():
			var bid: String = str(bid_v)
			var lv: int = int(rb.get(bid, 0))
			if lv <= 0 or not Data.BUILDINGS.has(bid):
				continue
			var out_d: Dictionary = sim._method_output(rid, bid) if sim.has_method("_method_output") else Dictionary(Data.BUILDINGS[bid].get("out", {}))
			var in_d: Dictionary = sim._method_inputs(rid, bid) if sim.has_method("_method_inputs") else Dictionary(Data.BUILDINGS[bid].get("input", {}))
			if out_d.has(gid):
				var v_o: float = float(out_d[gid]) * float(lv)
				if not prod_by_bid.has(bid):
					prod_by_bid[bid] = {"lv": 0, "raw": 0.0}
				prod_by_bid[bid].lv = int(prod_by_bid[bid].lv) + lv
				prod_by_bid[bid].raw = float(prod_by_bid[bid].raw) + v_o
				raw_prod_sum += v_o
			if in_d.has(gid):
				var v_i: float = float(in_d[gid]) * float(lv)
				if not cons_by_bid.has(bid):
					cons_by_bid[bid] = {"lv": 0, "raw": 0.0}
				cons_by_bid[bid].lv = int(cons_by_bid[bid].lv) + lv
				cons_by_bid[bid].raw = float(cons_by_bid[bid].raw) + v_i
				raw_cons_sum += v_i

	var sell_rows: Array = []
	var dom_sup_target: float = maxf(0.0, total_sup - imp_v)
	var p_scale: float = (dom_sup_target / raw_prod_sum) if raw_prod_sum > 0.01 else 1.0
	for bid_k in prod_by_bid.keys():
		var d: Dictionary = prod_by_bid[bid_k]
		sell_rows.append({"bid": str(bid_k), "name": str(Data.BUILDINGS[bid_k].get("name", bid_k)), "lv": int(d.lv), "vol": float(d.raw) * p_scale, "can_build": true})
	if imp_v > 0.5:
		var tc_lv_s: int = _total_building_lv(sim, "trade_center")
		sell_rows.append({"bid": "trade_center", "name": "贸易中心 (进口)", "lv": tc_lv_s, "vol": imp_v, "can_build": true, "is_trade": true})
	if raw_prod_sum <= 0.01 and dom_sup_target > 0.5:
		sell_rows.append({"bid": "farm", "name": "自给农场", "lv": 0, "vol": dom_sup_target, "can_build": false})
	sell_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.vol) > float(b.vol))

	var buy_rows: Array = []
	var bldg_dem_target: float = maxf(0.0, total_dem - pop_dem - exp_v)
	var c_scale: float = (bldg_dem_target / raw_cons_sum) if raw_cons_sum > 0.01 else 1.0
	if exp_v > 0.5:
		var tc_lv_b: int = _total_building_lv(sim, "trade_center")
		buy_rows.append({"bid": "trade_center", "name": "贸易中心", "lv": tc_lv_b, "vol": exp_v, "can_build": true, "is_trade": true})
	if pop_dem > 0.5:
		buy_rows.append({"bid": "", "name": "人群需求", "lv": 0, "vol": pop_dem, "can_build": false, "is_pop": true})
	var b_cons_list: Array = []
	for bid_k2 in cons_by_bid.keys():
		var d2: Dictionary = cons_by_bid[bid_k2]
		b_cons_list.append({"bid": str(bid_k2), "name": str(Data.BUILDINGS[bid_k2].get("name", bid_k2)), "lv": int(d2.lv), "vol": float(d2.raw) * c_scale, "can_build": true})
	b_cons_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.vol) > float(b.vol))
	for item_c in b_cons_list:
		buy_rows.append(item_c)

	return {"sell": sell_rows, "buy": buy_rows}


func _total_building_lv(sim, bid: String) -> int:
	var tot := 0
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) == sim.player:
			tot += int(sim.buildings.get(str(rid_v), {}).get(bid, 0))
	return tot


func _build_good_detail_node(gid: String, embedded: bool = false) -> Control:
	var sim = main_ref.sim
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not Data.GOODS.has(gid):
		return body

	var gspec: Dictionary = Data.GOODS[gid]
	var gstate: Dictionary = sim.goods.get(gid, {}) if sim.goods is Dictionary else {}
	var base_p: float = float(gspec.get("base", 20.0))
	var cur_p: float = float(gstate.get("price", base_p))
	var world_p: float = float(sim.world_prices.get(gid, base_p)) if sim.world_prices is Dictionary else base_p
	var diff_pct: float = float(gstate.get("change", ((cur_p - base_p) / maxf(base_p, 1.0)) * 100.0))
	var sup: float = float(gstate.get("supply", 0.0))
	var dem: float = float(gstate.get("demand", 0.0))
	var bal: float = sup - dem
	var fl: Dictionary = sim.trade_flows.get(gid, {}) if sim.trade_flows is Dictionary else {}
	var imp: float = float(fl.get("import", 0.0))
	var exp: float = float(fl.get("export", 0.0))
	var pop_dem: float = float(sim.pop_needs_demand.get(gid, 0.0)) if sim.pop_needs_demand is Dictionary else 0.0
	var num_f: Font = vtheme.font("numbers")
	var disp_f: Font = vtheme.font("display")

	var refresh_detail := func():
		if embedded:
			open(false)
		else:
			_open_good_sub_inspector(gid)

	# Top 4 Sub-Tabs (Image 7 exact tabs: 国际市场 | [本国]市场 | 本地价格 | 用途!)
	var cname_short: String = sim.country_name()
	if cname_short.length() > 4:
		cname_short = cname_short.substr(0, 4)
	var sub_tabs := UIComponents.make_tab_strip([
		{"id": "world", "label": "国际市场"},
		{"id": "market", "label": "%s市场" % cname_short},
		{"id": "local", "label": "本地价格"},
		{"id": "usage", "label": "用途"},
	], good_sub_tab, func(tid: String):
		good_sub_tab = tid
		refresh_detail.call()
	, vtheme)
	body.add_child(sub_tabs)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 7)
	sc.add_child(vb)

	# Lookup player's world production rank for this good
	var lb: Dictionary = sim.world_goods_producers_leaderboard() if sim.has_method("world_goods_producers_leaderboard") else {}
	var lb_row: Dictionary = {}
	for r_v in Array(lb.get("rows", [])):
		if r_v is Dictionary and str(r_v.get("good", "")) == gid:
			lb_row = r_v
			break
	var p_rank: int = int(lb_row.get("player_rank", 0))
	var p_prestige: int = 3 if p_rank == 1 else (2 if p_rank == 2 else (1 if p_rank == 3 else 0))

	if good_sub_tab == "world":
		_fill_good_world_subtab(vb, gid, world_p, base_p, gstate, lb_row)
		return body
	elif good_sub_tab == "local":
		_fill_good_local_subtab(vb, gid, cur_p, base_p)
		return body
	elif good_sub_tab == "usage":
		_fill_good_usage_subtab(vb, gid)
		return body

	# ── TAB: [本国]市场 (EXACT IMAGE 7 LAYOUT!) ──
	# 1. Hero Plaque: Large 68x68 Circular Good Medallion + Market Stats Box + World Rank Line
	var hero_hb := HBoxContainer.new()
	hero_hb.add_theme_constant_override("separation", 10)
	hero_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hero_hb)

	var ring_c: Color = _cat_ring_color(gid)
	var big_med := PanelContainer.new()
	big_med.custom_minimum_size = Vector2(68.0, 68.0)
	big_med.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	big_med.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(ring_c.r * 0.34, ring_c.g * 0.34, ring_c.b * 0.34, 0.98), ring_c.lightened(0.26), 3, 34, 4, 4))
	hero_hb.add_child(big_med)
	var tex: Texture2D = vtheme.good_texture(gid)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		big_med.add_child(tr)

	var hero_rv := VBoxContainer.new()
	hero_rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_rv.add_theme_constant_override("separation", 4)
	hero_hb.add_child(hero_rv)

	var stat_box := PanelContainer.new()
	stat_box.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.14, 0.17, 0.16, 0.95), Color("#585242"), 1, 5, 8, 6))
	hero_rv.add_child(stat_box)
	var sb_v := VBoxContainer.new()
	sb_v.add_theme_constant_override("separation", 3)
	stat_box.add_child(sb_v)

	# Row 1: Market title + pin + jump
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 4)
	sb_v.add_child(r1)
	var m_lbl := Label.new()
	m_lbl.text = "%s市场" % sim.country_name()
	m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_lbl.add_theme_font_size_override("font_size", 12)
	m_lbl.add_theme_color_override("font_color", Color("#d8d0bc"))
	r1.add_child(m_lbl)

	var is_pin: bool = ui_root.is_pinned_good(gid)
	var pin_b := Button.new()
	pin_b.text = "★" if is_pin else "☆"
	pin_b.custom_minimum_size = Vector2(22.0, 22.0)
	pin_b.add_theme_font_size_override("font_size", 11)
	pin_b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.22, 0.16, 0.94) if is_pin else Color(0.18, 0.19, 0.21, 0.90), Color("#dfb96a") if is_pin else Color("#5e5746"), 1, 11, 0, 0))
	pin_b.add_theme_color_override("font_color", Color("#ffe794") if is_pin else Color("#c2bbb0"))
	pin_b.pressed.connect(func():
		ui_root.toggle_pin_good(gid)
		refresh_detail.call()
	)
	TooltipBinder.bind_custom(pin_b, ui_root.tooltip_overlay, "置顶商品监控", "将此商品固定在右侧大纲监控栏中实时追踪价格变动。")
	r1.add_child(pin_b)

	var jump_b := Button.new()
	jump_b.text = "→"
	jump_b.custom_minimum_size = Vector2(22.0, 22.0)
	jump_b.add_theme_font_size_override("font_size", 11)
	jump_b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.20, 0.19, 0.22, 0.94), Color("#8e7952"), 1, 11, 0, 0))
	jump_b.add_theme_color_override("font_color", Color("#e8d39a"))
	jump_b.pressed.connect(func(): main_ref._dispatch_action("open_goods_leaderboard", []))
	TooltipBinder.bind_custom(jump_b, ui_root.tooltip_overlay, "世界产冠排行榜", "前往全球大宗商品主产国排行榜对比各国产量份额。")
	r1.add_child(jump_b)

	# Row 2: £ 11.9 + coin + -40%
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	r2.alignment = BoxContainer.ALIGNMENT_BEGIN
	sb_v.add_child(r2)
	var price_big := Label.new()
	price_big.text = "£ %.1f" % cur_p
	price_big.add_theme_font_override("font", num_f)
	price_big.add_theme_font_size_override("font_size", 18)
	price_big.add_theme_color_override("font_color", Color("#f6efe0"))
	r2.add_child(price_big)
	r2.add_child(_coin_tier_label(diff_pct))
	var pct_big := Label.new()
	pct_big.text = "%+.0f%%" % diff_pct
	pct_big.add_theme_font_override("font", num_f)
	pct_big.add_theme_font_size_override("font_size", 14)
	pct_big.add_theme_color_override("font_color", Color("#6cc4dc") if diff_pct <= -8.0 else (Color("#e49d56") if diff_pct >= 12.0 else Color("#d8d2c2")))
	r2.add_child(pct_big)

	# Row 3: Balance | Sell Orders | Buy Orders
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 8)
	sb_v.add_child(r3)
	var b_stat := Label.new()
	b_stat.text = "◐ %s" % _fmt_qty(bal, true)
	b_stat.add_theme_font_override("font", num_f)
	b_stat.add_theme_font_size_override("font_size", 12)
	b_stat.add_theme_color_override("font_color", Color("#e49d56") if bal >= 0.0 else Color("#6cc4dc"))
	r3.add_child(b_stat)
	var s_stat := Label.new()
	s_stat.text = "│ ↗ %s" % _fmt_qty(sup, false)
	s_stat.add_theme_font_override("font", num_f)
	s_stat.add_theme_font_size_override("font_size", 12)
	s_stat.add_theme_color_override("font_color", Color("#ece4d2"))
	r3.add_child(s_stat)
	var d_stat := Label.new()
	d_stat.text = "│ ↙ %s" % _fmt_qty(dem, false)
	d_stat.add_theme_font_override("font", num_f)
	d_stat.add_theme_font_size_override("font_size", 12)
	d_stat.add_theme_color_override("font_color", Color("#ece4d2"))
	r3.add_child(d_stat)

	# World Producer Rank line below hero box (matching Image 7!)
	var rk_hb := HBoxContainer.new()
	rk_hb.add_theme_constant_override("separation", 5)
	rk_hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	hero_rv.add_child(rk_hb)
	rk_hb.add_child(UIComponents.make_flag_node(sim.player, sim.countries.get(sim.player, {}), Vector2(22.0, 14.0)))
	var rk_txt := Label.new()
	if p_rank > 0:
		rk_txt.text = "是世界 #%d 生产国%s" % [p_rank, (" (+%d威望)" % p_prestige) if p_prestige > 0 else ""]
		rk_txt.add_theme_color_override("font_color", Color("#e2a663") if p_rank <= 3 else Color("#c8c2b4"))
	else:
		rk_txt.text = "本国尚未形成该商品产能"
		rk_txt.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	rk_txt.add_theme_font_size_override("font_size", 12)
	rk_hb.add_child(rk_txt)

	# ── 2. Consumption Tax & 2-Track Tariff Strip (EXACT IMAGE 7!) ──
	var policy_box := PanelContainer.new()
	policy_box.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.16, 0.19, 0.18, 0.94), Color("#4e4a3d"), 1, 5, 10, 8))
	vb.add_child(policy_box)
	var pol_hb := HBoxContainer.new()
	pol_hb.add_theme_constant_override("separation", 10)
	policy_box.add_child(pol_hb)

	# Left: 消费税 + circular stamped £ coin toggle button
	var ct_v := VBoxContainer.new()
	ct_v.custom_minimum_size = Vector2(76.0, 0.0)
	ct_v.alignment = BoxContainer.ALIGNMENT_CENTER
	ct_v.add_theme_constant_override("separation", 4)
	pol_hb.add_child(ct_v)
	var ct_lbl := Label.new()
	ct_lbl.text = "消费税"
	ct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ct_lbl.add_theme_font_size_override("font_size", 12)
	ct_lbl.add_theme_color_override("font_color", Color("#d89c52"))
	ct_v.add_child(ct_lbl)
	var can_ct: bool = gid in Data.CONSUMPTION_TAX_GOODS
	var is_ct: bool = gid in sim.consumption_taxes
	var ct_btn := Button.new()
	ct_btn.text = "£"
	ct_btn.custom_minimum_size = Vector2(42.0, 42.0)
	ct_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ct_btn.add_theme_font_override("font", disp_f)
	ct_btn.add_theme_font_size_override("font_size", 20)
	ct_btn.disabled = not can_ct
	if is_ct:
		ct_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.32, 0.28, 0.16, 0.98), Color("#f2d074"), 2, 21, 0, 0))
		ct_btn.add_theme_color_override("font_color", Color("#fff2c2"))
	else:
		ct_btn.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.25, 0.27, 0.94), Color("#8a8880"), 2, 21, 0, 0))
		ct_btn.add_theme_color_override("font_color", Color("#c6c4be") if can_ct else Color("#6a6a6a"))
	ct_btn.pressed.connect(func():
		main_ref.toggle_consumption_tax(gid)
		refresh_detail.call()
		open(false)
	)
	TooltipBinder.bind_custom(ct_btn, ui_root.tooltip_overlay, "消费税" + ("（已开征）" if is_ct else ""), "点击切换对该商品征收消费税（消耗 10 权威）。" if can_ct else "基础工业原料不可直接征收居民消费税。")
	ct_v.add_child(ct_btn)

	# Vertical hairline divider
	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(1.0, 62.0)
	vsep.color = Color(0.45, 0.41, 0.32, 0.45)
	pol_hb.add_child(vsep)

	# Right: 关税 (2 pill tracks: Import tariff/subvention & Export tariff/subvention!)
	var tar_v := VBoxContainer.new()
	tar_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tar_v.add_theme_constant_override("separation", 5)
	pol_hb.add_child(tar_v)
	var tar_lbl := Label.new()
	tar_lbl.text = "关税与贸易补贴" + ("（《自由贸易》免税中）" if "free_trade" in sim.passed_laws else "")
	tar_lbl.add_theme_font_size_override("font_size", 12)
	tar_lbl.add_theme_color_override("font_color", Color("#d89c52"))
	tar_v.add_child(tar_lbl)

	var is_ft: bool = "free_trade" in sim.passed_laws
	var cur_t: int = int(sim.tariffs.get(gid, 0))
	var cur_sub: int = int(sim.subventions.get(gid, 0)) if sim.subventions is Dictionary else 0

	# Track 1: 进口策略 (高税保内 | 常规税 | 0 | 补贴进口)
	var tr1_box := PanelContainer.new()
	tr1_box.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.10, 0.12, 0.13, 0.92), Color(0.32, 0.30, 0.26, 0.65), 1, 12, 5, 2))
	tar_v.add_child(tr1_box)
	var tr1 := HBoxContainer.new()
	tr1.add_theme_constant_override("separation", 3)
	tr1_box.add_child(tr1)
	var imp_tag := Label.new()
	imp_tag.text = "进←"
	imp_tag.custom_minimum_size = Vector2(28.0, 0.0)
	imp_tag.add_theme_font_size_override("font_size", 10)
	imp_tag.add_theme_color_override("font_color", Color("#6cc4dc"))
	tr1.add_child(imp_tag)
	var imp_opts := [
		{"lbl": "保内税", "act": (not is_ft and cur_t == 1 and cur_sub != -1), "dis": is_ft, "fn": func(): main_ref.set_tariff(gid, 1); if cur_sub == -1: main_ref.set_subvention(gid, 0)},
		{"lbl": "常规", "act": (not is_ft and cur_t == 0 and cur_sub != -1), "dis": is_ft, "fn": func(): main_ref.set_tariff(gid, 0); if cur_sub == -1: main_ref.set_subvention(gid, 0)},
		{"lbl": "0", "act": (is_ft and cur_sub != -1) or (not is_ft and cur_t == 2 and cur_sub != -1), "dis": is_ft, "fn": func(): main_ref.set_tariff(gid, 2); if cur_sub == -1: main_ref.set_subvention(gid, 0)},
		{"lbl": "补进口", "act": (cur_sub == -1), "dis": false, "fn": func(): main_ref.set_subvention(gid, 0 if cur_sub == -1 else -1)},
	]
	for opt_v in imp_opts:
		var opt: Dictionary = opt_v
		var b := Button.new()
		b.text = str(opt.lbl)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0.0, 22.0)
		b.add_theme_font_size_override("font_size", 10)
		b.disabled = bool(opt.dis)
		if bool(opt.act):
			b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.21, 0.14, 0.98), Color("#f2d074"), 1, 3, 2, 1))
			b.add_theme_color_override("font_color", Color("#fff2cc"))
		else:
			b.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.14, 0.15, 0.17, 0.72), Color(0, 0, 0, 0), 0, 3, 2, 1))
			b.add_theme_color_override("font_color", Color("#b8b2a4"))
		var cap_fn: Callable = opt.fn
		b.pressed.connect(func():
			cap_fn.call()
			refresh_detail.call()
		)
		tr1.add_child(b)

	# Track 2: 出口策略 (保内限出 | 0 | 补贴出口)
	var tr2_box := PanelContainer.new()
	tr2_box.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.10, 0.12, 0.13, 0.92), Color(0.32, 0.30, 0.26, 0.65), 1, 12, 5, 2))
	tar_v.add_child(tr2_box)
	var tr2 := HBoxContainer.new()
	tr2.add_theme_constant_override("separation", 3)
	tr2_box.add_child(tr2)
	var exp_tag := Label.new()
	exp_tag.text = "出→"
	exp_tag.custom_minimum_size = Vector2(28.0, 0.0)
	exp_tag.add_theme_font_size_override("font_size", 10)
	exp_tag.add_theme_color_override("font_color", Color("#e49d56"))
	tr2.add_child(exp_tag)
	var exp_opts := [
		{"lbl": "促出口税", "act": (not is_ft and cur_t == 2 and cur_sub != 1), "dis": is_ft, "fn": func(): main_ref.set_tariff(gid, 2); if cur_sub == 1: main_ref.set_subvention(gid, 0)},
		{"lbl": "0", "act": (cur_sub != 1 and (is_ft or cur_t != 2)), "dis": false, "fn": func(): if cur_sub == 1: main_ref.set_subvention(gid, 0); if not is_ft and cur_t == 2: main_ref.set_tariff(gid, 0)},
		{"lbl": "补出口", "act": (cur_sub == 1), "dis": false, "fn": func(): main_ref.set_subvention(gid, 0 if cur_sub == 1 else 1)},
	]
	for opt_v2 in exp_opts:
		var opt2: Dictionary = opt_v2
		var b2 := Button.new()
		b2.text = str(opt2.lbl)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.custom_minimum_size = Vector2(0.0, 22.0)
		b2.add_theme_font_size_override("font_size", 10)
		b2.disabled = bool(opt2.dis)
		if bool(opt2.act):
			b2.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.24, 0.21, 0.14, 0.98), Color("#f2d074"), 1, 3, 2, 1))
			b2.add_theme_color_override("font_color", Color("#fff2cc"))
		else:
			b2.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.14, 0.15, 0.17, 0.72), Color(0, 0, 0, 0), 0, 3, 2, 1))
			b2.add_theme_color_override("font_color", Color("#b8b2a4"))
		var cap_fn2: Callable = opt2.fn
		b2.pressed.connect(func():
			cap_fn2.call()
			refresh_detail.call()
		)
		tr2.add_child(b2)

	# ── 3. Market Price History Grid Chart ("市场价格", EXACT IMAGE 7!) ──
	var g_hist_arr: Array = Array(sim.goods_price_history.get(gid, [])) if sim.get("goods_price_history") is Dictionary else []
	vb.add_child(V3Ornaments.MarketPriceChart.new(g_hist_arr, base_p, cur_p, vtheme.font("body"), num_f))

	# ── 4. Two-Column 出售 (销售订单) vs 购买 (购买订单) Breakdown (EXACT IMAGE 7!) ──
	var orders_data: Dictionary = _compute_good_building_orders(sim, gid, sup, dem, pop_dem, imp, exp)
	var sell_rows: Array = orders_data.sell
	var buy_rows: Array = orders_data.buy

	var two_col := HBoxContainer.new()
	two_col.add_theme_constant_override("separation", 6)
	vb.add_child(two_col)

	var make_order_col := func(col_title: String, order_lbl: String, tot_val: float, items: Array, show_partner_flags: bool) -> VBoxContainer:
		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 3)

		var chdr := PanelContainer.new()
		chdr.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.22, 0.21, 0.22, 0.94), Color("#635946"), 1, 2, 6, 3))
		cv.add_child(chdr)
		var chl := Label.new()
		chl.text = col_title
		chl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chl.add_theme_font_size_override("font_size", 12)
		chl.add_theme_color_override("font_color", Color("#cfc9be"))
		chdr.add_child(chl)

		var sum_hb := HBoxContainer.new()
		sum_hb.add_theme_constant_override("separation", 4)
		cv.add_child(sum_hb)
		var sl1 := Label.new()
		sl1.text = order_lbl
		sl1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl1.add_theme_font_size_override("font_size", 12)
		sl1.add_theme_color_override("font_color", Color("#d89c52"))
		sum_hb.add_child(sl1)
		var sl2 := Label.new()
		sl2.text = _fmt_qty(tot_val, false)
		sl2.add_theme_font_override("font", num_f)
		sl2.add_theme_font_size_override("font_size", 13)
		sl2.add_theme_color_override("font_color", Color("#f2ebdc"))
		sum_hb.add_child(sl2)

		if items.is_empty():
			var nl := Label.new()
			nl.text = "暂无订单"
			nl.add_theme_font_size_override("font_size", 11)
			nl.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
			cv.add_child(nl)
			return cv

		for idx_r in range(mini(8, items.size())):
			var it: Dictionary = items[idx_r]
			var r_card := PanelContainer.new()
			r_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.14, 0.15, 0.16, 0.92) if idx_r % 2 == 0 else Color(0.12, 0.13, 0.14, 0.92), Color(0.28, 0.27, 0.25, 0.45), 1, 2, 4, 3))
			cv.add_child(r_card)
			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 3)
			r_card.add_child(rv)

			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 4)
			rh.alignment = BoxContainer.ALIGNMENT_CENTER
			rv.add_child(rh)

			var b_id: String = str(it.get("bid", ""))
			if bool(it.get("is_pop", false)):
				if vtheme.icon_texture("population") != null:
					rh.add_child(Vic3Theme.make_tinted_icon(vtheme, "population", 20.0, Color("#e0c49a")))
			elif b_id != "":
				var btex: Texture2D = vtheme.building_texture(b_id, str(Data.BUILDINGS.get(b_id, {}).get("group", "")))
				if btex != null:
					var btr := TextureRect.new()
					btr.texture = btex
					btr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					btr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
					btr.custom_minimum_size = Vector2(22.0, 22.0)
					rh.add_child(btr)

			var n_l := Label.new()
			n_l.text = str(it.get("name", ""))
			n_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n_l.clip_text = true
			n_l.add_theme_font_size_override("font_size", 11)
			n_l.add_theme_color_override("font_color", Color("#d89c52") if bool(it.get("is_pop", false)) else Color("#dfd8c6"))
			rh.add_child(n_l)

			if bool(it.get("can_build", false)) and b_id != "":
				var qb := Button.new()
				var lv_i: int = int(it.get("lv", 0))
				qb.text = ("+%d" % lv_i) if lv_i > 0 else "+"
				qb.custom_minimum_size = Vector2(28.0, 20.0)
				qb.add_theme_font_override("font", num_f)
				qb.add_theme_font_size_override("font_size", 10)
				qb.add_theme_stylebox_override("normal", Vic3Theme.flat_box(Color(0.20, 0.19, 0.22, 0.94), Color("#b59858"), 1, 10, 3, 0))
				qb.add_theme_stylebox_override("hover", Vic3Theme.flat_box(Color(0.28, 0.26, 0.20, 0.98), Color("#f2d074"), 1, 10, 3, 0))
				qb.add_theme_color_override("font_color", Color("#a2dc8c") if lv_i > 0 else Color("#f2d68a"))
				var cap_bid: String = b_id
				qb.pressed.connect(func():
					if ui_root.bottom_lens != null:
						ui_root.bottom_lens.arm_build_tool(cap_bid)
				)
				TooltipBinder.bind_custom(qb, ui_root.tooltip_overlay, "快速扩建 %s（全国 Lv.%d）" % [str(it.get("name", "")), lv_i], "启动生产透镜直接在地图扩建该建筑。")
				rh.add_child(qb)

			var v_l := Label.new()
			v_l.text = _fmt_qty(float(it.get("vol", 0.0)), false)
			v_l.custom_minimum_size = Vector2(40.0, 0.0)
			v_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			v_l.add_theme_font_override("font", num_f)
			v_l.add_theme_font_size_override("font_size", 11)
			v_l.add_theme_color_override("font_color", Color("#efe8d8"))
			rh.add_child(v_l)

			# Partner mini-flags strip under 贸易中心 (exact Image 7 detail!)
			if show_partner_flags and bool(it.get("is_trade", false)) and sim.trade_partners is Array and not sim.trade_partners.is_empty():
				var fl_row := HBoxContainer.new()
				fl_row.add_theme_constant_override("separation", 2)
				rv.add_child(fl_row)
				var shown := 0
				for tp_v in sim.trade_partners:
					var pcid: String = str((tp_v as Dictionary).get("cid", ""))
					if pcid == "" or pcid == sim.player:
						continue
					fl_row.add_child(UIComponents.make_flag_node(pcid, sim.countries.get(pcid, {}), Vector2(18.0, 12.0)))
					shown += 1
					if shown >= 8:
						break
		return cv

	two_col.add_child(make_order_col.call("出售", "销售订单", sup, sell_rows, false))
	two_col.add_child(make_order_col.call("购买", "购买订单", dem, buy_rows, true))

	return body


func _fill_good_world_subtab(vb: VBoxContainer, gid: String, world_p: float, base_p: float, gstate: Dictionary, lb_row: Dictionary) -> void:
	var sim = main_ref.sim
	var w_sup: float = float(gstate.get("world_supply", 0.0))
	var w_dem: float = float(gstate.get("world_demand", 0.0))
	var w_diff: float = ((world_p - base_p) / maxf(base_p, 1.0)) * 100.0
	vb.add_child(UIComponents.make_flat_row(vtheme, "国际市场均价", "£%.1f (%+.0f%% 基准)" % [world_p, w_diff], Vic3Theme.BRASS_BRIGHT, false))
	vb.add_child(UIComponents.make_flat_row(vtheme, "全球总供给 / 总需求", "%s / %s (%s)" % [_fmt_qty(w_sup), _fmt_qty(w_dem), _fmt_qty(w_sup - w_dem, true)], Vic3Theme.GREEN if w_sup >= w_dem else Vic3Theme.RED, true))
	if not lb_row.is_empty():
		var w_out_lb: float = float(lb_row.get("world_output", 0.0))
		var p_rk_lb: int = int(lb_row.get("player_rank", 0))
		var p_sh_lb: float = float(lb_row.get("player_share", 0.0))
		vb.add_child(UIComponents.make_section_header(vtheme, "世界主产国分布", ("本国第 %d 名 (%.1f%%)" % [p_rk_lb, p_sh_lb]) if p_rk_lb > 0 else "本国未产出"))
		var tops: Array = Array(lb_row.get("top_producers", []))
		var pie_cols := [Color("d6a444"), Color("4c8fd6"), Color("c95742"), Color("5ca367"), Color("9c72c7"), Color("556168")]
		var slices: Array = []
		var top_sum: float = 0.0
		for ti in range(tops.size()):
			var tp_d: Dictionary = tops[ti]
			var val_t: float = float(tp_d.get("output", 0.0))
			if val_t <= 0.0:
				continue
			top_sum += val_t
			slices.append({"label": sim.country_name(str(tp_d.get("cid", ""))), "value": val_t, "color": pie_cols[mini(ti, pie_cols.size() - 2)], "is_player": bool(tp_d.get("is_player", false))})
		if w_out_lb - top_sum > 0.1:
			slices.append({"label": "其余诸国", "value": w_out_lb - top_sum, "color": pie_cols[5], "is_player": false})
		vb.add_child(UIComponents.make_pie_chart(vtheme, slices, "全球总产 %s" % _fmt_qty(w_out_lb), 168.0))


func _fill_good_local_subtab(vb: VBoxContainer, gid: String, cur_p: float, base_p: float) -> void:
	var sim = main_ref.sim
	var prod_bids: Array[String] = []
	for bid_v in Data.BUILDINGS.keys():
		if (Data.BUILDINGS[bid_v].get("out", {}) as Dictionary).has(gid):
			prod_bids.append(str(bid_v))
	vb.add_child(UIComponents.make_section_header(vtheme, "国内主产州与本地均价", "通达 %d%%" % int(round(float(sim.mapi_score) * 100.0))))
	var states: Array = []
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != sim.player:
			continue
		var lv_sum: int = 0
		for pb in prod_bids:
			lv_sum += int(sim.buildings.get(str(rid_v), {}).get(pb, 0))
		if lv_sum > 0:
			states.append({"rid": str(rid_v), "lv": lv_sum})
	states.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.lv) > int(b.lv))
	if states.is_empty():
		vb.add_child(UIComponents.make_empty_state(vtheme, "market", "本国尚无该商品主产州", "可在『用途』页签启动生产透镜在合适州域建厂。"))
		return
	var mapi: float = clampf(float(sim.mapi_score), 0.35, 1.0)
	for i in range(mini(12, states.size())):
		var st: Dictionary = states[i]
		var rid: String = str(st.rid)
		var rname: String = str(sim.regions_meta.get(rid, {}).get("name", rid))
		var loc_p: float = lerpf(base_p * 0.88, cur_p, mapi)
		var btn := Button.new()
		btn.text = "%s  ·  Lv.%d  ·  本地价 £%.1f ▸" % [rname, int(st.lv), loc_p]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.theme_type_variation = "GhostButton"
		btn.add_theme_color_override("font_color", Vic3Theme.ENTITY_CYAN)
		btn.add_theme_font_size_override("font_size", 11)
		var cap_rid: String = rid
		btn.pressed.connect(func(): ui_root.open_state_panel(cap_rid, true))
		vb.add_child(btn)


func _fill_good_usage_subtab(vb: VBoxContainer, gid: String) -> void:
	var prod_bids: Array[String] = []
	var cons_bids: Array[String] = []
	for bid_v in Data.BUILDINGS.keys():
		var bid: String = str(bid_v)
		var bspec: Dictionary = Data.BUILDINGS[bid]
		if (bspec.get("out", {}) as Dictionary).has(gid):
			prod_bids.append(bid)
		if (bspec.get("input", {}) as Dictionary).has(gid):
			cons_bids.append(bid)
	if not prod_bids.is_empty():
		var primary_bid: String = prod_bids[0]
		var cta := Button.new()
		cta.text = "◎ 启动生产透镜扩建：%s" % str(Data.BUILDINGS[primary_bid].get("name", primary_bid))
		cta.theme_type_variation = "PrimaryButton"
		cta.custom_minimum_size = Vector2(0.0, 32.0)
		cta.pressed.connect(func():
			if ui_root.bottom_lens != null:
				ui_root.bottom_lens.arm_build_tool(primary_bid)
		)
		vb.add_child(cta)
	vb.add_child(UIComponents.make_section_header(vtheme, "上游产出建筑 (%d)" % prod_bids.size()))
	for pb in prod_bids:
		vb.add_child(UIComponents.make_flat_row(vtheme, str(Data.BUILDINGS[pb].get("name", pb)), "基础产出 %+.0f" % float(Data.BUILDINGS[pb].get("out", {}).get(gid, 0.0)), Vic3Theme.GREEN, false))
	vb.add_child(UIComponents.make_section_header(vtheme, "下游消耗产业 (%d)" % cons_bids.size()))
	for cb in cons_bids:
		vb.add_child(UIComponents.make_flat_row(vtheme, str(Data.BUILDINGS[cb].get("name", cb)), "基础投入 -%.0f" % float(Data.BUILDINGS[cb].get("input", {}).get(gid, 0.0)), Vic3Theme.AMBER, true))


func _fill_partners_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)

	var sum_hb := HBoxContainer.new()
	sum_hb.add_theme_constant_override("separation", 4)
	vb.add_child(sum_hb)
	sum_hb.add_child(UIComponents.make_badge("商约 %d" % sim.trade_pacts.size(), Vic3Theme.GREEN, false, 10))
	sum_hb.add_child(UIComponents.make_badge("口岸 %d" % sim.treaty_ports.size(), Vic3Theme.BRASS_BRIGHT, false, 10))
	sum_hb.add_child(UIComponents.make_badge("禁运 %d" % sim.embargoes.size(), Vic3Theme.RED, false, 10))
	sum_hb.add_child(UIComponents.make_badge("运力 %d/%d" % [int(round(float(sim.convoys_used))), int(round(float(sim.convoys)))], Vic3Theme.BLUE, false, 10))

	vb.add_child(UIComponents.make_section_header(vtheme, "双边贸易伙伴", "%d 国" % sim.trade_partners.size()))
	var partners: Array = sim.trade_partners if sim.trade_partners is Array else []
	if partners.is_empty():
		vb.add_child(UIComponents.make_empty_state(
			vtheme, "ship", "当前暂无主要海运贸易伙伴",
			"建造贸易中心或推进时间后将按供需自动建立跨海商路。",
			"前往建造贸易中心", func():
				ui_root.construction_panel.active_tab = "civic"
				ui_root.construction_panel.selected_bid = "trade_center"
				ui_root.construction_panel.open(true)
		))
		return

	for i in range(partners.size()):
		var tp: Dictionary = partners[i]
		var cid: String = str(tp.get("cid", ""))
		var p_gid: String = str(tp.get("good", "grain"))
		var g_nm: String = str(Data.GOODS.get(p_gid, {}).get("name", p_gid))
		var is_exp: bool = str(tp.get("dir", "export")) == "export"
		var led_p: Dictionary = sim.ai_ledgers.get(cid, {}) if sim.ai_ledgers is Dictionary else {}
		var net_p: float = float(tp.get("net_balance", float(led_p.get("exports_to", 0.0)) - float(led_p.get("imports_from", 0.0))))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(i % 2 == 1, cid in sim.trade_pacts or cid in sim.treaty_ports))
		TooltipBinder.bind_entity(card, ui_root.tooltip_overlay, "country", cid)
		vb.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 6)
		cv.add_child(top_hb)
		top_hb.add_child(UIComponents.make_flag_node(cid, sim.countries.get(cid, {}), Vector2(28.0, 18.0)))

		var nm := Label.new()
		nm.text = sim.country_name(cid)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		nm.add_theme_font_size_override("font_size", 12)
		top_hb.add_child(nm)

		var p_gtex: Texture2D = vtheme.good_texture(p_gid)
		if p_gtex != null:
			var gtr := TextureRect.new()
			gtr.texture = p_gtex
			gtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			gtr.custom_minimum_size = Vector2(18.0, 18.0)
			top_hb.add_child(gtr)

		var dir_l := Label.new()
		dir_l.text = "%s%s %.0f" % ["出→" if is_exp else "进←", g_nm, float(tp.get("volume", 0.0))]
		dir_l.add_theme_color_override("font_color", Vic3Theme.GREEN if is_exp else Vic3Theme.BLUE)
		dir_l.add_theme_font_size_override("font_size", 10)
		top_hb.add_child(dir_l)

		var bot_hb := HBoxContainer.new()
		bot_hb.add_theme_constant_override("separation", 4)
		cv.add_child(bot_hb)
		var net_l := Label.new()
		if net_p > 0.5:
			net_l.text = "顺差 %s" % Vic3Theme.money(net_p, true)
			net_l.add_theme_color_override("font_color", Vic3Theme.GREEN)
		elif net_p < -0.5:
			net_l.text = "逆差 %s" % Vic3Theme.money(net_p, true)
			net_l.add_theme_color_override("font_color", Vic3Theme.RED)
		else:
			net_l.text = "收支平衡 £0"
			net_l.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		net_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		net_l.add_theme_font_size_override("font_size", 10)
		bot_hb.add_child(net_l)

		var cap_c: String = cid
		for act_spec in [
			["treaty_port", "口岸", cid in sim.treaty_ports],
			["trade_pact", "商约", cid in sim.trade_pacts],
			["embargo", "禁运", cid in sim.embargoes],
		]:
			var aid: String = str(act_spec[0])
			var on_f: bool = bool(act_spec[2])
			var ab := Button.new()
			ab.text = ("✓" if on_f else "") + str(act_spec[1])
			ab.theme_type_variation = "CompactPillActive" if on_f else "CompactPillButton"
			ab.custom_minimum_size = Vector2(52.0, 22.0)
			ab.add_theme_font_size_override("font_size", 10)
			var cap_a: String = aid
			ab.pressed.connect(func():
				main_ref._dispatch_action("sign_treaty", [cap_c, cap_a])
				open(false)
			)
			bot_hb.add_child(ab)


func _fill_straits_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 5)
	sc.add_child(rvb)

	# ── Player Overseas Strait Routing & Toll-Bypass Strategy Bar ──
	var cur_mode: String = str(sim.strait_routing_mode) if sim.get("strait_routing_mode") != null else "auto"
	rvb.add_child(UIComponents.make_section_header(vtheme, "远洋商船海峡避税策略", "外付税 %s/周" % Vic3Theme.money(float(sim.strait_toll_paid))))
	var mode_card := PanelContainer.new()
	mode_card.add_theme_stylebox_override("panel", Vic3Theme.flat_box(Color(0.13, 0.15, 0.16, 0.94), Color("#565042"), 1, 4, 8, 6))
	rvb.add_child(mode_card)
	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 5)
	mode_card.add_child(mvb)
	var m_hb := HBoxContainer.new()
	m_hb.add_theme_constant_override("separation", 4)
	mvb.add_child(m_hb)
	for mid in ["auto", "direct", "avoid_heavy"]:
		var mspec: Dictionary = Data.STRAIT_ROUTING_MODES.get(mid, {})
		var mb := Button.new()
		mb.text = str(mspec.get("short", mid))
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0.0, 24.0)
		mb.theme_type_variation = "CompactPillActive" if cur_mode == mid else "CompactPillButton"
		mb.add_theme_font_size_override("font_size", 11)
		var cap_mid: String = mid
		mb.pressed.connect(func():
			main_ref._dispatch_action("set_strait_routing_mode", [cap_mid])
			open(false)
		)
		m_hb.add_child(mb)
	var mode_desc := Label.new()
	mode_desc.text = str(Data.STRAIT_ROUTING_MODES.get(cur_mode, {}).get("desc", ""))
	mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_desc.add_theme_font_size_override("font_size", 10)
	mode_desc.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
	mvb.add_child(mode_desc)
	var toll_stat := Label.new()
	toll_stat.text = "本周外国海峡过境费: -%s/周  ·  绕行额外运力: +%d 商船" % [Vic3Theme.money(float(sim.strait_toll_paid)), int(round(float(sim.strait_bypass_convoy_extra)))]
	toll_stat.add_theme_font_size_override("font_size", 10)
	toll_stat.add_theme_color_override("font_color", Vic3Theme.AMBER if float(sim.strait_toll_paid) > 10.0 else Vic3Theme.GREEN)
	mvb.add_child(toll_stat)

	rvb.add_child(UIComponents.make_section_header(vtheme, "世界咽喉海峡与替代绕行航道", "+%s/周" % Vic3Theme.money(float(sim.strait_income) + float(sim.canal_income))))
	var strait_by_id: Dictionary = {}
	if sim.strait_breakdown is Array:
		for sr_v in sim.strait_breakdown:
			if sr_v is Dictionary:
				strait_by_id[str(sr_v.get("id", ""))] = sr_v
	elif sim.strait_breakdown is Dictionary:
		strait_by_id = sim.strait_breakdown
	for st_spec in Data.STRAITS:
		var sid: String = str(st_spec.id)
		var st_info: Dictionary = strait_by_id.get(sid, {})
		var st_owned: bool = bool(st_info.get("controlled", st_info.get("owned", false)))
		var st_rev: float = float(st_info.get("income", st_info.get("revenue", 0.0)))
		var st_ctrl: String = str(st_info.get("owner", st_info.get("controller", st_spec.get("default_owner", ""))))
		var pol_id: String = str(st_info.get("policy", sim.strait_policies.get(sid, "standard_toll")))
		var pol_nm: String = str(Data.STRAIT_POLICIES.get(pol_id, {}).get("name", pol_id))
		var pass_pct: int = int(round(float(st_info.get("strait_pass_ratio", 1.0)) * 100.0))
		var divert_pct: int = int(round(float(st_info.get("bypass_divert_ratio", 0.0)) * 100.0))
		var bypass_nm: String = str(st_info.get("bypass_name", st_spec.get("bypass_name", "外海绕行")))
		var scard := PanelContainer.new()
		scard.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, st_owned))
		rvb.add_child(scard)
		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 2)
		scard.add_child(svb)
		var shb := HBoxContainer.new()
		shb.add_theme_constant_override("separation", 6)
		svb.add_child(shb)
		var snm := Label.new()
		snm.text = "%s（%s）" % [str(st_spec.get("short_name", st_spec.name)), pol_nm]
		snm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		snm.add_theme_font_size_override("font_size", 11)
		snm.add_theme_color_override("font_color", Vic3Theme.TEXT_TITLE)
		shb.add_child(snm)
		var sval := Label.new()
		sval.text = ("✓ +%s/周" % Vic3Theme.money(st_rev)) if st_owned else sim.country_name(st_ctrl)
		sval.add_theme_font_size_override("font_size", 11)
		sval.add_theme_color_override("font_color", Vic3Theme.GREEN if st_owned else Vic3Theme.TEXT_MUTED)
		shb.add_child(sval)
		var ssub := Label.new()
		ssub.text = "海峡直航 %d%% · 绕行分流 %d%%（替代：%s）" % [pass_pct, divert_pct, bypass_nm]
		ssub.add_theme_font_size_override("font_size", 10)
		ssub.add_theme_color_override("font_color", Vic3Theme.AMBER if divert_pct >= 30 else Vic3Theme.TEXT_MUTED)
		svb.add_child(ssub)

	rvb.add_child(UIComponents.make_section_header(vtheme, "洲际运河工程（开通后直连既定航道节点）"))
	var c_rows: Array = sim.canal_breakdown if sim.get("canal_breakdown") is Array else []
	if c_rows.is_empty():
		var suez_ok: bool = "build_suez" in sim.completed_decisions
		var pan_ok: bool = "build_panama" in sim.completed_decisions
		rvb.add_child(UIComponents.make_flat_row(vtheme, "苏伊士运河 / 巴拿马运河", "%s / %s" % ["已通航 ✓" if suez_ok else "未通", "已通航 ✓" if pan_ok else "未通"], Vic3Theme.GREEN if (suez_ok or pan_ok) else Vic3Theme.TEXT_MUTED, true))
	else:
		for cr_v in c_rows:
			if not (cr_v is Dictionary):
				continue
			var cr: Dictionary = cr_v
			var is_open: bool = bool(cr.get("open", false))
			var p_inc: float = float(cr.get("player_income", 0.0))
			var p_sh: float = float(cr.get("player_share", 0.0))
			var ows: Array = Array(cr.get("owners", []))
			var ow_names: Array[String] = []
			for ow_c in ows:
				ow_names.append(sim.country_name(str(ow_c)))
			var val_txt: String = "未贯通"
			if is_open:
				var sh_tag: String = "独占 100%" if p_sh >= 0.99 else ("两端分税 %.0f%%" % (p_sh * 100.0))
				val_txt = ("✓ +%s/周（%s）" % [Vic3Theme.money(p_inc), sh_tag]) if p_inc > 0.0 else ("已通 · %s 收税" % " / ".join(ow_names))
			rvb.add_child(UIComponents.make_flat_row(vtheme, str(cr.get("name", "")), val_txt, Vic3Theme.GREEN if p_inc > 0.0 else (Vic3Theme.AMBER if is_open else Vic3Theme.TEXT_MUTED), false))


func _fill_shortages_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	# Staple Food Security overview (grain, fish, livestock, fruit, groceries)
	vb.add_child(UIComponents.make_section_header(vtheme, "国民粮食与民生安全监测"))
	for fgid in ["grain", "fish", "livestock", "fruit", "groceries"]:
		if not Data.GOODS.has(fgid):
			continue
		var fg: Dictionary = sim.goods.get(fgid, {}) if sim.goods is Dictionary else {}
		var bp: float = float(Data.GOODS[fgid].get("base", 20.0))
		var cp: float = float(fg.get("price", bp))
		var diff: float = ((cp - bp) / maxf(bp, 1.0)) * 100.0
		var bal: float = float(fg.get("supply", 0.0)) - float(fg.get("demand", 0.0))
		var col_f: Color = Vic3Theme.RED if diff >= 25.0 else (Vic3Theme.GREEN if diff <= -10.0 else Vic3Theme.TEXT_TITLE)
		vb.add_child(UIComponents.make_flat_row(vtheme, str(Data.GOODS[fgid].get("name", fgid)), "£%.1f (%+.0f%%) · 平衡 %s" % [cp, diff, _fmt_qty(bal, true)], col_f, false, ui_root.tooltip_overlay, "tip:good:" + fgid))

	vb.add_child(UIComponents.make_section_header(vtheme, "国内缺料预警与快速扩产", "%d 项" % sim.shortage_warnings.size()))
	if sim.shortage_warnings.is_empty():
		vb.add_child(UIComponents.make_empty_state(vtheme, "laurel", "国内市场供应充足", "目前所有在耗原材料与消费品均无严重短缺停工风险。"))
	else:
		for sw in sim.shortage_warnings:
			var sgid: String = str(sw.get("good", sw.get("id", "")))
			var sname: String = str(sw.get("name", Data.GOODS.get(sgid, {}).get("name", sgid)))
			var sev_p: int = int(round(float(sw.get("severity", 0.0)) * 100.0))
			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, false))
			vb.add_child(row)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			row.add_child(hb)
			var tex: Texture2D = vtheme.good_texture(sgid)
			if tex != null:
				var tr := TextureRect.new()
				tr.texture = tex
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.custom_minimum_size = Vector2(22.0, 22.0)
				hb.add_child(tr)
			var lbl := Label.new()
			lbl.text = "%s · 供给缺口 -%d%%" % [sname, sev_p]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.add_theme_color_override("font_color", Vic3Theme.RED if sev_p >= 25 else Vic3Theme.AMBER)
			hb.add_child(lbl)
			var cap_sg: String = sgid
			var b := Button.new()
			b.text = "+ 扩产"
			b.theme_type_variation = "CompactPillButton"
			b.custom_minimum_size = Vector2(60.0, 24.0)
			b.pressed.connect(func(): main_ref._dispatch_action("open_macro_for_good", [cap_sg]))
			hb.add_child(b)

	vb.add_child(UIComponents.make_section_header(vtheme, "特许公司名牌溢价商品"))
	var pg_arr: Array = sim.active_prestige_goods() if sim.has_method("active_prestige_goods") else []
	if pg_arr.is_empty():
		var emp := Label.new()
		emp.text = "特许公司繁荣度达到 100 后可激活名牌商品出口溢价 (+12%)。"
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_color_override("font_color", Vic3Theme.TEXT_MUTED)
		emp.add_theme_font_size_override("font_size", 11)
		vb.add_child(emp)
	else:
		for pg in pg_arr:
			vb.add_child(UIComponents.make_flat_row(vtheme, "★ " + str(pg.get("name", "")), "+12% 出口溢价", Vic3Theme.GREEN, false))


func _fill_forex_tab(parent: VBoxContainer) -> void:
	var sim = main_ref.sim
	var total_fx: float = float(sim.total_forex_value()) if sim.has_method("total_forex_value") else 0.0
	var pz: Dictionary = sim.player_currency_zone() if sim.has_method("player_currency_zone") else {}
	var own_cur: String = str(sim.country_currency_code()) if sim.has_method("country_currency_code") else "USD"
	var my_zid: String = str(sim.country_zone_id()) if sim.has_method("country_zone_id") else ""
	var is_leader: bool = (not pz.is_empty()) and (str(pz.get("leader", "")) == sim.player)
	var in_foreign: bool = (not pz.is_empty()) and (not is_leader)

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	parent.add_child(split)

	var l_sc := UIComponents.make_smooth_scroll()
	l_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(l_sc)
	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 6)
	l_sc.add_child(lvb)

	var sc := UIComponents.make_smooth_scroll()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)

	# Currency Zone & Market Members
	var zcard := PanelContainer.new()
	zcard.add_theme_stylebox_override("panel", vtheme.card_style(true, is_leader))
	lvb.add_child(zcard)
	var zcv := VBoxContainer.new()
	zcv.add_theme_constant_override("separation", 4)
	zcard.add_child(zcv)

	var ztitle: String = str(pz.get("name", "独立主权货币")) if not pz.is_empty() else "独立主权货币"
	var z_mems: Array = Array(pz.get("members", []))
	zcv.add_child(UIComponents.make_flat_row(vtheme, "外汇总储备 / 本币代号", "%s · %s" % [Vic3Theme.money(total_fx), own_cur], Vic3Theme.BRASS_BRIGHT, false))
	zcv.add_child(UIComponents.make_flat_row(vtheme, "所属货币区 (%d国)" % maxi(1, z_mems.size()), ztitle + (" (+%s/周)" % Vic3Theme.money(float(sim.zone_seigniorage_income)) if is_leader and float(sim.zone_seigniorage_income) > 0.0 else ""), Vic3Theme.GREEN if is_leader else Vic3Theme.BLUE, true))

	lvb.add_child(UIComponents.make_section_header(vtheme, "本币及主要外币汇率走势", "1836年迄今"))
	var fx_hist_d: Dictionary = sim.forex_history if sim.get("forex_history") is Dictionary else {}
	var fx_series: Array = []
	var own_vals: Array = Array(fx_hist_d.get(own_cur, sim.currency_history if sim.currency_history is Array else [float(sim.currency_value)]))
	fx_series.append({"label": own_cur + "(本币)", "values": own_vals, "color": Vic3Theme.BRASS_BRIGHT, "primary": true})
	var ref_codes := ["GBP", "FRF", "USD", "THL", "TAEL"]
	var ref_cols := [Color("5da8e8"), Color("72c484"), Color("d47b5a"), Color("b48ad8")]
	var rc_i: int = 0
	for rc_v in ref_codes:
		if rc_v == own_cur or not fx_hist_d.has(rc_v):
			continue
		fx_series.append({"label": rc_v, "values": Array(fx_hist_d[rc_v]), "color": ref_cols[rc_i % ref_cols.size()], "primary": false})
		rc_i += 1
		if rc_i >= 3:
			break
	lvb.add_child(UIComponents.make_fx_chart(vtheme, fx_series, int(sim.week), 154.0))

	var z_btns := HBoxContainer.new()
	z_btns.add_theme_constant_override("separation", 4)
	zcv.add_child(z_btns)
	if not is_leader:
		var cb := Button.new()
		cb.text = "创立货币区 (25权·20影)"
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.theme_type_variation = "PrimaryButton"
		cb.custom_minimum_size = Vector2(0.0, 26.0)
		cb.pressed.connect(func():
			main_ref._dispatch_action("create_currency_zone", [])
			open(false)
		)
		z_btns.add_child(cb)
	if in_foreign:
		var lb := Button.new()
		lb.text = "退出货币区"
		lb.theme_type_variation = "DangerButton"
		lb.custom_minimum_size = Vector2(84.0, 26.0)
		lb.pressed.connect(func():
			main_ref._dispatch_action("leave_currency_zone", [])
			open(false)
		)
		z_btns.add_child(lb)

	var fx_hdr_hb := HBoxContainer.new()
	fx_hdr_hb.add_theme_constant_override("separation", 4)
	vb.add_child(fx_hdr_hb)
	for fopt in [["all", "全部币种"], ["held", "仅看持仓"]]:
		var fb := Button.new()
		fb.text = str(fopt[1])
		fb.theme_type_variation = "CompactPillActive" if forex_filter == str(fopt[0]) else "CompactPillButton"
		fb.custom_minimum_size = Vector2(72.0, 22.0)
		fb.add_theme_font_size_override("font_size", 10)
		var cap_ff: String = str(fopt[0])
		fb.pressed.connect(func():
			forex_filter = cap_ff
			open(false)
		)
		fx_hdr_hb.add_child(fb)

	var idx := 0
	for code_v in Data.WORLD_CURRENCY_ORDER:
		var code: String = str(code_v)
		var cspec: Dictionary = Data.WORLD_CURRENCIES.get(code, {})
		var is_own: bool = (code == own_cur)
		var rate: float = float(sim.forex_rates.get(code, 1.0)) if sim.forex_rates is Dictionary else 1.0
		var hold: float = float(sim.forex_reserves.get(code, 0.0)) if sim.forex_reserves is Dictionary else 0.0
		var flow: float = float(sim.forex_flows.get(code, 0.0)) if sim.forex_flows is Dictionary else 0.0
		if forex_filter == "held" and hold < 1.0:
			continue
		var issuer: String = str(cspec.get("issuer", ""))
		var gold_ok: bool = bool(cspec.get("gold_redeemable", false))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(idx % 2 == 1, is_own))
		vb.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		cv.add_child(rh)
		if issuer != "":
			rh.add_child(UIComponents.make_flag_node(issuer, sim.countries.get(issuer, {}), Vector2(24.0, 16.0)))
		var cname_l := Label.new()
		cname_l.text = "%s (%s %s)" % [str(cspec.get("name", code)), code, str(cspec.get("symbol", ""))]
		cname_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cname_l.add_theme_color_override("font_color", Vic3Theme.GREEN if is_own else Vic3Theme.TEXT_TITLE)
		cname_l.add_theme_font_size_override("font_size", 11)
		rh.add_child(cname_l)
		rh.add_child(UIComponents.make_badge("%.2f×" % rate, Vic3Theme.GREEN if rate >= 1.02 else (Vic3Theme.RED if rate < 0.96 else Vic3Theme.BRASS_BRIGHT), false, 10))

		var bh := HBoxContainer.new()
		bh.add_theme_constant_override("separation", 4)
		cv.add_child(bh)
		var h_lbl := Label.new()
		h_lbl.text = "本位通货（计入国库）" if is_own else ("持仓 %s · %s/周" % [Vic3Theme.money(hold), Vic3Theme.money(flow, true)])
		h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h_lbl.add_theme_color_override("font_color", Vic3Theme.GREEN if is_own else Vic3Theme.TEXT_MUTED)
		h_lbl.add_theme_font_size_override("font_size", 10)
		bh.add_child(h_lbl)

		if not is_own:
			var cap_code: String = code
			if float(sim.treasury) >= 25000.0:
				var b1 := Button.new()
				b1.text = "购汇£25K"
				b1.theme_type_variation = "CompactPillButton"
				b1.custom_minimum_size = Vector2(56.0, 22.0)
				b1.pressed.connect(func():
					main_ref._dispatch_action("buy_forex", [cap_code, 25000.0])
					open(false)
				)
				bh.add_child(b1)
			if hold >= 100.0:
				var b2 := Button.new()
				b2.text = "结汇"
				b2.theme_type_variation = "CompactPillButton"
				b2.custom_minimum_size = Vector2(42.0, 22.0)
				b2.pressed.connect(func():
					main_ref._dispatch_action("sell_forex", [cap_code, 25000.0])
					open(false)
				)
				bh.add_child(b2)
			if gold_ok and hold >= 100.0:
				var b3 := Button.new()
				b3.text = "兑金"
				b3.theme_type_variation = "CompactPillButton"
				b3.custom_minimum_size = Vector2(42.0, 22.0)
				b3.pressed.connect(func():
					main_ref._dispatch_action("redeem_forex_gold", [cap_code, 25000.0])
					open(false)
				)
				bh.add_child(b3)
		idx += 1

	if sim.currency_zones is Dictionary and not sim.currency_zones.is_empty():
		lvb.add_child(UIComponents.make_section_header(vtheme, "世界多国货币区"))
		for zid_v in sim.currency_zones.keys():
			var zid: String = str(zid_v)
			var z: Dictionary = sim.currency_zones[zid]
			var zm: Array = Array(z.get("members", []))
			if zm.is_empty():
				continue
			var is_mine: bool = (zid == my_zid)
			var zrow := PanelContainer.new()
			zrow.add_theme_stylebox_override("panel", Vic3Theme.flat_row_style(false, is_mine))
			lvb.add_child(zrow)
			var zhb := HBoxContainer.new()
			zhb.add_theme_constant_override("separation", 6)
			zrow.add_child(zhb)
			var ldr: String = str(z.get("leader", ""))
			if ldr != "":
				zhb.add_child(UIComponents.make_flag_node(ldr, sim.countries.get(ldr, {}), Vector2(24.0, 16.0)))
			var zl := Label.new()
			zl.text = "%s (%d国)" % [str(z.get("name", zid)), zm.size()]
			zl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			zl.add_theme_color_override("font_color", Vic3Theme.GREEN if is_mine else Vic3Theme.TEXT_TITLE)
			zl.add_theme_font_size_override("font_size", 11)
			zhb.add_child(zl)
			if not is_mine:
				var cap_z: String = zid
				var jb := Button.new()
				jb.text = "加入(15权)"
				jb.theme_type_variation = "CompactPillButton"
				jb.custom_minimum_size = Vector2(66.0, 22.0)
				jb.pressed.connect(func():
					main_ref._dispatch_action("join_currency_zone", [cap_z])
					open(false)
				)
				zhb.add_child(jb)

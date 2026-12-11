extends RefCounted
## Nested hover tooltip & lock-in concept encyclopedia for HUD, modals, tabs, and map states.

const Data = preload("res://scripts/game_data.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const UIPrimitives = preload("res://scripts/ui/primitives.gd")
const TabHelpers = preload("res://scripts/ui/tabs/tab_helpers.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")

# 与 V2 tooltip_overlay 保持一致：悬停到锁定的等待时间 +1 秒（0.65 → 1.65）
const LOCK_DELAY := 1.65
const GRACE_TIME := 0.38
const MAX_DEPTH := 4

var hover_key: String = ""
var hover_pos: Vector2 = Vector2.ZERO
var dwell: float = 0.0
var grace: float = 0.0
var shift_held: bool = false
var stack: Array = [] # Array of Dictionaries: { "key": String, "rect": Rect2, "links": Array, "close_rect": Rect2 }
var _anchor_rect: Rect2 = Rect2()
var _last_mouse: Vector2 = Vector2.ZERO

const CONCEPTS := {
	"concept:building_va": {
		"title": "建筑增加值",
		"subtitle": "实体产业产出",
		"accent": UITheme.BRASS_BRIGHT,
		"body": "全国工厂、矿井、农场与港口每周创造的净产值，汇总为国民生产总值。产品行情越好、开工越足，产值越高。",
		"rows": [
			{"label": "计算公式", "value": "(产出 - 投入) × 开工 × 通达 × 52", "color": UITheme.BRASS_BRIGHT, "link": ""},
			{"label": "提升途径", "value": "高附加值工业 · 升级工艺 · 筑铁路", "color": UITheme.GREEN, "link": ""},
		],
		"links": [
			{"id": "concept:mapi", "label": "市场通达率"},
			{"id": "concept:professions", "label": "15类职业雇佣"},
		],
	},
	"concept:subsistence": {
		"title": "自给农业产值",
		"subtitle": "农村自然经济",
		"accent": UITheme.GREEN,
		"body": "尚未进入现代工厂或商业农场雇佣岗位的自耕农通过自给农业维持基本生计并贡献基础粮食与手工产值，其单人增加值远低于现代工厂工人。",
		"rows": [
			{"label": "转型机制", "value": "工业化扩张将持续把自耕农吸纳为技工/工人", "color": UITheme.TEXT, "link": ""},
		],
		"links": [{"id": "concept:workforce", "label": "劳动力结构"}],
	},
	"concept:civic_va": {
		"title": "政务与公共服务产值",
		"subtitle": "行政与国防开支",
		"accent": UITheme.BLUE,
		"body": "官僚机构、大学与常备军港基地雇佣文员、学者与军人产生的公共部门增加值。虽然推动识字率与行政效率，但需依赖国家税收财政供养。",
		"rows": [{"label": "相关容量", "value": "官僚余量支撑税收与行政机构等级", "color": UITheme.TEXT, "link": ""}],
		"links": [{"id": "concept:tax_waste", "label": "官僚征税损耗"}],
	},
	"concept:trade_va": {
		"title": "国际贸易与航运",
		"subtitle": "全球市场结算",
		"accent": UITheme.BLUE,
		"body": "依托贸易中心、商船运力与条约口岸，在世界市场差价套利并征收进出口关税或发放补贴。名牌商品与跨洋运河可额外产生每周直接收益。",
		"rows": [{"label": "关键瓶颈", "value": "商船运力不足或遭禁运会大幅压缩对外贸易额", "color": UITheme.AMBER, "link": ""}],
		"links": [],
	},
	"concept:mapi": {
		"title": "本地市场通达率",
		"subtitle": "州域物流连通",
		"accent": UITheme.BLUE,
		"body": "反映州域与国家首都市场之间的商品物流效率。铁路、港口与科技提升全国基建通达比例；若铁路运力赤字，本地产值与物价会因运输阻塞而折损。",
		"rows": [],
		"links": [],
	},
	"concept:workforce": {
		"title": "劳动力与抚养人口",
		"subtitle": "人口劳参比",
		"accent": UITheme.BRIGHT,
		"body": "总人口划分为直接受雇赚取工资的「劳动力」与由家庭供养的「抚养人口」。女性参政/平权法律与劳工改革会逐步提高全国劳动力参与比例。",
		"rows": [],
		"links": [{"id": "concept:professions", "label": "15大职业体系"}, {"id": "concept:strata_sol", "label": "三阶层生活水平"}],
	},
	"concept:professions": {
		"title": "15 类职业阶层体系",
		"subtitle": "社会阶层与政治影响力",
		"accent": UITheme.BRASS_BRIGHT,
		"body": "每位居民归属于上层（资本家/贵族）、中层（官僚/学者/教士/军官/工程师/商人/农场主）、下层（工人/技工/文员/士兵/自耕农/奴隶）15 类职业之一，直接决定建筑聘用上限、纳税基数及八大利益集团势力比重。",
		"rows": [
			{"label": "上层精英", "value": "资本家 · 贵族（富庶而握有话语权）", "color": UITheme.BRASS_BRIGHT, "link": ""},
			{"label": "中产专业", "value": "工程师 · 学者 · 官僚 · 教士 · 商人 · 军官 · 农场主", "color": UITheme.BLUE, "link": ""},
			{"label": "基层劳工", "value": "技工 · 工人 · 文员 · 士兵 · 自耕农 · 奴隶", "color": UITheme.TEXT, "link": ""},
		],
		"links": [{"id": "concept:qualifications", "label": "资质转换效率"}, {"id": "concept:strata_sol", "label": "三阶层生活水平"}],
	},
	"concept:qualifications": {
		"title": "职业资质",
		"subtitle": "人才晋升",
		"accent": UITheme.BLUE,
		"body": "高识字率与教育机构驱动低阶层居民晋升为工程师、学者、官僚与技术工人。当平均资质不足时，高级工厂与兵营将面临长期招工不满的瓶颈。",
		"rows": [],
		"links": [{"id": "concept:professions", "label": "15类职业"}],
	},
	"concept:strata_sol": {
		"title": "上/中/下三阶层生活水平",
		"subtitle": "民生福祉指数",
		"accent": UITheme.GREEN,
		"body": "分别衡量下层劳动群众、中产专才与上层有产者的消费篮子满足度。若实际生活水平跌破由识字率拉高的「预期生活水平」，民众将快速转化为激进派。",
		"rows": [],
		"links": [{"id": "concept:radicals", "label": "激进派与效忠派"}],
	},
	"concept:radicals": {
		"title": "激进派与效忠派",
		"subtitle": "社会稳定阀门",
		"accent": UITheme.RED,
		"body": "民生改善或减税带来效忠派（压低动荡、取悦执政集团）；生活水平下滑、高税重负、饥荒或内阁被逐则会催生激进派，削弱税率征缴并酝酿革命运动。",
		"rows": [],
		"links": [{"id": "concept:strata_sol", "label": "三阶层生活水平"}],
	},
	"concept:credit": {
		"title": "国库储备、信用上限与破产",
		"subtitle": "财政授信",
		"accent": UITheme.AMBER,
		"body": "国库赤字时将向国内资本池借款并每周支付利息；当累计债务突破以建筑现金储蓄与年化 GDP 核定的信用上限，国家将触发破产危机（产效 -25% 并激化动荡）。",
		"rows": [],
		"links": [{"id": "concept:tax_waste", "label": "官僚征税损耗"}],
	},
	"concept:tax_waste": {
		"title": "官僚征税损耗",
		"subtitle": "行政容量缺口",
		"accent": UITheme.RED,
		"body": "当机构等级与人口扩张导致的官僚维护费超过全国政府机关供给能力时，全国财政征税能力按缺口比例惨遭流失。增建政府行政署或研发行政科技可立即消弭损耗。",
		"rows": [],
		"links": [],
	},
	"concept:time_flow": {
		"title": "时间流速与暂停分离原则",
		"subtitle": "执政时钟操作",
		"accent": UITheme.BRASS_BRIGHT,
		"body": "1× ~ 5× 预设仅调节自动演算时的推演速率（支持数字键 1-5 切换）；在暂停状态下点击或按键调速绝不会擅自解除暂停，确保开局与战时部署拥有充分思考窗口。",
		"rows": [],
		"links": [],
	},
}


func clear() -> void:
	hover_key = ""
	dwell = 0.0
	grace = 0.0
	stack.clear()
	_anchor_rect = Rect2()


func has_locked() -> bool:
	return not stack.is_empty()


func lock_current(main = null) -> void:
	if hover_key == "":
		return
	if stack.is_empty():
		var data := _resolve_data(hover_key, main)
		if not data.is_empty():
			stack = [{"key": hover_key, "rect": Rect2(), "links": [], "close_rect": Rect2()}]
			dwell = LOCK_DELAY
			grace = 0.0


func needs_redraw() -> bool:
	return hover_key != "" or not stack.is_empty()


func step(delta: float, main) -> bool:
	var box_active: bool = false
	if main != null:
		box_active = bool(main.get("_box_selecting")) or bool(main.get("_awaiting_deploy_target"))
	if main.dragging or box_active:
		if hover_key != "" or not stack.is_empty():
			clear()
			return true
		return false

	var pt: Vector2 = main.get_local_mouse_position()
	if main.get("prim") != null and main.prim.hover_pos.x > -9000.0 and main.prim.hover_pos.y > -9000.0:
		pt = main.prim.hover_pos
	_last_mouse = pt
	var prev_dwell := dwell
	var changed := false

	# 与 draw() 相同的失效条目清理：实体（如已合并/恢复的区域）消失后，
	# 残留条目的旧矩形仍会被下面的 in_card 命中测试与点击处理当作活卡吞点击。
	var dead: Array = []
	for d_i in range(stack.size()):
		if _resolve_data(str(stack[d_i].key), main).is_empty():
			dead.append(d_i)
	for k_i in range(dead.size() - 1, -1, -1):
		stack.remove_at(dead[k_i])

	# Check whether pointer is inside any already-locked card stack (topmost first)
	var in_card_idx := -1
	for i in range(stack.size() - 1, -1, -1):
		var c: Dictionary = stack[i]
		if (c.rect as Rect2).grow(6.0).has_point(pt):
			in_card_idx = i
			break

	if in_card_idx >= 0:
		grace = 0.0
		var card_info: Dictionary = stack[in_card_idx]
		var link_hit := ""
		for lk in card_info.get("links", []):
			if (lk.rect as Rect2).has_point(pt):
				link_hit = str(lk.id)
				break
		if link_hit != "" and stack.size() < MAX_DEPTH:
			var already_next := in_card_idx + 1 < stack.size() and str(stack[in_card_idx + 1].key) == link_hit
			if not already_next:
				stack = stack.slice(0, in_card_idx + 1)
				stack.append({"key": link_hit, "rect": Rect2(), "links": [], "close_rect": Rect2()})
				changed = true
		return changed

	# Detect currently hovered target under cursor
	var probe := _probe_target(pt, main)
	var target_key := str(probe.get("key", ""))
	var target_rect: Rect2 = probe.get("rect", Rect2())

	if not stack.is_empty():
		var root_key := str(stack[0].key)
		if target_key == root_key and _anchor_rect.grow(4.0).has_point(pt):
			grace = 0.0
			return false
		# Pointer left all locked cards & anchor rect -> apply short bridge grace, then close unless holding Shift
		if not shift_held:
			grace += delta
			if grace >= GRACE_TIME:
				stack.clear()
				hover_key = target_key
				_anchor_rect = target_rect
				hover_pos = pt
				dwell = 0.0
				changed = true
				return changed
		if target_key != "" and target_key != hover_key:
			hover_key = target_key
			_anchor_rect = target_rect
			hover_pos = pt
			dwell = 0.0
			changed = true
		return changed

	# Unlocked transient preview
	if target_key != hover_key:
		hover_key = target_key
		_anchor_rect = target_rect
		hover_pos = pt
		dwell = 0.0
		return true

	if hover_key != "":
		hover_pos = pt
		dwell = minf(LOCK_DELAY, dwell + delta)
		if (shift_held and dwell >= 0.02) or dwell >= LOCK_DELAY:
			stack = [{"key": hover_key, "rect": Rect2(), "links": [], "close_rect": Rect2()}]
			grace = 0.0
			return true
		if int(floor(prev_dwell * 24.0)) != int(floor(dwell * 24.0)):
			return true
	return false


func handle_click(pt: Vector2, main) -> bool:
	for i in range(stack.size() - 1, -1, -1):
		var c: Dictionary = stack[i]
		if (c.close_rect as Rect2).has_point(pt):
			stack = stack.slice(0, i)
			if stack.is_empty():
				dwell = 0.0
			return true
		if (c.rect as Rect2).has_point(pt):
			for lk in c.get("links", []):
				if (lk.rect as Rect2).has_point(pt):
					if stack.size() < MAX_DEPTH:
						stack = stack.slice(0, i + 1)
						stack.append({"key": str(lk.id), "rect": Rect2(), "links": [], "close_rect": Rect2()})
					return true
			# 点击卡片空白处：关闭卡片并把点击放行给下面的地图/UI——
			# “点我正在阅读的区域”应选中该区域，而不是被卡片无声吞掉。
			stack.clear()
			dwell = 0.0
			return false
	if not stack.is_empty() and not _anchor_rect.has_point(pt):
		# Dismiss locked stack if clicking elsewhere, while letting the underlying button click execute
		stack.clear()
		dwell = 0.0
	return false


func _probe_target(pt: Vector2, main) -> Dictionary:
	var vsz: Vector2 = main.size if (main != null and main.size.x > 0.0) else Vector2(1600.0, 1000.0)
	var in_drawer_table: bool = (main != null and str(main.modal) == "" and str(main.tab) != "overview" and TabHelpers.drawer_rect(vsz).has_point(pt))
	var in_detail_modal: bool = (main != null and str(main.modal) in ["country_overview", "state_overview", "play_goals"])
	var is_tech_tree: bool = (main != null and str(main.tab) == "technology" and str(main.progress_view) == "tech")
	for i in range(main.buttons.size() - 1, -1, -1):
		var b: Dictionary = main.buttons[i]
		if (b.rect as Rect2).has_point(pt):
			var tip_str := str(b.get("tip", ""))
			if tip_str != "":
				if in_drawer_table:
					if is_tech_tree and tip_str.begins_with("tip:tech:"):
						return {"key": tip_str, "rect": b.rect}
					return {}
				if in_detail_modal:
					return {}
				return {"key": tip_str, "rect": b.rect}
			return {}
	if main.modal == "" and main._map_surface(pt) and main.atlas != null and main.atlas.hover_id != "":
		var rid := str(main.atlas.hover_id)
		return {"key": "tip:region:" + rid, "rect": Rect2(pt - Vector2(18.0, 18.0), Vector2(36.0, 36.0))}
	return {}


func draw(main, prim: UIPrimitives, theme: UITheme, view: Vector2) -> void:
	var box_active: bool = false
	if main != null:
		box_active = bool(main.get("_box_selecting")) or bool(main.get("_awaiting_deploy_target"))
	if main.dragging or box_active:
		return
	if stack.is_empty():
		if hover_key == "":
			return
		var data := _resolve_data(hover_key, main)
		if data.is_empty():
			return
		var card_rect := _place_root_rect(data, theme, hover_pos, view)
		var ring_ratio := clampf((dwell - 0.08) / maxf(0.05, LOCK_DELAY - 0.08), 0.0, 1.0)
		_draw_card(prim, theme, data, card_rect, false, ring_ratio)
		return

	var prev_rect := Rect2()
	# 先剔除无法解析的条目（如地区被合并/恢复后的锁定提示）：残留条目会带着
	# 上一帧的矩形继续吞掉该区域的点击（step 的 in_card 与 handle_click 都认它）。
	var dead: Array = []
	for d in range(stack.size()):
		if _resolve_data(str(stack[d].key), main).is_empty():
			dead.append(d)
	for k in range(dead.size() - 1, -1, -1):
		stack.remove_at(dead[k])
	for d in range(stack.size()):
		var entry: Dictionary = stack[d]
		var data := _resolve_data(str(entry.key), main)
		if data.is_empty():
			continue
		var crect: Rect2
		if d == 0:
			var base_pt := hover_pos
			if _anchor_rect.size.x > 0.0:
				base_pt = Vector2(_anchor_rect.position.x, _anchor_rect.end.y) if _anchor_rect.end.y < 110.0 else _anchor_rect.end
			crect = _place_root_rect(data, theme, base_pt, view)
		else:
			crect = _place_child_rect(data, theme, prev_rect, view)
		var res := _draw_card(prim, theme, data, crect, true, 1.0)
		stack[d]["rect"] = crect
		stack[d]["links"] = res.links
		stack[d]["close_rect"] = res.close_rect
		prev_rect = crect


func _measure_card(data: Dictionary, theme: UITheme, locked: bool) -> Vector2:
	var has_chart: bool = not data.get("chart", {}).is_empty()
	var has_tech_art: bool = str(data.get("tech_id", "")) != ""
	var max_w: float = 460.0 if has_chart else (448.0 if has_tech_art else (430.0 if not data.get("rows", []).is_empty() or data.get("body", "") != "" else 340.0))
	var art_pad: float = 54.0 if has_tech_art else 0.0
	var title_w := theme.measure(str(data.get("title", "")), 13, "display") + art_pad + (52.0 if locked else 40.0)
	var cw := clampf(maxf(380.0 if has_tech_art else 250.0, title_w), 250.0, max_w)
	if str(data.get("body", "")) == "" and data.get("rows", []).is_empty() and data.get("links", []).is_empty() and not has_chart and not has_tech_art:
		var line_w := theme.measure(str(data.get("title", "")), 12, "body") + 32.0
		return Vector2(clampf(line_w, 160.0, 480.0), 34.0)

	var h := 56.0 if has_tech_art else 44.0 # header band
	var body := str(data.get("body", ""))
	if body != "":
		var lines := theme.wrap(body, cw - 24.0, 11)
		h += float(mini(lines.size(), 6)) * 15.5 + 8.0
	var rows: Array = data.get("rows", [])
	if not rows.is_empty():
		h += 6.0 + float(mini(rows.size(), 8)) * 19.0
	# 图表区：标题 + 折线 + 上下界标注，共 96px（须与 _draw_card 的 y 推进一致）。
	if has_chart:
		h += 96.0
	var links: Array = data.get("links", [])
	if not links.is_empty():
		h += 28.0
	h += 20.0 # footer lock/dismiss hint
	return Vector2(cw, clampf(h, 64.0, 520.0))


func _place_root_rect(data: Dictionary, theme: UITheme, anchor: Vector2, view: Vector2) -> Rect2:
	var sz := _measure_card(data, theme, not stack.is_empty())
	var x := anchor.x + 16.0
	var y := anchor.y + 18.0
	if anchor.y < 110.0 and 78.0 + sz.y <= view.y - 8.0:
		# HUD top-bar tooltips anchor cleanly below the top bar so they never overlap the country nameplate
		x = clampf(anchor.x, 8.0, maxf(8.0, view.x - sz.x - 8.0))
		y = maxf(78.0, anchor.y + 8.0)
	else:
		if x + sz.x > view.x - 8.0:
			x = anchor.x - sz.x - 14.0
		if y + sz.y > view.y - 8.0:
			y = anchor.y - sz.y - 14.0
		x = clampf(x, 8.0, maxf(8.0, view.x - sz.x - 8.0))
		y = clampf(y, 8.0, maxf(8.0, view.y - sz.y - 8.0))
	return Rect2(Vector2(x, y), sz)


func _place_child_rect(data: Dictionary, theme: UITheme, parent: Rect2, view: Vector2) -> Rect2:
	var sz := _measure_card(data, theme, true)
	var x := parent.end.x + 8.0
	var overlapped := false
	if x + sz.x > view.x - 8.0:
		x = parent.position.x - sz.x - 8.0
	if x < 8.0:
		overlapped = true
		x = clampf(parent.position.x + 22.0, 8.0, maxf(8.0, view.x - sz.x - 8.0))
	var min_y := 74.0 if parent.position.y >= 70.0 else 8.0
	var raw_y := parent.position.y + (36.0 if overlapped else 12.0)
	var y := clampf(raw_y, min_y, maxf(min_y, view.y - sz.y - 8.0))
	return Rect2(Vector2(x, y), sz)


func _draw_card(prim: UIPrimitives, theme: UITheme, data: Dictionary, rect: Rect2, locked: bool, ring_ratio: float) -> Dictionary:
	var links_out: Array = []
	var close_rect := Rect2()
	var host := prim.host
	var accent: Color = data.get("accent", UITheme.BRASS)

	# Drop shadow + dark imperial vellum card
	host.draw_rect(Rect2(rect.position + Vector2(3.0, 5.0), rect.size), Color(0.01, 0.015, 0.02, 0.72))
	if not prim.draw_nine_patch(rect.grow(1.0), "panel_frame_dark", 14.0, 14.0, Color(0.98, 0.96, 0.90, 0.99), true):
		host.draw_rect(rect, Color(0.085, 0.11, 0.118, 0.97))
		host.draw_rect(rect, accent, false, 1.3)
	host.draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 3.0, 3.0, rect.size.y - 6.0), accent)

	# Compact single-line tooltip fast path
	if str(data.get("body", "")) == "" and data.get("rows", []).is_empty() and data.get("links", []).is_empty() and data.get("chart", {}).is_empty():
		prim.center_text(str(data.get("title", "")), rect, 12, UITheme.BRIGHT)
		return {"links": links_out, "close_rect": close_rect}

	# Header band
	var tech_art_id: String = str(data.get("tech_id", ""))
	var hdr_h := 46.0 if tech_art_id != "" else 34.0
	host.draw_rect(Rect2(rect.position.x + 5.0, rect.position.y + 3.0, rect.size.x - 8.0, hdr_h), Color(0.14, 0.175, 0.185, 0.95))
	var title_x := 12.0
	if tech_art_id != "":
		theme.draw_tech_illustration(host, tech_art_id, Rect2(rect.position + Vector2(10.0, 7.0), Vector2(48.0, 36.0)), false, accent)
		title_x = 66.0
	prim.text(theme.ellipsis(str(data.get("title", "")), rect.size.x - title_x - 38.0, 13, "display"), rect.position + Vector2(title_x, 21.0 if tech_art_id != "" else 19.0), 13, UITheme.BRIGHT, "display", true)
	prim.text(theme.ellipsis(str(data.get("subtitle", "")), rect.size.x - title_x - 38.0, 9 if tech_art_id == "" else 10, "body"), rect.position + Vector2(title_x, 37.0 if tech_art_id != "" else 32.0), 9 if tech_art_id == "" else 10, accent)

	# Radial dwell lock ring OR close button when locked
	var ring_c := Vector2(rect.end.x - 16.0, rect.position.y + 18.0)
	if locked:
		close_rect = Rect2(ring_c - Vector2(9.0, 9.0), Vector2(18.0, 18.0))
		host.draw_circle(ring_c, 8.0, Color(0.22, 0.18, 0.10, 0.95))
		host.draw_arc(ring_c, 8.0, 0.0, TAU, 16, UITheme.BRASS_BRIGHT, 1.3, true)
		host.draw_line(ring_c + Vector2(-3.0, -3.0), ring_c + Vector2(3.0, 3.0), UITheme.BRIGHT, 1.4, true)
		host.draw_line(ring_c + Vector2(3.0, -3.0), ring_c + Vector2(-3.0, 3.0), UITheme.BRIGHT, 1.4, true)
	else:
		host.draw_arc(ring_c, 7.0, 0.0, TAU, 16, Color(UITheme.LINE.r, UITheme.LINE.g, UITheme.LINE.b, 0.5), 1.4, true)
		if ring_ratio > 0.02:
			host.draw_arc(ring_c, 7.0, -PI * 0.5, -PI * 0.5 + TAU * ring_ratio, 20, UITheme.BRASS_BRIGHT, 2.0, true)

	var y := rect.position.y + (61.0 if tech_art_id != "" else 49.0)
	var body := str(data.get("body", ""))
	if body != "":
		var lines := theme.wrap(body, rect.size.x - 24.0, 11)
		for bi in range(mini(lines.size(), 6)):
			prim.text(lines[bi], Vector2(rect.position.x + 12.0, y), 11, UITheme.TEXT)
			y += 15.5
		y += 4.0

	var rows: Array = data.get("rows", [])
	for ri in range(mini(rows.size(), 8)):
		var row: Dictionary = rows[ri]
		var rrect := Rect2(rect.position.x + 10.0, y - 11.0, rect.size.x - 20.0, 17.0)
		var lkey := str(row.get("link", ""))
		var lbl := str(row.get("label", ""))
		var val := str(row.get("value", ""))
		var vcol: Color = row.get("color", UITheme.BRIGHT)
		if lkey != "":
			var hov_l := rrect.has_point(_last_mouse) and locked
			host.draw_rect(rrect, Color(UITheme.BRASS.r, UITheme.BRASS.g, UITheme.BRASS.b, 0.16 if hov_l else 0.06))
			links_out.append({"id": lkey, "rect": rrect})
		var vw := theme.measure(val, 10, "numbers")
		var draw_vw := minf(vw, rect.size.x * 0.56)
		prim.text(theme.ellipsis(lbl, rect.size.x - draw_vw - 32.0, 10, "body"), Vector2(rect.position.x + 12.0, y + 1.0), 10, UITheme.BRASS_BRIGHT if lkey != "" else UITheme.MUTED)
		if lkey != "":
			var lw := minf(theme.measure(lbl, 10, "body"), rect.size.x - draw_vw - 32.0)
			host.draw_line(Vector2(rect.position.x + 12.0, y + 3.0), Vector2(rect.position.x + 12.0 + lw, y + 3.0), UITheme.BRASS, 1.0)
		prim.text(theme.ellipsis(val, rect.size.x * 0.56, 10, "numbers"), Vector2(rect.end.x - draw_vw - 12.0, y + 1.0), 10, vcol, "numbers")
		y += 19.0

	# 可选的历史折线图（例如 GDP 近 52 周走势）。总计推进 96px，与 _measure_card 一致。
	var chart: Dictionary = data.get("chart", {})
	if not chart.is_empty():
		y += 6.0
		_draw_sparkline(prim, theme, chart, Rect2(rect.position.x + 12.0, y - 2.0, rect.size.x - 24.0, 82.0))
		y += 90.0

	var links: Array = data.get("links", [])
	if not links.is_empty():
		y += 2.0
		var lx := rect.position.x + 12.0
		for lk in links:
			var ltext := "[%s]" % str(lk.label)
			var tw := theme.measure(ltext, 10, "body") + 10.0
			if lx + tw > rect.end.x - 10.0:
				break
			var pill := Rect2(lx, y - 10.0, tw, 17.0)
			var hov_p := pill.has_point(_last_mouse) and locked
			host.draw_rect(pill, Color(0.18, 0.16, 0.11, 0.92 if hov_p else 0.72))
			host.draw_rect(pill, UITheme.BRASS_BRIGHT if hov_p else UITheme.BRASS, false, 1.0)
			prim.center_text(ltext, pill, 10, UITheme.BRASS_BRIGHT)
			links_out.append({"id": str(lk.id), "rect": pill})
			lx += tw + 6.0
		y += 16.0

	var custom_footer := str(data.get("footer", ""))
	var footer := "已锁定 · 悬停词条展开 · 移出或按 Esc 关闭" if locked else (custom_footer if custom_footer != "" else "按 Shift 锁定以浏览嵌套百科")
	prim.text(theme.ellipsis(footer, rect.size.x - 20.0, 9, "body"), Vector2(rect.position.x + 12.0, rect.end.y - 6.0), 9, UITheme.BRASS if locked else (UITheme.BRASS_BRIGHT if custom_footer != "" else UITheme.MUTED))
	return {"links": links_out, "close_rect": close_rect}


# 通用迷你折线图：供 tip:gdp 等历史序列使用。values 为按时间升序的数值数组。
static func _draw_sparkline(prim: UIPrimitives, theme: UITheme, chart: Dictionary, area: Rect2) -> void:
	var host := prim.host
	var values: Array = chart.get("values", [])
	var col: Color = chart.get("accent", UITheme.BRASS_BRIGHT)
	host.draw_rect(area, Color(0.045, 0.072, 0.080, 0.88))
	host.draw_rect(area, Color(col.r, col.g, col.b, 0.32), false, 1.0)
	prim.text(theme.ellipsis(str(chart.get("title", "历史走势")), area.size.x - 12.0, 9, "body"), area.position + Vector2(7.0, 12.0), 9, UITheme.MUTED)
	var plot := Rect2(area.position + Vector2(7.0, 18.0), Vector2(area.size.x - 14.0, area.size.y - 26.0))
	host.draw_line(Vector2(plot.position.x, plot.position.y + plot.size.y * 0.5), Vector2(plot.end.x, plot.position.y + plot.size.y * 0.5), Color(1.0, 1.0, 1.0, 0.06), 1.0)
	if values.size() < 2:
		prim.center_text("推进数周后将生成历史走势曲线", plot, 10, UITheme.MUTED)
		return
	var min_v: float = float(values[0])
	var max_v: float = float(values[0])
	for v in values:
		var fv: float = float(v)
		if is_finite(fv):
			min_v = minf(min_v, fv)
			max_v = maxf(max_v, fv)
	var span: float = maxf(max_v - min_v, maxf(max_v * 0.08, 1.0))
	var pts := PackedVector2Array()
	for i in range(values.size()):
		var t: float = float(i) / float(maxi(1, values.size() - 1))
		var norm: float = clampf((float(values[i]) - min_v) / span, 0.0, 1.0)
		pts.append(Vector2(plot.position.x + t * plot.size.x, plot.position.y + plot.size.y - 3.0 - norm * (plot.size.y - 6.0)))
	host.draw_polyline(pts, col, 2.0, true)
	host.draw_circle(pts[pts.size() - 1], 2.6, UITheme.BRIGHT)
	prim.text(UITheme.money(max_v), plot.position + Vector2(2.0, 9.0), 9, UITheme.MUTED, "numbers")
	prim.text(UITheme.money(min_v), Vector2(plot.position.x + 2.0, plot.end.y - 2.0), 9, UITheme.MUTED, "numbers")
	var chg: float = (float(values[values.size() - 1]) - float(values[0])) / maxf(absf(float(values[0])), 1.0) * 100.0
	prim.text("%d 周 · %+.1f%%" % [values.size(), chg], Vector2(plot.end.x - 96.0, plot.position.y + 9.0), 9, UITheme.GREEN if chg >= 0.0 else UITheme.RED, "numbers")


func _resolve_data(tip_key: String, main) -> Dictionary:
	if tip_key == "":
		return {}
	if CONCEPTS.has(tip_key):
		return CONCEPTS[tip_key]
	if tip_key.begins_with("tip:") and main != null and main.sim != null:
		return _build_dynamic_tip(tip_key, main)
	return {"title": tip_key, "subtitle": "", "body": "", "rows": [], "links": []}


func _build_dynamic_tip(tip_key: String, main) -> Dictionary:
	var sim = main.sim
	if tip_key.begins_with("tip:region:"):
		var rid := tip_key.substr("tip:region:".length())
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		if rmeta.is_empty() and main.atlas != null:
			rmeta = main.atlas.find_region(rid)
		if rmeta.is_empty():
			return {}
		var oid := str(sim.owners.get(rid, rmeta.get("owner", "")))
		var oname: String = sim.country_name(oid)
		var rp: Dictionary = sim.region_pops.get(rid, {})
		var rgdp := float(sim.region_gdp_value(rid))
		var rva := float(sim.region_va.get(rid, 0.0))
		var cul_src = rp.get("cultures", [])
		if cul_src == null or (cul_src is Array and (cul_src as Array).is_empty()) or (cul_src is Dictionary and (cul_src as Dictionary).is_empty()):
			cul_src = rmeta.get("cultures", [])
		var rel_src = rp.get("religions", [])
		if rel_src == null or (rel_src is Array and (rel_src as Array).is_empty()) or (rel_src is Dictionary and (rel_src as Dictionary).is_empty()):
			rel_src = rmeta.get("religions", [])
		var top_cul := _top_share_name(cul_src, true)
		var top_rel := _top_share_name(rel_src, false)
		var c_lit: float = float(sim.countries.get(oid, {}).get("literacy", 12.0 if sim.is_decentralized(oid) else 25.0))
		var reg_lit_pct: float = float(rp.get("lit", c_lit)) if rp.has("lit") else (float(sim.literacy) if oid == sim.player else c_lit)
		if reg_lit_pct <= 1.01 and reg_lit_pct > 0.0:
			reg_lit_pct *= 100.0
		var reg_sol: float = sim.region_sol_value(rid) if sim.has_method("region_sol_value") else float(rp.get("sol", sim.countries.get(oid, {}).get("sol", sim.sol)))
		var is_isolated: bool = (oid == sim.player) and sim.has_method("is_region_isolated") and sim.is_region_isolated(rid)
		var mig_info: Dictionary = sim.region_migration_info(rid)
		var pillar: Dictionary = sim.region_pillar_industry(rid)
		var mig_score := int(round(float(mig_info.get("score", 0.0))))
		var reg_decs: Array = sim.region_decrees.get(rid, [])
		var dec_names: Array[String] = []
		for d_id in reg_decs:
			dec_names.append(str(Data.DECREES.get(str(d_id), {}).get("name", str(d_id))))
		var reg_dev := int(round(float(sim.region_devastation.get(rid, 0.0))))
		var home_str: String = sim.region_homelands_text(rid, 3) if sim.has_method("region_homelands_text") else "-"
		var mapi_val_txt: String = "0% (孤立地块 · 未连接市场中心)" if is_isolated else ("%d%% · 引力 %+d" % [int(round(float(sim.market_access.get(rid, 1.0)) * 100.0)), mig_score])
		var mapi_val_col: Color = UITheme.RED if is_isolated else (UITheme.GREEN if mig_score >= 25 else UITheme.BLUE)
		var reg_rows: Array = [
			{"label": "州域人口 / 识字率", "value": "%.2fM / %d%%" % [float(rp.get("pop_m", rmeta.get("population", 0.0))), int(round(reg_lit_pct))], "color": UITheme.BRIGHT, "link": "concept:professions"},
			{"label": "地方年化产值 GDP", "value": "%s (周 +%s)" % [UITheme.money(rgdp), UITheme.money(rva)], "color": UITheme.BRASS_BRIGHT, "link": "concept:building_va"},
			{"label": "生活水平 (SoL)", "value": "%.1f" % reg_sol, "color": UITheme.GREEN if reg_sol >= 12.0 else (UITheme.BRASS_BRIGHT if reg_sol >= 8.0 else UITheme.AMBER), "link": "concept:strata_sol"},
			{"label": "主导支柱产业", "value": str(pillar.get("name", "农牧业")), "color": pillar.get("color", UITheme.BRASS_BRIGHT), "link": ""},
			{"label": "市场通达率 / 引力", "value": mapi_val_txt, "color": mapi_val_col, "link": "concept:mapi"},
			{"label": "主体文化 / 信仰", "value": "%s · %s" % [top_cul, top_rel], "color": UITheme.TEXT, "link": ""},
			{"label": "地块文化本土 (Homeland)", "value": "★ " + home_str, "color": UITheme.BRASS_BRIGHT, "link": ""},
		]
		if bool(rmeta.get("is_treaty_port", false)):
			var tp_host_c: String = str(rmeta.get("treaty_port_host", ""))
			var tp_host_nm: String = sim.country_name(tp_host_c) if tp_host_c != "" else "邻近市场"
			reg_rows.append({"label": "条约港飞地", "value": "⚓ 穿透 %s 关税壁垒 · 免税通商口岸" % tp_host_nm, "color": UITheme.BRASS_BRIGHT, "link": ""})
		if not dec_names.is_empty():
			reg_rows.append({"label": "生效州域政令 (%d)" % dec_names.size(), "value": "、".join(dec_names.slice(0, 3)), "color": UITheme.GREEN, "link": ""})
		if ProvinceAtlas.has_region(rid):
			var imp_n: int = ProvinceAtlas.get_impassable_count(rid)
			if imp_n > 0:
				var pass_n: int = ProvinceAtlas.get_passable_count(rid)
				if pass_n == 0:
					reg_rows.append({"label": "不可通行无人区", "value": "全境不可通行 (%d 区块 · 禁止行军与殖民)" % imp_n, "color": UITheme.RED, "link": ""})
				else:
					reg_rows.append({"label": "不可通行无人区", "value": "可通行 %d 块 · 不可通行 %d 块" % [pass_n, imp_n], "color": UITheme.AMBER, "link": ""})
		if reg_dev >= 1:
			reg_rows.append({"label": "战火与废墟损毁", "value": "-%d%%" % reg_dev, "color": UITheme.RED, "link": ""})
		return {
			"title": "%s (%s)" % [str(rmeta.get("name", rid)), oname],
			"subtitle": "%s · 资源: %s" % [str(rmeta.get("terrain", "平原")), str(rmeta.get("resource", "-"))],
			"accent": UITheme.BRASS_BRIGHT,
			"body": "该州当前归属 %s，由本地产业增加值与农矿雇工构筑地区生产总值。" % oname,
			"rows": reg_rows,
			"links": [{"id": "concept:building_va", "label": "增加值计算"}, {"id": "concept:mapi", "label": "市场通达"}],
		}
	elif tip_key.begins_with("tip:bld:"):
		var b_rest := tip_key.substr("tip:bld:".length())
		var b_sep := b_rest.find(":")
		if b_sep <= 0:
			return {}
		var b_rid := b_rest.substr(0, b_sep)
		var bid := b_rest.substr(b_sep + 1)
		if not Data.BUILDINGS.has(bid):
			return {}
		var bspec: Dictionary = Data.BUILDINGS[bid]
		var rmeta_b: Dictionary = sim.regions_meta.get(b_rid, {})
		var lvl := int(sim.buildings.get(b_rid, {}).get(bid, 0))
		var plvl := int(sim.private_levels.get(b_rid, {}).get(bid, 0))
		var queued := int(sim.queued_building_count(b_rid, bid))
		var pm_id := str(sim.production_methods.get(b_rid, {}).get(bid, "basic"))
		var pm_info: Dictionary = Data.sector_pm_info(bid, pm_id)
		var eff_v := float(sim.building_efficiencies.get(b_rid, {}).get(bid, 1.0)) if lvl > 0 else 1.0
		var prof_v := float(sim.building_profits.get(b_rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
		var pen_v := float(sim.building_shortage_penalties.get(b_rid, {}).get(bid, 0.0)) if lvl > 0 else 0.0
		var in_parts: Array[String] = []
		var in_dict: Dictionary = sim._method_inputs(b_rid, bid) if sim.has_method("_method_inputs") else Dictionary(bspec.get("input", {}))
		for ik in in_dict:
			var q_in: float = float(in_dict[ik])
			in_parts.append("%s ×%s" % [str(Data.GOODS.get(str(ik), {}).get("name", str(ik))), "%.0f" % q_in if absf(q_in - round(q_in)) < 0.05 else "%.1f" % q_in])
		var out_parts: Array[String] = []
		var out_dict: Dictionary = sim._method_output(b_rid, bid) if sim.has_method("_method_output") else Dictionary(bspec.get("out", {}))
		for ok in out_dict:
			var q_out: float = float(out_dict[ok])
			out_parts.append("%s ×%s" % [str(Data.GOODS.get(str(ok), {}).get("name", str(ok))), "%.0f" % q_out if absf(q_out - round(q_out)) < 0.05 else "%.1f" % q_out])
		var pm_out_tip: float = float(pm_info.get("out_mult", 1.0))
		if float(bspec.get("minting", 0.0)) > 0.0:
			out_parts.append("国库铸币 +%s/周" % UITheme.money(float(bspec.get("minting", 0.0)) * pm_out_tip))
		var b_rows: Array = [
			{"label": "堆叠规模 / 产权", "value": "等级 %d（国有 %d · 私营 %d%s）" % [lvl, maxi(0, lvl - plvl), plvl, (" · 在建 +%d" % queued) if queued > 0 else ""], "color": UITheme.BRASS_BRIGHT, "link": ""},
			{"label": "现行生产方式", "value": "%s（产出×%.2f · 投入×%.2f）" % [str(pm_info.get("name", pm_id)), float(pm_info.get("out_mult", 1.0)), float(pm_info.get("in_mult", 1.0))], "color": UITheme.BLUE, "link": ""},
		]
		var rq_tip: Dictionary = sim.queued_refit_project(b_rid, bid) if sim.has_method("queued_refit_project") else {}
		if not rq_tip.is_empty():
			var rt_id: String = str(rq_tip.get("target_pm", ""))
			var rt_nm: String = str(Data.sector_pm_info(bid, rt_id).get("name", rt_id))
			var rt_pct: int = int(round(clampf(float(rq_tip.get("cp_done", 0.0)) / maxf(1.0, float(rq_tip.get("cp_cost", 1.0))), 0.0, 1.0) * 100.0))
			b_rows.append({"label": "产线改装中", "value": "→ %s（%d%% · 约 %d 周）" % [rt_nm, rt_pct, int(rq_tip.get("weeks", 1))], "color": UITheme.AMBER, "link": ""})
		if Data.has_resource_affinity(str(rmeta_b.get("resource", "")), bid):
			b_rows.append({"label": "天赐资源禀赋", "value": "本地%s契合 +25%% 产出" % str(rmeta_b.get("resource", "")), "color": UITheme.GREEN, "link": ""})
		if lvl > 1 and not bspec.get("out", {}).is_empty():
			var eos_pct: int = int(round((sim.economy_of_scale_mult(lvl) - 1.0) * 100.0))
			b_rows.append({"label": "规模经济加成", "value": "吞吐 +%d%%（上限 +%d%%）" % [eos_pct, int(round(sim.economy_of_scale_cap() * 100.0))], "color": UITheme.BRASS_BRIGHT, "link": ""})
		if sim.is_building_subsidized(b_rid, bid):
			b_rows.append({"label": "国家财政补贴", "value": "开启中（政府兜底亏损并稳产，免于破产裁撤）", "color": UITheme.AMBER, "link": ""})
		elif sim.has_method("building_loss_streak"):
			var lw_cnt: int = sim.building_loss_streak(b_rid, bid)
			if lw_cnt > 0:
				b_rows.append({"label": "连续亏损破产预警", "value": "已连亏 %d / %d 周（满 %d 周自动破产裁撤 1 级）" % [lw_cnt, sim.BUILDING_BANKRUPT_LOSS_WEEKS, sim.BUILDING_BANKRUPT_LOSS_WEEKS], "color": UITheme.RED, "link": ""})
		var b_tr_mods: Dictionary = Data.region_trait_mods(rmeta_b, b_rid)
		var tr_tp_v: float = 0.0
		# 真实建筑 id（market_engine._MINE_BUILDINGS + oil_well）：旧列表用铅/硫/金/油的裸词，永不命中
		if bid in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_fields", "gold_mine", "silver_mine", "oil_well"]:
			tr_tp_v = float(b_tr_mods.get("mining_tp", 0.0))
		elif str(bspec.get("group", "")) == "农业":
			tr_tp_v = float(b_tr_mods.get("agri_tp", 0.0))
		elif bid in ["port", "shipyard", "fishing", "whaling", "trade_center"]:
			tr_tp_v = float(b_tr_mods.get("maritime_tp", 0.0))
		elif str(bspec.get("group", "")) == "工业":
			tr_tp_v = float(b_tr_mods.get("industrial_tp", 0.0)) + (float(b_tr_mods.get("steel_tp", 0.0)) if bid == "steel" else 0.0)
		if absf(tr_tp_v) > 0.005:
			b_rows.append({"label": "州域地理特质", "value": "吞吐 %+.0f%%" % (tr_tp_v * 100.0), "color": UITheme.GREEN if tr_tp_v > 0.0 else UITheme.AMBER, "link": ""})
		if not in_parts.is_empty():
			b_rows.append({"label": "每级原料消耗（含工艺）", "value": " · ".join(in_parts), "color": UITheme.TEXT, "link": ""})
		if not out_parts.is_empty():
			b_rows.append({"label": "每级产出（含工艺）", "value": " · ".join(out_parts), "color": UITheme.GREEN, "link": ""})
		if lvl > 0:
			var status_str := "产能 %d%% · 周润 %s" % [int(round(eff_v * 100.0)), UITheme.money(prof_v, true)]
			if pen_v >= 0.08:
				status_str = "⚠缺料减产-%d%% · 产能 %d%% · 周润 %s" % [int(round(pen_v * 100.0)), int(round(eff_v * 100.0)), UITheme.money(prof_v, true)]
			b_rows.append({"label": "运营效益", "value": status_str, "color": UITheme.RED if pen_v >= 0.08 else (UITheme.GREEN if prof_v >= 0.0 else UITheme.AMBER), "link": "concept:building_va"})
		var req_t := str(bspec.get("tech", ""))
		if req_t != "" and not (req_t in sim.completed_tech):
			b_rows.append({"label": "前置科技未解锁", "value": str(Data.TECHS.get(req_t, {}).get("name", req_t)), "color": UITheme.RED, "link": ""})
		return {
			"title": "%s  (等级 %d)" % [str(bspec.name), lvl],
			"subtitle": "%s · 造价 %s · 工期约 %d 周（%d 建造点）" % [str(bspec.group), UITheme.money(float(bspec.cost)), sim.building_build_weeks(bid), int(Data.building_cp_cost(bid))],
			"accent": UITheme.RED if pen_v >= 0.25 else (UITheme.BRASS_BRIGHT if lvl > 0 else UITheme.BLUE),
			"body": "%s\n操作：点 [+] 扩建排期 · 点 [−] 拆除 1 级 · 点底部图标切换生产方式。" % str(bspec.desc),
			"rows": b_rows,
			"links": [{"id": "concept:building_va", "label": "增加值"}, {"id": "concept:mapi", "label": "地区通达"}],
		}

	elif tip_key.begins_with("tip:tech:"):
		var tid := tip_key.substr("tip:tech:".length())
		if not Data.TECHS.has(tid):
			return {}
		var tspec: Dictionary = Data.TECHS[tid]
		var era_i: int = clampi(int(tspec.get("era", 1)), 1, 5)
		var field_s: String = str(tspec.get("branch", tspec.get("field", "生产")))
		var is_done: bool = tid in sim.completed_tech
		var is_act: bool = (sim.research == tid)
		var q_idx: int = sim.research_queue.find(tid) if sim.get("research_queue") is Array else -1
		var reqs_ok: bool = sim.tech_prereqs_met(tid)
		var eff_c: float = sim.tech_effective_cost(tid)
		var base_c: float = float(tspec.get("cost", 1800.0))
		var ahead_r: float = sim.tech_ahead_penalty_ratio(tid)
		var w_rate: float = maxf(1.0, sim.weekly_research_rate())
		var cur_p: float = float(sim.research_progress) if is_act else float(sim.tech_spread_progress.get(tid, 0.0))
		var rem_c: float = maxf(0.0, eff_c - cur_p)
		var rem_wks: int = maxi(1, int(ceil(rem_c / w_rate)))
		var eta_s: String = "%.1f年 (%d周)" % [float(rem_wks) / 52.0, rem_wks] if rem_wks >= 52 else "%d周" % rem_wks

		var state_lbl := "已掌握 ✓" if is_done else ("正在主导研发" if is_act else ("研究队列 #%d" % (q_idx + 1) if q_idx >= 0 else ("可立即研发" if reqs_ok else "需前置科技")))
		var state_col: Color = UITheme.GREEN if is_done else (UITheme.BLUE if is_act else (UITheme.BRASS_BRIGHT if (q_idx >= 0 or reqs_ok) else UITheme.AMBER))

		var t_rows: Array = []
		var cost_val := "%.0f 点 · 约 %s" % [eff_c, eta_s]
		if ahead_r > 0.01:
			cost_val += " (基础%.0f +超前%d%%)" % [base_c, int(round(ahead_r * 100.0))]
		t_rows.append({"label": "研发成本 / 预计耗时", "value": cost_val, "color": UITheme.BRASS_BRIGHT if ahead_r <= 0.01 else UITheme.AMBER, "link": ""})

		if is_done:
			t_rows.append({"label": "研发状态", "value": "已完成 ✓（已启用全部效果与解锁）", "color": UITheme.GREEN, "link": ""})
		elif is_act:
			var pct_a := int(round(clampf(cur_p / maxf(eff_c, 1.0), 0.0, 1.0) * 100.0))
			t_rows.append({"label": "主导研发进度", "value": "%.0f / %.0f (%d%%) · %.0f点/周" % [cur_p, eff_c, pct_a, w_rate], "color": UITheme.BLUE, "link": ""})
		elif cur_p > 0.5:
			var pct_sp := int(round(clampf(cur_p / maxf(eff_c, 1.0), 0.0, 1.0) * 100.0))
			t_rows.append({"label": "已积累传播进度", "value": "%.0f / %.0f (%d%%)" % [cur_p, eff_c, pct_sp], "color": UITheme.BRASS_BRIGHT, "link": ""})

		var reqs: Array = sim.tech_prereqs(tid)
		var req_names: Array[String] = []
		for rq in reqs:
			var rqs := str(rq)
			var rn := str(Data.TECHS.get(rqs, {}).get("name", rqs))
			req_names.append(rn + ("✓" if rqs in sim.completed_tech else "✗"))
		t_rows.append({"label": "前置科技 (%d)" % reqs.size(), "value": " · ".join(req_names) if not req_names.is_empty() else "无（纪元基础科技）", "color": UITheme.GREEN if reqs_ok else UITheme.AMBER, "link": ""})

		if not is_done and not reqs_ok and sim.has_method("tech_missing_chain"):
			var ch: Array[String] = sim.tech_missing_chain(tid)
			if ch.size() > 1:
				var ch_names: Array[String] = []
				for c_id in ch:
					ch_names.append(str(Data.TECHS.get(c_id, {}).get("name", c_id)))
				var ch_str := " → ".join(ch_names.slice(0, 4)) + (" …(%d步)" % ch.size() if ch.size() > 4 else "")
				t_rows.append({"label": "点击自动研发序列", "value": ch_str, "color": UITheme.BLUE, "link": ""})

		var eff_d: Dictionary = tspec.get("eff", {})
		if not eff_d.is_empty():
			var mod_names := {"ind": "产业产出", "build": "建造效率", "trade": "贸易优势", "pop": "人口增长", "res": "科研速度", "admin": "行政容量", "colon": "殖民推进", "army": "陆军战力", "navy": "海军战力", "morale": "军队士气"}
			var mod_parts: Array[String] = []
			for mk in eff_d:
				mod_parts.append("%s %+.1f%%" % [str(mod_names.get(str(mk), str(mk))), float(eff_d[mk]) * 100.0])
			t_rows.append({"label": "国家永久修正", "value": " · ".join(mod_parts), "color": UITheme.GREEN, "link": ""})

		var unlocks: Array[String] = []
		for bid in Data.BUILDINGS:
			if str(Data.BUILDINGS[bid].get("tech", "")) == tid:
				unlocks.append(str(Data.BUILDINGS[bid].get("name", bid)))
		for mid in Data.MONETARY_STANDARDS:
			if str(Data.MONETARY_STANDARDS[mid].get("tech", "")) == tid:
				unlocks.append("货币[" + str(Data.MONETARY_STANDARDS[mid].get("short", mid)) + "]")
		for dec in Data.DECISIONS:
			if str(dec.get("tech", "")) == tid:
				unlocks.append("决议[" + str(dec.get("name", dec.get("id", ""))) + "]")
		if not unlocks.is_empty():
			t_rows.append({"label": "解锁建筑与机制", "value": "、".join(unlocks.slice(0, 4)) + ("等" if unlocks.size() > 4 else ""), "color": UITheme.BRASS_BRIGHT, "link": ""})

		var children: Array[String] = []
		for ctid in Data.TECHS:
			if tid in sim.tech_prereqs(str(ctid)):
				children.append(str(Data.TECHS[ctid].get("name", ctid)))
		if not children.is_empty():
			t_rows.append({"label": "后续衍生科技 (%d)" % children.size(), "value": "、".join(children.slice(0, 3)) + ("等" if children.size() > 3 else ""), "color": UITheme.MUTED, "link": ""})

		return {
			"tech_id": tid,
			"title": str(tspec.name),
			"subtitle": "第 %d 纪元 · %s · %s" % [era_i, field_s, state_lbl],
			"accent": state_col,
			"body": str(tspec.get("desc", "")),
			"rows": t_rows,
			"links": [],
			"footer": "已掌握（无需再研发）" if is_done else "左键点击：立即开始研发  |  Shift + 左键点击：加入研究队列",
		}

	elif tip_key.begins_with("tip:pop_prof:"):
		var pk := tip_key.substr("tip:pop_prof:".length())
		if not Data.POP_TYPES.has(pk):
			return {}
		var pspec: Dictionary = Data.POP_TYPES[pk]
		var cnt_m := float(sim.pop_strata_totals.get(pk, 0.0))
		var tot_m := maxf(float(sim.population), 0.01)
		var tidx_p := int(pspec.get("tier_idx", 0))
		var tcol_p := UITheme.BRASS_BRIGHT if tidx_p == 2 else (UITheme.BLUE if tidx_p == 1 else UITheme.GREEN)
		return {
			"title": "%s (%s阶层)" % [str(pspec.get("name", pk)), str(pspec.get("tier", "下层"))],
			"subtitle": "人口 %.2fM (占全国 %.1f%%)" % [cnt_m, (cnt_m / tot_m) * 100.0],
			"accent": tcol_p,
			"body": str(pspec.get("desc", "")),
			"rows": [
				{"label": "基准生活水平目标", "value": "SoL %.1f · 薪资权重 ×%.1f" % [float(pspec.get("qol", 5.0)), float(pspec.get("wage_w", 1.0))], "color": UITheme.BRASS_BRIGHT, "link": ""},
				{"label": "目标识字率 / 资质门槛", "value": "%d%% · 资质要求 %d%%" % [int(round(float(pspec.get("edu_target", 0.0)) * 100.0)), int(round(float(pspec.get("qual_gate", 0.0)) * 100.0))], "color": UITheme.BLUE, "link": ""},
				{"label": "受抚养家属比", "value": "%d%%" % int(round(float(pspec.get("dep_ratio", 0.0)) * 100.0)), "color": UITheme.MUTED, "link": ""},
			],
			"links": [],
		}

	match tip_key:
		"tip:gdp":
			var gb: Dictionary = sim.gdp_breakdown
			var per_cap: float = float(sim.gdp) / maxf(float(sim.population) * 1e6, 1.0)
			# 全战役周度 GDP 历史直接来自 sim.history，已随存档持久化。
			var gdp_hist: Array = sim.history.duplicate()
			if gdp_hist.is_empty():
				gdp_hist.append(float(sim.gdp))
			return {
				"title": "国内生产总值 (GDP): %s" % UITheme.money(sim.gdp),
				"subtitle": "人均 £%.2f · 全口径建筑增加值核算 · 自开局共 %d 周" % [per_cap, gdp_hist.size()],
				"accent": UITheme.BRASS_BRIGHT,
				"body": "严格基于全国各地州建筑每周净产出增加值（产品售价 - 投入成本）并叠加自耕产值、政务服务及外贸关税年化汇总。",
				"chart": {
					"title": "GDP 全程走势 · 共 %d 周" % gdp_hist.size(),
					"values": gdp_hist,
					"accent": UITheme.BRASS_BRIGHT,
				},
				"rows": [
					{"label": "建筑实体增加值", "value": UITheme.money(float(gb.get("building", 0.0))), "color": UITheme.BRASS_BRIGHT, "link": "concept:building_va"},
					{"label": "自耕农自给产值", "value": UITheme.money(float(gb.get("subsistence", 0.0))), "color": UITheme.GREEN, "link": "concept:subsistence"},
					{"label": "政务与基础设施", "value": UITheme.money(float(gb.get("civic", 0.0))), "color": UITheme.BLUE, "link": "concept:civic_va"},
					{"label": "商贸关税净流", "value": UITheme.money(float(gb.get("trade", 0.0))), "color": UITheme.TEXT, "link": "concept:trade_va"},
				],
				"links": [{"id": "concept:building_va", "label": "增加值公式"}, {"id": "concept:mapi", "label": "通达率"}],
			}
		"tip:pop":
			var pop_hist: Array = Array(sim.get("population_history")) if sim.get("population_history") is Array else []
			var pop_d: Dictionary = {
				"title": "全国人口结构: %.2fM" % sim.population,
				"subtitle": "15 类职业阶层 · 劳参率 %d%%" % int(round(sim.workforce_pop / maxf(sim.population, 0.01) * 100.0)),
				"accent": UITheme.BRIGHT,
				"body": "全国人口由在业劳动力与抚养人口组成，分布在 15 种职业与文化信仰群体中，为工厂与军事提供人力与资质。",
				"rows": [
					{"label": "受雇劳动力 / 抚养人口", "value": "%.2fM / %.2fM" % [sim.workforce_pop, sim.dependents_pop], "color": UITheme.BRIGHT, "link": "concept:workforce"},
					{"label": "平均职业资质", "value": "%.1f%%" % (sim.qualifications_avg * 100.0), "color": UITheme.BLUE, "link": "concept:qualifications"},
					{"label": "资本家 / 工人数量", "value": "%.2fM / %.2fM" % [float(sim.pop_strata_totals.get("capitalists", 0.0)), float(sim.pop_strata_totals.get("laborers", 0.0))], "color": UITheme.BRASS_BRIGHT, "link": "concept:professions"},
					{"label": "自耕农占比", "value": "%d%%" % int(round(float(sim.pop_strata_totals.get("peasants", 0.0)) / maxf(sim.population, 0.01) * 100.0)), "color": UITheme.GREEN, "link": "concept:subsistence"},
				],
				"links": [{"id": "concept:professions", "label": "15职业体系"}, {"id": "concept:workforce", "label": "劳动力"}],
			}
			if pop_hist.size() >= 2:
				pop_d["chart"] = {"title": "人口全程走势(M) · 共 %d 周" % pop_hist.size(), "values": pop_hist, "accent": UITheme.GREEN}
			return pop_d
		"tip:sol":
			var sol_hist: Array = Array(sim.get("sol_history")) if sim.get("sol_history") is Array else []
			var sol_d: Dictionary = {
				"title": "国民生活水平: %.2f" % sim.sol,
				"subtitle": "上/中/下三阶层消费篮子加权",
				"accent": UITheme.GREEN if sim.sol >= 10.0 else UITheme.AMBER,
				"body": "各阶层根据工资盈余与国内必需品物价核算生活质量；若低于识字率抬升后的预期基准，民众倾向转化为激进派。",
				"rows": [
					{"label": "上层精英生活水平", "value": "%.1f" % sim.sol_upper, "color": UITheme.BRASS_BRIGHT, "link": "concept:strata_sol"},
					{"label": "中产阶层生活水平", "value": "%.1f" % sim.sol_middle, "color": UITheme.BLUE, "link": "concept:strata_sol"},
					{"label": "下层群众生活水平", "value": "%.1f" % sim.sol_lower, "color": UITheme.TEXT, "link": "concept:strata_sol"},
					{"label": "当前激进 / 效忠人口", "value": "%.0f / %.0f 万" % [sim.radicals / 10000.0, sim.loyalists / 10000.0], "color": UITheme.RED, "link": "concept:radicals"},
				],
				"links": [{"id": "concept:strata_sol", "label": "三阶层详情"}, {"id": "concept:radicals", "label": "激进派机制"}],
			}
			if sol_hist.size() >= 2:
				sol_d["chart"] = {"title": "生活水平走势 · 共 %d 周" % sol_hist.size(), "values": sol_hist, "accent": UITheme.BLUE}
			return sol_d
		"tip:lit":
			return {
				"title": "国民识字率: %.1f%%" % sim.literacy,
				"subtitle": "科研上限 · 人才资质基础",
				"accent": UITheme.BLUE,
				"body": "学校行政机构等级与国民生活水平共同提升长期识字率趋势。高识字率强化每周科研产出并加速劳动力晋升。",
				"rows": [
					{"label": "教育经费档位", "value": "第 %d 档" % int(sim.institution_levels.get("schools", 0)), "color": UITheme.BLUE, "link": "concept:qualifications"},
					{"label": "当前资质均值", "value": "%.1f%%" % (sim.qualifications_avg * 100.0), "color": UITheme.BRASS_BRIGHT, "link": "concept:qualifications"},
				],
				"links": [{"id": "concept:qualifications", "label": "职业资质"}],
			}
		"tip:treasury":
			var tax_t: Dictionary = Data.TAX_TIERS[clampi(int(sim.tax_level), 0, maxi(0, Data.TAX_TIERS.size() - 1))] if not Data.TAX_TIERS.is_empty() else {}
			var tax_mode: String = str(tax_t.get("name", "正常税负"))
			var tb: Dictionary = sim.tax_breakdown
			return {
				"title": "国库结余: %s (周 %s)" % [UITheme.money(sim.treasury), UITheme.money(sim.balance, true)],
				"subtitle": "现行税档: %s (%.1f%%) · 信用上限 %s" % [tax_mode, float(tax_t.get("rate", 0.13)) * 100.0, UITheme.money(sim.credit_limit)],
				"accent": UITheme.GREEN if sim.balance >= 0.0 else UITheme.RED,
				"body": "国家财政汇总地租/人头/所得/股息税、消费税、海运与五大海峡关税及军政维持。",
				"rows": [
					{"label": "周总收入 / 总支出", "value": "%s / %s" % [UITheme.money(sim.income), UITheme.money(sim.expenses)], "color": UITheme.BRIGHT, "link": ""},
					{"label": "所得与股息 / 人头地租", "value": "%s / %s" % [UITheme.money(float(tb.get("income", 0.0)) + float(tb.get("dividend", 0.0))), UITheme.money(float(tb.get("land", 0.0)) + float(tb.get("per_capita", 0.0)))], "color": UITheme.GREEN, "link": ""},
					{"label": "消费税 / 关税 / 海峡税", "value": "%s / %s / %s" % [UITheme.money(sim.consumption_tax_revenue), UITheme.money(sim.tariff_revenue), UITheme.money(sim.strait_income)], "color": UITheme.BRASS_BRIGHT, "link": "concept:trade_va"},
					{"label": "征税损耗 (-%d%%)" % int(round(sim.tax_waste_ratio * 100.0)), "value": "-" + UITheme.money(sim.tax_waste_amount), "color": UITheme.RED if sim.tax_waste_amount > 0.0 else UITheme.MUTED, "link": "concept:tax_waste"},
					{"label": "本周债务利息", "value": UITheme.money(sim.debt_interest), "color": UITheme.AMBER if sim.debt_interest > 0.0 else UITheme.MUTED, "link": "concept:credit"},
				],
				"links": [{"id": "concept:credit", "label": "信用上限"}, {"id": "concept:tax_waste", "label": "征税损耗"}],
			}
		"tip:bureaucracy":
			var net_b := int(sim.bureaucracy - sim.bureaucracy_upkeep)
			return {
				"title": "官僚行政余量: %+d" % net_b,
				"subtitle": "总产出 %.0f / 维护消耗 %.0f" % [sim.bureaucracy, sim.bureaucracy_upkeep],
				"accent": UITheme.GREEN if net_b >= 0 else UITheme.RED,
				"body": "用于维持各地税收效率、国家机构等级与商业贸易航路。出现赤字时直接按比例扣减全国财政税收。",
				"rows": [{"label": "税收损耗比例", "value": "-%d%%" % int(round(sim.tax_waste_ratio * 100.0)), "color": UITheme.RED if net_b < 0 else UITheme.GREEN, "link": "concept:tax_waste"}],
				"links": [{"id": "concept:tax_waste", "label": "征税损耗"}],
			}
		"tip:authority":
			var asrc: Dictionary = sim.authority_sources
			return {
				"title": "国家权威力: %d" % int(sim.authority),
				"subtitle": "对内管制 · 消费税 · 集团扶持",
				"accent": UITheme.BLUE,
				"body": "行政当局的动员力，由官僚体系效率与执政集团支持共同产生；政体与法律只放大效率，行政负担与财政失序则消耗它。用于提议法案、开征消费税、调整机构与扶持集团。",
				"rows": [
					{"label": "行政体系供给", "value": "+%.2f / 周" % float(asrc.get("admin", 0.0)), "color": UITheme.BLUE, "link": ""},
					{"label": "执政集团支持", "value": "%+.2f / 周" % float(asrc.get("groups", 0.0)), "color": UITheme.GREEN if float(asrc.get("groups", 0.0)) >= 0.0 else UITheme.RED, "link": ""},
					{"label": "政体效能", "value": "+%d%%" % int(round((float(asrc.get("polity", 1.0)) - 1.0) * 100.0)), "color": UITheme.TEXT, "link": ""},
					{"label": "行政负担", "value": "-%.2f / 周" % float(asrc.get("burden", 0.0)), "color": UITheme.AMBER, "link": ""},
					{"label": "本周净增", "value": "%+.2f" % float(asrc.get("net", 0.0)), "color": UITheme.BRASS_BRIGHT, "link": ""},
					{"label": "已开征消费税项", "value": "%d 项" % sim.consumption_taxes.size(), "color": UITheme.TEXT, "link": ""},
				],
				"links": [],
			}
		"tip:prestige":
			var pb: Dictionary = sim.prestige_breakdown
			var rk: Dictionary = sim.country_rank_info()
			var tg: Array = Array(pb.get("top_goods", []))
			var tg_str := "、".join(tg.slice(0, mini(4, tg.size()))) if not tg.is_empty() else "暂未夺得世界产冠"
			return {
				"title": "国家威望: %d  【%s】" % [sim.prestige, str(rk.get("label", ""))],
				"subtitle": "综合国力 · 世界列强排序基准",
				"accent": UITheme.BRASS_BRIGHT,
				"body": "由国内GDP经济体量、现代化海陆军投射、主要商品世界前三产冠、附庸宗主加权、政体科技、首都奇观与势力集团共同决定。",
				"rows": [
					{"label": "GDP 与附庸转移", "value": "+%.0f" % (float(pb.get("gdp", 0.0)) + float(pb.get("subjects", 0.0))), "color": UITheme.BRIGHT, "link": ""},
					{"label": "海陆军投射实力", "value": "+%.0f" % float(pb.get("military", 0.0)), "color": UITheme.TEXT, "link": ""},
					{"label": "商品世界产冠 (%d项)" % tg.size(), "value": "+%.0f (%s)" % [float(pb.get("producers", 0.0)), tg_str], "color": UITheme.BRASS_BRIGHT, "link": ""},
					{"label": "政体·科技·奇观·集团·修正", "value": "+%.0f" % (float(pb.get("tier_tech", 0.0)) + float(pb.get("monuments_arts", 0.0)) + float(pb.get("bloc", 0.0)) + float(pb.get("modifiers", 0.0))), "color": UITheme.GREEN, "link": ""},
				],
				"links": [],
			}
		"tip:influence":
			var net_inf: float = float(sim.influence_net)
			return {
				"title": "外交影响力: %d  (容量净余 %+.0f)" % [int(sim.influence), net_inf],
				"subtitle": "总容量 %.0f - 现行维持 %.0f" % [sim.influence_capacity, sim.influence_upkeep],
				"accent": UITheme.RED if net_inf < 0.0 else UITheme.BRIGHT,
				"body": "用于持续派遣外交使节改善/恶化关系、缔结双边条约及跨海殖民。恶名超过25/50/100将按比例提高维持成本；宣称宿敌(+15容量/个)可扩充容量。",
				"rows": [
					{"label": "常驻关系使节", "value": "%d 项进行中" % sim.ongoing_diplomacy.size(), "color": UITheme.BLUE, "link": ""},
					{"label": "宿敌容量加成", "value": "%d/3 (+%d容量)" % [sim.rivals.size(), sim.rivals.size() * 15], "color": UITheme.BRASS_BRIGHT, "link": ""},
					{"label": "殖民据点占用", "value": "%d 处 (-%d维持)" % [sim.colonies.size(), sim.colonies.size() * 5], "color": UITheme.TEXT, "link": ""},
				],
				"links": [],
			}
		"tip:legitimacy":
			return {
				"title": "内阁合法性: %d%% 【%s】" % [sim.legitimacy(), sim.legitimacy_tier()],
				"subtitle": "在朝集团契合度与总政治势力",
				"accent": UITheme.GREEN if sim.legitimacy() >= 75 else (UITheme.RED if sim.legitimacy() < 25 else UITheme.AMBER),
				"body": "由在阁利益集团势力和意识形态兼容性共同决定。<25% 将导致议会立法完全冻结，>=75% 加速法案审议。",
				"rows": [{"label": "执政利益集团", "value": "%d 个在朝" % sim.government_igs.size(), "color": UITheme.BRIGHT, "link": "concept:professions"}],
				"links": [{"id": "concept:professions", "label": "利益集团来源"}],
			}
		"tip:investment":
			var priv_lvls := 0
			for pr_id in sim.private_levels:
				for b_k in sim.private_levels[pr_id]:
					priv_lvls += int(sim.private_levels[pr_id][b_k])
			return {
				"title": "私人投资池: %s" % UITheme.money(sim.investment_pool),
				"subtitle": "自治工业化资本积累",
				"accent": UITheme.BRASS_BRIGHT,
				"body": "资本家、贵族与农场主每周按经济体制法典比例提取分红存入投资池，用于自动推进国内私营工矿建造。",
				"rows": [{"label": "私有工厂总等级", "value": "%d 级" % priv_lvls, "color": UITheme.TEXT, "link": "concept:building_va"}],
				"links": [{"id": "concept:building_va", "label": "建筑增加值"}],
			}
		"tip:infamy":
			var itier: Dictionary = sim.infamy_tier()
			var t_lv: int = int(itier.get("tier", 0))
			return {
				"title": "国际恶名: %.1f 【%s】" % [sim.infamy, str(itier.get("name", "声誉良好"))],
				"subtitle": "条约代价 ×%.2f · 外交警觉等级 %d/3" % [float(itier.get("treaty_cost_mult", 1.0)), t_lv],
				"accent": UITheme.RED if t_lv >= 2 else (UITheme.AMBER if t_lv >= 1 else UITheme.GREEN),
				"body": "发起战争索取领土或吞并附庸将累积恶名并随时间衰减。≥25 他国拒绝结盟并疏远；≥50 拒绝防卫条约且列强开始联手遏制；≥75 触发国际公敌围剿。",
				"rows": [
					{"label": "声名狼藉 (≥25)", "value": "无法缔结新同盟 · 邻邦关系衰减", "color": UITheme.AMBER if sim.infamy >= 25.0 else UITheme.MUTED, "link": ""},
					{"label": "恶名昭彰 (≥50)", "value": "拒签防卫协定 · 列强主动协防受侵方", "color": UITheme.RED if sim.infamy >= 50.0 else UITheme.MUTED, "link": ""},
					{"label": "国际公敌 (≥75)", "value": "盟友解约 · 引发大国惩罚性围剿", "color": UITheme.RED if sim.infamy >= 75.0 else UITheme.MUTED, "link": ""},
				],
				"links": [{"id": "concept:diplomatic_play", "label": "外交博弈"}],
			}
		"tip:radicals":
			var tot_p: float = maxf(1.0, float(sim.population) * 1e6)
			return {
				"title": "忠 / 激人口: %.0f / %.0f 万" % [sim.loyalists / 10000.0, sim.radicals / 10000.0],
				"subtitle": "占总人口 %.1f%% 效忠 / %.1f%% 激进" % [sim.loyalists / tot_p * 100.0, sim.radicals / tot_p * 100.0],
				"accent": UITheme.RED if sim.radicals > sim.loyalists else UITheme.GREEN,
				"body": "各州居民因生活水平变迁与政策好恶产生的效忠与激进情绪总额，直接作用于国内五大社会思潮与政局稳定。",
				"rows": [],
				"links": [{"id": "concept:radicals", "label": "转化机制"}, {"id": "concept:strata_sol", "label": "三阶层生活水平"}],
			}
		"tip:military":
			return {
				"title": "常备军力: %d 陆军旅 / %d 海军分舰队" % [sim.army, sim.navy],
				"subtitle": "兵役法典 · 战备投送能力",
				"accent": UITheme.BRIGHT,
				"body": "常备营与海军舰队受军制法律、士兵/军官职业人口与军工产量支撑，决定外交博弈威慑力与战线推进效率。",
				"rows": [],
				"links": [{"id": "concept:professions", "label": "军人/军官人口"}],
			}
		"tip:speed":
			return {
				"title": "时间倍速预设: %d×" % int(main.sim_speed),
				"subtitle": "当前状态: %s" % ("已暂停" if main.paused else "运行中"),
				"accent": UITheme.AMBER if main.paused else UITheme.BRASS_BRIGHT,
				"body": "点击 1× ~ 5× 或按数字键 1-5 仅切换演算流速预设；在暂停期间调整倍速绝不会自动开始走时，确保随时安心决策。",
				"rows": [
					{"label": "自动流逝开关", "value": "按 Space 或点击左方时钟圆盘", "color": UITheme.BRASS_BRIGHT, "link": "concept:time_flow"},
				],
				"links": [{"id": "concept:time_flow", "label": "暂停隔离机制"}],
			}
		"tip:pause":
			return {
				"title": "执政时钟: %s" % ("已暂停 (预设 %d×)" % int(main.sim_speed) if main.paused else "流动中 (%d×)" % int(main.sim_speed)),
				"subtitle": "点击切换运行/暂停 · Space 快捷键",
				"accent": UITheme.AMBER if main.paused else UITheme.GREEN,
				"body": "进入新战役默认保持暂停。点击本时钟圆盘或按空格键 (Space) 控制模拟推进；按 N 键可单步推进 1 日（Shift+N 推进 1 周）并保持暂停。",
				"rows": [],
				"links": [{"id": "concept:time_flow", "label": "时间控制说明"}],
			}
	return {}


static func _top_share_name(m, is_culture: bool) -> String:
	var best_k := ""
	var best_v := -1.0
	if m is Array:
		for item in m:
			if item is Array and item.size() >= 2:
				var v := float(item[1])
				if v > best_v:
					best_v = v
					best_k = str(item[0])
	elif m is Dictionary:
		if m.is_empty():
			return "-"
		for k in m:
			var v := float(m[k])
			if v > best_v:
				best_v = v
				best_k = str(k)
	if best_k == "":
		return "-"
	var nm := Data.culture_name(best_k) if is_culture else Data.religion_name(best_k)
	return "%s%d%%" % [nm, int(round(best_v * 100.0))]

extends RefCounted
## Phase 1 Priority: Victoria 3 Causal Tooltip & Concept/Entity Link Resolution Engine.
## Preserves 100% of existing TooltipManager concepts & dynamic tips while adding comprehensive
## breakdowns across Economy, Goods, Politics/Laws/IGs, Diplomacy, Colonization, Military,
## Map Modes, and Action Lenses — with clickable amber-gold concept links & cyan entity jumps.

const Data = preload("res://scripts/game_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const LegacyTooltipManager = preload("res://scripts/ui/tooltip_manager.gd")

const EXTRA_CONCEPTS := {
	"concept:legitimacy": {
		"title": "内阁合法性",
		"subtitle": "政府执政根基",
		"accent": Vic3Theme.GREEN,
		"body": "衡量当前执政联盟在国家中的民意与意识形态兼容度。低于 25% 议会立法将陷入僵局，75% 以上则获得立法提速与忠诚派增益。",
		"rows": [
			{"label": "90%–100% 众望所归", "value": "立法提速 · 忠诚派激增", "color": Vic3Theme.GREEN, "link": ""},
			{"label": "50%–89% 合法内阁", "value": "正常运转 · 稳定施政", "color": Vic3Theme.BLUE, "link": ""},
			{"label": "25%–49% 争议内阁", "value": "立法缓慢 · 激进派滋长", "color": Vic3Theme.AMBER, "link": ""},
			{"label": "0%–24% 非法政府", "value": "无法审议法案 · 激进暴涨", "color": Vic3Theme.RED, "link": ""},
		],
		"links": [
			{"id": "concept:clout", "label": "集团政治势力"},
			{"id": "concept:law_enactment", "label": "法案三阶段审议"},
		],
	},
	"concept:clout": {
		"title": "利益集团政治势力 (Clout)",
		"subtitle": "国内话语权份额",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "由该集团支持者财富、人口规模与选票法典加权汇算而成。20% 以上成为「强势集团」（特质翻倍），低于 5% 则被边缘化无法入阁。",
		"rows": [
			{"label": "强势集团 (≥20%)", "value": "特质效果翻倍 · 极大影响立法", "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
			{"label": "有影响力 (5%–19%)", "value": "可受邀入阁 · 正常特质生效", "color": Vic3Theme.BLUE, "link": ""},
			{"label": "边缘化 (<5%)", "value": "无法入阁 · 不参与议会表决", "color": Vic3Theme.TEXT_MUTED, "link": ""},
		],
		"links": [
			{"id": "concept:professions", "label": "15类职业来源"},
			{"id": "concept:approval", "label": "集团好感度"},
		],
	},
	"concept:approval": {
		"title": "利益集团好感度",
		"subtitle": "特质触发与抗命阈值",
		"accent": Vic3Theme.BLUE,
		"body": "取决于现行法典、正在审议的法案、税负与效忠/激进比例。≥+5 激活正面特质，≤-5 触发负面怠工惩罚，≤-10 极易加入革命运动。",
		"rows": [
			{"label": "效忠 (+5 以上)", "value": "激活国家正面增益特质", "color": Vic3Theme.GREEN, "link": ""},
			{"label": "不满 (-5 以下)", "value": "触发负面惩罚并抗拒立法", "color": Vic3Theme.RED, "link": ""},
		],
		"links": [{"id": "concept:clout", "label": "政治势力"}],
	},
	"concept:law_enactment": {
		"title": "法案三阶段议会审议",
		"subtitle": "一读 · 审议 · 表决",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "每项法案必须依次跨过「一读立项 → 委员会审议 → 最终表决」三道门槛。每次审议周期按通过率、推进率、辩论率与受阻率掷骰；累计 3 次挫折将迫使法案流产。",
		"rows": [
			{"label": "通过率 (绿)", "value": "直接推进 1 阶段或正式颁行", "color": Vic3Theme.GREEN, "link": ""},
			{"label": "推进率 (蓝)", "value": "触发有利辩论并抬高后续通过率", "color": Vic3Theme.BLUE, "link": ""},
			{"label": "受阻率 (红)", "value": "反对集团阻挠，累积挫折 (上限 3)", "color": Vic3Theme.RED, "link": ""},
		],
		"links": [
			{"id": "concept:legitimacy", "label": "内阁合法性"},
			{"id": "concept:clout", "label": "利益集团势力"},
		],
	},
	"concept:tariffs": {
		"title": "进出口关税与财政补贴",
		"subtitle": "贸易保护与价格调节",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "对单宗商品调节进出口关税偏好（重税保护国内产线、低税鼓励原料输入），或直接开启补贴压低关键工业原料缺口。在《自由贸易》法典下关税将自动归零。",
		"rows": [
			{"label": "保护国内供应", "value": "提高出口关税、降低进口关税", "color": Vic3Theme.GREEN, "link": ""},
			{"label": "鼓励倾销创汇", "value": "提高进口关税、降低出口关税", "color": Vic3Theme.BLUE, "link": ""},
		],
		"links": [{"id": "concept:trade_va", "label": "国际贸易核算"}],
	},
	"concept:colonization": {
		"title": "海外殖民与扩张速度",
		"subtitle": "未建制领地开发",
		"accent": Vic3Theme.GREEN,
		"body": "颁行《殖民开发》或《殖民定居》并宣告目标区战略利益后，即可派遣殖民远征队逐步吞并未建制领地。疟疾高发区需研发「奎宁」与「防疟预防」消除减速惩罚。",
		"rows": [
			{"label": "提速手段", "value": "提升殖民事务机构等级 · 研发奎宁", "color": Vic3Theme.GREEN, "link": ""},
			{"label": "地图操作", "value": "通过底部「外交透镜 → 建立殖民地」直接在地图点选", "color": Vic3Theme.ENTITY_CYAN, "link": ""},
		],
		"links": [{"id": "concept:lenses", "label": "底部五大透镜"}],
	},
	"concept:convoys": {
		"title": "远洋商船运力",
		"subtitle": "海运补给与跨海市场",
		"accent": Vic3Theme.BLUE,
		"body": "由沿海港口产生，用于维系跨海贸易路线、海外领地市场通达与远征军后勤补给。运力跌入赤字将削弱海外市场通达率与跨洋贸易吞吐。",
		"rows": [
			{"label": "扩张来源", "value": "兴建港口 · 升级蒸汽货轮生产方式", "color": Vic3Theme.BLUE, "link": ""},
		],
		"links": [{"id": "concept:mapi", "label": "本地市场通达率"}],
	},
	"concept:innovation": {
		"title": "每周创新与科技传播",
		"subtitle": "科研双轨驱动",
		"accent": Vic3Theme.BLUE,
		"body": "大学产出每周「创新点数」推进当前主导科研（上限受全国识字率制约）；超出上限的创新与识字率将转化为「科技传播」，自动吸收他国已掌握的三大领域科技。",
		"rows": [
			{"label": "主导研发", "value": "受大学产出与识字率上限双重约束", "color": Vic3Theme.BLUE, "link": ""},
			{"label": "自然传播", "value": "自动向生产 / 军事 / 社会三线落后科技渗透", "color": Vic3Theme.GREEN, "link": ""},
		],
		"links": [{"id": "concept:qualifications", "label": "识字率与资质"}],
	},
	"concept:decrees": {
		"title": "地方行政政令",
		"subtitle": "权威力定向干预",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "消耗国家权威力对指定地区颁布持续性行政政令（如筑路养护、鼓励工业、社会流动、吸引移民等），可通过底部「政治透镜」直接在地图点击各州开关。",
		"rows": [
			{"label": "维护成本", "value": "每项生效政令持续占用一定权威力", "color": Vic3Theme.AMBER, "link": ""},
		],
		"links": [{"id": "concept:lenses", "label": "底部五大透镜"}],
	},
	"concept:lenses": {
		"title": "底部五大地图透镜",
		"subtitle": "地图快捷操作栏",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "位于屏幕底部中央的 5 枚核心透镜（生产 / 政治 / 外交 / 军事 / 贸易）。选中任意指令后，地图自动高亮合法目标地区或国家，左键单击即可就地执行。",
		"rows": [
			{"label": "高效操作", "value": "Shift+左键批量建造 5 级 · 右键或 Esc 退出透镜", "color": Vic3Theme.GREEN, "link": ""},
		],
		"links": [{"id": "concept:map_modes", "label": "地图模式切换"}],
	},
	"concept:map_modes": {
		"title": "地图模式",
		"subtitle": "数据地图图层切换",
		"accent": Vic3Theme.ENTITY_CYAN,
		"body": "位于屏幕右下方，可自由切换政治版图、GDP、人口、生活水平、文化、宗教、外交态度与市场通达等 12 种数据地图，支持锁定图层及 2D/3D 视角切换。",
		"rows": [
			{"label": "锁定图层", "value": "锁定当前地图模式后，切换政务界面不会重置地图视图", "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
		],
		"links": [{"id": "concept:lenses", "label": "底部五大透镜"}],
	},
	"concept:diplomatic_play": {
		"title": "外交博弈与危机升级",
		"subtitle": "战争前夕的外交摊牌",
		"accent": Vic3Theme.RED,
		"body": "列强提出领土、附庸或开放市场诉求后，双方进入外交博弈倒计时：期间可拉拢中立列强、追加战争目标或动员部队；若无人退让，倒计时归零即刻爆发战争。",
		"rows": [
			{"label": "决战规则", "value": "倒计时归零后正式开战，凭实际战果与和约解决争端", "color": Vic3Theme.AMBER, "link": ""},
		],
		"links": [{"id": "concept:treaties", "label": "外交条约体系"}],
	},
	"concept:treaties": {
		"title": "双边外交条约拟定",
		"subtitle": "一揽子外交交易",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": "在条约拟定界面中，左侧勾选我方让渡或共同条款，右侧勾选对方条款，系统实时评估对方接受度并支持多条款互换。",
		"rows": [],
		"links": [{"id": "concept:diplomatic_play", "label": "外交博弈"}],
	},
}


static func resolve(tip_key: String, main) -> Dictionary:
	if tip_key == "":
		return {}
	if EXTRA_CONCEPTS.has(tip_key):
		return (EXTRA_CONCEPTS[tip_key] as Dictionary).duplicate(true)
	if LegacyTooltipManager.CONCEPTS.has(tip_key):
		return (LegacyTooltipManager.CONCEPTS[tip_key] as Dictionary).duplicate(true)

	# New UI v2 rich causal dynamic tips (always live inside drawers, HUD, modals, and map!)
	if main != null and main.get("sim") != null:
		var custom: Dictionary = _build_v2_dynamic(tip_key, main)
		if not custom.is_empty():
			return custom

		# Fallback seamlessly to all existing TooltipManager dynamic tips (tip:gdp, tip:region:*, tip:bld:*, tip:tech:*, etc.)
		var legacy := LegacyTooltipManager.new()
		var legacy_res: Dictionary = legacy._resolve_data(tip_key, main)
		if not legacy_res.is_empty():
			return _enrich_legacy_tip(tip_key, legacy_res, main)

	return {"title": tip_key, "subtitle": "", "accent": Vic3Theme.BRASS_BRIGHT, "body": "", "rows": [], "links": []}


static func _enrich_legacy_tip(tip_key: String, data: Dictionary, main) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	if tip_key.begins_with("tip:region:"):
		var rid: String = tip_key.substr("tip:region:".length())
		var links: Array = Array(out.get("links", [])).duplicate()
		links.append({"id": "entity:state:" + rid, "label": "检视该州 ▸", "entity": {"type": "state", "id": rid}})
		var owner_cid: String = str(main.sim.owners.get(rid, ""))
		if owner_cid != "" and main.sim.countries.has(owner_cid):
			links.append({"id": "entity:country:" + owner_cid, "label": main.sim.country_name(owner_cid) + " ▸", "entity": {"type": "country", "id": owner_cid}})
		out["links"] = links
	elif tip_key == "tip:treasury":
		var links2: Array = Array(out.get("links", [])).duplicate()
		links2.append({"id": "entity:panel:budget", "label": "打开预算 ▸", "entity": {"type": "panel", "id": "budget"}})
		out["links"] = links2
	elif tip_key == "tip:legitimacy":
		var links3: Array = Array(out.get("links", [])).duplicate()
		links3.append({"id": "concept:legitimacy", "label": "合法性档位"})
		links3.append({"id": "entity:panel:politics", "label": "内阁总览 ▸", "entity": {"type": "panel", "id": "politics"}})
		out["links"] = links3
	return out


static func _sum_building_levels(sim, bid: String) -> int:
	var tot: int = 0
	for rid_v in sim.owners:
		if str(sim.owners[rid_v]) != str(sim.player):
			continue
		var rid: String = str(rid_v)
		var rb: Dictionary = sim.buildings.get(rid, {})
		tot += int(rb.get(bid, 0))
	return tot


static func _build_v2_dynamic(tip_key: String, main) -> Dictionary:
	var sim = main.sim

	if tip_key.begins_with("tip:good:"):
		return _build_good_tip(tip_key.substr("tip:good:".length()), sim)
	if tip_key.begins_with("tip:law_group:"):
		return _build_law_group_tip(tip_key.substr("tip:law_group:".length()), sim)
	if tip_key.begins_with("tip:law:"):
		return _build_law_tip(tip_key.substr("tip:law:".length()), sim)
	if tip_key.begins_with("tip:ig:"):
		return _build_ig_tip(tip_key.substr("tip:ig:".length()), sim)
	if tip_key.begins_with("tip:country:"):
		return _build_country_tip(tip_key.substr("tip:country:".length()), sim)
	if tip_key.begins_with("tip:strait:"):
		return _build_strait_tip(tip_key.substr("tip:strait:".length()), sim)
	if tip_key.begins_with("tip:decree:"):
		return _build_decree_tip(tip_key.substr("tip:decree:".length()), sim)
	if tip_key.begins_with("tip:colony:"):
		return _build_colony_tip(tip_key.substr("tip:colony:".length()), sim)
	if tip_key.begins_with("tip:lens:"):
		return _build_lens_tip(tip_key.substr("tip:lens:".length()))
	if tip_key.begins_with("tip:map_mode:"):
		return _build_map_mode_tip(tip_key.substr("tip:map_mode:".length()))

	match tip_key:
		"tip:convoys":
			var cap_c: float = float(sim.convoys)
			var used_c: float = float(sim.convoys_used)
			var net_c: float = cap_c - used_c
			return {
				"title": "远洋商船运力: %+d" % int(round(net_c)),
				"subtitle": "港口供给 %.0f · 航路/海外占用 %.0f" % [cap_c, used_c],
				"accent": Vic3Theme.GREEN if net_c >= 0.0 else Vic3Theme.RED,
				"body": "支撑跨洋商品进出口贸易、海外领地市场连通与远征舰队补给。缺口将直接拉低跨海市场通达率。",
				"rows": [
					{"label": "全国港口总等级", "value": "%d 级" % _sum_building_levels(sim, "port"), "color": Vic3Theme.BLUE, "link": ""},
					{"label": "运力净余 / 充足度", "value": "%+d (%d%%)" % [int(round(net_c)), int(round(clampf(cap_c / maxf(used_c, 1.0), 0.0, 2.0) * 100.0))], "color": Vic3Theme.GREEN if net_c >= 0.0 else Vic3Theme.RED, "link": "concept:convoys"},
				],
				"links": [
					{"id": "concept:convoys", "label": "商船运力机制"},
					{"id": "entity:panel:market", "label": "打开市场 ▸", "entity": {"type": "panel", "id": "market"}},
				],
			}
		"tip:construction":
			var cp_tot: float = float(sim.construction_capacity()) if sim.has_method("construction_capacity") else 10.0
			var q_cnt: int = sim.queue.size()
			var gov_paused: bool = bool(sim.gov_construction_paused)
			return {
				"title": "国家建造力: %.0f 点/周" % cp_tot,
				"subtitle": "在建队列 %d 项 · 官办施工%s" % [q_cnt, "已暂停" if gov_paused else "运转中"],
				"accent": Vic3Theme.AMBER if gov_paused else Vic3Theme.BRASS_BRIGHT,
				"body": "建造部门每周产出建造点数，按经济体制法典比例在官办基建队列与私营投资池队列间自动分配。",
				"rows": [
					{"label": "全国建造部门", "value": "%d 级" % _sum_building_levels(sim, "construction"), "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
					{"label": "排队项目数", "value": "%d 项" % q_cnt, "color": Vic3Theme.BLUE, "link": ""},
					{"label": "私人投资池余额", "value": UITheme.money(float(sim.investment_pool)), "color": Vic3Theme.GREEN, "link": "tip:investment"},
				],
				"links": [
					{"id": "entity:panel:construction", "label": "施工队列 ▸", "entity": {"type": "panel", "id": "construction"}},
					{"id": "tip:investment", "label": "私人投资池"},
				],
			}
		"tip:innovation":
			var weekly_r: float = float(sim.weekly_research_rate()) if sim.has_method("weekly_research_rate") else 20.0
			var cur_t: String = str(sim.research)
			var cur_name: String = str(Data.TECHS.get(cur_t, {}).get("name", "未选定")) if cur_t != "" else "未选定"
			return {
				"title": "科研创新: %.1f 点/周" % weekly_r,
				"subtitle": "当前主导: %s · 识字率 %.1f%%" % [cur_name, float(sim.literacy)],
				"accent": Vic3Theme.BLUE,
				"body": "大学每周产出创新点并受识字率上限约束；溢出部分按比例推动科技自然传播。",
				"rows": [
					{"label": "全国大学等级", "value": "%d 级" % _sum_building_levels(sim, "university"), "color": Vic3Theme.BLUE, "link": ""},
					{"label": "已掌握科技", "value": "%d / %d" % [sim.completed_tech.size(), Data.TECHS.size()], "color": Vic3Theme.GREEN, "link": ""},
				],
				"links": [
					{"id": "concept:innovation", "label": "创新与传播"},
					{"id": "entity:panel:technology", "label": "打开科技树 ▸", "entity": {"type": "panel", "id": "technology"}},
				],
			}
		"tip:reform_active":
			return _build_active_reform_tip(sim)
		"tip:loyalists":
			var tot_p: float = maxf(1.0, float(sim.population) * 1e6)
			return {
				"title": "全国效忠派: %.0f 万" % (float(sim.loyalists) / 10000.0),
				"subtitle": "占总人口 %.1f%% · 压制国内动荡" % (float(sim.loyalists) / tot_p * 100.0),
				"accent": Vic3Theme.GREEN,
				"body": "生活水平持续提升、低税率与高合法性内阁不断将普通民众转化为效忠派，显著提高所属利益集团的好感度。",
				"rows": [
					{"label": "效忠 / 激进对比", "value": "%.0f 万 vs %.0f 万" % [float(sim.loyalists) / 10000.0, float(sim.radicals) / 10000.0], "color": Vic3Theme.GREEN if sim.loyalists >= sim.radicals else Vic3Theme.RED, "link": "concept:radicals"},
				],
				"links": [{"id": "concept:radicals", "label": "激进与效忠机制"}],
			}

	return {}


static func _build_good_tip(gid: String, sim) -> Dictionary:
	if not Data.GOODS.has(gid):
		return {}
	var gspec: Dictionary = Data.GOODS[gid]
	var gname: String = str(gspec.get("name", gid))
	var base_p: float = float(gspec.get("base", 20.0))
	var gstate: Dictionary = sim.goods.get(gid, {}) if sim.goods is Dictionary else {}
	var cur_p: float = float(gstate.get("price", base_p))
	var world_p: float = float(sim.world_prices.get(gid, base_p)) if sim.world_prices is Dictionary else base_p
	var diff_pct: float = ((cur_p - base_p) / maxf(base_p, 1.0)) * 100.0
	var sup: float = float(gstate.get("supply", 0.0))
	var dem: float = float(gstate.get("demand", 0.0))
	var bal: float = sup - dem
	var tar_lvl: int = int(sim.tariffs.get(gid, 0))
	var sub_val: int = int(sim.subventions.get(gid, 0)) if sim.subventions is Dictionary else 0

	var top_rid: String = ""
	var top_lvl: int = 0
	var prod_bid: String = ""
	for bid in Data.BUILDINGS:
		var out_d: Dictionary = Data.BUILDINGS[bid].get("out", {})
		if out_d.has(gid):
			prod_bid = str(bid)
			for rid_v in sim.owners:
				if str(sim.owners[rid_v]) != str(sim.player):
					continue
				var lv: int = int(sim.buildings.get(str(rid_v), {}).get(bid, 0))
				if lv > top_lvl:
					top_lvl = lv
					top_rid = str(rid_v)

	var rows: Array = [
		{"label": "基准价 / 国内市价 / 世界价", "value": "£%.1f → £%.1f (%+.0f%%) · 世价 £%.1f" % [base_p, cur_p, diff_pct, world_p], "color": Vic3Theme.RED if diff_pct >= 25.0 else (Vic3Theme.GREEN if diff_pct <= -15.0 else Vic3Theme.BRASS_BRIGHT), "link": ""},
		{"label": "国内供给 / 需求 / 净额", "value": "%.0f / %.0f (%+.0f)" % [sup, dem, bal], "color": Vic3Theme.GREEN if bal >= 0.0 else Vic3Theme.RED, "link": ""},
		{"label": "现行关税 / 补贴", "value": "档位 %d · 补贴%s" % [tar_lvl, "开启" if sub_val != 0 else "关闭"], "color": Vic3Theme.AMBER if sub_val != 0 else Vic3Theme.TEXT_BODY, "link": "concept:tariffs"},
	]
	if top_rid != "":
		var rname: String = str(sim.regions_meta.get(top_rid, {}).get("name", top_rid))
		rows.append({"label": "国内主产州", "value": "%s (Lv.%d)" % [rname, top_lvl], "color": Vic3Theme.ENTITY_CYAN, "link": "entity:state:" + top_rid, "entity": {"type": "state", "id": top_rid}})

	var links: Array = [
		{"id": "concept:tariffs", "label": "关税与补贴"},
		{"id": "entity:good:" + gid, "label": "商品详情 ▸", "entity": {"type": "good", "id": gid}},
	]
	if prod_bid != "":
		links.append({"id": "entity:build_lens:" + prod_bid, "label": "地图扩产 ▸", "entity": {"type": "build_lens", "id": prod_bid}})

	return {
		"title": "%s  £%.1f (%+.0f%%)" % [gname, cur_p, diff_pct],
		"subtitle": "分类: %s · 基准价 £%.1f" % [str(gspec.get("cat", "商品")), base_p],
		"accent": Vic3Theme.RED if diff_pct >= 30.0 else (Vic3Theme.GREEN if diff_pct <= -15.0 else Vic3Theme.BRASS_BRIGHT),
		"body": "市价随国内买卖订单缺口在基准价的 ±75% 区间浮动；严重短缺（+50% 以上）会触发下游工厂缺料减产惩罚。",
		"rows": rows,
		"links": links,
	}


static func _find_law_group(gid: String) -> Dictionary:
	for lg_v in Data.LAW_GROUPS:
		var lg: Dictionary = lg_v
		if str(lg.get("id", "")) == gid:
			return lg
	return {}


static func _build_law_group_tip(gid: String, sim) -> Dictionary:
	var gspec: Dictionary = _find_law_group(gid)
	if gspec.is_empty():
		return {}
	var cur_law: String = ""
	for lid_v in sim.passed_laws:
		var lid_s: String = str(lid_v)
		if Data.LAWS.has(lid_s) and str(Data.LAWS[lid_s].get("law_group", "")) == gid:
			cur_law = lid_s
			break
	var lspec: Dictionary = Data.LAWS.get(cur_law, {})
	var avail_cnt: int = 0
	for lid in Data.LAWS:
		if str(Data.LAWS[lid].get("law_group", "")) == gid and str(lid) != cur_law:
			var req_t: String = str(Data.LAWS[lid].get("tech", ""))
			if req_t == "" or req_t in sim.completed_tech:
				avail_cnt += 1
	var rows: Array = [
		{"label": "现行法典", "value": str(lspec.get("name", cur_law if cur_law != "" else "未立项")), "color": Vic3Theme.TEXT_TITLE, "link": "tip:law:" + cur_law if cur_law != "" else ""},
		{"label": "可替换候选法案", "value": "%d 项已解锁" % avail_cnt, "color": Vic3Theme.GREEN if avail_cnt > 0 else Vic3Theme.TEXT_MUTED, "link": ""},
	]
	return {
		"title": str(gspec.get("name", gid)),
		"subtitle": "%s · 宪政法典槽位" % str(gspec.get("cat", "国家法典")),
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": str(lspec.get("desc", "点击此槽位展开本组全部候选法案与议会支持/受阻率明细。")),
		"rows": rows,
		"links": [
			{"id": "concept:law_enactment", "label": "立法审议机制"},
			{"id": "entity:law_group:" + gid, "label": "展开候选法案 ▸", "entity": {"type": "law_group", "id": gid}},
		],
	}


static func _pct_norm(v: float) -> int:
	return int(round(v))


static func _build_law_tip(lid: String, sim) -> Dictionary:
	if not Data.LAWS.has(lid):
		return {}
	var lspec: Dictionary = Data.LAWS[lid]
	var is_active: bool = lid in sim.passed_laws
	var rows: Array = []
	if sim.has_method("law_enactment_chances") and not is_active:
		var ch: Dictionary = sim.law_enactment_chances(lid)
		var succ: int = _pct_norm(float(ch.get("success", 0.0)))
		var adv: int = _pct_norm(float(ch.get("advance", 0.0)))
		var stall: int = _pct_norm(float(ch.get("stall", 0.0)))
		rows.append({"label": "预计通过 / 推进 / 受阻", "value": "%d%% / %d%% / %d%%" % [succ, adv, stall], "color": Vic3Theme.GREEN if succ >= stall else Vic3Theme.RED, "link": "concept:law_enactment"})
	var req_t: String = str(lspec.get("tech", ""))
	if req_t != "":
		var has_t: bool = req_t in sim.completed_tech
		rows.append({"label": "前置科技要求", "value": str(Data.TECHS.get(req_t, {}).get("name", req_t)) + (" ✓" if has_t else " ✗"), "color": Vic3Theme.GREEN if has_t else Vic3Theme.RED, "link": "tip:tech:" + req_t})
	var sup_igs: Array[String] = []
	var lead_ig: String = str(lspec.get("group", ""))
	if lead_ig != "":
		sup_igs.append(lead_ig)
	for b_ig in Array(lspec.get("backers", [])):
		var bs: String = str(b_ig)
		if bs != "" and not (bs in sup_igs):
			sup_igs.append(bs)
	var opp_igs: Array[String] = []
	for o_ig in Array(lspec.get("oppose", [])):
		opp_igs.append(str(o_ig))
	if not sup_igs.is_empty():
		rows.append({"label": "赞成利益集团", "value": "、".join(sup_igs.slice(0, 4)), "color": Vic3Theme.GREEN, "link": "concept:clout"})
	if not opp_igs.is_empty():
		rows.append({"label": "反对利益集团", "value": "、".join(opp_igs.slice(0, 4)), "color": Vic3Theme.RED, "link": "concept:approval"})
	var lg_spec: Dictionary = _find_law_group(str(lspec.get("law_group", "")))
	return {
		"title": "%s%s" % [str(lspec.get("name", lid)), " 【现行】" if is_active else ""],
		"subtitle": "所属法典: %s" % str(lg_spec.get("name", lspec.get("category", ""))),
		"accent": Vic3Theme.GREEN if is_active else Vic3Theme.BRASS_BRIGHT,
		"body": str(lspec.get("desc", "")),
		"rows": rows,
		"links": [{"id": "concept:law_enactment", "label": "三阶段立法"}, {"id": "concept:legitimacy", "label": "合法性要求"}],
	}


static func _build_active_reform_tip(sim) -> Dictionary:
	var lid: String = str(sim.reform)
	if lid == "" or not Data.LAWS.has(lid):
		return {}
	var lspec: Dictionary = Data.LAWS[lid]
	var stage_names := ["一读立项", "委员会审议", "最终表决"]
	var st_idx: int = clampi(int(sim.reform_stage), 0, 2)
	var ch: Dictionary = sim.law_enactment_chances(lid) if sim.has_method("law_enactment_chances") else {}
	var succ: int = _pct_norm(float(ch.get("success", 25.0)))
	var stall: int = _pct_norm(float(ch.get("stall", 15.0)))
	var setbacks: int = int(sim.reform_stalls) if sim.get("reform_stalls") != null else 0
	return {
		"title": "正在审议: %s" % str(lspec.get("name", lid)),
		"subtitle": "阶段 %d/3 (%s) · 挫折 %d/3" % [st_idx + 1, stage_names[st_idx], setbacks],
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": str(lspec.get("desc", "")),
		"rows": [
			{"label": "当前进度", "value": "%.0f%%" % clampf(float(sim.reform_progress), 0.0, 100.0), "color": Vic3Theme.BLUE, "link": ""},
			{"label": "通过率 / 受阻率", "value": "%d%% / %d%%" % [succ, stall], "color": Vic3Theme.GREEN if succ >= stall else Vic3Theme.RED, "link": "concept:law_enactment"},
			{"label": "累计挫折", "value": "%d / 3 次" % setbacks, "color": Vic3Theme.RED if setbacks >= 2 else Vic3Theme.AMBER, "link": ""},
		],
		"links": [
			{"id": "concept:law_enactment", "label": "立法机制"},
			{"id": "entity:panel:politics_laws", "label": "前往法典 ▸", "entity": {"type": "panel", "id": "politics_laws"}},
		],
	}


static func _build_ig_tip(ig_name: String, sim) -> Dictionary:
	var ig: Dictionary = {}
	if sim.get("groups") is Array:
		for g_v in sim.groups:
			var gd: Dictionary = g_v
			if str(gd.get("name", "")) == ig_name:
				ig = gd
				break
	if ig.is_empty():
		for gs_v in Data.GROUPS:
			var gsd: Dictionary = gs_v
			if str(gsd.get("name", "")) == ig_name:
				ig = gsd
				break
	if ig.is_empty():
		return {}
	var clout_pct: float = float(ig.get("clout", 0.0))
	var appr: int = int(sim.effective_ig_approval(ig_name)) if sim.has_method("effective_ig_approval") else int(ig.get("approval", 0))
	var in_gov: bool = ig_name in sim.government_igs
	var tier_lbl: String = "强势" if clout_pct >= 20.0 else ("边缘化" if clout_pct < 5.0 else "有影响力")
	return {
		"title": "%s (%s)" % [ig_name, "在朝执政" if in_gov else "在野"],
		"subtitle": "政治势力 %.1f%% 【%s】 · 好感 %+d" % [clout_pct, tier_lbl, appr],
		"accent": Vic3Theme.BRASS_BRIGHT if in_gov else Vic3Theme.BLUE,
		"body": str(ig.get("desc", "国内重要政治利益集团，通过支持者的财富与选票影响政府合法性与议会立法。")),
		"rows": [
			{"label": "势力份额", "value": "%.1f%% (%s)" % [clout_pct, tier_lbl], "color": Vic3Theme.BRASS_BRIGHT, "link": "concept:clout"},
			{"label": "好感态度", "value": "%+d (%s)" % [appr, "效忠" if appr >= 5 else ("不满" if appr <= -5 else "中立")], "color": Vic3Theme.GREEN if appr >= 5 else (Vic3Theme.RED if appr <= -5 else Vic3Theme.TEXT_BODY), "link": "concept:approval"},
		],
		"links": [
			{"id": "concept:clout", "label": "势力计算"},
			{"id": "entity:ig:" + ig_name, "label": "集团详情 ▸", "entity": {"type": "ig", "id": ig_name}},
		],
	}


static func _build_country_tip(cid: String, sim) -> Dictionary:
	if not sim.countries.has(cid):
		return {}
	var c: Dictionary = sim.countries[cid]
	var cname: String = sim.country_name(cid)
	var rel: int = int(sim.relations.get(cid, 0))
	var att: String = str(sim.country_attitude(cid)) if sim.has_method("country_attitude") else "中立"
	var gdp_v: float = Vic3Theme.country_gdp_pounds(sim, cid)
	var pop_v: float = float(sim.country_pop(cid)) if sim.has_method("country_pop") else float(c.get("population", 0.0))
	var prest: int = int(sim.country_prestige(cid)) if sim.has_method("country_prestige") else int(c.get("prestige", 0))
	return {
		"title": "%s (%s)" % [cname, cid],
		"subtitle": "外交态度: %s · 双边关系 %+d" % [att, rel],
		"accent": Vic3Theme.GREEN if rel >= 25 else (Vic3Theme.RED if rel <= -25 else Vic3Theme.BRASS_BRIGHT),
		"body": "点击天青色链接打开该国概览，查看外交条约、势力杠杆、领土与可执行的外交行动。",
		"rows": [
			{"label": "国内生产总值 / 人口", "value": "%s · %s" % [UITheme.money(gdp_v), Vic3Theme.pop_str(pop_v)], "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
			{"label": "国家威望", "value": "%d" % prest, "color": Vic3Theme.BLUE, "link": "tip:prestige"},
			{"label": "双边关系", "value": "%+d (%s)" % [rel, att], "color": Vic3Theme.GREEN if rel >= 20 else (Vic3Theme.RED if rel <= -20 else Vic3Theme.TEXT_BODY), "link": ""},
		],
		"links": [
			{"id": "entity:country:" + cid, "label": "检视该国 ▸", "entity": {"type": "country", "id": cid}},
			{"id": "concept:diplomatic_play", "label": "外交博弈"},
		],
	}


static func _build_decree_tip(did: String, sim) -> Dictionary:
	var dspec: Dictionary = Data.DECREES.get(did, {})
	if dspec.is_empty():
		return {}
	var active_cnt: int = 0
	for rid in sim.region_decrees:
		if did in Array(sim.region_decrees[rid]):
			active_cnt += 1
	return {
		"title": str(dspec.get("name", did)),
		"subtitle": "权威消耗: %d · 全国已颁布 %d 州" % [int(dspec.get("authority", 100)), active_cnt],
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": str(dspec.get("desc", "对指定州域颁布持续性行政政令，提升局部产业、基建、识字或移民引力。")),
		"rows": [
			{"label": "生效状态", "value": "已覆盖 %d 个本国州" % active_cnt, "color": Vic3Theme.GREEN if active_cnt > 0 else Vic3Theme.TEXT_MUTED, "link": ""},
		],
		"links": [{"id": "concept:decrees", "label": "政令机制"}],
	}


static func _build_colony_tip(rid: String, sim) -> Dictionary:
	var rmeta: Dictionary = sim.regions_meta.get(rid, {})
	var sum_c: Dictionary = DiplomacyEngine.state_colony_summary(sim, rid)
	var in_col: bool = not (sum_c.get("active_rids", []) as Array).is_empty()
	var st_name: String = str(sum_c.get("state_name", rmeta.get("name", rid)))
	var sibs: Array[String] = DiplomacyEngine.colonizable_state_siblings(sim, rid)
	var parts_n: int = int(sum_c.get("parts_count", 0)) if in_col else maxi(1, sibs.size())
	var prog: float = float(sum_c.get("progress", 0.0)) if in_col else 0.0
	var rows: Array = [
		{"label": "整州范围", "value": "%s（%d 处部落地）" % [st_name, parts_n] if parts_n > 1 else st_name, "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
		{"label": "地形 / 资源", "value": "%s · %s" % [str(rmeta.get("terrain", "平原")), str(rmeta.get("resource", "-"))], "color": Vic3Theme.TEXT_BODY, "link": ""},
	]
	if in_col:
		rows.append({"label": "全州微地块", "value": "已占 %d / %d 格" % [int(sum_c.get("claimed_provinces", 0)), int(sum_c.get("total_provinces", 0))], "color": Vic3Theme.GREEN, "link": ""})
	return {
		"title": "整州殖民目标: %s" % st_name,
		"subtitle": "全州拓殖进度: %.1f%%" % prog if in_col else "未建制可拓殖完整州域（一键全州推进）",
		"accent": Vic3Theme.GREEN,
		"body": "一次发起殖民即可覆盖该完整州内所有可通行未建制部落地，自动沿边界逐格推进并最终整州并入版图。",
		"rows": rows,
		"links": [{"id": "concept:colonization", "label": "殖民速度与疟疾"}],
	}


static func _build_lens_tip(lens_id: String) -> Dictionary:
	var meta := {
		"production": ["生产透镜", "选择建筑后直接在地图左键建造（Shift+左键建造 5 级）"],
		"political": ["政治透镜", "选择政令后直接在地图点击本国地区颁布或撤销"],
		"diplomatic": ["外交透镜", "直接在地图点选他国或未建制领地开展外交与殖民"],
		"military": ["军事透镜", "在地图直接查看前线与海区并指挥部队进军"],
		"trade": ["贸易透镜", "查看市场通达、进出口航线与关税策略"],
	}
	var item: Array = meta.get(lens_id, ["地图透镜", "在地图上直接执行快捷操作"])
	return {
		"title": str(item[0]),
		"subtitle": "地图快捷透镜",
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": str(item[1]),
		"rows": [],
		"links": [{"id": "concept:lenses", "label": "透镜说明"}],
	}


static func _build_map_mode_tip(mode_id: String) -> Dictionary:
	var meta := {
		"political": ["政治版图", "按主权归属与宗主关系清晰展示各国疆域"],
		"gdp": ["GDP 产值地图", "按地区年化产值着色，一目了然定位工业核心区"],
		"population": ["人口密度地图", "展示全球各地区人口规模与稠密分布"],
		"sol": ["生活水平地图", "绿色富足、红褐困顿，直观排查各地民生短板"],
		"industry": ["工业与资源地图", "展示现代产业集中度与矿产资源分布"],
		"trade": ["市场与航运地图", "展示市场通达率与全球跨洋贸易航线"],
		"culture": ["主体文化地图", "按各地区主体文化着色展示民族分布"],
		"religion": ["主体信仰地图", "展示各地区主要宗教分布格局"],
		"diplomacy": ["外交态度地图", "以本国视角展示盟友、宿敌、属国与潜在冲突区"],
		"infamy": ["国际局势与恶名地图", "高亮高恶名扩张大国与热点冲突战区"],
		"migration": ["移民引力地图", "高亮高移民吸引力地区与活跃移民潮"],
		"value": ["地区综合估值地图", "综合评估各地战略、税收与资源开发价值"],
	}
	var item: Array = meta.get(mode_id, ["地图模式", "切换地图数据图层"])
	return {
		"title": str(item[0]),
		"subtitle": "地图模式（支持锁定图层）",
		"accent": Vic3Theme.ENTITY_CYAN,
		"body": str(item[1]),
		"rows": [],
		"links": [{"id": "concept:map_modes", "label": "地图模式与锁定"}],
	}


static func _build_strait_tip(strait_id: String, sim) -> Dictionary:
	var d: Dictionary = sim.get_strait_detail(strait_id) if sim != null and sim.has_method("get_strait_detail") else {}
	if d.is_empty():
		return {}
	var rows: Array = [
		{"label": "现行体制", "value": str(d.get("policy_name", "标准航税征管")), "color": Vic3Theme.BRASS_BRIGHT, "link": ""},
		{"label": "每周过境运量", "value": "%.0f 船次" % float(d.get("traffic", 0.0)), "color": Vic3Theme.TEXT_TITLE, "link": ""},
		{"label": "我方周航税", "value": ("+£ %.0f/周" % float(d.get("player_income", 0.0))) if bool(d.get("player_controls", false)) else "未控制岸线", "color": Vic3Theme.GREEN if bool(d.get("player_controls", false)) else Vic3Theme.TEXT_MUTED, "link": ""},
	]
	for b_v in d.get("banks", []):
		var bk: Dictionary = b_v
		rows.append({"label": str(bk.get("region_name", "")), "value": str(bk.get("owner_name", "")), "color": Vic3Theme.TEXT_BODY, "link": ""})
	return {
		"title": "%s（左键展开详情）" % str(d.get("short_name", d.get("name", strait_id))),
		"subtitle": str(d.get("convention", "国际海峡")),
		"accent": Vic3Theme.BRASS_BRIGHT,
		"body": str(d.get("desc", "")) + "\n商船：" + str(d.get("merchant_rule", "")),
		"rows": rows,
		"links": [],
	}

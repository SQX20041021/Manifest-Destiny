extends RefCounted
## Core economic tables, scenario registry, and world geometry cache loader.

const ScenariosData = preload("res://scripts/data/scenarios_data.gd")
const EmpireData = preload("res://scripts/data/empire_data.gd")
const CultureColors = preload("res://scripts/data/culture_colors.gd")

const AGITATORS := EmpireData.AGITATORS
const BLOC_IDENTITIES := EmpireData.BLOC_IDENTITIES
const BLOC_PRINCIPLES := EmpireData.BLOC_PRINCIPLES
const JOURNAL_ENTRIES := EmpireData.JOURNAL_ENTRIES
const DECISIONS := EmpireData.DECISIONS
const HISTORICAL_RULERS := EmpireData.HISTORICAL_RULERS
const HISTORICAL_COMMANDERS := EmpireData.HISTORICAL_COMMANDERS
const HISTORICAL_IG_LEADERS := EmpireData.HISTORICAL_IG_LEADERS
const CAPITAL_REGIONS := ScenariosData.CAPITAL_REGIONS
const RELATION_SEEDS := ScenariosData.RELATION_SEEDS
const INITIAL_DIPLOMACY := ScenariosData.INITIAL_DIPLOMACY
const INITIAL_BLOCS := ScenariosData.INITIAL_BLOCS
const COUNTRY_SCENARIOS := ScenariosData.COUNTRY_SCENARIOS
const ERA_MILESTONES := EmpireData.ERA_MILESTONES
const EVENTS := EmpireData.EVENTS

const SUBJECT_TYPES := {
	"protectorate": {"id": "protectorate", "tier": 0, "name": "保护国", "overlord_color": false, "tribute_rate": 0.40, "ld_base": 28.0, "desc": "保有独立外交与本土涂色，缴纳轻额岁贡"},
	"dominion": {"id": "dominion", "tier": 1, "name": "自治领", "overlord_color": true, "tribute_rate": 0.75, "ld_base": 36.0, "desc": "享有自治议会与本土税制，地图涂色随宗主国统一"},
	"colony": {"id": "colony", "tier": 2, "name": "殖民领", "overlord_color": true, "tribute_rate": 1.10, "ld_base": 44.0, "desc": "由宗主派驻总督或特许公司管辖，地图涂色随宗主国统一"},
	"vassal": {"id": "vassal", "tier": 3, "name": "附属国", "overlord_color": true, "tribute_rate": 1.45, "ld_base": 52.0, "desc": "受宗主严密控制并高额纳贡（涂色随宗主国），忠诚稳固后可和平兼并"},
}
const SUBJECT_TIER_ORDER := ["protectorate", "dominion", "colony", "vassal"]

const GOODS := {
	"grain": {"name":"谷物", "base":20.0, "need":110.0, "color":"d6b768", "icon":"farm"},
	"wood": {"name":"木材", "base":20.0, "need":7.0, "color":"9cab75", "icon":"tree"},
	"coal": {"name":"煤炭", "base":25.0, "need":6.5, "color":"858580", "icon":"mine"},
	"iron": {"name":"铁", "base":35.0, "need":1.2, "color":"aaa9a3", "icon":"mine"},
	"copper": {"name":"铜", "base":40.0, "need":1.2, "color":"c88a59", "icon":"mine"},
	"tools": {"name":"工具", "base":45.0, "need":3.5, "color":"95adb4", "icon":"factory"},
	"fabric": {"name":"织物", "base":20.0, "need":5.5, "color":"cebf98", "icon":"farm"},
	"clothes": {"name":"衣物", "base":30.0, "need":25.0, "color":"b59dc1", "icon":"population"},
	"steel": {"name":"钢", "base":50.0, "need":1.8, "color":"9baab9", "icon":"factory"},
	"engines": {"name":"发动机", "base":65.0, "need":0.2, "color":"b2a47b", "icon":"rail"},
	"arms": {"name":"轻武器", "base":60.0, "need":0.0, "color":"b59477", "icon":"military"},
	"ships": {"name":"帆船", "base":60.0, "need":0.0, "color":"7badae", "icon":"ship"},
	"fish": {"name":"鱼类", "base":20.0, "need":15.0, "color":"8fb6c4", "icon":"ship"},
	"livestock": {"name":"牲畜", "base":25.0, "need":16.0, "color":"c0a080", "icon":"farm"},
	"fruit": {"name":"水果", "base":25.0, "need":5.0, "color":"c9a05a", "icon":"farm"},
	"wine": {"name":"葡萄酒", "base":45.0, "need":2.2, "color":"a06a7a", "icon":"farm"},
	"sugar": {"name":"糖", "base":30.0, "need":4.5, "color":"e0d8c0", "icon":"farm"},
	"coffee": {"name":"咖啡", "base":40.0, "need":2.2, "color":"8a6a4a", "icon":"farm"},
	"tea": {"name":"茶", "base":40.0, "need":2.2, "color":"9ab06a", "icon":"farm"},
	"tobacco": {"name":"烟草", "base":40.0, "need":2.5, "color":"a08a5a", "icon":"farm"},
	"dye": {"name":"染料", "base":40.0, "need":2.0, "color":"7a8ac0", "icon":"farm"},
	"silk": {"name":"丝绸", "base":60.0, "need":1.2, "color":"d0c0e0", "icon":"farm"},
	"porcelain": {"name":"瓷器", "base":55.0, "need":1.0, "color":"c0d0e0", "icon":"factory"},
	"glass": {"name":"玻璃", "base":40.0, "need":4.2, "color":"a0c0c0", "icon":"factory"},
	"paper": {"name":"纸张", "base":30.0, "need":2.2, "color":"d8d0b8", "icon":"book"},
	"furniture": {"name":"家具", "base":35.0, "need":6.5, "color":"b09060", "icon":"factory"},
	"liquor": {"name":"烈酒", "base":30.0, "need":6.5, "color":"c0a060", "icon":"farm"},
	"lead": {"name":"铅", "base":35.0, "need":0.5, "color":"909098", "icon":"mine"},
	"sulfur": {"name":"硫磺", "base":35.0, "need":0.5, "color":"c8c060", "icon":"mine"},
	"ammunition": {"name":"弹药", "base":50.0, "need":0.0, "color":"b09070", "icon":"military"},
	"artillery": {"name":"火炮", "base":75.0, "need":0.0, "color":"a08868", "icon":"military"},
	"steamers": {"name":"蒸汽船", "base":80.0, "need":0.0, "color":"7a9aaa", "icon":"ship"},
	"rubber": {"name":"橡胶", "base":50.0, "need":0.0, "color":"6a6a5a", "icon":"tree"},
	"oil": {"name":"石油", "base":50.0, "need":0.0, "color":"5a5a50", "icon":"mine"},
	"electricity": {"name":"电力", "base":60.0, "need":0.0, "color":"e0d080", "icon":"gear"},
	"automobiles": {"name":"汽车", "base":100.0, "need":0.0, "color":"9aa0b0", "icon":"rail"},
	"fertilizer": {"name":"化肥", "base":30.0, "need":0.0, "color":"8da66e", "icon":"farm"},
	"explosives": {"name":"炸药", "base":50.0, "need":0.0, "color":"c67a58", "icon":"cannon"},
	"opium": {"name":"鸦片", "base":50.0, "need":0.35, "color":"a67294", "icon":"farm"},
	"fine_art": {"name":"艺术品", "base":180.0, "need":0.10, "color":"d8be7c", "icon":"crown"},
	"telephones": {"name":"电话机", "base":70.0, "need":0.0, "color":"7fa8be", "icon":"gear"},
	"radios": {"name":"收音机", "base":80.0, "need":0.0, "color":"988ec2", "icon":"globe"},
	"groceries": {"name":"加工食品", "base":30.0, "need":3.5, "color":"d4a56a", "icon":"farm"}
}

const _GOOD_NAME_FALLBACKS := {
	"luxury_goods": "奢侈品",
	"luxury_clothes": "高档衣物",
	"luxury_furniture": "精致家具",
	"cotton": "棉花",
	"hardwood": "硬木",
	"meat": "肉类",
}

static func good_display_name(gid: String) -> String:
	if GOODS.has(gid):
		return str(GOODS[gid].get("name", gid))
	if _GOOD_NAME_FALLBACKS.has(gid):
		return str(_GOOD_NAME_FALLBACKS[gid])
	return gid

const CONSTRUCTION_PM_CP := {
	"basic": 2.0,
	"steam": 5.0,
	"electric": 10.0,
	"assembly": 15.0,
}

const BUILDINGS := {
	"farm": {"name":"小麦农场", "group":"农业", "desc":"粮食供应与农村就业。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"grain":65.0}, "input":{}, "icon":"farm", "tech":""},
	"rice_farm": {"name":"水稻农场", "group":"农业", "desc":"东亚、南亚高产水田粮食基地。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"grain":74.0}, "input":{}, "icon":"farm", "tech":""},
	"maize_farm": {"name":"玉米农场", "group":"农业", "desc":"美洲与热带高产杂粮与烈酒原料田。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"grain":64.0,"liquor":2.0}, "input":{}, "icon":"farm", "tech":""},
	"millet_farm": {"name":"粟米农场", "group":"农业", "desc":"干旱与半干旱农牧地带主粮农场。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"grain":62.0}, "input":{}, "icon":"farm", "tech":""},
	"rye_farm": {"name":"黑麦农场", "group":"农业", "desc":"北欧与东欧耐寒主粮并兼产烈酒。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"grain":62.0,"liquor":3.0}, "input":{}, "icon":"farm", "tech":""},
	"logging": {"name":"伐木营地", "group":"农业", "desc":"为工业和建设提供木材。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":3500, "out":{"wood":45.0}, "input":{}, "icon":"tree", "tech":""},
	"cotton": {"name":"棉花种植园", "group":"农业", "desc":"纺织工业的原料来源。", "cost":2600, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"fabric":50.0}, "input":{}, "icon":"farm", "tech":""},
	"banana_plantation": {"name":"香蕉种植园", "group":"农业", "desc":"热带经济果园，出口大量鲜果。", "cost":2600, "cp_cost":200, "weeks":8, "jobs":4500, "out":{"fruit":48.0}, "input":{}, "icon":"farm", "tech":""},
	"coal": {"name":"煤矿", "group":"工业", "desc":"蒸汽动力与钢铁工业的燃料。", "cost":5600, "cp_cost":400, "weeks":16, "jobs":5000, "out":{"coal":36.0}, "input":{}, "icon":"mine", "tech":""},
	"iron": {"name":"铁矿", "group":"工业", "desc":"为工具与钢材供应原料。", "cost":6000, "cp_cost":400, "weeks":16, "jobs":5000, "out":{"iron":34.0}, "input":{}, "icon":"mine", "tech":""},
	"copper": {"name":"铜矿", "group":"工业", "desc":"机械、军工与电气化的重要原料。", "cost":6000, "cp_cost":400, "weeks":16, "jobs":4500, "out":{"copper":30.0}, "input":{}, "icon":"mine", "tech":""},
	"gold_fields": {"name":"露天淘金场", "group":"工业", "desc":"砂金矿脉直接向国库铸造黄金正货并吸引移民。", "cost":3200, "cp_cost":200, "weeks":8, "jobs":4000, "out":{}, "input":{}, "minting":2600.0, "icon":"coin", "tech":""},
	"gold_mine": {"name":"深井金矿", "group":"工业", "desc":"机械化深井金矿，稳定铸造高额国库铸币收入并补充黄金储备。", "cost":8000, "cp_cost":400, "weeks":16, "jobs":5000, "out":{}, "input":{"tools":6.0,"coal":5.0}, "minting":4200.0, "icon":"coin", "tech":"atmospheric_engine"},
	"silver_mine": {"name":"银矿", "group":"工业", "desc":"开采辉银与方铅银矿并铸造白银正货，充实国库铸币收入与白银储备。", "cost":7600, "cp_cost":400, "weeks":16, "jobs":4800, "out":{}, "input":{}, "minting":3400.0, "icon":"coin", "tech":""},
	"tools": {"name":"工具厂", "group":"工业", "desc":"生产工具，提高全国各行业效率。", "cost":8500, "cp_cost":600, "weeks":24, "jobs":4500, "out":{"tools":38.0}, "input":{"wood":12.0,"iron":16.0}, "icon":"factory", "tech":""},
	"textile": {"name":"纺织厂", "group":"工业", "desc":"将织物加工为居民购买的衣物。", "cost":8500, "cp_cost":600, "weeks":24, "jobs":5000, "out":{"clothes":46.0}, "input":{"fabric":20.0,"tools":4.0}, "icon":"factory", "tech":""},
	"food_industries": {"name":"食品厂", "group":"工业", "desc":"以谷物、渔产与糖加工制成罐头和精制食品。", "cost":8500, "cp_cost":600, "weeks":24, "jobs":4200, "out":{"groceries":48.0,"liquor":4.0}, "input":{"grain":22.0,"fish":6.0,"sugar":6.0,"iron":3.0}, "icon":"factory", "tech":""},
	"steel": {"name":"炼钢厂", "group":"工业", "desc":"把煤与铁转化为工业钢材。", "cost":12000, "cp_cost":800, "weeks":32, "jobs":5000, "out":{"steel":42.0}, "input":{"iron":24.0,"coal":16.0}, "icon":"factory", "tech":""},
	"engines": {"name":"机械厂", "group":"工业", "desc":"为铁路供应蒸汽发动机。", "cost":13000, "cp_cost":800, "weeks":32, "jobs":4000, "out":{"engines":30.0}, "input":{"steel":14.0,"copper":5.0,"tools":6.0}, "icon":"rail", "tech":"mechanization"},
	"arms": {"name":"兵工厂", "group":"工业", "desc":"军队的本土装备供应。", "cost":9500, "cp_cost":600, "weeks":24, "jobs":4000, "out":{"arms":24.0}, "input":{"iron":12.0,"copper":4.0,"tools":3.0}, "icon":"military", "tech":""},
	"shipyard": {"name":"造船厂", "group":"工业", "desc":"贸易船队与海军的物质基础。", "cost":9500, "cp_cost":600, "weeks":24, "jobs":5000, "out":{"ships":28.0}, "input":{"wood":26.0,"fabric":10.0,"tools":5.0}, "icon":"ship", "tech":""},
	"rail": {"name":"铁路", "group":"基建", "desc":"提供25基础设施，改善地区市场接入。", "cost":12000, "cp_cost":400, "weeks":16, "jobs":3000, "out":{}, "input":{"engines":5.0,"coal":10.0}, "icon":"rail", "tech":"railways"},
	"port": {"name":"港口", "group":"基建", "desc":"基础设施+10，并提供受寒冷影响的海运能力。", "cost":6000, "cp_cost":400, "weeks":16, "jobs":3000, "out":{}, "input":{"ships":5.0,"wood":5.0}, "icon":"ship", "tech":""},
	"trade_center": {"name":"贸易中心", "group":"基建", "desc":"商人自动进出口，政府制定关税。", "cost":5500, "cp_cost":400, "weeks":16, "jobs":2500, "out":{}, "input":{}, "icon":"market", "tech":""},
	"construction": {"name":"建造部门", "group":"基建", "desc":"提供每周建造点上限（木构+2/铁架+5/钢架+10/电弧焊+15），施工时消耗建材。", "cost":4000, "cp_cost":200, "weeks":8, "jobs":4000, "out":{}, "input":{}, "icon":"factory", "tech":""},
	"urban_center": {"name":"城镇中心", "group":"基建", "desc":"商业集市、市政照明与市井作坊枢纽，吸纳店主文员并提供日常餐饮衣饰服务。", "cost":2500, "cp_cost":100, "weeks":4, "jobs":3200, "out":{"groceries":8.0,"clothes":3.0}, "input":{"coal":3.0,"wood":3.0,"grain":4.0}, "icon":"market", "tech":""},
	"manor_house": {"name":"庄园府", "group":"基建", "desc":"地主贵族庄园地产枢纽，汇集农业地租资本并向私人投资池注入资金。", "cost":4000, "cp_cost":200, "weeks":8, "jobs":1200, "out":{}, "input":{"furniture":2.0,"wine":2.0}, "icon":"politics", "tech":""},
	"financial_district": {"name":"金融交易所", "group":"基建", "desc":"近代资本与银行金融街区，倍增工商业股息收益与私人投资积累。", "cost":9000, "cp_cost":400, "weeks":16, "jobs":1500, "out":{}, "input":{"paper":5.0}, "icon":"bank", "tech":"stock_exchange"},
	"conscription_center": {"name":"征兵中心", "group":"基建", "desc":"动员本州预备役步兵营，战时紧急扩充兵力规模。", "cost":2000, "cp_cost":100, "weeks":4, "jobs":1200, "out":{}, "input":{"arms":2.0}, "icon":"military", "tech":""},
	"fishing": {"name":"渔场", "group":"农业", "desc":"沿海蛋白质供应。", "cost":2400, "cp_cost":200, "weeks":8, "jobs":3000, "out":{"fish":36.0}, "input":{}, "icon":"ship", "tech":""},
	"whaling": {"name":"捕鲸站", "group":"农业", "desc":"远洋捕鲸获取工业润滑鲸油与肉类食品。", "cost":2800, "cp_cost":200, "weeks":8, "jobs":3200, "out":{"oil":18.0,"fish":20.0}, "input":{"tools":3.0,"ships":3.0}, "icon":"ship", "tech":""},
	"ranch": {"name":"牧场", "group":"农业", "desc":"放牧牛羊，同时供应肉畜与毛皮织物原料。", "cost":2600, "cp_cost":200, "weeks":8, "jobs":3000, "out":{"livestock":22.0,"fabric":14.0}, "input":{}, "icon":"farm", "tech":""},
	"orchard": {"name":"果园", "group":"农业", "desc":"水果供应。", "cost":2500, "cp_cost":200, "weeks":8, "jobs":3000, "out":{"fruit":45.0}, "input":{}, "icon":"farm", "tech":""},
	"vineyard": {"name":"葡萄园", "group":"农业", "desc":"酿酒原料。", "cost":4500, "cp_cost":400, "weeks":16, "jobs":3000, "out":{"wine":30.0}, "input":{}, "icon":"farm", "tech":""},
	"sugar_plantation": {"name":"甘蔗种植园", "group":"农业", "desc":"热带糖料。", "cost":2600, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"sugar":45.0}, "input":{}, "icon":"farm", "tech":""},
	"coffee_plantation": {"name":"咖啡种植园", "group":"农业", "desc":"热带饮品作物。", "cost":2800, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"coffee":35.0}, "input":{}, "icon":"farm", "tech":""},
	"tea_plantation": {"name":"茶园", "group":"农业", "desc":"茶叶生产。", "cost":2800, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"tea":35.0}, "input":{}, "icon":"farm", "tech":""},
	"tobacco_plantation": {"name":"烟草种植园", "group":"农业", "desc":"烟草作物。", "cost":2600, "cp_cost":200, "weeks":8, "jobs":5000, "out":{"tobacco":35.0}, "input":{}, "icon":"farm", "tech":""},
	"dye_plantation": {"name":"染料种植园", "group":"农业", "desc":"纺织染料。", "cost":2800, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"dye":24.0}, "input":{}, "icon":"farm", "tech":""},
	"silk_plantation": {"name":"桑蚕园", "group":"农业", "desc":"丝绸原料。", "cost":3000, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"silk":25.0}, "input":{}, "icon":"farm", "tech":""},
	"rubber_plantation": {"name":"橡胶园", "group":"农业", "desc":"工业橡胶。", "cost":3600, "cp_cost":200, "weeks":8, "jobs":4000, "out":{"rubber":30.0}, "input":{"tools":3.0}, "icon":"tree", "tech":"electricity"},
	"porcelain_kiln": {"name":"瓷窑", "group":"工业", "desc":"瓷器与高级消费品。", "cost":8000, "cp_cost":600, "weeks":24, "jobs":3500, "out":{"porcelain":26.0}, "input":{"coal":8.0,"tools":3.0}, "icon":"factory", "tech":""},
	"glassworks": {"name":"玻璃厂", "group":"工业", "desc":"玻璃与容器。", "cost":8000, "cp_cost":600, "weeks":24, "jobs":3500, "out":{"glass":32.0}, "input":{"coal":8.0,"tools":3.0}, "icon":"factory", "tech":""},
	"paper_mill": {"name":"造纸厂", "group":"工业", "desc":"纸张支撑行政与教育。", "cost":7500, "cp_cost":600, "weeks":24, "jobs":3500, "out":{"paper":36.0}, "input":{"wood":15.0,"tools":3.0}, "icon":"book", "tech":""},
	"furniture_workshop": {"name":"家具厂", "group":"工业", "desc":"木料加工为家具。", "cost":8000, "cp_cost":600, "weeks":24, "jobs":3500, "out":{"furniture":32.0}, "input":{"wood":14.0,"tools":3.0}, "icon":"factory", "tech":""},
	"distillery": {"name":"酿酒厂", "group":"工业", "desc":"谷物蒸馏为烈酒。", "cost":7500, "cp_cost":600, "weeks":24, "jobs":3000, "out":{"liquor":36.0}, "input":{"grain":22.0,"glass":3.0}, "icon":"factory", "tech":""},
	"lead_mine": {"name":"铅矿", "group":"工业", "desc":"弹药与工业原料。", "cost":6000, "cp_cost":400, "weeks":16, "jobs":4500, "out":{"lead":30.0}, "input":{}, "icon":"mine", "tech":""},
	"sulfur_mine": {"name":"硫磺矿", "group":"工业", "desc":"火药与化工。", "cost":6000, "cp_cost":400, "weeks":16, "jobs":4500, "out":{"sulfur":30.0}, "input":{}, "icon":"mine", "tech":""},
	"ammunition_factory": {"name":"弹药厂", "group":"工业", "desc":"军队弹药供应。", "cost":8500, "cp_cost":600, "weeks":24, "jobs":3500, "out":{"ammunition":34.0}, "input":{"iron":8.0,"lead":10.0,"sulfur":8.0}, "icon":"military", "tech":""},
	"artillery_factory": {"name":"火炮厂", "group":"工业", "desc":"重型火炮。", "cost":11500, "cp_cost":800, "weeks":32, "jobs":3500, "out":{"artillery":16.0}, "input":{"steel":9.0,"copper":4.0}, "icon":"military", "tech":"mechanization"},
	"steamer_shipyard": {"name":"蒸汽船厂", "group":"工业", "desc":"蒸汽动力船队。", "cost":12500, "cp_cost":800, "weeks":32, "jobs":4500, "out":{"steamers":26.0}, "input":{"steel":14.0,"engines":7.0}, "icon":"ship", "tech":"steam_navy"},
	"power_plant": {"name":"发电厂", "group":"工业", "desc":"电气时代的动力。", "cost":13500, "cp_cost":800, "weeks":32, "jobs":3500, "out":{"electricity":30.0}, "input":{"coal":20.0,"copper":6.0}, "icon":"gear", "tech":"electricity"},
	"auto_factory": {"name":"汽车厂", "group":"工业", "desc":"内燃机交通工具。", "cost":15000, "cp_cost":800, "weeks":32, "jobs":4000, "out":{"automobiles":26.0}, "input":{"steel":12.0,"engines":7.0,"rubber":6.0,"oil":6.0}, "icon":"rail", "tech":"electricity"},
	"oil_well": {"name":"油井", "group":"工业", "desc":"石油开采。", "cost":7500, "cp_cost":400, "weeks":16, "jobs":3500, "out":{"oil":30.0}, "input":{"tools":6.0,"engines":3.0}, "icon":"mine", "tech":"electricity"},
	"university": {"name":"大学", "group":"基建", "desc":"产生创新点，加快所有研究。", "cost":7500, "cp_cost":400, "weeks":16, "jobs":2500, "out":{}, "input":{"paper":6.0}, "icon":"book", "tech":"education"},
	"government_admin": {"name":"政府行政署", "group":"基建", "desc":"提供官僚力，支撑法律与行政。", "cost":6500, "cp_cost":400, "weeks":16, "jobs":3000, "out":{}, "input":{"paper":5.0}, "icon":"politics", "tech":""},
	"barracks": {"name":"兵营", "group":"基建", "desc":"提升陆军组织与战力。", "cost":3500, "cp_cost":100, "weeks":4, "jobs":3000, "out":{}, "input":{"arms":6.0,"ammunition":4.0}, "icon":"military", "tech":""},
	"naval_base": {"name":"海军基地", "group":"基建", "desc":"提升海军投射与封锁能力。", "cost":4000, "cp_cost":100, "weeks":4, "jobs":3000, "out":{}, "input":{"ships":5.0,"ammunition":3.0}, "icon":"ship", "tech":""},
	"chemical_plant": {"name":"化工厂", "group":"工业", "desc":"以硫磺、煤和铁合成农业化肥与工业原料。", "cost":12000, "cp_cost":800, "weeks":32, "jobs":4200, "out":{"fertilizer":40.0,"explosives":10.0}, "input":{"sulfur":12.0,"coal":10.0,"iron":5.0}, "icon":"factory", "tech":"chemistry"},
	"explosives_factory": {"name":"炸药厂", "group":"工业", "desc":"专精硝化甘油、矿用炸药与无烟推进药量产。", "cost":12500, "cp_cost":800, "weeks":32, "jobs":4000, "out":{"explosives":32.0}, "input":{"sulfur":10.0,"fertilizer":6.0,"paper":4.0,"coal":6.0}, "icon":"cannon", "tech":"nitroglycerin"},
	"synthetics_plant": {"name":"合成染料厂", "group":"工业", "desc":"利用煤化工制备合成染料与人造丝。", "cost":12000, "cp_cost":800, "weeks":32, "jobs":4000, "out":{"dye":26.0,"silk":12.0}, "input":{"coal":14.0,"fertilizer":8.0}, "icon":"factory", "tech":"chemistry"},
	"electrics_factory": {"name":"电器厂", "group":"工业", "desc":"生产电话机与无线电收音机，提升通信威望。", "cost":14000, "cp_cost":800, "weeks":32, "jobs":4500, "out":{"telephones":18.0,"radios":14.0}, "input":{"copper":12.0,"rubber":7.0,"glass":6.0,"electricity":6.0}, "icon":"gear", "tech":"telephone"},
	"opium_plantation": {"name":"罂粟种植园", "group":"农业", "desc":"培育高利润鸦片作物以供远东贸易与医药。", "cost":3200, "cp_cost":200, "weeks":8, "jobs":4500, "out":{"opium":30.0}, "input":{}, "icon":"farm", "tech":""},
	"arts_academy": {"name":"艺术学院", "group":"基建", "desc":"培养艺术家、产出高价艺术品并提高国际威望。", "cost":9000, "cp_cost":600, "weeks":24, "jobs":2200, "out":{"fine_art":8.0}, "input":{"paper":8.0}, "icon":"crown", "tech":"urbanization"},
	"skyscraper": {"name":"摩天大楼", "group":"奇观", "desc":"钢骨摩天大厦（耗2500建造点），提高国家威望(+25)与金融行政效率。", "cost":32000, "cp_cost":2500, "weeks":100, "jobs":2500, "out":{}, "input":{"steel":10.0,"glass":8.0,"electricity":6.0}, "icon":"laurel", "tech":"steel_frame_buildings", "monument":true, "prestige_base":25},
	"monument_big_ben": {"name":"威斯敏斯特钟楼", "group":"奇观", "desc":"大英帝国宪政地标（唯一奇观，耗2500点），威望+25并提振行政效能。", "cost":35000, "cp_cost":2500, "weeks":100, "jobs":1200, "out":{}, "input":{"paper":4.0}, "icon":"crown", "tech":"", "monument":true, "unique_state":"STATE_HOME_COUNTIES", "wonder_countries":["GBR"], "prestige_base":25},
	"monument_eiffel": {"name":"埃菲尔铁塔", "group":"奇观", "desc":"法兰西钢铁工业博览奇观（唯一奇观，耗2500点），威望+28。", "cost":35000, "cp_cost":2500, "weeks":100, "jobs":1200, "out":{}, "input":{"steel":6.0,"electricity":4.0}, "icon":"laurel", "tech":"steel_frame_buildings", "monument":true, "unique_state":"STATE_ILE_DE_FRANCE", "wonder_countries":["FRA"], "prestige_base":28},
	"monument_statue_of_liberty": {"name":"自由女神像", "group":"奇观", "desc":"纽约港湾跨洋自由纪念碑（唯一奇观，耗2500点），威望+25并吸引海外移民。", "cost":35000, "cp_cost":2500, "weeks":100, "jobs":1000, "out":{}, "input":{"copper":6.0}, "icon":"liberty", "tech":"bessemer", "monument":true, "unique_state":"STATE_NEW_YORK", "wonder_countries":["USA"], "prestige_base":25},
	"monument_forbidden_city": {"name":"北京紫禁城", "group":"奇观", "desc":"东方皇城礼制中枢（唯一奇观，耗2500点），提升威望+25与合法性。", "cost":35000, "cp_cost":2500, "weeks":100, "jobs":1500, "out":{}, "input":{"paper":4.0,"silk":2.0}, "icon":"crown", "tech":"", "monument":true, "unique_state":"STATE_BEIJING", "wonder_countries":["CHI"], "prestige_base":25},
	"monument_kremlin": {"name":"克里姆林宫建筑群", "group":"奇观", "desc":"全俄权威象征（唯一奇观，耗2500点），提升威望+22与行政权威。", "cost":35000, "cp_cost":2500, "weeks":100, "jobs":1500, "out":{}, "input":{"paper":4.0}, "icon":"crown", "tech":"", "monument":true, "unique_state":"STATE_MOSCOW", "wonder_countries":["RUS"], "prestige_base":22},
	"monument_canal": {"name":"运河航运局", "group":"奇观", "desc":"跨洋战略运河工程（耗5000建造点），大幅拓展远洋船运与海峡通行费。", "cost":65000, "cp_cost":5000, "weeks":200, "jobs":3500, "out":{"steamers":14.0}, "input":{"coal":10.0,"steel":7.0}, "icon":"ship", "tech":"steam_navy", "monument":true, "prestige_base":40}
}

## 奇观资格集中判定：国家归属、历史地区、前置科技。
## 不满足条件的国家对奇观条目直接隐藏（已建 / 在建条目保留显示以便管理）。
static func wonder_eligible(sim, bid: String, spec: Dictionary, lv: int = 0, queued: int = 0) -> bool:
	if not bool(spec.get("monument", false)):
		return true
	if lv > 0 or queued > 0:
		return true
	if bid == "monument_canal":
		return false  # 跨洋运河只能通过【进度→历史决议】立项
	var cid: String = str(sim.player)
	var allowed: Array = Array(spec.get("wonder_countries", []))
	if not allowed.is_empty() and not (cid in allowed):
		return false
	var ustate: String = str(spec.get("unique_state", ""))
	if ustate != "":
		var ow: String = str(sim.owners.get(ustate, ""))
		if ow != cid and str(sim.countries.get(ow, {}).get("subject_of", "")) != cid:
			return false
	var req_t: String = str(spec.get("tech", ""))
	if req_t != "" and not (req_t in sim.completed_tech):
		return false
	return true


const TECH_ERA_NAMES := ["", "第一纪元", "第二纪元", "第三纪元", "第四纪元", "第五纪元"]
# 各纪元单项科技基础成本（178 项科技下按总量标定，保持全程研究节奏）
const TECH_ERA_COSTS := [0.0, 1800.0, 2600.0, 3600.0, 4800.0, 6400.0]

const TechData = preload("res://scripts/data/tech_data.gd")
const TECHS = TechData.TECHS

const DEPOSIT_KEY_MAP := {
	"coal": "coal",
	"iron": "iron",
	"copper": "copper",
	"lead_mine": "lead_mine",
	"sulfur_mine": "sulfur_mine",
	"gold_fields": "gold",
	"gold_mine": "gold",
	"silver_mine": "silver",
	"oil_well": "oil",
	"rubber_plantation": "rubber",
	"logging": "logging",
	"fishing": "fishing",
	"whaling": "whaling",
}

const ARABLE_BUILDINGS := [
	"farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm",
	"ranch", "orchard", "vineyard", "sugar_plantation", "coffee_plantation",
	"tea_plantation", "tobacco_plantation", "dye_plantation", "silk_plantation",
	"opium_plantation", "banana_plantation", "cotton",
]


static func approx_true_latitude(rmeta: Dictionary) -> float:
	var ctr: Array = rmeta.get("center", [0.0, 0.0])
	var y: float = float(ctr[1]) if ctr.size() >= 2 else 0.0
	return clampf(y + 11.5 - maxf(0.0, y - 35.0) * 0.25, -60.0, 75.0)


static func region_climate_label(rmeta: Dictionary) -> String:
	var lat: float = approx_true_latitude(rmeta)
	var alat: float = absf(lat)
	var arable: int = int(rmeta.get("arable_land", 25))
	var sr: String = strategic_region_for(rmeta)
	if arable <= 3 and alat >= 14.0 and alat <= 34.0:
		return "干旱荒漠"
	if alat >= 58.0 or (sr == "siberia" and alat >= 50.0):
		return "寒带/亚寒带"
	if alat <= 23.5 or int(rmeta.get("malaria", 0)) >= 2:
		return "热带"
	if alat <= 35.0:
		return "亚热带"
	if alat <= 46.5:
		return "暖温带/地中海"
	return "温带"


static func crop_suitability_error(rmeta: Dictionary, building_id: String, existing_level: int = 0) -> String:
	if not (building_id in ARABLE_BUILDINGS):
		return ""
	if existing_level > 0:
		return ""
	var sb = rmeta.get("starting_buildings", {})
	if sb is Dictionary and int(sb.get(building_id, 0)) > 0:
		return ""
	if building_id == "ranch":
		return ""
	var arable: int = int(rmeta.get("arable_land", 25))
	var lat: float = approx_true_latitude(rmeta)
	var alat: float = absf(lat)
	var sr: String = strategic_region_for(rmeta)
	var gc: String = str(rmeta.get("grain_crop", "farm"))
	var res: String = str(rmeta.get("resource", ""))
	var mal: int = int(rmeta.get("malaria", 0))
	var climate: String = region_climate_label(rmeta)
	match building_id:
		"farm":
			if gc != "farm" and (alat > 58.0 or (alat < 14.0 and mal >= 2)):
				return "该州气候（%s）不适宜大面积种植小麦。" % climate
		"rye_farm":
			if gc != "rye_farm" and alat < 38.0:
				return "黑麦仅适宜中高纬度温寒带地区（当前%s）。" % climate
		"rice_farm":
			if gc != "rice_farm":
				var rice_ok: bool = arable >= 5 and (
					(sr in ["east_asia", "south_asia", "southeast_asia", "central_america", "south_america", "west_africa", "east_africa"] and alat <= 39.0)
					or (sr in ["north_america", "western_europe", "middle_east", "north_africa"] and alat <= 37.0)
				)
				if not rice_ok:
					return "水稻需要温暖多雨且耕地充沛的水田区（当前%s不适宜）。" % climate
		"maize_farm":
			if gc != "maize_farm" and (alat > 46.5 or sr == "siberia"):
				return "玉米不适宜高寒地带种植（当前%s）。" % climate
		"millet_farm":
			if gc != "millet_farm" and not (sr in ["middle_east", "north_africa", "west_africa", "east_africa", "southern_africa", "central_asia", "south_asia", "east_asia"] and alat <= 45.0):
				return "粟米高粱仅适宜亚非干旱及半干旱农牧带。"
		"silk_plantation":
			var silk_sr: bool = sr in ["east_asia", "south_asia", "middle_east", "central_asia", "western_europe", "eastern_europe"]
			var silk_lat_ok: bool = (alat >= 16.0 and alat <= (48.0 if sr in ["western_europe", "eastern_europe"] else 44.5))
			var silk_ok: bool = (arable >= 5 and silk_sr and silk_lat_ok) or (res == "丝绸" and silk_sr and alat <= 48.0)
			if not silk_ok:
				return "桑蚕养殖仅适宜欧亚暖温带与亚热带桑区（当前%s不适宜栽桑养蚕）。" % climate
		"orchard":
			var max_orch_lat: float = 53.5 if sr == "western_europe" else 50.5
			if arable < 5 or sr == "siberia" or alat > max_orch_lat or alat < 16.0:
				return "温带果园不适宜寒带、极地、干旱荒漠或湿热赤道区（当前%s）。" % climate
		"vineyard":
			if arable < 4 or sr == "siberia" or alat < 29.5 or alat > 50.5:
				return "葡萄园仅适宜南北纬 30°–50° 地中海及温和温带产区（当前%s不适宜）。" % climate
		"banana_plantation":
			if arable < 4 or (alat > 25.5 and mal <= 0):
				return "香蕉种植园仅适宜湿润热带地区（当前%s热量不足）。" % climate
		"coffee_plantation":
			var cof_sr: bool = sr in ["central_america", "south_america", "west_africa", "east_africa", "south_asia", "southeast_asia", "oceania", "middle_east"]
			if arable < 4 or alat > 26.0 or not cof_sr:
				return "咖啡种植园仅适宜热带高原与低纬产区（当前%s不适宜）。" % climate
		"tea_plantation":
			var tea_sr: bool = sr in ["east_asia", "south_asia", "southeast_asia", "east_africa", "middle_east", "south_america"]
			if arable < 5 or alat > 38.0 or not tea_sr:
				return "茶园仅适宜亚热带及热带季风湿润丘陵产区（当前%s不适宜）。" % climate
		"sugar_plantation":
			if arable < 4 or alat > 32.0:
				return "甘蔗种植园仅适宜热带与亚热带产区（当前%s热量不足）。" % climate
		"cotton":
			if arable < 4 or alat > 41.0 or sr == "siberia":
				return "棉花种植园仅适宜温暖亚热带及暖温带无霜期长地区（当前%s不适宜）。" % climate
		"tobacco_plantation":
			if arable < 4 or alat > 44.5 or sr == "siberia":
				return "烟草种植园不适宜寒温带及荒漠地带（当前%s）。" % climate
		"dye_plantation":
			if arable < 4 or alat > 37.5 or sr == "siberia":
				return "靛蓝与天然染料作物仅适宜热带及亚热带气候（当前%s不适宜）。" % climate
		"opium_plantation":
			var op_sr: bool = sr in ["south_asia", "east_asia", "southeast_asia", "middle_east", "central_asia", "eastern_europe"]
			if arable < 4 or alat > 42.0 or not op_sr:
				return "罂粟种植园仅适宜亚洲、中东及巴尔干温暖干季产区。"
	return ""


static func is_crop_suitable(rmeta: Dictionary, building_id: String, existing_level: int = 0) -> bool:
	return crop_suitability_error(rmeta, building_id, existing_level) == ""

const MONETARY_STANDARDS := {
	"commodity_coinage": {
		"id": "commodity_coinage", "name": "传统实币制", "short": "传统实币",
		"gold_weight": 0.45, "silver_weight": 0.55,
		"credit_mult": 0.72, "interest_mult": 1.30, "seigniorage_eff": 0.65,
		"base_inflation": 0.015, "trade_adv": -10.0, "prestige": 0, "tech": "",
		"desc": "各地成色参差之传统制钱与银两并行：无需集中准备金，但国库授信低、公债利高、汇兑贸易摩擦大。",
	},
	"silver_standard": {
		"id": "silver_standard", "name": "银本位制", "short": "银本位",
		"gold_weight": 0.30, "silver_weight": 1.00,
		"credit_mult": 0.96, "interest_mult": 1.05, "seigniorage_eff": 0.92,
		"base_inflation": 0.010, "trade_adv": 0.0, "prestige": 2, "tech": "currency_standards",
		"desc": "以白银储备与银矿产出锚定本位（东亚、墨西哥及安第斯体系）：白银铸币高效，但受国际金银比波动制约。",
	},
	"bimetallism": {
		"id": "bimetallism", "name": "金银复本位 (15.5:1)", "short": "复本位",
		"gold_weight": 0.75, "silver_weight": 0.75,
		"credit_mult": 1.12, "interest_mult": 0.90, "seigniorage_eff": 1.00,
		"base_inflation": 0.008, "trade_adv": 6.0, "prestige": 5, "tech": "currency_standards",
		"desc": "黄金与白银按 15.5:1 法定比价自由铸币：双金属池缓冲单矿短缺，兼顾商贸结算与信贷稳健。",
	},
	"gold_standard": {
		"id": "gold_standard", "name": "古典金本位制", "short": "金本位",
		"gold_weight": 1.15, "silver_weight": 0.05,
		"credit_mult": 1.32, "interest_mult": 0.72, "seigniorage_eff": 1.05,
		"base_inflation": 0.002, "trade_adv": 14.0, "prestige": 10, "tech": "monetary_standard",
		"desc": "英镑式全额黄金自由兑换：授信上限 +32%、超低债息、威望与贸易优势极大，但高度依赖黄金储备覆盖率。",
	},
	"fiat_paper": {
		"id": "fiat_paper", "name": "不兑现信用纸币", "short": "纸币制",
		"gold_weight": 0.15, "silver_weight": 0.10,
		"credit_mult": 0.88, "interest_mult": 1.40, "seigniorage_eff": 1.35,
		"base_inflation": 0.032, "trade_adv": -8.0, "prestige": -4, "tech": "central_banking",
		"desc": "中止金属刚性兑付、由央行发行法偿纸币：危急时刻可榨取巨额铸币税，但易导致通胀攀升、汇价贬值与民生物价大涨。",
	},
}

const MONETARY_STANCES := [
	{"id": -2, "name": "强力回笼", "short": "回笼升值 -2", "issue_mult": -0.45, "export_edge": -0.08, "interest_mult": 0.85, "desc": "销毁冗余钞票并收紧银根：抬高汇率与购买力、压低通胀和进口成本，但净收缩铸币预算并压抑出口价格优势。"},
	{"id": -1, "name": "稳健紧缩", "short": "稳健升值 -1", "issue_mult": -0.15, "export_edge": -0.03, "interest_mult": 0.92, "desc": "温和回笼货币：改善黄金/白银准备金覆盖率、略压物价并降低公债利息。"},
	{"id": 0, "name": "平价均衡", "short": "平价均衡 0", "issue_mult": 0.0, "export_edge": 0.0, "interest_mult": 1.00, "desc": "严格按金银矿实际铸币与商业周转需求发行货币：物价、汇率与信用皆保持均衡。"},
	{"id": 1, "name": "温和增发", "short": "温和贬值 +1", "issue_mult": 0.35, "export_edge": 0.05, "interest_mult": 1.15, "desc": "温和超发辅币与信用券：增加铸币收入并借汇率微贬刺激出口，但推高物价通胀与债息。"},
	{"id": 2, "name": "战时超发", "short": "大幅贬值 +2", "issue_mult": 0.80, "export_edge": 0.11, "interest_mult": 1.38, "desc": "大量加印无锚钞票与成色贬值（通货膨胀筹款）：获高额短期铸币税与低汇出口红利，但猛烈侵蚀准备金并推升民间生活成本！"},
]

const MONETARY_STD_ORDER := ["commodity_coinage", "silver_standard", "bimetallism", "gold_standard", "fiat_paper"]


static func starting_monetary_standard(cid: String, is_recognized: bool) -> String:
	match cid:
		"GBR", "POR":
			return "gold_standard"
		"CHI", "MEX", "BOL", "NPU", "SPU", "JAP", "RYU", "SIA", "DAI", "KOR", "PER", "TUR", "EGY":
			return "silver_standard"
		"USA", "FRA", "BEL", "SWI", "NET", "PRU", "AUS", "RUS", "SPA", "SAR", "SIC", "PAP", "TUS", "SWE", "DEN", "HAN", "BAV", "SAX", "WUR", "BRZ", "ARG", "CHL", "CLM", "VNZ", "GRE":
			return "bimetallism"
		_:
			return "bimetallism" if is_recognized else "commodity_coinage"


const WORLD_CURRENCIES := {
	"GBP": {"code": "GBP", "name": "英镑", "symbol": "£", "issuer": "GBR", "standard": "gold_standard", "zone_id": "sterling_area", "zone_name": "英镑区", "gold_redeemable": true, "desc": "伦敦金融城金本位硬通货，全球海运与国际清算第一储备货币。"},
	"FRF": {"code": "FRF", "name": "法郎", "symbol": "₣", "issuer": "FRA", "standard": "bimetallism", "zone_id": "franc_zone", "zone_name": "法郎货币同盟", "gold_redeemable": true, "desc": "巴黎复本位储备货币，拉丁货币同盟与西欧债券清算核心。"},
	"USD": {"code": "USD", "name": "美元", "symbol": "$", "issuer": "USA", "standard": "bimetallism", "zone_id": "dollar_zone", "zone_name": "美元区", "gold_redeemable": true, "desc": "北美新兴工业与棉花贸易结算货币，依托美洲金银矿脉稳健扩张。"},
	"THL": {"code": "THL", "name": "马克", "symbol": "ℳ", "issuer": "PRU", "standard": "bimetallism", "zone_id": "thaler_zone", "zone_name": "德意志货币同盟", "gold_redeemable": true, "desc": "德意志关税同盟通行货币，中欧工业与内陆贸易统一计价锚。"},
	"RUB": {"code": "RUB", "name": "卢布", "symbol": "₽", "issuer": "RUS", "standard": "bimetallism", "zone_id": "ruble_zone", "zone_name": "卢布区", "gold_redeemable": true, "desc": "欧亚谷物、皮毛与波罗的海贸易结算货币。"},
	"MXN": {"code": "MXN", "name": "墨西哥银元", "symbol": "$M", "issuer": "MEX", "standard": "silver_standard", "zone_id": "silver_peso_zone", "zone_name": "美洲银元流通区", "gold_redeemable": false, "desc": "西班牙-墨西哥机制银元，横跨美洲与太平洋沿岸的国际贸易银币。"},
	"TAEL": {"code": "TAEL", "name": "银两", "symbol": "两", "issuer": "CHI", "standard": "silver_standard", "zone_id": "tael_zone", "zone_name": "东亚银两区", "gold_redeemable": false, "desc": "清帝国及东亚商贸体系通用的传统白银称量结算货币。"},
	"NLG": {"code": "NLG", "name": "荷兰盾", "symbol": "ƒ", "issuer": "NET", "standard": "bimetallism", "zone_id": "guilder_zone", "zone_name": "荷兰盾区", "gold_redeemable": true, "desc": "阿姆斯特丹与东印度群岛香料、咖啡商路的传统商业通货。"},
	"FLN": {"code": "FLN", "name": "弗罗林", "symbol": "fl", "issuer": "AUS", "standard": "bimetallism", "zone_id": "habsburg_zone", "zone_name": "哈布斯堡货币区", "gold_redeemable": true, "desc": "维也纳多瑙河流域与中东欧内陆商业结算货币。"},
	"JPY": {"code": "JPY", "name": "日元", "symbol": "¥", "issuer": "JAP", "standard": "silver_standard", "zone_id": "yen_zone", "zone_name": "日元区", "gold_redeemable": false, "desc": "日本通用货币，西太平洋与东亚近代贸易重要结算通货。"},
}

const WORLD_CURRENCY_ORDER := ["GBP", "FRF", "USD", "THL", "RUB", "MXN", "TAEL", "NLG", "FLN", "JPY"]

const STARTING_CURRENCY_ZONES := {
	"sterling_area": {
		"id": "sterling_area", "name": "英镑区", "currency": "GBP", "symbol": "£", "leader": "GBR",
		"seed_members": ["GBR", "POR", "BIC", "HBC", "ONT", "QUE", "NSW", "SAF", "NBS", "NVS", "ION"],
	},
	"franc_zone": {
		"id": "franc_zone", "name": "法郎货币同盟", "currency": "FRF", "symbol": "₣", "leader": "FRA",
		"seed_members": ["FRA", "BEL", "SWI", "SAR", "GRE", "PAP"],
	},
	"thaler_zone": {
		"id": "thaler_zone", "name": "德意志货币同盟", "currency": "THL", "symbol": "ℳ", "leader": "PRU",
		"seed_members": ["PRU", "BAV", "SAX", "WUR", "HAN", "BAD", "HES", "MEC", "OLD", "BRE", "HAM", "LUB", "NAS", "FRM"],
	},
	"dollar_zone": {
		"id": "dollar_zone", "name": "美元区", "currency": "USD", "symbol": "$", "leader": "USA",
		"seed_members": ["USA", "LIB", "TEX", "HAW"],
	},
	"silver_peso_zone": {
		"id": "silver_peso_zone", "name": "美洲银元流通区", "currency": "MXN", "symbol": "$M", "leader": "MEX",
		"seed_members": ["MEX", "SPA", "CLM", "VNZ", "PER", "BOL", "NPU", "SPU", "ARG", "CHL", "UCA", "CUB", "ECU", "PRG", "URU"],
	},
	"ruble_zone": {
		"id": "ruble_zone", "name": "卢布区", "currency": "RUB", "symbol": "₽", "leader": "RUS",
		"seed_members": ["RUS", "FIN", "POL", "KZH"],
	},
	"tael_zone": {
		"id": "tael_zone", "name": "东亚银两区", "currency": "TAEL", "symbol": "两", "leader": "CHI",
		"seed_members": ["CHI", "KOR", "DAI", "RYU", "LAN", "SIA"],
	},
	"guilder_zone": {
		"id": "guilder_zone", "name": "荷兰盾区", "currency": "NLG", "symbol": "ƒ", "leader": "NET",
		"seed_members": ["NET", "DEI", "LUX"],
	},
	"habsburg_zone": {
		"id": "habsburg_zone", "name": "哈布斯堡货币区", "currency": "FLN", "symbol": "fl", "leader": "AUS",
		"seed_members": ["AUS", "TUS", "MOD", "PAR", "LUC", "KRA"],
	},
	"yen_zone": {
		"id": "yen_zone", "name": "日元区", "currency": "JPY", "symbol": "¥", "leader": "JAP",
		"seed_members": ["JAP"],
	},
}


static func country_home_currency_code(cid: String) -> String:
	for code in WORLD_CURRENCY_ORDER:
		if str(WORLD_CURRENCIES[code].get("issuer", "")) == cid:
			return code
	return "CUR_" + cid


const LAW_GROUPS := [
	{"id": "governance", "name": "政体原则", "cat": "权力结构"},
	{"id": "distribution_of_power", "name": "权力分配", "cat": "权力结构"},
	{"id": "citizenship", "name": "公民身份", "cat": "权力结构"},
	{"id": "church_and_state", "name": "政教关系", "cat": "权力结构"},
	{"id": "bureaucracy", "name": "官僚体系", "cat": "权力结构"},
	{"id": "army_model", "name": "军制模式", "cat": "权力结构"},
	{"id": "economic_system", "name": "经济体制", "cat": "经济法典"},
	{"id": "trade_policy", "name": "贸易政策", "cat": "经济法典"},
	{"id": "taxation", "name": "税制模式", "cat": "经济法典"},
	{"id": "land_reform", "name": "土地制度", "cat": "经济法典"},
	{"id": "colonization", "name": "殖民事务", "cat": "经济法典"},
	{"id": "banking", "name": "金融商法", "cat": "经济法典"},
	{"id": "policing", "name": "警政治安", "cat": "社会制度"},
	{"id": "education_system", "name": "教育制度", "cat": "社会制度"},
	{"id": "health_system", "name": "医疗保障", "cat": "社会制度"},
	{"id": "free_speech", "name": "言论出版", "cat": "人权法案"},
	{"id": "labor_rights", "name": "劳工权益", "cat": "人权法案"},
	{"id": "womens_rights", "name": "妇女地位", "cat": "人权法案"},
	{"id": "welfare", "name": "社会救济", "cat": "社会制度"},
	{"id": "migration", "name": "移民政策", "cat": "人权法案"},
	{"id": "slavery", "name": "奴隶制度", "cat": "人权法案"},
]

# LAWS 字段语义（任务#9 因果支持模型）：
#   group   = 主导支持集团；support = 该集团支持强度（%，50=标准，折算立场系数 support/50）
#   backers = 次要支持集团（立场 +0.5）；oppose = 反对集团（立场 -0.9）
# 立法支持率由 political_weights（选举资格×集团势力）加权这些立场得出，不再使用固定加分堆叠。
const LAWS := {
	# Governance Principles (政体原则)
	"monarchy": {"name": "君主制", "law_group": "governance", "category": "政体原则", "desc": "君权世袭与宫廷权威并立：每周权威恢复+0.6，地主与正统派稳定。", "weeks": 16, "support": 54, "group": "地主", "backers": ["武装力量", "虔信者"], "oppose": ["知识分子", "工会", "工业家"], "inst_cost": 0.0, "tier": 0},
	"presidential_republic": {"name": "总统共和制", "law_group": "governance", "category": "政体原则", "desc": "民选行政首脑与宪法权力分立：均衡治理权威，减少保皇压力。", "weeks": 18, "support": 48, "group": "小市民", "backers": ["工业家", "知识分子"], "oppose": ["地主", "虔信者"], "inst_cost": 2.0, "tier": 1},
	"governance": {"name": "议会共和制", "law_group": "governance", "category": "政体原则", "desc": "以议会内阁主导国务，每周权威+0.8并扩大政治运动容量，内阁席位的立法话语权上升。", "weeks": 24, "support": 36, "group": "知识分子", "backers": ["小市民", "工业家"], "oppose": ["地主", "武装力量", "虔信者"], "inst_cost": 4.0, "tier": 2},
	"council_republic": {"name": "苏维埃工农议会制", "law_group": "governance", "category": "政体原则", "desc": "工会与工人委员会掌政：下层与中层劳工获得极强政治话语权，解锁工团红旗体制。", "weeks": 30, "support": 24, "group": "工会", "backers": ["乡村民众"], "oppose": ["工业家", "地主", "小市民", "武装力量", "虔信者"], "inst_cost": 5.0, "tier": 2},
	"theocracy": {"name": "神权政体", "law_group": "governance", "category": "政体原则", "desc": "教职阶层掌政并主持教化：每周权威+0.5，虔信者声势显著上升。", "weeks": 18, "support": 44, "group": "虔信者", "backers": ["地主"], "oppose": ["知识分子", "工会", "工业家"], "inst_cost": 1.0, "tier": 0},

	# Distribution of Power (权力分配)
	"autocracy": {"name": "独裁专制", "law_group": "distribution_of_power", "category": "权力分配", "desc": "最高权力不经代议制衡：每周权威+0.8，席位集中于宫廷与军政渠道，改革阻力大。", "weeks": 16, "support": 46, "group": "地主", "backers": ["武装力量"], "oppose": ["知识分子", "工会", "工业家", "小市民"], "inst_cost": 0.0, "tier": 0},
	"oligarchy": {"name": "寡头政治", "law_group": "distribution_of_power", "category": "权力分配", "desc": "贵族与大商人共议国政：每周权威+0.4，席位由地主与资本寡头把持。", "weeks": 16, "support": 48, "group": "地主", "backers": ["工业家", "小市民"], "oppose": ["工会", "乡村民众", "知识分子"], "inst_cost": 0.0, "tier": 0},
	"landed_voting": {"name": "地产选举制", "law_group": "distribution_of_power", "category": "权力分配", "desc": "有产士绅享有投票权：议会席位向地主与乡绅倾斜，无产劳工几乎被排除。", "weeks": 18, "support": 48, "group": "地主", "backers": ["虔信者"], "oppose": ["工会", "工业家", "知识分子"], "inst_cost": 2.0, "tier": 1},
	"wealth_voting": {"name": "财产选举制", "law_group": "distribution_of_power", "category": "权力分配", "desc": "纳税工商业阶层取得选举资格：席位大幅倾向工业资本，劳工与农民失语。", "weeks": 20, "support": 42, "group": "工业家", "backers": ["小市民", "知识分子"], "oppose": ["地主", "工会", "乡村民众"], "inst_cost": 3.0, "tier": 1},
	"suffrage": {"name": "普选制度", "law_group": "distribution_of_power", "category": "权力分配", "desc": "全体成年公民享有普选权：议会席位按人口势力重新分配，劳工与农民话语权大增。", "weeks": 26, "support": 30, "group": "知识分子", "backers": ["工会", "乡村民众"], "oppose": ["地主", "虔信者"], "inst_cost": 5.0, "tier": 2},

	# Citizenship (公民身份)
	"national_supremacy": {"name": "民族至上", "law_group": "citizenship", "category": "公民身份", "desc": "严格区分主体民族权利：每周权威+0.3，抑制跨族群参政。", "weeks": 16, "support": 50, "group": "小市民", "backers": ["地主", "武装力量"], "oppose": ["知识分子", "工会"], "inst_cost": 0.0, "tier": 0},
	"racial_segregation": {"name": "族群区隔制", "law_group": "citizenship", "category": "公民身份", "desc": "限制近似宗主渊源以外族群取得完全公民权与高级公职。", "weeks": 18, "support": 44, "group": "地主", "backers": ["小市民"], "oppose": ["知识分子", "工会"], "inst_cost": 1.0, "tier": 1},
	"cultural_exclusion": {"name": "文化包容排斥制", "law_group": "citizenship", "category": "公民身份", "desc": "向共有文化遗产的外来移民开放归化渠道并吸纳技术移民。", "weeks": 22, "support": 38, "group": "小市民", "backers": ["工业家", "地主"], "oppose": ["知识分子"], "inst_cost": 3.0, "tier": 1},
	"citizenship": {"name": "多元文化平权", "law_group": "citizenship", "category": "公民身份", "desc": "平等吸纳各族裔劳动力与学者，大规模移民吸引力大增、激进派显著缓和。", "weeks": 30, "support": 26, "group": "知识分子", "backers": ["工业家", "工会"], "oppose": ["地主", "小市民", "虔信者"], "inst_cost": 5.0, "tier": 2},

	# Church and State (政教关系)
	"state_religion": {"name": "国教体制", "law_group": "church_and_state", "category": "政教关系", "desc": "确立官方国教与教区权力，增强虔信者政治影响力。", "weeks": 16, "support": 52, "group": "虔信者", "backers": ["地主"], "oppose": ["知识分子", "工会"], "inst_cost": 0.0, "tier": 0},
	"freedom_of_conscience": {"name": "信仰宽容", "law_group": "church_and_state", "category": "政教关系", "desc": "保留国教传统但保障异议教派礼拜自由，略微改善知识分子关系。", "weeks": 18, "support": 46, "group": "小市民", "backers": ["知识分子"], "oppose": ["虔信者"], "inst_cost": 2.0, "tier": 1},
	"church": {"name": "政教分离", "law_group": "church_and_state", "category": "政教关系", "desc": "国家与教会彻底分离：科研革新速度+15%并释放公立学校潜能，虔信者反对。", "weeks": 24, "support": 32, "group": "知识分子", "backers": ["工会", "小市民"], "oppose": ["虔信者", "地主"], "inst_cost": 4.0, "tier": 2},

	# Bureaucracy (官僚体系)
	"hereditary_bureaucrats": {"name": "世袭官僚制", "law_group": "bureaucracy", "category": "官僚体系", "desc": "地方乡绅与门阀世袭政务职司，维护地主势力。", "weeks": 14, "support": 50, "group": "地主", "backers": ["虔信者"], "oppose": ["知识分子", "小市民", "工业家"], "inst_cost": 0.0, "tier": 0},
	"civil_service": {"name": "委任文官制", "law_group": "bureaucracy", "category": "官僚体系", "desc": "官僚力+25，提高行政效率并壮大文官阶层，间接改善立法推进环境。", "weeks": 22, "support": 38, "group": "小市民", "backers": ["知识分子", "工业家"], "oppose": ["地主"], "inst_cost": 5.0, "tier": 2},
	"elected_bureaucrats": {"name": "选举官僚", "law_group": "bureaucracy", "category": "官僚体系", "desc": "政务职司由民选产生：官僚力+18、小市民与工会声势上升，地主与世袭门阀势力受抑。", "weeks": 24, "support": 34, "group": "小市民", "backers": ["知识分子", "工会", "乡村民众"], "oppose": ["地主", "虔信者", "武装力量"], "inst_cost": 6.0, "tier": 3},

	# Army Model (军制模式)
	"peasant_levies": {"name": "农奴征召军", "law_group": "army_model", "category": "军制模式", "desc": "由贵族领主率领乡勇应征：维持费用较低，但战力偏弱。", "weeks": 14, "support": 50, "group": "地主", "backers": ["武装力量"], "oppose": ["工业家", "工会"], "inst_cost": 0.0, "tier": 0},
	"national_militia": {"name": "国民民兵制", "law_group": "army_model", "category": "军制模式", "desc": "平时务农作工、战时紧急动员守土，日常军费轻省。", "weeks": 16, "support": 48, "group": "乡村民众", "backers": ["小市民"], "oppose": ["武装力量", "地主"], "inst_cost": 2.0, "tier": 1},
	"army": {"name": "职业常备军制", "law_group": "army_model", "category": "军制模式", "desc": "陆军组织度与海军远程投射效率+18%，每周军政开支+£450。", "weeks": 20, "support": 48, "group": "武装力量", "backers": ["工业家", "小市民"], "oppose": ["乡村民众", "工会"], "inst_cost": 4.0, "tier": 2},

	# Economic System (经济体制)
	"traditionalism": {"name": "传统农本经济", "law_group": "economic_system", "category": "经济体制", "desc": "倚重地主庄园与自给小农：行业税负偏高、私人投资池效率较低，社会转型缓慢。", "weeks": 16, "support": 48, "group": "地主", "backers": ["虔信者", "乡村民众"], "oppose": ["工业家", "知识分子", "工会"], "inst_cost": 0.0, "tier": 0},
	"agrarianism": {"name": "重农主义", "law_group": "economic_system", "category": "经济体制", "desc": "降低农业税负、鼓励乡绅与庄园资本回流农业：农业税后回报上升吸引投资垦殖，私人投资池积累加快。", "weeks": 18, "support": 46, "group": "乡村民众", "backers": ["地主"], "oppose": ["工业家", "工会"], "inst_cost": 2.0, "tier": 1},
	"interventionism": {"name": "国家干预主义", "law_group": "economic_system", "category": "经济体制", "desc": "国营建设与私人资本并举，允许按需补贴与私有化调节。", "weeks": 18, "support": 50, "group": "小市民", "backers": ["知识分子"], "oppose": ["工业家"], "inst_cost": 3.0, "tier": 1},
	"investment": {"name": "自由放任政策", "law_group": "economic_system", "category": "经济体制", "desc": "下调各行业税负、放任私人资本：税后投资回报上升，资本家再投资意愿显著增强，驱动经济扩张。", "weeks": 22, "support": 35, "group": "工业家", "backers": ["小市民"], "oppose": ["工会", "地主", "乡村民众"], "inst_cost": 5.0, "tier": 2},

	# Trade Policy (贸易政策)
	"mercantilism": {"name": "重商主义", "law_group": "trade_policy", "category": "贸易政策", "desc": "奖励制成品出口、保护关税财政并可授予重点商品补贴。", "weeks": 18, "support": 46, "group": "地主", "backers": ["小市民", "武装力量"], "oppose": ["工业家", "工会"], "inst_cost": 2.0, "tier": 1},
	"protectionism": {"name": "贸易保护主义", "law_group": "trade_policy", "category": "贸易政策", "desc": "平衡工农关税屏障（+15%关税收益），护航本土幼稚工业。", "weeks": 18, "support": 48, "group": "小市民", "backers": ["工会", "乡村民众"], "oppose": ["工业家", "地主"], "inst_cost": 2.0, "tier": 1},
	"free_trade": {"name": "自由贸易", "law_group": "trade_policy", "category": "贸易政策", "desc": "废除进出口壁垒：贸易容量+30%与商路优势跃升，工业家全力支持。", "weeks": 20, "support": 38, "group": "工业家", "backers": ["知识分子", "小市民"], "oppose": ["地主", "乡村民众"], "inst_cost": 4.0, "tier": 2},
	"isolationism": {"name": "闭关锁国", "law_group": "trade_policy", "category": "贸易政策", "desc": "断绝海外通商并抑制外国杠杆渗透（权威+0.5），但极大削弱世界贸易通达。", "weeks": 20, "support": 36, "group": "地主", "backers": ["虔信者"], "oppose": ["工业家", "知识分子", "小市民"], "inst_cost": 0.0, "tier": 0},

	# Taxation (税制模式)
	"consumption_based_taxation": {"name": "消费专税制", "law_group": "taxation", "category": "税制模式", "desc": "几乎不课直接所得税而专重消费税与关税：行政官僚负担极轻且奢侈消费税征收翻倍。", "weeks": 14, "support": 46, "group": "地主", "backers": ["工业家"], "oppose": ["工会", "乡村民众", "小市民"], "inst_cost": 0.0, "tier": 0},
	"land_tax": {"name": "土地税制", "law_group": "taxation", "category": "税制模式", "desc": "以田赋和农民人头定额摊派税负：征管简易但工商税基增长滞后。", "weeks": 14, "support": 50, "group": "地主", "backers": [], "oppose": ["乡村民众", "知识分子"], "inst_cost": 0.0, "tier": 0},
	"per_capita_tax": {"name": "人头税制", "law_group": "taxation", "category": "税制模式", "desc": "按城镇劳动人口摊征人头税并辅以薪资税，适合早期工业化财政过渡。", "weeks": 16, "support": 50, "group": "小市民", "backers": ["工业家"], "oppose": ["工会", "乡村民众"], "inst_cost": 2.0, "tier": 1},
	"taxation": {"name": "比例所得税", "law_group": "taxation", "category": "税制模式", "desc": "对工资与工业股息均衡课税：财政效率+14%，减轻底层税负并缓和激进派。", "weeks": 22, "support": 34, "group": "工会", "backers": ["知识分子", "小市民"], "oppose": ["工业家", "地主"], "inst_cost": 5.0, "tier": 2},
	"graduated_taxation": {"name": "累进股息所得税", "law_group": "taxation", "category": "税制模式", "desc": "对上层资本家与贵族股息课征高额累进税（财源最雄厚），大幅提升底层生活水平。", "weeks": 28, "support": 26, "group": "工会", "backers": ["知识分子", "乡村民众"], "oppose": ["工业家", "地主", "小市民"], "inst_cost": 6.0, "tier": 2},

	# Land Reform (土地制度)
	"serfdom": {"name": "农奴制", "law_group": "land_reform", "category": "土地制度", "desc": "农民依附领主庄园不可自由迁徙：极大强化地主声势但掣肘工业劳动力。", "weeks": 18, "support": 42, "group": "地主", "backers": ["虔信者"], "oppose": ["工业家", "知识分子", "工会", "乡村民众"], "inst_cost": 0.0, "tier": 0},
	"tenant_farmers": {"name": "佃农租佃制", "law_group": "land_reform", "category": "土地制度", "desc": "人身得以自由但地租集中于地主庄园。", "weeks": 16, "support": 50, "group": "地主", "backers": [], "oppose": ["乡村民众", "工会"], "inst_cost": 1.0, "tier": 1},
	"land_reform": {"name": "自耕农均田制", "law_group": "land_reform", "category": "土地制度", "desc": "削弱贵族地租依附、乡村粮食供给改善，地主强烈反对。", "weeks": 24, "support": 36, "group": "乡村民众", "backers": ["工会", "知识分子"], "oppose": ["地主", "虔信者"], "inst_cost": 4.0, "tier": 2},
	"homestead_act": {"name": "宅地法", "law_group": "land_reform", "category": "土地制度", "desc": "向无地垦户无偿划拨官荒：农业产出+4%、移民吸引力与乡村民众声势上升，缓和激进派。", "weeks": 22, "support": 40, "group": "乡村民众", "backers": ["小市民", "工会"], "oppose": ["地主"], "inst_cost": 4.0, "tier": 3},

	# Colonization (殖民事务)
	"no_colonial_affairs": {"name": "无殖民事务", "law_group": "colonization", "category": "殖民事务", "desc": "不设海外拓殖官署，无法对松散部落推进领土殖民。", "weeks": 12, "support": 44, "group": "乡村民众", "backers": ["工会"], "oppose": ["工业家", "武装力量"], "inst_cost": 0.0, "tier": 0},
	"frontier_colonization": {"name": "边疆拓殖", "law_group": "colonization", "category": "殖民事务", "desc": "仅限向与本国陆地接壤的松散部落地区推进拓殖（陆邻拓殖速度+50%，紧张度较低）。", "weeks": 16, "support": 50, "group": "武装力量", "backers": ["乡村民众", "地主"], "oppose": ["工会", "知识分子"], "inst_cost": 3.0, "tier": 1},
	"colonization": {"name": "殖民移民", "law_group": "colonization", "category": "殖民事务", "desc": "设立海外拓殖总署：可向陆邻及可达沿海松散部落迁移垦殖人口，稳步吞并。", "weeks": 18, "support": 46, "group": "工业家", "backers": ["武装力量", "小市民"], "oppose": ["工会", "知识分子"], "inst_cost": 5.0, "tier": 2},
	"colonial_exploitation": {"name": "殖民剥削", "law_group": "colonization", "category": "殖民事务", "desc": "压低殖民地劳动力成本以榨取资源与种植园利润（维持费低），但极易激起土著起义。", "weeks": 18, "support": 44, "group": "地主", "backers": ["工业家"], "oppose": ["工会", "知识分子", "乡村民众"], "inst_cost": 4.0, "tier": 1},

	# Banking & Corporate Law (金融商法)
	"traditional_credit": {"name": "特许行会钱庄", "law_group": "banking", "category": "金融商法", "desc": "依托行会与票号融通商业信用（最多同时设立3家特许公司）。", "weeks": 14, "support": 48, "group": "地主", "backers": ["小市民"], "oppose": ["工业家"], "inst_cost": 0.0, "tier": 0},
	"banking_law": {"name": "股份有限法", "law_group": "banking", "category": "金融商法", "desc": "最大特许公司数量+1并提高资本家投资收益+15%。", "weeks": 20, "support": 44, "group": "工业家", "backers": ["小市民", "知识分子"], "oppose": ["地主"], "inst_cost": 4.0, "tier": 2},

	# Policing (警政治安)
	"no_police": {"name": "无警务机构", "law_group": "policing", "category": "警政治安", "desc": "地方治安交由民间自理，不占用行政资源。", "weeks": 12, "support": 40, "group": "乡村民众", "backers": ["知识分子"], "oppose": ["地主", "小市民", "武装力量"], "inst_cost": 0.0, "tier": 0},
	"local_police": {"name": "地方警务", "law_group": "policing", "category": "警政治安", "desc": "每周开支£250，适度抑制地方动荡与激进派增长。", "weeks": 14, "support": 50, "group": "地主", "backers": ["小市民"], "oppose": ["工会", "知识分子"], "inst_cost": 2.0, "tier": 1},
	"police": {"name": "专业警察", "law_group": "policing", "category": "警政治安", "desc": "每周开支£500，持续有力地压制全国激进思潮。", "weeks": 18, "support": 40, "group": "武装力量", "backers": ["小市民", "工业家"], "oppose": ["工会", "乡村民众"], "inst_cost": 5.0, "tier": 2},
	"militarized_police": {"name": "军事化宪兵", "law_group": "policing", "category": "警政治安", "desc": "武装宪兵驻防（每周£650）：高压威慑激进派并增加+0.4权威。", "weeks": 20, "support": 42, "group": "武装力量", "backers": ["地主"], "oppose": ["工会", "知识分子", "乡村民众"], "inst_cost": 6.0, "tier": 2},

	# Education System (教育制度)
	"no_schools": {"name": "无公共教育", "law_group": "education_system", "category": "教育制度", "desc": "民众识字仅赖家庭或师徒传授，教育开支为零。", "weeks": 12, "support": 40, "group": "地主", "backers": ["虔信者"], "oppose": ["知识分子", "工会", "小市民"], "inst_cost": 0.0, "tier": 0},
	"church_schools": {"name": "教会学校", "law_group": "education_system", "category": "教育制度", "desc": "每周投入£400委托教会兴学，稳步提高全国识字率并取悦虔信者。", "weeks": 16, "support": 52, "group": "虔信者", "backers": ["地主"], "oppose": ["知识分子", "工会"], "inst_cost": 3.0, "tier": 1},
	"schools": {"name": "公共学校", "law_group": "education_system", "category": "教育制度", "desc": "每周投入£800建立世俗义务学堂，高速提升识字率并培养知识分子。", "weeks": 18, "support": 58, "group": "知识分子", "backers": ["工会", "小市民"], "oppose": ["虔信者", "地主"], "inst_cost": 5.0, "tier": 2},

	# Health System (医疗保障)
	"no_health": {"name": "无公共卫生", "law_group": "health_system", "category": "医疗保障", "desc": "不设官办医疗署，疫病与生育完全交由民间调适。", "weeks": 12, "support": 40, "group": "地主", "backers": ["工业家"], "oppose": ["工会", "知识分子"], "inst_cost": 0.0, "tier": 0},
	"charity_hospitals": {"name": "慈善医院", "law_group": "health_system", "category": "医疗保障", "desc": "每周补助£350资助教区慈善诊所，温和改善人口成长。", "weeks": 16, "support": 50, "group": "虔信者", "backers": ["地主", "小市民"], "oppose": ["知识分子"], "inst_cost": 3.0, "tier": 1},
	"health": {"name": "公共医疗", "law_group": "health_system", "category": "医疗保障", "desc": "每周开支£700建立国民卫生系统，加快人口增长并降低民众痛苦。", "weeks": 20, "support": 38, "group": "工会", "backers": ["知识分子", "乡村民众"], "oppose": ["工业家", "地主"], "inst_cost": 5.0, "tier": 2},

	# Free Speech (言论出版)
	"state_censorship": {"name": "书报审查制", "law_group": "free_speech", "category": "言论出版", "desc": "官府严审报刊出版与集会：提升每周权威，限制煽动者活动。", "weeks": 16, "support": 48, "group": "地主", "backers": ["武装力量", "虔信者"], "oppose": ["知识分子", "工会", "小市民"], "inst_cost": 0.0, "tier": 0},
	"censorship": {"name": "出版集会自由", "law_group": "free_speech", "category": "言论出版", "desc": "开放新闻集会自由：加快思想与科研传播+12%，并降低延揽煽动者权威消耗。", "weeks": 20, "support": 36, "group": "知识分子", "backers": ["工会", "小市民"], "oppose": ["地主", "虔信者", "武装力量"], "inst_cost": 4.0, "tier": 2},

	# Labor Rights (劳工权益)
	"no_workers_protections": {"name": "无劳工保障", "law_group": "labor_rights", "category": "劳工权益", "desc": "资方自由议定工时与工厂规章，政府不加干预。", "weeks": 12, "support": 38, "group": "工业家", "backers": ["地主"], "oppose": ["工会", "知识分子"], "inst_cost": 0.0, "tier": 0},
	"labor": {"name": "劳工安全保护", "law_group": "labor_rights", "category": "劳工权益", "desc": "生活水平目标提高1.0点，工伤抚恤令工人满意，每周增加£600支出。", "weeks": 18, "support": 54, "group": "工会", "backers": ["知识分子", "乡村民众"], "oppose": ["工业家", "地主"], "inst_cost": 5.0, "tier": 2},

	# Women's Rights (妇女地位)
	"legal_guardianship": {"name": "传统监护制", "law_group": "womens_rights", "category": "妇女地位", "desc": "维持传统家族户长制度，城镇劳动参与率偏低但乡土出生率稳定。", "weeks": 14, "support": 48, "group": "虔信者", "backers": ["地主", "乡村民众"], "oppose": ["知识分子", "工会"], "inst_cost": 0.0, "tier": 0},
	"rights_of_women": {"name": "妇女劳动与参政", "law_group": "womens_rights", "category": "妇女地位", "desc": "释放城镇劳动参与率+12%，生活水平+0.3，提升平权派与工会声势。", "weeks": 26, "support": 28, "group": "工会", "backers": ["知识分子", "小市民"], "oppose": ["虔信者", "地主", "乡村民众"], "inst_cost": 4.0, "tier": 2},

	# Welfare (社会救济)
	"no_welfare": {"name": "无社会救济", "law_group": "welfare", "category": "社会救济", "desc": "国家不设常规济贫预算，贫苦人口依赖宗族接济。", "weeks": 12, "support": 38, "group": "工业家", "backers": ["地主"], "oppose": ["工会", "知识分子", "乡村民众"], "inst_cost": 0.0, "tier": 0},
	"poor_laws": {"name": "旧济贫法", "law_group": "welfare", "category": "社会救济", "desc": "每周投入£300维持救济院，生活水平目标+0.3。", "weeks": 16, "support": 46, "group": "小市民", "backers": ["虔信者"], "oppose": ["工业家"], "inst_cost": 2.0, "tier": 1},
	"welfare": {"name": "国民养老金制度", "law_group": "welfare", "category": "社会救济", "desc": "每周开支£600保障失业与孤寡群体，生活水平目标+0.6。", "weeks": 20, "support": 40, "group": "工会", "backers": ["知识分子", "乡村民众"], "oppose": ["工业家", "地主"], "inst_cost": 5.0, "tier": 2},

	# Migration (移民政策)
	"closed_borders": {"name": "严控国境", "law_group": "migration", "category": "移民政策", "desc": "禁止一切境内外大规模人口迁徙与异邦劳工入境，降低思潮冲击但扼杀移民增长。", "weeks": 16, "support": 44, "group": "小市民", "backers": ["工会"], "oppose": ["工业家", "知识分子"], "inst_cost": 0.0, "tier": 0},
	"migration_controls": {"name": "限额移民管制", "law_group": "migration", "category": "移民政策", "desc": "允许境内州际迁徙及同文化圈移民潮迁入，但对异邦非受接纳族群严加限制。", "weeks": 18, "support": 46, "group": "小市民", "backers": ["工会"], "oppose": ["工业家", "知识分子"], "inst_cost": 2.0, "tier": 1},
	"migration": {"name": "开放无阻移民", "law_group": "migration", "category": "移民政策", "desc": "全面开放国境接纳跨洋大规模移民潮，全境人口增长与工厂劳工补充大幅跃升。", "weeks": 20, "support": 36, "group": "工业家", "backers": ["知识分子"], "oppose": ["工会", "小市民", "乡村民众"], "inst_cost": 3.0, "tier": 2},

	# Slavery (奴隶制度)
	"slave_trade": {"name": "跨海奴隶贸易", "law_group": "slavery", "category": "奴隶制度", "desc": "允许继续从海外输入奴隶：种植园产出+10%，但引发强烈废奴激进抗议。", "weeks": 16, "support": 34, "group": "地主", "backers": [], "oppose": ["知识分子", "工会", "工业家"], "inst_cost": 0.0, "tier": 0},
	"legacy_slavery": {"name": "既成蓄奴制", "law_group": "slavery", "category": "奴隶制度", "desc": "禁止新增越洋贩奴但保留既有领内蓄奴状态，维系南方种植园贵族妥协。", "weeks": 16, "support": 42, "group": "地主", "backers": ["小市民"], "oppose": ["知识分子", "工会"], "inst_cost": 0.0, "tier": 0},
	"abolition": {"name": "废除奴隶制", "law_group": "slavery", "category": "奴隶制度", "desc": "彻底解放被奴役人口并扩大自由劳动市场；平息废奴运动并提高长期生活水平。", "weeks": 24, "support": 35, "group": "知识分子", "backers": ["工会", "工业家"], "oppose": ["地主", "虔信者"], "inst_cost": 4.0, "tier": 2},
}

const GROUPS := [
	{"name": "工业家", "clout": 19, "approval": 4, "color": "c6a369", "desc": "支持工业化与自由贸易"},
	{"name": "地主", "clout": 28, "approval": 1, "color": "b4977b", "desc": "维护种植园经济与旧制度"},
	{"name": "知识分子", "clout": 14, "approval": 5, "color": "86aeb8", "desc": "支持公共教育与公民权利"},
	{"name": "乡村民众", "clout": 22, "approval": 2, "color": "a0b181", "desc": "关注粮价与农业生计"},
	{"name": "武装力量", "clout": 12, "approval": 3, "color": "a68a8b", "desc": "要求稳定的军费与补给"},
	{"name": "工会", "clout": 5, "approval": -2, "color": "b98073", "desc": "支持劳动保护与生活改善"},
	{"name":"小市民", "clout":8, "approval":1, "color":"9dad9d", "desc":"中产阶层与行政"},
	{"name":"虔信者", "clout":12, "approval":2, "color":"b7aa7d", "desc":"传统价值与社会救济"}
]

const COMPANIES := {
	"textiles": {"name":"考陶尔兹与兰开夏棉纺公司", "building":"textile", "desc":"以兰开夏郡与英伦棉丝织坊为核心的近代纺织康采恩。", "threshold":3, "prestige_good":"clothes", "bonus_name":"兰开夏精纺棉布", "founded_year":1816, "origin_countries":["GBR","USA","FRA","BEL"], "historical":true},
	"mining": {"name":"鲁尔区煤炭辛迪加 (RWKS)", "building":"coal", "desc":"统合莱茵-威斯特法伦煤矿开采、焦化与铁路配煤体系。", "threshold":3, "prestige_good":"coal", "bonus_name":"鲁尔优质无烟煤", "founded_year":1893, "origin_countries":["PRU","AUS","BEL","GBR"], "historical":true},
	"metals": {"name":"阿纳康达铜矿公司", "building":"copper", "desc":"蒙大拿与安第斯的大型铜矿冶炼企业，支撑电气时代线缆供给。", "threshold":2, "prestige_good":"copper", "bonus_name":"蒙大拿电解铜", "founded_year":1881, "origin_countries":["USA","CHL","GBR","PRU"], "historical":true},
	"shipping": {"name":"冠达远洋邮船公司 (Cunard)", "building":"shipyard", "desc":"横跨大西洋的蒸汽邮轮与现代造船航运寡头。", "threshold":3, "prestige_good":"steamers", "bonus_name":"冠达远洋邮轮", "founded_year":1839, "origin_countries":["GBR","USA","NET","FRA"], "historical":true},
	"steel_concern": {"name":"卡内基钢铁公司", "building":"steel", "desc":"依托匹兹堡煤铁垂直整合与贝塞麦转炉的钢铁巨头。", "threshold":3, "prestige_good":"steel", "bonus_name":"卡内基贝塞麦钢轨", "founded_year":1872, "origin_countries":["USA","GBR"], "historical":true},
	"armaments": {"name":"施耐德-克勒索军工集团", "building":"arms", "desc":"法国勒克勒索钢铁与近代速射火炮武器制造财团。", "threshold":2, "prestige_good":"artillery", "bonus_name":"施耐德野战速射炮", "founded_year":1836, "origin_countries":["FRA","BEL","SAR"], "historical":true},
	"east_india_co": {"name":"不列颠东印度公司 (EIC)", "building":"trade_center", "desc":"统辖亚欧香料、茶与东方大宗远洋专营贸易的特许商业巨头。", "threshold":2, "prestige_good":"tea", "bonus_name":"阿萨姆特级红茶", "founded_year":1600, "origin_countries":["GBR","BIC","NET"], "historical":true},
	"krupp_works": {"name":"弗里德里希·克虏伯公司", "building":"artillery_factory", "desc":"埃森百年重工世家，铸造后膛钢炮、火车车轴与铁路钢轨。", "threshold":2, "prestige_good":"artillery", "bonus_name":"克虏伯后膛重炮", "founded_year":1811, "origin_countries":["PRU"], "historical":true},
	"standard_oil": {"name":"标准石油公司 (Standard Oil)", "building":"oil_well", "desc":"洛克菲勒创立的石油开采、精炼与跨洲管道垄断托拉斯。", "threshold":2, "prestige_good":"oil", "bonus_name":"标准精炼煤油", "founded_year":1870, "origin_countries":["USA"], "historical":true},
	"ford_motors": {"name":"福特汽车公司 (Ford)", "building":"auto_factory", "desc":"底特律装配流水线先驱，批量制造普及型内燃机汽车。", "threshold":2, "prestige_good":"automobiles", "bonus_name":"T型流水线汽车", "founded_year":1903, "origin_countries":["USA"], "historical":true},
	"ig_farben": {"name":"拜耳与巴斯夫化学联营", "building":"chemical_plant", "desc":"统一化肥、炸药与煤焦油合成染料专利网的德意志化工联营。", "threshold":2, "prestige_good":"fertilizer", "bonus_name":"莱茵合成化学试剂", "founded_year":1863, "origin_countries":["PRU","BAV"], "historical":true},
	"siemens_electrics": {"name":"西门子-哈尔斯克电气公司", "building":"electrics_factory", "desc":"柏林创立的跨国电报工程、海底电缆与强电装备巨头。", "threshold":2, "prestige_good":"telephones", "bonus_name":"西门子精密电信", "founded_year":1847, "origin_countries":["PRU"], "historical":true},
	"paulista_coffee": {"name":"保利斯塔咖啡商社", "building":"coffee_plantation", "desc":"掌控圣保罗高原咖啡种植园与桑托斯港外贸出口的种植园巨头。", "threshold":3, "prestige_good":"coffee", "bonus_name":"桑托斯精品咖啡", "founded_year":1868, "origin_countries":["BRZ","CLM"], "historical":true},
	"hudson_bay": {"name":"哈德逊湾公司 (HBC)", "building":"logging", "desc":"北美历史最悠久的特许商会，经营林木、毛皮与边疆拓殖驿站。", "threshold":3, "prestige_good":"wood", "bonus_name":"北美红松木材", "founded_year":1670, "origin_countries":["HBC","GBR","ONT","QUE"], "historical":true},
	"mitsui_zaibatsu": {"name":"三井物产株式会社", "building":"silk_plantation", "desc":"日本近代综合商社与财阀中枢，串联生丝出口、煤矿与远洋航运。", "threshold":3, "prestige_good":"silk", "bonus_name":"富冈优质生丝", "founded_year":1876, "origin_countries":["JAP"], "historical":true},
	"suez_syndicate": {"name":"万国苏伊士运河公司", "building":"port", "desc":"莱塞普斯发起的特许航道股份公司，掌控亚欧海运枢纽与港口。", "threshold":4, "prestige_good":"steamers", "bonus_name":"运河优先通行证", "founded_year":1858, "origin_countries":["FRA","GBR","EGY"], "historical":true},
	"rail_barons": {"name":"联合太平洋铁路公司", "building":"rail", "desc":"贯通北美大陆东西干线的主力铁路股份公司。", "threshold":3, "prestige_good":"engines", "bonus_name":"太平洋特快机车", "founded_year":1862, "origin_countries":["USA"], "historical":true},
	"birmingham_munitions": {"name":"伯明翰轻武器公司 (BSA)", "building":"ammunition_factory", "desc":"英格兰工业重镇的定装弹药与军用步枪联合制造商。", "threshold":2, "prestige_good":"ammunition", "bonus_name":"皇家无烟定装弹", "founded_year":1861, "origin_countries":["GBR"], "historical":true},
	"oriental_rubber": {"name":"邓禄普海峡橡胶公司", "building":"rubber_plantation", "desc":"引领东南亚热带三叶橡胶种植园与近代轮胎工业的英资巨头。", "threshold":2, "prestige_good":"rubber", "bonus_name":"海峡精品生胶", "founded_year":1889, "origin_countries":["GBR","NET","FRA"], "historical":true},
	"north_sea_fisheries": {"name":"汉堡-不来梅远洋渔业公司", "building":"fishing", "desc":"北海现代蒸汽拖网渔船联合体，平价稳定供应都市渔产。", "threshold":3, "prestige_good":"fish", "bonus_name":"北海熏制海产", "founded_year":1896, "origin_countries":["PRU","NET","DEN","SWE","GBR"], "historical":true},
	"hanyeping_iron": {"name":"汉冶萍煤铁厂矿公司", "building":"steel", "desc":"张之洞创办并合并汉阳铁厂、大冶铁矿与萍乡煤矿的中国近代钢铁托拉斯。", "threshold":2, "prestige_good":"steel", "bonus_name":"汉阳造特种钢轨", "founded_year":1890, "origin_countries":["CHI"], "exclusive_countries":["CHI"], "historical":true},
	"china_merchants": {"name":"轮船招商局", "building":"shipyard", "desc":"李鸿章筹办的晚清首家官督商办轮船航运企业，争回沿海与长江航权。", "threshold":2, "prestige_good":"steamers", "bonus_name":"招商局远洋商轮", "founded_year":1872, "origin_countries":["CHI"], "exclusive_countries":["CHI"], "historical":true},
	"jingdezhen_imperial": {"name":"景德镇御窑瓷业公司", "building":"porcelain_kiln", "desc":"承袭千年官窑制瓷工艺并面向海内外绅士阶层专供的精品瓷窑。", "threshold":2, "prestige_good":"porcelain", "bonus_name":"景德镇官窑青花", "founded_year":1836, "origin_countries":["CHI"], "exclusive_countries":["CHI"], "historical":true},
	"jardine_matheson": {"name":"怡和洋行 (Jardine Matheson)", "building":"trade_center", "desc":"活跃于广州、香港与远东口岸的英资综合贸易洋行与航运金融银团。", "threshold":3, "prestige_good":"tea", "bonus_name":"怡和远东快船茶", "founded_year":1832, "origin_countries":["GBR","BIC"], "exclusive_countries":["GBR","BIC"], "historical":true},
	"armstrong_whitworth": {"name":"阿姆斯特朗-惠特沃斯重工", "building":"artillery_factory", "desc":"泰恩河畔埃尔斯威克的英国海军巨炮、巡洋舰与重机械兵工厂。", "threshold":2, "prestige_good":"artillery", "bonus_name":"阿姆斯特朗后膛舰炮", "founded_year":1847, "origin_countries":["GBR"], "exclusive_countries":["GBR"], "historical":true},
	"mitsubishi_heavy": {"name":"三菱商事与长崎造船所", "building":"shipyard", "desc":"岩崎弥太郎创立的海运、造船、采矿与重工业财阀。", "threshold":2, "prestige_good":"steamers", "bonus_name":"三菱远洋蒸汽轮", "founded_year":1870, "origin_countries":["JAP"], "exclusive_countries":["JAP"], "historical":true},
	"branobel_oil": {"name":"诺贝尔兄弟石油公司 (Branobel)", "building":"oil_well", "desc":"巴库油田核心开发者，率先投运近代油轮与长距离输油管。", "threshold":2, "prestige_good":"oil", "bonus_name":"巴库精炼煤油", "founded_year":1879, "origin_countries":["RUS","SWE"], "exclusive_countries":["RUS","SWE"], "historical":true},
	"putilov_works": {"name":"普季洛夫重工与兵工厂", "building":"steel", "desc":"圣彼得堡最大的俄罗斯重机车、特种钢材与野战火炮联合兵工厂。", "threshold":2, "prestige_good":"steel", "bonus_name":"涅瓦河特种炮钢", "founded_year":1801, "origin_countries":["RUS"], "exclusive_countries":["RUS"], "historical":true},
	"skoda_works": {"name":"斯柯达重工集团 (Škoda)", "building":"artillery_factory", "desc":"奥匈帝国比尔森核心军工与重型机械厂，铸造奥军攻城重榴弹炮。", "threshold":2, "prestige_good":"artillery", "bonus_name":"波希米亚重型榴弹炮", "founded_year":1859, "origin_countries":["AUS"], "exclusive_countries":["AUS"], "historical":true},
	"saint_gobain": {"name":"圣戈班皇家玻璃工坊", "building":"glassworks", "desc":"承自法兰西王室特许的百年特种玻璃、镜面与建筑材料巨擘。", "threshold":2, "prestige_good":"glass", "bonus_name":"圣戈班光学水晶玻璃", "founded_year":1665, "origin_countries":["FRA"], "exclusive_countries":["FRA"], "historical":true},
	"fiat_turin": {"name":"都灵菲亚特汽车厂 (FIAT)", "building":"auto_factory", "desc":"皮埃蒙特都灵诞生的意大利汽车、航空发动机与重机械先驱。", "threshold":2, "prestige_good":"automobiles", "bonus_name":"都灵精密内燃机车", "founded_year":1899, "origin_countries":["SAR","SIC"], "exclusive_countries":["SAR","SIC"], "historical":true},
	"philips_eindhoven": {"name":"飞利浦电气公司 (Philips)", "building":"electrics_factory", "desc":"荷兰埃因霍温创立的碳丝白炽灯与电信真空管电气名企。", "threshold":2, "prestige_good":"telephones", "bonus_name":"埃因霍温白炽电灯", "founded_year":1891, "origin_countries":["NET"], "exclusive_countries":["NET"], "historical":true},
	"general_electric": {"name":"通用电气公司 (GE)", "building":"electrics_factory", "desc":"由爱迪生通用电气合并而成的北美电力照明与电气设备巨头。", "threshold":2, "prestige_good":"telephones", "bonus_name":"爱迪生电力与电灯", "founded_year":1892, "origin_countries":["USA"], "exclusive_countries":["USA"], "historical":true},
	"singer_sewing": {"name":"胜家机械制造公司 (Singer)", "building":"tools", "desc":"美国首家建立跨国精密机床与标准化零部件销售网的制造巨擘。", "threshold":3, "prestige_good":"tools", "bonus_name":"胜家精密缝纫机械", "founded_year":1851, "origin_countries":["USA"], "exclusive_countries":["USA"], "historical":true},
	"ottoman_rail": {"name":"安纳托利亚帝国铁路公司", "building":"rail", "desc":"横穿伊斯坦布尔与近东腹地的帝国干线铁路工程特许公司。", "threshold":2, "prestige_good":"engines", "bonus_name":"东方快车干线机车", "founded_year":1888, "origin_countries":["TUR","PRU"], "exclusive_countries":["TUR","PRU"], "historical":true}
}

const INSTITUTIONS := {
	# cost = 每档占用的官僚容量；weekly = 每档每周财政拨款（随人口规模与纸张价格浮动）。
	"schools": {"id":"schools", "name":"国民教育署", "law_group":"education_system", "cost":12.0, "weekly":240.0, "build_cost":18000.0, "build_weeks":10, "max_by_law":{"no_schools":0, "church_schools":3, "schools":5}, "desc":"需教育法案允许后在首都动工（£18,000 / 10 周）。每档每周拨款约 £240：+4% 识字目标、+5% 科研传播。"},
	"academies": {"id":"academies", "name":"国家科学院", "law_group":"education_system", "cost":22.0, "weekly":1450.0, "build_cost":65000.0, "build_weeks":22, "max_by_law":{"no_schools":0, "church_schools":2, "schools":5}, "seed_level":0, "desc":"须先废除《无公共教育》，通过《教会学校》（上限2档）或《公共学校》（上限5档）后才能在首都兴建（£65,000 / 22 周）。每档每周拨款约 £1,450、占用 22 行政容量：科研速度 +10%，创新上限 +6 点。"},
	"health": {"id":"health", "name":"公共卫生署", "law_group":"health_system", "cost":12.0, "weekly":260.0, "build_cost":22000.0, "build_weeks":12, "max_by_law":{"no_health":0, "charity_hospitals":3, "health":5}, "desc":"需医疗法案允许后在首都动工（£22,000 / 12 周）。每档每周拨款约 £260：+0.15 生活水平目标并降低疫病减员。"},
	"police": {"id":"police", "name":"国内治安署", "law_group":"policing", "cost":10.0, "weekly":180.0, "build_cost":15000.0, "build_weeks":8, "max_by_law":{"no_police":0, "local_police":3, "police":5, "militarized_police":5}, "desc":"需治安法案允许后在首都动工（£15,000 / 8 周）。每档每周拨款约 £180：抑制 12% 全国激进思潮增幅。"},
	"colonial": {"id":"colonial", "name":"海外拓殖署", "law_group":"colonization", "cost":14.0, "weekly":200.0, "build_cost":16000.0, "build_weeks":9, "max_by_law":{"no_colonial_affairs":0, "frontier_colonization":3, "colonization":5, "colonial_exploitation":5}, "desc":"需殖民法案允许后在首都动工（£16,000 / 9 周）。每档每周拨款约 £200：加速殖民推进 +12%。"},
	"welfare": {"id":"welfare", "name":"社会保障署", "law_group":"welfare", "cost":12.0, "weekly":2800.0, "build_cost":25000.0, "build_weeks":14, "max_by_law":{"no_welfare":0, "poor_laws":3, "welfare":5}, "desc":"需福利法案允许后在首都动工（£25,000 / 14 周）。每档每周拨付约 £2,800 救济与补贴，直接计入下层居民可支配收入。"},
	"home_affairs": {"id":"home_affairs", "name":"内务宪政局", "law_group":"free_speech", "cost":10.0, "weekly":160.0, "build_cost":14000.0, "build_weeks":8, "max_by_law":{"state_censorship":3, "censorship":4}, "desc":"需言论法案允许后在首都动工（£14,000 / 8 周）。每档每周拨款约 £160：稳固全国效忠派并制约革命爆发。"}
}

const WARGOALS := {
	"conquer": {"id":"conquer", "name":"吞并目标州", "kind":"conquer_state", "tier":"primary", "contest":"target_state", "requires":"", "infamy":14.0, "maneuvers":20, "desc":"占领目标州后永久并入我国版图。", "effect":"目标州所有权划归我方"},
	"recognize": {"id":"recognize", "name":"强迫外交承认", "kind":"force_recognition", "tier":"primary", "contest":"capital", "requires":"", "infamy":4.0, "maneuvers":15, "desc":"以胜战迫使对方承认我国列强地位并立即晋升大国序列。", "effect":"正式晋升承认国，威望+15"},
	"subjugate": {"id":"subjugate", "name":"纳入保护附庸", "kind":"make_vassal", "tier":"primary", "contest":"capital", "requires":"", "infamy":18.0, "maneuvers":30, "desc":"将目标主权国纳为我方附庸属国，收取15%岁贡并强制参战。", "effect":"确立附庸关系，按周征收15%岁贡"},
	"reparations": {"id":"reparations", "name":"征收战争赔款", "kind":"money_transfer", "tier":"escalation", "contest":"none", "requires":"", "infamy":6.0, "maneuvers":10, "desc":"胜后持续五年每周向我国交付固定战争赔款与财政补偿。", "effect":"五年内每周收取对方财政基准赔款"},
	"open_market": {"id":"open_market", "name":"强迫开放市场", "kind":"open_market", "tier":"escalation", "contest":"capital", "requires":"", "infamy":7.0, "maneuvers":15, "desc":"迫使对方解除关税保护壁垒，纳入自由通商协定网。", "effect":"强行缔结双边自由商约"},
	"annex_country": {"id":"annex_country", "name":"吞并整个国家", "kind":"annex_country", "tier":"primary", "contest":"capital", "requires":"", "infamy":35.0, "maneuvers":40, "desc":"彻底消灭目标政权，接管其全部领土及下属附庸。", "effect":"吞并目标国全部州域及附庸"},
	"make_puppet": {"id":"make_puppet", "name":"建立傀儡政权", "kind":"make_puppet", "tier":"primary", "contest":"capital", "requires":"", "infamy":22.0, "maneuvers":35, "desc":"建立高度受控的傀儡政权，收取20%岁贡并强制随同参战。", "effect":"确立傀儡国，岁贡20%且强制参战"},
	"make_dominion": {"id":"make_dominion", "name":"设立海外自治领", "kind":"make_dominion", "tier":"primary", "contest":"capital", "requires":"", "infamy":12.0, "maneuvers":25, "desc":"设立享有自治权的自治领，收取10%岁贡且不强制随同参战。", "effect":"确立自治领，岁贡10%，自主参战"},
	"take_treaty_port": {"id":"take_treaty_port", "name":"割让通商口岸", "kind":"take_treaty_port", "tier":"escalation", "contest":"target_state", "requires":"", "infamy":8.0, "maneuvers":15, "desc":"夺取沿海关键港口作为通商口岸，绕过关税打通市场。", "effect":"割让沿海通商口岸并获得自由通商特权"},
	"ban_slavery": {"id":"ban_slavery", "name":"强制废除奴隶制", "kind":"ban_slavery", "tier":"escalation", "contest":"capital", "requires":"slavery_prohibited", "infamy":5.0, "maneuvers":15, "desc":"迫使目标国废除蓄奴制度并推行自由劳动力法令。", "effect":"强制目标国颁布废奴法令"},
	"cut_down_to_size": {"id":"cut_down_to_size", "name":"遏制扩张霸权", "kind":"cut_down_to_size", "tier":"primary", "contest":"capital", "requires":"", "infamy":10.0, "maneuvers":25, "desc":"严惩侵略者，迫使其吐出近十年吞并的非核心州及征服附庸。", "effect":"恢复被兼并州原主所有权"},
	"humiliation": {"id":"humiliation", "name":"羞辱并削减威望", "kind":"humiliation", "tier":"escalation", "contest":"capital", "requires":"", "infamy":5.0, "maneuvers":10, "desc":"羞辱敌国以剥夺其大国威望，并在停战期内禁止其对我发起博弈。", "effect":"敌国威望-25，我方威望+12"},
	"liberate_country": {"id":"liberate_country", "name":"解放主权国家", "kind":"liberate_country", "tier":"primary", "contest":"target_state", "requires":"", "infamy":5.0, "maneuvers":20, "desc":"从侵占者手中解放被兼并的主权国家，恢复其独立地位。", "effect":"解放被占领土并重建主权独立国"},
	"liberate_subject": {"id":"liberate_subject", "name":"解放附庸属国", "kind":"liberate_subject", "tier":"escalation", "contest":"capital", "requires":"target_has_subject", "infamy":8.0, "maneuvers":20, "desc":"解除目标国对其附庸的控制权，令该附庸获得完全主权独立。", "effect":"解除敌国附庸条约，令其独立"},
	"return_state": {"id":"return_state", "name":"收复法理声索州", "kind":"return_state", "tier":"primary", "contest":"target_state", "requires":"has_claim", "infamy":4.0, "maneuvers":15, "desc":"收复我国拥有历史与法理声索的失地。", "effect":"收复声索州，以极低恶名并入版图"},
	"transfer_subject": {"id":"transfer_subject", "name":"转交附庸宗主权", "kind":"transfer_subject", "tier":"escalation", "contest":"capital", "requires":"target_has_subject", "infamy":15.0, "maneuvers":25, "desc":"迫使敌国交出其附庸国的宗主权，改由我国管辖。", "effect":"将敌方附庸转为我方管辖"},
	"regime_change": {"id":"regime_change", "name":"强制政权更迭", "kind":"regime_change", "tier":"escalation", "contest":"capital", "requires":"", "infamy":12.0, "maneuvers":25, "desc":"推翻敌对反动政府，强制推行与我国一致的宪政与治理法案。", "effect":"强行更迭目标国政体法律"},
	"increase_autonomy": {"id":"increase_autonomy", "name":"提升附庸自治等级", "kind":"increase_autonomy", "tier":"primary", "contest":"capital", "requires":"is_subject", "infamy":4.0, "maneuvers":20, "desc":"作为附庸国向宗主发起博弈，争取更高级别的内政与外交自治。", "effect":"附庸自治等级提升一级"},
	"reduce_autonomy": {"id":"reduce_autonomy", "name":"削减附庸自治等级", "kind":"reduce_autonomy", "tier":"escalation", "contest":"capital", "requires":"target_is_subject", "infamy":8.0, "maneuvers":20, "desc":"收紧对属国的控制，削减其自治等级直至完全一体化。", "effect":"属国自治等级降低一级"}
}

const MOBILIZATION_OPTIONS := {
	"supplies_basic": {
		"id": "supplies_basic", "name": "基础军粮口粮", "group": "supplies", "requires_tech": "",
		"goods_cost": {"grain": 0.0003},
		"unit_modifier": {"power": 1.0, "advance": 1.0, "losses": 1.0, "morale_recovery": 0.0, "recovery_rate": 0.0},
		"desc": "常规谷物口粮配给，满足最基础行军与野战生存需求。"
	},
	"supplies_extra": {
		"id": "supplies_extra", "name": "优质罐头与肉食", "group": "supplies", "requires_tech": "canneries",
		"goods_cost": {"groceries": 0.0002, "livestock": 0.0001},
		"unit_modifier": {"power": 1.10, "advance": 1.05, "losses": 0.95, "morale_recovery": 0.05, "recovery_rate": 0.0},
		"desc": "增发罐头食品与鲜肉：战斗力+10%、推进速度+5%、战斗损耗-5%。"
	},
	"supplies_luxurious": {
		"id": "supplies_luxurious", "name": "奢华精制膳食", "group": "supplies", "requires_tech": "canneries",
		"goods_cost": {"groceries": 0.0003, "livestock": 0.0002, "liquor": 0.0001},
		"unit_modifier": {"power": 1.18, "advance": 1.08, "losses": 0.90, "morale_recovery": 0.10, "recovery_rate": 0.0},
		"desc": "高规格精致野战补给：战斗力+18%、损耗-10%、士气恢复+10%。"
	},
	"supplements_tobacco": {
		"id": "supplements_tobacco", "name": "军用烟草配给", "group": "supplements", "requires_tech": "",
		"goods_cost": {"tobacco": 0.0002},
		"unit_modifier": {"power": 1.0, "advance": 1.0, "losses": 1.0, "morale_recovery": 0.10, "recovery_rate": 0.0},
		"desc": "发放军用卷烟与烟丝，舒缓士兵心理压力：士气恢复速度+10%。"
	},
	"supplements_liquor": {
		"id": "supplements_liquor", "name": "战前烈酒配给", "group": "supplements", "requires_tech": "",
		"goods_cost": {"liquor": 0.0002},
		"unit_modifier": {"power": 1.08, "advance": 1.0, "losses": 1.04, "morale_recovery": 0.08, "recovery_rate": 0.0},
		"desc": "突击前配发烈酒：冲击力+8%，士气恢复+8%，但纪律损耗+4% (烈酒互斥)。"
	},
	"supplements_opium": {
		"id": "supplements_opium", "name": "药用镇痛配给", "group": "supplements", "requires_tech": "pharmaceuticals",
		"goods_cost": {"opium": 0.00015},
		"unit_modifier": {"power": 1.0, "advance": 1.0, "losses": 0.92, "morale_recovery": 0.0, "recovery_rate": 0.15},
		"desc": "前线配给药用镇痛鸦片剂：战损-8%、伤员战后康复率+15%。"
	},
	"transport_rail": {
		"id": "transport_rail", "name": "铁路专列输送", "group": "transport", "requires_tech": "railways",
		"goods_cost": {"coal": 0.0002, "steel": 0.0001},
		"unit_modifier": {"power": 1.0, "advance": 1.15, "losses": 1.0, "morale_recovery": 0.0, "recovery_rate": 0.0, "mobilization_speed": 1.30},
		"desc": "动员军列优先调度：动员速度加快30%、战线机动推进+15%。"
	},
	"transport_forced_march": {
		"id": "transport_forced_march", "name": "昼夜强行军", "group": "transport", "requires_tech": "",
		"goods_cost": {},
		"unit_modifier": {"power": 1.0, "advance": 1.20, "losses": 1.15, "morale_recovery": -0.05, "recovery_rate": 0.0, "mobilization_speed": 1.25},
		"desc": "昼夜急行军抢占要冲：推进+20%，但士兵非战斗损耗+15%。"
	},
	"medical_first_aid": {
		"id": "medical_first_aid", "name": "战地绷带急救", "group": "medical", "requires_tech": "",
		"goods_cost": {"fabric": 0.0002, "liquor": 0.0001},
		"unit_modifier": {"power": 1.0, "advance": 1.0, "losses": 1.0, "morale_recovery": 0.0, "recovery_rate": 0.20},
		"desc": "配发棉纱绷带与酒精：伤员恢复率+20%，战死减员显著降低。"
	},
	"medical_field_hospitals": {
		"id": "medical_field_hospitals", "name": "随军野战医院", "group": "medical", "requires_tech": "pharmaceuticals",
		"goods_cost": {"fabric": 0.0003, "opium": 0.0002, "tools": 0.0001},
		"unit_modifier": {"power": 1.0, "advance": 1.0, "losses": 1.0, "morale_recovery": 0.0, "recovery_rate": 0.40},
		"desc": "配备随军外科医生与野战床位：伤员康复率+40%，保全老兵。"
	}
}

const CONSUMPTION_TAX_GOODS := ["tea", "coffee", "sugar", "tobacco", "porcelain", "clothes", "glass", "silk", "groceries"]

const COMPANY_CHARTERS := {
	"trade": {"id":"trade", "name":"贸易特许状", "desc":"该公司获得海外自由设站特权：贸易优势+18、商船运力+20。", "adv":18.0, "convoy":20.0, "output":0.06, "prosperity":0.8},
	"industrial": {"id":"industrial", "name":"工业垄断状", "desc":"豁免行业竞争并统筹原料配额：目标产业产出再+10%，股息+15%。", "adv":4.0, "convoy":0.0, "output":0.10, "prosperity":1.2},
	"colonial": {"id":"colonial", "name":"殖民拓殖状", "desc":"授权公司代管海外投资与未建制开发：殖民速度+30%、境外投资折扣20%。", "adv":8.0, "convoy":12.0, "output":0.04, "prosperity":1.0},
	"monopoly": {"id":"monopoly", "name":"皇家专营权", "desc":"授予商品特许垄断权与皇家背书：公司繁荣增速+50%、产出精致名牌商品。", "adv":10.0, "convoy":5.0, "output":0.12, "prosperity":1.6}
}

const PRODUCTION_METHODS := {
	"basic": {"name":"传统工坊", "tech":"", "out_mult":1.00, "in_mult":1.00, "desc":"常规人力与手工工具协同，单级规模与原料消耗较低。"},
	"steam": {"name":"蒸汽大工场", "tech":"mechanization", "out_mult":1.50, "in_mult":1.40, "desc":"蒸汽动力联轴大工场：投入产出同步放大（产出×1.50、原料×1.40）并增耗煤炭。"},
	"electric": {"name":"电气化大工厂", "tech":"electricity", "out_mult":2.15, "in_mult":1.92, "desc":"电动机床与全厂电气照明：大工厂化吞吐跃升（产出×2.15、原料×1.92），拉动电力与铜材。"},
	"assembly": {"name":"流水线巨厂", "tech":"conveyor_assembly", "out_mult":2.95, "in_mult":2.55, "desc":"泰勒制流水线与互换零件巨厂：单级吞吐近三倍（产出×2.95、原料×2.55），大幅拉动电力与钢铁。"}
}

const PM_TIER_ORDER := ["basic", "steam", "electric", "assembly"]

const SECTOR_PRODUCTION_METHODS := {
	"industry": {
		"basic": {"name": "传统工坊手艺", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "以熟练工匠与基础机具作业，单级规模与能耗较低。"},
		"steam": {"name": "蒸汽动力大工场", "out_mult": 1.50, "in_mult": 1.40, "extra": {"coal": 5.0}, "desc": "蒸汽机驱动主轴与锻锤：工厂吞吐放大（产出×1.50、原料×1.40），显著拉动燃煤需求。"},
		"electric": {"name": "电气化大工厂", "out_mult": 2.15, "in_mult": 1.92, "extra": {"electricity": 4.5, "coal": 2.0, "copper": 1.5}, "desc": "独立电动机与重型机床普及：大工厂化量产跃升（产出×2.15、原料×1.92），强力拉动电力与铜材。"},
		"assembly": {"name": "泰勒制流水线巨厂", "out_mult": 2.95, "in_mult": 2.55, "extra": {"electricity": 7.5, "steel": 3.5, "coal": 2.5, "copper": 2.0}, "desc": "标准化互换零件与机械传送带巨型工厂：吞吐近三倍（产出×2.95、原料×2.55），盈利与能耗同步放大。"},
	},
	"agriculture": {
		"basic": {"name": "传统农耕畜力", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "依赖人力与役畜耕作，化肥与农机投入为零。"},
		"steam": {"name": "化肥施肥与蒸汽脱粒", "out_mult": 1.38, "in_mult": 1.28, "extra": {"fertilizer": 4.0, "tools": 2.0}, "desc": "施用化学肥料并引入蒸汽脱粒机：单级农产产出×1.38，拉动化肥与农具需求。"},
		"electric": {"name": "合成氮肥与机械灌溉", "out_mult": 1.85, "in_mult": 1.62, "extra": {"fertilizer": 8.0, "tools": 3.0, "engines": 1.5}, "desc": "规模化施用氮肥并配机械抽水冷链：大农场产出×1.85，消耗大量化肥、工具与发动机。"},
		"assembly": {"name": "拖拉机集约大农庄", "out_mult": 2.40, "in_mult": 2.00, "extra": {"fertilizer": 11.0, "oil": 3.5, "engines": 2.5, "tools": 3.5}, "desc": "重型内燃拖拉机与联合收割机成片作业：农牧吞吐×2.40，深度绑定石化与机械工业。"},
	},
	"extraction": {
		"basic": {"name": "鹤嘴锄手工采掘", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "纯手工作业与木架支护，采掘规模受限。"},
		"steam": {"name": "常压蒸汽排水与风钻", "out_mult": 1.42, "in_mult": 1.32, "extra": {"coal": 3.5, "tools": 2.5}, "desc": "蒸汽泵深井排水与机械风钻开采：矿产吞吐×1.42，消耗煤炭与工业工具。"},
		"electric": {"name": "炸药爆破与电力卷扬", "out_mult": 1.95, "in_mult": 1.72, "extra": {"explosives": 3.5, "electricity": 2.5, "tools": 3.5}, "desc": "工业炸药爆破配电动卷扬矿车：大型机械化矿井产出×1.95，强力拉动炸药与电力。"},
		"assembly": {"name": "柴油掘进与自动选矿", "out_mult": 2.55, "in_mult": 2.15, "extra": {"oil": 4.0, "engines": 2.5, "explosives": 5.0, "tools": 4.0}, "desc": "大型柴油掘进机与传送带自动选矿厂：超大型矿场吞吐×2.55，重度消耗燃油、引擎与炸药。"},
	},
	"forces": {
		"basic": {"name": "滑膛队列与风帆战舰", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "传统前装滑膛枪编队与木壳风帆巡防。"},
		"steam": {"name": "线膛步兵与铁甲汽船", "out_mult": 1.35, "in_mult": 1.35, "extra": {"arms": 1.5, "ammunition": 1.5, "artillery": 0.8}, "desc": "换装后膛步枪、线膛炮与蒸汽铁甲战列，战备消耗同步扩大。"},
		"electric": {"name": "堑壕连发火网与无畏舰", "out_mult": 1.80, "in_mult": 1.70, "extra": {"ammunition": 3.0, "artillery": 1.8, "radios": 0.6}, "desc": "速射机枪、重炮群与无线电校射协同作战，工业弹药消耗剧增。"},
		"assembly": {"name": "机械化摩托化纵深兵团", "out_mult": 2.35, "in_mult": 2.10, "extra": {"oil": 2.5, "automobiles": 1.2, "ammunition": 4.5, "artillery": 2.5}, "desc": "装甲卡车与燃油补给驱动的全机械化重装兵团。"},
	},
	"maritime": {
		"basic": {"name": "木船驿道与老式码埠", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "传统帆船与马车货栈衔接国内贸易。"},
		"steam": {"name": "蒸汽机车与钢壳汽船", "out_mult": 1.45, "in_mult": 1.35, "extra": {"coal": 3.0, "engines": 1.5}, "desc": "铁路干线与大型蒸汽船坞协同扩能：运力与造船吞吐×1.45，增耗燃煤与引擎。"},
		"electric": {"name": "电气调度与远洋蒸汽商轮", "out_mult": 2.00, "in_mult": 1.78, "extra": {"coal": 3.5, "electricity": 2.5, "engines": 2.0}, "desc": "全天候电动门机与大型船台：航运与基建吞吐翻倍（×2.00），拉动电力与引擎。"},
		"assembly": {"name": "内燃机车与近代巨型船港", "out_mult": 2.65, "in_mult": 2.25, "extra": {"oil": 3.0, "engines": 3.0, "electricity": 3.0}, "desc": "柴油干线机车与自动化深水巨港：吞吐×2.65，重度消耗燃油、引擎与电力。"},
	},
	"civic": {
		"basic": {"name": "手抄档案与传统讲席", "out_mult": 1.00, "in_mult": 1.00, "extra": {}, "desc": "依赖人力文书抄录，纸张与现代设备耗用少。"},
		"steam": {"name": "标准化档案柜与近代学院", "out_mult": 1.35, "in_mult": 1.22, "extra": {"paper": 1.2}, "desc": "按科分类案卷并扩建实验讲席：行政、科研与城镇服务效能×1.35。"},
		"electric": {"name": "电报电话中枢与研究学部", "out_mult": 1.75, "in_mult": 1.48, "extra": {"paper": 1.8, "electricity": 0.6}, "desc": "借电气照明与近代通信网实现全国政务科研协同：效能×1.75。"},
		"assembly": {"name": "机械统计与电气研究院", "out_mult": 2.25, "in_mult": 1.75, "extra": {"paper": 2.2, "telephones": 0.6, "electricity": 0.8}, "desc": "打孔制表机配全电气化高校群：政务、科研与大都市服务效能×2.25。"},
	},
}


static func building_sector(bid: String) -> String:
	if bid in ["farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm", "ranch", "coffee_plantation", "tea_plantation", "sugar_plantation", "tobacco_plantation", "cotton", "silk_plantation", "vineyard", "orchard", "banana_plantation", "dye_plantation", "rubber_plantation", "opium_plantation"]:
		return "agriculture"
	if bid in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_mine", "gold_fields", "silver_mine", "logging", "whaling", "fishing", "oil_well"]:
		return "extraction"
	if bid in ["barracks", "naval_base", "conscription_center"]:
		return "forces"
	if bid in ["port", "shipyard", "steamer_shipyard", "rail", "trade_center", "monument_canal"]:
		return "maritime"
	if bid in ["government_admin", "university", "arts_academy", "urban_center", "manor_house", "financial_district", "skyscraper", "monument_big_ben", "monument_eiffel", "monument_statue_of_liberty", "monument_forbidden_city", "monument_kremlin"]:
		return "civic"
	return "industry"


static func building_cp_cost(bid: String) -> float:
	var spec: Dictionary = BUILDINGS.get(bid, {})
	var base_cp: float = float(spec.get("cp_cost", 400))
	if bool(spec.get("monument", false)):
		return base_cp
	return roundf(base_cp * 2.35)


static func pm_tier_index(pm: String) -> int:
	return maxi(0, PM_TIER_ORDER.find(pm))


static func building_refit_cp_cost(bid: String, levels: int = 1, from_pm: String = "basic", target_pm: String = "steam") -> float:
	var spec: Dictionary = BUILDINGS.get(bid, {})
	var base_cp: float = float(spec.get("cp_cost", 400))
	# 改装工期显著短于新建建筑（约占 12%~18% 建造点），用较短周数完成产线工艺改造
	var unit_cp: float = clampf(base_cp * 0.16, 40.0, 140.0)
	var diff: int = pm_tier_index(target_pm) - pm_tier_index(from_pm)
	var step_mult: float = 0.55 if diff < 0 else (1.0 + maxf(0.0, float(diff - 1)) * 0.22)
	var lvl_mult: float = 1.0 + minf(float(maxi(0, levels - 1)) * 0.08, 0.80)
	return roundf(clampf(unit_cp * step_mult * lvl_mult, 30.0, 260.0))


static func building_refit_cost(bid: String, levels: int = 1, from_pm: String = "basic", target_pm: String = "steam") -> float:
	var diff: int = pm_tier_index(target_pm) - pm_tier_index(from_pm)
	if diff <= 0:
		return 0.0
	var base_cost: float = float(BUILDINGS.get(bid, {}).get("cost", 4000))
	var lvl_mult: float = 1.0 + minf(float(maxi(0, levels - 1)) * 0.05, 0.60)
	return roundf(base_cost * 0.08 * float(diff) * lvl_mult)


static func construction_sector_cp(pm: String) -> float:
	return float(CONSTRUCTION_PM_CP.get(pm, 2.0))


static func construction_sector_pm_label(pm: String) -> String:
	match pm:
		"steam":
			return "铁架施工 (+5 建造点/级)"
		"electric":
			return "钢架施工 (+10 建造点/级)"
		"assembly":
			return "电弧焊预制 (+15 建造点/级)"
		_:
			return "木构脚手架 (+2 建造点/级)"


static func sector_pm_info(bid: String, pm: String) -> Dictionary:
	var base: Dictionary = PRODUCTION_METHODS.get(pm, PRODUCTION_METHODS["basic"])
	var sec: String = building_sector(bid)
	var override: Dictionary = SECTOR_PRODUCTION_METHODS.get(sec, {}).get(pm, {})
	if override.is_empty():
		return base
	var merged: Dictionary = base.duplicate()
	for k in override:
		merged[k] = override[k]
	return merged


static func group_laws(group_id: String) -> Array:
	var out: Array = []
	for lid in LAWS:
		if str(LAWS[lid].get("law_group", "")) == group_id:
			out.append(lid)
	return out


static func law_group_id(law_id: String) -> String:
	return str(LAWS.get(law_id, {}).get("law_group", ""))


const PROF_ORDER := [
	"academics", "aristocrats", "bureaucrats", "capitalists", "clergymen",
	"clerks", "engineers", "farmers", "laborers", "machinists",
	"officers", "peasants", "shopkeepers", "slaves", "soldiers",
]

const IG_ORDER := ["工业家", "地主", "知识分子", "工会", "武装力量", "虔信者", "乡村民众", "小市民"]

const POP_TYPES := {
	"academics": {"name": "学者", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 4.0, "edu_target": 0.85, "dep_ratio": 0.50, "qual_gate": 0.65, "color": "7bb0c4", "desc": "任教于大学与研究机构，决定国家科研速度与资质门槛。"},
	"aristocrats": {"name": "贵族", "tier": "上层", "tier_idx": 2, "qol": 20.0, "wage_w": 5.0, "edu_target": 0.65, "dep_ratio": 0.00, "qual_gate": 0.55, "color": "b4977b", "desc": "持有农业庄园地产并汲取地租分红，主要支持地主集团。"},
	"bureaucrats": {"name": "官僚", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 4.0, "edu_target": 0.55, "dep_ratio": 0.50, "qual_gate": 0.45, "color": "8fa898", "desc": "维系政府行政机关与税收征收效率，支撑国家机构运转。"},
	"capitalists": {"name": "资本家", "tier": "上层", "tier_idx": 2, "qol": 20.0, "wage_w": 5.0, "edu_target": 0.75, "dep_ratio": 0.00, "qual_gate": 0.60, "color": "c9a66b", "desc": "投资工矿与商业企业并将股息再投入私人投资池。"},
	"clergymen": {"name": "神职人员", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 3.0, "edu_target": 0.78, "dep_ratio": 0.50, "qual_gate": 0.45, "color": "b7aa7d", "desc": "主持传统教会教育、慈善医疗与社会教化。"},
	"clerks": {"name": "职员", "tier": "下层", "tier_idx": 0, "qol": 7.0, "wage_w": 1.5, "edu_target": 0.35, "dep_ratio": 0.50, "qual_gate": 0.20, "color": "96aba0", "desc": "处理商行账簿、市政档案与工厂文书工作。"},
	"engineers": {"name": "工程师", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 3.0, "edu_target": 0.80, "dep_ratio": 0.50, "qual_gate": 0.55, "color": "6c97a8", "desc": "操作蒸汽机、电气设备与精密化工厂的核心技术人才。"},
	"farmers": {"name": "自耕农", "tier": "下层", "tier_idx": 0, "qol": 10.0, "wage_w": 2.0, "edu_target": 0.16, "dep_ratio": 0.50, "qual_gate": 0.02, "color": "a0b181", "desc": "在商品化农场与种植园劳作，享有稳定市场报酬。"},
	"laborers": {"name": "劳工", "tier": "下层", "tier_idx": 0, "qol": 5.0, "wage_w": 1.0, "edu_target": 0.08, "dep_ratio": 0.50, "qual_gate": 0.00, "color": "8a8a86", "desc": "构成矿山、工厂与基建主力体力劳动者，对粮价极为敏感。"},
	"machinists": {"name": "技工", "tier": "下层", "tier_idx": 0, "qol": 7.0, "wage_w": 1.5, "edu_target": 0.24, "dep_ratio": 0.50, "qual_gate": 0.12, "color": "b98073", "desc": "掌握近代机床与蒸汽动力操作的熟练工人，工会骨干来源。"},
	"officers": {"name": "军官", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 5.0, "edu_target": 0.60, "dep_ratio": 0.50, "qual_gate": 0.50, "color": "a68a8b", "desc": "指挥常备陆海军部队并主导国防参谋体系。"},
	"peasants": {"name": "农民", "tier": "下层", "tier_idx": 0, "qol": 5.0, "wage_w": 0.2, "edu_target": 0.03, "dep_ratio": 0.25, "qual_gate": 0.00, "color": "83936c", "desc": "依托可耕地从事自给生计农业，工业化后逐步转为正规工人。"},
	"shopkeepers": {"name": "店主", "tier": "中层", "tier_idx": 1, "qol": 10.0, "wage_w": 3.0, "edu_target": 0.32, "dep_ratio": 0.50, "qual_gate": 0.22, "color": "b09c72", "desc": "经营城市商铺、贸易行栈与地方商业服务。"},
	"slaves": {"name": "奴隶", "tier": "下层", "tier_idx": 0, "qol": 1.0, "wage_w": 0.0, "edu_target": 0.00, "dep_ratio": 0.00, "qual_gate": 0.00, "color": "685c54", "desc": "无薪被迫劳动且被剥夺政治权利；颁布废奴法后将转为自由劳工。"},
	"soldiers": {"name": "士兵", "tier": "下层", "tier_idx": 0, "qol": 7.0, "wage_w": 1.5, "edu_target": 0.14, "dep_ratio": 0.50, "qual_gate": 0.02, "color": "947878", "desc": "驻扎兵营与军港的现役军士水兵，维系国防动员规模。"},
}


static func building_prof_shares(bid: String, pm: String = "basic") -> Dictionary:
	var sec: String = building_sector(bid)
	var sh: Dictionary = {}
	match sec:
		"agriculture":
			if bid in ["farm", "ranch", "orchard", "vineyard"]:
				sh = {"farmers": 0.56, "laborers": 0.34, "clergymen": 0.04, "aristocrats": 0.06}
			else:
				sh = {"laborers": 0.68, "farmers": 0.22, "clergymen": 0.03, "aristocrats": 0.07}
		"extraction":
			sh = {"laborers": 0.72, "machinists": 0.12, "engineers": 0.04, "clerks": 0.04, "capitalists": 0.04, "shopkeepers": 0.04}
		"forces":
			sh = {"soldiers": 0.84, "officers": 0.10, "laborers": 0.04, "clerks": 0.02}
		"maritime":
			sh = {"laborers": 0.44, "clerks": 0.20, "shopkeepers": 0.18, "machinists": 0.10, "capitalists": 0.05, "engineers": 0.03}
		"civic":
			if bid == "government_admin":
				sh = {"bureaucrats": 0.46, "clerks": 0.44, "clergymen": 0.06, "laborers": 0.04}
			else:
				sh = {"academics": 0.46, "clerks": 0.28, "clergymen": 0.16, "laborers": 0.10}
		_:
			sh = {"laborers": 0.52, "machinists": 0.24, "engineers": 0.08, "clerks": 0.08, "capitalists": 0.04, "shopkeepers": 0.04}
	if pm == "steam" and sec in ["industry", "extraction", "maritime"]:
		sh["laborers"] = maxf(0.20, float(sh.get("laborers", 0.5)) - 0.10)
		sh["machinists"] = float(sh.get("machinists", 0.1)) + 0.07
		sh["engineers"] = float(sh.get("engineers", 0.03)) + 0.03
	elif pm == "electric" and sec in ["industry", "extraction", "maritime"]:
		sh["laborers"] = maxf(0.14, float(sh.get("laborers", 0.5)) - 0.16)
		sh["machinists"] = float(sh.get("machinists", 0.1)) + 0.10
		sh["engineers"] = float(sh.get("engineers", 0.03)) + 0.06
	elif pm == "assembly" and sec in ["industry", "extraction", "maritime"]:
		sh["laborers"] = maxf(0.10, float(sh.get("laborers", 0.5)) - 0.22)
		sh["machinists"] = float(sh.get("machinists", 0.1)) + 0.13
		sh["engineers"] = float(sh.get("engineers", 0.03)) + 0.09
	elif pm in ["electric", "assembly"] and sec == "agriculture":
		var shift: float = 0.08 if pm == "electric" else 0.14
		sh["laborers"] = maxf(0.12, float(sh.get("laborers", 0.34)) - shift)
		sh["machinists"] = float(sh.get("machinists", 0.0)) + shift * 0.70
		sh["engineers"] = float(sh.get("engineers", 0.0)) + shift * 0.30
	return sh


static func tag_color(tag: String, salt: float = 0.0) -> Color:
	var h: int = 0
	for i in range(tag.length()):
		h = (h * 31 + tag.unicode_at(i)) & 0x7FFFFFFF
	return Color.from_hsv(fmod(float(h % 997) / 997.0 + salt, 1.0), 0.44, 0.78, 1.0)


static func culture_color(cid: String) -> Color:
	return CultureColors.culture_color(cid)


static func religion_color(rid: String) -> Color:
	return CultureColors.religion_color(rid)


const CULTURE_NAME_FIXES := {
	"cajun": "卡津人",
	"yemenite": "也门阿拉伯人",
}


const STRATEGIC_REGION_ORDER := [
	"north_america", "central_america", "south_america",
	"western_europe", "eastern_europe", "siberia",
	"north_africa", "middle_east", "west_africa", "east_africa", "southern_africa",
	"central_asia", "south_asia", "east_asia", "southeast_asia", "oceania",
]

const STRATEGIC_REGIONS := {
	"north_america": {"name": "北美大陆", "color": "4e7eb5"},
	"central_america": {"name": "中美与加勒比", "color": "459978"},
	"south_america": {"name": "南美大陆", "color": "6aa356"},
	"western_europe": {"name": "西欧与不列颠", "color": "5c78ad"},
	"eastern_europe": {"name": "东欧与巴尔干", "color": "538754"},
	"siberia": {"name": "西伯利亚与远东草原", "color": "66948a"},
	"north_africa": {"name": "北非地中海沿岸", "color": "c49f54"},
	"middle_east": {"name": "中东与阿拉伯", "color": "b58347"},
	"west_africa": {"name": "西非与几内亚湾", "color": "c4734d"},
	"east_africa": {"name": "东非与非洲之角", "color": "8f6e9e"},
	"southern_africa": {"name": "南部非洲", "color": "5e9176"},
	"central_asia": {"name": "中亚草原", "color": "9c8d56"},
	"south_asia": {"name": "印度与南亚", "color": "bf6d52"},
	"east_asia": {"name": "东亚", "color": "cfa340"},
	"southeast_asia": {"name": "东南亚群岛", "color": "5999a3"},
	"oceania": {"name": "大洋洲", "color": "578ab0"},
}


static func strategic_region_for(rmeta: Dictionary) -> String:
	var cont: String = str(rmeta.get("continent", ""))
	var ctr: Array = rmeta.get("center", [0.0, 0.0])
	var lon: float = float(ctr[0]) if ctr.size() >= 1 else 0.0
	var lat: float = float(ctr[1]) if ctr.size() >= 2 else 0.0
	match cont:
		"americas":
			if lat >= 13.0:
				return "north_america"
			if lat >= -10.0:
				return "central_america"
			return "south_america"
		"europe":
			if lon < 14.0:
				return "western_europe"
			if lon < 55.0:
				return "eastern_europe"
			return "siberia"
		"mideast_africa":
			if lat >= 10.0 and lon >= 33.0:
				return "middle_east"
			if lat >= 8.0 and lon < 33.0:
				return "north_africa"
			if lat < -25.0:
				return "southern_africa"
			if lon < 21.0:
				return "west_africa"
			return "east_africa"
		"asia":
			if lat < -25.0 or (lon >= 128.0 and lat < -12.0):
				return "oceania"
			if lat < 2.0 and lon >= 90.0:
				return "southeast_asia"
			if lon < 88.0 and lat >= 18.0:
				return "central_asia"
			if lon < 90.0:
				return "south_asia"
			return "east_asia"
	return "oceania"


static func strategic_region_name(sr_id: String) -> String:
	return str(STRATEGIC_REGIONS.get(sr_id, {}).get("name", sr_id))


static func culture_name(cid: String) -> String:
	if CULTURE_NAME_FIXES.has(cid):
		return str(CULTURE_NAME_FIXES[cid])
	var meta: Dictionary = get_world_meta()
	return str(meta.get("culture_names", {}).get(cid, cid))


static func religion_name(rid: String) -> String:
	var meta: Dictionary = get_world_meta()
	return str(meta.get("religion_names", {}).get(rid, rid))

const TARIFF_RATES := [0.0, 0.125, 0.25, 0.5]
const TARIFF_NAMES := ["无关税", "12.5%", "25%", "50%"]
const TAX_TIERS := [
	{"id": 0, "short": "极低", "name": "极低税负", "rate": 0.065, "rad_mod": -0.35, "loy_mod": 0.45, "desc": "大幅减免民间税负，迅速积累忠诚派但财税大幅萎缩。"},
	{"id": 1, "short": "偏低", "name": "偏低税负", "rate": 0.095, "rad_mod": -0.15, "loy_mod": 0.20, "desc": "温和轻赋政策，有利提升底层生活水平与市场消费。"},
	{"id": 2, "short": "适中", "name": "正常税负", "rate": 0.130, "rad_mod": 0.00, "loy_mod": 0.00, "desc": "均衡财政收支与民众承受力的标准税率档。"},
	{"id": 3, "short": "偏高", "name": "偏高税负", "rate": 0.165, "rad_mod": 0.25, "loy_mod": -0.10, "desc": "增加国库筹款以支撑工业/军费，但缓慢压低生活水平。"},
	{"id": 4, "short": "极高", "name": "重税压榨", "rate": 0.210, "rad_mod": 0.65, "loy_mod": -0.30, "desc": "战时与危机重税档位：极高税收伴随着激进派剧增风险。"},
]
const TAX_SECTORS := {
	"industry": {"name": "工业", "base": 0.16},
	"agriculture": {"name": "农业", "base": 0.12},
	"extraction": {"name": "矿业", "base": 0.14},
	"maritime": {"name": "商业", "base": 0.13},
	"civic": {"name": "服务业", "base": 0.10},
}

const DECREES := {
	"cut_industry_tax": {"id": "cut_industry_tax", "name": "减免工业税", "auth": 20.0, "category": "财政税收", "icon": "factory", "tax_sector": "industry", "tax_cut": 0.06, "desc": "下调本州工业税率6个百分点：工业税后利润上升，资本家与外商择优来此设厂，产能与就业随之增长。"},
	"cut_agriculture_tax": {"id": "cut_agriculture_tax", "name": "减免农业税", "auth": 18.0, "category": "财政税收", "icon": "farm", "tax_sector": "agriculture", "tax_cut": 0.05, "desc": "下调本州农业税率5个百分点：农场税后利润上升，吸引农业投资垦殖扩张。"},
	"cut_mining_tax": {"id": "cut_mining_tax", "name": "减免矿业税", "auth": 18.0, "category": "财政税收", "icon": "mine", "tax_sector": "extraction", "tax_cut": 0.05, "desc": "下调本州矿业税率5个百分点：矿场税后利润上升，吸引采掘资本投入。"},
	"cut_commerce_tax": {"id": "cut_commerce_tax", "name": "减免商业税", "auth": 18.0, "category": "财政税收", "icon": "market", "tax_sector": "maritime", "tax_cut": 0.05, "desc": "下调本州商业税率5个百分点：航运贸易税后利润上升，吸引商贸资本。"},
	"cut_service_tax": {"id": "cut_service_tax", "name": "减免服务业税", "auth": 16.0, "category": "财政税收", "icon": "book", "tax_sector": "civic", "tax_cut": 0.04, "desc": "下调本州服务业税率4个百分点：市政服务税后利润上升，吸引服务业投资。"},
	"cut_household_tax": {"id": "cut_household_tax", "name": "减免居民税", "auth": 20.0, "category": "财政税收", "icon": "population", "tax_sector": "household", "tax_cut": 0.05, "desc": "下调本州居民税负5个百分点：居民可支配收入上升，生活水平提高、激进缓和、消费需求扩大。"},
	"road_maintenance": {"id": "road_maintenance", "name": "道路养护", "auth": 15.0, "category": "基建治理", "icon": "rail", "weekly_cost": 260.0, "infra": 0.12, "desc": "拨款整修驿道桥梁：降低运输成本、提高本州市场通达，需持续支付维护费。"},
	"greener_grass": {"id": "greener_grass", "name": "移民安置补助", "auth": 20.0, "category": "人口迁徙", "icon": "population", "weekly_cost": 300.0, "mig_cost_cut": 0.5, "desc": "资助移民路费与安置：降低迁入本州的迁移成本，移民依真实生活差距与就业机会自行择居。"},
	"promote_social_mobility": {"id": "promote_social_mobility", "name": "兴学育才", "auth": 20.0, "category": "教育资质", "icon": "book", "weekly_cost": 340.0, "edu_bonus": 0.15, "desc": "拨款兴办义学塾馆：教育接入并入本州就学条件，识字率向各职业就学目标渐进收敛，而非一蹴而就。"},
	"promote_national_values": {"id": "promote_national_values", "name": "弘扬民族价值", "auth": 15.0, "category": "文化统合", "icon": "flag", "weekly_cost": 200.0, "assim": 0.45, "desc": "经由学校教化与行政推行语言同化：本州文化整合速率渐进提升。"},
	"violent_suppression": {"id": "violent_suppression", "name": "武装宵禁镇压", "auth": 20.0, "category": "治安秩序", "icon": "military", "weekly_cost": 320.0, "turmoil_red": 0.50, "desc": "调遣军警弹压地方动荡：激进派增生受抑，但需军费开支并轻微压抑民生。"},
	"emergency_relief": {"id": "emergency_relief", "name": "平粜赈济", "auth": 15.0, "category": "民生救济", "icon": "farm", "weekly_cost": 0.0, "sol_floor": 8.0, "desc": "开仓平粜、按缺口拨款：赈济以国库实付转移支付计入贫民收入，国库不足则只付得起部分，生活水平随实付比例回升。"},
}
const STRAITS := [
	{"id": "sound_dues", "name": "厄勒海峡通行税", "short_name": "厄勒海峡", "node": "baltic", "geo": [12.72, 49.28], "regions": ["STATE_ZEALAND", "STATE_SCANIA"], "base_traffic": 340.0, "rate": 10.5, "default_owner": "DEN", "convention": "《哥本哈根海峡通行税》", "goods": ["grain", "wood", "iron", "coal", "fish"], "bypass_name": "日德兰陆转/北海绕行", "bypass_max_divert": 0.42, "bypass_convoy_extra": 0.24, "edge_a": "north_sea", "edge_b": "baltic", "desc": "控制丹麦西兰—斯堪尼亚水道，向进出波罗的海商船课征历史性《海峡通行税》。"},
	{"id": "turkish_straits", "name": "博斯普鲁斯海峡关税", "short_name": "博斯普鲁斯海峡", "node": "med_mid", "geo": [28.95, 30.85], "regions": ["STATE_EASTERN_THRACE", "STATE_HUDAVENDIGAR"], "base_traffic": 310.0, "rate": 9.8, "default_owner": "TUR", "convention": "《黑海海峡公约》", "goods": ["grain", "coal", "fabric", "silk", "steel"], "bypass_name": "巴尔干/安纳托利亚陆转", "bypass_max_divert": 0.22, "bypass_convoy_extra": 0.38, "edge_a": "", "edge_b": "", "desc": "扼守黑海与地中海唯一咽喉（君士坦丁堡），掌控南俄粮道与东方过境海运税。"},
	{"id": "gibraltar_strait", "name": "直布罗陀海峡要塞税", "short_name": "直布罗陀海峡", "node": "gibraltar", "geo": [-5.52, 24.55], "regions": ["STATE_UPPER_ANDALUSIA__GBR", "STATE_UPPER_ANDALUSIA__SPA"], "base_traffic": 420.0, "rate": 8.5, "default_owner": "GBR", "convention": "《乌得勒支要塞航道》", "goods": ["coal", "steel", "fabric", "wine", "steamers"], "bypass_name": "好望角/大西洋外绕", "bypass_max_divert": 0.36, "bypass_convoy_extra": 0.36, "edge_a": "gibraltar", "edge_b": "med_mid", "desc": "掌控大西洋入地中海的西门户水道，显著增厚海军封锁优势与中转港口规费。"},
	{"id": "malacca_strait", "name": "马六甲海峡航税", "short_name": "马六甲海峡", "node": "malacca", "geo": [100.30, -9.60], "regions": ["STATE_MALAYA__GBR", "STATE_MALAYA__JOH", "STATE_ACEH__ACE"], "base_traffic": 390.0, "rate": 9.2, "default_owner": "GBR", "convention": "《海峡殖民地航税制》", "goods": ["tea", "silk", "opium", "rubber", "fabric"], "bypass_name": "巽他海峡/爪哇外海绕行", "bypass_max_divert": 0.56, "bypass_convoy_extra": 0.28, "edge_a": "malacca", "edge_b": "singapore", "desc": "控制印度洋与南中国海黄金水道（马六甲—新加坡），商船常态优先直航海峡；若强征重税则将大量分流绕行巽他海峡与爪哇外海。"},
	{"id": "bab_el_mandeb", "name": "曼德海峡-亚丁航税", "short_name": "曼德海峡", "node": "aden", "geo": [43.35, -0.05], "regions": ["STATE_YEMEN__LAH", "STATE_ERITREA__djibouti__AWS"], "base_traffic": 260.0, "rate": 8.0, "suez_boost": 2.4, "default_owner": "LAH", "convention": "《红海—亚丁航道规程》", "goods": ["coffee", "tea", "silk", "coal", "oil"], "bypass_name": "好望角远洋绕行", "bypass_max_divert": 0.60, "bypass_convoy_extra": 0.42, "edge_a": "suez", "edge_b": "aden", "desc": "扼控红海入印度洋喉舌（亚丁—吉布提），苏伊士运河通航后航税收入翻倍飙升；重税下部分远洋船队可改绕好望角。"},
	{"id": "hormuz_strait", "name": "霍尔木兹海峡航税", "short_name": "霍尔木兹海峡", "node": "persian_gulf", "geo": [56.35, 14.35], "regions": ["STATE_FARS", "STATE_ABU_DHABI__ABU"], "base_traffic": 220.0, "rate": 7.8, "default_owner": "PER", "convention": "《波斯湾通商航规》", "goods": ["oil", "silk", "sugar", "fabric", "porcelain"], "bypass_name": "阿拉伯海沿岸转运", "bypass_max_divert": 0.20, "bypass_convoy_extra": 0.34, "edge_a": "", "edge_b": "", "desc": "扼守波斯湾出海咽喉，近代中东香料珍珠与后期石油海运的核心枢纽。"},
]
const STRAIT_ROUTING_MODES := {
	"auto": {"id": "auto", "name": "智能权衡避税", "short": "智能避税", "desc": "低税/标准税优先直航海峡以节省商船运力；遇重税海峡自动将部分远洋货轮分流至外海替代航线，降低资金外流同时保留海峡核心通行。"},
	"direct": {"id": "direct", "name": "优先直航海峡", "short": "优先直航", "desc": "除军事封锁外全部商船直接穿越海峡：运力消耗最低、航程最短，但遇高税海峡须承担全额过境海峡税。"},
	"avoid_heavy": {"id": "avoid_heavy", "name": "绕行重税海峡", "short": "绕行重税", "desc": "对征收重税的外国海峡最大限度改走外海替代航线（如巽他海峡/好望角）：大幅削减海峡税流失，但需付出更高商船运力成本；常税海峡仍保持直航。"},
}
const STRAIT_POLICY_ORDER := ["free_passage", "standard_toll", "heavy_toll", "military_closure"]
const STRAIT_POLICIES := {
	"free_passage": {
		"id": "free_passage",
		"name": "自由开放通行",
		"toll_mult": 0.25,
		"traffic_mult": 1.25,
		"divert_factor": 0.0,
		"merchant_rule": "各国商船免征高额过境重税，仅收少量灯塔引航规费（税率 ×0.25 · 运量 ×1.25 · 几乎无绕行）。",
		"warship_rule": "和平时期他国军舰可事先照会后通过海峡。",
		"wartime_rule": "仅对明确宣战交战国封闭水道，中立贸易航运保持畅通。",
		"diplomacy_note": "利于缓和周边列强摩擦并做大海峡转口货运吞吐。"
	},
	"standard_toll": {
		"id": "standard_toll",
		"name": "标准航税征管",
		"toll_mult": 1.00,
		"traffic_mult": 1.00,
		"divert_factor": 0.14,
		"merchant_rule": "按国际航运公约核定吨位征收标准通行税与港口领航费（税率 ×1.00 · 约 90%+ 商船直航海峡）。",
		"warship_rule": "外国主力军舰通行需沿岸要塞放行许可。",
		"wartime_rule": "敌国及其战时禁运物资禁止通行，中立商船须接受临检。",
		"diplomacy_note": "平衡关税收益与国际海运秩序的常规管制体制。"
	},
	"heavy_toll": {
		"id": "heavy_toll",
		"name": "重税卡口盘剥",
		"toll_mult": 1.65,
		"traffic_mult": 0.92,
		"divert_factor": 1.00,
		"merchant_rule": "加征惩罚性过境重税（税率 ×1.65），促使大量远洋商船改走巽他/好望角等替代航线分流避税，但核心短途仍须经海峡。",
		"warship_rule": "严格限制外籍军舰驶入，过境须提前缴纳押金并逐艘登记。",
		"wartime_rule": "视情况截留交战方及可疑转运货轮，港口海关全面戒严。",
		"diplomacy_note": "重税虽抬高单船税率，但外海替代航线会分走大量客货流，无法无休止盘剥。"
	},
	"military_closure": {
		"id": "military_closure",
		"name": "要塞封锁禁航",
		"toll_mult": 0.00,
		"traffic_mult": 0.15,
		"divert_factor": 1.00,
		"merchant_rule": "仅准本国及属国补给船只通过，他国商船全部被迫改走外海替代航线（过境税停收）。",
		"warship_rule": "沿岸炮台与封锁舰队严密封锁航道，禁止任何非友军战舰闯入。",
		"wartime_rule": "全面战时封锁状态：切断敌对阵营海上补给与物资过境通道。",
		"diplomacy_note": "以牺牲和平航税收入为代价换取咽喉要道的绝对军事控制。"
	},
}
const CANALS := [
	{"id": "suez_canal", "decision": "build_suez", "name": "苏伊士运河", "base_toll": 2500.0, "scale_cap": 1.8, "endpoints": ["STATE_LOWER_EGYPT", "STATE_SINAI"], "split_by_parent": false},
	{"id": "panama_canal", "decision": "build_panama", "name": "巴拿马运河", "base_toll": 3000.0, "scale_cap": 1.8, "endpoints": ["STATE_PANAMA", "STATE_PANAMA"], "split_by_parent": true},
	{"id": "kiel_canal", "decision": "build_kiel_canal", "name": "基尔运河", "base_toll": 1800.0, "scale_cap": 1.6, "endpoints": ["STATE_SCHLESWIG_HOLSTEIN__SCH", "STATE_SCHLESWIG_HOLSTEIN__HOL"], "split_by_parent": false},
]
const DIPLO_PACTS := {
	"trade_pact": {"id": "trade_pact", "name": "互惠商约", "auth": 0.0, "inf": 15.0, "min_rel": -10, "desc": "互减关税壁垒并提升商船配额与外交杠杆。"},
	"investment_rights": {"id": "investment_rights", "name": "跨境投资协定", "auth": 0.0, "inf": 20.0, "min_rel": 0, "desc": "允许资本家赴对方核心州兴建矿山工厂并汇回红利。"},
	"treaty_port": {"id": "treaty_port", "name": "条约口岸", "auth": 0.0, "inf": 25.0, "min_rel": -100, "desc": "开辟通商专港绕过闭关关税，提升威望+4与贸易优势。"},
	"defensive_pact": {"id": "defensive_pact", "name": "防御同盟协定", "auth": 0.0, "inf": 20.0, "min_rel": 10, "desc": "遭他国发动外交博弈或入侵时共同协防，投射额外防御联军战力。"},
	"alliance": {"id": "alliance", "name": "全面军事同盟", "auth": 0.0, "inf": 30.0, "min_rel": 30, "desc": "签署攻守同盟：自动参战并提供前线陆海联军主力支援（威望+2）。"},
	"guarantee_independence": {"id": "guarantee_independence", "name": "独立主权保障", "auth": 0.0, "inf": 15.0, "min_rel": -10, "desc": "承诺庇护对方独立主权：大幅提升关系与外交杠杆（威望+1）。"},
	"bankroll": {"id": "bankroll", "name": "财政资助条约", "auth": 0.0, "inf": 10.0, "min_rel": -40, "desc": "每周划拨国库专款资助对方：每周提升双边关系、杠杆并累积外债人情。"},
	"embargo": {"id": "embargo", "name": "全面贸易禁运", "auth": 0.0, "inf": 10.0, "min_rel": -100, "desc": "切断一切官方与民间通商往来（关系恶化，解除一切经济互惠协定）。"},
}
const REGION_NAMES := {"americas":"美洲", "europe":"欧洲", "africa":"非洲", "asia":"亚洲", "oceania":"大洋洲"}

const RESOURCE_AFFINITY_BONUS := 0.25
const RESOURCE_BUILDING_AFFINITY := {
	"白银": ["silver_mine", "lead_mine", "tools", "financial_district", "trade_center"],
	"黄金": ["gold_fields", "gold_mine", "financial_district", "trade_center", "urban_center"],
	"棉花": ["cotton", "sugar_plantation", "coffee_plantation", "tobacco_plantation", "dye_plantation", "opium_plantation", "banana_plantation"],
	"煤炭": ["coal", "steel", "tools", "glassworks", "porcelain_kiln", "engines", "chemical_plant", "explosives_factory", "synthetics_plant", "power_plant", "oil_well", "skyscraper"],
	"石油": ["oil_well", "chemical_plant", "power_plant", "auto_factory"],
	"橡胶": ["rubber_plantation", "electrics_factory", "auto_factory"],
	"港口": ["port", "fishing", "whaling", "shipyard", "steamer_shipyard", "trade_center", "naval_base", "monument_canal", "financial_district"],
	"木材": ["logging", "furniture_workshop", "paper_mill", "rubber_plantation", "urban_center"],
	"铁矿": ["iron", "copper", "gold_mine", "gold_fields", "silver_mine", "steel", "arms", "ammunition_factory", "artillery_factory", "lead_mine", "sulfur_mine", "chemical_plant", "explosives_factory", "rail", "auto_factory", "electrics_factory"],
	"谷物": ["farm", "rice_farm", "maize_farm", "millet_farm", "rye_farm", "ranch", "orchard", "vineyard", "distillery", "food_industries", "opium_plantation", "manor_house"],
	"丝绸": ["silk_plantation", "tea_plantation", "porcelain_kiln", "textile", "synthetics_plant", "arts_academy"],
}


static func has_resource_affinity(resource_name: String, building_id: String) -> bool:
	var list: Array = RESOURCE_BUILDING_AFFINITY.get(resource_name, [])
	return building_id in list


const WORLD_PATH := "res://assets/data/world.json"
static var _world_full: Dictionary = {}
static var _world_meta: Dictionary = {}


static func get_world_full() -> Dictionary:
	if _world_full.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(WORLD_PATH))
		if parsed is Dictionary:
			_world_full = parsed
			_build_world_meta(parsed)
	return _world_full


static func release_full_world_polygons() -> void:
	_world_full = {}


static func get_world_meta() -> Dictionary:
	if _world_meta.is_empty():
		get_world_full()
	return _world_meta


static func _build_world_meta(parsed: Dictionary) -> void:
	var lite_regions: Array = []
	for region in parsed.get("regions", []):
		lite_regions.append({
			"id": region.id,
			"owner": region.owner,
			"name": region.name,
			"base_name": str(region.get("base_name", region.name)),
			"geo_area": float(region.get("geo_area", 0.0)),
			"parent_state": str(region.get("parent_state", region.id)),
			"population": region.population,
			"resource": region.resource,
			"terrain": region.terrain,
			"center": region.center,
			"neighbors": region.get("neighbors", []),
			"coastal": bool(region.get("coastal", false)),
			"malaria": int(region.get("malaria", 0)),
			"continent": str(region.get("continent", "")),
			"incorporated": bool(region.get("incorporated", true)),
			"arable_land": int(region.get("arable_land", 25)),
			"grain_crop": str(region.get("grain_crop", "farm")),
			"resources": region.get("resources", {}),
			"claims": region.get("claims", []),
			"starting_buildings": region.get("starting_buildings", {}),
			"cultures": region.get("cultures", []),
			"religions": region.get("religions", []),
			"slave_share": float(region.get("slave_share", 0.0)),
			"strata_seed": region.get("strata_seed", {}),
		})
	var top_meta: Dictionary = parsed.get("meta", {})
	_world_meta = {
		"countries": parsed.get("countries", {}),
		"regions": lite_regions,
		"culture_names": top_meta.get("culture_names", {}),
		"religion_names": top_meta.get("religion_names", {}),
	}


const POP_NEEDS_BUNDLES := {
	"basic_food": {
		"name": "基本口粮",
		"min_sol": 1.0,
		"goods": {"grain": 0.46, "fish": 0.14, "fruit": 0.11, "livestock": 0.13, "groceries": 0.16},
	},
	"simple_goods": {
		"name": "基础衣着采暖",
		"min_sol": 1.0,
		"goods": {"clothes": 0.36, "wood": 0.25, "coal": 0.18, "fabric": 0.11, "furniture": 0.10},
	},
	"stimulants": {
		"name": "嗜好饮品与烟酒",
		"min_sol": 4.0,
		"goods": {"liquor": 0.28, "tobacco": 0.24, "tea": 0.20, "coffee": 0.16, "opium": 0.06, "wine": 0.06},
	},
	"comfort": {
		"name": "日用器皿与文化消费",
		"min_sol": 8.0,
		"goods": {"paper": 0.18, "glass": 0.15, "porcelain": 0.18, "sugar": 0.20, "furniture": 0.15, "coal": 0.14},
	},
	"luxury": {
		"name": "奢侈品与现代耐用",
		"min_sol": 13.0,
		"goods": {"silk": 0.20, "wine": 0.18, "fine_art": 0.12, "porcelain": 0.16, "automobiles": 0.14, "telephones": 0.10, "radios": 0.10},
	},
}


static func sol_needs_profile(sol: float) -> Dictionary:
	var s := clampf(sol, 1.0, 35.0)
	# Total household physical basket volume grows nonlinearly with standard of living
	var scale_v := 0.72 + pow(s / 10.0, 1.18) * 0.58
	var w_food := scale_v * lerpf(0.62, 0.22, clampf((s - 3.0) / 22.0, 0.0, 1.0))
	var w_simple := scale_v * lerpf(0.34, 0.24, clampf((s - 3.0) / 22.0, 0.0, 1.0))
	var w_stim := scale_v * clampf((s - 3.5) / 14.0, 0.02, 0.20)
	var w_comf := scale_v * clampf((s - 7.5) / 15.0, 0.0, 0.26)
	var w_lux := scale_v * clampf((s - 12.5) / 16.0, 0.0, 0.34)
	var bundle_w := {
		"basic_food": w_food,
		"simple_goods": w_simple,
		"stimulants": w_stim,
		"comfort": w_comf,
		"luxury": w_lux,
	}
	var basket := {}
	for bkey in bundle_w:
		var bw := float(bundle_w[bkey])
		if bw <= 0.0001:
			continue
		var gmap: Dictionary = POP_NEEDS_BUNDLES[bkey]["goods"]
		for gk in gmap:
			basket[gk] = float(basket.get(gk, 0.0)) + bw * float(gmap[gk])
	return {
		"basket": basket,
		"bundles": bundle_w,
		"scale": scale_v,
	}


# ── 公务员 / 军队五档薪饷（Victoria 3 财政工资阶梯）────────────────────────
const WAGE_TIERS := [
	{"id": 0, "short": "极低", "name": "紧缩微薪", "mult": 0.65, "bur_mod": -0.12, "auth_mod": -0.08, "pres_mod": -0.06, "mil_pow": -0.10, "morale_rec": -0.15, "manpower_rec": -0.12, "ig_app": -2},
	{"id": 1, "short": "偏低", "name": "节流薄俸", "mult": 0.82, "bur_mod": -0.06, "auth_mod": -0.04, "pres_mod": -0.03, "mil_pow": -0.05, "morale_rec": -0.08, "manpower_rec": -0.06, "ig_app": -1},
	{"id": 2, "short": "适中", "name": "标准俸禄", "mult": 1.00, "bur_mod": 0.00, "auth_mod": 0.00, "pres_mod": 0.00, "mil_pow": 0.00, "morale_rec": 0.00, "manpower_rec": 0.00, "ig_app": 0},
	{"id": 3, "short": "偏高", "name": "优厚薪俸", "mult": 1.20, "bur_mod": 0.06, "auth_mod": 0.05, "pres_mod": 0.04, "mil_pow": 0.06, "morale_rec": 0.10, "manpower_rec": 0.08, "ig_app": 1},
	{"id": 4, "short": "极高", "name": "重赏优禄", "mult": 1.40, "bur_mod": 0.12, "auth_mod": 0.10, "pres_mod": 0.08, "mil_pow": 0.12, "morale_rec": 0.20, "manpower_rec": 0.15, "ig_app": 2},
]


# ── 州级地理特质（State Traits）──────────────────────────────────────────────
const STATE_TRAITS := {
	"ruhr_coalfields": {"id": "ruhr_coalfields", "name": "鲁尔超级煤铁带", "icon": "mine", "positive": true, "mods": {"mining_tp": 0.20, "steel_tp": 0.12, "infra": 10.0}, "desc": "得天独厚的深厚烟煤与焦炭煤层：采矿吞吐+20%、钢铁+12%、基建+10。"},
	"silesian_minerals": {"id": "silesian_minerals", "name": "矿冶富集带", "icon": "mine", "positive": true, "mods": {"mining_tp": 0.15, "industrial_tp": 0.08}, "desc": "伴生煤铁与有色金属矿床：采矿吞吐+15%、重工制造业+8%。"},
	"lancashire_mills": {"id": "lancashire_mills", "name": "纺织水汽走廊", "icon": "factory", "positive": true, "mods": {"industrial_tp": 0.15, "infra": 8.0}, "desc": "湿润气候、水力与煤炭通道汇聚的工业带：工业吞吐+15%、基建+8。"},
	"natural_harbor": {"id": "natural_harbor", "name": "天然深水良港", "icon": "ship", "positive": true, "mods": {"maritime_tp": 0.15, "infra": 12.0, "mapi": 0.03}, "desc": "天然掩蔽深水港湾：港口/船厂/渔业+15%、基建+12、通达+3%。"},
	"major_river": {"id": "major_river", "name": "黄金通航水系", "icon": "ship", "positive": true, "mods": {"infra": 18.0, "mapi": 0.05, "agri_tp": 0.08}, "desc": "大河航道贯通腹地：基建+18、市场通达+5%、农牧+8%。"},
	"black_soil": {"id": "black_soil", "name": "黑土沃野", "icon": "wheat", "positive": true, "mods": {"agri_tp": 0.20}, "desc": "世界顶级腐殖黑钙土带：农林牧产出吞吐+20%。"},
	"loess_alluvial": {"id": "loess_alluvial", "name": "冲积沃土", "icon": "wheat", "positive": true, "mods": {"agri_tp": 0.14, "infra": 6.0}, "desc": "肥沃河谷冲积平原：农林牧产出吞吐+14%、基建+6。"},
	"iron_ore_belt": {"id": "iron_ore_belt", "name": "富铁矿带", "icon": "mine", "positive": true, "mods": {"mining_tp": 0.18}, "desc": "高品位磁铁/赤铁矿区：采矿产出吞吐+18%。"},
	"gold_vein": {"id": "gold_vein", "name": "富集贵金属脉", "icon": "coin", "positive": true, "mods": {"mining_tp": 0.15}, "desc": "原生砂金与银铅伴生矿带：矿业吞吐+15%。"},
	"cotton_belt": {"id": "cotton_belt", "name": "温暖棉糖带", "icon": "wheat", "positive": true, "mods": {"agri_tp": 0.15}, "desc": "亚热带丰水冲积带：经济作物与农业产出+15%。"},
	"alpine_barrier": {"id": "alpine_barrier", "name": "高山峻岭", "icon": "warning", "positive": false, "mods": {"build_eff": -0.12, "infra": -6.0, "def_mod": 0.12}, "desc": "险峻山地阻滞筑路与基建：建造效率-12%、基建-6，但野战防御+12%。"},
	"arctic_frost": {"id": "arctic_frost", "name": "极地严寒冻土", "icon": "warning", "positive": false, "mods": {"build_eff": -0.15, "agri_tp": -0.15}, "desc": "长冬冻土增加施工与农垦成本：建造效率-15%、农业吞吐-15%。"},
	"tropical_jungle": {"id": "tropical_jungle", "name": "热带雨林瘴气", "icon": "warning", "positive": false, "mods": {"build_eff": -0.12, "agri_tp": 0.10}, "desc": "高温高湿密林阻滞工程（建造-12%），但适宜热带作物（+10%）。"},
	"arid_desert": {"id": "arid_desert", "name": "荒漠戈壁", "icon": "warning", "positive": false, "mods": {"build_eff": -0.10, "agri_tp": -0.15, "infra": -5.0}, "desc": "干旱风沙削弱农业（-15%）、基建（-5）与工程施工（-10%）。"},
	"volcanic_soil": {"id": "volcanic_soil", "name": "火山肥沃土", "icon": "wheat", "positive": true, "mods": {"agri_tp": 0.15, "build_eff": -0.04}, "desc": "火山灰滋养的高产沃土：农作种植园产出+15%（轻微地质施工成本-4%）。"},
}

const STATE_TRAIT_MAP := {
	"STATE_RUHR": ["ruhr_coalfields", "major_river"],
	"STATE_NORTH_RHINE": ["ruhr_coalfields", "major_river"],
	"STATE_RHINELAND": ["major_river", "iron_ore_belt"],
	"STATE_UPPER_SILESIA": ["silesian_minerals"],
	"STATE_LOWER_SILESIA": ["silesian_minerals"],
	"STATE_ALSACE_LORRAINE": ["iron_ore_belt", "major_river"],
	"STATE_YORKSHIRE": ["silesian_minerals", "lancashire_mills"],
	"STATE_LANCASHIRE": ["lancashire_mills", "natural_harbor"],
	"STATE_MIDLANDS": ["silesian_minerals"],
	"STATE_HOME_COUNTIES": ["natural_harbor", "major_river"],
	"STATE_NEW_YORK": ["natural_harbor", "major_river"],
	"STATE_PENNSYLVANIA": ["silesian_minerals", "major_river"],
	"STATE_ILLINOIS": ["black_soil", "major_river"],
	"STATE_LOUISIANA": ["major_river", "cotton_belt"],
	"STATE_CALIFORNIA": ["natural_harbor", "gold_vein"],
	"STATE_TEXAS": ["cotton_belt"],
	"STATE_JIANGSU": ["major_river", "loess_alluvial", "natural_harbor"],
	"STATE_SUZHOU": ["major_river", "loess_alluvial"],
	"STATE_GUANGDONG": ["natural_harbor", "major_river"],
	"STATE_SICHUAN": ["loess_alluvial"],
	"STATE_SHANXI": ["silesian_minerals"],
	"STATE_SHANDONG": ["loess_alluvial"],
	"STATE_KANTO": ["natural_harbor", "volcanic_soil"],
	"STATE_KANSAI": ["natural_harbor"],
	"STATE_ILE_DE_FRANCE": ["major_river"],
	"STATE_RHONE": ["major_river"],
	"STATE_LOMBARDY": ["loess_alluvial", "major_river"],
	"STATE_PIEDMONT": ["alpine_barrier", "iron_ore_belt"],
	"STATE_MOSCOW": ["major_river"],
	"STATE_KIEV": ["black_soil", "major_river"],
	"STATE_URAL": ["iron_ore_belt"],
	"STATE_LOWER_EGYPT": ["major_river", "cotton_belt"],
	"STATE_MIDDLE_EGYPT": ["major_river", "loess_alluvial"],
	"STATE_WEST_BENGAL": ["major_river", "loess_alluvial", "natural_harbor"],
	"STATE_EAST_BENGAL": ["major_river", "loess_alluvial"],
	"STATE_BOMBAY": ["natural_harbor"],
	"STATE_BIHAR": ["loess_alluvial", "silesian_minerals"],
	"STATE_MINAS_GERAIS": ["iron_ore_belt", "gold_vein"],
	"STATE_SAO_PAULO": ["volcanic_soil"],
	"STATE_EASTERN_THRACE": ["natural_harbor"],
	"STATE_BOHEMIA": ["silesian_minerals"],
	"STATE_AUSTRIA": ["major_river", "alpine_barrier"],
	"STATE_HOLLAND": ["natural_harbor", "major_river"],
	"STATE_FLANDERS": ["natural_harbor", "lancashire_mills"],
	"STATE_WALLONIA": ["silesian_minerals"],
	"STATE_SVEALAND": ["iron_ore_belt", "natural_harbor"],
	"STATE_MALAYA": ["natural_harbor", "tropical_jungle"],
	"STATE_WEST_JAVA": ["volcanic_soil", "natural_harbor"],
	"STATE_CENTRAL_JAVA": ["volcanic_soil"],
	"STATE_EAST_JAVA": ["volcanic_soil"],
	"STATE_HIMALAYAS": ["alpine_barrier"],
	"STATE_EASTERN_HIMALAYAS": ["alpine_barrier"],
}


static func region_state_traits(rmeta: Dictionary, rid: String = "") -> Array[String]:
	var pstate: String = str(rmeta.get("parent_state", rid))
	var out: Array[String] = []
	if STATE_TRAIT_MAP.has(pstate):
		for tid in STATE_TRAIT_MAP[pstate]:
			if STATE_TRAITS.has(str(tid)):
				out.append(str(tid))
		return out
	if STATE_TRAIT_MAP.has(rid):
		for tid in STATE_TRAIT_MAP[rid]:
			if STATE_TRAITS.has(str(tid)):
				out.append(str(tid))
		return out
	var terr: String = str(rmeta.get("terrain", ""))
	if terr == "山地":
		out.append("alpine_barrier")
	elif terr == "热带雨林":
		out.append("tropical_jungle")
	elif terr == "荒漠":
		out.append("arid_desert")
	elif terr == "冻土":
		out.append("arctic_frost")
	var res: Dictionary = rmeta.get("resources", {})
	if int(res.get("gold", 0)) >= 8 and out.size() < 2:
		out.append("gold_vein")
	elif int(res.get("coal", 0)) >= 40 and int(res.get("iron", 0)) >= 25 and out.size() < 2:
		out.append("silesian_minerals")
	return out


static func region_trait_mods(rmeta: Dictionary, rid: String = "") -> Dictionary:
	var acc := {
		"mining_tp": 0.0, "industrial_tp": 0.0, "agri_tp": 0.0,
		"maritime_tp": 0.0, "steel_tp": 0.0, "infra": 0.0,
		"mapi": 0.0, "build_eff": 0.0, "def_mod": 0.0,
	}
	for tid in region_state_traits(rmeta, rid):
		var mods: Dictionary = STATE_TRAITS.get(tid, {}).get("mods", {})
		for k in mods:
			acc[k] = float(acc.get(k, 0.0)) + float(mods[k])
	return acc


# ── 领袖意识形态（覆盖/重塑利益集团对具体法案的投票立场）──────────────────
const LEADER_IDEOLOGIES := {
	"market_liberal": {"id": "market_liberal", "name": "市场自由派", "desc": "主张自由贸易、自由放任与比例所得税，反对重商主义与农奴制。", "supports": ["free_trade", "investment", "taxation", "migration"], "opposes": ["isolationism", "mercantilism", "serfdom", "traditionalism"], "min_year": 1836, "tech": "", "igs": ["工业家", "小市民", "知识分子"]},
	"abolitionist": {"id": "abolitionist", "name": "废奴主义者", "desc": "坚决推动废除奴隶制与公民平权。", "supports": ["abolition", "citizenship"], "opposes": ["slave_trade", "legacy_slavery"], "min_year": 1836, "tech": "", "igs": ["知识分子", "工会", "虔信者", "乡村民众"]},
	"radical": {"id": "radical", "name": "激进共和派", "desc": "要求议会共和、普选权、新闻自由与世俗学校。", "supports": ["governance", "suffrage", "censorship", "schools"], "opposes": ["monarchy", "autocracy", "state_censorship"], "min_year": 1836, "tech": "", "igs": ["知识分子", "小市民", "工会"]},
	"reformer": {"id": "reformer", "name": "温和改革派", "desc": "支持教育、医疗、济贫与文官考任改革，反对极端僵化旧制。", "supports": ["schools", "health", "poor_laws", "civil_service", "elected_bureaucrats", "homestead_act", "freedom_of_conscience"], "opposes": ["serfdom", "no_schools"], "min_year": 1836, "tech": "", "igs": ["小市民", "知识分子", "工业家", "虔信者"]},
	"traditionalist": {"id": "traditionalist", "name": "正统保守派", "desc": "捍卫君主正统、国教、书报审查与世袭文官。", "supports": ["monarchy", "state_religion", "state_censorship", "hereditary_bureaucrats"], "opposes": ["council_republic", "church", "elected_bureaucrats", "rights_of_women", "suffrage"], "min_year": 1836, "tech": "", "igs": ["地主", "虔信者"]},
	"jingoist": {"id": "jingoist", "name": "尚武扩张派", "desc": "支持职业常备军、海外拓殖与军事化宪兵。", "supports": ["army", "colonization", "militarized_police"], "opposes": ["national_militia", "no_colonial_affairs"], "min_year": 1836, "tech": "", "igs": ["武装力量", "小市民", "地主"]},
	"pacifist": {"id": "pacifist", "name": "和平主义者", "desc": "倾向国民民兵制、停止殖民扩张与自由通商。", "supports": ["national_militia", "no_colonial_affairs", "free_trade"], "opposes": ["army", "colonial_exploitation"], "min_year": 1836, "tech": "", "igs": ["乡村民众", "知识分子", "虔信者"]},
	"protectionist": {"id": "protectionist", "name": "贸易保护派", "desc": "强调保护性关税壁垒与国家干预扶持本土工业。", "supports": ["protectionism", "interventionism", "mercantilism"], "opposes": ["free_trade", "investment"], "min_year": 1836, "tech": "", "igs": ["小市民", "工业家", "地主", "工会"]},
	"social_democrat": {"id": "social_democrat", "name": "社会民主派", "desc": "倡导劳工保护、养老金、累进税制与普选宪政。", "supports": ["labor", "welfare", "graduated_taxation", "suffrage", "health"], "opposes": ["no_workers_protections", "no_welfare", "consumption_based_taxation"], "min_year": 1848, "tech": "labor_movement", "igs": ["工会", "知识分子", "乡村民众"]},
	"vanguardist": {"id": "vanguardist", "name": "革命先锋派", "desc": "力主建立苏维埃工农议会制与全面社会福利再分配。", "supports": ["council_republic", "labor", "welfare", "graduated_taxation", "church"], "opposes": ["monarchy", "investment", "free_trade"], "min_year": 1860, "tech": "socialism", "igs": ["工会", "知识分子"]},
	"feminist": {"id": "feminist", "name": "女权平权派", "desc": "推动妇女参政就业、普选权与国民义务教育。", "supports": ["rights_of_women", "suffrage", "schools"], "opposes": ["legal_guardianship"], "min_year": 1855, "tech": "human_rights", "igs": ["知识分子", "工会", "小市民"]},
	"authoritarian": {"id": "authoritarian", "name": "威权强人派", "desc": "偏好行政独裁、治安镇压、舆论管制与国家引导投资。", "supports": ["autocracy", "militarized_police", "state_censorship", "interventionism"], "opposes": ["suffrage", "censorship"], "min_year": 1836, "tech": "", "igs": ["武装力量", "地主", "小市民"]},
}


# ── 政党原型（Victoria 3 选举政党聚类）────────────────────────────────────────
const PARTY_ARCHETYPES := {
	"conservative": {"id": "conservative", "name": "保守党", "color": "5a7da8", "icon": "crown", "core_igs": ["地主", "虔信者"], "ideologies": ["traditionalist", "authoritarian", "protectionist"], "desc": "维护传统秩序、产权、关税保护与王室/宗教威望的右翼联合政党。"},
	"liberal": {"id": "liberal", "name": "自由党", "color": "d6a84c", "icon": "market", "core_igs": ["工业家", "知识分子"], "ideologies": ["market_liberal", "reformer", "abolitionist"], "desc": "高举自由贸易、市场放任、民权与渐进立宪旗帜的中右/自由派政党。"},
	"agrarian": {"id": "agrarian", "name": "农政党", "color": "7ea864", "icon": "wheat", "core_igs": ["乡村民众"], "ideologies": ["pacifist", "reformer"], "desc": "代表自耕农与乡土生计诉求，主张土地均田与轻税守土。"},
	"social_democratic": {"id": "social_democratic", "name": "社会民主党", "color": "c8524a", "icon": "hammer", "core_igs": ["工会"], "ideologies": ["social_democrat", "vanguardist", "feminist"], "desc": "劳工阶层与社会改革派联盟，推动劳动保护、养老保障与累进税制。"},
	"radical": {"id": "radical", "name": "激进共和党", "color": "d47a42", "icon": "congress", "core_igs": ["知识分子", "小市民"], "ideologies": ["radical", "abolitionist"], "desc": "主张彻底普选、议会主权、出版自由与国民教育的中左派政党。"},
	"patriotic": {"id": "patriotic", "name": "国家自由阵线", "color": "8b729c", "icon": "sword", "core_igs": ["武装力量", "小市民"], "ideologies": ["jingoist", "authoritarian"], "desc": "强调国防强军、殖民拓展与国家集权秩序的民族强硬派阵营。"},
}


# ── 国家主流文化与官方国教（Victoria 3 1836 历史基线 + 首都人口自动回退）──────
const COUNTRY_PRIMARY_CULTURES := {
	"USA": ["yankee", "dixie"],
	"GBR": ["british", "scottish"],
	"FRA": ["french"],
	"PRU": ["north_german"],
	"AUS": ["south_german"],
	"RUS": ["russian"],
	"CHI": ["manchu", "han"],
	"JAP": ["japanese"],
	"TUR": ["turkish"],
	"SPA": ["spanish", "catalan"],
	"BRZ": ["brazilian"],
	"MEX": ["mexican"],
	"NET": ["dutch"],
	"BEL": ["flemish", "wallonian"],
	"SWE": ["swedish"],
	"DEN": ["danish"],
	"GRE": ["greek"],
	"PER": ["persian"],
	"EGY": ["misri"],
	"BIC": ["british"],
	"DEI": ["dutch"],
	"HBC": ["anglo_canadian", "british"],
	"BAV": ["south_german"],
	"HAN": ["north_german"],
	"SAX": ["north_german"],
	"WUR": ["south_german"],
	"BAD": ["south_german"],
	"SWI": ["alemannic", "francoprovencal"],
	"SAR": ["north_italian"],
	"SIC": ["south_italian"],
	"PAP": ["north_italian", "south_italian"],
	"POR": ["portuguese"],
	"ARG": ["platinean"],
	"CHL": ["south_andean"],
	"CLM": ["north_andean"],
	"PEU": ["south_andean"],
	"BOL": ["south_andean"],
	"KOR": ["korean"],
	"DAI": ["vietnamese"],
	"SIA": ["thai"],
	"BUR": ["burmese"],
}

const COUNTRY_STATE_RELIGIONS := {
	"USA": "protestant",
	"GBR": "protestant",
	"FRA": "catholic",
	"PRU": "protestant",
	"AUS": "catholic",
	"RUS": "orthodox",
	"CHI": "confucian",
	"JAP": "mahayana",
	"TUR": "sunni",
	"SPA": "catholic",
	"BRZ": "catholic",
	"MEX": "catholic",
	"NET": "protestant",
	"BEL": "catholic",
	"SWE": "protestant",
	"DEN": "protestant",
	"GRE": "orthodox",
	"PER": "shiite",
	"EGY": "sunni",
	"BIC": "protestant",
	"DEI": "protestant",
	"HBC": "protestant",
	"POR": "catholic",
	"KOR": "confucian",
	"DAI": "mahayana",
	"SIA": "theravada",
	"BUR": "theravada",
}

const HERITAGE_NAMES := {
	"european": "欧洲文化传统",
	"east_asian": "东亚文化传统",
	"south_asian": "南亚文化传统",
	"middle_eastern": "中东与北非传统",
	"central_asian": "内亚草原传统",
	"southeast_asian": "东南亚与南岛传统",
	"african": "非洲文化传统",
	"indigenous_american": "美洲原住民传统",
	"oceanic": "大洋洲原住民传统",
}

const RELIGION_FAMILY_NAMES := {
	"christian": "基督教系",
	"islamic": "伊斯兰教系",
	"eastern": "东亚儒佛系",
	"dharmic": "南亚法统系",
	"jewish": "犹太教系",
	"indigenous": "原始泛灵系",
}

const ACCEPTANCE_TIERS := [
	{"tier": 1, "min_score": 0, "id": "violent_hostility", "name": "严厉压迫", "short": "I·严厉压迫", "color": "d44e4a", "wage_mult": 0.50, "pol_mult": 0.10, "rad_mult": 1.85, "qual_mult": 0.45, "max_strata": 0, "job_access": "仅限底层苦力与佃农", "desc": "处于极端压迫之下：薪资-50%、政治力量-90%、极易引发分离主义动乱"},
	{"tier": 2, "min_score": 20, "id": "cultural_erasure", "name": "制度排斥", "short": "II·制度排斥", "color": "e06d44", "wage_mult": 0.65, "pol_mult": 0.25, "rad_mult": 1.50, "qual_mult": 0.65, "max_strata": 0, "job_access": "受限基层岗位，禁入官僚与军官", "desc": "遭受制度性排斥与权利剥夺：薪资-35%、政治力量-75%、激进倾向+50%"},
	{"tier": 3, "min_score": 40, "id": "open_prejudice", "name": "文化疏离", "short": "III·文化疏离", "color": "e6a44e", "wage_mult": 0.78, "pol_mult": 0.50, "rad_mult": 1.25, "qual_mult": 0.82, "max_strata": 1, "job_access": "可任工匠与商贩，高层晋升受阻", "desc": "存在公开社会偏见与晋升壁垒：薪资-22%、政治力量-50%、激进倾向+25%"},
	{"tier": 4, "min_score": 60, "id": "second_class", "name": "二等公民", "short": "IV·二等公民", "color": "dfc07a", "wage_mult": 0.90, "pol_mult": 0.75, "rad_mult": 1.05, "qual_mult": 0.95, "max_strata": 2, "job_access": "开放多数技术岗位，薪资略低", "desc": "受法律基本认可但非核心主流：薪资-10%、政治力量-25%"},
	{"tier": 5, "min_score": 80, "id": "full_acceptance", "name": "完全接纳", "short": "V·完全接纳", "color": "72b88a", "wage_mult": 1.00, "pol_mult": 1.00, "rad_mult": 0.85, "qual_mult": 1.05, "max_strata": 2, "job_access": "完整公民权、参政与最高官职晋升", "desc": "享有完整公民权、选举权与官职晋升通道，薪资与政治力量无折损"},
]


static func culture_language_group(cid: String) -> String:
	if cid in ["yankee", "dixie", "british", "scottish", "australian", "anglo_canadian", "irish", "welsh", "scottish_gaelic", "breton"]:
		return "anglo_celtic"
	if cid in ["north_german", "south_german", "east_german", "alemannic", "dutch", "flemish", "boer", "ashkenazi", "danish", "swedish", "norwegian", "icelandic"]:
		return "germanic_nordic"
	if cid in ["french", "francoprovencal", "occitan", "wallonian", "franco_canadian", "cajun", "spanish", "catalan", "galician", "aragonese", "asturleonese", "portuguese", "north_italian", "south_italian", "corsican", "maltese", "romanian", "sephardic", "brazilian", "paulista", "sulista", "nordestino", "mexican", "central_american", "caribeno", "north_andean", "south_andean", "platinean", "filipino_mestizo"]:
		return "romance"
	if cid in ["russian", "byelorussian", "ukrainian", "polish", "czech", "slovak", "sorb", "croat", "serb", "slovene", "bosniak", "bulgarian", "lithuanian", "latvian", "greek", "albanian", "hungarian", "finnish", "estonian", "karelian", "sami", "mordvin", "mari", "udmurt", "ugrian"]:
		return "slavic_east_euro"
	if cid in ["han", "manchu", "hakka", "min", "yue", "japanese", "ryukyuan", "korean", "vietnamese", "miao", "yi", "zhuang", "yao", "tibetan"]:
		return "sinosphere"
	if cid in ["bengali", "hindustani", "avadhi", "bihari", "bundeli", "chhattisgarhi", "deccani", "gujarati", "kannada", "kashmiri", "malayalam", "marathi", "nepali", "oriya", "pahari", "panjabi", "rajput", "sindi", "sinhala", "tamil", "telegu", "assamese", "manipuri", "gondi", "bageli", "kho", "naga", "lushai"]:
		return "indic"
	if cid in ["turkish", "azerbaijani", "caucasian_turk", "crimean_tatar", "tatar", "bashkir", "chuvash", "kazak", "kirgiz", "turkmen", "uzbek", "uighur", "yakut", "tuvan", "mongol", "buryat", "kalmyk", "evenki", "chukchi"]:
		return "turkic_altaic"
	if cid in ["misri", "mashriqi", "bedouin", "yemenite", "maghrebi", "berber", "tuareg", "bidan", "haratin", "sudanese", "persian", "tajik", "luri", "mazanderani", "kurdish", "baluchi", "pashtun", "pathan", "hazara", "armenian", "georgian", "abkhazian", "chechen", "circassian", "dagestani", "ossetian", "assyrian"]:
		return "mena_iranian"
	if cid in ["javan", "sumatran", "malay", "balinese", "batak", "bornean", "dayak", "moluccan", "moro", "tagalog", "ilocano", "visayan", "lumad", "yuanzhumin", "champa", "thai", "lao", "shan", "burmese", "mon", "karen", "kachin", "khmer", "khmu"]:
		return "southeast_asian"
	if cid in ["aborigine", "maori", "polynesian", "hawaiian", "melanesian", "micronesian", "ainu"]:
		return "oceanic"
	if cid in ["nahua", "mayan", "zapotec", "tarascan", "quechua", "aimara", "guarani", "tupinamba", "amazonian", "amazonic", "patagonian", "muisca", "cariban", "miskito", "cherokee", "muskogean", "siouan", "dakota", "apache", "navajo", "comanche", "pueblo", "oodham", "paiute", "hokan", "salish", "nez_perce", "caddoan", "algonquian", "cree", "athabaskan", "inuit", "metis"]:
		return "amerindian"
	return "african"


static func culture_heritage(cid: String) -> String:
	var lg: String = culture_language_group(cid)
	match lg:
		"anglo_celtic", "germanic_nordic", "romance", "slavic_east_euro":
			return "european"
		"sinosphere":
			return "east_asian"
		"indic":
			return "south_asian"
		"turkic_altaic":
			if cid in ["turkish", "azerbaijani", "caucasian_turk"]:
				return "middle_eastern"
			return "central_asian"
		"mena_iranian":
			if cid in ["armenian", "georgian", "abkhazian", "ossetian"]:
				return "european"
			return "middle_eastern"
		"southeast_asian":
			return "southeast_asian"
		"oceanic":
			return "oceanic"
		"amerindian":
			return "indigenous_american"
		_:
			return "african"


static func religion_family(rid: String) -> String:
	if rid in ["protestant", "catholic", "orthodox", "oriental_orthodox"]:
		return "christian"
	if rid in ["sunni", "shiite", "ibadi"]:
		return "islamic"
	if rid in ["confucian", "mahayana", "theravada", "gelugpa"]:
		return "eastern"
	if rid in ["hindu"]:
		return "dharmic"
	if rid in ["jewish"]:
		return "jewish"
	return "indigenous"


# ── 陆海分兵种装备阶梯（Victoria 3 Unit Type Tiers & Re-equipment）────────────
const UNIT_TIERS := {
	"infantry": [
		{"tier": 0, "id": "irregular_infantry", "name": "旧式散兵", "short": "I阶·散兵", "tech": "", "off": 15.0, "def": 18.0, "spd": 1.00, "goods": {}},
		{"tier": 1, "id": "line_infantry", "name": "线列步兵", "short": "II阶·线列", "tech": "line_infantry", "off": 18.0, "def": 23.0, "spd": 1.00, "goods": {"arms": 0.10}},
		{"tier": 2, "id": "skirmish_infantry", "name": "散兵线膛步兵", "short": "III阶·线膛", "tech": "rifling", "off": 23.0, "def": 29.0, "spd": 1.05, "goods": {"arms": 0.16, "ammunition": 0.10}},
		{"tier": 3, "id": "trench_infantry", "name": "堑壕连发步兵", "short": "IV阶·堑壕", "tech": "repeaters", "off": 29.0, "def": 37.0, "spd": 1.05, "goods": {"arms": 0.22, "ammunition": 0.18}},
		{"tier": 4, "id": "mechanized_infantry", "name": "机械化步兵", "short": "V阶·机械化", "tech": "machine_guns", "off": 38.0, "def": 46.0, "spd": 1.20, "goods": {"arms": 0.28, "ammunition": 0.26, "oil": 0.12}},
	],
	"artillery": [
		{"tier": 0, "id": "cannon_artillery", "name": "前装滑膛炮", "short": "I阶·滑膛炮", "tech": "", "off": 26.0, "def": 12.0, "spd": 0.85, "goods": {"artillery": 0.10}},
		{"tier": 1, "id": "mobile_artillery", "name": "机动野战炮", "short": "II阶·野战炮", "tech": "general_staff", "off": 32.0, "def": 16.0, "spd": 0.92, "goods": {"artillery": 0.16, "ammunition": 0.08}},
		{"tier": 2, "id": "shrapnel_artillery", "name": "后膛榴霰炮", "short": "III阶·榴霰炮", "tech": "breech_artillery", "off": 40.0, "def": 21.0, "spd": 0.95, "goods": {"artillery": 0.24, "ammunition": 0.18}},
		{"tier": 3, "id": "siege_artillery", "name": "重型攻城炮", "short": "IV阶·重攻炮", "tech": "dynamite", "off": 52.0, "def": 27.0, "spd": 0.90, "goods": {"artillery": 0.32, "ammunition": 0.24, "explosives": 0.14}},
	],
	"cavalry": [
		{"tier": 0, "id": "hussars", "name": "轻骠骑兵", "short": "I阶·骠骑", "tech": "", "off": 18.0, "def": 13.0, "spd": 1.28, "goods": {"arms": 0.06}},
		{"tier": 1, "id": "cuirassiers", "name": "胸甲重骑兵", "short": "II阶·胸甲骑", "tech": "line_infantry", "off": 23.0, "def": 17.0, "spd": 1.25, "goods": {"arms": 0.12}},
		{"tier": 2, "id": "lancers_recon", "name": "近代侦察骑兵", "short": "III阶·侦察骑", "tech": "general_staff", "off": 28.0, "def": 21.0, "spd": 1.38, "goods": {"arms": 0.15, "ammunition": 0.08}},
		{"tier": 3, "id": "light_tanks", "name": "装甲机械侦察", "short": "IV阶·装甲车", "tech": "mobile_armor", "off": 42.0, "def": 34.0, "spd": 1.55, "goods": {"artillery": 0.20, "oil": 0.20, "engines": 0.12}},
	],
	"frigates": [
		{"tier": 0, "id": "sail_frigates", "name": "风帆护卫舰", "short": "I阶·风帆护卫", "tech": "", "off": 14.0, "def": 14.0, "raid": 1.0, "goods": {"ships": 0.12}},
		{"tier": 1, "id": "screw_frigates", "name": "蒸汽巡洋护卫舰", "short": "II阶·蒸汽巡洋", "tech": "steam_navy", "off": 19.0, "def": 19.0, "raid": 1.4, "goods": {"steamers": 0.18, "coal": 0.10}},
		{"tier": 2, "id": "destroyers", "name": "近代驱逐巡洋舰", "short": "III阶·驱逐舰", "tech": "dreadnoughts", "off": 27.0, "def": 27.0, "raid": 1.9, "goods": {"steamers": 0.26, "artillery": 0.12, "oil": 0.12}},
	],
	"ironclads": [
		{"tier": 0, "id": "man_o_war", "name": "风帆战列舰", "short": "I阶·风帆战列", "tech": "", "off": 26.0, "def": 25.0, "raid": 1.1, "goods": {"ships": 0.22, "artillery": 0.08}},
		{"tier": 1, "id": "monitors_ironclads", "name": "铁甲主力舰", "short": "II阶·铁甲舰", "tech": "ironclad", "off": 36.0, "def": 34.0, "raid": 1.5, "goods": {"steamers": 0.30, "artillery": 0.16, "coal": 0.14}},
		{"tier": 2, "id": "dreadnought_battleships", "name": "无畏级战列舰", "short": "III阶·无畏舰", "tech": "dreadnoughts", "off": 50.0, "def": 48.0, "raid": 2.1, "goods": {"steamers": 0.42, "artillery": 0.26, "ammunition": 0.20, "oil": 0.18}},
	],
}

# ── 势力集团核心信条 I → III 级晋升表（Power Bloc Principle Tiers）──────────────
const BLOC_PRINCIPLE_TIERS := {
	"market_unification": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：集团内关税壁垒减半，世界贸易优势+14，商船运力+15%"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：统一货币结算清算，贸易优势+22，商船运力+24%，市场通达+3%"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：零壁垒共同市场，贸易优势+32，商船运力+35%，市场通达+6%"},
	],
	"foreign_investment": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：可在集团成员及签约国直接兴建工矿，每周回收海外股息"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：跨国控股产权保护，海外直接投资股息+25%，投资池回流+8%"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：跨国垄断财团网，海外股息+50%，投资池回流+15%，建造效率+5%"},
	],
	"colonial_offices": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：殖民推进速度+35%，热带种植园产出+8%"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：总督特许拓殖专署，殖民速度+55%，种植园产出+13%"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：全球拓殖帝国网络，殖民速度+80%，种植园产出+18%，属国独立欲-8"},
	],
	"defensive_cooperation": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：集团成员陆海军动员速度与战力+10%"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：联合总参谋部协同，陆海军战力+16%，前线士气恢复+12%"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：最高统帅一体化，陆海军战力+22%，前线伤亡损耗-12%"},
	],
	"creative_legislature": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：所有立法基础通过率+12%，煽动者游说效果增强"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：跨国宪政协调院，立法基础通过率+19%，内阁合法性+5"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：最高法典模范同盟，立法基础通过率+26%，内阁合法性+10，权威+10"},
	],
	"exploitation_of_members": [
		{"level": 1, "inf_cost": 15.0, "min_coh": 40.0, "mult": 1.00, "desc": "I级：附庸国与集团成员国库上贡+30%，宗主权威+12"},
		{"level": 2, "inf_cost": 20.0, "min_coh": 55.0, "mult": 1.55, "desc": "II级：贡赋与资源统购，属国与成员上贡+48%，宗主权威+20"},
		{"level": 3, "inf_cost": 30.0, "min_coh": 70.0, "mult": 2.20, "desc": "III级：帝国岁贡汲取体系，属国与成员上贡+68%，宗主权威+28"},
	],
}

# 1836 年开局史实核心证券交易所（仅存 6 处近代欧陆及北美金融枢纽；新设交易所受严格法规与实体经济条件限制）
const STARTING_STOCK_EXCHANGES := {
	"lse": {
		"id": "lse",
		"name": "伦敦证券交易所",
		"short_name": "伦敦 LSE",
		"region": "STATE_HOME_COUNTIES",
		"origin_country": "GBR",
		"founded_year": 1801,
		"tier": 3,
		"open_foreign": true,
		"liquidity": 1.35,
		"index_base": 1000.0,
		"prestige": 18,
		"desc": "以 Capel Court 为核心的全球铁路债券、远洋航运与殖民特许股汇兑中心。",
	},
	"amsterdam_beurs": {
		"id": "amsterdam_beurs",
		"name": "阿姆斯特丹证券交易所",
		"short_name": "阿姆斯特丹",
		"region": "STATE_HOLLAND",
		"origin_country": "NET",
		"founded_year": 1602,
		"tier": 2,
		"open_foreign": true,
		"liquidity": 1.15,
		"index_base": 1000.0,
		"prestige": 12,
		"desc": "人类首家现代股份与国债交易市场，专精国际债券套利与殖民贸易银团股票。",
	},
	"paris_bourse": {
		"id": "paris_bourse",
		"name": "巴黎布隆尼亚尔交易所",
		"short_name": "巴黎 Bourse",
		"region": "STATE_ILE_DE_FRANCE",
		"origin_country": "FRA",
		"founded_year": 1724,
		"tier": 2,
		"open_foreign": true,
		"liquidity": 1.18,
		"index_base": 1000.0,
		"prestige": 14,
		"desc": "欧洲大陆公债承销与重工业银团枢纽，吸引各国铁路与冶金资本竞价。",
	},
	"nyse": {
		"id": "nyse",
		"name": "纽约证券与交易委员会",
		"short_name": "纽约 NYSE",
		"region": "STATE_NEW_YORK",
		"origin_country": "USA",
		"founded_year": 1792,
		"tier": 2,
		"open_foreign": true,
		"liquidity": 1.12,
		"index_base": 1000.0,
		"prestige": 12,
		"desc": "由《梧桐树协议》确立的华尔街主板市场，承接北美运河、煤炭与早期铁路股募资。",
	},
	"wiener_boerse": {
		"id": "wiener_boerse",
		"name": "维也纳帝国交易所",
		"short_name": "维也纳 Börse",
		"region": "STATE_AUSTRIA",
		"origin_country": "AUS",
		"founded_year": 1771,
		"tier": 2,
		"open_foreign": false,
		"liquidity": 0.95,
		"index_base": 1000.0,
		"prestige": 10,
		"desc": "哈布斯堡帝国公债与中欧特许实业挂牌中心，早期实行本国审慎资本准入管制。",
	},
	"frankfurt_boerse": {
		"id": "frankfurt_boerse",
		"name": "法兰克福美因河交易所",
		"short_name": "法兰克福",
		"region": "STATE_HESSE__FRM",
		"origin_country": "FRM",
		"founded_year": 1585,
		"tier": 1,
		"open_foreign": true,
		"liquidity": 1.00,
		"index_base": 1000.0,
		"prestige": 9,
		"desc": "德意志关税同盟票据清算与邦国铁路公债重镇，受跨邦银团高度关注。",
	},
}

# 1836 年初始挂牌蓝筹上市公司（挂靠史实交易所，其盈利与股价受对应商品供需、战争与汇率冲击驱动）
const STARTING_AI_COMPANIES := {
	"lst_lse_gwr": {
		"ticker": "GWR.L",
		"name": "大西部铁路公司",
		"country": "GBR",
		"exchange": "lse",
		"hq": "STATE_HOME_COUNTIES",
		"sectors": ["rail", "coal", "steel"],
		"goods": ["engines", "coal", "steel"],
		"base_price": 112.0,
		"total_shares": 10000,
		"public_float": 4500,
		"payout_ratio": 0.58,
		"war_beta": 0.12,
		"shortage_beta": 0.85,
		"desc": "伦敦首批干线铁路与煤炭运输联合体，受益于英格兰重工业化。",
	},
	"lst_lse_eic": {
		"ticker": "EIC.L",
		"name": "不列颠东印度与远洋贸易社",
		"country": "GBR",
		"exchange": "lse",
		"hq": "STATE_HOME_COUNTIES",
		"sectors": ["trade_center", "shipyard", "tea_plantation", "opium_plantation"],
		"goods": ["tea", "silk", "opium", "ships"],
		"base_price": 148.0,
		"total_shares": 10000,
		"public_float": 3800,
		"payout_ratio": 0.65,
		"war_beta": -0.18,
		"shortage_beta": 0.70,
		"desc": "垄断远东茶叶、丝绸与大宗航运分红的帝国老牌特许股份巨擘。",
	},
	"lst_lse_armstrong": {
		"ticker": "ARM.L",
		"name": "纽卡斯尔重工与造船银团",
		"country": "GBR",
		"exchange": "lse",
		"hq": "STATE_HOME_COUNTIES",
		"sectors": ["shipyard", "arms", "iron"],
		"goods": ["ships", "arms", "iron"],
		"base_price": 96.0,
		"total_shares": 10000,
		"public_float": 4000,
		"payout_ratio": 0.52,
		"war_beta": 0.42,
		"shortage_beta": 0.75,
		"desc": "承接皇家海军与商船订单的重型机械及军械制造托拉斯。",
	},
	"lst_ams_nhm": {
		"ticker": "NHM.A",
		"name": "尼德兰商业贸易会社",
		"country": "NET",
		"exchange": "amsterdam_beurs",
		"hq": "STATE_HOLLAND",
		"sectors": ["coffee_plantation", "sugar_plantation", "trade_center"],
		"goods": ["coffee", "sugar", "ships"],
		"base_price": 124.0,
		"total_shares": 10000,
		"public_float": 4200,
		"payout_ratio": 0.62,
		"war_beta": -0.20,
		"shortage_beta": 0.65,
		"desc": "继承东印度航线红利的阿姆斯特丹特许种植园与香料精糖联合体。",
	},
	"lst_ams_feyenoord": {
		"ticker": "FYD.A",
		"name": "费耶诺德蒸汽造船厂",
		"country": "NET",
		"exchange": "amsterdam_beurs",
		"hq": "STATE_HOLLAND",
		"sectors": ["shipyard", "textile", "tools"],
		"goods": ["ships", "clothes", "tools"],
		"base_price": 84.0,
		"total_shares": 10000,
		"public_float": 4000,
		"payout_ratio": 0.50,
		"war_beta": 0.25,
		"shortage_beta": 0.75,
		"desc": "鹿特丹-阿姆斯特丹沿海造船与低地精密工坊核心企业。",
	},
	"lst_par_anzin": {
		"ticker": "ANZ.P",
		"name": "昂赞煤矿与施耐德联合工场",
		"country": "FRA",
		"exchange": "paris_bourse",
		"hq": "STATE_ILE_DE_FRANCE",
		"sectors": ["coal", "iron", "arms", "artillery_factory"],
		"goods": ["coal", "iron", "artillery"],
		"base_price": 106.0,
		"total_shares": 10000,
		"public_float": 3600,
		"payout_ratio": 0.55,
		"war_beta": 0.35,
		"shortage_beta": 0.85,
		"desc": "巴黎布尔斯工业板块柱石，主导法国重炮、焦煤与生铁供应。",
	},
	"lst_par_stgobain": {
		"ticker": "SGO.P",
		"name": "圣戈班玻璃与奢侈品工场",
		"country": "FRA",
		"exchange": "paris_bourse",
		"hq": "STATE_ILE_DE_FRANCE",
		"sectors": ["glassworks", "vineyard", "textile"],
		"goods": ["glass", "wine", "clothes"],
		"base_price": 92.0,
		"total_shares": 10000,
		"public_float": 4400,
		"payout_ratio": 0.60,
		"war_beta": -0.22,
		"shortage_beta": 0.65,
		"desc": "皇家特许平板玻璃与波尔多、香槟名庄分销股份集团。",
	},
	"lst_nys_mohawk": {
		"ticker": "NYC.N",
		"name": "莫霍克—哈德逊铁路与运输局",
		"country": "USA",
		"exchange": "nyse",
		"hq": "STATE_NEW_YORK",
		"sectors": ["rail", "tools", "iron"],
		"goods": ["iron", "tools", "wood"],
		"base_price": 88.0,
		"total_shares": 10000,
		"public_float": 5000,
		"payout_ratio": 0.48,
		"war_beta": 0.08,
		"shortage_beta": 0.78,
		"desc": "连接伊利运河与奥尔巴尼的首条美东客货干线，华尔街投机最活跃铁路股。",
	},
	"lst_nys_lowell": {
		"ticker": "LWL.N",
		"name": "新英格兰洛厄尔水力纺织联社",
		"country": "USA",
		"exchange": "nyse",
		"hq": "STATE_NEW_YORK",
		"sectors": ["textile", "cotton", "furniture_workshop"],
		"goods": ["clothes", "fabric", "furniture"],
		"base_price": 76.0,
		"total_shares": 10000,
		"public_float": 4800,
		"payout_ratio": 0.56,
		"war_beta": -0.15,
		"shortage_beta": 0.70,
		"desc": "美国工业革命先驱纺织股份集团，紧密绑定南方棉花供应链与成衣出口。",
	},
	"lst_vie_lloyd": {
		"ticker": "OLL.V",
		"name": "奥地利劳埃德航运与波希米亚玻璃社",
		"country": "AUS",
		"exchange": "wiener_boerse",
		"hq": "STATE_AUSTRIA",
		"sectors": ["glassworks", "paper_mill", "shipyard"],
		"goods": ["glass", "paper", "ships"],
		"base_price": 90.0,
		"total_shares": 10000,
		"public_float": 3000,
		"payout_ratio": 0.52,
		"war_beta": -0.16,
		"shortage_beta": 0.68,
		"desc": "的里雅斯特地中海航运与维也纳帝国宫廷专供玻陶联合股份公司。",
	},
	"lst_frm_krupp": {
		"ticker": "KRP.F",
		"name": "克虏伯埃森铸钢与德意志银团",
		"country": "PRU",
		"exchange": "frankfurt_boerse",
		"hq": "STATE_HESSE__FRM",
		"sectors": ["steel", "arms", "tools"],
		"goods": ["steel", "arms", "tools"],
		"base_price": 104.0,
		"total_shares": 10000,
		"public_float": 4200,
		"payout_ratio": 0.50,
		"war_beta": 0.45,
		"shortage_beta": 0.80,
		"desc": "鲁尔-美因河走廊核心坩埚铸钢与邦联铁道钢轨制造商，军需爆发期盈利陡增。",
	},
}



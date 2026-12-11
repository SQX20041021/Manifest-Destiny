# -*- coding: utf-8 -*-
"""Generate the 178-node technology tree (Production / Society / Military x 5 eras).

Structure follows Victoria 3's published technology layout (three branches, five eras,
prerequisite chains), with Chinese names and effects wired into this game's systems.
Existing tech ids are preserved so all effect checks keep working.
"""
import io
import re
import sys

GAME_DATA = "scripts/game_data.gd"
OUT = "scripts/data/tech_data.gd"

ERA_COSTS = {1: 1800.0, 2: 2600.0, 3: 3600.0, 4: 4800.0, 5: 6400.0}

EFF_LABEL = {
    "ind": "全产业产出",
    "build": "建造效率",
    "res": "科研速度",
    "army": "陆军战力",
    "navy": "海军战力",
    "morale": "军队士气",
    "trade": "贸易优势",
    "admin": "行政容量",
    "colon": "殖民推进",
    "pop": "人口增长",
}

# (id, chinese name, era, prereqs, icon, clause, effects)
SPEC = [
    # ═══════════ 生产 ═══════════
    ("sericulture", "养蚕术", 1, [], "farm", "推广桑蚕饲养与缫丝工场", {"ind": 0.005, "trade": 0.01}),
    ("enclosure", "圈地法", 1, [], "farm", "", {}),
    ("manufacturies", "工场手工业", 1, [], "factory", "", {}),
    ("cotton_gin", "轧棉机", 1, ["manufacturies"], "factory", "轧棉机将棉纤维分离效率提高数十倍", {"ind": 0.02}),
    ("distillation", "蒸馏法", 1, ["manufacturies"], "gear", "烈酒与工业溶剂的分馏提纯", {"ind": 0.01}),
    ("shaft_mining", "竖井采矿", 1, ["enclosure", "manufacturies"], "mine", "深井支护与排水，矿井可下探更深矿层", {"ind": 0.015}),
    ("lathe", "车床", 1, [], "gear", "精密金属切削成为机器制造的基础", {"ind": 0.02, "build": 0.01}),
    ("prospecting", "地质勘探", 1, ["shaft_mining"], "mine", "系统地质调查与矿脉测绘", {"ind": 0.01}),
    ("steelworking", "炼钢术", 1, ["shaft_mining"], "factory", "坩埚钢与熟铁锻造工艺", {"ind": 0.015, "army": 0.01}),

    ("atmospheric_engine", "大气引擎", 2, ["shaft_mining"], "mine", "", {}),
    ("bessemer", "贝塞麦炼钢法", 2, ["steelworking"], "factory", "", {}),
    ("canneries", "罐头工业", 2, ["lathe"], "factory", "密封罐装延长食品保存与远洋补给", {"ind": 0.02}),
    ("crystal_glass", "水晶玻璃", 2, ["lathe"], "factory", "光学玻璃与器皿玻璃的规模化熔制", {"ind": 0.01, "trade": 0.01}),
    ("fractional_distillation", "分馏法", 2, ["distillation"], "gear", "按沸点分离原油与煤焦油组分", {"ind": 0.02}),
    ("intensive_agriculture", "集约农业", 2, ["enclosure"], "farm", "轮作、良种与畜力深耕提高单产", {"ind": 0.02, "pop": 0.01}),
    ("mechanical_tools", "机械工具", 2, ["lathe", "steelworking"], "gear", "标准化机床与可互换零件", {"ind": 0.03, "build": 0.02}),
    ("baking_powder", "发酵粉", 2, ["fractional_distillation"], "factory", "化学膨松剂改变食品加工", {"ind": 0.01}),
    ("chemistry", "化学漂白工业", 2, ["crystal_glass"], "gear", "", {}),
    ("mechanization", "机械化车间", 2, ["canneries", "mechanical_tools"], "factory", "", {}),
    ("nitroglycerin", "硝化甘油", 2, ["intensive_agriculture", "prospecting"], "mine", "", {}),
    ("railways", "铁路运输", 2, ["mechanical_tools", "atmospheric_engine"], "rail", "", {}),
    ("water_tube_boiler", "水管锅炉", 2, ["atmospheric_engine"], "factory", "", {}),
    ("steam_ships", "远洋蒸汽商船", 2, ["water_tube_boiler"], "ship", "", {}),

    ("dynamite", "炸药", 3, ["nitroglycerin"], "mine", "", {}),
    ("improved_fertilizer", "人造肥料", 3, ["intensive_agriculture"], "farm", "过磷酸钙与鸟粪石肥料增产", {"ind": 0.02, "pop": 0.01}),
    ("open_hearth", "平炉炼钢", 3, ["bessemer"], "factory", "平炉可大量回收废钢并控制钢质", {"ind": 0.03}),
    ("reinforced_concrete", "钢筋混凝土", 3, ["bessemer"], "factory", "钢筋与混凝土复合承重结构", {"build": 0.04}),
    ("rotary_valve_engine", "旋转阀蒸汽机", 3, ["water_tube_boiler"], "factory", "", {}),
    ("rubber_mastication", "橡胶塑炼", 3, ["fractional_distillation", "chemistry"], "factory", "生胶塑炼使橡胶可稳定成型", {"ind": 0.02}),
    ("shift_work", "轮班制", 3, ["mechanization"], "factory", "昼夜轮班让机器与厂房利用率翻倍", {"ind": 0.03}),
    ("steam_donkey", "蒸汽绞盘", 3, ["intensive_agriculture"], "mine", "移动式蒸汽动力替代畜力与人力", {"ind": 0.02}),
    ("steel_railway_cars", "钢制铁路车厢", 3, ["railways"], "rail", "钢制车体提高载重与行车速度", {"ind": 0.02, "trade": 0.01}),
    ("vacuum_canning", "真空罐装", 3, ["mechanization"], "factory", "抽真空密封延长食品保质期", {"ind": 0.02}),
    ("aniline", "苯胺染料", 3, ["rubber_mastication"], "gear", "煤焦油合成染料开启有机化工", {"ind": 0.02, "trade": 0.02}),
    ("electricity", "电气生成", 3, ["rotary_valve_engine"], "gear", "", {}),
    ("pumpjacks", "抽油机", 3, ["steam_donkey", "dynamite"], "mine", "机械抽汲使油田持续稳产", {"ind": 0.02}),
    ("threshing_machines", "脱粒机", 3, ["steam_donkey"], "farm", "机械脱粒大幅降低收获损耗", {"ind": 0.02, "pop": 0.01}),
    ("rubber_vulcanization", "橡胶硫化", 3, ["rubber_mastication"], "factory", "", {}),

    ("art_silk", "人造丝", 4, ["aniline"], "factory", "纤维素纺丝替代部分天然蚕丝", {"ind": 0.02, "trade": 0.02}),
    ("automatic_bottle_blowers", "自动制瓶机", 4, ["rubber_vulcanization"], "factory", "玻璃瓶机械化吹制", {"ind": 0.02}),
    ("combustion_engine", "内燃机", 4, ["rotary_valve_engine"], "gear", "", {}),
    ("conveyor_assembly", "流水线输送带", 4, ["rubber_vulcanization", "shift_work", "electricity"], "factory", "", {}),
    ("arc_process", "电弧法", 4, ["open_hearth"], "gear", "", {}),
    ("electrical_capacitors", "电容器", 4, ["electricity"], "gear", "储能与滤波元件支撑电力工业", {"ind": 0.02, "res": 0.01}),
    ("mechanized_farming", "机械化农业", 4, ["threshing_machines"], "farm", "拖拉机与联合收割机进入农田", {"ind": 0.03, "pop": 0.02}),
    ("nitrogen_fixation", "氮固定", 4, ["improved_fertilizer"], "farm", "哈伯法合成氨，化肥不再受矿源限制", {"ind": 0.03, "pop": 0.02}),
    ("plastics", "塑料", 4, ["reinforced_concrete"], "factory", "酚醛与赛璐珞等合成材料量产", {"ind": 0.03}),
    ("pneumatic_tools", "气动工具", 4, ["rotary_valve_engine", "reinforced_concrete"], "mine", "压缩空气驱动凿岩与装配工具", {"ind": 0.03, "build": 0.02}),
    ("steam_turbine", "蒸汽轮机", 4, ["electricity"], "gear", "连续膨胀做功，发电与舰船动力效率跃升", {"ind": 0.03, "navy": 0.02}),
    ("telephone", "电话", 4, ["shift_work", "electricity"], "gear", "", {}),
    ("electric_railways", "电气铁路", 4, ["electrical_capacitors", "steel_railway_cars"], "rail", "接触网与电力机车取代蒸汽牵引", {"ind": 0.02, "trade": 0.03}),
    ("pasteurization", "巴氏杀菌", 4, ["vacuum_canning", "electrical_capacitors"], "factory", "低温杀菌控制食品与乳品腐败", {"pop": 0.03, "ind": 0.01}),
    ("radio", "无线电", 4, ["telephone"], "gear", "无线电报与广播改变远洋通信", {"trade": 0.03, "res": 0.02}),

    ("arc_welding", "电弧焊", 5, ["arc_process", "pneumatic_tools"], "factory", "电弧焊接使大型钢构现场制造成为可能", {"ind": 0.03, "build": 0.02}),
    ("compression_ignition", "压燃式内燃机", 5, ["combustion_engine"], "gear", "柴油机以更高压缩比驱动重型机械", {"ind": 0.03}),
    ("dough_rollers", "辊式制面机", 5, ["conveyor_assembly"], "farm", "连续辊压制面实现主食工业化", {"ind": 0.02, "pop": 0.01}),
    ("flash_freezing", "速冻技术", 5, ["pasteurization"], "factory", "快速冻结锁鲜，远洋肉类贸易成形", {"ind": 0.02, "pop": 0.02}),
    ("oil_turbine", "燃油轮机", 5, ["steam_turbine"], "ship", "燃油锅炉与齿轮传动提升舰船续航", {"ind": 0.03, "navy": 0.03}),

    # ═══════════ 社会 ═══════════
    ("rationalism", "理性主义", 1, [], "book", "以理性与实证取代经院权威", {"res": 0.03}),
    ("urbanization", "城市化", 1, [], "population", "", {}),
    ("education", "学院与学制", 1, ["rationalism"], "book", "", {}),
    ("bureaucracy", "官僚制", 1, ["urbanization"], "book", "常任文官与档案化的行政体系", {"admin": 0.10}),
    ("democracy", "民主制度", 1, ["rationalism"], "book", "代议制与公开选举的政治正当性", {"admin": 0.05}),
    ("urban_planning", "城市规划", 1, ["urbanization"], "population", "街道、供水与卫生分区的统一规划", {"build": 0.03}),
    ("centralization", "中央集权", 1, ["bureaucracy"], "crown", "地方权责收归中央部院", {"admin": 0.08}),
    ("empiricism", "经验主义", 1, ["education"], "book", "", {}),
    ("international_relations", "国际关系", 1, ["bureaucracy"], "globe", "常驻使团与国际法的成形", {"trade": 0.02}),
    ("international_trade", "国际贸易", 1, ["bureaucracy"], "ship", "关税协定与远洋商约体系", {"trade": 0.03}),
    ("law_enforcement", "执法体系", 1, ["bureaucracy", "urban_planning"], "crown", "专业警力与统一司法程序", {"admin": 0.05}),
    ("mass_communication", "大众传播", 1, ["democracy"], "book", "", {}),
    ("medicine", "医学学位", 1, ["education"], "book", "", {}),
    ("romanticism", "浪漫主义", 1, ["education"], "book", "", {}),
    ("colonization", "殖民学", 1, ["international_relations"], "globe", "边疆测绘、殖民法权与土著事务研究", {"colon": 0.08}),
    ("currency_standards", "货币本位", 1, ["international_trade", "centralization"], "crown", "", {}),
    ("stock_exchange", "证券交易所", 1, ["international_trade"], "factory", "", {}),
    ("banking", "银行业", 1, ["currency_standards"], "crown", "", {}),

    ("central_archives", "中央档案", 2, ["centralization"], "book", "全国人口与地籍档案集中管理", {"admin": 0.06, "res": 0.01}),
    ("central_banking", "中央银行", 2, ["banking"], "crown", "", {}),
    ("corporate_charters", "公司特许", 2, ["stock_exchange"], "book", "以特许状界定公司权责与有限责任", {"trade": 0.02}),
    ("dialectics", "辩证法", 2, ["empiricism"], "book", "以矛盾与演化理解社会变迁", {"res": 0.03}),
    ("egalitarianism", "平等主义", 2, ["democracy"], "book", "天赋权利与法律面前人人平等", {"admin": 0.03}),
    ("modern_sewerage", "现代下水道", 2, ["urban_planning"], "population", "雨污分流与集中供水切断霍乱传播", {"pop": 0.04}),
    ("nationalism", "民族主义", 2, ["mass_communication", "international_relations"], "crown", "", {}),
    ("pharmaceuticals", "制药学", 2, ["medicine"], "book", "生物碱提取与标准化药剂", {"pop": 0.03}),
    ("postal_savings", "邮政储蓄", 2, ["stock_exchange"], "crown", "邮政网点吸纳小额储蓄", {"trade": 0.01, "admin": 0.03}),
    ("psychiatry", "精神病学", 2, ["empiricism"], "book", "精神疾病的医学化诊断与疗养", {"pop": 0.02}),
    ("realism", "现实主义", 2, ["romanticism"], "book", "对社会现实的写实观察与记录", {"res": 0.02}),
    ("joint_stock_companies", "股份公司", 2, ["banking", "corporate_charters"], "factory", "可转让股份募集大型工程资本", {"ind": 0.02, "trade": 0.02}),
    ("labor_movement", "工人运动", 2, ["mass_communication", "egalitarianism"], "factory", "工会与集体谈判成为产业常态", {"ind": 0.01, "pop": 0.01}),
    ("organized_sports", "竞技体育", 2, ["nationalism"], "book", "联赛与公共体育塑造国民体魄", {"pop": 0.01}),
    ("quinine", "奎宁", 2, ["colonization", "pharmaceuticals"], "book", "", {}),

    ("anarchism", "无政府主义", 3, ["egalitarianism"], "book", "否定国家权威的激进思潮", {"res": 0.02}),
    ("camera", "摄影术", 3, ["realism"], "book", "银盐感光记录现实影像", {"res": 0.02}),
    ("civilizing_mission", "文明使命", 3, ["quinine", "nationalism"], "globe", "", {}),
    ("corporatism", "社团主义", 3, ["labor_movement", "nationalism"], "crown", "以行业社团协调劳资与国家", {"admin": 0.05, "ind": 0.01}),
    ("human_rights", "人权", 3, ["egalitarianism"], "book", "", {}),
    ("identification_documents", "身份文书", 3, ["central_archives"], "crown", "统一身份证件与户籍登记", {"admin": 0.08}),
    ("mutual_funds", "共同基金", 3, ["central_banking", "postal_savings"], "crown", "", {}),
    ("pan_nationalism", "泛民族主义", 3, ["nationalism"], "crown", "", {}),
    ("philosophical_pragmatism", "实用主义", 3, ["psychiatry"], "book", "以实际效果检验观念", {"res": 0.04}),
    ("socialism", "社会主义", 3, ["labor_movement", "dialectics"], "book", "", {}),
    ("steel_frame_buildings", "钢骨建筑", 3, ["modern_sewerage"], "factory", "", {}),
    ("feminism", "女权运动", 3, ["human_rights"], "book", "女性选举权、财产权与受教育权", {"res": 0.02, "pop": 0.02}),
    ("investment_banks", "投资银行", 3, ["joint_stock_companies", "mutual_funds"], "crown", "承销证券并为工业并购融资", {"ind": 0.02, "trade": 0.02}),

    ("central_planning", "中央计划", 4, ["identification_documents"], "crown", "以统计与配额统筹全国生产", {"admin": 0.10, "ind": 0.02}),
    ("corporate_governance", "公司治理", 4, ["investment_banks"], "book", "董事会、审计与信息披露制度", {"trade": 0.03, "ind": 0.01}),
    ("elevators", "电梯", 4, ["steel_frame_buildings"], "factory", "安全升降机让高层建筑可用", {"build": 0.05}),
    ("film", "电影", 4, ["camera"], "book", "活动影像成为大众娱乐与宣传", {"res": 0.02}),
    ("monetary_standard", "国际汇兑标准", 4, ["mutual_funds"], "crown", "", {}),
    ("malaria_prevention", "疟疾防治", 4, ["civilizing_mission"], "book", "", {}),
    ("multilateral_alliances", "多边同盟", 4, ["pan_nationalism"], "globe", "", {}),
    ("political_agitation", "政治鼓动", 4, ["anarchism", "socialism", "corporatism"], "book", "集会、罢工与舆论动员的常态化", {"admin": 0.04, "res": 0.02}),

    ("mass_propaganda", "大众宣传", 5, ["political_agitation", "mass_communication"], "book", "国家以广播与海报塑造公共舆论", {"admin": 0.08}),
    ("welfare_state", "福利国家", 5, ["corporate_governance", "labor_movement"], "crown", "养老、失业与医疗保险成为公民权利", {"pop": 0.04}),
    ("modern_urbanism", "现代都市主义", 5, ["elevators", "modern_sewerage"], "population", "功能分区、地铁与卫星城规划", {"build": 0.05, "pop": 0.02}),
    ("national_accounting", "国民经济核算", 5, ["central_planning", "monetary_standard"], "book", "以国民收入统计指导财政与贸易", {"admin": 0.08, "trade": 0.02}),
    ("mass_education", "普及教育", 5, ["feminism", "human_rights"], "book", "义务教育覆盖城乡与女性", {"res": 0.05}),
    ("broadcasting", "广播事业", 5, ["film", "radio"], "book", "无线电广播进入千家万户", {"res": 0.03, "trade": 0.02}),
    ("consumer_society", "消费社会", 5, ["corporate_governance", "film"], "factory", "耐用消费品与广告催生大众市场", {"ind": 0.03, "trade": 0.03}),

    # ═══════════ 军事 ═══════════
    ("navigation", "航海术", 1, [], "ship", "海图、六分仪与季风航路", {"navy": 0.03, "trade": 0.02}),
    ("standing_army", "常备军", 1, [], "military", "职业化常备军取代临时征召", {"army": 0.03}),
    ("admiralty", "海军部", 1, ["navigation"], "ship", "", {}),
    ("army_reserves", "陆军预备役", 1, ["line_infantry"], "military", "退役士兵编入可动员预备役", {"army": 0.03}),
    ("drydocks", "干船坞", 1, ["navigation"], "ship", "陆上船坞支持舰体检修与建造", {"navy": 0.03, "build": 0.01}),
    ("gunsmithing", "枪械制造", 1, ["standing_army"], "military", "标准化枪管与击发机构量产", {"army": 0.02}),
    ("mandatory_service", "义务兵役", 1, ["standing_army"], "military", "全民抽丁与服役登记", {"army": 0.02}),
    ("military_drill", "军事操练", 1, ["standing_army"], "military", "统一操典与队列训练", {"army": 0.02, "morale": 0.02}),
    ("paddle_steamer", "明轮船", 1, ["admiralty"], "ship", "蒸汽明轮使舰队摆脱风向束缚", {"navy": 0.02}),
    ("artillery", "火炮", 1, ["gunsmithing"], "military", "野战炮与攻城炮的制式化", {"army": 0.03}),
    ("line_infantry", "近代线列操典", 1, ["mandatory_service", "military_drill"], "military", "", {}),
    ("napoleonic_warfare", "拿破仑战争", 1, ["line_infantry", "artillery"], "military", "军团编制、师级机动与集中炮火", {"army": 0.04}),

    ("field_works", "野战工事", 2, ["napoleonic_warfare"], "military", "", {}),
    ("general_staff", "总参谋部", 2, ["army_reserves"], "military", "", {}),
    ("hydraulic_cranes", "液压起重机", 2, ["drydocks"], "ship", "港口与船厂的液压吊装", {"navy": 0.02, "build": 0.01}),
    ("logistics", "近代军事后勤", 2, ["napoleonic_warfare", "army_reserves"], "military", "", {}),
    ("percussion_cap", "击发火帽", 2, ["gunsmithing"], "military", "", {}),
    ("power_of_the_purse", "财政权", 2, ["admiralty"], "crown", "议会以预算控制军费与造舰", {"admin": 0.05, "navy": 0.02}),
    ("screw_frigate", "螺旋桨护卫舰", 2, ["paddle_steamer"], "ship", "螺旋桨与蒸汽动力取代明轮", {"navy": 0.04}),
    ("shell_gun", "爆破弹炮", 2, ["artillery"], "military", "爆破弹对木造船体与工事杀伤剧增", {"army": 0.03}),
    ("rifling", "线膛枪炮", 2, ["percussion_cap"], "military", "", {}),
    ("triage", "伤员分类", 2, ["logistics"], "military", "按伤情分级后送，降低阵亡率", {"morale": 0.03, "pop": 0.01}),
    ("steam_navy", "蒸汽舰队", 2, ["screw_frigate"], "ship", "", {}),

    ("breech_artillery", "后装火炮", 3, ["rifling", "shell_gun"], "military", "", {}),
    ("telegraph", "电报", 3, ["logistics"], "gear", "", {}),
    ("enlistment_offices", "征兵办公室", 3, ["logistics"], "military", "全国征兵网与兵役档案", {"army": 0.03}),
    ("gantry_cranes", "龙门起重机", 3, ["hydraulic_cranes", "steam_navy"], "ship", "船台龙门吊支持大型舰体分段建造", {"navy": 0.02, "build": 0.02}),
    ("floating_harbor", "浮式港口", 3, ["gantry_cranes"], "ship", "浮船坞与深水锚地", {"navy": 0.02, "trade": 0.02}),
    ("ironclad", "铁甲舰", 3, ["steam_navy"], "ship", "", {}),
    ("jeune_ecole", "青年学派", 3, ["torpedo_boats"], "military", "以鱼雷艇群对抗主力舰的廉价海权", {"navy": 0.03}),
    ("modern_nursing", "现代护理", 3, ["triage"], "military", "无菌护理与战地医院制度", {"morale": 0.03, "pop": 0.02}),
    ("repeaters", "连发枪", 3, ["rifling"], "military", "", {}),
    ("handcranked_mg", "手摇机枪", 3, ["repeaters", "breech_artillery"], "military", "单枪管连续供弹的压制火力", {"army": 0.04}),
    ("military_statistics", "军事统计", 3, ["telegraph", "general_staff"], "military", "以电报汇总兵力与损耗数据", {"army": 0.02, "morale": 0.02}),
    ("monitor", "浅水炮舰", 3, ["ironclad", "breech_artillery"], "ship", "低干舷旋转炮塔的浅水铁甲舰", {"navy": 0.04}),
    ("torpedo_boats", "自航鱼雷", 3, ["power_of_the_purse"], "ship", "", {}),

    ("bolt_action_rifle", "栓动步枪", 4, ["repeaters"], "military", "旋转后拉枪机与定装弹", {"army": 0.04}),
    ("concrete_dockyards", "混凝土船坞", 4, ["floating_harbor"], "ship", "混凝土船台支持万吨级舰体", {"navy": 0.03, "build": 0.01}),
    ("destroyer", "驱逐舰", 4, ["monitor"], "ship", "高速护航与反鱼雷艇舰种", {"navy": 0.04}),
    ("landing_craft", "登陆艇", 4, ["jeune_ecole", "monitor"], "ship", "专用于抢滩投送步兵与装备", {"navy": 0.02, "army": 0.01}),
    ("sea_lane_strategies", "航线战略", 4, ["jeune_ecole"], "ship", "以航线封锁与护航争夺海权", {"navy": 0.03, "trade": 0.02}),
    ("submarine", "潜艇", 4, ["torpedo_boats"], "ship", "水下隐蔽攻击商船与军舰", {"navy": 0.04}),
    ("trench_works", "堑壕工事", 4, ["general_staff", "telegraph"], "military", "", {}),
    ("war_propaganda", "战争宣传", 4, ["enlistment_offices"], "military", "以宣传维持后方动员意志", {"morale": 0.04}),
    ("wargaming", "兵棋推演", 4, ["military_statistics"], "military", "以兵棋检验作战方案", {"army": 0.03}),
    ("machine_guns", "自动机枪", 4, ["handcranked_mg", "bolt_action_rifle"], "military", "", {}),
    ("defense_in_depth", "纵深防御", 4, ["handcranked_mg", "trench_works"], "military", "多梯次阵地与弹性防御", {"army": 0.03, "morale": 0.02}),
    ("pre_dreadnought", "前无畏舰", 4, ["ironclad"], "ship", "统一大口径主炮与钢制舰体", {"navy": 0.04}),
    ("dreadnoughts", "无畏舰", 4, ["pre_dreadnought", "sea_lane_strategies", "concrete_dockyards", "military_aviation"], "ship", "", {}),
    ("military_aviation", "军事航空", 4, ["handcranked_mg"], "military", "", {}),

    ("carrier_fleet", "航空母舰", 5, ["dreadnoughts"], "ship", "", {}),
    ("battleship", "战列舰", 5, ["dreadnoughts"], "ship", "全重炮与厚重装甲的主力舰", {"navy": 0.05}),
    ("chemical_warfare", "化学战", 5, ["machine_guns"], "military", "毒气弹与防护装备的攻防竞赛", {"army": 0.03}),
    ("concrete_fortifications", "混凝土要塞", 5, ["defense_in_depth"], "military", "永备混凝土工事与地下掩体", {"army": 0.03}),
    ("flamethrowers", "火焰喷射器", 5, ["trench_works", "machine_guns"], "military", "近距离清除堑壕与碉堡", {"army": 0.03}),
    ("nco_training", "士官训练", 5, ["trench_works", "wargaming"], "military", "专业化士官团承担基层指挥", {"morale": 0.04, "army": 0.02}),
    ("stormtroopers", "暴风突击队", 5, ["wargaming", "trench_works"], "military", "渗透战术与突击群编制", {"army": 0.04}),
    ("mobile_armor", "机动装甲", 5, ["concrete_fortifications", "nco_training"], "military", "", {}),
    ("modern_battlefleet", "现代舰队战术", 5, ["battleship", "sea_lane_strategies"], "ship", "以航母与战列舰编组特混舰队", {"navy": 0.05}),
]


def load_existing():
    s = io.open(GAME_DATA, encoding="utf-8").read()
    start = s.index("const TECHS := {")
    depth = 0
    i = s.index("{", start)
    j = i
    while j < len(s):
        if s[j] == "{":
            depth += 1
        elif s[j] == "}":
            depth -= 1
            if depth == 0:
                break
        j += 1
    body = s[i + 1:j]
    out = {}
    for m in re.finditer(r'\n\t"([a-z_0-9]+)":\s*\{([^\n]*)\},', body):
        tid, inner = m.group(1), m.group(2)
        fields = {}
        for fm in re.finditer(r'"(\w+)":\s*("(?:[^"\\]|\\.)*"|\[[^\]]*\]|\{[^}]*\}|[-\d.]+|true|false)', inner):
            key, raw = fm.group(1), fm.group(2)
            fields[key] = raw
        out[tid] = fields
    return out, s, start, j + 1


def eff_text(eff):
    if not eff:
        return ""
    parts = []
    for k, v in eff.items():
        parts.append("%s +%.1f%%" % (EFF_LABEL[k], v * 100.0))
    return "，".join(parts)


def gd_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    existing, gd, start, end = load_existing()

    ids = [row[0] for row in SPEC]
    dup = {i for i in ids if ids.count(i) > 1}
    if dup:
        print("DUPLICATE IDS:", dup)
        sys.exit(1)

    known = set(ids)
    orphan = [e for e in existing if e not in known]
    if orphan:
        print("WARNING: existing techs dropped:", orphan)

    # validate prereqs
    bad = []
    for tid, cn, era, prereqs, icon, clause, eff in SPEC:
        for p in prereqs:
            if p not in known:
                bad.append((tid, p))
            elif p == tid:
                bad.append((tid, "self"))
    if bad:
        print("BAD PREREQS:", bad)
        sys.exit(1)

    # cycle detection
    graph = {row[0]: list(row[3]) for row in SPEC}
    state = {}

    def visit(n, stack):
        if state.get(n) == 1:
            raise SystemExit("CYCLE: " + " -> ".join(stack + [n]))
        if state.get(n) == 2:
            return
        state[n] = 1
        for p in graph[n]:
            visit(p, stack + [n])
        state[n] = 2

    for n in graph:
        visit(n, [])

    # reachability from roots
    reach = set()

    def mark(n):
        if n in reach:
            return
        reach.add(n)
        for c, ps in graph.items():
            if n in ps:
                mark(c)

    for n, ps in graph.items():
        if not ps:
            mark(n)
    unreachable = [n for n in graph if n not in reach]
    if unreachable:
        print("UNREACHABLE:", unreachable)
        sys.exit(1)

    lines = []
    lines.append("# -*- coding: utf-8 -*-")
    lines.append("## 科技树数据：生产 / 社会 / 军事 三系 x 五纪元，按依赖关系自上而下展开。")
    lines.append("## 结构与维多利亚3 公布的科技树一致（同类分支、同纪元层级、同前置链），")
    lines.append("## 名称与效果按本作系统改写；保留原有科技 id 以兼容既有解锁与存档。")
    lines.append("extends RefCounted")
    lines.append("")
    lines.append("const TECHS := {")

    field_map = {}
    cur = "生产"
    for tid, cn, era, prereqs, icon, clause, eff in SPEC:
        if tid == "rationalism":
            cur = "社会"
        elif tid == "navigation":
            cur = "军事"
        field_map[tid] = cur

    for field in ["生产", "社会", "军事"]:
        lines.append("\t# ══════════ %s ══════════" % field)
        for tid, cn, era, prereqs, icon, clause, eff in SPEC:
            if field_map[tid] != field:
                continue
            cost = ERA_COSTS[era]
            weeks = int(round(cost / 75.0))
            old = existing.get(tid, {})
            name = str(old.get("name", "")).strip('"') or cn
            if tid in existing and old.get("name"):
                name = old["name"].strip('"')
            else:
                name = cn
            desc = ""
            if tid in existing and old.get("desc"):
                desc = old["desc"].strip('"')
            if not desc:
                et = eff_text(eff)
                desc = "%s。%s" % (clause, ("使" + et + "。") if et else "")
            reqs = ", ".join(gd_string(p) for p in prereqs)
            effgd = ""
            if eff:
                effgd = '"eff": {%s}, ' % ", ".join('"%s": %.4f' % (k, v) for k, v in eff.items())
            primary = prereqs[0] if prereqs else ""
            lines.append(
                '\t"%s": {"name": %s, "field": %s, "era": %d, "cost": %.1f, "weeks": %d, '
                '"requires": %s, "reqs": [%s], "icon": "%s", %s"desc": %s},'
                % (tid, gd_string(name), gd_string(field), era, cost, weeks,
                   gd_string(primary), reqs, icon, effgd, gd_string(desc))
            )
    lines.append("}")
    lines.append("")
    block = "\n".join(lines)

    io.open(OUT, "w", encoding="utf-8").write(block + "\n")

    # splice into game_data.gd
    replacement = ('const TechData = preload("res://scripts/data/tech_data.gd")\n'
                   'const TECHS = TechData.TECHS')
    gd2 = gd[:start] + replacement + gd[end:]
    io.open(GAME_DATA, "w", encoding="utf-8").write(gd2)

    counts = {}
    for tid, cn, era, prereqs, icon, clause, eff in SPEC:
        counts[(field_map[tid], era)] = counts.get((field_map[tid], era), 0) + 1
    print("TOTAL TECHS =", len(SPEC))
    for f in ["生产", "社会", "军事"]:
        print(" ", f, [counts.get((f, e), 0) for e in range(1, 6)], "=", sum(counts.get((f, e), 0) for e in range(1, 6)))


if __name__ == "__main__":
    main()

extends RefCounted
## 维多利亚3风格通用事件库：涵盖立法三结果事件（推进/辩论/停滞）、大选竞选事件、
## 工业/基建/疫病/民生/外交/殖民通用事件，支持 2~3 个抉择项与动态上下文替换。

const Data = preload("res://scripts/game_data.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")

const EVENTS := [
	# ══════════════════════════════════════════════════════════════════════════
	# 一、议会立法推进事件 (Law Enactment · Advance) — 5 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "law_adv_cross_party_accord",
		"trigger_mode": "law_advance", "category": "law_advance",
		"title": "跨党派走廊共识", "tag": "立法推进 · 议会妥协",
		"flavor": "“政治是可能性的艺术；在散会钟敲响之前，没有哪道条款是不能重写两行的。”",
		"body": "围绕《{law}》的委员会讨论意外出现松动。{ig}与部分{opp_ig}温和派议员在休息厅达成口头默契：只要微调执行细则，原本坚冰一块的反对票仓就可能当场裂口。",
		"cond": "law_active", "partner": "", "weight": 18, "cooldown": 28,
		"a": "接受温和派修订条款", "a_effect": "通过率 +12% · {ig}好感 +2 · 权威 -10",
		"b": "趁势强推原案文本", "b_effect": "通过率 +18% · {opp_ig}好感 -2 · 激进派 +1.2万",
		"c": "资助报刊造势扩大共识", "c_effect": "通过率 +15% · 国库 -£8K · 忠诚派 +1.0万",
		"kind_a": "law_adv_compromise", "kind_b": "law_adv_push_pure", "kind_c": "law_adv_pamphlets",
	},
	{
		"id": "law_adv_press_endorsement",
		"trigger_mode": "law_advance", "category": "law_advance",
		"title": "主流报界联署声援", "tag": "立法推进 · 公共舆论",
		"flavor": "“晨报社论首次在头版使用同一个标题，国会旁听席今天比平时提前两小时坐满。”",
		"body": "首都多家大报连夜刊发联合社论，力陈《{law}》是国家步入近代秩序的关键一步。{leader}在众议院发言时当众挥舞这份报纸，要求立即压缩读审日程。",
		"cond": "law_active", "partner": "", "weight": 15, "cooldown": 28,
		"a": "趁热打铁压缩表决日程", "a_effect": "通过率 +14% · 阶段进度 +22% · 威望 +2",
		"b": "维持庄重程序稳步宣读", "b_effect": "通过率 +8% · {opp_ig}好感 +1 · 激进派 -0.8万",
		"kind_a": "law_adv_press_fast", "kind_b": "law_adv_press_cautious",
	},
	{
		"id": "law_adv_expert_commission",
		"trigger_mode": "law_advance", "category": "law_advance",
		"title": "专门委员会实证报告", "tag": "立法推进 · 技术官僚",
		"flavor": "“数据不会投票，但它能让犹豫不决的议员找到体面的理由。”",
		"body": "由大学学者与工业技师组成的调查委员会就《{law}》提交了厚达数百页的实证蓝皮书，用{state}的抽样统计逐一反驳了守旧派的危言耸听。",
		"cond": "law_active", "partner": "", "weight": 15, "cooldown": 32,
		"a": "全文刊印向国会散发", "a_effect": "通过率 +15% · 当前科研 +8% · 权威 -8",
		"b": "重奖调查专员并宣讲全境", "b_effect": "通过率 +10% · 合法性 +4 · 国库 -£7K",
		"c": "仅作内阁内部参阅", "c_effect": "通过率 +6% · {ig}好感 +1",
		"kind_a": "law_adv_report_pub", "kind_b": "law_adv_report_fund", "kind_c": "law_adv_report_quiet",
	},
	{
		"id": "law_adv_backroom_deal",
		"trigger_mode": "law_advance", "category": "law_advance",
		"title": "议会廊下的利益交换", "tag": "立法推进 · 枢密斡旋",
		"flavor": "“一纸地方铁路拨款附案，往往胜过三小时激昂的宪法演说。”",
		"body": "几位手握摇摆票的地方实权议员私下传话：只要政府在{state}的公共工程或职务任命上稍作通融，他们在《{law}》下一轮唱票时便会投下赞成票。",
		"cond": "law_active", "partner": "", "weight": 14, "cooldown": 32,
		"a": "批复地方工程专项拨款", "a_effect": "通过率 +20% · 国库 -£10K · 忠诚派 +0.8万",
		"b": "许诺关键行政与领事席位", "b_effect": "通过率 +15% · 权威 -14 · 合法性 +5",
		"c": "严辞回绝政治分肥", "c_effect": "通过率 +4% · 威望 +4 · 激进派 -1.0万",
		"kind_a": "law_adv_grant", "kind_b": "law_adv_patronage", "kind_c": "law_adv_refuse_bribe",
	},
	{
		"id": "law_adv_grassroots_rally",
		"trigger_mode": "law_advance", "category": "law_advance",
		"title": "请愿长龙涌向议会大厦", "tag": "立法推进 · 民间声浪",
		"flavor": "“当数万张签名摊在议长桌上，再迟钝的党鞭也听得见街垒之外的风向。”",
		"body": "来自{state}与首都各行会的代表捧着《{law}》请愿名册聚集在广场外。{ig}主张立即接见请愿团以振奋士气，而{opp_ig}则斥之为街头挟持议会。",
		"cond": "law_active", "partner": "", "weight": 14, "cooldown": 32,
		"a": "率阁员迎候并盛赞民意", "a_effect": "通过率 +14% · {ig}好感 +2 · {opp_ig}好感 -2",
		"b": "收下名册令其有序散去", "b_effect": "通过率 +8% · 忠诚派 +1.0万",
		"c": "下令军警清场维护议会威仪", "c_effect": "通过率 -4% · 权威 +8 · {opp_ig}好感 +2 · 激进派 +1.2万",
		"kind_a": "law_adv_rally_welcome", "kind_b": "law_adv_rally_neutral", "kind_c": "law_adv_rally_disperse",
	},

	# ══════════════════════════════════════════════════════════════════════════
	# 二、议会立法辩论事件 (Law Enactment · Debate) — 5 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "law_deb_amendment_battle",
		"trigger_mode": "law_debate", "category": "law_debate",
		"title": "逐条修正案拉锯战", "tag": "立法辩论 · 条款博弈",
		"flavor": "“只要改写第三章第二款的两个形容词，整个法案的锋芒便会被削去一半。”",
		"body": "{opp_ig}在议场连夜抛出十余条附带修正案，企图架空《{law}》的核心效力。{ig}坚决要求寸步不让，议长正注视着内阁席位的态度。",
		"cond": "law_active", "partner": "", "weight": 18, "cooldown": 28,
		"a": "接受折衷修正案换取过关", "a_effect": "通过率 +12% · {opp_ig}好感 +2 · {ig}好感 -1",
		"b": "寸步不让坚守改革原则", "b_effect": "通过率 +6% · {ig}好感 +2 · {opp_ig}好感 -2",
		"c": "援引紧急程序强制终结辩论", "c_effect": "阶段进度 +28% · 权威 -15 · 激进派 +1.5万",
		"kind_a": "law_deb_accept_amend", "kind_b": "law_deb_hold_firm", "kind_c": "law_deb_cloture",
	},
	{
		"id": "law_deb_constitutional_review",
		"trigger_mode": "law_debate", "category": "law_debate",
		"title": "法理与先例之争", "tag": "立法辩论 · 宪制审查",
		"flavor": "“法袍先生们翻出两百年前的诏书，证明新法要么太激进，要么本就合规。”",
		"body": "{opp_ig}多名法学家联名质疑《{law}》与国家传统宪章相抵触，要求暂停表决交付大法官或枢密院审议，令议程陷入冗长的法理扯皮。",
		"cond": "law_active", "partner": "", "weight": 14, "cooldown": 32,
		"a": "聘请御前法学家出具权威背书", "a_effect": "通过率 +10% · 威望 +3 · 国库 -£9K",
		"b": "宣告议会主权不受旧例束缚", "b_effect": "通过率 +8% · 权威 -12 · {opp_ig}好感 -2",
		"c": "暂缓读审待法理委员会复核", "c_effect": "通过率 -6% · 合法性 +5 · 激进派 -1.0万",
		"kind_a": "law_deb_jurists", "kind_b": "law_deb_supremacy", "kind_c": "law_deb_defer",
	},
	{
		"id": "law_deb_cabinet_rift",
		"trigger_mode": "law_debate", "category": "law_debate",
		"title": "内阁阁僚当庭异议", "tag": "立法辩论 · 内阁统一",
		"flavor": "“同一张内阁长桌两边，财政大臣正在为法案内涵鼓掌，另一位大臣却在草拟辞呈。”",
		"body": "在《{law}》辩论白热化之际，{opp_ig}籍阁员竟公开发表质疑本方提案细节的言论，令在野党哄堂大笑，政府纪律面临严峻考验。",
		"cond": "law_active", "partner": "", "weight": 15, "cooldown": 30,
		"a": "重申内阁集体负责制强制统一", "a_effect": "通过率 +12% · 权威 -14 · 合法性 +4",
		"b": "容许自由良心投票各抒己见", "b_effect": "通过率 -5% · {ig}好感 +1 · {opp_ig}好感 +1",
		"c": "公开申斥异议大臣以儆效尤", "c_effect": "通过率 +10% · {opp_ig}好感 -3 · 威望 +2",
		"kind_a": "law_deb_enforce_line", "kind_b": "law_deb_free_debate", "kind_c": "law_deb_rebuke",
	},
	{
		"id": "law_deb_pamphlet_war",
		"trigger_mode": "law_debate", "category": "law_debate",
		"title": "小册子论战席卷全城", "tag": "立法辩论 · 思想交锋",
		"flavor": "“咖啡馆里每一张桌子都在分发三便士的印刷小册子，墨水比咖啡还要廉价。”",
		"body": "支持与反对《{law}》的匿名小册子正在{state}及全国各大学校园疯狂流布，双方的夸张指控激起了广泛的民间站队。",
		"cond": "law_active", "partner": "", "weight": 14, "cooldown": 32,
		"a": "拨款支持改革派主笔出版专论", "a_effect": "通过率 +12% · 忠诚派 +0.8万 · 国库 -£7K",
		"b": "查禁煽动诽谤的极端印件", "b_effect": "通过率 +6% · 权威 -10 · 激进派 +1.5万",
		"c": "放任学术与民间自由争鸣", "c_effect": "通过率 -4% · 当前科研 +6% · 激进派 -0.6万",
		"kind_a": "law_deb_fund_press", "kind_b": "law_deb_ban_tracts", "kind_c": "law_deb_open_debate",
	},
	{
		"id": "law_deb_public_hearing",
		"trigger_mode": "law_debate", "category": "law_debate",
		"title": "议会公开听证会", "tag": "立法辩论 · 质询程序",
		"flavor": "“证人席上的沉默有时比雄辩更能动摇中立派议员。”",
		"body": "下院专门委员会决定就《{law}》召开为期数日的公开听证会。各方都在争夺首日证人传票的优先顺序。",
		"cond": "law_active", "partner": "", "weight": 13, "cooldown": 30,
		"a": "优先传召改革派学者与技师作证", "a_effect": "通过率 +10% · {ig}好感 +1 · 国库 -£6K",
		"b": "给予反对派同等的陈述与质询时间", "b_effect": "通过率 -4% · {opp_ig}好感 +2 · 激进派 -1.0万",
		"kind_a": "law_deb_pro_experts", "kind_b": "law_deb_equal_floor",
	},

	# ══════════════════════════════════════════════════════════════════════════
	# 三、议会立法停滞事件 (Law Enactment · Stall) — 4 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "law_stl_filibuster",
		"trigger_mode": "law_stall", "category": "law_stall",
		"title": "冗长演说阻挠议事", "tag": "立法僵局 · 议事危机",
		"flavor": "“那位反对派元老已经连续宣读了九个小时的法典注释，随从正替他端上第四壶红茶。”",
		"body": "围绕《{law}》的表决被{opp_ig}用马拉松式冗长演说彻底瘫痪，议事钟一再推迟，提案已面临流产的危险。",
		"cond": "law_active", "partner": "", "weight": 18, "cooldown": 28,
		"a": "援引紧急闭会规则强行剪断发言", "a_effect": "停滞次数 -1 · 权威 -16 · 激进派 +1.8万",
		"b": "私下让渡一揽子地方津贴劝退", "b_effect": "通过率 +8% · {opp_ig}好感 +1 · 国库 -£10K",
		"c": "静待冗长议程自然耗尽", "c_effect": "通过率 -6% · 权威 +6",
		"kind_a": "law_stl_closure", "kind_b": "law_stl_concessions", "kind_c": "law_stl_wait_out",
	},
	{
		"id": "law_stl_lobby_scandal",
		"trigger_mode": "law_stall", "category": "law_stall",
		"title": "院外游说贿赂丑闻", "tag": "立法僵局 · 丑闻危机",
		"flavor": "“审计员在一家大商行的帐簿里翻到了十几笔标着‘议会联络费’的不明支票。”",
		"body": "反对派报刊大肆揭发支持《{law}》的游说团涉嫌向中间派议员馈赠干股，原本摇摆的议员纷纷避嫌离席，法案审议陷入停摆。",
		"cond": "law_active", "partner": "", "weight": 15, "cooldown": 32,
		"a": "责令司法部门严查游说人员以正视听", "a_effect": "通过率 -8% · 威望 +4 · 合法性 +4",
		"b": "动用行政力量压下侦查风声", "b_effect": "通过率 +6% · 权威 -12 · 激进派 +2.0万",
		"c": "反揭{opp_ig}金主的陈年旧账互搏", "c_effect": "通过率 +4% · {ig}好感 +2 · {opp_ig}好感 -3",
		"kind_a": "law_stl_prosecute", "kind_b": "law_stl_hush", "kind_c": "law_stl_counter",
	},
	{
		"id": "law_stl_bureaucratic_drag",
		"trigger_mode": "law_stall", "category": "law_stall",
		"title": "部会官僚消极抵制", "tag": "立法僵局 · 行政掣肘",
		"flavor": "“每一份条文细则都被送到三个不同司局交叉核对——而且永远缺一枚图章。”",
		"body": "主掌日常庶务的文官系统对《{law}》缺乏热情，起草局与统计局频频以“技术不可行”为由拖延评估文书，令法案迟迟无法排入下一读。",
		"cond": "law_active", "partner": "", "weight": 15, "cooldown": 30,
		"a": "委派内阁钦差直管法案起草组", "a_effect": "通过率 +10% · 停滞次数 -1 · 权威 -10",
		"b": "增拨特别加班经费加速条文核定", "b_effect": "通过率 +8% · 国库 -£9K",
		"c": "顺从官署节奏放慢推进", "c_effect": "通过率 -8% · 国库 +£5K · {opp_ig}好感 +1",
		"kind_a": "law_stl_commissioner", "kind_b": "law_stl_drafting", "kind_c": "law_stl_yield_ministry",
	},
	{
		"id": "law_stl_provincial_protest",
		"trigger_mode": "law_stall", "category": "law_stall",
		"title": "地方士绅与商团联名抵制", "tag": "立法僵局 · 地方阻力",
		"flavor": "“一纸来自外省商会的电报，有时能让半数外省选区议员立刻倒戈。”",
		"body": "{state}商会与地方保守士绅发来联名抗议电报，宣称《{law}》一旦生效将彻底毁掉地方税收与传统秩序。",
		"cond": "law_active", "partner": "", "weight": 14, "cooldown": 32,
		"a": "承诺先试点分期实施以安抚地方", "a_effect": "通过率 +6% · 激进派 -1.5万 · 国库 -£7K",
		"b": "严令地方长官恪守中央法案权威", "b_effect": "通过率 +10% · 激进派 +2.2万 · {opp_ig}好感 -2",
		"c": "暂缓表决赴地方巡回听证", "c_effect": "通过率 -10% · {opp_ig}好感 +2 · 忠诚派 +1.0万",
		"kind_a": "law_stl_phased", "kind_b": "law_stl_fiat", "kind_c": "law_stl_pause",
	},

	# ══════════════════════════════════════════════════════════════════════════
	# 四、全国大选竞选事件 (Election Campaign Events) — 5 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "elec_mud_slinging",
		"trigger_mode": "election", "category": "election",
		"title": "选战丑闻与舆论攻防", "tag": "全国大选 · 竞选交锋",
		"flavor": "“距投票箱封印还有几周，但每一份晚报都已经印好了对方候选人的私人信件。”",
		"body": "激战正酣的大选中，一家匿名小报突然抛出针对『{party}』核心候选人的陈年财政指控。选民们交头接耳，各方势力都在静候政府表态。",
		"cond": "election_active", "partner": "", "weight": 18, "cooldown": 20,
		"a": "由政府宣传署出面力挺『{party}』澄清", "a_effect": "{party}势头 +14% · 权威 -10 · 激进派 +1.0万",
		"b": "宣布官方严守中立留待选民裁决", "b_effect": "合法性 +5 · 威望 +3 · 激进派 -1.0万",
		"c": "放任在野报界紧咬不放扩大审查", "c_effect": "{party}势头 -14% · 权威 +5",
		"kind_a": "elec_defend_party", "kind_b": "elec_stay_neutral", "kind_c": "elec_amplify_attack",
	},
	{
		"id": "elec_whistle_stop_tour",
		"trigger_mode": "election", "category": "election",
		"title": "铁路专列巡回造势", "tag": "全国大选 · 各地演说",
		"flavor": "“蒸汽机车的汽笛声一停，演讲者便站在守车车尾向站台人群挥帽致意。”",
		"body": "『{party}』组织了声势浩大的跨州巡回演说，从{state}一路北上宣传施政纲领，沿途车站人头攒动。",
		"cond": "election_active", "partner": "", "weight": 15, "cooldown": 22,
		"a": "调拨官方礼宾专列与沿线警卫", "a_effect": "{party}势头 +16% · 忠诚派 +1.2万 · 国库 -£8K",
		"b": "一视同仁开放各党平等使用铁路时段", "b_effect": "合法性 +4 · 忠诚派 +0.6万",
		"kind_a": "elec_escort_tour", "kind_b": "elec_equal_platform",
	},
	{
		"id": "elec_campaign_donations",
		"trigger_mode": "election", "category": "election",
		"title": "大财团竞选献金风波", "tag": "全国大选 · 政治献金",
		"flavor": "“几家银行与铁路公司的支票虽然印着不同的抬头，却往往在夜里寄往同一条街。”",
		"body": "选举监督委员会披露，数家大型商号正向『{party}』及其竞选委员会输送巨额政治献金，劳工报纸对此一片哗然。",
		"cond": "election_active", "partner": "", "weight": 15, "cooldown": 24,
		"a": "合法化巨额献金充实选战经费", "a_effect": "{party}势头 +15% · 工业家好感 +2 · 激进派 +1.2万",
		"b": "出台竞选捐款上限与公开披露令", "b_effect": "合法性 +6 · 忠诚派 +1.5万 · 工业家好感 -2",
		"c": "对竞选广告与募款征收特别印花税", "c_effect": "国库 +£12K · {party}势头 -6%",
		"kind_a": "elec_allow_donations", "kind_b": "elec_cap_donations", "kind_c": "elec_tax_donations",
	},
	{
		"id": "elec_debate_triumph",
		"trigger_mode": "election", "category": "election",
		"title": "首都议政厅大辩论", "tag": "全国大选 · 政策交锋",
		"flavor": "“水银灯下，执政党与反对党领袖隔着讲台对国债数字与关税清单唇枪舌剑。”",
		"body": "在决定大选风向的首都联合辩论会上，在野党猛烈抨击物价与税收，执政党急需决定以何种基调赢得中间选民。",
		"cond": "election_active", "partner": "", "weight": 14, "cooldown": 22,
		"a": "印行施政成绩白皮书强力回应", "a_effect": "执政党势头 +12% · 忠诚派 +1.0万 · 国库 -£6K",
		"b": "高调许诺战后或来季减免民税", "b_effect": "执政党势头 +8% · 激进派 -1.5万 · 权威 -8",
		"c": "维持审慎克制避免空头支票", "c_effect": "威望 +4 · 合法性 +4",
		"kind_a": "elec_gov_record", "kind_b": "elec_tax_pledge", "kind_c": "elec_debate_hands_off",
	},
	{
		"id": "elec_ballot_box_unrest",
		"trigger_mode": "election", "category": "election",
		"title": "{state}投票站秩序风波", "tag": "全国大选 · 选举秩序",
		"flavor": "“喧闹声淹没了唱票官的铜锣，两条街外的酒馆老板宣布今夜威士忌半价。”",
		"body": "{state}几个工人与移民聚集选区的投票站爆发激烈推搡，双方互相指控对方雇佣打手阻挠合法选民登记。",
		"cond": "election_active", "partner": "", "weight": 13, "cooldown": 24,
		"a": "派遣中立司法督察员全面核验选票", "a_effect": "合法性 +6 · 激进派 -1.2万 · 国库 -£7K",
		"b": "派遣宪兵接管投票站保障执政派秩序", "b_effect": "执政党势头 +10% · 权威 -8 · 激进派 +1.8万",
		"c": "全权交由地方治安官自行裁量", "c_effect": "合法性 -4 · 国库 +£4K",
		"kind_a": "elec_observers", "kind_b": "elec_police_order", "kind_c": "elec_magistrates",
	},

	# ══════════════════════════════════════════════════════════════════════════
	# 五、保留并重铸的维多利亚时代核心通用事件 (Periodic / Scripted) — 15 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "credit_investment_invited",
		"trigger_mode": "periodic", "category": "economy",
		"title": "跨洋银团资本叩门", "tag": "经济 · 海外资本",
		"flavor": "“伦巴第街与巴黎证交所的经理们，总是比外务大臣更先读懂一份零违约的国债账簿。”",
		"body": "{partner}的银行财团注意到我国连续多年的稳健偿付记录，提出以海外资本输入换取{state}矿脉与配套铁路的五年期特许投资权。\n\n接受意味着外资注入与邦交升温，拒绝则保住资源主导权，但对方财团会颇感失望。",
		"cond": "credit_top", "partner": "friendly", "weight": 16, "cooldown": 78,
		"a": "授予五年期特许投资权", "a_effect": "授予对方投资权 · {partner}关系 +12 · 工业家好感 +1 · 地主好感 -1",
		"b": "婉拒外部资本保持自主", "b_effect": "{partner}关系 -8 · 地主好感 +1 · 工业家好感 -1",
		"kind_a": "grant_investment_right", "kind_b": "decline_investment",
	},
	{
		"id": "credit_investment_initiate",
		"trigger_mode": "periodic", "category": "economy",
		"title": "向稳健邻邦放贷输出", "tag": "经济 · 对外投资",
		"flavor": "“资本与铁路一样，从来都往信用评级最高、矿脉最肥沃的疆域流淌。”",
		"body": "{partner}近年财政稳健、偿付记录优良，我国{ig}与商界正摩拳擦掌准备出海布局。\n\n若主动派出金融特使洽谈投资权，可在当地取得铁路与矿业优先配额；也可改为联合认购其市政公债。",
		"cond": "neighbor_credit_top", "partner": "credit_neighbor", "weight": 15, "cooldown": 78,
		"a": "照会{partner}争取独家投资权", "a_effect": "按关系概率取得海外投资权 · 工业家好感 +1",
		"b": "联合国内私银承销其稳健债券", "b_effect": "私营投资池 +£12K · {partner}关系 +6 · 权威 -6",
		"c": "专意国内兴业按兵不动", "c_effect": "节省外交精力 · 国内稳健",
		"kind_a": "request_investment_right", "kind_b": "joint_bond_underwrite", "kind_c": "none",
	},
	{
		"id": "border_friction",
		"trigger_mode": "periodic", "category": "diplomacy",
		"title": "未定疆界巡逻摩擦", "tag": "外交 · 边防冲突",
		"flavor": "“雾气弥漫的分水岭上，一把界桩往往隔开了半场误会与一场危机。”",
		"body": "我国边防斥候与{partner}的巡逻队在争议山脊正面对峙，双方小报连篇累牍渲染主权受辱。前线指挥官与{ig}代表分别向首都发来请示电报。",
		"cond": "hostile_neighbor", "partner": "hostile", "weight": 14, "cooldown": 39,
		"a": "提议设立联合划界委员会", "a_effect": "{partner}关系 +14 · 武装力量好感 -1 · 知识分子好感 +1",
		"b": "增派边防营队严守主权防线", "b_effect": "{partner}关系 -14 · 武装力量好感 +2 · 威望 +3",
		"c": "在界河口设立临时关哨共管巡查", "c_effect": "{partner}关系 +6 · 权威 -6 · 恶名 -1",
		"kind_a": "border_commission", "kind_b": "border_harden", "kind_c": "border_joint_patrol",
	},
	{
		"id": "refugee_influx",
		"trigger_mode": "periodic", "category": "society",
		"title": "跨境而来的避难人潮", "tag": "社会 · 人口迁徙",
		"flavor": "“木轮大车碾过界桥上的霜雪，人们带着几口铁锅与满腔对安宁生计的渴望。”",
		"body": "{partner}境内的兵燹与动荡迫使大批平民越过国境，聚集在{state}的边境驿站。接纳可充实人丁与劳力，遣返则可减轻治安压力却损及人道声誉。",
		"cond": "war_neighbor", "partner": "war_neighbor", "weight": 13, "cooldown": 52,
		"a": "全面开放口岸就地安置", "a_effect": "全国人口 +5万 · {partner}关系 +8 · 激进派上升 · 知识分子好感 +1",
		"b": "严格盘查并原路遣返境外", "b_effect": "{partner}关系 -10 · 小市民好感 +1 · 知识分子好感 -1",
		"c": "优先甄别工匠与农户发给居留券", "c_effect": "全国人口 +2.5万 · 权威 -6 · 工业家好感 +1",
		"kind_a": "refugee_accept", "kind_b": "refugee_reject", "kind_c": "refugee_skilled_quota",
	},
	{
		"id": "grain_price_spike",
		"trigger_mode": "periodic", "category": "economy",
		"title": "{state}谷价腾贵风波", "tag": "经济 · 民生粮食",
		"flavor": "“面包铺门前的队伍每多排一里，议会走廊里的质询声便提高八分贝。”",
		"body": "天气异常与流通瓶颈将国内谷物价格推上多年峰值。{state}城市贫民的日常口粮支出暴涨，工会呼吁降税平抑粮价，地主庄园主却要求守护关税壁垒。",
		"cond": "grain_shortage", "partner": "", "weight": 15, "cooldown": 39,
		"a": "暂免进口粮税平抑市价", "a_effect": "生活成本下降 · 地主好感 -2 · 工会好感 +1",
		"b": "恪守农业保护关税稳定地价", "b_effect": "地主好感 +2 · 工会好感 -2",
		"c": "动用国库设立平价施粥与配粮点", "c_effect": "国库 -£8K · 虔信者好感 +2 · 激进派 -1.5万",
		"kind_a": "open_grain_import", "kind_b": "keep_grain_tariff", "kind_c": "grain_public_soup",
	},
	{
		"id": "strike_wave",
		"trigger_mode": "periodic", "category": "politics",
		"title": "{state}工厂联合大罢工", "tag": "政治 · 劳资冲突",
		"flavor": "“锅炉房的煤火已经封住，机器皮带垂在半空，院子里响起了整齐的口号。”",
		"body": "{state}几座主力工坊的技工与劳工联合放下工具，要求缩短十二小时工时并设立工伤抚恤。厂主联盟恳请政府即刻派兵维持工厂秩序。",
		"cond": "labor_unrest", "partner": "", "weight": 14, "cooldown": 39,
		"a": "敦促劳资坐上谈判桌签订新约", "a_effect": "工会好感 +3 · 工业家好感 -2 · 激进派明显缓和",
		"b": "下令军警护厂强行复工", "b_effect": "工业家好感 +2 · 工会好感 -4 · 激进派大幅上升",
		"c": "由商务部派员仲裁微调计件津贴", "c_effect": "工会好感 +1 · 工业家好感 -1 · 权威 -8 · 激进派缓和",
		"kind_a": "labor_negotiate", "kind_b": "labor_suppress", "kind_c": "labor_arbitrate",
	},
	{
		"id": "colonial_rival_note",
		"trigger_mode": "periodic", "category": "colonial",
		"title": "列强边疆势力照会", "tag": "外交 · 殖民角力",
		"flavor": "“两条测绘队的旗帜几乎在同一周插进了同一处河谷的泥土里。”",
		"body": "{partner}就双方在未定边疆的同步拓殖递交正式外交照会，建议按经纬度就地划定互不侵扰的势力范围；国内军界与扩张派则要求寸步不让。",
		"cond": "colonial_contest", "partner": "rival", "weight": 13, "cooldown": 52,
		"a": "接受势力范围谅解方案", "a_effect": "{partner}关系 +10 · 殖民紧张度下降 · 武装力量好感 -1",
		"b": "断然回绝并宣示排他主权", "b_effect": "{partner}关系 -10 · 武装力量好感 +2 · 威望 +4",
		"c": "反提议召开多边边疆通商会议", "c_effect": "外交影响力 -10 · 威望 +2 · {partner}关系 +4",
		"kind_a": "colonial_partition", "kind_b": "colonial_exclusive", "kind_c": "colonial_congress_note",
	},
	{
		"id": "suffrage_petition",
		"trigger_mode": "periodic", "category": "politics",
		"title": "扩大参政权万言请愿", "tag": "政治 · 宪政民权",
		"flavor": "“能读懂报纸的人越来越多，他们自然也想在报纸登出的名单上画上自己的票。”",
		"body": "随着识字阶层不断壮大，大批市民与技工向议会提交要求放宽财产门槛与扩大投票权的万言书。{ig}与保守派在是否回应上针锋相对。",
		"cond": "suffrage_pressure", "partner": "", "weight": 12, "cooldown": 65,
		"a": "公开承诺将选举改革排入议程", "a_effect": "合法性 +3 · 知识分子好感 +2 · 小市民好感 +1 · 地主好感 -1",
		"b": "重申现行资格门槛驳回请愿", "b_effect": "地主好感 +1 · 虔信者好感 +1 · 激进派大幅上升 · 合法性 -3",
		"c": "先行开放市镇地方自治议会选举", "c_effect": "小市民好感 +2 · 忠诚派 +1.5万 · 权威 -6",
		"kind_a": "reform_promise", "kind_b": "reform_refuse", "kind_c": "reform_municipal_step",
	},
	{
		"id": "factory_inspection",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}工厂锅炉爆炸惨案", "tag": "社会 · 工业安全",
		"flavor": "“警铃直到半夜才停，蒸汽与黑烟散去后，报馆记者开始统计厂方从未登记的童工人数。”",
		"body": "{state}一座新建大规模工坊发生高压锅炉爆裂事故，造成数十名工人死伤。舆论群情激愤要求严定安全督察条例，厂主协会却担忧监管拖累利润率。",
		"cond": "industrial_high", "partner": "", "weight": 12, "cooldown": 52,
		"a": "颁布强制厂务巡检与童工限制令", "a_effect": "工会好感 +2 · 工业家好感 -2 · 工人生活/健康改善",
		"b": "以意外结案安抚实业投资信心", "b_effect": "工业家好感 +2 · 工会好感 -2 · 激进派上升",
		"c": "责令行业公会出资成立抚恤基金", "c_effect": "国库 -£5K · 工会好感 +1 · 激进派 -0.8万（公会统筹经费）",
		"kind_a": "safety_law", "kind_b": "lax_safety", "kind_c": "safety_compensation_fund",
	},
	{
		"id": "bondholder_concern",
		"trigger_mode": "periodic", "category": "economy",
		"title": "公债承销团风险问询", "tag": "财政 · 国家信用",
		"flavor": "“银行家从不高声抗议，他们只是礼貌地把贴现率往上调高一个百分点。”",
		"body": "政府债务率已爬升至警戒区间，几家核心国债承销行联席会发出密函，要求财务大臣提交可验证的压缩支出时间表以维系市场贴现信心。",
		"cond": "debt_high", "partner": "", "weight": 13, "cooldown": 52,
		"a": "公开承诺中期财政整顿预算", "a_effect": "信用额度 +12% · 工业家/工会好感各 -1",
		"b": "强硬宣告主权信用无需银行团指点", "b_effect": "信用额度 -10% · 工业家好感 +1 · 威望 +2",
		"c": "借新还旧发行低息长期整理公债", "c_effect": "信用额度 +6% · 权威 -8 · 国库 -£6K",
		"kind_a": "austerity_pledge", "kind_b": "debt_defiance", "kind_c": "bond_conversion",
	},
	{
		"id": "tech_mission",
		"trigger_mode": "periodic", "category": "society",
		"title": "选派海外工艺考察团", "tag": "科技 · 技术追赶",
		"flavor": "“带回一张新式高炉的完整透视图，有时胜过本地摸索整整五年。”",
		"body": "{partner}近年的机械制造与铁道工艺已拉开代差。{ig}与学院院士联合呈请，由官府资助选派青年技师赴当地厂矿观摩实习。",
		"cond": "tech_behind", "partner": "advanced", "weight": 11, "cooldown": 65,
		"a": "遣使斡旋组织官派工艺考察团", "a_effect": "{partner}关系 +8 · 外交影响力 -12 · 当前科研 +22% · 知识分子 +2",
		"b": "婉拒依附外邦专注本土匠人试制", "b_effect": "知识分子好感 -1 · 武装力量好感 +1",
		"c": "高薪礼聘对方退休总工程师来国任教", "c_effect": "国库 -£9K · 当前科研 +28%",
		"kind_a": "tech_mission", "kind_b": "self_reliance", "kind_c": "tech_recruit_engineers",
	},
	{
		"id": "minority_petition",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}少数族群自治陈情", "tag": "社会 · 民族融合",
		"flavor": "“当地方契约只能用另一种无人识得的文字书写时，每一纸税单都像是外来征发。”",
		"body": "{state}各少数族群代表携带着联名羊皮文书抵达首都，恳请内阁允许在当地推行双语初等学堂并委任本族士绅参与地方治安事务。",
		"cond": "minority_tension", "partner": "", "weight": 13, "cooldown": 52,
		"a": "批准地方双语学务与参政优待", "a_effect": "族群紧张度大降 · 分离势力瓦解 · 知识分子 +2 · 地主 -1",
		"b": "严正驳回并重申帝国法度统一", "b_effect": "地主/虔信者好感 +1 · 族群紧张上升",
		"c": "编纂当地风俗典章赋予有限宗教礼遇", "c_effect": "权威 -6 · 虔信者 +1 · 族群紧张略降",
		"kind_a": "minority_autonomy", "kind_b": "minority_refuse", "kind_c": "minority_cultural_charter",
	},
	{
		"id": "harvest_windfall",
		"trigger_mode": "periodic", "category": "economy",
		"title": "{state}丰年谷满仓廪", "tag": "经济 · 农林丰收",
		"flavor": "“连续两个季候风调雨顺，连最挑剔的粮商也不得不打开第二座备用囤仓。”",
		"body": "今年全国风调雨顺、田间收成远超往年均值，{state}的粮仓已现堆满外溢之势，谷价持续下行。内阁需决断如何处置这批额外余粮。",
		"cond": "harvest_peak", "partner": "", "weight": 12, "cooldown": 52,
		"a": "放行港口成船出口赚取关税外汇", "a_effect": "国库 +£8K · 工业家好感 +1 · 地主好感 -1",
		"b": "高价收储充实全国常平战略粮仓", "b_effect": "生活成本下降 · 乡村民众好感 +1 · 工业家好感 -1",
		"c": "按丰收比例临时折减农民田赋", "c_effect": "忠诚派 +1.8万 · 乡村民众好感 +2 · 权威 -5",
		"kind_a": "export_surplus", "kind_b": "reserve_grain", "kind_c": "harvest_tax_rebate",
	},
	{
		"id": "emigration_pressure",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}青壮远走谋生潮", "tag": "社会 · 人口挽留",
		"flavor": "“码头上每天都有带着木箱告别家乡的年轻人，口袋里只揣着一张单程船票。”",
		"body": "因长期生活水平不振，{state}及周边口岸出现大批年轻工匠与佃农打包行李准备出海谋生。地方议员忧心田亩荒芜与税源枯竭。",
		"cond": "sol_low", "partner": "", "weight": 11, "cooldown": 52,
		"a": "拨发边境垦荒安置银款挽留青壮", "a_effect": "国库 -£5K · 乡村民众/工会好感 +1 · 收入生活微升",
		"b": "顺其自然不以公帑干预去留", "b_effect": "节省开支 · 工会好感 -1",
		"c": "划拨官荒零税赋招揽无地佃户复耕", "c_effect": "权威 -6 · 乡村民众好感 +2 · 激进派 -1.0万",
		"kind_a": "migrant_support", "kind_b": "laissez_faire", "kind_c": "migrant_homestead_land",
	},
	{
		"id": "native_uprising",
		"trigger_mode": "scripted", "category": "colonial",
		"title": "边疆部族武装反抗", "tag": "殖民 · 前哨危机",
		"flavor": "“测绘仪刚刚支好不到三天，夜幕下的草原火把便包围了新建的木栅据点。”",
		"body": "{partner}地区的拓殖推进激起当地原住民部族强烈反弹，数处前哨站已被围困断粮。增援强攻或会损及声誉，缓进谈判则要交出部分进度。",
		"cond": "colonial_tension", "partner": "", "weight": 9, "cooldown": 26,
		"a": "增派边防精锐强行固守推进", "a_effect": "国库 -£3K · 武装力量好感 +2 · 威望 +2 · 平息当前紧张度",
		"b": "拨付条约岁币派使谈判换约", "b_effect": "国库 -£6K · 殖民紧张大降 · 知识分子 +1 · 武装力量 -1",
		"kind_a": "colonial_suppress", "kind_b": "colonial_negotiate",
	},

	# ══════════════════════════════════════════════════════════════════════════
	# 六、新增维多利亚3经典时代通用事件 (Industrial / Epidemic / Press / Crisis) — 11 个
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "railroad_boom",
		"trigger_mode": "periodic", "category": "economy",
		"title": "{state}铁路股热潮与并线风波", "tag": "经济 · 交通基建",
		"flavor": "“只要招股书上画了一条穿过煤矿的虚线，沙龙里的绅士就愿意把银票押上去。”",
		"body": "{state}新通车的蒸汽干线盈利斐然，催生出数十家竞相圈地集资的铁路新公司，重复修筑的窄轨线路令股市泡沫日渐膨胀。",
		"cond": "has_rail", "partner": "", "weight": 13, "cooldown": 56,
		"a": "由政府核定标准轨距并担保主干线债券", "a_effect": "私营投资池 +£14K · 国库 -£7K · 工业家好感 +2",
		"b": "推行严谨特许审核整顿空壳投机公司", "b_effect": "权威 -8 · 小市民好感 +2 · 工业家好感 -1",
		"c": "放任资本自由竞争由市场优胜劣汰", "c_effect": "私营投资池 +£8K · 工业家好感 +1 · 激进派 +1.0万",
		"kind_a": "rail_state_guarantee", "kind_b": "rail_safety_charter", "kind_c": "rail_free_float",
	},
	{
		"id": "mine_disaster",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}深井煤矿瓦斯震灾", "tag": "社会 · 矿业事故",
		"flavor": "“响亮的地下闷雷过后，矿口只剩女人和孩子在寒风里等待吊篮升起。”",
		"body": "{state}一处深井矿脉突发瓦斯闪爆导致巷道坍塌。救难队昼夜抢救的同时，矿工家眷要求矿业公司承担责任并设立国家矿山安全监理官。",
		"cond": "has_mine", "partner": "", "weight": 12, "cooldown": 60,
		"a": "拨发国家恤金并立法设驻矿监理员", "a_effect": "国库 -£8K · 工会好感 +2 · 工业家好感 -1 · 忠诚派 +1.2万",
		"b": "着令矿主私下抚恤并压低报道篇幅", "b_effect": "权威 -6 · 工业家好感 +1 · 激进派 +1.0万",
		"c": "裁定为不可抗天灾免除矿主民事赔偿", "c_effect": "工业家好感 +2 · 工会好感 -3 · 激进派 +2.0万",
		"kind_a": "mine_relief_reform", "kind_b": "mine_quiet_compensate", "kind_c": "mine_owner_exonerate",
	},
	{
		"id": "industrial_exhibition",
		"trigger_mode": "periodic", "category": "economy",
		"title": "筹办跨海万国工艺大展", "tag": "经济 · 国家威望",
		"flavor": "“铸铁与玻璃穹顶之下，汽轮机、丝绸、军舰模型与帝国尊严一并接受世界的检阅。”",
		"body": "我国近代工坊初具气象，{ig}联名倡议斥资在首都兴建玻璃展览馆，举办轰动世界的工商业与发明博览会。",
		"cond": "industry_ge_6", "partner": "", "weight": 12, "cooldown": 78,
		"a": "动用公帑营造宏伟万国博览水晶宫", "a_effect": "国库 -£14K · 威望 +8 · 当前科研 +18% · 工业家/知识分子 +1",
		"b": "组织精密机械代表团出海竞逐金奖", "b_effect": "国库 -£6K · 威望 +4 · 贸易声誉改善",
		"c": "谨守节俭原则专力本地扩厂", "c_effect": "私营投资池 +£6K · 权威 +4",
		"kind_a": "expo_grand_pavilion", "kind_b": "expo_trade_delegation", "kind_c": "expo_skip",
	},
	{
		"id": "cholera_outbreak",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}城区霍乱疫病肆虐", "tag": "社会 · 公共卫生",
		"flavor": "“医生还没弄清病因究竟是秽气还是受污染的水泵，药铺里的鸦片酊已经卖光了。”",
		"body": "{state}密集的新兴工商业城区突发恶性霍乱，饮水井与码头区病例激增。恐慌正在向周边驿站扩散，政府必须立刻拿出防疫方略。",
		"cond": "urban_epidemic", "partner": "", "weight": 12, "cooldown": 65,
		"a": "紧急拨款改造给排水管网并免费施药", "a_effect": "国库 -£11K · 卫生条件显著改善 · 忠诚派 +1.5万",
		"b": "派兵封锁港口与城区实行严厉检疫", "b_effect": "权威 -10 · 激进派 +1.5万 · 控制疫情蔓延",
		"c": "仅托教会医院劝募祈祷安抚", "c_effect": "虔信者好感 +2 · 伤亡与激进派显著上升",
		"kind_a": "cholera_sanitation_drive", "kind_b": "cholera_quarantine_cordon", "kind_c": "cholera_pray_only",
	},
	{
		"id": "urban_slums_crisis",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}铁皮贫民窟居住危机", "tag": "社会 · 城市化",
		"flavor": "“六户做工的家庭挤在同一间半地下砖屋里，屋檐滴水正好落在相邻的铁路货场上。”",
		"body": "大批农夫涌入{state}寻找高薪岗位，使原有市区住房严重超载，木棚与违建绵延数里，卫生与治安告急。",
		"cond": "industry_ge_4", "partner": "", "weight": 12, "cooldown": 56,
		"a": "拨付市政公屋补贴并整修道路供水", "a_effect": "国库 -£9K · 小市民/工会 +1 · 忠诚派 +1.2万",
		"b": "资助教会与慈善济贫院临时收容", "b_effect": "虔信者好感 +2 · 国库 -£4K · 激进派微降",
		"c": "下令市政警员强拆违章棚户清退闲杂", "c_effect": "地主/工业家 +1 · 激进派 +2.0万",
		"kind_a": "slum_municipal_housing", "kind_b": "slum_charitable_parish", "kind_c": "slum_evict_shanties",
	},
	{
		"id": "immigrant_entrepreneurs",
		"trigger_mode": "periodic", "category": "society",
		"title": "{state}外籍移民工坊欣欣向荣", "tag": "社会 · 移民红利",
		"flavor": "“他们虽然带着晦涩的乡音，却带来了崭新的制革工艺、印刷机与夜间小餐馆。”",
		"body": "近期迁往{state}的{culture}大规模移民潮带来了一批熟手技师与行商，正申请在当地筹办合伙工坊与信贷社团。本土行会则要求严加课税保护本地老字号。",
		"cond": "has_mass_migration", "partner": "", "weight": 15, "cooldown": 44,
		"a": "豁免新创移民商号首年牌照税", "a_effect": "私营投资池 +£12K · 工业家好感 +1 · 小市民好感 -1",
		"b": "加征外商行会特许税贴补本土作坊", "b_effect": "国库 +£8K · 小市民好感 +2 · 工业家好感 -1",
		"c": "授予以市民荣誉鼓励通婚与双语共融", "c_effect": "忠诚派 +1.5万 · 威望 +3 · 知识分子好感 +1",
		"kind_a": "mig_ent_tax_break", "kind_b": "mig_ent_guild_fee", "kind_c": "mig_ent_welcome_civic",
	},
	{
		"id": "yellow_press_sensation",
		"trigger_mode": "periodic", "category": "politics",
		"title": "黄色小报臆造宫闱与政坛秘闻", "tag": "政治 · 报业风潮",
		"flavor": "“当大字标题足够耸人听闻，真相有没有赶上清晨五点的印刷机早已无关紧要。”",
		"body": "伴随全国国民识字率跃升，通俗低价小报销量暴增。数家小报连载煽动性文章讽刺{leader}及内阁政务失当，引发朝野热议。",
		"cond": "literacy_ge_25", "partner": "", "weight": 12, "cooldown": 56,
		"a": "以诽谤公职名义重罚并吊销印照", "a_effect": "权威 -8 · 激进派 +1.4万 · 传统保守派称许",
		"b": "资助官方主流大报以事实长文回击", "b_effect": "国库 -£6K · 合法性 +4 · 知识分子好感 +1",
		"c": "一笑置之彰显维多利亚时代言论气度", "c_effect": "威望 +3 · 知识分子好感 +2",
		"kind_a": "press_libel_fine", "kind_b": "press_counter_editorial", "kind_c": "press_ignore_gossip",
	},
	{
		"id": "scientific_expedition",
		"trigger_mode": "periodic", "category": "society",
		"title": "皇家学会跨洲地质博物探险", "tag": "科技 · 科学发现",
		"flavor": "“几箱用蜡布裹紧的植物标本与地层岩芯，往往能重写大学十年的教材。”",
		"body": "{ig}联合地理学会发起资助倡议，计划派出包含博物学家与测绘工程师的远征队，系统普查高纬度地貌与稀有矿物成因。",
		"cond": "expedition_ready", "partner": "", "weight": 12, "cooldown": 72,
		"a": "以国家名义全额赞助地质博物远征", "a_effect": "国库 -£10K · 威望 +5 · 当前科研 +25% · 知识分子 +2",
		"b": "改由国内大学分摊经费先行测绘本土", "b_effect": "国库 -£4K · 当前科研 +12% · 知识分子 +1",
		"c": "时局维艰暂缓此类纯学术开支", "c_effect": "权威 +4 · 知识分子好感 -1",
		"kind_a": "exp_fund_survey", "kind_b": "exp_university_grant", "kind_c": "exp_decline",
	},
	{
		"id": "ig_leader_scandal",
		"trigger_mode": "periodic", "category": "politics",
		"title": "{ig}领袖酒后失言风暴", "tag": "政治 · 人物丑闻",
		"flavor": "“夜里私人俱乐部的笑话，第二天早上就印在议会反对党党鞭的演讲稿里。”",
		"body": "{ig}现任领袖{leader}昨晚在私人俱乐部中对平民阶层发表了极为轻蔑的言论，被潜伏记者原话刊出，立即引发政坛地震。",
		"cond": "always_politics", "partner": "", "weight": 12, "cooldown": 60,
		"a": "公开为{leader}辩护保住执政阵线", "a_effect": "{ig}好感 +2 · 合法性 -5 · 激进派 +1.5万",
		"b": "要求其公开致歉并划清内阁界线", "b_effect": "{ig}好感 -2 · 合法性 +5 · 忠诚派 +1.0万",
		"c": "私下买断版面压低后续舆论发酵", "c_effect": "国库 -£7K · 权威 -6",
		"kind_a": "scandal_back_leader", "kind_b": "scandal_distance_cabinet", "kind_c": "scandal_bribe_editors",
	},
	{
		"id": "military_maneuvers_debate",
		"trigger_mode": "periodic", "category": "politics",
		"title": "秋季大规模实弹演习之争", "tag": "军事 · 建军方针",
		"flavor": "“究竟是让士兵练习走正步，还是在泥泞里测试后膛线膛炮的射程？”",
		"body": "参谋总长呈请今秋动员{state}周边主力师团展开贴近实战的跨兵种合练；而财政司与部分文官则倾向缩减弹药损耗、办一场气势磅礴的首都阅兵。",
		"cond": "army_ge_6", "partner": "", "weight": 12, "cooldown": 60,
		"a": "批准贴近实战的后勤与实弹合练", "a_effect": "国库 -£8K · 武装力量好感 +2 · 威望 +4 · 科研 +10%",
		"b": "举办盛大阅兵鼓舞朝野尚武民心", "b_effect": "国库 -£5K · 威望 +3 · 忠诚派 +1.2万",
		"c": "缩减演习规模充实民用财政储备", "c_effect": "武装力量好感 -2 · 合法性 +3 · 权威 +4",
		"kind_a": "mil_general_staff_drill", "kind_b": "mil_parade_pageantry", "kind_c": "mil_trim_budget",
	},
	{
		"id": "diplomatic_incident_trade",
		"trigger_mode": "periodic", "category": "diplomacy",
		"title": "港务海关扣船贸易风波", "tag": "外交 · 通商摩擦",
		"flavor": "“海关总督的封印刚贴上舱门，领事馆的马车已经冲进了外务省院落。”",
		"body": "{partner}一艘满载工业品的商船在停靠我国口岸时因税则争议被地方海关扣留，对方公使发出最后通牒要求立即放行并赔礼道歉。",
		"cond": "has_neighbor", "partner": "neighbor", "weight": 12, "cooldown": 56,
		"a": "即刻放行船货并致歉息事宁人", "a_effect": "{partner}关系 +12 · 工业家好感 +1 · 武装力量好感 -1",
		"b": "坚持海关缉私主权加倍罚款", "b_effect": "{partner}关系 -12 · 国库 +£6K · 威望 +2 · 武装力量好感 +1",
		"c": "按国际海商惯例交第三国领事仲裁", "c_effect": "{partner}关系 +5 · 外交影响力 -8 · 合法性 +3",
		"kind_a": "dip_trade_apology", "kind_b": "dip_trade_retaliate", "kind_c": "dip_trade_arbitrate",
	},
	# ══════════════════════════════════════════════════════════════════════════
	# 四、鸦片危机与历史分歧事件链 (Opium Crisis & Alt-History Branches)
	# ══════════════════════════════════════════════════════════════════════════
	{
		"id": "opium_chi_crisis",
		"trigger_mode": "opium_manual", "category": "politics",
		"title": "英印烟土倾销与银荒危机", "tag": "大清国运 · 鸦片危机",
		"flavor": "“白银滚滚外流，兵丁吸食废弛；太常卿奏请严禁，而广东行商却力陈弛禁征税之利。”",
		"body": "近年来不列颠东印度公司向粤海口岸倾销海量鸦片，致使白银日蹙、银贵钱贱、营伍疲敝。军机处与各省督抚分作严禁派与弛禁派，皇帝须裁决大清国运走向。",
		"cond": "opium_manual", "partner": "", "weight": 0, "cooldown": 9999,
		"a": "钦命林则徐南下禁烟 · 虎门销烟", "a_effect": "开启【禁烟御侮】抗争 · 激怒英伦商团 · 威望 +6 · 忠诚派 +2万",
		"b": "采纳弛禁派奏议 · 准予纳关税合法贸易", "b_effect": "避开战端保香港 · 烟毒爆发(产能 -12%/税耗 +10%/漏银/军力 -20%/激进派飙升)",
		"c": "暂行官营专卖税捐 · 暗中限销观望", "c_effect": "中度烟毒(约半数惩戒) · 国库 +£10K · 英国关系 -10 · 保留重禁退路",
		"kind_a": "opium_chi_ban", "kind_b": "opium_chi_appease", "kind_c": "opium_chi_monopoly",
	},
	{
		"id": "opium_chi_gbr_war_ultimatum",
		"trigger_mode": "opium_manual", "category": "diplomacy",
		"title": "远东舰队兵临粤海 · 维多利亚最后通牒", "tag": "历史抉择 · 鸦片战争",
		"flavor": "“三十艘武装风帆炮舰已下锚珠江口，大英全权公使在甲板上摆好了割港通商条约与宣战书。”",
		"body": "{partner}以保护商务与侨民安全为由悍然派舰北上，要求赔款开埠并割让广东东部深港岛屿『香港』作为永久条约港。",
		"cond": "opium_manual", "partner": "", "weight": 0, "cooldown": 9999,
		"a": "绝不割地屈膝！调集粤闽防军迎战御侮", "a_effect": "大清-不列颠正式进入外交博弈并开战 · 忠诚派 +3万 · 威望 +8",
		"b": "忍辱退让签城下约 · 割让香港开埠息兵", "b_effect": "立即割让【英属香港】1省条约港 · 赔款£1.8万 · 激进派大增 · 威望 -10",
		"kind_a": "opium_chi_resist_war", "kind_b": "opium_chi_sign_nanjing",
	},
	{
		"id": "opium_chi_gbr_backed_down",
		"trigger_mode": "opium_manual", "category": "diplomacy",
		"title": "伦敦议会谴责烟土贸易 · 英伦放弃攻华", "tag": "历史分歧 · 和平退兵",
		"flavor": "“威斯敏斯特传回急报：下院反战议员以不道德贸易罪名否决了远征军费，东方舰队起锚折返。”",
		"body": "{partner}自由派与教会人士在议会联手阻击军费拨款，伦敦内阁训令远征舰队撤出珠江口并重申尊重粤海关禁令。大清免除了一场近代国门之劫。",
		"cond": "opium_manual", "partner": "", "weight": 0, "cooldown": 9999,
		"a": "重申虎门严禁通谕 · 趁势整军理政", "a_effect": "香港保全且免战火 · 烟毒清零 · 威望 +12 · 英国关系 +15",
		"b": "趁英使示好重订公正商约 · 禁烟并扩大正当货贸", "b_effect": "香港保全 · 国库 +£12K · 英国关系 +25 · 工业家好感 +1",
		"kind_a": "opium_chi_celebrate_ban", "kind_b": "opium_chi_open_normal_trade",
	},
	{
		"id": "opium_gbr_crisis",
		"trigger_mode": "opium_manual", "category": "diplomacy",
		"title": "大清虎门销烟 · 东印度商团请兵东征", "tag": "帝国商权 · 鸦片风云",
		"flavor": "“伦敦东印度大厅里群情激愤，而下院和平派正举着《商业道德论》怒斥炮舰政策。”",
		"body": "{partner}钦差严厉收缴并销毁了英国商馆积存鸦片，粤海贸易陷入冻结。首相府须在『炮舰夺取香港开埠』与『顺应议会反战撤军』之间做出历史性决断。",
		"cond": "opium_manual", "partner": "", "weight": 0, "cooldown": 9999,
		"a": "派遣远征舰队！夺取【香港】作永久条约港", "a_effect": "对大清发起【夺取香港条约港】博弈与战争 · 恶名 +8 · 武装力量好感 +2",
		"b": "顺应议会反战派 · 放弃攻华转向正当通商", "b_effect": "恶名 0 · 大清关系 +35 · 放弃香港争端 · 东印度商税退赔£1.2万",
		"c": "舰队陈兵外海施压 · 试探迫签商约", "c_effect": "若清廷退让可夺得【香港】或获赔£1.5万 · 若强硬拒签则转为开战",
		"kind_a": "opium_gbr_launch_war", "kind_b": "opium_gbr_abandon_war", "kind_c": "opium_gbr_gunboat_treaty",
	},
	{
		"id": "opium_chi_victory_ban",
		"trigger_mode": "opium_manual", "category": "politics",
		"title": "海疆安澜 · 五载销烟肃清积弊", "tag": "大清复兴 · 烟毒肃清",
		"flavor": "“海关铜钟长鸣，外流白银回流国库，整饬后的营伍与新学堂初见气象。”",
		"body": "历经五年严防死守与缉私整顿，鸦片烟毒已在大清境内彻底肃清，通商港埠重归正轨，朝野上下为之振奋。",
		"cond": "opium_manual", "partner": "", "weight": 0, "cooldown": 9999,
		"a": "勒石纪功颁诏天下 · 嘉奖保甲缉私功臣", "a_effect": "彻底清除烟毒 · 威望 +15 · 忠诚派 +3.5万 · 激进派 -3万 · 合法性 +6",
		"b": "将禁烟余款悉数拨入船政与新学经费", "b_effect": "彻底清除烟毒 · 国库 +£18K · 识字率 +0.8% · 知识分子好感 +2",
		"kind_a": "opium_chi_ban_triumph", "kind_b": "opium_chi_ban_reform",
	},
]


static func get_by_id(eid: String) -> Dictionary:
	for ev in EVENTS:
		if str(ev.get("id", "")) == eid:
			return ev
	return {}


# ── 条件与上下文解析 ──────────────────────────────────────────────────────────
static var _border_cache_sig: String = ""
static var _border_cache_set: Dictionary = {}


static func _player_border_countries(sim) -> Dictionary:
	var sig: String = "%d|%s|%d|%d" % [sim.get_instance_id(), str(sim.player), int(sim.world_state_rev), sim.buildings.size()]
	if sig == _border_cache_sig:
		return _border_cache_set
	var out: Dictionary = {}
	var pl: String = str(sim.player)
	for rid in sim.buildings:
		if str(sim.owners.get(rid, "")) != pl:
			continue
		var rmeta: Dictionary = sim.regions_meta.get(rid, {})
		for nb in rmeta.get("neighbors", []):
			var no: String = str(sim.owners.get(str(nb), ""))
			if no != "" and no != pl:
				out[no] = true
	_border_cache_sig = sig
	_border_cache_set = out
	return out


static func borders_country(sim, cid: String) -> bool:
	return _player_border_countries(sim).has(cid)


static func credit_quality(sim) -> float:
	# 委托 sim 的真实实现（含违约记忆惩罚），本地副本曾缺 -8%/次违约。
	return sim.credit_quality()


static func _good_price(sim, good: String, default_v: float = 1.0) -> float:
	var prices = sim.world_prices
	if prices is Dictionary and prices.has(good):
		return float(prices[good])
	return default_v


static func _friendly_candidates(sim) -> Array:
	var out: Array = []
	var nbs: Dictionary = _player_border_countries(sim)
	for cid in nbs:
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c) or not sim.relations.has(c):
			continue
		if bool(sim.countries[c].get("decentralized", false)):
			continue
		if int(sim.relations[c]) >= 25:
			out.append(c)
	return out


static func _hostile_candidates(sim) -> Array:
	var out: Array = []
	var nbs: Dictionary = _player_border_countries(sim)
	for cid in nbs:
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c) or not sim.relations.has(c):
			continue
		if int(sim.relations[c]) <= -15:
			out.append(c)
	return out


static func _war_candidates(sim) -> Array:
	var out: Array = []
	var nbs: Dictionary = _player_border_countries(sim)
	var active_tgt: String = str(sim.conflict.state.get("target", "")) if sim.conflict != null else ""
	for cid in nbs:
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c) or not sim.relations.has(c):
			continue
		if bool(sim.countries[c].get("decentralized", false)):
			continue
		if int(sim.relations[c]) < -35 or active_tgt == c:
			if not sim.is_country_extinct(c):
				out.append(c)
	if active_tgt != "" and not (active_tgt in out) and sim.countries.has(active_tgt) and not bool(sim.countries[active_tgt].get("decentralized", false)) and not sim.is_country_extinct(active_tgt):
		if sim.borders_country(active_tgt) if sim.has_method("borders_country") else true:
			out.append(active_tgt)
	return out


static func _credit_neighbors(sim) -> Array:
	var out: Array = []
	var nbs: Dictionary = _player_border_countries(sim)
	for cid in nbs:
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c) or not sim.relations.has(c):
			continue
		if int(sim.relations[c]) < 10:
			continue
		var cm: Dictionary = sim.countries[c]
		var power: float = float(cm.get("gdp", 10.0)) + float(cm.get("prestige", 0.0)) * 0.2
		if power >= 40.0:
			out.append(c)
	return out


static func _advanced_neighbors(sim) -> Array:
	var out: Array = []
	for cid in sim.relations.keys():
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c):
			continue
		if int(sim.relations[c]) < 5:
			continue
		var cm: Dictionary = sim.countries[c]
		if float(cm.get("gdp", 10.0)) > float(sim.gdp) * 1.25 and not sim.is_country_extinct(c):
			out.append(c)
	return out


static func _any_neighbors(sim) -> Array:
	var out: Array = []
	var nbs: Dictionary = _player_border_countries(sim)
	for cid in nbs:
		var c: String = str(cid)
		if c == sim.player or not sim.countries.has(c) or not sim.relations.has(c):
			continue
		if bool(sim.countries[c].get("decentralized", false)):
			continue
		out.append(c)
	return out


static func _has_any_mine(sim) -> bool:
	for rid_v in sim.buildings:
		if str(sim.owners.get(str(rid_v), "")) != sim.player:
			continue
		var bm: Dictionary = sim.buildings[rid_v]
		for m_id in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_mine", "silver_mine"]:
			if int(bm.get(m_id, 0)) > 0:
				return true
	return false


static func _has_low_sol_city(sim) -> bool:
	for rid_v in sim.buildings:
		var rid: String = str(rid_v)
		if str(sim.owners.get(rid, "")) != sim.player:
			continue
		var sol_v: float = float(sim.region_pops.get(rid, {}).get("sol", sim.sol))
		var urb: int = int(sim.buildings[rid_v].get("urban_center", 0))
		if urb >= 1 and sol_v < 11.0:
			return true
	return sim.industry_levels() >= 4 and sim.sol < 9.8


static func cond_ok(sim, ev: Dictionary) -> bool:
	match str(ev.get("cond", "always")):
		"credit_top":
			return credit_quality(sim) >= 0.85 and int(sim.get("credit_top_weeks")) >= 52 and not _friendly_candidates(sim).is_empty()
		"neighbor_credit_top":
			return not _credit_neighbors(sim).is_empty()
		"hostile_neighbor":
			return not _hostile_candidates(sim).is_empty()
		"war_neighbor":
			return not _war_candidates(sim).is_empty()
		"grain_shortage":
			return _good_price(sim, "grain", 20.0) / 20.0 >= 1.22
		"labor_unrest":
			return sim.industry_levels() >= 4 and sim.radicals > sim.population * 160000.0
		"colonial_contest":
			return not sim.colonies.is_empty()
		"suffrage_pressure":
			return sim.literacy >= 42.0 and sim.legitimacy() < 60
		"industrial_high":
			return sim.industry_levels() >= 8
		"debt_high":
			return float(sim.bond_debt) >= float(sim.credit_limit) * 0.55
		"tech_behind":
			return sim.completed_tech.size() <= 12 and not _advanced_neighbors(sim).is_empty()
		"minority_tension":
			return float(sim.get("ethnic_tension_avg")) >= 0.26
		"harvest_peak":
			# 热带首都被 yield 公式钳在 ~1.047，1.10 阈值使其永不可达。
			return sim.agricultural_yield_factor(sim.capital_region()) >= 1.04
		"sol_low":
			return sim.sol < 8.6
		"colonial_tension":
			return not sim.colonies.is_empty()
		"law_active":
			return str(sim.reform) != "" and Data.LAWS.has(str(sim.reform))
		"election_active":
			var el: Dictionary = sim.get("election") if sim.get("election") is Dictionary else {}
			return bool(el.get("active", false)) and not sim.parties.is_empty()
		"has_rail":
			return sim.week >= 20 and sim.building_count("rail") >= 1
		"has_mine":
			return sim.week >= 20 and _has_any_mine(sim)
		"industry_ge_6":
			return sim.week >= 20 and sim.industry_levels() >= 6
		"industry_ge_4":
			return sim.week >= 20 and sim.industry_levels() >= 4
		"urban_epidemic":
			return sim.week >= 20 and _has_low_sol_city(sim)
		"has_mass_migration":
			return sim.week >= 20 and not sim.mass_migrations.is_empty()
		"literacy_ge_25":
			return sim.week >= 20 and sim.literacy >= 25.0
		"expedition_ready":
			return sim.week >= 20 and sim.building_count("university") >= 1 and sim.treasury >= 25000.0
		"always_politics":
			return sim.week >= 20
		"army_ge_6":
			return sim.week >= 20 and sim.army >= 6
		"has_neighbor":
			return sim.week >= 20 and not _any_neighbors(sim).is_empty()
		"opium_manual":
			return false
		"always":
			return true
	return false


static func partner_for(sim, ev: Dictionary) -> String:
	match str(ev.get("partner", "")):
		"friendly":
			var f: Array = _friendly_candidates(sim)
			return str(f[0]) if not f.is_empty() else ""
		"hostile":
			var h: Array = _hostile_candidates(sim)
			return str(h[0]) if not h.is_empty() else ""
		"war_neighbor":
			var w: Array = _war_candidates(sim)
			return str(w[0]) if not w.is_empty() else ""
		"credit_neighbor":
			var c: Array = _credit_neighbors(sim)
			return str(c[0]) if not c.is_empty() else ""
		"advanced":
			var a: Array = _advanced_neighbors(sim)
			return str(a[0]) if not a.is_empty() else ""
		"neighbor":
			var n: Array = _any_neighbors(sim)
			return str(n[0]) if not n.is_empty() else ""
		"rival":
			for cid2 in sim.relations.keys():
				if int(sim.relations[cid2]) <= -10 and sim.countries.has(str(cid2)) and not sim.is_country_extinct(str(cid2)):
					return str(cid2)
			return ""
	return ""


static func _pick_context_state(sim, ev: Dictionary) -> String:
	var cond: String = str(ev.get("cond", ""))
	var eid: String = str(ev.get("id", ""))
	if (cond == "has_mass_migration" or eid == "immigrant_entrepreneurs") and not sim.mass_migrations.is_empty():
		var wrid: String = str(sim.mass_migrations[0].get("target_region", ""))
		if wrid != "" and sim.regions_meta.has(wrid):
			return wrid
	var best_rid: String = ""
	var best_sc: float = -1e9
	for rid_v in sim.buildings:
		var rid: String = str(rid_v)
		if str(sim.owners.get(rid, "")) != sim.player:
			continue
		var bm: Dictionary = sim.buildings[rid_v]
		var sc: float = 0.0
		if cond == "has_rail":
			sc = float(bm.get("rail", 0)) * 100.0 + float(bm.get("urban_center", 0))
		elif cond == "has_mine":
			for m_id in ["coal", "iron", "copper", "lead_mine", "sulfur_mine", "gold_mine", "silver_mine"]:
				sc += float(bm.get(m_id, 0)) * 100.0
		elif cond in ["urban_epidemic", "sol_low"]:
			var r_sol: float = float(sim.region_pops.get(rid, {}).get("sol", sim.sol))
			sc = (25.0 - r_sol) * 10.0 + float(bm.get("urban_center", 0)) * 5.0
		elif cond == "minority_tension":
			sc = float(sim.ethnic_tension.get(rid, 0.0)) * 100.0
		else:
			var ind_sum: int = int(bm.get("textile", 0)) + int(bm.get("steel", 0)) + int(bm.get("tools", 0)) + int(bm.get("urban_center", 0)) + int(bm.get("rail", 0))
			sc = float(ind_sum) * 10.0 + float(sim.region_gdp.get(rid, 0.0)) * 0.0001
		if sc > best_sc:
			best_sc = sc
			best_rid = rid
	if best_rid == "":
		best_rid = sim.capital_region()
	return best_rid


static func _pick_law_igs(sim, law_id: String) -> Dictionary:
	var best_sup: String = ""
	var best_sup_w: float = -1.0
	var best_opp: String = ""
	var best_opp_w: float = -1.0
	for g in Data.GROUPS:
		var gn: String = str(g.name)
		var clout_v: float = float(sim.effective_group_clout(gn))
		var st: float = PoliticsEngine.law_stance(law_id, gn, sim) if law_id != "" else 0.0
		if st > 0.05:
			var w: float = clout_v * (1.2 if gn in sim.government_igs else 1.0)
			if w > best_sup_w:
				best_sup_w = w
				best_sup = gn
		elif st < -0.05:
			var w2: float = clout_v * (1.2 if gn in sim.government_igs else 1.0)
			if w2 > best_opp_w:
				best_opp_w = w2
				best_opp = gn
	if best_sup == "":
		best_sup = str(sim.government_igs[0]) if not sim.government_igs.is_empty() else "工业家"
	if best_opp == "":
		for g2 in Data.GROUPS:
			var gn2: String = str(g2.name)
			if gn2 != best_sup:
				best_opp = gn2
				break
		if best_opp == "":
			best_opp = "地主"
	var ld: Dictionary = sim.ig_leaders.get(best_sup, {})
	var ld_name: String = str(ld.get("name", ""))
	if ld_name == "":
		ld_name = str(sim.ruler.get("name", "执政大臣"))
	return {"ig": best_sup, "opp_ig": best_opp, "leader": ld_name}


static func _pick_ig_leader_context(sim) -> Dictionary:
	var best_ig: String = str(sim.government_igs[0]) if not sim.government_igs.is_empty() else "工业家"
	var best_clout: int = -1
	for g in Data.GROUPS:
		var gn: String = str(g.name)
		var cw: int = int(sim.effective_group_clout(gn))
		if sim.ig_leaders.has(gn) and cw > best_clout:
			best_clout = cw
			best_ig = gn
	var ld: Dictionary = sim.ig_leaders.get(best_ig, {})
	var ld_name: String = str(ld.get("name", ""))
	if ld_name == "":
		ld_name = str(sim.ruler.get("name", "执政领袖"))
	return {"ig": best_ig, "leader": ld_name}


static func _pick_election_party(sim) -> Dictionary:
	var parties: Array = sim.parties if sim.parties is Array else []
	if parties.is_empty():
		return {"party_id": "", "party_name": "执政联盟"}
	# 取非执政的最大党（原本按周/事件序号取模会随机指到任意党，与文案
	# "政府宣传署力挺『{party}』澄清" 的语义矛盾）。
	var best: Dictionary = {}
	var best_m: float = -1.0
	for p_v in parties:
		var p: Dictionary = p_v if (p_v is Dictionary) else {}
		# 跳过执政党（"gov_party"），在野党中按动量+势力取最大者。
		if str(p.get("id", "")) == "gov_party" or bool(p.get("in_gov", false)):
			continue
		var m: float = float(p.get("momentum", 0.0)) + float(p.get("clout", 0.0))
		if m > best_m:
			best_m = m
			best = p
	if best.is_empty():
		best = parties[0]
	return {"party_id": str(best.get("id", "")), "party_name": str(best.get("name", "联合党"))}


static func _sub_placeholders(text: String, reps: Dictionary) -> String:
	var out: String = text
	for k in reps:
		out = out.replace("{" + str(k) + "}", str(reps[k]))
	return out


static func build_payload(sim, chosen: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var partner: String = str(ctx.get("partner_cid", ""))
	if partner == "":
		partner = partner_for(sim, chosen)
	var pname: String = sim.country_name(partner) if partner != "" else "邻国"

	var state_id: String = str(ctx.get("state_id", ""))
	if state_id == "":
		state_id = _pick_context_state(sim, chosen)
	var state_name: String = str(sim.regions_meta.get(state_id, {}).get("name", "首都"))

	var law_id: String = str(ctx.get("law_id", sim.reform))
	var law_name: String = str(Data.LAWS.get(law_id, {}).get("name", "现行法案"))

	var ig_ctx: Dictionary = _pick_law_igs(sim, law_id) if law_id != "" else _pick_ig_leader_context(sim)
	var ig_name: String = str(ctx.get("ig_name", ig_ctx.get("ig", "工业家")))
	var opp_ig_name: String = str(ctx.get("opp_ig_name", ig_ctx.get("opp_ig", "地主")))
	var leader_name: String = str(ctx.get("leader_name", ig_ctx.get("leader", str(sim.ruler.get("name", "执政大臣")))))

	var p_ctx: Dictionary = _pick_election_party(sim)
	var party_id: String = str(ctx.get("party_id", p_ctx.get("party_id", "")))
	var party_name: String = str(ctx.get("party_name", p_ctx.get("party_name", "执政联盟")))

	var cul_name: String = str(ctx.get("culture", ""))
	if cul_name == "" and not sim.mass_migrations.is_empty():
		var w0: Dictionary = sim.mass_migrations[0]
		cul_name = str(w0.get("culture_zh", ""))
		if cul_name == "":
			cul_name = Data.culture_name(str(w0.get("culture", "")))
	if cul_name == "":
		cul_name = "海外定居者"

	var good_name: String = str(ctx.get("good", ""))
	if good_name == "":
		var top_ratio: float = 0.0
		for gid_v in sim.goods:
			var g_m: Dictionary = sim.goods[gid_v]
			var ratio_v: float = float(g_m.get("price", 20.0)) / maxf(1.0, float(g_m.get("base", 20.0)))
			if ratio_v > top_ratio:
				top_ratio = ratio_v
				good_name = str(Data.GOODS.get(str(gid_v), {}).get("name", "谷物"))
	if good_name == "":
		good_name = "谷物"

	var reps: Dictionary = {
		"country": sim.country_name(sim.player),
		"partner": pname,
		"state": state_name,
		"law": law_name,
		"ig": ig_name,
		"opp_ig": opp_ig_name,
		"leader": leader_name,
		"party": party_name,
		"good": good_name,
		"culture": cul_name,
	}

	var payload: Dictionary = {
		"id": str(chosen.get("id", "")),
		"category": str(chosen.get("category", "society")),
		"title": _sub_placeholders(str(chosen.get("title", "")), reps),
		"tag": _sub_placeholders(str(chosen.get("tag", "")), reps),
		"flavor": _sub_placeholders(str(chosen.get("flavor", "")), reps),
		"body": _sub_placeholders(str(chosen.get("body", "")), reps),
		"a": _sub_placeholders(str(chosen.get("a", "")), reps),
		"a_effect": _sub_placeholders(str(chosen.get("a_effect", "")), reps),
		"b": _sub_placeholders(str(chosen.get("b", "")), reps),
		"b_effect": _sub_placeholders(str(chosen.get("b_effect", "")), reps),
		"partner_cid": partner,
		"partner_name": pname,
		"state_id": state_id,
		"law_id": law_id,
		"ig_name": ig_name,
		"opp_ig_name": opp_ig_name,
		"party_id": party_id,
	}
	if chosen.has("c") and str(chosen.get("c", "")) != "":
		payload["c"] = _sub_placeholders(str(chosen.get("c", "")), reps)
		payload["c_effect"] = _sub_placeholders(str(chosen.get("c_effect", "")), reps)
	return payload


# ── 效果执行辅助 ──────────────────────────────────────────────────────────────
static func _add_enactment_bonus(sim, delta: float) -> void:
	sim.reform_enactment_bonus = clampf(float(sim.reform_enactment_bonus) + delta, -20.0, 35.0)


static func _add_law_progress_frac(sim, frac: float) -> void:
	if sim.reform == "" or not Data.LAWS.has(sim.reform):
		return
	var stage_len: float = PoliticsEngine.law_stage_weeks(sim.reform)
	var raw_law_weeks: float = float(Data.LAWS[sim.reform].get("weeks", 18.0))
	var max_safe: float = minf(stage_len * 0.92, raw_law_weeks * 0.92)
	sim.reform_progress = clampf(float(sim.reform_progress) + stage_len * frac, 0.0, max_safe)


static func _grant_tech_boost(sim, frac: float) -> void:
	if sim.research != "" and Data.TECHS.has(sim.research):
		var eff_cost: float = maxf(10.0, sim.tech_effective_cost(sim.research))
		var raw_cost: float = float(Data.TECHS[sim.research].get("cost", 100.0))
		var max_safe: float = minf(eff_cost * 0.96, raw_cost * 2.4)
		sim.research_progress = minf(max_safe, float(sim.research_progress) + eff_cost * frac)
		return
	for era_want in [1, 2, 3, 4, 5]:
		for tid in Data.TECHS:
			if tid in sim.completed_tech:
				continue
			if int(Data.TECHS[tid].get("era", 1)) != era_want:
				continue
			var eff_c: float = maxf(10.0, sim.tech_effective_cost(tid))
			sim.tech_spread_progress[tid] = minf(eff_c * 0.92, float(sim.tech_spread_progress.get(tid, 0.0)) + eff_c * frac)
			return


static func _shift_party_momentum(sim, party_id: String, delta: float) -> void:
	if not (sim.election is Dictionary):
		return
	var el: Dictionary = sim.election
	var mom: Dictionary = el.get("momentum", {})
	if party_id == "gov_party":
		for p in sim.parties:
			if bool(p.get("in_gov", false)):
				var pid: String = str(p.get("id", ""))
				mom[pid] = clampf(float(mom.get(pid, 0.0)) + delta, -30.0, 40.0)
	elif party_id != "":
		mom[party_id] = clampf(float(mom.get(party_id, 0.0)) + delta, -30.0, 40.0)
	el["momentum"] = mom
	sim.election = el
	PoliticsEngine.refresh_parties(sim)


static func _shift_prestige(sim, delta: float) -> void:
	sim.prestige_bonus = float(sim.prestige_bonus) + delta
	sim.prestige = maxf(0.0, float(sim.prestige) + delta)


static func _shift_authority(sim, delta: float) -> void:
	sim.authority = clampf(float(sim.authority) + delta, 0.0, 100.0)


# ── 效果执行 ──────────────────────────────────────────────────────────────────
static func apply(sim, ev: Dictionary, option: int) -> void:
	var kind_key: String = "kind_a" if option == 0 else ("kind_b" if option == 1 else "kind_c")
	var kind: String = str(ev.get(kind_key, "none"))
	var partner: String = str(ev.get("partner_cid", ""))
	var ig_n: String = str(ev.get("ig_name", "工业家"))
	var opp_ig: String = str(ev.get("opp_ig_name", "地主"))
	var party_id: String = str(ev.get("party_id", ""))
	var state_id: String = str(ev.get("state_id", ""))
	match kind:
		# ── 原有 15 事件核心效果（含 3 选项扩充）──
		"grant_investment_right":
			if partner != "":
				sim.grant_investment_right(partner, 260)
				sim.shift_relation(partner, 12)
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("地主", -1)
		"decline_investment":
			if partner != "":
				sim.shift_relation(partner, -8)
			sim.shift_group_approval("地主", 1)
			sim.shift_group_approval("工业家", -1)
		"request_investment_right":
			if partner != "":
				var ok: bool = sim.request_investment_right(partner)
				if ok:
					sim.shift_relation(partner, 8)
					sim.shift_group_approval("工业家", 1)
				else:
					sim.shift_relation(partner, -4)
					sim.shift_group_approval("工业家", -1)
		"joint_bond_underwrite":
			sim.investment_pool += 12000.0
			_shift_authority(sim, -6.0)
			if partner != "":
				sim.shift_relation(partner, 6)
			sim.shift_group_approval("工业家", 1)
		"border_commission":
			if partner != "":
				sim.shift_relation(partner, 14)
			sim.shift_group_approval("武装力量", -1)
			sim.shift_group_approval("知识分子", 1)
		"border_harden":
			if partner != "":
				sim.shift_relation(partner, -14)
			sim.shift_group_approval("武装力量", 2)
			_shift_prestige(sim, 3.0)
		"border_joint_patrol":
			if partner != "":
				sim.shift_relation(partner, 6)
			_shift_authority(sim, -6.0)
			sim.infamy = maxf(0.0, float(sim.infamy) - 1.0)
		"refugee_accept":
			sim.add_population_m(0.05)
			sim.radicals += sim.population * 12000.0
			if partner != "":
				sim.shift_relation(partner, 8)
			sim.shift_group_approval("知识分子", 1)
			sim.shift_group_approval("小市民", -1)
		"refugee_reject":
			if partner != "":
				sim.shift_relation(partner, -10)
			sim.shift_group_approval("小市民", 1)
			sim.shift_group_approval("知识分子", -1)
		"refugee_skilled_quota":
			sim.add_population_m(0.025)
			_shift_authority(sim, -6.0)
			sim.shift_group_approval("工业家", 1)
		"open_grain_import":
			sim.apply_sol_pressure("grain_import", 26, 1.0, 0.94, 0.0)
			sim.shift_group_approval("地主", -2)
			sim.shift_group_approval("工会", 1)
		"keep_grain_tariff":
			sim.shift_group_approval("地主", 2)
			sim.shift_group_approval("工会", -2)
			sim.apply_sol_pressure("grain_tariff", 26, 1.0, 1.03, 0.0)
		"grain_public_soup":
			sim.treasury -= 8000.0
			sim.shift_group_approval("虔信者", 2)
			sim.radicals = maxf(0.0, sim.radicals - 15000.0)
		"labor_negotiate":
			sim.shift_group_approval("工会", 3)
			sim.shift_group_approval("工业家", -2)
			sim.radicals = maxf(0.0, sim.radicals - sim.population * 30000.0)
			sim.apply_sol_pressure("labor_deal", 26, 1.0, 1.02, 0.0)
		"labor_suppress":
			sim.shift_group_approval("工业家", 2)
			sim.shift_group_approval("工会", -4)
			sim.radicals += sim.population * 45000.0
		"labor_arbitrate":
			sim.shift_group_approval("工会", 1)
			sim.shift_group_approval("工业家", -1)
			_shift_authority(sim, -8.0)
			sim.radicals = maxf(0.0, sim.radicals - sim.population * 16000.0)
		"colonial_partition":
			if partner != "":
				sim.shift_relation(partner, 10)
			sim.shift_group_approval("武装力量", -1)
			for rid in sim.colonies.keys():
				sim.colonial_tension[rid] = maxf(0.0, float(sim.colonial_tension.get(rid, 0.0)) - 8.0)
		"colonial_exclusive":
			if partner != "":
				sim.shift_relation(partner, -10)
			sim.shift_group_approval("武装力量", 2)
			_shift_prestige(sim, 4.0)
		"colonial_congress_note":
			sim.influence = maxf(0.0, sim.influence - 10.0)
			_shift_prestige(sim, 2.0)
			if partner != "":
				sim.shift_relation(partner, 4)
		"reform_promise":
			sim.shift_group_approval("知识分子", 2)
			sim.shift_group_approval("小市民", 1)
			sim.shift_group_approval("地主", -1)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 3.0, -15.0, 15.0)
		"reform_refuse":
			sim.shift_group_approval("地主", 1)
			sim.shift_group_approval("虔信者", 1)
			sim.radicals += sim.population * 28000.0
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) - 3.0, -15.0, 15.0)
		"reform_municipal_step":
			sim.shift_group_approval("小市民", 2)
			sim.loyalists += 15000.0
			_shift_authority(sim, -6.0)
		"safety_law":
			sim.shift_group_approval("工会", 2)
			sim.shift_group_approval("工业家", -2)
			sim.apply_sol_pressure("safety_law", 52, 1.0, 1.015, 0.01)
		"lax_safety":
			sim.shift_group_approval("工业家", 2)
			sim.shift_group_approval("工会", -2)
			sim.radicals += sim.population * 15000.0
		"safety_compensation_fund":
			sim.treasury -= 5000.0
			sim.shift_group_approval("工会", 1)
			sim.radicals = maxf(0.0, sim.radicals - 8000.0)
		"austerity_pledge":
			sim.credit_limit_mult = sim.credit_limit_mult * 1.12
			sim.shift_group_approval("工业家", -1)
			sim.shift_group_approval("工会", -1)
		"debt_defiance":
			sim.credit_limit_mult = sim.credit_limit_mult * 0.90
			sim.shift_group_approval("工业家", 1)
			_shift_prestige(sim, 2.0)
		"bond_conversion":
			sim.credit_limit_mult = sim.credit_limit_mult * 1.06
			_shift_authority(sim, -8.0)
			sim.treasury -= 6000.0
		"tech_mission":
			if partner != "":
				sim.shift_relation(partner, 8)
			sim.influence = maxf(0.0, sim.influence - 12.0)
			_grant_tech_boost(sim, 0.22)
			sim.shift_group_approval("知识分子", 2)
		"self_reliance":
			sim.shift_group_approval("知识分子", -1)
			sim.shift_group_approval("武装力量", 1)
		"tech_recruit_engineers":
			sim.treasury -= 9000.0
			_grant_tech_boost(sim, 0.28)
			sim.shift_group_approval("知识分子", 2)
		"minority_autonomy":
			sim.shift_group_approval("知识分子", 2)
			sim.shift_group_approval("地主", -1)
			for rid_calm in sim.region_pops.keys():
				var rp_calm: Dictionary = sim.region_pops[rid_calm]
				rp_calm["conciliate_weeks"] = int(rp_calm.get("conciliate_weeks", 0)) + 26
			# separatist_movements 无需手清：conciliate 标记会让周重算在一两周内自然解散。
		"minority_refuse":
			sim.shift_group_approval("地主", 1)
			sim.shift_group_approval("虔信者", 1)
			for rid_ag in sim.region_pops.keys():
				var rp_ag: Dictionary = sim.region_pops[rid_ag]
				rp_ag["agitate_weeks"] = int(rp_ag.get("agitate_weeks", 0)) + 26
		"minority_cultural_charter":
			_shift_authority(sim, -6.0)
			sim.shift_group_approval("虔信者", 1)
			for rid_char in sim.region_pops.keys():
				var rp_ch: Dictionary = sim.region_pops[rid_char]
				rp_ch["conciliate_weeks"] = int(rp_ch.get("conciliate_weeks", 0)) + 10
		"export_surplus":
			sim.treasury += 8000.0
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("地主", -1)
			sim.apply_sol_pressure("grain_export", 13, 1.0, 1.02, 0.0)
		"reserve_grain":
			sim.shift_group_approval("乡村民众", 1)
			sim.shift_group_approval("工业家", -1)
			sim.apply_sol_pressure("grain_reserve", 26, 1.0, 0.98, 0.0)
		"harvest_tax_rebate":
			sim.loyalists += 18000.0
			sim.shift_group_approval("乡村民众", 2)
			_shift_authority(sim, -5.0)
		"migrant_support":
			sim.treasury -= 5000.0
			sim.shift_group_approval("乡村民众", 1)
			sim.shift_group_approval("工会", 1)
			sim.apply_sol_pressure("migrant_support", 26, 1.02, 1.0, 0.0)
		"laissez_faire":
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("工会", -1)
		"migrant_homestead_land":
			_shift_authority(sim, -6.0)
			sim.shift_group_approval("乡村民众", 2)
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)
		"colonial_suppress":
			sim.treasury -= 3000.0
			sim.manpower_pool = maxf(0.0, sim.manpower_pool - 800.0)
			sim.shift_group_approval("武装力量", 2)
			_shift_prestige(sim, 2.0)
			var sup_rid: String = str(ev.get("region_id", ""))
			if sup_rid != "" and sim.colonies.has(sup_rid):
				sim.colonial_tension[sup_rid] = maxf(0.0, float(sim.colonial_tension.get(sup_rid, 0.0)) - 25.0)
			else:
				for rid3 in sim.colonies.keys():
					sim.colonial_tension[rid3] = maxf(0.0, float(sim.colonial_tension.get(rid3, 0.0)) - 15.0)
		"colonial_negotiate":
			sim.treasury -= 6000.0
			sim.shift_group_approval("武装力量", -1)
			sim.shift_group_approval("知识分子", 1)
			for rid4 in sim.colonies.keys():
				sim.colonial_tension[rid4] = maxf(0.0, float(sim.colonial_tension.get(rid4, 0.0)) - 30.0)

		# ── 立法推进事件 (Advance) ──
		"law_adv_compromise":
			_add_enactment_bonus(sim, 12.0)
			sim.shift_group_approval(ig_n, 2)
			_shift_authority(sim, -10.0)
		"law_adv_push_pure":
			_add_enactment_bonus(sim, 18.0)
			sim.shift_group_approval(opp_ig, -2)
			sim.radicals += 12000.0
		"law_adv_pamphlets":
			_add_enactment_bonus(sim, 15.0)
			sim.treasury -= 8000.0
			sim.loyalists += 10000.0
		"law_adv_press_fast":
			_add_enactment_bonus(sim, 14.0)
			_add_law_progress_frac(sim, 0.22)
			_shift_prestige(sim, 2.0)
		"law_adv_press_cautious":
			_add_enactment_bonus(sim, 8.0)
			sim.shift_group_approval(opp_ig, 1)
			sim.radicals = maxf(0.0, sim.radicals - 8000.0)
		"law_adv_report_pub":
			_add_enactment_bonus(sim, 15.0)
			_grant_tech_boost(sim, 0.08)
			_shift_authority(sim, -8.0)
		"law_adv_report_fund":
			_add_enactment_bonus(sim, 10.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
			sim.treasury -= 7000.0
		"law_adv_report_quiet":
			_add_enactment_bonus(sim, 6.0)
			sim.shift_group_approval(ig_n, 1)
		"law_adv_grant":
			_add_enactment_bonus(sim, 20.0)
			sim.treasury -= 10000.0
			sim.loyalists += 8000.0
		"law_adv_patronage":
			_add_enactment_bonus(sim, 15.0)
			_shift_authority(sim, -14.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 5.0, -15.0, 15.0)
		"law_adv_refuse_bribe":
			_add_enactment_bonus(sim, 4.0)
			_shift_prestige(sim, 4.0)
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)
		"law_adv_rally_welcome":
			_add_enactment_bonus(sim, 14.0)
			sim.shift_group_approval(ig_n, 2)
			sim.shift_group_approval(opp_ig, -2)
		"law_adv_rally_neutral":
			_add_enactment_bonus(sim, 8.0)
			sim.loyalists += 10000.0
		"law_adv_rally_disperse":
			_add_enactment_bonus(sim, -4.0)
			_shift_authority(sim, 8.0)
			sim.shift_group_approval(opp_ig, 2)
			sim.radicals += 12000.0

		# ── 立法辩论事件 (Debate) ──
		"law_deb_accept_amend":
			_add_enactment_bonus(sim, 12.0)
			sim.shift_group_approval(opp_ig, 2)
			sim.shift_group_approval(ig_n, -1)
		"law_deb_hold_firm":
			_add_enactment_bonus(sim, 6.0)
			sim.shift_group_approval(ig_n, 2)
			sim.shift_group_approval(opp_ig, -2)
		"law_deb_cloture":
			_add_law_progress_frac(sim, 0.28)
			_shift_authority(sim, -15.0)
			sim.radicals += 15000.0
		"law_deb_jurists":
			_add_enactment_bonus(sim, 10.0)
			_shift_prestige(sim, 3.0)
			sim.treasury -= 9000.0
		"law_deb_supremacy":
			_add_enactment_bonus(sim, 8.0)
			_shift_authority(sim, -12.0)
			sim.shift_group_approval(opp_ig, -2)
		"law_deb_defer":
			_add_enactment_bonus(sim, -6.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 5.0, -15.0, 15.0)
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)
		"law_deb_enforce_line":
			_add_enactment_bonus(sim, 12.0)
			_shift_authority(sim, -14.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
		"law_deb_free_debate":
			_add_enactment_bonus(sim, -5.0)
			sim.shift_group_approval(ig_n, 1)
			sim.shift_group_approval(opp_ig, 1)
		"law_deb_rebuke":
			_add_enactment_bonus(sim, 10.0)
			sim.shift_group_approval(opp_ig, -3)
			_shift_prestige(sim, 2.0)
		"law_deb_fund_press":
			_add_enactment_bonus(sim, 12.0)
			sim.loyalists += 8000.0
			sim.treasury -= 7000.0
		"law_deb_ban_tracts":
			_add_enactment_bonus(sim, 6.0)
			_shift_authority(sim, -10.0)
			sim.radicals += 15000.0
		"law_deb_open_debate":
			_add_enactment_bonus(sim, -4.0)
			_grant_tech_boost(sim, 0.06)
			sim.radicals = maxf(0.0, sim.radicals - 6000.0)
		"law_deb_pro_experts":
			_add_enactment_bonus(sim, 10.0)
			sim.shift_group_approval(ig_n, 1)
			sim.treasury -= 6000.0
		"law_deb_equal_floor":
			_add_enactment_bonus(sim, -4.0)
			sim.shift_group_approval(opp_ig, 2)
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)

		# ── 立法停滞事件 (Stall) ──
		"law_stl_closure":
			sim.reform_stalls = maxi(0, int(sim.reform_stalls) - 1)
			_shift_authority(sim, -16.0)
			sim.radicals += 18000.0
		"law_stl_concessions":
			_add_enactment_bonus(sim, 8.0)
			sim.shift_group_approval(opp_ig, 1)
			sim.treasury -= 10000.0
		"law_stl_wait_out":
			_add_enactment_bonus(sim, -6.0)
			_shift_authority(sim, 6.0)
		"law_stl_prosecute":
			_add_enactment_bonus(sim, -8.0)
			_shift_prestige(sim, 4.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
		"law_stl_hush":
			_add_enactment_bonus(sim, 6.0)
			_shift_authority(sim, -12.0)
			sim.radicals += 20000.0
		"law_stl_counter":
			_add_enactment_bonus(sim, 4.0)
			sim.shift_group_approval(ig_n, 2)
			sim.shift_group_approval(opp_ig, -3)
		"law_stl_commissioner":
			_add_enactment_bonus(sim, 10.0)
			sim.reform_stalls = maxi(0, int(sim.reform_stalls) - 1)
			_shift_authority(sim, -10.0)
		"law_stl_drafting":
			_add_enactment_bonus(sim, 8.0)
			sim.treasury -= 9000.0
		"law_stl_yield_ministry":
			_add_enactment_bonus(sim, -8.0)
			sim.treasury += 5000.0
			sim.shift_group_approval(opp_ig, 1)
		"law_stl_phased":
			_add_enactment_bonus(sim, 6.0)
			sim.radicals = maxf(0.0, sim.radicals - 15000.0)
			sim.treasury -= 7000.0
		"law_stl_fiat":
			_add_enactment_bonus(sim, 10.0)
			sim.radicals += 22000.0
			sim.shift_group_approval(opp_ig, -2)
		"law_stl_pause":
			_add_enactment_bonus(sim, -10.0)
			sim.shift_group_approval(opp_ig, 2)
			sim.loyalists += 10000.0

		# ── 大选竞选事件 (Election) ──
		"elec_defend_party":
			_shift_party_momentum(sim, party_id, 14.0)
			_shift_authority(sim, -10.0)
			sim.radicals += 10000.0
		"elec_stay_neutral":
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 5.0, -15.0, 15.0)
			_shift_prestige(sim, 3.0)
			sim.radicals = maxf(0.0, sim.radicals - 10000.0)
		"elec_amplify_attack":
			_shift_party_momentum(sim, party_id, -14.0)
			_shift_authority(sim, 5.0)
		"elec_escort_tour":
			_shift_party_momentum(sim, party_id, 16.0)
			sim.loyalists += 12000.0
			sim.treasury -= 8000.0
		"elec_equal_platform":
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
			sim.loyalists += 6000.0
		"elec_allow_donations":
			_shift_party_momentum(sim, party_id, 15.0)
			sim.shift_group_approval("工业家", 2)
			sim.radicals += 12000.0
		"elec_cap_donations":
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 6.0, -15.0, 15.0)
			sim.loyalists += 15000.0
			sim.shift_group_approval("工业家", -2)
		"elec_tax_donations":
			sim.treasury += 12000.0
			_shift_party_momentum(sim, party_id, -6.0)
		"elec_gov_record":
			_shift_party_momentum(sim, "gov_party", 12.0)
			sim.loyalists += 10000.0
			sim.treasury -= 6000.0
		"elec_tax_pledge":
			_shift_party_momentum(sim, "gov_party", 8.0)
			sim.radicals = maxf(0.0, sim.radicals - 15000.0)
			_shift_authority(sim, -8.0)
		"elec_debate_hands_off":
			_shift_prestige(sim, 4.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
		"elec_observers":
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 6.0, -15.0, 15.0)
			sim.radicals = maxf(0.0, sim.radicals - 12000.0)
			sim.treasury -= 7000.0
		"elec_police_order":
			_shift_party_momentum(sim, "gov_party", 10.0)
			_shift_authority(sim, -8.0)
			sim.radicals += 18000.0
		"elec_magistrates":
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) - 4.0, -15.0, 15.0)
			sim.treasury += 4000.0

		# ── 新增时代通用事件 (Industrial / Epidemic / Press / Diplomacy) ──
		"rail_state_guarantee":
			sim.investment_pool += 14000.0
			sim.treasury -= 7000.0
			sim.shift_group_approval("工业家", 2)
		"rail_safety_charter":
			_shift_authority(sim, -8.0)
			sim.shift_group_approval("小市民", 2)
			sim.shift_group_approval("工业家", -1)
		"rail_free_float":
			sim.investment_pool += 8000.0
			sim.shift_group_approval("工业家", 1)
			sim.radicals += 10000.0
		"mine_relief_reform":
			sim.treasury -= 8000.0
			sim.shift_group_approval("工会", 2)
			sim.shift_group_approval("工业家", -1)
			sim.loyalists += 12000.0
		"mine_quiet_compensate":
			_shift_authority(sim, -6.0)
			sim.shift_group_approval("工业家", 1)
			sim.radicals += 10000.0
		"mine_owner_exonerate":
			sim.shift_group_approval("工业家", 2)
			sim.shift_group_approval("工会", -3)
			sim.radicals += 20000.0
		"expo_grand_pavilion":
			sim.treasury -= 14000.0
			_shift_prestige(sim, 8.0)
			_grant_tech_boost(sim, 0.18)
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("知识分子", 1)
		"expo_trade_delegation":
			sim.treasury -= 6000.0
			_shift_prestige(sim, 4.0)
			# 直接写 trade_advantage 会被 _clear_world_trade_fast 整体重算吞掉：
			# 改持久标记，在市场引擎的 adv 汇总中消费。
			sim.trade_adv_bonus = clampf(sim.trade_adv_bonus + 4.0, 0.0, 20.0)
		"expo_skip":
			sim.investment_pool += 6000.0
			_shift_authority(sim, 4.0)
		"cholera_sanitation_drive":
			sim.treasury -= 11000.0
			sim.apply_sol_pressure("cholera_sanitation", 36, 1.0, 0.99, 0.025)
			sim.loyalists += 15000.0
		"cholera_quarantine_cordon":
			_shift_authority(sim, -10.0)
			sim.radicals += 15000.0
			sim.apply_sol_pressure("cholera_quarantine", 26, 0.98, 1.0, 0.015)
		"cholera_pray_only":
			sim.shift_group_approval("虔信者", 2)
			sim.radicals += 22000.0
			if state_id != "":
				sim.region_devastation[state_id] = minf(25.0, float(sim.region_devastation.get(state_id, 0.0)) + 4.0)
		"slum_municipal_housing":
			sim.treasury -= 9000.0
			sim.shift_group_approval("小市民", 1)
			sim.shift_group_approval("工会", 1)
			sim.loyalists += 12000.0
		"slum_charitable_parish":
			sim.treasury -= 4000.0
			sim.shift_group_approval("虔信者", 2)
			sim.radicals = maxf(0.0, sim.radicals - 6000.0)
		"slum_evict_shanties":
			sim.shift_group_approval("地主", 1)
			sim.shift_group_approval("工业家", 1)
			sim.radicals += 20000.0
		"mig_ent_tax_break":
			sim.investment_pool += 12000.0
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("小市民", -1)
		"mig_ent_guild_fee":
			sim.treasury += 8000.0
			sim.shift_group_approval("小市民", 2)
			sim.shift_group_approval("工业家", -1)
		"mig_ent_welcome_civic":
			sim.loyalists += 15000.0
			_shift_prestige(sim, 3.0)
			sim.shift_group_approval("知识分子", 1)
		"press_libel_fine":
			_shift_authority(sim, -8.0)
			sim.radicals += 14000.0
			sim.shift_group_approval("地主", 1)
		"press_counter_editorial":
			sim.treasury -= 6000.0
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 4.0, -15.0, 15.0)
			sim.shift_group_approval("知识分子", 1)
		"press_ignore_gossip":
			_shift_prestige(sim, 3.0)
			sim.shift_group_approval("知识分子", 2)
		"exp_fund_survey":
			sim.treasury -= 10000.0
			_shift_prestige(sim, 5.0)
			_grant_tech_boost(sim, 0.25)
			sim.shift_group_approval("知识分子", 2)
		"exp_university_grant":
			sim.treasury -= 4000.0
			_grant_tech_boost(sim, 0.12)
			sim.shift_group_approval("知识分子", 1)
		"exp_decline":
			_shift_authority(sim, 4.0)
			sim.shift_group_approval("知识分子", -1)
		"scandal_back_leader":
			sim.shift_group_approval(ig_n, 2)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) - 5.0, -15.0, 15.0)
			sim.radicals += 15000.0
		"scandal_distance_cabinet":
			sim.shift_group_approval(ig_n, -2)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 5.0, -15.0, 15.0)
			sim.loyalists += 10000.0
		"scandal_bribe_editors":
			sim.treasury -= 7000.0
			_shift_authority(sim, -6.0)
		"mil_general_staff_drill":
			sim.treasury -= 8000.0
			sim.shift_group_approval("武装力量", 2)
			_shift_prestige(sim, 4.0)
			_grant_tech_boost(sim, 0.10)
		"mil_parade_pageantry":
			sim.treasury -= 5000.0
			_shift_prestige(sim, 3.0)
			sim.loyalists += 12000.0
		"mil_trim_budget":
			sim.shift_group_approval("武装力量", -2)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 3.0, -15.0, 15.0)
			_shift_authority(sim, 4.0)
		"dip_trade_apology":
			if partner != "":
				sim.shift_relation(partner, 12)
			sim.shift_group_approval("工业家", 1)
			sim.shift_group_approval("武装力量", -1)
		"dip_trade_retaliate":
			if partner != "":
				sim.shift_relation(partner, -12)
			sim.treasury += 6000.0
			_shift_prestige(sim, 2.0)
			sim.shift_group_approval("武装力量", 1)
		"dip_trade_arbitrate":
			if partner != "":
				sim.shift_relation(partner, 5)
			sim.influence = maxf(0.0, sim.influence - 8.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 3.0, -15.0, 15.0)
		"opium_chi_ban":
			var oc_b: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_b["stage"] = "chi_banned"
			oc_b["ban_weeks"] = int(oc_b.get("ban_weeks", 0))
			oc_b["addiction_level"] = 0.0
			oc_b["deadline_week"] = int(sim.week) + 16
			sim.opium_crisis = oc_b
			sim.prestige_bonus += 6.0
			sim.loyalists += 20000.0
			sim.shift_relation("GBR", -18)
			sim.log_entry("虎门销烟", "钦差大臣林则徐奉旨虎门销烟，正式开启【禁烟御侮】抗争，不列颠远东商团大为震怒。")
		"opium_chi_appease":
			var oc_a: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_a["stage"] = "chi_appeased"
			oc_a["addiction_level"] = 1.0
			sim.opium_crisis = oc_a
			sim.radicals += 45000.0
			sim.prestige_bonus -= 8.0
			sim.shift_relation("GBR", 18)
			PoliticsEngine.shift_approval(sim, "地主", 1)
			PoliticsEngine.shift_approval(sim, "小市民", -2)
			PoliticsEngine.shift_approval(sim, "知识分子", -2)
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 156, 0.90, 1.06, -0.45)
			sim.log_entry("弛禁鸦片妥协", "朝廷准予鸦片纳关税贸易，虽暂避对英战端并保全香港，然烟毒泛滥、白银剧泄、民生困顿且军力废弛。")
			sim.recalculate()
		"opium_chi_monopoly":
			var oc_m: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_m["stage"] = "chi_monopoly"
			oc_m["addiction_level"] = 0.45
			sim.opium_crisis = oc_m
			sim.treasury += 10000.0
			sim.radicals += 20000.0
			sim.shift_relation("GBR", -10)
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 104, 0.94, 1.03, -0.20)
			sim.log_entry("官营限销权宜", "朝廷试行官营专卖限销，国库暂获关税£10K且未与英立即决裂，然民间烟毒与银荒暗流犹存。")
			sim.recalculate()
		"opium_chi_resist_war":
			var oc_rw: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			sim.prestige_bonus += 8.0
			sim.loyalists += 30000.0
			sim.shift_relation("GBR", -30)
			sim.truces.erase("GBR")
			var gbr_reg := "STATE_HOME_COUNTIES"
			if str(sim.owners.get(gbr_reg, "")) != "GBR":
				for rk in sim.owners:
					if str(sim.owners[rk]) == "GBR":
						gbr_reg = str(rk)
						break
			if sim.conflict.state.is_empty() and str(sim.owners.get(gbr_reg, "")) == "GBR":
				sim.influence = maxf(sim.influence, 30.0)
				sim.start_play("GBR", gbr_reg, "war_reparations")
			oc_rw["stage"] = "war_active"
			oc_rw["war_started"] = not sim.conflict.state.is_empty()
			sim.opium_crisis = oc_rw
			sim.log_entry("迎战远征舰队", "清廷严词拒绝对英割地并调兵布防珠江口，大清与不列颠开启鸦片战争博弈！")
		"opium_chi_sign_nanjing":
			var oc_sn: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			if str(sim.owners.get("STATE_SHAOZHOU", "")) == "CHI":
				sim.create_treaty_port("STATE_SHAOZHOU", "GBR", "香港")
			sim.treasury -= 18000.0
			sim.radicals += 40000.0
			sim.prestige_bonus -= 10.0
			sim.truces["GBR"] = 26
			oc_sn["stage"] = "resolved_gbr_win"
			oc_sn["war_started"] = false
			oc_sn["addiction_level"] = maxf(float(oc_sn.get("addiction_level", 0.0)), 0.30)
			sim.opium_crisis = oc_sn
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 52, 0.95, 1.02, -0.15)
			sim.log_entry("城下签立和约", "清廷被迫赔款£1.8万并将广东东部『香港』1省割让为大英永久条约港，换取舰队撤出珠江口。")
			sim.recalculate()
		"opium_chi_celebrate_ban":
			var oc_cb: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_cb["stage"] = "resolved_pacified"
			oc_cb["addiction_level"] = 0.0
			sim.opium_crisis = oc_cb
			sim.prestige_bonus += 12.0
			sim.shift_relation("GBR", 15)
			sim.loyalists += 25000.0
			sim.log_entry("英伦撤军 · 保全香港", "伦敦议会否决对华用兵军费，英国承认大清禁烟令，香港免遭割让而海疆安靖。")
		"opium_chi_open_normal_trade":
			var oc_ot: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_ot["stage"] = "resolved_pacified"
			oc_ot["addiction_level"] = 0.0
			sim.opium_crisis = oc_ot
			sim.treasury += 12000.0
			sim.shift_relation("GBR", 25)
			PoliticsEngine.shift_approval(sim, "工业家", 1)
			sim.log_entry("重订正当商约", "英伦议会和平派与清廷重签正当通商协约：严禁鸦片并扩增茶丝及机制品货贸，香港保全。")
		"opium_gbr_launch_war":
			var oc_gw: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			sim.truces.erase("CHI")
			sim.infamy = minf(120.0, sim.infamy + 8.0)
			PoliticsEngine.shift_approval(sim, "武装力量", 2)
			sim.shift_relation("CHI", -35)
			if sim.conflict.state.is_empty() and str(sim.owners.get("STATE_SHAOZHOU", "")) == "CHI":
				sim.influence = maxf(sim.influence, 30.0)
				sim.start_play("CHI", "STATE_SHAOZHOU", "take_treaty_port")
			oc_gw["stage"] = "war_active"
			oc_gw["war_started"] = not sim.conflict.state.is_empty()
			sim.opium_crisis = oc_gw
			sim.log_entry("远东舰队启航东征", "不列颠内阁批准东方舰队东征，对大清发起【夺取香港条约港】外交博弈与战备。")
		"opium_gbr_abandon_war":
			var oc_ga: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_ga["stage"] = "resolved_pacified"
			sim.opium_crisis = oc_ga
			sim.treasury -= 12000.0
			sim.shift_relation("CHI", 35)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			PoliticsEngine.shift_approval(sim, "地主", -1)
			sim.log_entry("威斯敏斯特放弃攻华", "下院多数否决对华炮舰拨款，大英放弃争夺香港争端，退赔东印度商税£1.2万并转入正当对华贸易。")
		"opium_gbr_gunboat_treaty":
			var oc_gg: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			if randf() < 0.55 and str(sim.owners.get("STATE_SHAOZHOU", "")) == "CHI":
				sim.create_treaty_port("STATE_SHAOZHOU", "GBR", "香港")
				sim.treasury += 15000.0
				oc_gg["stage"] = "resolved_gbr_win"
				sim.log_entry("外海威慑迫签商约", "英军舰队陈兵外海施压奏效，清廷委曲求全赔款£1.5万并割让『香港』条约港。")
			else:
				sim.truces.erase("CHI")
				if sim.conflict.state.is_empty() and str(sim.owners.get("STATE_SHAOZHOU", "")) == "CHI":
					sim.influence = maxf(sim.influence, 30.0)
					sim.start_play("CHI", "STATE_SHAOZHOU", "take_treaty_port")
				oc_gg["stage"] = "war_active"
				oc_gg["war_started"] = not sim.conflict.state.is_empty()
				sim.log_entry("炮舰威慑遭拒转入战端", "清廷拒绝在军舰炮口下退让，双方谈判破裂转入香港条约港外交博弈。")
			sim.opium_crisis = oc_gg
		"opium_chi_ban_triumph":
			var oc_vt: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_vt["stage"] = "resolved_ban"
			oc_vt["addiction_level"] = 0.0
			sim.opium_crisis = oc_vt
			sim.prestige_bonus += 15.0
			sim.loyalists += 35000.0
			sim.radicals = maxf(0.0, sim.radicals - 30000.0)
			sim.legitimacy_boost = clampf(float(sim.legitimacy_boost) + 6.0, -15.0, 15.0)
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 1, 1.0, 1.0, 0.0)
			sim.log_entry("五载禁烟大业告成", "大清成功肃清烟毒并保全海疆主权，朝野欢呼国威重振。")
		"opium_chi_ban_reform":
			var oc_vr: Dictionary = sim.opium_crisis if sim.opium_crisis is Dictionary else {}
			oc_vr["stage"] = "resolved_ban"
			oc_vr["addiction_level"] = 0.0
			sim.opium_crisis = oc_vr
			sim.treasury += 18000.0
			sim.literacy = clampf(sim.literacy + 0.8, 0.0, 99.0)
			PoliticsEngine.shift_approval(sim, "知识分子", 2)
			if sim.has_method("apply_sol_pressure"):
				sim.apply_sol_pressure("opium_addiction", 1, 1.0, 1.0, 0.0)
			sim.log_entry("禁烟余款兴办船政新学", "朝廷将缉私罚没款悉数拨入船政局与新式学堂，海防与文教同步推进。")
		_:
			pass

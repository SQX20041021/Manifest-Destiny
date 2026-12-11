extends RefCounted
## Core weekly national simulation coordinating economy, politics, tech, diplomacy, and persistence.

const Data = preload("res://scripts/game_data.gd")
const Conflict = preload("res://scripts/conflict.gd")
const MarketEngine = preload("res://scripts/sim/market_engine.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")
const NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
const ForexEngine = preload("res://scripts/sim/forex_engine.gd")
const FinanceEngine = preload("res://scripts/sim/finance_engine.gd")
const ObserverAIEngine = preload("res://scripts/sim/observer_ai_engine.gd")
const TerritoryEngine = preload("res://scripts/sim/territory_engine.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const EmpireData = preload("res://scripts/data/empire_data.gd")

const SAVE_VERSION := SaveCodec.SAVE_VERSION
const WORLD_PATH := "res://assets/data/world.json"

var player: String = "USA"
var countries: Dictionary = {}
var regions_meta: Dictionary = {}
var world_state_rev: int = 1
var _reset_world_rev: int = 0
var week: int = 0
var day: int = 0
var gov_construction_paused: bool = false
var treasury: float = 300000.0
var population: float = 15.1
var gdp: float = 0.0
var sol: float = 10.4
var literacy: float = 42.0
var radicals: float = 238000.0
var prestige: int = 42
var influence: float = 80.0
var tax_level: int = 2
var income: float = 0.0
var expenses: float = 0.0
var balance: float = 0.0
var jobs: int = 0
var army: int = 12
var navy: int = 8
var buildings: Dictionary = {}
var private_levels: Dictionary = {}
var foreign_capital: Dictionary = {}
var production_methods: Dictionary = {}
var owners: Dictionary = {}
var goods: Dictionary = {}
var tariffs: Dictionary = {}
var trade_flows: Dictionary = {}
var trade_flows_prev: Dictionary = {}
var trade_capacity: float = 0.0
var trade_used: float = 0.0
var tariff_revenue: float = 0.0
var investment_pool: float = 50000.0
var queue: Array = []
var completed_tech: Array = []
var passed_laws: Array = []
var companies: Array = []
var research: String = ""
var research_progress: float = 0.0
var research_queue: Array = []
var reform: String = ""
var reform_progress: float = 0.0
var reform_amendment: String = ""
var relations: Dictionary = {}
var active_event: Dictionary = {}
var event_index: int = 0
var journal: Array = []
var history: Array = []
var population_history: Array = []
var sol_history: Array = []
var building_loss_weeks: Dictionary = {}
const HISTORY_WEEK_CAP := 5200
const BUILDING_BANKRUPT_LOSS_WEEKS := 52
const _STRATEGIC_FOUNDATION_BLDS := ["steel", "engines", "arms", "shipyard", "tools", "ammunition_factory", "chemical_plant"]
var last_error: String = ""
var objective_claimed: bool = false
var group_approval: Dictionary = {}
var conflict = Conflict.new()
var pending_treaty: Dictionary = {}
var market_access: Dictionary = {}
var market_connection_mode: Dictionary = {}
var capital_override: String = ""
var market_capital_id: String = ""
var capital_move_cooldown: int = 0
var market_capital_move_cooldown: int = 0
var authority: float = 60.0
var bureaucracy: float = 20.0
var bureaucracy_upkeep: float = 0.0
var innovation: float = 1.0
var convoys: float = 40.0
var convoys_used: float = 0.0
var trade_advantage: float = 20.0
var subventions: Dictionary = {}
var subvention_cost: float = 0.0
var world_prices: Dictionary = {}
var trade_partners: Array = []
var trade_pacts: Array = []
var embargoes: Array = []
var treaty_ports: Array = []
var investment_rights: Array = []
var granted_investment_rights: Array = []
var treaty_payments: Dictionary = {}
var treaty_payment_expense: float = 0.0
var isolated_regions: Dictionary = {}
var company_charters: Dictionary = {}
var company_prosperity: Dictionary = {}
var company_holdings: Dictionary = {}
var power_bloc: Dictionary = {}
var country_leverage: Dictionary = {}
var foreign_investments: Dictionary = {}
var foreign_investment_income: float = 0.0
var subject_autonomy: Dictionary = {}
var subject_overrides: Dictionary = {}
var subject_tribute_income: float = 0.0
var colonial_tension: Dictionary = {}
# 新并入的殖民地需经过整合期才享受完整行政与产出
var colonial_states: Dictionary = {}
# 外交施压带来的临时殖民推进优势（rid -> 剩余周数）
var colonial_pressure: Dictionary = {}
var recognized_override: bool = false
var agitators: Dictionary = {}
var ig_stance: Dictionary = {}
var colonies: Dictionary = {}
var colony_states: Dictionary = {}
# 已被殖民并入版图的地块永久登记（rid -> {by, week}），避免整合期结束后
# 地块重新被判为「未殖民」而反复殖民。
var colonized_regions: Dictionary = {}
var declared_interests: Dictionary = {}
var region_acceptance_profile: Dictionary = {}
var good_fulfillment: Dictionary = {}
var stock_exchanges: Dictionary = {}
var stock_listings: Dictionary = {}
var stock_portfolio: Dictionary = {}
var ai_companies: Dictionary = {}
var stock_dividend_income: float = 0.0
var market_shocks: Dictionary = {}
var completed_decisions: Array = []
var completed_journals: Array = []
var canal_income: float = 0.0
var canal_breakdown: Array = []
var prestige_trade_income: float = 0.0
var gov_dividend_income: float = 0.0
var government_igs: Array = []
var loyalists: float = 180000.0
var institution_levels: Dictionary = {}
var reform_stage: int = 0
var reform_stalls: int = 0
var reform_enactment_bonus: float = 0.0
var consumption_taxes: Array = []
var infamy: float = 0.0
var subject_liberty_desire: Dictionary = {}
var war_reparations: Dictionary = {}
var open_market_targets: Array = []
var play_wargoal: String = "conquer"
# 外交博弈的战争目标清单（维多利亚3式）：可在博弈/战争期间追加与撤销。
# 每项形如 {"type": WARGOALS 的 id, "region": 割地目标州, "primary": bool}。
# 该清单独立于 conflict.state，避免破坏冲突存档结构；主目标仍对应 conflict.state.goal_region。
const MAX_PLAY_WARGOALS := 6
const AI_LEDGER_CAP := 190
var play_wargoals: Array = []
var play_allies: Array = []
var play_def_allies: Array = []
var movement_activism: Dictionary = {}
# 征兵/造舰需要时间的招募队列：每项 {"kind": "army"/"navy", "weeks_left": int}
var recruitment: Array = []
# 可征募兵源池（人数）：征募/补员消耗、战争死亡永久扣除，避免凭空补兵
var manpower_pool: float = 0.0
# 经济因果账本：分红/留存/货币存量/发行/关税到岸/教育容量/实付转移/工资收入等派生量，
# 由 market/pop 引擎写入、simulation 结算读取、存档整体持久化，避免散落字段与读档漂移。
var econ_ledger: Dictionary = {}
# 社会保障署每周实际拨付的转移支付总额（国库支出 → 居民补贴收入，形成闭环）
var welfare_transfer: float = 0.0
# 行政机构编制：在首都雇用的官僚/职员人数与每周工资单（工资直接进入居民收入）
var institution_jobs: int = 0
var institution_wage_bill: float = 0.0
# 军费中的军饷部分：直接发给士兵职业（p=14），与军需品采购分开。
var military_wage_bill: float = 0.0
# 机构必须先立法允许、在首都动工建造，落成后才可调整经费档位。
var institution_built: Dictionary = {}
var institution_build_queue: Array = []
# 本币及主要外币汇率历史采样，用于外汇与货币页面走势图
var currency_history: Array = []
var forex_history: Dictionary = {}
# 各类商品每周市场价格历史（gid -> Array[float]，最多保留 26 周），用于市场走势图与微缩折线
var goods_price_history: Dictionary = {}
var bankruptcy_weeks: int = 0
# 主权违约历史计数：永久压低 credit_quality，防止违约核销后立即满信用。
var default_history: int = 0
var mapi_score: float = 0.78
var tax_waste_ratio: float = 0.0
var tax_waste_amount: float = 0.0
var consumption_tax_revenue: float = 0.0
var debt_interest: float = 0.0
var credit_limit: float = 250000.0
# 事件系统：信用顶尖持续周数、事件冷却、事件带来的临时合法性
var credit_top_weeks: int = 0
var event_cooldowns: Dictionary = {}
var legitimacy_boost: float = 0.0
var investment_right_terms: Dictionary = {}
# 主动发行的国债余额：发行即得现款，但每周按通胀与债务负担付息。
var bond_debt: float = 0.0
# 国债持有人结构：国内私人资本 / 外国资本。发行时从这里募资，付息时回流到这里。
var bond_holders: Dictionary = {"domestic": 0.0, "foreign": 0.0}
# 可观测指标：累计付给国内持有人的票息、本周政府采购注入的商品需求总量。
var bond_interest_domestic_paid: float = 0.0
var gov_demand_injected: float = 0.0
# 权威周增量的来源分解，供 UI 解释「权威从哪来」。
var authority_sources: Dictionary = {}
var reparation_income: float = 0.0
# AI 国家简账：赔款与岁贡必须从对方国库实付，received 是实际到账额。
var ai_ledgers: Dictionary = {}
var reparation_received: float = 0.0
var subject_tribute_received: float = 0.0
var construction_points: float = 10.0
var construction_gov_cp: float = 5.0
# 本周政府建造轨道实际分配消耗的 CP（用于材料费按实耗计费，而非按产能虚收）。
var construction_gov_cp_used: float = 0.0
# 事件持久标记：债券人关切（信用额度乘数）与世博会（贸易声誉加成）——
# 直接写 credit_limit/trade_advantage 会被市场重算吞掉，故走标记-消费模式。
var trade_adv_bonus: float = 0.0
var credit_limit_mult: float = 1.0
var construction_priv_cp: float = 5.0
var construction_efficiency: float = 1.0
var initial_owners: Dictionary = {}
var region_splits: Dictionary = {}
var merged_regions: Dictionary = {}
var _split_parent_allow: Dictionary = {}
var _native_interests_cache_rev: int = -1
var _native_interests_cache: Dictionary = {}
var opium_crisis: Dictionary = {}
var _defer_recalc: bool = false
var _deferred_recalc_dirty: bool = false
var _deferred_recalc_ranks: bool = false
var region_pops: Dictionary = {}
var region_va: Dictionary = {}
var region_gdp: Dictionary = {}
var _world_region_gdp_cache: Dictionary = {}
var _world_region_gdp_sig: String = ""
var gdp_breakdown: Dictionary = {}
var pop_strata_totals: Dictionary = {}
var ig_pop_power: Dictionary = {}
var workforce_pop: float = 0.0
var dependents_pop: float = 0.0
var qualifications_avg: float = 0.25
var sol_upper: float = 16.0
var sol_middle: float = 11.0
var sol_lower: float = 6.0
var region_decrees: Dictionary = {}
var mass_migrations: Array = []
var pending_migration_notices: Array = []
var region_migration: Dictionary = {}
var _world_migration_cache: Dictionary = {}
var _world_migration_sig: String = ""
var defensive_pacts: Array = []
var alliances: Array = []
var guarantees: Array = []
var bankrolls: Array = []
var rivals: Array = []
var obligations: Dictionary = {}
var truces: Dictionary = {}
var ruler: Dictionary = {}
var commanders: Dictionary = {}
var ig_leaders: Dictionary = {}
var armies: Array = []
var fleets: Array = []
var battles: Array = []
# 多战线：每条接壤边境段独立维护攻势/兵力/伤亡；battles[0] 仍是主战线（兼容旧接口）。
var fronts: Array = []
var naval_battles: Array = []
var region_devastation: Dictionary = {}
var tax_breakdown: Dictionary = {}
var prestige_bonus: float = 0.0
var prestige_breakdown: Dictionary = {}
var world_ranks: Dictionary = {}
var minting_income: float = 0.0
var ongoing_diplomacy: Dictionary = {}
var expulsions: Dictionary = {}
var influence_capacity: float = 100.0
var influence_upkeep: float = 0.0
var influence_net: float = 100.0
var strait_income: float = 0.0
var strait_toll_paid: float = 0.0
var strait_bypass_convoy_extra: float = 0.0
var strait_routing_mode: String = "auto"
var strait_breakdown: Array = []
var strait_policies: Dictionary = {}
var building_profits: Dictionary = {}
var building_efficiencies: Dictionary = {}
var innovation_cap: float = 100.0
var tech_spread: float = 20.0
# 科技通用修正值缓存（按已完成科技数量失效；completed_tech 只会增长）
var _tech_mod_cache: Dictionary = {}
var _tech_mod_cache_n: int = -1
var tech_spread_progress: Dictionary = {}
var monetary_standard: String = "bimetallism"
var monetary_stance: int = 0
var gold_reserve: float = 120000.0
var silver_reserve: float = 100000.0
var reserve_ratio: float = 1.0
var reserve_target: float = 200000.0
var currency_value: float = 1.0
var inflation_rate: float = 0.008
var bullion_weekly_gold: float = 0.0
var bullion_weekly_silver: float = 0.0
var trade_balance_val: float = 0.0
var forex_reserves: Dictionary = {}
var forex_rates: Dictionary = {}
var forex_flows: Dictionary = {}
var currency_zones: Dictionary = {}
var zone_seigniorage_income: float = 0.0
var pop_needs_demand: Dictionary = {}
var pop_economy_summary: Dictionary = {}
var good_shortages: Dictionary = {}
var shortage_warnings: Array = []
var building_shortage_penalties: Dictionary = {}
var region_profits: Dictionary = {}
var region_after_tax_profit: Dictionary = {}
var region_roi: Dictionary = {}
var region_labor_factor: Dictionary = {}
# 事件不再直接改写生活水平：登记作用于收入/物价/医疗的经济冲击，按周衰减，由人口内核重算 SoL。
var sol_pressures: Array = []
var pop_week_delta_m: float = 0.0
var pop_natural_delta_m: float = 0.0
# 民族构成、歧视与分离主义
var ethnic_tension: Dictionary = {}
var separatist_movements: Array = []
var ethnic_assimilation: float = 0.0
var ethnic_tension_avg: float = 0.0
# 动态地质：勘探发现的新矿脉 / 高负荷开采造成的品位衰减（rid -> 矿种 -> 增减量）
var resource_discoveries: Dictionary = {}
var resource_depletion: Dictionary = {}
# 上议院席位（集团 -> 席位）与本次法案对上议院的让步
var upper_house: Dictionary = {}
var upper_house_concession: float = 0.0
# 州级劳动力市场与季度国内移民记录
var state_labor: Dictionary = {}
var labor_migration_log: Array = []
var weekly_economic_reference: Dictionary = {}
var foreign_invest_income: float = 0.0
var enterprise_tax_revenue: float = 0.0
var relief_cost: float = 0.0
var gov_wage_level: int = 2
var mil_wage_level: int = 2
var subsidized_buildings: Dictionary = {}
var subsidy_cost: float = 0.0
var parties: Array = []
var election: Dictionary = {}
var civil_war_crisis: Dictionary = {}
var heir: Dictionary = {}
var dynamic_countries: Dictionary = {}
var topology_rev: int = 1
var owners_rev: int = 1
var observer_mode: bool = false

static var _start_unix: int = -1
var _cached_date_day: int = -1
var _cached_date_str: String = ""
var _cached_cold_day: int = -1
var _cached_cold_player: String = ""
var _cached_cold_val: float = 0.0
var _cached_clout_key: String = ""
var _cached_clouts: Dictionary = {}
var _country_sample_region: Dictionary = {}
var _alive_owners_rev: int = -1
var _alive_owners_size: int = -1
var _dyn_name_sync_key: String = ""
var _claimed_milestones: Dictionary = {}
var _mil_accum: Dictionary = {"battle_warscore_delta": 0.0, "raid_bonus": 0.0, "blockade_bonus": 0.0, "escort_power": 0.0}
var _obs_law_group_cd: Dictionary = {}
var _obs_law_id_cd: Dictionary = {}
var _obs_next_reform_wk: int = 26


func reset(player_id: String = "USA") -> void:
	var data := Data.get_world_meta()
	countries = {}
	for cid_r in data.countries:
		var cm_r: Dictionary = (data.countries[cid_r] as Dictionary).duplicate(false)
		cm_r["laws"] = Array(cm_r.get("laws", [])).duplicate(false)
		countries[cid_r] = cm_r
	player = player_id if countries.has(player_id) else "USA"
	var meta = countries[player]
	_cached_date_day = -1
	_cached_cold_day = -1
	_cached_clout_key = ""
	_cached_clouts = {}
	_country_sample_region = {}
	_alive_owners_rev = -1
	_alive_owners_size = -1
	_dyn_name_sync_key = ""
	_tech_mod_cache = {}
	_tech_mod_cache_n = -1
	_claimed_milestones = {}
	_mil_accum = {"battle_warscore_delta": 0.0, "raid_bonus": 0.0, "blockade_bonus": 0.0, "escort_power": 0.0}
	_obs_law_group_cd = {}
	_obs_law_id_cd = {}
	_obs_next_reform_wk = 26
	default_history = 0
	relief_cost = 0.0
	pending_treaty = {}
	trade_flows = {}
	trade_flows_prev = {}
	trade_adv_bonus = 0.0
	credit_limit_mult = 1.0

	week = 0
	day = 0
	gov_construction_paused = false
	var has_scen: bool = Data.COUNTRY_SCENARIOS.has(player)
	var scen: Dictionary = Data.COUNTRY_SCENARIOS.get(player, {})
	treasury = float(scen.get("treasury", clampf(120000.0 + float(meta.population) * 4200.0, 120000.0, 420000.0)))
	population = meta.population
	sol = meta.sol
	literacy = meta.literacy * 100.0 if meta.literacy <= 1.0 else meta.literacy
	prestige = meta.prestige
	army = meta.army
	navy = meta.navy
	radicals = population * 15000.0
	influence = float(scen.get("influence", 80.0))
	authority = float(scen.get("authority", 60.0))
	tax_level = 2
	gov_wage_level = 2
	mil_wage_level = 2
	subsidized_buildings = {}
	subsidy_cost = 0.0
	parties = []
	election = {"active": false, "weeks_left": 0, "next_week": 208, "momentum": {}, "last_winner": "", "last_votes": {}, "mandate_party": "", "mandate_weeks": 0}
	civil_war_crisis = {}
	heir = {}
	dynamic_countries = {}
	investment_pool = float(scen.get("investment_pool", clampf(12000.0 + float(meta.population) * 600.0, 12000.0, 40000.0)))

	buildings = {}
	private_levels = {}
	foreign_capital = {}
	production_methods = {}
	owners = {}
	initial_owners = {}
	region_splits = {}
	merged_regions = {}
	_defer_recalc = false
	_deferred_recalc_dirty = false
	region_pops = {}
	region_va = {}
	region_gdp = {}
	_world_region_gdp_cache = {}
	_world_region_gdp_sig = ""
	gdp_breakdown = {}
	pop_strata_totals = {}
	ig_pop_power = {}
	workforce_pop = 0.0
	dependents_pop = 0.0
	qualifications_avg = 0.25
	sol_upper = 16.0
	sol_middle = 11.0
	goods_price_history = {}
	sol_lower = 6.0
	pop_needs_demand = {}
	pop_economy_summary = {}
	good_shortages = {}
	shortage_warnings = []
	building_shortage_penalties = {}
	region_profits = {}
	region_labor_factor = {}
	sol_pressures = []
	pop_week_delta_m = 0.0
	pop_natural_delta_m = 0.0
	ethnic_tension = {}
	separatist_movements = []
	ethnic_assimilation = 0.0
	ethnic_tension_avg = 0.0
	resource_discoveries = {}
	resource_depletion = {}
	upper_house = {}
	upper_house_concession = 0.0
	state_labor = {}
	labor_migration_log = []
	weekly_economic_reference = {}
	topology_rev += 1
	owners_rev += 1
	regions_meta = {}
	queue = []
	completed_tech = scen.get("tech", []).duplicate() if has_scen else []
	# 开局科技必须对其前置链封闭，否则存档校验与前置判定会自相矛盾。
	var seed_bag: Dictionary = {"completed_tech": completed_tech, "research": ""}
	SaveCodec.close_tech_prereqs(seed_bag)
	completed_tech = seed_bag.completed_tech
	_apply_starting_laws(player, meta, scen.get("laws", []) if has_scen else [])
	companies = scen.get("companies", []).duplicate() if has_scen else []
	research = ""
	research_progress = 0.0
	research_queue = []
	reform = ""
	reform_progress = 0.0
	reform_amendment = ""
	active_event = {}
	opium_crisis = {}
	event_index = 0
	journal = []
	history = []
	objective_claimed = false
	group_approval = {}
	convoys = 40.0
	convoys_used = 0.0
	trade_advantage = 20.0
	subventions = {}
	subvention_cost = 0.0
	world_prices = {}
	trade_partners = []
	trade_pacts = []
	embargoes = []
	treaty_ports = []
	investment_rights = []
	granted_investment_rights = []
	treaty_payments = {}
	treaty_payment_expense = 0.0
	isolated_regions = {}
	company_charters = {}
	company_prosperity = {}
	power_bloc = {}
	country_leverage = {}
	foreign_investments = {}
	foreign_investment_income = 0.0
	subject_autonomy = {}
	subject_overrides = {}
	subject_tribute_income = 0.0
	agitators = {"active": [], "exiled": [], "leaders": {}}
	ig_stance = {}
	colonies = {}
	colony_states = {}
	colonized_regions = {}
	declared_interests = {}
	colonial_tension = {}
	colonial_states = {}
	colonial_pressure = {}
	recognized_override = false
	completed_decisions = []
	completed_journals = []
	canal_income = 0.0
	canal_breakdown = []
	prestige_trade_income = 0.0
	gov_dividend_income = 0.0
	government_igs = []
	loyalists = population * 12000.0
	institution_levels = {}
	reform_stage = 0
	reform_stalls = 0
	reform_enactment_bonus = 0.0
	consumption_taxes = []
	infamy = 0.0
	subject_liberty_desire = {}
	war_reparations = {}
	open_market_targets = []
	play_wargoal = "conquer"
	play_wargoals = []
	play_allies = []
	play_def_allies = []
	movement_activism = {}
	recruitment = []
	manpower_pool = population * 20000.0
	econ_ledger = {}
	bankruptcy_weeks = 0
	mapi_score = 0.78
	tax_waste_ratio = 0.0
	tax_waste_amount = 0.0
	consumption_tax_revenue = 0.0
	debt_interest = 0.0
	credit_limit = 250000.0
	credit_top_weeks = 0
	event_cooldowns = {}
	legitimacy_boost = 0.0
	investment_right_terms = {}
	bond_debt = 0.0
	bond_holders = {"domestic": 0.0, "foreign": 0.0}
	bond_interest_domestic_paid = 0.0
	gov_demand_injected = 0.0
	authority_sources = {}
	institution_built = {}
	institution_build_queue = []
	reparation_income = 0.0
	ai_ledgers = {}
	reparation_received = 0.0
	subject_tribute_received = 0.0
	construction_points = 10.0
	construction_gov_cp = 5.0
	construction_priv_cp = 5.0
	construction_efficiency = 1.0
	region_decrees = {}
	mass_migrations = []
	pending_migration_notices = []
	region_migration = {}
	_world_migration_cache = {}
	_world_migration_sig = ""
	defensive_pacts = []
	alliances = []
	guarantees = []
	bankrolls = []
	rivals = []
	obligations = {}
	truces = {}
	ruler = {}
	commanders = {}
	ig_leaders = {}
	armies = []
	fleets = []
	battles = []
	fronts = []
	naval_battles = []
	region_devastation = {}
	tax_breakdown = {}
	prestige_bonus = 0.0
	prestige_breakdown = {}
	world_ranks = {}
	minting_income = 0.0
	ongoing_diplomacy = {}
	expulsions = {}
	influence_capacity = 100.0
	influence_upkeep = 0.0
	influence_net = 100.0
	strait_income = 0.0
	strait_toll_paid = 0.0
	strait_bypass_convoy_extra = 0.0
	strait_routing_mode = "auto"
	strait_breakdown = []
	strait_policies = {}
	building_profits = {}
	building_efficiencies = {}
	building_loss_weeks = {}
	market_connection_mode = {}
	capital_override = ""
	market_capital_id = ""
	capital_move_cooldown = 0
	market_capital_move_cooldown = 0
	innovation_cap = 50.0 + clampf(literacy, 0.0, 100.0) * 1.5
	tech_spread = 20.0
	tech_spread_progress = {}
	monetary_standard = Data.starting_monetary_standard(player, bool(meta.get("recognized", true)))
	monetary_stance = 0
	var base_gdpm: float = float(meta.get("gdp", 20.0))
	gold_reserve = clampf(base_gdpm * 6500.0 + (45000.0 if monetary_standard == "gold_standard" else 0.0), 35000.0, 2200000.0)
	silver_reserve = clampf(base_gdpm * 5200.0 + (60000.0 if monetary_standard == "silver_standard" else 0.0), 30000.0, 1800000.0)
	reserve_target = maxf(60000.0, base_gdpm * 65000.0)
	reserve_ratio = 1.0
	currency_value = 1.0
	inflation_rate = float(Data.MONETARY_STANDARDS.get(monetary_standard, {}).get("base_inflation", 0.008))
	bullion_weekly_gold = 0.0
	bullion_weekly_silver = 0.0
	trade_balance_val = 0.0
	world_state_rev += 1
	_reset_world_rev = world_state_rev

	for g in Data.GROUPS:
		ig_stance[g.name] = 0
	company_holdings = {}
	for cid_comp in companies:
		company_prosperity[cid_comp] = 35.0
	for ag in Data.AGITATORS:
		if int(ag.year) <= 1836 and (player in ag.countries) and agitators.active.size() < 1:
			agitators.active.append(ag.id)

	tariffs = {}
	for good in Data.GOODS:
		tariffs[good] = 1
		subventions[good] = 0
	for region in data.regions:
		owners[region.id] = region.owner
		initial_owners[region.id] = region.owner
		var raw_bn: String = str(region.get("base_name", region.name)).strip_edges()
		var p_bn: int = raw_bn.find("（")
		if p_bn > 0 and raw_bn.ends_with("）"):
			raw_bn = raw_bn.substr(0, p_bn).strip_edges()
		regions_meta[region.id] = {
			"id": str(region.id),
			"name": region.name,
			"base_name": raw_bn,
			"geo_area": float(region.get("geo_area", 0.0)),
			"parent_state": str(region.get("parent_state", region.id)),
			"population": region.population,
			"resource": region.resource,
			"terrain": region.terrain,
			"center": region.center,
			"neighbors": region.get("neighbors", []).duplicate(false),
			"coastal": bool(region.get("coastal", false)),
			"malaria": int(region.get("malaria", 0)),
			"continent": str(region.get("continent", "")),
			"incorporated": bool(region.get("incorporated", true)),
			"arable_land": int(region.get("arable_land", 25)),
			"grain_crop": str(region.get("grain_crop", "farm")),
			"resources": region.get("resources", {}).duplicate(false),
			"claims": region.get("claims", []).duplicate(false),
			"cultures": region.get("cultures", []).duplicate(false),
			"religions": region.get("religions", []).duplicate(false),
			"starting_buildings": region.get("starting_buildings", {}).duplicate(false),
			"slave_share": float(region.get("slave_share", 0.0)),
		}
		if EmpireData.HISTORICAL_TREATY_PORT_REGIONS.has(region.id):
			var htp: Dictionary = EmpireData.HISTORICAL_TREATY_PORT_REGIONS[region.id]
			regions_meta[region.id]["is_treaty_port"] = true
			regions_meta[region.id]["treaty_port_name"] = str(htp.get("port_name", region.name))
			regions_meta[region.id]["treaty_port_host"] = str(htp.get("host", ""))
		if region.owner == player:
			var sb: Dictionary = region.get("starting_buildings", {})
			if not sb.is_empty():
				var typed_sb: Dictionary = {}
				for bid in sb:
					var lvl_v: int = int(sb[bid])
					if lvl_v > 0 and Data.BUILDINGS.has(str(bid)):
						typed_sb[str(bid)] = lvl_v
				buildings[region.id] = typed_sb if not typed_sb.is_empty() else _default_region_buildings(region.get("resource", ""))
			else:
				buildings[region.id] = _default_region_buildings(region.get("resource", ""))
			private_levels[region.id] = {}
			production_methods[region.id] = {}

	var cap_id: String = capital_region()
	_split_parent_allow = {}
	_native_interests_cache_rev = -1
	_native_interests_cache = {}
	var _p_init_sets: Dictionary = {}
	for init_rid_v in initial_owners:
		var init_rid: String = str(init_rid_v)
		var init_ps: String = str(regions_meta.get(init_rid, {}).get("parent_state", ""))
		if init_ps == "":
			continue
		if not _p_init_sets.has(init_ps):
			_p_init_sets[init_ps] = {}
		(_p_init_sets[init_ps] as Dictionary)[str(initial_owners[init_rid_v])] = true
	for ps_k in _p_init_sets:
		if (_p_init_sets[ps_k] as Dictionary).size() >= 2:
			_split_parent_allow[str(ps_k)] = true
	_seed_starting_buildings(cap_id)
	_seed_initial_private_ownership()
	for cid_comp_h in companies:
		ensure_company_holding(str(cid_comp_h))
	ForexEngine.init_forex_and_zones(self)
	PopEngine.init_world_ai_baselines(self)
	FinanceEngine.init_exchanges_and_markets(self)
	var scen_approvals: Dictionary = Data.COUNTRY_SCENARIOS.get(player, {}).get("group_approval", {})
	for group in Data.GROUPS:
		group_approval[group.name] = clampi(int(group.approval) + int(scen_approvals.get(group.name, 0)), -10, 10)
	relations = _initial_relations()
	for other_cid in countries:
		if other_cid == player:
			continue
		var rel_v: float = float(relations.get(other_cid, 0))
		var suz_v: float = 35.0 if suzerain_id(other_cid) == player else 0.0
		country_leverage[other_cid] = clampf(maxf(0.0, rel_v * 0.4) + suz_v, 0.0, 90.0)
	for sub_cid in subject_ids():
		var raw_st: String = str(countries.get(sub_cid, {}).get("subject_type", "dominion"))
		if not Data.SUBJECT_TYPES.has(raw_st):
			raw_st = "dominion"
			countries[sub_cid]["subject_type"] = raw_st
		var st_spec: Dictionary = Data.SUBJECT_TYPES[raw_st]
		subject_autonomy[sub_cid] = int(st_spec.get("tier", 1))
		subject_liberty_desire[sub_cid] = float(st_spec.get("ld_base", 36.0))
	_seed_starting_diplomacy()
	_seed_starting_bloc()
	PoliticsEngine.sync_institutions_to_laws(self, true)
	PoliticsEngine.seed_government_coalition(self)
	pending_treaty = {}
	currency_history = []
	forex_history = {}
	population_history = []
	sol_history = []
	conflict.reset()
	conflict.set_display_names(countries, regions_meta)
	MilitaryEngine.init_characters(self)
	PoliticsEngine.sync_heir_state(self, true)
	DiplomacyEngine.sync_dynamic_country_names(self)
	_reset_world_rev = world_state_rev
	MilitaryEngine.init_forces(self)
	DiplomacyEngine.init_historical_1836_wars(self)
	PoliticsEngine.refresh_parties(self)
	PopEngine.init_player_pops(self)
	NationalitiesEngine.init_all_homelands_and_country_cultures(self)
	MarketEngine.recalculate(self, false)
	PopEngine.step_pops(self, true)
	recalculate(false, true)
	_cached_clout_key = ""
	_recompute_group_clouts()
	PoliticsEngine.refresh_parties(self)
	history.append(gdp)
	population_history.append(population)
	sol_history.append(sol)
	for fcode_v in Data.WORLD_CURRENCY_ORDER:
		var fcode: String = str(fcode_v)
		forex_history[fcode] = [float(forex_rates.get(fcode, 1.0))]
	var cap_name: String = regions_meta.get(cap_id, {}).get("name", meta.capital)
	var suz: String = suzerain_id()
	var dawn_extra: String = ("（%s %s）" % [country_name(suz), subject_type_name(player)]) if suz != "" else ""
	log_entry("1836年的黎明", "执掌%s%s，以%s为枢纽开启维多利亚时代的变革之路。" % [meta.name, dawn_extra, cap_name])


func _seed_starting_diplomacy() -> void:
	expand_completed_tech_prereqs()
	var dp: Dictionary = Data.INITIAL_DIPLOMACY.get(player, {})
	if dp.is_empty():
		return
	for target_arr_pair in [
		["defensive_pacts", defensive_pacts, 12.0],
		["alliances", alliances, 20.0],
		["guarantees", guarantees, 15.0],
		["trade_pacts", trade_pacts, 15.0],
		["investment_rights", investment_rights, 18.0],
		["treaty_ports", treaty_ports, 10.0],
		["embargoes", embargoes, 0.0],
		["rivals", rivals, 0.0],
	]:
		var key_n: String = str(target_arr_pair[0])
		var dst_arr: Array = target_arr_pair[1]
		var lev_gain: float = float(target_arr_pair[2])
		for raw_cid in dp.get(key_n, []):
			var cid_s := str(raw_cid)
			if cid_s != "" and cid_s != player and countries.has(cid_s) and not (cid_s in dst_arr):
				dst_arr.append(cid_s)
				if lev_gain > 0.0:
					country_leverage[cid_s] = minf(100.0, float(country_leverage.get(cid_s, 0.0)) + lev_gain)
	var tr_map: Dictionary = dp.get("truces", {})
	for t_cid in tr_map:
		var cid_t := str(t_cid)
		if countries.has(cid_t) and cid_t != player:
			truces[cid_t] = clampi(int(tr_map[t_cid]), 1, 520)
	var ob_map: Dictionary = dp.get("obligations", {})
	for o_cid in ob_map:
		var cid_o := str(o_cid)
		if countries.has(cid_o) and cid_o != player:
			obligations[cid_o] = clampi(int(ob_map[o_cid]), 1, 20)
	for r_cid in rivals:
		if relations.has(r_cid):
			relations[r_cid] = mini(int(relations[r_cid]), -55)


func _seed_starting_bloc() -> void:
	var bdef: Dictionary = Data.INITIAL_BLOCS.get(player, {})
	if bdef.is_empty():
		return
	var mems: Array = []
	for m in bdef.get("members", []):
		var sm := str(m)
		if sm != "" and sm != player and countries.has(sm) and not (sm in mems):
			mems.append(sm)
	if str(bdef.get("identity", "")) == "sovereign_empire":
		for sub_c in subject_ids():
			if not (sub_c in mems):
				mems.append(sub_c)
	var start_prins: Array = Array(bdef.get("principles", [])).duplicate()
	var start_p_levels: Dictionary = {}
	for sp_k in start_prins:
		start_p_levels[str(sp_k)] = 1
	power_bloc = {
		"name": str(bdef.get("name", "势力集团")),
		"identity": str(bdef.get("identity", "sovereign_empire")),
		"leader": player,
		"cohesion": float(bdef.get("cohesion", 72.0)),
		"principles": start_prins,
		"principle_levels": start_p_levels,
		"members": mems,
	}


func _apply_starting_laws(cid: String, meta: Dictionary, scen_laws: Array) -> void:
	var gov: String = str(meta.get("government", ""))
	var is_rec: bool = bool(meta.get("recognized", false))
	var is_rep: bool = ("共和" in gov) or ("联邦" in gov) or (cid in ["USA", "SWI", "UCA", "MEX", "CLM", "VNZ", "ECU", "NPU", "SPU", "BOL", "CHL", "ARG", "URU", "PRG", "HAI", "TEX"])
	var base: Array = []
	if is_rep:
		base = [
			"presidential_republic", "landed_voting", "racial_segregation", "freedom_of_conscience",
			"hereditary_bureaucrats", "national_militia", "interventionism", "protectionism",
			"per_capita_tax", "tenant_farmers", "no_colonial_affairs", "traditional_credit",
			"local_police", "church_schools", "charity_hospitals", "censorship",
			"no_workers_protections", "legal_guardianship", "no_welfare", "migration", "legacy_slavery",
		]
	elif is_rec:
		base = [
			"monarchy", "autocracy", "national_supremacy", "state_religion",
			"hereditary_bureaucrats", "peasant_levies", "interventionism", "mercantilism",
			"land_tax", "tenant_farmers", "no_colonial_affairs", "traditional_credit",
			"local_police", "church_schools", "charity_hospitals", "state_censorship",
			"no_workers_protections", "legal_guardianship", "no_welfare", "migration", "abolition",
		]
	else:
		base = [
			"monarchy", "autocracy", "national_supremacy", "state_religion",
			"hereditary_bureaucrats", "peasant_levies", "traditionalism", "mercantilism",
			"land_tax", "serfdom", "no_colonial_affairs", "traditional_credit",
			"local_police", "no_schools", "no_health", "state_censorship",
			"no_workers_protections", "legal_guardianship", "no_welfare", "migration", "legacy_slavery",
		]
	passed_laws = []
	for lid in base:
		enact_law_immediate(lid)
	match cid:
		"USA":
			for lid in ["wealth_voting", "frontier_colonization", "national_militia"]:
				enact_law_immediate(lid)
		"GBR":
			for lid in ["wealth_voting", "army"]:
				enact_law_immediate(lid)
		"FRA":
			for lid in ["wealth_voting", "army"]:
				enact_law_immediate(lid)
		"RUS", "AUS":
			enact_law_immediate("serfdom")
		"JAP", "KOR":
			for lid in ["isolationism", "closed_borders"]:
				enact_law_immediate(lid)
		"CHI":
			enact_law_immediate("closed_borders")
		"BRZ":
			for lid in ["landed_voting", "agrarianism", "slave_trade", "frontier_colonization"]:
				enact_law_immediate(lid)
		"PAP", "TIB":
			enact_law_immediate("theocracy")
	for lid in scen_laws:
		enact_law_immediate(str(lid))


func owned_region_ids() -> Array:
	return buildings.keys()


func max_companies(cid: String = "") -> int:
	return FinanceEngine.max_companies_for(self, cid)


func _default_region_buildings(res_name: String) -> Dictionary:
	if Data.COUNTRY_SCENARIOS.has(player):
		return {"farm": 1}
	match res_name:
		"白银":
			return {"farm": 1, "silver_mine": 1}
		"黄金":
			return {"farm": 1, "gold_fields": 1}
		"煤炭":
			return {"farm": 1, "coal": 1}
		"铁矿":
			return {"farm": 1, "iron": 1}
		"木材":
			return {"farm": 1, "logging": 1}
		"棉花":
			return {"farm": 1, "cotton": 1}
		"丝绸":
			return {"farm": 1, "silk_plantation": 1}
		"港口":
			return {"farm": 1, "port": 1, "fishing": 1}
		"谷物":
			return {"farm": 1, "ranch": 1}
		_:
			return {"farm": 1}


func _seed_starting_buildings(capital: String) -> void:
	if Data.COUNTRY_SCENARIOS.has(player):
		var scen: Dictionary = Data.COUNTRY_SCENARIOS[player]
		var s_regions: Dictionary = scen.get("regions", {})
		for rid in s_regions:
			if buildings.has(rid) and not s_regions[rid].is_empty():
				buildings[rid] = s_regions[rid].duplicate()
		var s_priv: Dictionary = scen.get("private", {})
		for rid in s_priv:
			if not buildings.has(rid):
				continue
			var clamped: Dictionary = {}
			for bid in s_priv[rid]:
				var cap_lvl: int = int(buildings[rid].get(bid, 0))
				if cap_lvl > 0:
					clamped[bid] = mini(cap_lvl, int(s_priv[rid][bid]))
			private_levels[rid] = clamped
		var s_methods: Dictionary = scen.get("methods", {})
		for rid in s_methods:
			if buildings.has(rid) and not s_methods[rid].is_empty():
				production_methods[rid] = s_methods[rid].duplicate()
	if not buildings.has(capital):
		return
	if buildings[capital].is_empty():
		buildings[capital] = {"farm": 2, "logging": 1, "tools": 1, "textile": 1, "trade_center": 1, "port": 1, "government_admin": 1}
		private_levels[capital] = {"textile": 1}
	if buildings.has("STATE_HOME_COUNTIES"):
		buildings["STATE_HOME_COUNTIES"]["monument_big_ben"] = maxi(1, int(buildings["STATE_HOME_COUNTIES"].get("monument_big_ben", 0)))
	if buildings.has("STATE_BEIJING"):
		buildings["STATE_BEIJING"]["monument_forbidden_city"] = maxi(1, int(buildings["STATE_BEIJING"].get("monument_forbidden_city", 0)))
	if buildings.has("STATE_MOSCOW"):
		buildings["STATE_MOSCOW"]["monument_kremlin"] = maxi(1, int(buildings["STATE_MOSCOW"].get("monument_kremlin", 0)))
	for rid in buildings:
		var rmeta: Dictionary = regions_meta.get(rid, {})
		var res_str: String = str(rmeta.get("resource", ""))
		if res_str == "黄金" and int(buildings[rid].get("gold_fields", 0)) == 0 and int(buildings[rid].get("gold_mine", 0)) == 0:
			buildings[rid]["gold_fields"] = 1
		elif res_str == "白银" and int(buildings[rid].get("silver_mine", 0)) == 0:
			buildings[rid]["silver_mine"] = 1
		if int(buildings[rid].get("construction", 0)) > 0:
			var pm_map: Dictionary = production_methods.get(rid, {})
			if not pm_map.has("construction"):
				pm_map["construction"] = "steam" if ("mechanization" in completed_tech) else "basic"
				production_methods[rid] = pm_map


func _seed_initial_private_ownership() -> void:
	var econ_law: String = active_law_in_group("economic_system")
	if econ_law == "command_economy":
		return
	var share: float = 0.78 if econ_law in ["investment", "interventionism"] else 0.75
	const STATE_CIVIC := {
		"government_admin": true, "university": true, "barracks": true, "naval_base": true,
		"construction": true, "port": true, "conscription_center": true, "arts_academy": true,
	}
	for rid in buildings:
		var bmap: Dictionary = buildings[rid]
		var pmap: Dictionary = private_levels.get(rid, {})
		for bid_v in bmap:
			var bid: String = str(bid_v)
			if STATE_CIVIC.has(bid):
				continue
			if bool(Data.BUILDINGS.get(bid, {}).get("monument", false)):
				continue
			var lvl: int = int(bmap[bid])
			if lvl < 2:
				continue
			if int(pmap.get(bid, 0)) > 0:
				continue
			var priv_lv: int = clampi(int(round(float(lvl) * share)), 0, lvl - 1)
			if priv_lv > 0:
				pmap[bid] = priv_lv
		private_levels[rid] = pmap


func _initial_relations() -> Dictionary:
	var result: Dictionary = {}
	for id in countries:
		if id != player:
			result[id] = 0
	for other_id in Data.RELATION_SEEDS:
		var map: Dictionary = Data.RELATION_SEEDS[other_id]
		if other_id != player and map.has(player) and result.has(other_id):
			result[other_id] = int(map[player])
	if Data.RELATION_SEEDS.has(player):
		var own_map: Dictionary = Data.RELATION_SEEDS[player]
		for id in own_map:
			if result.has(id):
				result[id] = int(own_map[id])
	var my_suz: String = suzerain_id()
	for id in result:
		var their_suz: String = str(countries[id].get("subject_of", ""))
		if their_suz == player:
			result[id] = maxi(int(result[id]), 55)
		elif my_suz != "" and id == my_suz:
			result[id] = maxi(int(result[id]), 45)
		elif my_suz != "" and their_suz == my_suz:
			result[id] = maxi(int(result[id]), 25)
	return result


func suzerain_id(country_id: String = "") -> String:
	return DiplomacyEngine.suzerain_id(self, country_id)


func subject_ids(country_id: String = "") -> Array[String]:
	return DiplomacyEngine.subject_ids(self, country_id)


func subject_type_id(country_id: String = "") -> String:
	var key := country_id if country_id != "" else player
	return DiplomacyEngine.subject_type_id(self, key)


func subject_type_name(country_id: String = "") -> String:
	var key := country_id if country_id != "" else player
	return DiplomacyEngine.subject_type_name(DiplomacyEngine.subject_type_id(self, key))


func effective_map_color_owner(country_id: String = "") -> String:
	var key := country_id if country_id != "" else player
	return DiplomacyEngine.effective_map_color_owner(self, key)


func active_wars_for_country(cid: String = "") -> Array:
	var target_cid: String = cid if cid != "" else player
	return DiplomacyEngine.active_wars_for_country(self, target_cid)


func country_name(id: String = "") -> String:
	var key := id if id != "" else player
	return countries.get(key, {}).get("name", key)


func capital_region() -> String:
	if capital_override != "" and str(owners.get(capital_override, "")) == player and buildings.has(capital_override):
		return capital_override
	var preferred: String = str(Data.CAPITAL_REGIONS.get(player, ""))
	if preferred != "" and str(owners.get(preferred, "")) == player and buildings.has(preferred):
		return preferred
	if preferred != "" and buildings.has(preferred):
		return preferred
	var def_r: String = str(countries.get(player, {}).get("default_region", "STATE_DISTRICT_OF_COLUMBIA"))
	if def_r != "" and str(owners.get(def_r, "")) == player:
		return def_r
	for rid_k in buildings.keys():
		if str(owners.get(str(rid_k), "")) == player:
			return str(rid_k)
	return def_r


func market_capital_region() -> String:
	if market_capital_id != "" and str(owners.get(market_capital_id, "")) == player and buildings.has(market_capital_id):
		return market_capital_id
	return capital_region()


func can_move_capital(rid: String) -> Dictionary:
	if rid == "" or not regions_meta.has(rid):
		return {"ok": false, "reason": "无效的目标州域。"}
	if str(owners.get(rid, "")) != player or not buildings.has(rid):
		return {"ok": false, "reason": "只能迁都至本国实际管辖的州域。"}
	if rid == capital_region():
		return {"ok": false, "reason": "该州已是当前国家首都。"}
	if colonial_states.has(rid) or not bool(regions_meta.get(rid, {}).get("incorporated", true)):
		return {"ok": false, "reason": "未建制殖民地不可设为国家首都，请先完成州域建制整合。"}
	if not conflict.state.is_empty() and str(conflict.state.get("phase", "")) == "war":
		return {"ok": false, "reason": "战时不可举行迁都大典，请先结束当前战争。"}
	if capital_move_cooldown > 0:
		return {"ok": false, "reason": "迁都冷却中，尚需 %d 周。" % capital_move_cooldown}
	if treasury < 15000.0:
		return {"ok": false, "reason": "迁都需 £15,000 行政与宫署搬迁经费（当前国库 £%.0f）。" % treasury}
	return {"ok": true, "cost": 15000.0, "reason": "斥资 £15,000 将国家行政首都迁往本州（冷却 52 周）。"}


func move_capital(rid: String) -> bool:
	last_error = ""
	var chk: Dictionary = can_move_capital(rid)
	if not bool(chk.get("ok", false)):
		last_error = str(chk.get("reason", "无法迁都。"))
		return false
	var old_cap: String = capital_region()
	treasury -= 15000.0
	capital_override = rid
	capital_move_cooldown = 52
	if countries.has(player) and countries[player] is Dictionary:
		countries[player]["default_region"] = rid
	_cached_cold_day = -1
	topology_rev += 1
	world_state_rev += 1
	recalculate(false, true)
	var old_nm: String = str(regions_meta.get(old_cap, {}).get("name", old_cap))
	var new_nm: String = str(regions_meta.get(rid, {}).get("name", rid))
	var mkt_note: String = "（市场中心同步迁至%s）" % new_nm if market_capital_id == "" else ("（市场中心仍保留在%s）" % str(regions_meta.get(market_capital_region(), {}).get("name", market_capital_region())))
	log_entry("迁都大典", "政府斥资 £15,000 将国家首都由「%s」迁至「%s」%s。" % [old_nm, new_nm, mkt_note])
	return true


func can_move_market_capital(rid: String) -> Dictionary:
	if rid == "" or not regions_meta.has(rid):
		return {"ok": false, "reason": "无效的目标州域。"}
	if str(owners.get(rid, "")) != player or not buildings.has(rid):
		return {"ok": false, "reason": "只能将市场中心迁至本国实际管辖的州域。"}
	if rid == market_capital_region():
		return {"ok": false, "reason": "该州已是当前国家市场中心。"}
	if market_capital_move_cooldown > 0:
		return {"ok": false, "reason": "市场中心迁移冷却中，尚需 %d 周。" % market_capital_move_cooldown}
	if treasury < 8000.0:
		return {"ok": false, "reason": "迁移市场中心需 £8,000 交易所与关务枢纽迁建费（当前国库 £%.0f）。" % treasury}
	return {"ok": true, "cost": 8000.0, "reason": "斥资 £8,000 将国家市场中心迁至本州（冷却 26 周；无法陆路或经海港航线抵达该中心的地块将失去市场接入度）。"}


func move_market_capital(rid: String) -> bool:
	last_error = ""
	var chk: Dictionary = can_move_market_capital(rid)
	if not bool(chk.get("ok", false)):
		last_error = str(chk.get("reason", "无法迁移市场中心。"))
		return false
	var old_mkt: String = market_capital_region()
	treasury -= 8000.0
	market_capital_id = rid
	market_capital_move_cooldown = 26
	topology_rev += 1
	world_state_rev += 1
	recalculate(false, true)
	var old_nm: String = str(regions_meta.get(old_mkt, {}).get("name", old_mkt))
	var new_nm: String = str(regions_meta.get(rid, {}).get("name", rid))
	var iso_cnt: int = isolated_regions.size()
	var iso_note: String = (" ⚠ 警告：迁移后共有 %d 个州无法抵达新市场中心，接入度降为 0%%！" % iso_cnt) if iso_cnt > 0 else " 全国各州均已连通新市场中心。"
	log_entry("迁移市场中心", "全国商品交易所与市场中枢由「%s」迁至「%s」（耗资 £8,000）。%s" % [old_nm, new_nm, iso_note])
	return true


func market_connection_label(rid: String) -> String:
	var mode: String = str(market_connection_mode.get(rid, ""))
	match mode:
		"capital":
			return "市场中心"
		"land":
			return "陆路直通"
		"sea":
			return "海运连通"
		"isolated":
			return "孤立无接入"
	if is_region_isolated(rid):
		return "孤立无接入"
	return "市场连通"


func day_in_week() -> int:
	return posmod(day, 7)


func _effective_day() -> int:
	return day if int(day / 7) == week else (week * 7 + posmod(day, 7))


func date_text() -> String:
	var eff_d := _effective_day()
	if _cached_date_day == eff_d and _cached_date_str != "":
		return _cached_date_str
	if _start_unix < 0:
		_start_unix = Time.get_unix_time_from_datetime_dict({"year": 1836, "month": 1, "day": 1, "hour": 0, "minute": 0, "second": 0})
	var date := Time.get_datetime_dict_from_unix_time(_start_unix + eff_d * 86400)
	_cached_date_day = eff_d
	_cached_date_str = "%d年 %02d月 %02d日" % [date.year, date.month, date.day]
	return _cached_date_str


func log_entry(title: String, body: String) -> void:
	journal.push_front({"title": title, "body": body, "date": date_text()})
	if journal.size() > 60:
		journal.resize(60)


func cold_level() -> float:
	if _cached_cold_day == week and _cached_cold_player == player:
		return _cached_cold_val
	var latitude: float = absf(latitude_of(capital_region()))
	var season: float = (1.0 + cos(region_season_phase(capital_region()) * TAU)) * 0.5
	_cached_cold_day = week
	_cached_cold_player = player
	_cached_cold_val = clampf((latitude - 20.0) / 45.0, 0.0, 1.0) * season
	return _cached_cold_val


func productivity(region_id: String, building_id: String = "") -> float:
	var base := 1.0
	if "mechanization" in completed_tech:
		base *= 1.12
	if "electricity" in completed_tech:
		base *= 1.15
	if "chemistry" in completed_tech:
		base *= 1.1
	if "atmospheric_engine" in completed_tech:
		base *= 1.05
	if "bessemer" in completed_tech:
		base *= 1.08
	if "nitroglycerin" in completed_tech:
		base *= 1.06
	if "combustion_engine" in completed_tech:
		base *= 1.10
	if buildings.get(region_id, {}).get("rail", 0) > 0:
		base *= 1.15
	if building_id != "":
		for company in companies:
			var spec = Data.COMPANIES.get(company, {})
			if not spec.is_empty() and str(spec.building) == building_id and buildings.get(region_id, {}).get(spec.building, 0) > 0:
				var ch_bonus: float = float(Data.COMPANY_CHARTERS.get(str(company_charters.get(company, "")), {}).get("output", 0.0))
				base *= (1.10 + ch_bonus)
	return base * market_access.get(region_id, 1.0)


func _method_inputs(region_id: String, building_id: String) -> Dictionary:
	return MarketEngine.method_inputs(self, region_id, building_id)


func _method_output(region_id: String, building_id: String) -> Dictionary:
	return MarketEngine.method_output(self, region_id, building_id)


# 国债票面周息：随通胀与债务负担率上升（信用越差，借新还旧越贵）。
func bond_interest_rate() -> float:
	var base: float = 0.0035
	base += maxf(0.0, inflation_rate) * 0.6
	base += clampf(bond_debt / maxf(1.0, credit_limit), 0.0, 1.0) * 0.004
	return clampf(base, 0.001, 0.02)


func issue_bond(amount: float) -> bool:
	last_error = ""
	if amount <= 0.0:
		last_error = "国债发行额无效。"
		return false
	if bond_debt + amount > credit_limit:
		last_error = "国债余额已达信用上限 £%.0f，无法继续发行。" % credit_limit
		return false
	# 国债不是印钱：国内私人资本优先认购（从投资池划出），不足部分由外国资本承购并形成金银流入。
	var dom_buy: float = minf(amount * 0.65, maxf(0.0, investment_pool))
	var for_buy: float = amount - dom_buy
	investment_pool -= dom_buy
	bond_holders["domestic"] = float(bond_holders.get("domestic", 0.0)) + dom_buy
	bond_holders["foreign"] = float(bond_holders.get("foreign", 0.0)) + for_buy
	gold_reserve += for_buy * 0.02
	bond_debt += amount
	treasury += amount
	log_entry("发行国债", "发行 £%.0f 国债：国内资本认购 £%.0f、外资承购 £%.0f，票面周息 %.2f%%。" % [amount, dom_buy, for_buy, bond_interest_rate() * 100.0])
	recalculate(false, false)
	return true


func repay_bond(amount: float) -> bool:
	last_error = ""
	if amount <= 0.0:
		last_error = "偿还金额无效。"
		return false
	if bond_debt <= 0.0:
		last_error = "当前没有未偿国债。"
		return false
	var pay: float = minf(amount, bond_debt)
	if treasury < pay:
		last_error = "国库现款不足，无法偿还 £%.0f 国债。" % pay
		return false
	bond_debt -= pay
	treasury -= pay
	# 本金按持有人结构归还：国内部分回到私人资本池，外资部分流出金银储备。
	var dom_bal: float = float(bond_holders.get("domestic", 0.0))
	var for_bal: float = float(bond_holders.get("foreign", 0.0))
	var tot_bal: float = maxf(1.0, dom_bal + for_bal)
	var dom_pay: float = pay * dom_bal / tot_bal
	var for_pay: float = pay - dom_pay
	bond_holders["domestic"] = maxf(0.0, dom_bal - dom_pay)
	bond_holders["foreign"] = maxf(0.0, for_bal - for_pay)
	investment_pool += dom_pay
	gold_reserve = maxf(0.0, gold_reserve - for_pay * 0.02)
	log_entry("偿还国债", "已提前偿还 £%.0f 国债，未偿余额降至 £%.0f。" % [pay, bond_debt])
	recalculate(false, false)
	return true


var _recalc_clean_sig: String = ""


func _current_recalc_sig() -> String:
	return "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
		week, topology_rev, world_state_rev, tax_level, gov_wage_level, mil_wage_level,
		monetary_stance, passed_laws.size(), completed_tech.size(), queue.size(),
		conflict.state.size() if conflict != null else 0,
	]


func _clamp_runtime_numerics() -> void:
	population = clampf(population if is_finite(population) else 0.05, 0.001, 5000.0)
	var pop_heads: float = maxf(1000.0, population * 1000000.0)
	treasury = clampf(treasury if is_finite(treasury) else 0.0, -1e11, 1e11)
	gdp = clampf(gdp if is_finite(gdp) else 50000.0, 1000.0, 1e12)
	income = clampf(income if is_finite(income) else 0.0, -1e10, 1e10)
	expenses = clampf(expenses if is_finite(expenses) else 0.0, 0.0, 1e10)
	balance = clampf(balance if is_finite(balance) else 0.0, -1e10, 1e10)
	investment_pool = clampf(investment_pool if is_finite(investment_pool) else 0.0, 0.0, 1e11)
	bond_debt = clampf(bond_debt if is_finite(bond_debt) else 0.0, 0.0, 1e11)
	if bond_holders is Dictionary:
		bond_holders["domestic"] = clampf(float(bond_holders.get("domestic", 0.0)) if is_finite(float(bond_holders.get("domestic", 0.0))) else 0.0, 0.0, 1e11)
		bond_holders["foreign"] = clampf(float(bond_holders.get("foreign", 0.0)) if is_finite(float(bond_holders.get("foreign", 0.0))) else 0.0, 0.0, 1e11)
	gold_reserve = clampf(gold_reserve if is_finite(gold_reserve) else 0.0, 0.0, 1e11)
	silver_reserve = clampf(silver_reserve if is_finite(silver_reserve) else 0.0, 0.0, 1e11)
	radicals = clampf(radicals if is_finite(radicals) else 0.0, 0.0, pop_heads)
	loyalists = clampf(loyalists if is_finite(loyalists) else 0.0, 0.0, pop_heads)
	manpower_pool = clampf(manpower_pool if is_finite(manpower_pool) else 0.0, 0.0, 1e9)
	sol = clampf(sol if is_finite(sol) else 8.0, 1.0, 60.0)
	literacy = clampf(literacy if is_finite(literacy) else 20.0, 0.0, 100.0)
	prestige = clampf(prestige if is_finite(prestige) else 0.0, 0.0, 1e7)
	prestige_bonus = clampf(prestige_bonus if is_finite(prestige_bonus) else 0.0, -1e6, 1e6)
	influence = clampf(influence if is_finite(influence) else 0.0, 0.0, 100.0)
	authority = clampf(authority if is_finite(authority) else 0.0, 0.0, 100.0)
	infamy = clampf(infamy if is_finite(infamy) else 0.0, 0.0, 200.0)
	army = clampi(army, 0, 100000)
	navy = clampi(navy, 0, 50000)


func sync_player_country_mirror() -> void:
	_clamp_runtime_numerics()
	if not countries.has(player):
		return
	var c: Dictionary = countries[player]
	c["gdp"] = gdp / 1000000.0
	c["population"] = population
	c["army"] = army
	c["navy"] = navy
	c["treasury"] = treasury
	c["sol"] = sol
	c["literacy"] = clampf(literacy * 0.01 if literacy > 1.0 else literacy, 0.0, 1.0)
	c["prestige"] = prestige
	c["laws"] = passed_laws.duplicate()
	c["tech"] = completed_tech.duplicate()


func recalculate(update_shortage: bool = false, force_world_ranks: bool = true) -> void:
	if _defer_recalc and not update_shortage:
		_deferred_recalc_dirty = true
		_deferred_recalc_ranks = _deferred_recalc_ranks or force_world_ranks
		return
	DiplomacyEngine.sync_dynamic_country_names(self)
	MarketEngine.recalculate(self, update_shortage)
	sync_player_country_mirror()
	if force_world_ranks or world_ranks.is_empty():
		DiplomacyEngine.refresh_world_prestige_and_ranks(self)
	DiplomacyEngine.refresh_influence(self)
	sync_player_country_mirror()
	_recalc_clean_sig = _current_recalc_sig()


func tick() -> void:
	for _i in range(7):
		tick_day()


func tick_day() -> bool:
	const DAY_FRAC := 1.0 / 7.0
	day += 1
	_tick_construction(DAY_FRAC)
	DiplomacyEngine.tick_diplomacy_daily(self, DAY_FRAC)
	_tick_research_daily(DAY_FRAC)
	_tick_colonies(DAY_FRAC)
	var day_mil: Dictionary = MilitaryEngine.tick_military(self, DAY_FRAC)
	_mil_accum["battle_warscore_delta"] = float(_mil_accum.get("battle_warscore_delta", 0.0)) + float(day_mil.get("battle_warscore_delta", 0.0))
	_mil_accum["raid_bonus"] = float(_mil_accum.get("raid_bonus", 0.0)) + float(day_mil.get("raid_bonus", 0.0))
	_mil_accum["blockade_bonus"] = float(_mil_accum.get("blockade_bonus", 0.0)) + float(day_mil.get("blockade_bonus", 0.0))
	_mil_accum["escort_power"] = float(_mil_accum.get("escort_power", 0.0)) + float(day_mil.get("escort_power", 0.0))
	var dow := posmod(day, 7)
	var wk_upcoming := int(day / 7) + 1
	if dow == 0:
		_settle_week()
		return true
	elif dow == 2:
		if wk_upcoming > 0 and posmod(wk_upcoming, 13) == 6:
			DiplomacyEngine.tick_foreign_capital_inflow(self)
	elif dow == 3:
		PopEngine.step_world_ai(self)
		DiplomacyEngine.tick_ai_diplomacy_slice(self, posmod(wk_upcoming, 13), 13)
	elif dow == 4:
		if wk_upcoming == 2 or (wk_upcoming > 2 and posmod(wk_upcoming, 13) == 9):
			var adj0: Dictionary = DiplomacyEngine._border_map(self)
			var actors0: Array = DiplomacyEngine._ai_actors(self)
			DiplomacyEngine._ai_colonial_selection(self, actors0, adj0)
	elif dow == 5:
		# Stagger full 150-country prestige ranking onto day 5
		DiplomacyEngine.refresh_world_prestige_and_ranks(self)
	return false


# 招募队列：每周推进一次，完成后才真正增加现役兵力。
func _tick_recruitment() -> void:
	if recruitment.is_empty():
		return
	var finished: Array = []
	for i in range(recruitment.size()):
		var r: Dictionary = recruitment[i]
		r["weeks_left"] = int(r.get("weeks_left", 1)) - 1
		if int(r["weeks_left"]) <= 0:
			finished.append(i)
	for k in range(finished.size() - 1, -1, -1):
		var idx: int = int(finished[k])
		_apply_recruitment(recruitment[idx])
		recruitment.remove_at(idx)


func _pick_target_formation(list: Array, preferred_id: String = "", is_navy: bool = false) -> Dictionary:
	if list.is_empty():
		return {}
	if preferred_id != "":
		for item in list:
			if str(item.get("id", "")) == preferred_id:
				return item
	# 按缺编/现有规模均衡分配：优先补给规模最小或有缺额的编队，避免全部堆进第 1 编队
	var best: Dictionary = list[0]
	var best_score: float = 1e12
	for item in list:
		var u: Dictionary = item.get("units", {})
		var cnt: int = (int(u.get("frigates", 0)) + int(u.get("ironclads", 0))) if is_navy else (int(u.get("infantry", 0)) + int(u.get("artillery", 0)) + int(u.get("cavalry", 0)))
		var cap: float = float(item.get("max_strength", 0.0))
		var cur: float = float(item.get("strength", 0.0))
		var deficit: float = maxf(0.0, cap - cur)
		var score: float = float(cnt) - deficit * 0.0005
		if score < best_score:
			best_score = score
			best = item
	return best


func _apply_recruitment(r: Dictionary) -> void:
	var kind: String = str(r.get("kind", "army"))
	var pref_id: String = str(r.get("formation_id", ""))
	if kind == "army":
		if not MilitaryEngine.consume_manpower(self, MilitaryEngine.recruitment_manpower_cost("army")):
			var delays: int = int(r.get("delays", 0)) + 1
			var cost_ref: float = float(r.get("cost", 20000.0))
			if delays > 4:
				treasury += cost_ref
				log_entry("征兵超时退款", "兵源长期不足，征募队列延误超 4 周自动取消，退还拨款 £%d。" % int(cost_ref))
				return
			recruitment.append({"kind": "army", "weeks_left": 1, "delays": delays, "cost": cost_ref, "formation_id": pref_id})
			log_entry("征兵顺延", "可征募兵源不足，已拨款的征兵队列顺延一周（%d/4）。" % delays)
			return
		army += 4
		var a_tgt: Dictionary = _pick_target_formation(armies, pref_id, false)
		if not a_tgt.is_empty():
			a_tgt.units["infantry"] = int(a_tgt.units.get("infantry", 0)) + 3
			a_tgt.units["artillery"] = int(a_tgt.units.get("artillery", 0)) + 1
			a_tgt["max_strength"] = float(a_tgt.get("max_strength", 0.0)) + 4000.0
			a_tgt["strength"] = minf(float(a_tgt["max_strength"]), float(a_tgt.get("strength", 0.0)) + 4000.0)
			log_entry("征兵完成", "新征募的 4 个旅已完成训练并编入「%s」。" % str(a_tgt.get("name", "陆军")))
		else:
			log_entry("征兵完成", "新征募的 4 个旅已完成训练并编入现役。")
	else:
		var custom_unit: String = str(r.get("unit_type", ""))
		var f_tgt: Dictionary = _pick_target_formation(fleets, pref_id, true)
		if custom_unit != "":
			var cnt: int = maxi(1, int(r.get("count", 1)))
			navy += cnt
			if not f_tgt.is_empty():
				f_tgt.units[custom_unit] = int(f_tgt.units.get(custom_unit, 0)) + cnt
				f_tgt["max_strength"] = float(int(f_tgt.units.get("frigates", 0)) + int(f_tgt.units.get("ironclads", 0))) * 100.0
				f_tgt["strength"] = minf(float(f_tgt["max_strength"]), float(f_tgt.get("strength", 0.0)) + float(cnt) * 100.0)
				log_entry("造舰交付", "新建造的 %d 艘%s已交付编入「%s」。" % [cnt, str(MilitaryEngine.UNIT_SPECS.get(custom_unit, {}).get("name", custom_unit)), str(f_tgt.get("name", "舰队"))])
		else:
			navy += 4
			if not f_tgt.is_empty():
				# 无铁甲舰科技时交付 4 艘护卫舰（与单舰订购的科技门一致），
				# 不再凭空交付未经研究的铁甲舰。
				if "ironclad" in completed_tech:
					f_tgt.units["frigates"] = int(f_tgt.units.get("frigates", 0)) + 3
					f_tgt.units["ironclads"] = int(f_tgt.units.get("ironclads", 0)) + 1
					f_tgt["max_strength"] = float(f_tgt.get("max_strength", 0.0)) + 400.0
					f_tgt["strength"] = minf(float(f_tgt["max_strength"]), float(f_tgt.get("strength", 0.0)) + 400.0)
					log_entry("造舰完成", "新造 4 艘主力舰已交付编入「%s」。" % str(f_tgt.get("name", "舰队")))
				else:
					f_tgt.units["frigates"] = int(f_tgt.units.get("frigates", 0)) + 4
					f_tgt["max_strength"] = float(f_tgt.get("max_strength", 0.0)) + 400.0
					f_tgt["strength"] = minf(float(f_tgt["max_strength"]), float(f_tgt.get("strength", 0.0)) + 400.0)
					log_entry("造舰完成", "新造 4 艘护卫舰已交付编入「%s」（铁甲舰科技尚未研究）。" % str(f_tgt.get("name", "舰队")))
			else:
				log_entry("造舰完成", "新造 4 艘主力舰已交付入列。")
	recalculate()


func _settle_week() -> void:
	if region_profits.is_empty() or weekly_economic_reference.is_empty():
		if _recalc_clean_sig != _current_recalc_sig() or region_profits.is_empty():
			recalculate(false, false)
	if weekly_economic_reference.is_empty():
		weekly_economic_reference = {
			"region_profits": region_profits.duplicate(),
			"region_va": region_va.duplicate(),
			"wage_bill": institution_wage_bill + military_wage_bill,
			"minting_income": minting_income,
		}
	week += 1
	_tick_recruitment()
	PoliticsEngine.tick_institution_builds(self)
	_tick_reform_and_companies()
	_tick_demographics_and_investment()
	MarketEngine.tick_world_price_dynamics(self)
	var pre_pop_relief: float = relief_cost
	recalculate(true, false)
	weekly_economic_reference = {
		"region_profits": region_profits.duplicate(),
		"region_va": region_va.duplicate(),
		"wage_bill": institution_wage_bill + military_wage_bill,
		"minting_income": minting_income,
	}
	# 周界快照：本周结算成交的贸易流经指数平滑后存入 trade_flows_prev，供下周市场求解
	# 作为进口供给/出口需求反馈。紧随结算 recalculate 之后写入，确保周间任意 UI 预览
	# 调用 recalculate 改写 trade_flows 时不会污染下周的 trade_flows_prev（结算幂等）。
	var snap_flows: Dictionary = trade_flows.duplicate(true)
	for gk in snap_flows:
		var fl_n: Dictionary = snap_flows[gk]
		var fl_o: Dictionary = trade_flows_prev.get(gk, {})
		fl_n["import"] = float(fl_o.get("import", 0.0)) * 0.45 + float(fl_n.get("import", 0.0)) * 0.55
		fl_n["export"] = float(fl_o.get("export", 0.0)) * 0.45 + float(fl_n.get("export", 0.0)) * 0.55
	trade_flows_prev = snap_flows
	PopEngine.step_pops(self, false)
	var relief_delta: float = relief_cost - pre_pop_relief
	if absf(relief_delta) > 1e-6:
		expenses += relief_delta
		balance = income - expenses
	_cached_clout_key = ""
	_recompute_group_clouts()
	_tick_treasury_and_society()
	PoliticsEngine.tick_characters(self)
	PoliticsEngine.tick_elections(self)
	PoliticsEngine.tick_civil_war_crisis(self)
	if capital_move_cooldown > 0:
		capital_move_cooldown -= 1
	if market_capital_move_cooldown > 0:
		market_capital_move_cooldown -= 1
	_tick_building_bankruptcy()
	currency_history.append(currency_value)
	while currency_history.size() > HISTORY_WEEK_CAP:
		currency_history.remove_at(0)
	for fcode_v in Data.WORLD_CURRENCY_ORDER:
		var fcode: String = str(fcode_v)
		if not forex_history.has(fcode) or not (forex_history[fcode] is Array):
			forex_history[fcode] = []
		var arr_fx: Array = forex_history[fcode]
		arr_fx.append(float(forex_rates.get(fcode, 1.0)))
		while arr_fx.size() > HISTORY_WEEK_CAP:
			arr_fx.remove_at(0)
	_tick_conflict(_mil_accum)
	_mil_accum = {"battle_warscore_delta": 0.0, "raid_bonus": 0.0, "blockade_bonus": 0.0, "escort_power": 0.0}
	_tick_events_and_objectives()
	# 周快照入 econ_ledger：save_codec 对 weekly_economic_reference 的键有白名单
	# （region_profits/region_va/wage_bill/minting_income），扩展键会使存档校验失败；
	# econ_ledger 整体持久化且允许任意 float 键，故发行/赈济/GDP 快照记在这里。
	econ_ledger["gdp_snapshot"] = gdp
	econ_ledger["relief_paid"] = relief_cost
	sync_player_country_mirror()
	if observer_mode:
		tick_observer_ai()
		sync_player_country_mirror()


func _construction_split_ratio() -> float:
	if "command_economy" in passed_laws:
		return 1.0
	if "investment" in passed_laws:
		return 0.25
	if "cooperative_ownership" in passed_laws:
		return 0.35
	if "traditionalism" in passed_laws:
		return 0.75
	if "agrarianism" in passed_laws:
		return 0.50
	return 0.50


func max_project_weekly_cp() -> float:
	var cap := 15.0
	if ("urbanization" in completed_tech) or ("mechanization" in completed_tech) or ("empiricism" in completed_tech):
		cap += 4.0
	if "rotary_valve_engine" in completed_tech:
		cap += 7.0
	if "steel_frame_buildings" in completed_tech:
		cap += 14.0
	if ("conveyor_assembly" in completed_tech) or ("electricity" in completed_tech):
		cap += 12.0
	if "modern_sewerage" in completed_tech or "reinforced_concrete" in completed_tech:
		cap += 8.0
	return cap


func _refresh_construction_capacity() -> void:
	var raw_cp: float = 8.0
	for region_id in buildings:
		var c_lv: int = int(buildings[region_id].get("construction", 0))
		if c_lv > 0:
			var c_pm: String = str(production_methods.get(region_id, {}).get("construction", "basic"))
			raw_cp += float(c_lv) * Data.construction_sector_cp(c_pm)
	var mult: float = 1.0
	if "nitroglycerin" in completed_tech:
		mult *= 1.15
	if "water_tube_boiler" in completed_tech:
		mult *= 1.10
	if "steel_frame_buildings" in completed_tech:
		mult *= 1.10
	mult *= 1.0 + tech_mod("build")
	if bankruptcy_weeks > 0:
		mult *= 0.65
	# 在建行政机构与民营建筑争抢同一批工匠和施工能力，按每项 12 点扣减。
	var inst_cp_drain: float = float(institution_build_queue.size()) * 12.0
	construction_points = maxf(4.0, raw_cp * mult - inst_cp_drain)
	var ratio: float = _construction_split_ratio()
	construction_gov_cp = construction_points * ratio
	construction_priv_cp = construction_points - construction_gov_cp


func _allocate_track_cp(budget_cp: float, is_private: bool, max_wk_cp: float, eff_mult: float, step_frac: float) -> float:
	var rem := budget_cp
	var dt := clampf(step_frac, 0.05, 1.0)
	for i in range(queue.size()):
		if rem <= 1e-4:
			break
		var proj: Dictionary = queue[i]
		if bool(proj.get("private", false)) != is_private:
			continue
		var cp_cost: float = float(proj.get("cp_cost", Data.building_cp_cost(str(proj.building))))
		var cp_done: float = float(proj.get("cp_done", 0.0))
		if cp_done <= 0.0 and float(proj.get("progress", 0.0)) > 0.0:
			cp_done = (float(proj.progress) / maxf(1.0, float(proj.weeks))) * cp_cost
		var per_item_cap: float = max_wk_cp * eff_mult * dt
		var b_tmods: Dictionary = Data.region_trait_mods(regions_meta.get(str(proj.get("region", "")), {}), str(proj.get("region", "")))
		per_item_cap *= 1.0 + clampf(float(b_tmods.get("build_eff", 0.0)), -0.25, 0.25)
		var alloc: float = minf(rem, minf(per_item_cap, maxf(0.0, cp_cost - cp_done + 1e-4)))
		if alloc <= 0.0:
			continue
		if not is_private:
			construction_gov_cp_used += alloc
		cp_done += alloc
		rem -= alloc
		proj["cp_cost"] = cp_cost
		proj["cp_done"] = cp_done
		proj["progress"] = clampf((cp_done / maxf(1.0, cp_cost)) * float(proj.weeks), 0.0, float(proj.weeks))
	return rem


func _tick_construction(step_frac: float = 1.0) -> void:
	_refresh_construction_capacity()
	construction_gov_cp_used = 0.0
	if queue.is_empty():
		return
	var eff_mult: float = clampf(construction_efficiency, 0.35, 1.0)
	var max_wk_cp: float = max_project_weekly_cp()
	var dt: float = clampf(step_frac, 0.05, 1.0)
	var gov_pool: float = construction_gov_cp * eff_mult * dt
	var priv_pool: float = construction_priv_cp * eff_mult * dt

	var has_gov := false
	var has_priv := false
	for proj in queue:
		if bool(proj.get("private", false)):
			has_priv = true
		else:
			has_gov = true
	if not gov_construction_paused and not has_priv:
		# 私营轨道空闲时把闲置 CP 全部移交政府轨道（与 gov→priv 100% 对称）。
		gov_pool += priv_pool
		priv_pool = 0.0
	elif not has_gov or gov_construction_paused:
		priv_pool += gov_pool
		gov_pool = 0.0

	if gov_pool > 0.0:
		var leftover_gov := _allocate_track_cp(gov_pool, false, max_wk_cp, eff_mult, dt)
		if leftover_gov > 0.01 and has_priv:
			priv_pool += leftover_gov
	var priv_cp_used: float = 0.0
	if priv_pool > 0.0:
		var leftover_priv := _allocate_track_cp(priv_pool, true, max_wk_cp, eff_mult, dt)
		priv_cp_used = maxf(0.0, priv_pool - leftover_priv)
		if leftover_priv > 0.01 and has_gov and not gov_construction_paused:
			_allocate_track_cp(leftover_priv, false, max_wk_cp, eff_mult, dt)
	# 私营建造轨道消耗的建材费直接由民间投资池实付（防止私营免费白嫖建材导致投资池膨胀破亿）
	if priv_cp_used > 0.01 and investment_pool > 0.0:
		var p_mat_ratio: float = 1.0
		var pm_cnt := 0
		var pm_acc := 0.0
		for gk_pm in ["wood", "iron", "tools"]:
			if goods.has(gk_pm):
				pm_acc += clampf(float(goods[gk_pm].price) / maxf(1.0, float(goods[gk_pm].base)), 0.70, 1.65)
				pm_cnt += 1
		if pm_cnt > 0:
			p_mat_ratio = pm_acc / float(pm_cnt)
		var priv_mat_bill: float = priv_cp_used * 260.0 * p_mat_ratio
		investment_pool = maxf(0.0, investment_pool - priv_mat_bill)

	var finish_indices: Array = []
	for i in range(queue.size()):
		var proj: Dictionary = queue[i]
		var cp_cost: float = float(proj.get("cp_cost", Data.building_cp_cost(str(proj.building))))
		var cp_done: float = float(proj.get("cp_done", 0.0))
		if cp_done >= cp_cost - 1e-4 or float(proj.progress) >= float(proj.weeks) - 1e-4:
			finish_indices.append(i)
	for idx_i in range(finish_indices.size() - 1, -1, -1):
		var done_idx: int = int(finish_indices[idx_i])
		var project: Dictionary = queue[done_idx]
		queue.remove_at(done_idx)
		var b_done: String = str(project.building)
		var reg_done: String = str(project.region)
		if str(project.get("kind", "build")) == "refit":
			var target_pm: String = str(project.get("target_pm", "basic"))
			if owners.get(reg_done) == player and int(buildings.get(reg_done, {}).get(b_done, 0)) > 0 and Data.PRODUCTION_METHODS.has(target_pm):
				if not production_methods.has(reg_done):
					production_methods[reg_done] = {}
				production_methods[reg_done][b_done] = target_pm
				topology_rev += 1
				var pm_done_name: String = str(Data.sector_pm_info(b_done, target_pm).get("name", Data.PRODUCTION_METHODS.get(target_pm, {}).get("name", target_pm)))
				log_entry("改装完工", "%s的%s已完成改装，切换为「%s」。" % [str(project.region_name), str(Data.BUILDINGS[b_done].name), pm_done_name])
			continue
		buildings[reg_done][b_done] = buildings[reg_done].get(b_done, 0) + 1
		if project.has("foreign"):
			var fc_cid: String = str(project.foreign)
			if not foreign_capital.has(reg_done):
				foreign_capital[reg_done] = {}
			if not foreign_capital[reg_done].has(b_done):
				foreign_capital[reg_done][b_done] = {}
			foreign_capital[reg_done][b_done][fc_cid] = int(foreign_capital[reg_done][b_done].get(fc_cid, 0)) + 1
		elif project.get("private", false):
			private_levels[reg_done][b_done] = private_levels[reg_done].get(b_done, 0) + 1
		topology_rev += 1
		if bool(Data.BUILDINGS.get(b_done, {}).get("monument", false)):
			prestige_bonus += float(Data.BUILDINGS.get(b_done, {}).get("prestige_base", 30.0)) * 0.25
		log_entry("建设完工", "%s的新%s已开始生产。" % [project.region_name, Data.BUILDINGS[b_done].name])


func tech_prereqs(tech_id: String) -> Array:
	var spec: Dictionary = Data.TECHS.get(tech_id, {})
	if spec.has("reqs") and spec["reqs"] is Array:
		return spec["reqs"]
	var req_s: String = str(spec.get("requires", ""))
	return [req_s] if req_s != "" else []


func tech_prereqs_met(tech_id: String) -> bool:
	for req in tech_prereqs(tech_id):
		if not (str(req) in completed_tech):
			return false
	return true


func unlock_tech_with_prereqs(tech_id: String) -> void:
	if tech_id == "" or not Data.TECHS.has(tech_id):
		return
	for req in tech_prereqs(tech_id):
		var req_s: String = str(req)
		if req_s != "" and not (req_s in completed_tech):
			unlock_tech_with_prereqs(req_s)
	if not (tech_id in completed_tech):
		completed_tech.append(tech_id)
		tech_spread_progress.erase(tech_id)
		topology_rev += 1


func expand_completed_tech_prereqs() -> void:
	var snapshot_ids: Array = completed_tech.duplicate()
	for tid_v in snapshot_ids:
		unlock_tech_with_prereqs(str(tid_v))


# 科技通用修正：新科技树每项以 eff 字典声明加成，这里按已完成集合汇总。
func tech_mod(key: String) -> float:
	if _tech_mod_cache_n != completed_tech.size():
		_tech_mod_cache = {}
		_tech_mod_cache_n = completed_tech.size()
		for tid in completed_tech:
			var eff: Dictionary = Data.TECHS.get(str(tid), {}).get("eff", {})
			if eff.is_empty():
				continue
			for k in eff.keys():
				_tech_mod_cache[str(k)] = float(_tech_mod_cache.get(str(k), 0.0)) + float(eff[k])
	return float(_tech_mod_cache.get(key, 0.0))


func academy_level() -> int:
	return int(institution_levels.get("academies", 0))


func tech_ahead_penalty_ratio(tech_id: String) -> float:
	var spec: Dictionary = Data.TECHS.get(tech_id, {})
	if spec.is_empty():
		return 0.0
	var era: int = int(spec.get("era", 1))
	if era <= 1:
		return 0.0
	var branch: String = str(spec.get("branch", spec.get("field", "")))
	# 按「同系更早纪元中尚未完成的比重」计算超前惩罚：
	# 跳代越多、缺口越大，加成越高；上限 +90%，避免科技树扩张后出现天价。
	var missing_w: float = 0.0
	var total_w: float = 0.0
	for tid in Data.TECHS:
		var tspec: Dictionary = Data.TECHS[tid]
		if str(tspec.get("branch", tspec.get("field", ""))) != branch:
			continue
		var t_era: int = int(tspec.get("era", 1))
		if t_era >= era:
			continue
		var w: float = 0.5 + 0.5 * float(era - t_era)
		total_w += w
		if not (tid in completed_tech):
			missing_w += w
	if total_w <= 0.0:
		return 0.0
	return clampf((missing_w / total_w) * 1.10, 0.0, 0.90)


func tech_effective_cost(tech_id: String) -> float:
	var spec: Dictionary = Data.TECHS.get(tech_id, {})
	if spec.is_empty():
		return 5000.0
	const _ERA_COST_SCALE := [3.0, 3.0, 3.2, 5.6, 7.6, 9.8]
	var era_idx: int = clampi(int(spec.get("era", 1)), 1, 5)
	var base_cost: float = float(spec.get("cost", float(spec.get("weeks", 80)) * 90.0)) * float(_ERA_COST_SCALE[era_idx])
	return roundf(base_cost * (1.0 + tech_ahead_penalty_ratio(tech_id)))


func weekly_research_rate() -> float:
	var school_lvl: int = int(institution_levels.get("schools", 0))
	var acad_lvl: int = academy_level()
	var base_inno: float = minf(35.0 + innovation, maxf(40.0, innovation_cap) + float(acad_lvl) * 6.0)
	var mult: float = (1.15 if "education" in completed_tech else 1.0) * (1.10 if "empiricism" in completed_tech else 1.0) * (1.0 + float(school_lvl) * 0.05)
	# 国家科学院：高投入换取稳定的研究加速（每档 +10%，五档 +50%）。
	mult *= 1.0 + float(acad_lvl) * 0.10 + tech_mod("res")
	if "church" in passed_laws:
		mult *= 1.12
	elif "freedom_of_conscience" in passed_laws:
		mult *= 1.04
	if "state_censorship" in passed_laws:
		mult *= 0.92
	elif "censorship" in passed_laws:
		# censorship = 《出版集会自由》（言论出版组）：新闻集会开放加速科研（与法典描述一致）。
		mult *= 1.12
	if "charter_meiji_oath" in completed_decisions:
		mult *= 1.25
	if "world_fair" in completed_decisions:
		mult *= 1.15
	return maxf(12.0, base_inno * mult * 0.65)


func weekly_tech_spread_rate() -> float:
	var base_spread: float = tech_spread if tech_spread > 0.0 else maxf(18.0, literacy * 0.70)
	var overflow: float = maxf(0.0, (35.0 + innovation) - maxf(40.0, innovation_cap)) * 0.40
	# 书报审查制压制技术扩散；出版集会自由加速思想传播（free_speech/protected_speech
	# 为不存在的幽灵法典 id，已改用真实法典 censorship）。
	var mult: float = 0.72 if ("state_censorship" in passed_laws) else (1.15 if ("censorship" in passed_laws) else 1.0)
	if "empiricism" in completed_tech:
		mult *= 1.08
	if "telegraph" in completed_tech:
		# 有线电报网络 tech（此前 desc 承诺但无实现）：洲际信息网络加速技术扩散。
		mult *= 1.08
	return maxf(8.0, (base_spread + overflow) * mult * 0.45)


func _complete_tech(tech_id: String, by_spread: bool = false) -> void:
	if tech_id == "" or not Data.TECHS.has(tech_id) or tech_id in completed_tech:
		return
	completed_tech.append(tech_id)
	tech_spread_progress.erase(tech_id)
	research_queue.erase(tech_id)
	topology_rev += 1
	if tech_id == "nationalism":
		prestige_bonus += 10.0
	elif tech_id == "monetary_standard":
		prestige_bonus += 8.0
	elif tech_id == "pan_nationalism":
		prestige_bonus += 18.0
	elif tech_id == "romanticism":
		prestige_bonus += 6.0
	var t_name: String = str(Data.TECHS[tech_id].get("name", tech_id))
	log_entry("技术传播" if by_spread else "科技突破", ("%s已通过自然传播完成吸收。" if by_spread else "%s已完成研究。") % t_name)


func _advance_research_queue() -> void:
	var cleaned: Array = []
	for qv in research_queue:
		var qs := str(qv)
		if qs != "" and Data.TECHS.has(qs) and not (qs in completed_tech) and qs != research and not (qs in cleaned):
			cleaned.append(qs)
	research_queue = cleaned
	if research != "" or research_queue.is_empty():
		return
	for idx in range(research_queue.size()):
		var cand: String = str(research_queue[idx])
		if tech_prereqs_met(cand):
			research_queue.remove_at(idx)
			research = cand
			research_progress = minf(float(tech_spread_progress.get(cand, 0.0)), tech_effective_cost(cand) * 0.99)
			tech_spread_progress.erase(cand)
			return


func active_tech_spread_targets() -> Dictionary:
	var out: Dictionary = {}
	var max_spread_era: int = clampi(2 + int(week / 1150), 2, 5)
	for br in ["生产", "社会", "军事"]:
		var best_tid: String = ""
		var best_era: int = 99
		var best_prog: float = -1.0
		for tid in Data.TECHS:
			if tid in completed_tech or tid == research:
				continue
			var tspec: Dictionary = Data.TECHS[tid]
			if str(tspec.get("branch", tspec.get("field", ""))) != br:
				continue
			var t_era: int = int(tspec.get("era", 1))
			if t_era > max_spread_era:
				continue
			if not tech_prereqs_met(tid):
				continue
			var prog: float = float(tech_spread_progress.get(tid, 0.0))
			if t_era < best_era or (t_era == best_era and prog > best_prog):
				best_tid = tid
				best_era = t_era
				best_prog = prog
		if best_tid != "":
			out[br] = best_tid
	return out


func _tick_research_daily(step_frac: float = 1.0) -> void:
	var dt: float = clampf(step_frac, 0.05, 1.0)
	if research != "" and Data.TECHS.has(research):
		research_progress += weekly_research_rate() * dt
		if research_progress >= tech_effective_cost(research) - 1e-3:
			var done_id: String = research
			research = ""
			research_progress = 0.0
			_complete_tech(done_id, false)
	var spread_targets: Dictionary = active_tech_spread_targets()
	if not spread_targets.is_empty():
		var per_branch: float = (weekly_tech_spread_rate() * dt) / float(spread_targets.size())
		var completed_now: Array[String] = []
		for br in spread_targets:
			var tid: String = str(spread_targets[br])
			var nxt: float = float(tech_spread_progress.get(tid, 0.0)) + per_branch
			if nxt >= tech_effective_cost(tid) - 1e-3:
				completed_now.append(tid)
			else:
				tech_spread_progress[tid] = nxt
		for tid in completed_now:
			_complete_tech(tid, true)
	if research == "":
		_advance_research_queue()


func _tick_reform_and_companies() -> void:
	PoliticsEngine.tick_reform(self)
	for cid_comp_v in companies:
		var cid_comp: String = str(cid_comp_v)
		var ch_id: String = str(company_charters.get(cid_comp, ""))
		var ch_p: float = float(Data.COMPANY_CHARTERS.get(ch_id, {}).get("prosperity", 0.0))
		var cur_p: float = float(company_prosperity.get(cid_comp, 30.0))
		var next_p: float = minf(100.0, cur_p + 0.75 + ch_p * 0.5)
		company_prosperity[cid_comp] = next_p
		if next_p >= 75.0 and not _claimed_milestones.has("pg_" + cid_comp):
			_claimed_milestones["pg_" + cid_comp] = true
			prestige_bonus += 3.0
			var c_spec: Dictionary = Data.COMPANIES.get(cid_comp, {})
			log_entry("名牌商品诞生", "%s生产的『%s』享誉世界市场，国家威望+3。" % [str(c_spec.get("name", cid_comp)), str(c_spec.get("bonus_name", "特许名牌"))])
		var hold: Dictionary = ensure_company_holding(cid_comp)
		if not hold.is_empty():
			var c_spec_h: Dictionary = Data.COMPANIES.get(cid_comp, {})
			var bid_h: String = str(c_spec_h.get("building", ""))
			var owned_lv: int = maxi(1, int(hold.get("owned_levels", 1)))
			var sector_prof: float = 0.0
			for rid_p in building_profits:
				var bp_m: Dictionary = building_profits[rid_p]
				if bp_m.has(bid_h):
					sector_prof += maxf(0.0, float(bp_m[bid_h]))
			var div_wk: float = maxf(float(owned_lv) * 140.0, sector_prof * 0.32) * (0.72 + next_p / 200.0)
			hold["weekly_dividend"] = roundf(div_wk)
			investment_pool += div_wk * 0.42
			var tot_now: int = building_count(bid_h)
			var is_acq: bool = int(hold.get("owned_levels", 1)) < tot_now
			var spd_bonus: float = 3.5 if ch_id in ["industrial", "monopoly"] else (2.0 if ch_id != "" else 0.0)
			var exp_gain: float = (4.2 + (next_p / 50.0) + spd_bonus * 0.4) if is_acq else (1.1 + (next_p / 100.0))
			var next_exp: float = float(hold.get("expand_progress", 0.0)) + exp_gain
			if next_exp >= 100.0:
				var hq_rid: String = str(hold.get("hq", capital_region()))
				if not buildings.has(hq_rid):
					hq_rid = capital_region()
				if is_acq and buildings.has(hq_rid) and Data.BUILDINGS.has(bid_h):
					var b_cost: float = float(Data.BUILDINGS.get(bid_h, {}).get("cost", 4500)) * 0.45
					if investment_pool >= b_cost:
						investment_pool -= b_cost
						next_exp -= 100.0
						hold["owned_levels"] = int(hold.get("owned_levels", 1)) + 1
						if not private_levels.has(hq_rid):
							private_levels[hq_rid] = {}
						private_levels[hq_rid][bid_h] = mini(int(buildings[hq_rid].get(bid_h, 0)), int(private_levels[hq_rid].get(bid_h, 0)) + 1)
						log_entry("特许公司并购扩股", "%s总部（%s）动用投资池完成了 1 级%s股权并购（现控股 %d 级）。" % [
							str(c_spec_h.get("name", cid_comp)),
							str(regions_meta.get(hq_rid, {}).get("name", hq_rid)),
							str(Data.BUILDINGS[bid_h].get("name", bid_h)),
							int(hold["owned_levels"]),
						])
					else:
						next_exp = 99.0
				elif not is_acq and buildings.has(hq_rid) and Data.BUILDINGS.has(bid_h):
					var full_cost: float = float(Data.BUILDINGS.get(bid_h, {}).get("cost", 4500))
					if investment_pool >= full_cost and queue.size() < 64 and _construction_capacity_error(hq_rid, bid_h) == "":
						investment_pool -= full_cost
						next_exp -= 100.0
						queue.append({
							"region": hq_rid,
							"region_name": str(regions_meta.get(hq_rid, {}).get("name", hq_rid)),
							"building": bid_h,
							"progress": 0,
							"weeks": int(Data.BUILDINGS[bid_h].get("weeks", 16)),
							"cp_cost": Data.building_cp_cost(bid_h),
							"cp_done": 0.0,
							"private": true,
						})
						log_entry("特许公司委托新建", "%s总部出资 £%d 在%s排建 1 级%s。" % [
							str(c_spec_h.get("name", cid_comp)),
							int(full_cost),
							str(regions_meta.get(hq_rid, {}).get("name", hq_rid)),
							str(Data.BUILDINGS[bid_h].get("name", bid_h)),
						])
					else:
						next_exp = 99.0
			hold["expand_progress"] = clampf(next_exp, 0.0, 99.0)
			company_holdings[cid_comp] = hold
	FinanceEngine.tick_markets(self)


func _tick_demographics_and_investment() -> void:
	DiplomacyEngine.tick_expulsions(self)
	DiplomacyEngine.refresh_influence(self)
	var inf_decay: float = (0.11 if "multilateral_alliances" in completed_tech else 0.08) * (1.0 + maxf(0.0, influence - 40.0) * 0.004)
	infamy = maxf(0.0, infamy - inf_decay)
	# 权威不再每周白给：来自行政体系效率（净官僚容量，由机构工资供养）与执政集团支持，
	# 政体与法律只作为倍率，行政负担与财政失序则消耗权威。
	var admin_net: float = maxf(0.0, float(bureaucracy - bureaucracy_upkeep))
	var admin_base: float = clampf(admin_net / 45.0, 0.2, 3.2)
	var gov_support: float = 0.0
	for gname in government_igs:
		gov_support += float(effective_group_clout(str(gname))) * 0.012 + float(group_approval.get(str(gname), 0)) * 0.08
	gov_support = clampf(gov_support, -1.5, 3.0)
	var pol_mult: float = 1.0
	if "governance" in passed_laws:
		pol_mult *= 1.12
	elif "monarchy" in passed_laws:
		pol_mult *= 1.09
	elif "theocracy" in passed_laws:
		pol_mult *= 1.07
	elif "council_republic" in passed_laws:
		pol_mult *= 1.08
	if "autocracy" in passed_laws:
		pol_mult *= 1.10
	elif "oligarchy" in passed_laws:
		pol_mult *= 1.05
	if "militarized_police" in passed_laws:
		pol_mult *= 1.05
	if "state_censorship" in passed_laws:
		# 书报审查制：官府掌控舆论与集会审批，每周权威运转更顺畅（兑现法典描述）。
		pol_mult *= 1.08
	if "isolationism" in passed_laws:
		pol_mult *= 1.06
	if "national_supremacy" in passed_laws:
		pol_mult *= 1.04
	if "exploitation_of_members" in power_bloc.get("principles", []):
		pol_mult *= 1.0 + 0.08 * bloc_principle_mult("exploitation_of_members")
	if "mass_communication" in completed_tech:
		pol_mult *= 1.06
	if "telegraph" in completed_tech:
		# 有线电报网络：外交与行政运转提速（兑现 desc）。
		pol_mult *= 1.04
	pol_mult *= 1.0 + float(gov_wage_spec().get("auth_mod", 0.0))
	var gross_auth: float = (admin_base + gov_support + float(ruler.get("auth_mod", 0.0)) * 0.08) * pol_mult
	var decree_total: int = 0
	for rid_dec in region_decrees:
		var dec_arr = region_decrees[rid_dec]
		if dec_arr is Array:
			decree_total += dec_arr.size()
	var auth_burden: float = float(consumption_taxes.size()) * 0.4 + float(decree_total) * 0.05
	auth_burden += maxf(0.0, float(inflation_rate) - 0.05) * 8.0
	var auth_gain: float = gross_auth - auth_burden
	if bankruptcy_weeks > 0:
		auth_gain *= 0.5
	auth_gain = clampf(auth_gain, 0.0, 6.0)
	authority_sources = {"admin": admin_base, "groups": gov_support, "polity": pol_mult, "burden": auth_burden, "net": auth_gain}
	authority = clampf(authority + auth_gain, 0.0, 100.0)
	if not power_bloc.is_empty():
		var bid: String = str(power_bloc.get("identity", ""))
		var c_target: float = clampf(68.0 + float(Data.BLOC_IDENTITIES.get(bid, {}).get("cohesion_bonus", 0.0)) + (12.0 if "multilateral_alliances" in completed_tech else 0.0) - float(power_bloc.get("members", []).size()) * 2.0, 25.0, 100.0)
		power_bloc["cohesion"] = clampf(lerpf(float(power_bloc.get("cohesion", 70.0)), c_target, 0.06), 0.0, 100.0)
	if "human_rights" in completed_tech:
		# 人权与民权法案 tech（此前 desc 承诺但无实现）：平权意识每周温和化解激进摩擦。
		radicals = maxf(0.0, radicals * 0.995)
	if bureaucracy < bureaucracy_upkeep:
		radicals += 300.0

	PoliticsEngine.tick_movements(self)

	# 投资池来自税后私人分红 + 留存收益（market_engine 分红台账）；
	# V5：按在业职业阶层结构（资本家 30% / 地主贵族 18% / 店主与小市民 15% / 农民劳工 10%）加权再投资倾向。
	var priv_div_wk: float = float(econ_ledger.get("dividend_private", 0.0))
	var retained_wk: float = float(econ_ledger.get("retained", 0.0))
	var reinvest_ratio: float = 0.24
	if not pop_strata_totals.is_empty():
		var occ_rates := {"capitalists": 0.26, "aristocrats": 0.14, "shopkeepers": 0.12, "farmers": 0.08, "clerks": 0.09, "engineers": 0.12, "machinists": 0.08, "laborers": 0.05, "peasants": 0.04}
		var w_sum: float = 0.0
		var r_acc: float = 0.0
		for pk in pop_strata_totals.keys():
			var p_cnt: float = maxf(0.0, float(pop_strata_totals[pk]))
			var r_val: float = float(occ_rates.get(str(pk), 0.08))
			w_sum += p_cnt * (1.5 if str(pk) in ["capitalists", "aristocrats"] else 1.0)
			r_acc += p_cnt * (1.5 if str(pk) in ["capitalists", "aristocrats"] else 1.0) * r_val
		if w_sum > 0.001:
			# 以加权职业储蓄倾向上下调制基准投资率（×1.6 将职业储蓄映射至私人股息再投资比例）
			reinvest_ratio = clampf((r_acc / w_sum) * 1.6, 0.14, 0.38)
	if "investment" in passed_laws:
		reinvest_ratio += 0.08
	elif "agrarianism" in passed_laws:
		reinvest_ratio += 0.03
	elif "traditionalism" in passed_laws:
		reinvest_ratio -= 0.05
	if "stock_exchange" in completed_tech:
		reinvest_ratio += 0.03
	if "mutual_funds" in completed_tech:
		reinvest_ratio += 0.03
	if "banking_law" in passed_laws:
		reinvest_ratio += 0.03
	if "rights_of_women" in passed_laws:
		reinvest_ratio += 0.02
	reinvest_ratio = clampf(reinvest_ratio, 0.14, 0.44)
	# 投资池仅吸收国内私营企业的税后分红与留存（国有与外资留存不再漏入国内民间投资池），并计入正常资本折旧递减
	var retained_priv_wk: float = float(econ_ledger.get("retained_private", 0.0))
	var eff_retained: float = retained_priv_wk if retained_priv_wk > 0.0 else retained_wk * 0.22
	var gdp_m_cur: float = maxf(1.0, gdp / 1000000.0)
	var scale_eff: float = 1.0 / (1.0 + maxf(0.0, gdp_m_cur - 20.0) * 0.012)
	investment_pool += (eff_retained * 0.15 + priv_div_wk * reinvest_ratio * 0.45) * scale_eff
	if investment_pool > 15000.0:
		var max_priv_adds: int = clampi(int(floor(investment_pool / 65000.0)) + 1, 1, 8)
		if active_law_in_group("economic_system") == "investment":
			max_priv_adds = mini(10, max_priv_adds + 2)
		for _pi in range(max_priv_adds):
			if investment_pool <= 15000.0:
				break
			if not _auto_invest():
				break


func monetary_stance_spec(stance_id: int = 999) -> Dictionary:
	var target_id: int = monetary_stance if stance_id == 999 else clampi(stance_id, -2, 2)
	for entry in Data.MONETARY_STANCES:
		if int(entry.get("id", 0)) == target_id:
			return entry
	return Data.MONETARY_STANCES[2]


func _tick_treasury_and_society() -> void:
	treasury += balance
	_tick_geology()
	_tick_labor_market()
	_tick_sol_pressures()
	_tick_credit_standing()
	NationalitiesEngine.tick(self)
	# 赔款与岁贡由对方国库实付：付不起的部分记为该国债务，我国只拿到实际到账额。
	_tick_ai_ledgers()
	var rep_recv: float = 0.0
	for rep_cid in war_reparations.keys():
		rep_recv += ai_pay(str(rep_cid), float(war_reparations[rep_cid].get("amount", 0.0)))
	reparation_received = rep_recv
	var trib_recv: float = 0.0
	var bloc_id_r: String = str(power_bloc.get("identity", ""))
	var trib_mult_r: float = 1.0 + (0.20 if bloc_id_r == "sovereign_empire" else 0.0) + (0.30 if "exploitation_of_members" in power_bloc.get("principles", []) else 0.0)
	for sub_cid in subject_ids():
		var sbase_r: float = country_fiscal_base(str(sub_cid))
		var stype_r: String = str(countries.get(sub_cid, {}).get("subject_type", ""))
		var tier_r: int = int(subject_autonomy.get(sub_cid, Data.SUBJECT_TYPES.get(stype_r, {}).get("tier", 1)))
		var tier_id_r: String = str(Data.SUBJECT_TIER_ORDER[clampi(tier_r, 0, Data.SUBJECT_TIER_ORDER.size() - 1)])
		var tier_rate_r: float = float(Data.SUBJECT_TYPES.get(tier_id_r, {}).get("tribute_rate", 0.75))
		trib_recv += ai_pay(str(sub_cid), sbase_r * 0.4 * tier_rate_r * trib_mult_r)
	subject_tribute_received = trib_recv
	# 经常性贸易收支最后结算，避免挤占赔款与岁贡的偿付能力。
	_tick_ai_trade()
	# 外资收益由东道国国库按应收份额实付：付不起的部分记为该国债务，我方只计实际到账。
	var fi_recv: float = 0.0
	var fi_claims: Dictionary = econ_ledger.get("fi_claim_by_cid", {})
	for fi_cid in fi_claims:
		fi_recv += ai_pay(str(fi_cid), float(fi_claims[fi_cid]))
	econ_ledger["fi_received"] = fi_recv
	# 国债票息按持有人回流：国内部分成为私人资本收入，外资部分流出金银储备。
	# 票息已在财政支出中扣过国库，这里只决定「钱到了谁手里」。
	var bond_int_flow: float = float(bond_debt) * float(bond_interest_rate())
	if bond_int_flow > 0.0:
		var dom_sh: float = clampf(float(bond_holders.get("domestic", 0.0)) / maxf(1.0, bond_debt), 0.0, 1.0)
		investment_pool += bond_int_flow * dom_sh
		bond_interest_domestic_paid += bond_int_flow * dom_sh
		gold_reserve = maxf(0.0, gold_reserve - bond_int_flow * (1.0 - dom_sh) * 0.5)
	bankruptcy_weeks = maxi(0, bankruptcy_weeks - 1)
	var std_spec: Dictionary = Data.MONETARY_STANDARDS.get(monetary_standard, Data.MONETARY_STANDARDS["bimetallism"])
	var gw: float = float(std_spec.get("gold_weight", 0.75))
	var sw: float = float(std_spec.get("silver_weight", 0.75))
	var t_res: float = maxf(2500.0, reserve_target)
	var w_tot: float = maxf(0.1, gw + sw)
	# 贸易通过外汇储备结算；金属准备只来自矿产产出、外汇兑金和国库购汇。
	gold_reserve += bullion_weekly_gold
	silver_reserve += bullion_weekly_silver
	var eff_metal: float = gold_reserve * gw + silver_reserve * sw
	# 国库购汇：覆盖率不足时用国库资金实付购入金银补准备（真实财政支出）。
	if eff_metal < t_res * 0.8 and treasury > 0.0:
		var fx_buy: float = minf(treasury * 0.05, t_res * 0.8 - eff_metal)
		if fx_buy > 0.0:
			treasury -= fx_buy
			gold_reserve += fx_buy * (gw / w_tot)
			silver_reserve += fx_buy * (sw / w_tot)
			eff_metal = gold_reserve * gw + silver_reserve * sw
	reserve_ratio = clampf(eff_metal / t_res, 0.0, 2.5)
	# 货币存量与增速：发行额来自 market_engine 偏差发行台账，存量 = 上期 + 本期发行。
	var m_prev: float = float(econ_ledger.get("money_stock", 0.0))
	if m_prev <= 0.0:
		m_prev = maxf(50000.0, gdp * 0.30)
	var issuance_wk: float = float(econ_ledger.get("issuance", 0.0))
	var m_now: float = maxf(1000.0, m_prev + issuance_wk)
	var m_growth: float = (m_now - m_prev) / maxf(m_prev, 1.0)
	econ_ledger["money_stock"] = m_now
	econ_ledger["money_growth"] = m_growth
	var prev_gdp_m: float = float(econ_ledger.get("gdp_snapshot", gdp))
	# 与发行侧同口径：真实增速截断 ±1%/周，滤掉开局短缺瞬态，避免通胀-汇率-进口螺旋。
	var g_real_m: float = clampf((gdp - prev_gdp_m) / maxf(prev_gdp_m, 1.0), -0.01, 0.01)
	var reserve_shortfall: float = maxf(0.0, 0.80 - reserve_ratio) * (0.35 if monetary_standard == "fiat_paper" else 1.0)
	# 通胀 = 阻尼滞后的 (货币增速 − 真实GDP增速) + 准备缺口；不再读立场 infl_delta 常数。
	var base_infl: float = float(std_spec.get("base_inflation", 0.008))
	var target_infl: float = base_infl + clampf((m_growth - g_real_m) * 12.0, -0.06, 0.28) + reserve_shortfall * 0.065
	inflation_rate = clampf(lerpf(inflation_rate, target_infl, 0.18), -0.08, 0.35)
	var fx_backing_adj: float = clampf((reserve_ratio - 0.85) * 0.28, -0.35, 0.22)
	var std_fx_adj: float = -0.14 if monetary_standard == "fiat_paper" else (-0.04 if monetary_standard == "commodity_coinage" else 0.0)
	# 汇率 = 准备覆盖率 + 制度调整 − 通胀差；不再读立场 fx_bias 常数。
	var target_fx: float = clampf(1.0 + fx_backing_adj + std_fx_adj - (inflation_rate - base_infl) * 1.6, 0.35, 1.65)
	currency_value = clampf(lerpf(currency_value, target_fx, 0.16), 0.35, 1.65)
	ForexEngine.tick_forex(self)
	for rep_cid in war_reparations.keys():
		var entry: Dictionary = war_reparations[rep_cid]
		var rem: int = int(entry.get("weeks", 0)) - 1
		if rem <= 0:
			war_reparations.erase(rep_cid)
		else:
			entry["weeks"] = rem
			war_reparations[rep_cid] = entry
	for tp_cid in treaty_payments.keys():
		var tp_entry: Dictionary = treaty_payments[tp_cid]
		var tp_amt: float = maxf(0.0, float(tp_entry.get("weekly", 0.0)))
		if tp_amt > 0.0 and countries.has(tp_cid) and not is_country_extinct(str(tp_cid)):
			var t_led: Dictionary = ai_ledger(str(tp_cid))
			if not t_led.is_empty():
				t_led["treasury"] = float(t_led.get("treasury", 0.0)) + tp_amt
		var tp_rem: int = int(tp_entry.get("weeks_left", 0)) - 1
		if tp_rem <= 0:
			treaty_payments.erase(tp_cid)
		else:
			tp_entry["weeks_left"] = tp_rem
			treaty_payments[tp_cid] = tp_entry


func _tick_conflict(mil_summary: Dictionary = {}) -> void:
	if mil_summary.is_empty():
		mil_summary = MilitaryEngine.tick_military(self, 1.0)
	if conflict.state.is_empty():
		return
	var enemy: String = conflict.state.target
	var enemy_meta = countries.get(enemy, {})
	var supply: float = clampf(1.0 - cold_level() * 0.3 + (0.2 if "logistics" in completed_tech else 0.0) + (0.12 if "field_works" in completed_tech else 0.0) + float(mil_summary.get("raid_bonus", 0.0)) * 0.05, 0.3, 1.35)
	var barracks_levels := 0
	var naval_base_levels := 0
	for region_id in buildings:
		barracks_levels += buildings[region_id].get("barracks", 0)
		naval_base_levels += buildings[region_id].get("naval_base", 0)
	var bloc_mil: float = 1.0 + float(Data.BLOC_IDENTITIES.get(str(power_bloc.get("identity", "")), {}).get("military_bonus", 0.0)) + (0.10 * bloc_principle_mult("defensive_cooperation") if "defensive_cooperation" in power_bloc.get("principles", []) else 0.0)
	var army_tech: float = (1.10 if "line_infantry" in completed_tech else 1.0) * (1.2 if "rifling" in completed_tech else 1.0) * (1.14 if "repeaters" in completed_tech else 1.0) * (1.14 if "general_staff" in completed_tech else 1.0) * (1.16 if "breech_artillery" in completed_tech else 1.0) * (1.12 if "trench_works" in completed_tech else 1.0) * (1.22 if "machine_guns" in completed_tech else 1.0) * (1.24 if "mobile_armor" in completed_tech else 1.0)
	var law_mil: float = 1.18 if "army" in passed_laws else (0.90 if "peasant_levies" in passed_laws else 1.0)
	var ally_army := 0.0
	var ally_navy := 0.0
	for ally_cid in play_allies:
		var a_meta: Dictionary = countries.get(str(ally_cid), {})
		ally_army += float(a_meta.get("army", 0)) * 0.55
		ally_navy += float(a_meta.get("navy", 0)) * 0.45
	var def_ally_army := 0.0
	var def_ally_navy := 0.0
	for d_cid in play_def_allies:
		var da_meta: Dictionary = countries.get(str(d_cid), {})
		if not da_meta.is_empty() and not is_country_extinct(str(d_cid)):
			def_ally_army += float(da_meta.get("army", 0)) * 0.55
			def_ally_navy += float(da_meta.get("navy", 0)) * 0.45
	var cmd_off_b := 0.0
	for a_form in armies:
		var cid_m: String = str(a_form.get("commander_id", ""))
		if cid_m != "" and commanders.has(cid_m):
			cmd_off_b = maxf(cmd_off_b, float(commanders[cid_m].get("offense", 0.0)) * 0.45)
	# 占领/战线压力只由实际抵达前线（目标州或陆路相邻己方/盟国州）的军团推进，而非全国总兵力。
	var fl: Dictionary = MilitaryEngine.front_line_strength(self, enemy)
	var front_army: float = float(fl.get("battalions", 0)) * clampf(float(fl.get("morale", 1.0)), 0.3, 1.2)
	# 开局内战时主力军团仍驻首都、未抵达与敌接壤的州，不能把本国战力判为 0
	# （此前巴西对皮拉蒂尼/大帕拉必然速败）。按本土常备军 65% 计入防御战力。
	if front_army < 0.5 and bool(conflict.state.get("civil_war", false)):
		front_army = float(army) * 0.65
	var navy_tech: float = (1.25 if "steam_navy" in completed_tech else 1.0) * (1.3 if "ironclad" in completed_tech else 1.0) * (1.25 if "dreadnoughts" in completed_tech else 1.0)
	var navy_power: float = (navy + ally_navy) * navy_tech * law_mil * bloc_mil * (1.0 + naval_base_levels * 0.05) * (1.0 + float(mil_summary.get("blockade_bonus", 0.0)) * 0.12)
	var eff_enemy_army: float = float(enemy_meta.get("army", 10)) + def_ally_army
	var eff_enemy_navy: float = float(enemy_meta.get("navy", 5)) + def_ally_navy
	# 跨海远征投送：非陆邻战争且己方舰队在敌海区执行封锁/两栖登陆或陆军跨海航渡中，以制海权折算远征投送战力，避免远洋霸权因船期在开战数周内白白耗竭支持度。
	var overseas_naval_ops := false
	if front_army < 0.5 and not borders_country(enemy) and navy_power > eff_enemy_navy * 1.4:
		for f_op in fleets:
			if str(f_op.get("mission", "")) in ["blockade", "naval_invasion"]:
				overseas_naval_ops = true
				break
		if not overseas_naval_ops:
			for a_op in armies:
				if bool(a_op.get("by_sea", false)):
					overseas_naval_ops = true
					break
		if overseas_naval_ops:
			front_army = minf(float(army) * 0.65, float(navy) * 0.60)
	var army_power: float = (front_army + ally_army) * army_tech * law_mil * bloc_mil * (1.0 + barracks_levels * 0.05) * (1.0 + cmd_off_b)
	if opium_crisis is Dictionary:
		var op_lvl_c: float = clampf(float(opium_crisis.get("addiction_level", 0.0)), 0.0, 1.0)
		if op_lvl_c > 0.0:
			army_power *= (1.0 - 0.20 * op_lvl_c)
	# 不战而降已取消：列强或大国不再在战前倒计时自动屈服割地，领土争端必须通过真实战争或议和条约解决。
	var result: Dictionary = conflict.tick(army_power, eff_enemy_army, navy_power, eff_enemy_navy, supply, cold_level(), relations.get(enemy, 0))
	if result.weekly_cost > 0.0:
		# 封锁军费计入当周支出账（动员军饷由 _compute_budget 另行收取）。
		expenses += result.weekly_cost
		balance = income - expenses
	if not conflict.state.is_empty():
		var delta_occ: float = clampf(float(mil_summary.get("battle_warscore_delta", 0.0)) * 0.6 + float(mil_summary.get("raid_bonus", 0.0)) * 0.35, -3.5, 4.5)
		if int(fl.get("armies", 0)) == 0 and not bool(conflict.state.get("civil_war", false)) and not overseas_naval_ops:
			delta_occ = minf(delta_occ, 0.0)
		if absf(delta_occ) > 0.01 and str(conflict.state.get("phase", "")) == "war":
			# 不设占领地板：敌军战斗胜利可以把占领压回 75% 以下，
			# conflict.tick 内部会在占领跌破 ENFORCEMENT_OCCUPATION 时将 held_weeks 归零。
			conflict.state["occupation"] = clampf(float(conflict.state.get("occupation", 0.0)) + delta_occ, 0.0, 100.0)
			if float(conflict.state.get("occupation", 0.0)) < conflict.ENFORCEMENT_OCCUPATION:
				conflict.state["held_weeks"] = 0
			if delta_occ > 0.0:
				conflict.state["enemy_support"] = maxf(0.0, float(conflict.state.get("enemy_support", 100.0)) - delta_occ * 0.35)
	if result.message != "":
		log_entry("外交博弈", result.message)
	if not conflict.state.is_empty() and str(conflict.state.get("phase", "")) == "settlement" and pending_treaty.is_empty():
		pending_treaty = build_play_treaty()
	if result.ended:
		world_state_rev += 1
		prestige_bonus += float(result.prestige_delta)
		truces[enemy] = 26
		# 己方战争支持耗尽：记录城下之盟，保证战斗结束必有合约
		treasury -= 3000.0
		log_entry("签订城下之盟", "我国战争支持耗尽，被迫与%s签订停战和约：赔款£3000、停战26周。" % country_name(enemy))
		MilitaryEngine.evacuate_stranded_armies(self)
		if player == "CHI" and enemy == "GBR" and opium_crisis is Dictionary and str(opium_crisis.get("stage", "")) in ["war_active", "war_ultimatum"]:
			var has_gbr_hk := false
			for sp_k in region_splits:
				var sp_hk = region_splits[sp_k]
				if sp_hk is Dictionary and str(sp_hk.get("parent", "")) == "STATE_SHAOZHOU" and bool(sp_hk.get("is_treaty_port", false)) and str(owners.get(str(sp_k), sp_hk.get("owner", ""))) == "GBR":
					has_gbr_hk = true
					break
			if not has_gbr_hk and str(owners.get("STATE_SHAOZHOU", "")) == "CHI":
				create_treaty_port("STATE_SHAOZHOU", "GBR", "香港")
			opium_crisis["stage"] = "resolved_gbr_win"
			opium_crisis["war_started"] = false
			opium_crisis["addiction_level"] = maxf(float(opium_crisis.get("addiction_level", 0.0)), 0.35)
			radicals += 28000.0
			log_entry("签订《南京条约》", "大清鸦片战争失利，被迫签订《江宁条约》，将广东东部深港岛屿割让予不列颠设立永久条约港『英属香港』。")
		battles = []
		naval_battles = []
		play_allies = []
		play_def_allies = []
		play_wargoals = []


func _tick_events_and_objectives() -> void:
	# 年度预算审议：每 52 周核对一次财政可持续性。赤字超过收入两成时，
	# 议会拒绝无条件追加拨款——扣权威、增激进派，并自动削减一档福利开支。
	if week > 0 and posmod(week, 52) == 0:
		var gap: float = expenses - income
		if gap > maxf(1.0, income) * 0.2:
			authority = maxf(0.0, authority - 8.0)
			radicals += 30000.0
			if int(institution_levels.get("welfare", 0)) > 0:
				institution_levels["welfare"] = int(institution_levels.get("welfare", 0)) - 1
			log_entry("年度预算审议", "财政赤字超出岁入两成，议会拒绝追加拨款：权威 -8、激进派增加，社会保障署自动削减一档。")
	if treasury < -credit_limit:
		# 违约重组不再凭空清空透支缺口（负国库直接归零等于凭空铸钱）：
		# 缺口保留为重组期负债（钳制到重算后的信用额度），公债强制核销，重组期内逐周偿补。
		bond_debt = 0.0
		bond_holders = {"domestic": 0.0, "foreign": 0.0}
		debt_interest = 0.0
		queue.clear()
		topology_rev += 1
		recalculate(false, true)
		treasury = maxf(treasury, -credit_limit)
		if bankruptcy_weeks <= 0:
			investment_pool = maxf(0.0, investment_pool * 0.65)
			currency_value = clampf(currency_value * 0.90, 0.35, 1.65)
			inflation_rate = clampf(inflation_rate + 0.04, -0.08, 0.35)
			prestige_bonus -= 18.0
			radicals += 140000
			loyalists = maxf(0.0, loyalists * 0.60)
			bankruptcy_weeks = 26
			default_history = mini(20, default_history + 1)
			log_entry("债务违约重组", "国债突破信用额度引发主权违约！公债强制核销清零、透支缺口转入重组期负债，本币贬值并进入26周财政重组期；威望大幅受挫，激进派飙升。")
	DiplomacyEngine.tick_subjects(self)
	DiplomacyEngine.tick_opium_crisis(self)
	if week >= 8 and (week - 8) % 24 == 0 and active_event.is_empty():
		active_event = _pick_historical_event()
		event_index += 1
	history.append(gdp)
	while history.size() > HISTORY_WEEK_CAP:
		history.pop_front()
	population_history.append(population)
	while population_history.size() > HISTORY_WEEK_CAP:
		population_history.pop_front()
	sol_history.append(sol)
	while sol_history.size() > HISTORY_WEEK_CAP:
		sol_history.pop_front()
	if goods is Dictionary:
		for gid_h in goods.keys():
			var g_h: Dictionary = goods[gid_h]
			var arr_h: Array = goods_price_history.get(gid_h, [])
			arr_h.append(float(g_h.get("price", g_h.get("base", 20.0))))
			while arr_h.size() > 26:
				arr_h.pop_front()
			goods_price_history[gid_h] = arr_h
	_check_milestones()


func building_loss_streak(rid: String, bid: String) -> int:
	return int((building_loss_weeks.get(rid, {}) as Dictionary).get(bid, 0))


func _tick_building_bankruptcy() -> void:
	var demolished_any := false
	for rid_v in owners:
		if str(owners[rid_v]) != player:
			continue
		var rid: String = str(rid_v)
		var rb: Dictionary = buildings.get(rid, {})
		if rb.is_empty():
			continue
		var prof_m: Dictionary = building_profits.get(rid, {})
		var loss_m: Dictionary = building_loss_weeks.get(rid, {})
		for bid_v in rb.keys():
			var bid: String = str(bid_v)
			var lv: int = int(rb.get(bid, 0))
			if lv <= 0 or not Data.BUILDINGS.has(bid):
				if loss_m.has(bid):
					loss_m.erase(bid)
				continue
			var bspec: Dictionary = Data.BUILDINGS[bid]
			if bool(bspec.get("monument", false)) or bool(bspec.get("auto_only", false)):
				continue
			if str(bspec.get("group", "")) == "基建":
				if loss_m.has(bid):
					loss_m.erase(bid)
				continue
			var is_commercial: bool = (not (bspec.get("out", {}) as Dictionary).is_empty()) or float(bspec.get("minting", 0.0)) > 0.0
			if not is_commercial:
				continue
			if is_building_subsidized(rid, bid):
				if loss_m.has(bid):
					loss_m.erase(bid)
				continue
			# 开局两年内保护国家基础战略工业的最后 1 级火种，避免市场尚未磨合就被瞬间拆光
			if week < 104 and lv <= 1 and (bid in _STRATEGIC_FOUNDATION_BLDS):
				if loss_m.has(bid):
					loss_m.erase(bid)
				continue
			var prof_v: float = float(prof_m.get(bid, 0.0))
			var severe_loss_th: float = -35.0 * maxf(1.0, float(lv) * 0.60)
			if prof_v < severe_loss_th:
				var next_w: int = int(loss_m.get(bid, 0)) + 1
				if next_w >= BUILDING_BANKRUPT_LOSS_WEEKS:
					var new_lv: int = lv - 1
					if new_lv <= 0:
						rb.erase(bid)
					else:
						rb[bid] = new_lv
					if private_levels.has(rid) and (private_levels[rid] as Dictionary).has(bid):
						var cur_p: int = int(private_levels[rid][bid])
						if cur_p > 0:
							private_levels[rid][bid] = mini(new_lv, maxi(0, cur_p - 1))
							if int(private_levels[rid][bid]) <= 0:
								private_levels[rid].erase(bid)
					if foreign_capital.has(rid) and (foreign_capital[rid] as Dictionary).has(bid):
						var fc_d: Dictionary = foreign_capital[rid][bid]
						var priv_after: int = int(private_levels.get(rid, {}).get(bid, 0))
						var cap_fc: int = maxi(0, new_lv - priv_after)
						var cur_fc_sum := 0
						for fck in fc_d:
							cur_fc_sum += int(fc_d[fck])
						if cur_fc_sum > cap_fc:
							var excess := cur_fc_sum - cap_fc
							for fck in fc_d.keys():
								var fv: int = int(fc_d[fck])
								var cut := mini(fv, excess)
								if fv - cut <= 0:
									fc_d.erase(fck)
								else:
									fc_d[fck] = fv - cut
								excess -= cut
								if excess <= 0:
									break
					loss_m.erase(bid)
					demolished_any = true
					var rnm: String = str(regions_meta.get(rid, {}).get("name", rid))
					var bnm: String = str(bspec.get("name", bid))
					log_entry("企业破产裁撤", "%s的%s连续严重亏损 %d 周且未获补贴，被迫破产裁撤 1 级（现 Lv.%d）。" % [rnm, bnm, BUILDING_BANKRUPT_LOSS_WEEKS, new_lv])
				else:
					loss_m[bid] = next_w
			elif prof_v >= 0.0:
				if loss_m.has(bid):
					loss_m.erase(bid)
			elif loss_m.has(bid):
				# 轻微亏损波动时缓慢消化亏损计数，避免微亏触发连锁破产
				var dec_w: int = int(loss_m[bid]) - 1
				if dec_w <= 0:
					loss_m.erase(bid)
				else:
					loss_m[bid] = dec_w
		if loss_m.is_empty():
			building_loss_weeks.erase(rid)
		else:
			building_loss_weeks[rid] = loss_m
	if demolished_any:
		topology_rev += 1
		world_state_rev += 1


func _pick_historical_event() -> Dictionary:
	# 按国家实时政治经济状态，从定期通用事件池中筛选并抽取事件。
	if not active_event.is_empty():
		return active_event
	var cands: Array = []
	for ev in CommonEvents.EVENTS:
		if str(ev.get("trigger_mode", "periodic")) != "periodic":
			continue
		var eid: String = str(ev.get("id", ""))
		# 用 >= 而非 >：事件触发窗口是周期性的，避免冷却到期同帧重抽同一事件。
		if event_cooldowns.has(eid) and int(event_cooldowns[eid]) >= week:
			continue
		if not CommonEvents.cond_ok(self, ev):
			continue
		cands.append(ev)
	if cands.is_empty():
		return {}
	var total: float = 0.0
	for ev2 in cands:
		total += float(ev2.get("weight", 10))
	var roll: float = float(int(randf() * 10000.0)) / 10000.0 * total
	var acc: float = 0.0
	var chosen: Dictionary = cands[0]
	for ev3 in cands:
		acc += float(ev3.get("weight", 10))
		if roll <= acc:
			chosen = ev3
			break
	return _event_payload(chosen)


func trigger_category_event(mode: String, ctx: Dictionary = {}) -> bool:
	if not active_event.is_empty():
		return false
	var cands: Array = []
	for ev in CommonEvents.EVENTS:
		if str(ev.get("trigger_mode", "")) != mode:
			continue
		var eid: String = str(ev.get("id", ""))
		if event_cooldowns.has(eid) and int(event_cooldowns[eid]) >= week:
			continue
		if not CommonEvents.cond_ok(self, ev):
			continue
		cands.append(ev)
	if cands.is_empty():
		return false
	var total: float = 0.0
	for ev2 in cands:
		total += float(ev2.get("weight", 10))
	var roll: float = randf() * total
	var acc: float = 0.0
	var chosen: Dictionary = cands[0]
	for ev3 in cands:
		acc += float(ev3.get("weight", 10))
		if roll <= acc:
			chosen = ev3
			break
	active_event = _event_payload(chosen, ctx)
	event_index += 1
	return not active_event.is_empty()


func _event_payload(chosen: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	return CommonEvents.build_payload(self, chosen, ctx)


func _check_milestones() -> void:
	DiplomacyEngine.check_milestones(self)


func colony_map_signature() -> String:
	var parts: Array[String] = []
	for rid_v in colonies:
		var rid: String = str(rid_v)
		var cs: Dictionary = colony_states.get(rid, {})
		var tp_bucket: int = int(ceil(clampf(float(cs.get("tile_progress", 0.0)), 0.0, 100.0) / 25.0))
		parts.append("%s|%s|%d|%d|%d|%d" % [
			rid, str(player), int(cs.get("total_provinces", 0)),
			int(cs.get("claimed_provinces", 0)), tp_bucket,
			1 if bool(cs.get("paused_interest", false)) else 0,
		])
	for ai_v in ai_ledgers:
		var ai_cid := str(ai_v)
		if ai_cid == str(player):
			continue
		var ai_cols: Dictionary = ai_ledgers[ai_v].get("diplo", {}).get("colonies", {})
		for rid_v in ai_cols:
			var rid: String = str(rid_v)
			var total: int = maxi(1, DiplomacyEngine.colony_province_count(regions_meta.get(rid, {}), rid))
			var pct: float = float(ai_cols[rid_v])
			var raw: float = clampf(pct / 100.0, 0.0, 0.999) * float(total)
			var claimed: int = clampi(int(floor(raw)), 1 if pct >= 1.0 else 0, maxi(1, total - 1))
			var sub_bucket: int = int(floor((raw - floor(raw)) * 3.0))
			parts.append("%s|%s|%d|%d|%d" % [rid, ai_cid, total, claimed, sub_bucket])
	parts.sort()
	return "|".join(parts)


func colony_texture_signature() -> String:
	var parts: Array[String] = []
	for rid_v in colonies:
		var rid: String = str(rid_v)
		var cs: Dictionary = colony_states.get(rid, {})
		parts.append("%s|%s|%d|%d|%d" % [
			rid, str(player), int(cs.get("total_provinces", 0)),
			int(cs.get("claimed_provinces", 0)), 1 if bool(cs.get("paused_interest", false)) else 0,
		])
	for ai_v in ai_ledgers:
		var ai_cid := str(ai_v)
		if ai_cid == str(player):
			continue
		var ai_cols: Dictionary = ai_ledgers[ai_v].get("diplo", {}).get("colonies", {})
		for rid_v in ai_cols:
			var rid: String = str(rid_v)
			var meta: Dictionary = regions_meta.get(rid, {})
			var total: int = maxi(1, DiplomacyEngine.colony_province_count(meta, rid))
			var pct: float = float(ai_cols[rid_v])
			var raw := clampf(pct / 100.0, 0.0, 0.999) * float(total)
			var claimed: int = clampi(int(floor(raw)), 1 if pct >= 1.0 else 0, maxi(1, total - 1))
			parts.append("%s|%s|%d|%d" % [rid, ai_cid, total, claimed])
	parts.sort()
	return "|".join(parts)


func _tick_colonies(step_frac: float = 1.0) -> void:
	DiplomacyEngine.tick_colonies(self, step_frac)


func milestone_status(milestone_id: String) -> Dictionary:
	return DiplomacyEngine.milestone_status(self, milestone_id)


# 真实建造工期（周）：cp_cost ÷ 周可用 CP（轨道产能×效率，受每周项目上限约束）。
# 供 UI 显示——spec.weeks 只是旧标注，与 CP 数学脱节。
func building_build_weeks(building_id: String) -> int:
	var cp: float = float(Data.building_cp_cost(building_id))
	var wk_cp: float = minf(maxf(construction_gov_cp, 4.0), max_project_weekly_cp()) * clampf(construction_efficiency, 0.35, 1.0)
	return maxi(1, int(ceil(cp / maxf(1.0, wk_cp))))


func building_refit_weeks(region_id: String, building_id: String, target_pm: String) -> int:
	var lv: int = maxi(1, int(buildings.get(region_id, {}).get(building_id, 1)))
	var cur_pm: String = str(production_methods.get(region_id, {}).get(building_id, "basic"))
	var cp: float = Data.building_refit_cp_cost(building_id, lv, cur_pm, target_pm)
	var wk_cp: float = minf(maxf(construction_gov_cp, 4.0), max_project_weekly_cp()) * clampf(construction_efficiency, 0.35, 1.0)
	return maxi(1, int(ceil(cp / maxf(1.0, wk_cp))))


static func is_refit_project(proj: Dictionary) -> bool:
	return str(proj.get("kind", "build")) == "refit"


func queued_refit_index(region_id: String, building_id: String) -> int:
	for i in range(queue.size()):
		var proj: Dictionary = queue[i]
		if str(proj.get("kind", "build")) == "refit" and str(proj.get("region", "")) == region_id and str(proj.get("building", "")) == building_id:
			return i
	return -1


func queued_refit_project(region_id: String, building_id: String) -> Dictionary:
	var idx: int = queued_refit_index(region_id, building_id)
	return queue[idx] if idx >= 0 else {}


func queued_refit_count() -> int:
	var cnt := 0
	for proj in queue:
		if str(proj.get("kind", "build")) == "refit":
			cnt += 1
	return cnt


func _construction_capacity_error(region_id: String, building_id: String) -> String:
	var rmeta: Dictionary = regions_meta.get(region_id, {})
	var dep_key: String = deposit_key_for_building(building_id)
	if dep_key != "":
		var dep_cap: int = effective_deposit_cap(region_id, dep_key)
		var used_dep: int = used_deposit_levels(region_id, dep_key)
		if used_dep >= dep_cap:
			return "%s储量已满或未探明（%d/%d级），无法继续扩建。" % [deposit_display_name(dep_key), used_dep, dep_cap] if dep_cap > 0 else "该州无可供开发的%s矿脉或资源点。" % deposit_display_name(dep_key)
	elif building_id in Data.ARABLE_BUILDINGS:
		var cur_lv: int = int(buildings.get(region_id, {}).get(building_id, 0))
		var suit_err: String = Data.crop_suitability_error(rmeta, building_id, cur_lv)
		if suit_err != "":
			return suit_err
		var arable_cap: int = int(rmeta.get("arable_land", 25))
		var used_arable: int = used_arable_levels(region_id)
		if used_arable >= arable_cap:
			return "该州可用耕地已满（%d/%d级），无法继续开垦。" % [used_arable, arable_cap]
	return ""


func _auto_invest() -> bool:
	var owned: Array = buildings.keys()
	if owned.is_empty():
		return false
	var priv_queued := 0
	for q_item in queue:
		if bool(q_item.get("private", false)):
			priv_queued += 1
	var max_priv_q: int = clampi(int(ceil(maxf(construction_priv_cp, 15.0) / maxf(10.0, max_project_weekly_cp() * 0.60))) + 4, 14, 52)
	var max_tot_q: int = maxi(96, max_priv_q * 2 + 24)
	if priv_queued >= max_priv_q or queue.size() >= max_tot_q:
		return false
	# 私人资本按各地区税后投资回报(ROI)择优选址：减税→税后利润↑→ROI↑→资本流入设厂
	var ranked: Array = owned.duplicate()
	ranked.sort_custom(func(a, b): return float(region_roi.get(str(a), 0.0)) > float(region_roi.get(str(b), 0.0)))
	var base_options := [
		"textile", "tools", "farm", "logging", "steel", "coal", "iron", "rail",
		"paper_mill", "furniture_workshop", "engines", "chemical_plant",
		"food_industries", "glassworks", "power_plant", "copper", "ranch",
		"oil_well", "auto_factory", "electrics_factory", "sulfur_mine",
		"lead_mine", "steamer_shipyard", "cotton", "rubber_plantation",
	]
	var best_region: String = ""
	var best_bid: String = ""
	var best_score: float = -1e9
	for idx in range(mini(ranked.size(), 12)):
		var rid: String = str(ranked[idx])
		var res_name: String = str(regions_meta.get(rid, {}).get("resource", ""))
		var pop_headroom: float = maxf(0.0, float(region_pops.get(rid, {}).get("pop_m", 0.2)) - 0.15)
		var labor_bias: float = clampf(minf(8.0, pop_headroom * 1.5), 0.0, 8.0)
		var location_score: float = clampf(float(region_roi.get(rid, 0.0)) * 1200.0, -20.0, 40.0) + labor_bias
		for candidate in base_options:
			if not Data.BUILDINGS.has(candidate):
				continue
			var req_tech: String = str(Data.BUILDINGS[candidate].get("tech", ""))
			if req_tech != "" and not (req_tech in completed_tech):
				continue
			if _construction_capacity_error(rid, candidate) != "":
				continue
			var cost_val: float = float(Data.BUILDINGS[candidate].cost)
			if investment_pool < cost_val:
				continue
			var score: float = location_score + (18.0 if Data.has_resource_affinity(res_name, candidate) else 0.0)
			for g_out in Data.BUILDINGS[candidate].out:
				if goods.has(g_out):
					score += maxf(-5.0, float(goods[g_out].change) * 0.45)
			score -= float(buildings[rid].get(candidate, 0)) * 2.5
			if score > best_score:
				best_score = score
				best_region = rid
				best_bid = candidate
	if best_bid == "":
		return false
	var cost: float = Data.BUILDINGS[best_bid].cost
	if investment_pool >= cost:
		investment_pool -= cost
		queue.append({
			"region": best_region,
			"region_name": regions_meta[best_region].name,
			"building": best_bid,
			"progress": 0,
			"weeks": Data.BUILDINGS[best_bid].weeks,
			"cp_cost": Data.building_cp_cost(best_bid),
			"cp_done": 0.0,
			"private": true,
		})
		return true
	return false


func enqueue(region_id: String, building_id: String, region_name: String = "") -> bool:
	last_error = ""
	if owners.get(region_id) != player or not Data.BUILDINGS.has(building_id):
		last_error = "只能在本国地区建设。"
		return false
	if building_id == "monument_canal":
		last_error = "跨洋运河需通过【进度→历史决议】立项开凿。"
		return false
	var spec: Dictionary = Data.BUILDINGS[building_id]
	if bool(spec.get("monument", false)):
		# 国家资格与 UI 列表使用同一判定，避免「列表隐藏但后端仍可建」的绕过。
		var wc: Array = Array(spec.get("wonder_countries", []))
		if not wc.is_empty() and not (player in wc):
			var wc_names: String = ""
			for wc_c in wc:
				wc_names = wc_names + ("、" if wc_names != "" else "") + country_name(str(wc_c))
			last_error = "%s仅%s可立项，当前国家不满足要求。" % [str(spec.name), wc_names]
			return false
		var u_st: String = str(spec.get("unique_state", ""))
		if u_st != "" and region_id != u_st:
			last_error = "%s只能在历史所在地区（%s）建造。" % [str(spec.name), str(regions_meta.get(u_st, {}).get("name", u_st))]
			return false
		if building_count(building_id) > 0:
			last_error = "%s为国家级唯一奇观，已建成。" % str(spec.name)
			return false
		for qp in queue:
			if str(qp.get("kind", "build")) != "refit" and str(qp.get("building", "")) == building_id:
				last_error = "%s已在建造队列中。" % str(spec.name)
				return false
	var required: String = spec.tech
	if required != "" and required not in completed_tech:
		last_error = "请先研究%s。" % Data.TECHS[required].name
		return false
	last_error = _construction_capacity_error(region_id, building_id)
	if last_error != "":
		return false
	if queue.size() >= 64:
		last_error = "建造队列已达上限（64项）。"
		return false
	if treasury < spec.cost:
		last_error = "国库资金不足。"
		return false
	treasury -= spec.cost
	queue.append({
		"region": region_id,
		"region_name": region_name if region_name != "" else regions_meta.get(region_id, {}).get("name", region_id),
		"building": building_id,
		"progress": 0,
		"weeks": spec.weeks,
		"cp_cost": Data.building_cp_cost(building_id),
		"cp_done": 0.0,
		"private": false,
	})
	recalculate(false, false)
	return true


# 队列项目退款路由：外资→外资方国库、私营→投资池、政府→国库（改装项按实际改装造价退款）。
func _refund_project(project: Dictionary, frac: float) -> void:
	if not Data.BUILDINGS.has(str(project.get("building", ""))):
		return
	var base_cost: float = float(project.get("cost", Data.BUILDINGS[str(project.building)].cost))
	var refund: float = base_cost * clampf(frac, 0.0, 1.0)
	if project.has("foreign"):
		var foreign_owner: String = str(project.foreign)
		if countries.has(foreign_owner):
			countries[foreign_owner]["treasury"] = float(countries[foreign_owner].get("treasury", 0.0)) + refund
	elif project.get("private", false):
		investment_pool += refund
	else:
		treasury += refund


func cancel_project(index: int) -> bool:
	if index < 0 or index >= queue.size():
		return false
	var project = queue[index]
	var cp_cost: float = float(project.get("cp_cost", 0.0))
	var ratio_done: float = (float(project.get("cp_done", 0.0)) / cp_cost) if cp_cost > 0.0 else (float(project.progress) / maxf(1.0, float(project.weeks)))
	var fraction: float = clampf(1.0 - ratio_done, 0.0, 1.0)
	_refund_project(project, fraction * 0.8)
	queue.remove_at(index)
	recalculate()
	return true


func queued_building_count(region_id: String, building_id: String) -> int:
	var count := 0
	for proj in queue:
		if str(proj.get("kind", "build")) == "refit":
			continue
		if str(proj.get("region", "")) == region_id and str(proj.get("building", "")) == building_id:
			count += 1
	return count


func cancel_latest_building_queue(region_id: String, building_id: String) -> bool:
	for i in range(queue.size() - 1, -1, -1):
		var proj: Dictionary = queue[i]
		if str(proj.get("kind", "build")) == "refit":
			continue
		if str(proj.get("region", "")) == region_id and str(proj.get("building", "")) == building_id:
			return cancel_project(i)
	return false


func demolish_building(region_id: String, building_id: String) -> bool:
	last_error = ""
	if owners.get(region_id) != player or not Data.BUILDINGS.has(building_id):
		last_error = "只能在本国地区拆除建筑。"
		return false
	var spec: Dictionary = Data.BUILDINGS[building_id]
	if bool(spec.get("monument", false)):
		last_error = "历史奇观地标不可拆除。"
		return false
	if not buildings.has(region_id):
		last_error = "该地区尚无此建筑。"
		return false
	var b_map: Dictionary = buildings[region_id]
	var cur_lvl: int = int(b_map.get(building_id, 0))
	if cur_lvl <= 0:
		last_error = "该建筑当前没有可拆除的建成等级。"
		return false
	var new_lvl: int = cur_lvl - 1
	if new_lvl <= 0:
		b_map.erase(building_id)
		if subsidized_buildings.has(region_id):
			subsidized_buildings[region_id].erase(building_id)
			if (subsidized_buildings[region_id] as Dictionary).is_empty():
				subsidized_buildings.erase(region_id)
		var r_idx: int = queued_refit_index(region_id, building_id)
		if r_idx >= 0:
			var r_proj: Dictionary = queue[r_idx]
			var r_cp: float = float(r_proj.get("cp_cost", 0.0))
			var r_done: float = (float(r_proj.get("cp_done", 0.0)) / r_cp) if r_cp > 0.0 else 0.0
			_refund_project(r_proj, clampf(1.0 - r_done, 0.0, 1.0) * 0.8)
			queue.remove_at(r_idx)
	else:
		b_map[building_id] = new_lvl
	var p_map: Dictionary = private_levels.get(region_id, {})
	var cur_priv: int = int(p_map.get(building_id, 0))
	var foreign_owners: Dictionary = foreign_capital.get(region_id, {}).get(building_id, {})
	var foreign_total: int = 0
	for levels in foreign_owners.values():
		foreign_total += int(levels)
	# 无补偿拆除：先消耗未被持有的国有等级，再国内私有，最后按国家ID扣外资。
	var remove_owned: int = maxi(0, cur_priv + foreign_total - new_lvl)
	if remove_owned > 0 and cur_priv > 0:
		var remove_private: int = mini(cur_priv, remove_owned)
		if remove_private == cur_priv:
			p_map.erase(building_id)
		else:
			p_map[building_id] = cur_priv - remove_private
		remove_owned -= remove_private
	if remove_owned > 0:
		var foreign_ids: Array = foreign_owners.keys()
		foreign_ids.sort()
		for cid in foreign_ids:
			var remove_foreign: int = mini(int(foreign_owners[cid]), remove_owned)
			foreign_owners[cid] = int(foreign_owners[cid]) - remove_foreign
			if int(foreign_owners[cid]) == 0:
				foreign_owners.erase(cid)
			remove_owned -= remove_foreign
			if remove_owned <= 0:
				break
	topology_rev += 1
	recalculate()
	return true


func buildings_total_levels() -> int:
	var total: int = 0
	for rid in buildings:
		var bm: Dictionary = buildings[rid]
		for bk in bm:
			total += int(bm[bk])
	return total


func toggle_gov_construction() -> bool:
	gov_construction_paused = not gov_construction_paused
	recalculate()
	return gov_construction_paused


func move_build(index: int, delta: int, to_extreme: bool = false) -> bool:
	if index < 0 or index >= queue.size() or delta == 0:
		return false
	var dir: int = -1 if delta < 0 else 1
	var is_priv: bool = bool(queue[index].get("private", false))
	if to_extreme:
		if dir < 0:
			var first_same: int = -1
			for i in range(index):
				if bool(queue[i].get("private", false)) == is_priv:
					first_same = i
					break
			if first_same < 0 or first_same >= index:
				return false
			var item: Dictionary = queue[index]
			queue.remove_at(index)
			queue.insert(first_same, item)
			return true
		else:
			var last_same: int = -1
			for i in range(queue.size() - 1, index, -1):
				if bool(queue[i].get("private", false)) == is_priv:
					last_same = i
					break
			if last_same <= index:
				return false
			var item: Dictionary = queue[index]
			queue.remove_at(index)
			queue.insert(last_same, item)
			return true
	var target: int = index + dir
	while target >= 0 and target < queue.size():
		if bool(queue[target].get("private", false)) == is_priv:
			var tmp: Dictionary = queue[index]
			queue[index] = queue[target]
			queue[target] = tmp
			return true
		target += dir
	return false


func set_tariff(good: String, index: int) -> bool:
	last_error = ""
	if not Data.GOODS.has(good) or index < 0 or index >= Data.TARIFF_RATES.size():
		last_error = "无效的商品或关税档位。"
		return false
	if index > 0 and has_law("free_trade"):
		last_error = "现行《自由贸易》法律禁止征收保护性关税（仅可保持 0% 零关税）。"
		return false
	tariffs[good] = index
	recalculate()
	return true


func privatize(region_id: String, building_id: String) -> bool:
	last_error = ""
	if not Data.BUILDINGS.has(building_id):
		last_error = "无效的建筑类型。"
		return false
	if owners.get(region_id) != player:
		return false
	var total: int = buildings.get(region_id, {}).get(building_id, 0)
	var priv: int = private_levels.get(region_id, {}).get(building_id, 0)
	var foreign_total: int = 0
	for levels in foreign_capital.get(region_id, {}).get(building_id, {}).values():
		foreign_total += int(levels)
	if total - priv - foreign_total <= 0:
		last_error = "没有可出售的国有建筑等级。"
		return false
	var buy_cost: float = float(Data.BUILDINGS[building_id].cost) * 0.5
	if investment_pool < buy_cost:
		last_error = "民间投资池余额不足（需 £%.0f，当前 £%.0f），资本家尚无力认购该国有资产。" % [buy_cost, investment_pool]
		return false
	investment_pool -= buy_cost
	private_levels[region_id][building_id] = priv + 1
	treasury += buy_cost
	recalculate()
	return true


func economy_of_scale_cap() -> float:
	var cap: float = 0.20
	if "mechanization" in completed_tech:
		cap += 0.10
	if "shift_work" in completed_tech:
		cap += 0.10
	if "conveyor_assembly" in completed_tech:
		cap += 0.10
	return minf(0.50, cap)


func economy_of_scale_mult(level: int) -> float:
	if level <= 1:
		return 1.0
	return 1.0 + minf(economy_of_scale_cap(), float(level - 1) * 0.01)


func can_subsidize_building(rid: String, bid: String) -> Dictionary:
	if str(owners.get(rid, "")) != player:
		return {"ok": false, "allowed": false, "reason": "仅可补贴本国领土内的建筑。"}
	if not Data.BUILDINGS.has(bid):
		return {"ok": false, "allowed": false, "reason": "未知建筑类型。"}
	var spec: Dictionary = Data.BUILDINGS[bid]
	if bool(spec.get("monument", false)):
		return {"ok": false, "allowed": false, "reason": "奇观地标无需产业补贴。"}
	if int(buildings.get(rid, {}).get(bid, 0)) <= 0:
		return {"ok": false, "allowed": false, "reason": "需至少建成 1 级方可开启补贴。"}
	if active_law_in_group("economic_system") == "investment":
		if not (bid in ["rail", "port", "power_plant", "trade_center"]):
			return {"ok": false, "allowed": false, "reason": "《自由放任政策》下仅允许对铁路、港口、电厂与贸易中心等基础设施进行补贴。"}
	return {"ok": true, "allowed": true, "reason": ""}


func is_building_subsidized(rid: String, bid: String) -> bool:
	return bool(subsidized_buildings.get(rid, {}).get(bid, false))


func toggle_subsidy(rid: String, bid: String) -> bool:
	last_error = ""
	if is_building_subsidized(rid, bid):
		subsidized_buildings[rid].erase(bid)
		if (subsidized_buildings[rid] as Dictionary).is_empty():
			subsidized_buildings.erase(rid)
		topology_rev += 1
		recalculate(false, false)
		log_entry("停止补贴", "已取消%s『%s』的国家财政补贴。" % [str(regions_meta.get(rid, {}).get("name", rid)), str(Data.BUILDINGS.get(bid, {}).get("name", bid))])
		return true
	var chk: Dictionary = can_subsidize_building(rid, bid)
	if not bool(chk.get("ok", false)):
		last_error = str(chk.get("reason", "当前无法补贴该建筑。"))
		return false
	if not subsidized_buildings.has(rid):
		subsidized_buildings[rid] = {}
	subsidized_buildings[rid][bid] = true
	topology_rev += 1
	recalculate(false, false)
	log_entry("开启补贴", "已为%s『%s』开启国库亏损兜底补贴。" % [str(regions_meta.get(rid, {}).get("name", rid)), str(Data.BUILDINGS[bid].name)])
	return true


func toggle_subsidy_all(bid: String) -> int:
	last_error = ""
	if not Data.BUILDINGS.has(bid):
		last_error = "未知建筑类型。"
		return 0
	var bname: String = str(Data.BUILDINGS[bid].get("name", bid))
	var active_rids: Array[String] = []
	var owned_rids: Array[String] = []
	for rid_v in owners:
		if str(owners[rid_v]) != player:
			continue
		var rid: String = str(rid_v)
		if int(buildings.get(rid, {}).get(bid, 0)) <= 0:
			continue
		owned_rids.append(rid)
		if is_building_subsidized(rid, bid):
			active_rids.append(rid)
	if not active_rids.is_empty():
		for rid in active_rids:
			if subsidized_buildings.has(rid):
				subsidized_buildings[rid].erase(bid)
				if (subsidized_buildings[rid] as Dictionary).is_empty():
					subsidized_buildings.erase(rid)
		topology_rev += 1
		recalculate(false, false)
		log_entry("批量停止补贴", "已取消全国 %d 州『%s』的财政补贴。" % [active_rids.size(), bname])
		return -active_rids.size()
	var enabled_n := 0
	var first_err := ""
	for rid in owned_rids:
		var chk: Dictionary = can_subsidize_building(rid, bid)
		if bool(chk.get("ok", false)):
			if not subsidized_buildings.has(rid):
				subsidized_buildings[rid] = {}
			subsidized_buildings[rid][bid] = true
			enabled_n += 1
		elif first_err == "":
			first_err = str(chk.get("reason", ""))
	if enabled_n <= 0:
		last_error = first_err if first_err != "" else "当前无可补贴的『%s』。" % bname
		return 0
	topology_rev += 1
	recalculate(false, false)
	log_entry("批量开启补贴", "已为全国 %d 州『%s』开启国库兜底补贴。" % [enabled_n, bname])
	return enabled_n


func nationalize(rid: String, bid: String, compensate: bool = true) -> bool:
	last_error = ""
	if str(owners.get(rid, "")) != player or not Data.BUILDINGS.has(bid):
		last_error = "只能国有化本国领土内的建筑。"
		return false
	var total: int = int(buildings.get(rid, {}).get(bid, 0))
	if total <= 0:
		last_error = "该地区尚无此建筑。"
		return false
	var p_map: Dictionary = private_levels.get(rid, {})
	var priv: int = clampi(int(p_map.get(bid, 0)), 0, total)
	var fc_owners: Dictionary = foreign_capital.get(rid, {}).get(bid, {})
	var fc_total: int = 0
	for lv in fc_owners.values():
		fc_total += int(lv)
	if priv + fc_total <= 0:
		last_error = "该建筑已全部为国有产权。"
		return false
	if active_law_in_group("economic_system") == "investment":
		last_error = "现行《自由放任政策》禁止国有化或强制征收私人产业。"
		return false
	var buyout_cost: float = float(Data.BUILDINGS[bid].cost) * 0.65 if compensate else 0.0
	if compensate and treasury < buyout_cost:
		last_error = "赎买 1 级国有化产权需国库现款 £%.0f。" % buyout_cost
		return false
	var reclaimed_owner: String = ""
	var foreign_ledger: Dictionary = {}
	if priv > 0:
		reclaimed_owner = "domestic"
	else:
		var fkeys: Array = fc_owners.keys()
		fkeys.sort()
		for fk_v in fkeys:
			var fcid: String = str(fk_v)
			if int(fc_owners[fcid]) > 0:
				reclaimed_owner = fcid
				break
	if reclaimed_owner == "":
		last_error = "未找到可回收的非国有股权。"
		return false
	if compensate and reclaimed_owner != "domestic":
		if not countries.has(reclaimed_owner):
			last_error = "外资产权所属国已不存在。"
			return false
		foreign_ledger = ai_ledger(reclaimed_owner)
		if foreign_ledger.is_empty():
			last_error = "外资所属国财政账本不可用，无法支付赎买补偿。"
			return false
	if priv > 0:
		if priv - 1 <= 0:
			p_map.erase(bid)
		else:
			p_map[bid] = priv - 1
		private_levels[rid] = p_map
	else:
		var rem_f: int = int(fc_owners[reclaimed_owner]) - 1
		if rem_f <= 0:
			fc_owners.erase(reclaimed_owner)
		else:
			fc_owners[reclaimed_owner] = rem_f
	if compensate:
		treasury -= buyout_cost
		if reclaimed_owner == "domestic":
			investment_pool += buyout_cost
		else:
			foreign_ledger["treasury"] = float(foreign_ledger.get("treasury", 0.0)) + buyout_cost
		log_entry("赎买国有化", "斥资 £%.0f 赎回%s 1 级『%s』产权归入国有。" % [buyout_cost, str(regions_meta.get(rid, {}).get("name", rid)), str(Data.BUILDINGS[bid].name)])
	else:
		infamy = minf(120.0, infamy + 2.0)
		radicals += 0.03
		investment_pool = maxf(0.0, investment_pool - float(Data.BUILDINGS[bid].cost) * 0.25)
		PoliticsEngine.shift_approval(self, "工业家", -2)
		if reclaimed_owner != "domestic":
			if relations.has(reclaimed_owner):
				relations[reclaimed_owner] = maxi(-100, int(relations[reclaimed_owner]) - 25)
			country_leverage[reclaimed_owner] = maxf(0.0, float(country_leverage.get(reclaimed_owner, 0.0)) - 20.0)
			log_entry("强制国有化", "无偿没收%s在%s持有的 1 级『%s』（恶名+2，双边关系-25）。" % [country_name(reclaimed_owner), str(regions_meta.get(rid, {}).get("name", rid)), str(Data.BUILDINGS[bid].name)])
		else:
			log_entry("强制国有化", "强制收归%s 1 级私营『%s』归国有（恶名+2，工业家-2）。" % [str(regions_meta.get(rid, {}).get("name", rid)), str(Data.BUILDINGS[bid].name)])
	topology_rev += 1
	recalculate()
	return true


func gov_wage_spec() -> Dictionary:
	return Data.WAGE_TIERS[clampi(gov_wage_level, 0, Data.WAGE_TIERS.size() - 1)]


func mil_wage_spec() -> Dictionary:
	return Data.WAGE_TIERS[clampi(mil_wage_level, 0, Data.WAGE_TIERS.size() - 1)]


func set_gov_wage_level(level: int) -> bool:
	last_error = ""
	var nxt: int = clampi(level, 0, Data.WAGE_TIERS.size() - 1)
	if nxt == gov_wage_level:
		return true
	gov_wage_level = nxt
	var sp: Dictionary = gov_wage_spec()
	recalculate()
	log_entry("公务员薪俸调整", "政府文官薪俸档位调整为【%s】（%.0f%%）。" % [str(sp.get("name", "")), float(sp.get("mult", 1.0)) * 100.0])
	return true


func set_mil_wage_level(level: int) -> bool:
	last_error = ""
	var nxt: int = clampi(level, 0, Data.WAGE_TIERS.size() - 1)
	if nxt == mil_wage_level:
		return true
	mil_wage_level = nxt
	var sp: Dictionary = mil_wage_spec()
	recalculate()
	log_entry("军队军饷调整", "海陆军官兵薪饷档位调整为【%s】（%.0f%%）。" % [str(sp.get("name", "")), float(sp.get("mult", 1.0)) * 100.0])
	return true


func effective_ig_approval(gname: String) -> int:
	var base: int = int(group_approval.get(gname, 0))
	var gov_app: int = int(gov_wage_spec().get("ig_app", 0))
	var mil_app: int = int(mil_wage_spec().get("ig_app", 0))
	if gname in ["知识分子", "小市民"]:
		base += gov_app
	elif gname == "武装力量":
		base += mil_app
	if reform != "" and Data.LAWS.has(reform):
		var st: float = PoliticsEngine.law_stance(reform, gname, self)
		if st <= -0.35:
			var in_g: bool = gname in government_igs
			var big_cl: bool = effective_group_clout(gname) >= 20
			base -= (3 if in_g else (3 if big_cl else 2))
		elif st >= 0.70:
			base += 1
	return clampi(base, -10, 10)


func resolve_civil_war_crisis(choice: String) -> Dictionary:
	return PoliticsEngine.resolve_civil_war_crisis(self, choice)


func set_production_method(region_id: String, building_id: String, method: String, immediate: bool = false, defer_recalc: bool = false) -> bool:
	last_error = ""
	if owners.get(region_id) != player or not Data.BUILDINGS.has(building_id):
		return false
	if not Data.PRODUCTION_METHODS.has(method):
		return false
	var req_tech: String = str(Data.PRODUCTION_METHODS[method].get("tech", ""))
	if req_tech != "" and req_tech not in completed_tech:
		var pm_spec: Dictionary = Data.sector_pm_info(building_id, method)
		if method == "steam":
			last_error = "%s需要机械化工坊科技。" % str(pm_spec.get("name", "蒸汽机械"))
		else:
			last_error = "%s需要%s科技。" % [str(pm_spec.get("name", Data.PRODUCTION_METHODS[method].name)), Data.TECHS[req_tech].name]
		return false
	var cur_pm: String = str(production_methods.get(region_id, {}).get(building_id, "basic"))
	var lv: int = int(buildings.get(region_id, {}).get(building_id, 0))
	if immediate or lv <= 0:
		var old_ridx: int = queued_refit_index(region_id, building_id)
		if old_ridx >= 0:
			var old_proj: Dictionary = queue[old_ridx]
			var old_cp: float = float(old_proj.get("cp_cost", 0.0))
			var old_done: float = (float(old_proj.get("cp_done", 0.0)) / old_cp) if old_cp > 0.0 else 0.0
			_refund_project(old_proj, clampf(1.0 - old_done, 0.0, 1.0) * 0.8)
			queue.remove_at(old_ridx)
		if not production_methods.has(region_id):
			production_methods[region_id] = {}
		production_methods[region_id][building_id] = method
		topology_rev += 1
		if not defer_recalc:
			recalculate()
		return true

	# 在役建筑切换生产方式：进入建造队列执行「改装」，消耗较短工期完成产线切换
	var ex_idx: int = queued_refit_index(region_id, building_id)
	if method == cur_pm:
		if ex_idx >= 0:
			var ex_proj: Dictionary = queue[ex_idx]
			var ex_cp: float = float(ex_proj.get("cp_cost", 0.0))
			var ex_ratio: float = (float(ex_proj.get("cp_done", 0.0)) / ex_cp) if ex_cp > 0.0 else (float(ex_proj.get("progress", 0.0)) / maxf(1.0, float(ex_proj.get("weeks", 1.0))))
			_refund_project(ex_proj, clampf(1.0 - ex_ratio, 0.0, 1.0) * 0.8)
			queue.remove_at(ex_idx)
			if not defer_recalc:
				recalculate(false, false)
			return true
		last_error = "该建筑当前已采用此生产方式。"
		return false

	var refit_cp: float = Data.building_refit_cp_cost(building_id, lv, cur_pm, method)
	var refit_cost: float = Data.building_refit_cost(building_id, lv, cur_pm, method)
	var refit_wk: int = building_refit_weeks(region_id, building_id, method)

	if ex_idx >= 0:
		var existing: Dictionary = queue[ex_idx]
		if str(existing.get("target_pm", "")) == method:
			last_error = "该建筑已在改装队列中。"
			return false
		var old_cp_c: float = maxf(1.0, float(existing.get("cp_cost", refit_cp)))
		var old_cp_d: float = float(existing.get("cp_done", 0.0))
		var old_rem_frac: float = clampf(1.0 - old_cp_d / old_cp_c, 0.0, 1.0)
		var old_refund: float = float(existing.get("cost", 0.0)) * old_rem_frac * 0.8
		var net_fee: float = refit_cost - old_refund
		if net_fee > 0.0 and treasury + maxf(0.0, credit_limit * 0.5) < net_fee:
			last_error = "国库资金不足以支付改装费用。"
			return false
		treasury -= net_fee
		var kept_cp: float = minf(old_cp_d, refit_cp * 0.5)
		existing["from_pm"] = cur_pm
		existing["target_pm"] = method
		existing["cp_cost"] = refit_cp
		existing["cp_done"] = kept_cp
		existing["weeks"] = refit_wk
		existing["progress"] = clampf((kept_cp / maxf(1.0, refit_cp)) * float(refit_wk), 0.0, float(refit_wk) * 0.95)
		existing["cost"] = refit_cost
		if not defer_recalc:
			recalculate(false, false)
		return true

	if queue.size() >= 96:
		last_error = "建造与改装队列已满。"
		return false
	if refit_cost > 0.0 and treasury + maxf(0.0, credit_limit * 0.5) < refit_cost:
		last_error = "国库资金不足以支付改装费用。"
		return false
	if refit_cost > 0.0:
		treasury -= refit_cost
	queue.append({
		"kind": "refit",
		"region": region_id,
		"region_name": str(regions_meta.get(region_id, {}).get("name", region_id)),
		"building": building_id,
		"from_pm": cur_pm,
		"target_pm": method,
		"progress": 0.0,
		"weeks": refit_wk,
		"cp_cost": refit_cp,
		"cp_done": 0.0,
		"cost": refit_cost,
		"private": false,
	})
	if not defer_recalc:
		recalculate(false, false)
	return true


func is_company_historical_for(company_id: String, cid: String = "") -> bool:
	var target: String = cid if cid != "" else str(player)
	var spec: Dictionary = Data.COMPANIES.get(company_id, {})
	if spec.is_empty():
		return false
	var origins: Array = Array(spec.get("origin_countries", []))
	var excl: Array = Array(spec.get("exclusive_countries", []))
	return (target in origins) or (target in excl)


func is_company_available_for(company_id: String, cid: String = "") -> bool:
	var target: String = cid if cid != "" else str(player)
	var spec: Dictionary = Data.COMPANIES.get(company_id, {})
	if spec.is_empty():
		return false
	var excl: Array = Array(spec.get("exclusive_countries", []))
	return excl.is_empty() or (target in excl)


func establish_company(company_id: String) -> bool:
	last_error = ""
	if not Data.COMPANIES.has(company_id) or company_id in companies:
		return false
	if not is_company_available_for(company_id, player):
		last_error = "该公司为特定国家专属史实特许公司。"
		return false
	if companies.size() >= max_companies():
		last_error = "当前最多设立%d家特许公司（可通过《股份有限法》扩充）。" % max_companies()
		return false
	var spec = Data.COMPANIES[company_id]
	var total := 0
	for region_id in buildings:
		total += buildings[region_id].get(spec.building, 0)
	if total < spec.threshold:
		last_error = "需要至少%d级%s。" % [spec.threshold, Data.BUILDINGS[spec.building].name]
		return false
	if treasury < 30000:
		last_error = "成立公司需要£30,000。"
		return false
	treasury -= 30000
	companies.append(company_id)
	company_prosperity[company_id] = 30.0
	ensure_company_holding(company_id)
	log_entry("公司成立", spec.name + "开始整合生产，相关建筑产出提高。")
	recalculate()
	return true


func ensure_company_holding(company_id: String) -> Dictionary:
	if not Data.COMPANIES.has(company_id):
		return {}
	var spec: Dictionary = Data.COMPANIES[company_id]
	var bid: String = str(spec.get("building", ""))
	var best_rid: String = capital_region()
	var best_lv: int = -1
	var total_lv: int = 0
	for rid in buildings:
		var lv: int = int(buildings[rid].get(bid, 0))
		total_lv += lv
		if lv > best_lv:
			best_lv = lv
			best_rid = str(rid)
	if not company_holdings.has(company_id) or not (company_holdings[company_id] is Dictionary):
		var init_owned: int = maxi(1, total_lv / 2)
		var init_prosp: float = float(company_prosperity.get(company_id, 35.0))
		company_holdings[company_id] = {
			"hq": best_rid,
			"owned_levels": init_owned,
			"weekly_dividend": roundf(float(init_owned) * 140.0 * (0.72 + init_prosp / 200.0)),
			"expand_progress": 22.0,
		}
	else:
		var rec: Dictionary = company_holdings[company_id]
		var cur_hq: String = str(rec.get("hq", ""))
		if cur_hq == "" or not buildings.has(cur_hq):
			rec["hq"] = best_rid
		rec["owned_levels"] = clampi(int(rec.get("owned_levels", 1)), 1, maxi(1, total_lv))
		if float(rec.get("weekly_dividend", 0.0)) <= 0.0:
			var cur_prosp: float = float(company_prosperity.get(company_id, 35.0))
			rec["weekly_dividend"] = roundf(float(rec["owned_levels"]) * 140.0 * (0.72 + cur_prosp / 200.0))
		company_holdings[company_id] = rec
	return company_holdings[company_id]


func company_acquire_level(company_id: String) -> bool:
	last_error = ""
	if not (company_id in companies) or not Data.COMPANIES.has(company_id):
		last_error = "需先正式设立该特许公司。"
		return false
	var cost: float = 12000.0
	if treasury < cost:
		last_error = "向特许公司注资扩股需要 £12,000 国库资金。"
		return false
	var hold: Dictionary = ensure_company_holding(company_id)
	var spec: Dictionary = Data.COMPANIES[company_id]
	var bid: String = str(spec.get("building", ""))
	var hq_rid: String = str(hold.get("hq", capital_region()))
	if not buildings.has(hq_rid):
		hq_rid = capital_region()
		hold["hq"] = hq_rid
	# 注资扩股也要受矿床/耕地容量约束：此前绕过上限可直接把矿场/庄园推到地质储量之外。
	var cap_err: String = _construction_capacity_error(hq_rid, bid)
	if cap_err != "":
		last_error = cap_err
		return false
	treasury -= cost
	if buildings.has(hq_rid) and Data.BUILDINGS.has(bid):
		buildings[hq_rid][bid] = int(buildings[hq_rid].get(bid, 0)) + 1
		if not private_levels.has(hq_rid):
			private_levels[hq_rid] = {}
		private_levels[hq_rid][bid] = int(private_levels[hq_rid].get(bid, 0)) + 1
	hold["owned_levels"] = int(hold.get("owned_levels", 1)) + 1
	var cur_p: float = float(company_prosperity.get(company_id, 35.0))
	var next_p: float = minf(100.0, cur_p + 8.0)
	company_prosperity[company_id] = next_p
	hold["weekly_dividend"] = roundf(float(hold["owned_levels"]) * 145.0 * (0.72 + next_p / 200.0))
	company_holdings[company_id] = hold
	topology_rev += 1
	log_entry("特许公司注资扩股", "已向%s总部（%s）注资 £12,000 扩股 1 级%s（现控股 %d 级，繁荣度升至 %.0f%%）。" % [
		str(spec.get("name", company_id)),
		str(regions_meta.get(hq_rid, {}).get("name", hq_rid)),
		str(Data.BUILDINGS.get(bid, {}).get("name", bid)),
		int(hold["owned_levels"]),
		next_p,
	])
	recalculate()
	return true


func can_found_exchange(rid: String, cid: String = "") -> Dictionary:
	return FinanceEngine.can_found_exchange(self, rid, cid)


func found_exchange(rid: String) -> bool:
	return FinanceEngine.found_exchange(self, rid)


func toggle_exchange_foreign_open(ex_id: String) -> bool:
	return FinanceEngine.toggle_exchange_foreign_open(self, ex_id)


func eligible_ipo_exchanges(cid: String = "") -> Array[Dictionary]:
	return FinanceEngine.eligible_ipo_exchanges(self, cid)


func can_ipo_company(company_id: String, ex_id: String = "") -> Dictionary:
	return FinanceEngine.can_ipo_company(self, company_id, ex_id)


func ipo_company(company_id: String, ex_id: String = "") -> bool:
	return FinanceEngine.ipo_company(self, company_id, ex_id)


func can_trade_stock(ticker: String, delta_shares: int) -> Dictionary:
	return FinanceEngine.can_trade_stock(self, ticker, delta_shares)


func buy_stock(ticker: String, shares: int) -> bool:
	return FinanceEngine.buy_stock(self, ticker, shares)


func sell_stock(ticker: String, shares: int) -> bool:
	return FinanceEngine.sell_stock(self, ticker, shares)


func disband_company(company_id: String) -> bool:
	return FinanceEngine.disband_company(self, company_id)


func player_company_net_profit(company_id: String) -> Dictionary:
	return FinanceEngine.player_company_net_profit(self, company_id)


# ── 动态地质 ────────────────────────────────────────────────
# 统一入口：基础储量 + 勘探发现 + 勘探技术加成 - 品位衰减。
func effective_deposit_cap(rid: String, dep_key: String) -> int:
	var rm: Dictionary = regions_meta.get(rid, {})
	var base_v: int = int(rm.get("resources", {}).get(dep_key, 0))
	var disc_v: int = int(resource_discoveries.get(rid, {}).get(dep_key, 0))
	var depl_v: int = int(resource_depletion.get(rid, {}).get(dep_key, 0))
	var survey: bool = "geological_survey" in completed_decisions or "prospecting" in completed_tech
	var tech_v: int = int(round(float(base_v) * 0.30)) if (survey and base_v > 0) else (2 if survey else 0)
	return maxi(0, base_v + disc_v + tech_v - depl_v)


func survey_cost() -> float:
	return 8000.0


# 玩家可见的勘探途径：花费国库与权威，在本国州域发现新矿脉或加深已知矿藏。
func prospect_region(rid: String) -> bool:
	last_error = ""
	if not regions_meta.has(rid):
		return false
	if str(owners.get(rid, "")) != player:
		last_error = "只能在本国州域组织地质勘探。"
		return false
	if treasury < survey_cost():
		last_error = "国库不足以支付勘探队开支。"
		return false
	if authority < 5.0:
		last_error = "组织勘探需要 5 点国家权威。"
		return false
	treasury -= survey_cost()
	authority -= 5.0
	var keys: Array = ["coal", "iron", "copper", "gold", "silver", "oil", "rubber", "logging", "fishing", "whaling", "lead_mine", "sulfur_mine"]
	var fresh: Array[String] = []
	for k in keys:
		if effective_deposit_cap(rid, str(k)) <= 0:
			fresh.append(str(k))
	if not resource_discoveries.has(rid):
		resource_discoveries[rid] = {}
	var pick: String
	var gain: int = 3 + (absi(rid.hash()) + week * 3) % 6
	if fresh.is_empty():
		# 已探明矿种全部存在：加深既有矿藏
		pick = str(keys[(absi(rid.hash()) + week) % keys.size()])
		gain = 2
	else:
		pick = str(fresh[(absi(rid.hash()) + week * 7) % fresh.size()])
	resource_discoveries[rid][pick] = int(resource_discoveries[rid].get(pick, 0)) + gain
	log_entry("地质勘探", "勘探队在 %s 发现新的%s可采储量 +%d。" % [str(regions_meta[rid].get("name", rid)), deposit_display_name(pick), gain])
	recalculate(false, false)
	return true


func _tick_geology() -> void:
	if week % 26 != 0:
		return
	# 满负荷开采的矿脉每半年损失一点品位；勘探技术与新发现会抵消这一趋势。
	for rid in buildings.keys():
		var bm: Dictionary = buildings.get(rid, {})
		for bid in bm.keys():
			if int(bm[bid]) <= 0:
				continue
			var dk: String = deposit_key_for_building(str(bid))
			if dk == "":
				continue
			var cap_v: int = effective_deposit_cap(str(rid), dk)
			if cap_v <= 0 or used_deposit_levels(str(rid), dk) < cap_v:
				continue
			if not resource_depletion.has(rid):
				resource_depletion[rid] = {}
			resource_depletion[rid][dk] = int(resource_depletion[rid].get(dk, 0)) + 1


# ── 州级劳动力市场与国内移民 ────────────────────────────────
func state_job_openings(rid: String) -> float:
	var jobs := 0.0
	var bm: Dictionary = buildings.get(rid, {})
	for bid in bm.keys():
		jobs += float(Data.BUILDINGS.get(str(bid), {}).get("jobs", 0)) * float(bm[bid])
	for proj in queue:
		if str(proj.get("region", "")) == rid:
			jobs += float(Data.BUILDINGS.get(str(proj.get("building", "")), {}).get("jobs", 0))
	return jobs


func _labor_pool_m(rid: String) -> float:
	var rp: Dictionary = region_pops.get(rid, {})
	if rp.has("pop_m"):
		return maxf(0.01, float(rp.pop_m))
	return maxf(0.01, float(regions_meta.get(rid, {}).get("population", 0.1)))


func _tick_labor_market() -> void:
	# 每周刷新劳动力供需；空缺越多工资越高，并成为季度国内移民的拉力。
	for rid in buildings.keys():
		if str(owners.get(rid, "")) != player:
			continue
		var jobs: float = state_job_openings(str(rid))
		var pool: float = _labor_pool_m(str(rid)) * 1_000_000.0 * 0.42
		var ratio: float = clampf(jobs / maxf(pool, 1.0), 0.0, 2.2)
		state_labor[str(rid)] = {"jobs": jobs, "pool": pool, "vacancy": clampf(ratio - 0.55, -0.55, 1.2)}
		region_labor_factor[str(rid)] = clampf(0.82 + ratio * 0.34, 0.72, 1.55)
	if week % 13 != 0:
		return
	# 季度国内移民：从劳动力过剩州流向职位空缺最高的州，全国人口严格守恒。
	var donors: Array = []
	var receivers: Array = []
	for rid in state_labor.keys():
		var v: float = float(state_labor[rid].get("vacancy", 0.0))
		if v > 0.30:
			receivers.append({"rid": rid, "v": v})
		elif v < -0.30:
			donors.append({"rid": rid, "v": -v})
	if donors.is_empty() or receivers.is_empty():
		return
	donors.sort_custom(func(a, b): return float(a.v) > float(b.v))
	receivers.sort_custom(func(a, b): return float(a.v) > float(b.v))
	var moved_total: float = 0.0
	for rec in receivers:
		var rid_r: String = str(rec.rid)
		var want: float = minf(0.06, 0.02 + float(rec.v) * 0.02)
		for don in donors:
			var rid_d: String = str(don.rid)
			var avail: float = _labor_pool_m(rid_d) * 0.03
			var take: float = minf(want, avail)
			if take <= 0.0005:
				continue
			# 同步 region_pops 与 regions_meta 两套人口口径
			if not region_pops.has(rid_d):
				region_pops[rid_d] = {"pop_m": _labor_pool_m(rid_d)}
			if not region_pops.has(rid_r):
				region_pops[rid_r] = {"pop_m": _labor_pool_m(rid_r)}
			region_pops[rid_d]["pop_m"] = maxf(0.001, float(region_pops[rid_d].get("pop_m", 0.0)) - take)
			region_pops[rid_r]["pop_m"] = float(region_pops[rid_r].get("pop_m", 0.0)) + take
			if regions_meta.has(rid_d):
				regions_meta[rid_d]["population"] = maxf(0.001, float(regions_meta[rid_d].get("population", 0.0)) - take)
			if regions_meta.has(rid_r):
				regions_meta[rid_r]["population"] = float(regions_meta[rid_r].get("population", 0.0)) + take
			moved_total += take
			want -= take
			if want <= 0.0005:
				break
	if moved_total > 0.0:
		labor_migration_log.append({"week": week, "moved_m": moved_total})
		if labor_migration_log.size() > 24:
			labor_migration_log = labor_migration_log.slice(labor_migration_log.size() - 24)
		log_entry("国内移民", "本季度约有 %.0f 人迁往工业岗位更充裕的州域。" % (moved_total * 1_000_000.0))


# ── 上议院席位 ──────────────────────────────────────────────
func upper_house_seats() -> Dictionary:
	var seats: Dictionary = {}
	var total := 0
	for gname in Data.IG_ORDER:
		var seat: int = maxi(1, int(round(float(effective_group_clout(str(gname))) * 0.55)))
		seats[gname] = seat
		total += seat
	if total <= 0:
		seats["地主"] = 1
	upper_house = seats
	return upper_house


# ── 生活水平的经济驱动通道 ──────────────────────────────────
# 事件只登记「收入 / 物价 / 医疗」三类冲击，绝不直接写 sim.sol；
# 冲击按周衰减，SoL 始终由人口内核根据实际收入与消费篮子重算。
func apply_sol_pressure(source: String, weeks: int, income_mult: float = 1.0, cost_mult: float = 1.0, health_add: float = 0.0) -> void:
	sol_pressures.append({
		"source": source, "weeks": maxi(1, weeks),
		"income_mult": income_mult, "cost_mult": cost_mult, "health_add": health_add,
	})


func apply_sol_shock(sol_delta: float, weeks: int, source: String) -> void:
	apply_sol_pressure(source, weeks, 1.0 + sol_delta * 0.055, 1.0 - sol_delta * 0.028, sol_delta * 0.018)


func sol_pressure_state() -> Dictionary:
	var im := 1.0
	var cm := 1.0
	var ha := 0.0
	for pr in sol_pressures:
		im *= float(pr.get("income_mult", 1.0))
		cm *= float(pr.get("cost_mult", 1.0))
		ha += float(pr.get("health_add", 0.0))
	return {"income_mult": clampf(im, 0.72, 1.35), "cost_mult": clampf(cm, 0.75, 1.40), "health_add": clampf(ha, -0.25, 0.25)}


func _tick_sol_pressures() -> void:
	if sol_pressures.is_empty():
		return
	var alive: Array = []
	for pr in sol_pressures:
		var w: int = int(pr.get("weeks", 0)) - 1
		if w > 0:
			pr["weeks"] = w
			alive.append(pr)
	sol_pressures = alive


# ── 季节与农时 ──────────────────────────────────────────────
func season_phase() -> float:
	return fmod(float(week) / 52.0, 1.0)


# 南半球季节反相：同一周里南北半球的农时完全不同。
func region_season_phase(rid: String = "") -> float:
	var ph: float = season_phase()
	if rid != "" and regions_meta.has(rid):
		var c: Array = regions_meta[rid].get("center", [0.0, 40.0])
		if c.size() > 1 and float(c[1]) < 0.0:
			ph = fmod(ph + 0.5, 1.0)
	return ph


func season_name(rid: String = "") -> String:
	var ph: float = region_season_phase(rid)
	if ph < 0.16 or ph >= 0.92:
		return "深冬"
	if ph < 0.34:
		return "春耕"
	if ph < 0.66:
		return "夏长"
	return "秋收"


func latitude_of(rid: String = "") -> float:
	if rid == "" or not regions_meta.has(rid):
		var cc: Array = regions_meta.get(capital_region(), {}).get("center", [0.0, 40.0])
		return float(cc[1]) if cc.size() > 1 else 40.0
	var c: Array = regions_meta[rid].get("center", [0.0, 40.0])
	return float(c[1]) if c.size() > 1 else 40.0


# 农业产出按纬度带分档：赤道全年可种（波动极小）、热带雨季双峰、
# 温带秋收峰值、寒温带生长季短、极地常年低产；南半球季节整体反相。
func agricultural_yield_factor(rid: String = "") -> float:
	var lat: float = absf(latitude_of(rid))
	var ph: float = region_season_phase(rid)
	var band: float
	if lat < 15.0:
		band = 0.045
	elif lat < 23.5:
		band = 0.085
	elif lat < 45.0:
		band = 0.20
	elif lat < 60.0:
		band = 0.26
	else:
		band = 0.17
	var wave: float
	if lat < 23.5:
		# 低纬不受寒暑支配，随两轮雨季起伏
		wave = sin(ph * TAU * 2.0) * 0.55
	else:
		wave = cos((ph - 0.72) * TAU)
		if lat >= 55.0:
			# 高纬冬季几乎绝收：把负相位进一步拉低
			wave = maxf(-1.25, wave * 1.18 - 0.16)
	var base: float = 0.82 if lat >= 60.0 else 1.0
	# 集约农牧法 tech（此前 desc 承诺但无实现）：耕地集约与轮作抬升第一产业产出。
	if "enclosure" in completed_tech:
		base *= 1.06
	return clampf(base + wave * band, 0.68, 1.26)


func deposit_key_for_building(building_id: String) -> String:
	var dkm = Data.DEPOSIT_KEY_MAP
	if dkm.has(building_id) and dkm[building_id] is String:
		return str(dkm[building_id])
	for rk in dkm:
		var v = dkm[rk]
		if v is Array and building_id in v:
			return str(rk)
	return ""


func deposit_display_name(dep_key: String) -> String:
	match dep_key:
		"coal": return "煤炭"
		"iron": return "铁矿"
		"copper": return "铜矿"
		"lead_mine": return "铅矿"
		"sulfur_mine": return "硫磺"
		"silver": return "银矿"
		"gold": return "金矿"
		"oil": return "石油"
		"rubber": return "橡胶"
		"logging": return "林场"
		"fishing": return "渔场"
		"whaling": return "捕鲸"
		_: return dep_key


func used_deposit_levels(region_id: String, dep_key: String) -> int:
	var used: int = 0
	var b_map: Dictionary = buildings.get(region_id, {})
	for bid in b_map:
		if deposit_key_for_building(str(bid)) == dep_key:
			used += int(b_map[bid])
	for proj in queue:
		if str(proj.get("kind", "build")) == "refit":
			continue
		if str(proj.get("region", "")) == region_id and deposit_key_for_building(str(proj.get("building", ""))) == dep_key:
			used += 1
	return used


func used_arable_levels(region_id: String) -> int:
	var used: int = 0
	var b_map: Dictionary = buildings.get(region_id, {})
	for bid in b_map:
		if str(bid) in Data.ARABLE_BUILDINGS:
			used += int(b_map[bid])
	for proj in queue:
		if str(proj.get("kind", "build")) == "refit":
			continue
		if str(proj.get("region", "")) == region_id and str(proj.get("building", "")) in Data.ARABLE_BUILDINGS:
			used += 1
	return used


func set_monetary_standard(std_id: String) -> bool:
	last_error = ""
	if not Data.MONETARY_STANDARDS.has(std_id):
		last_error = "无效的货币本位制。"
		return false
	if monetary_standard == std_id:
		return true
	var spec: Dictionary = Data.MONETARY_STANDARDS[std_id]
	var req_tech: String = str(spec.get("tech", ""))
	if req_tech != "" and not (req_tech in completed_tech):
		last_error = "需先解锁科技《%s》方可推行%s。" % [str(Data.TECHS.get(req_tech, {}).get("name", req_tech)), str(spec.get("name", std_id))]
		return false
	if authority < 25.0:
		last_error = "改革货币本位制需至少 25 点可用权威。"
		return false
	if std_id == "gold_standard" and gold_reserve < maxf(1200.0, reserve_target * 0.25):
		last_error = "黄金储备严重不足（需达到准备目标的25%以上），贸然挂钩古典金本位将立刻发生挤兑！"
		return false
	authority -= 25.0
	monetary_standard = std_id
	recalculate()
	log_entry("币制改革", "全国推行%s：%s" % [str(spec.get("name", std_id)), str(spec.get("desc", ""))])
	return true


func set_monetary_stance(stance_id: int) -> bool:
	last_error = ""
	var clamped: int = clampi(stance_id, -2, 2)
	if monetary_stance == clamped:
		return true
	if authority < 5.0:
		last_error = "调整货币发行立场至少需 5 点权威。"
		return false
	authority -= 5.0
	monetary_stance = clamped
	recalculate()
	var sp: Dictionary = monetary_stance_spec(clamped)
	log_entry("央行调控", "央行将货币发行立场切换为【%s】。" % str(sp.get("name", clamped)))
	return true


func buy_forex(code: String, amount: float = 25000.0) -> bool:
	last_error = ""
	var ok: bool = ForexEngine.buy_forex(self, code, amount)
	if ok:
		recalculate(false, false)
	return ok


func sell_forex(code: String, amount: float = 25000.0) -> bool:
	last_error = ""
	var ok: bool = ForexEngine.sell_forex(self, code, amount)
	if ok:
		recalculate(false, false)
	return ok


func redeem_forex_gold(code: String, amount: float = 25000.0) -> bool:
	last_error = ""
	var ok: bool = ForexEngine.redeem_forex_gold(self, code, amount)
	if ok:
		recalculate()
	return ok


func create_currency_zone(zone_name: String = "") -> bool:
	last_error = ""
	var ok: bool = ForexEngine.create_currency_zone(self, zone_name)
	if ok:
		recalculate()
	return ok


func invite_currency_zone(target_cid: String) -> bool:
	last_error = ""
	var ok: bool = ForexEngine.invite_currency_zone(self, target_cid)
	if ok:
		recalculate()
	return ok


func join_currency_zone(zid: String) -> bool:
	last_error = ""
	var ok: bool = ForexEngine.join_currency_zone(self, zid)
	if ok:
		recalculate()
	return ok


func leave_currency_zone() -> bool:
	last_error = ""
	var ok: bool = ForexEngine.leave_currency_zone(self)
	if ok:
		recalculate()
	return ok


func country_zone_id(cid: String = "") -> String:
	return ForexEngine.country_zone_id(self, player if cid == "" else cid)


func country_currency_code(cid: String = "") -> String:
	return ForexEngine.country_currency_code(self, player if cid == "" else cid)


func player_currency_zone() -> Dictionary:
	return ForexEngine.player_zone(self)


func total_forex_value() -> float:
	return ForexEngine.total_forex_value(self)


func shares_currency_with(cid: String) -> bool:
	return ForexEngine.shares_currency(self, player, cid)


func start_research(tech: String) -> bool:
	last_error = ""
	if not Data.TECHS.has(tech) or research != "" or tech in completed_tech:
		return false
	if not tech_prereqs_met(tech):
		last_error = "前置科技尚未完成研究。"
		return false
	research = tech
	research_queue.erase(tech)
	research_progress = minf(float(tech_spread_progress.get(tech, 0.0)), tech_effective_cost(tech) * 0.99)
	tech_spread_progress.erase(tech)
	return true


func switch_research(tech: String) -> bool:
	last_error = ""
	if not Data.TECHS.has(tech) or tech in completed_tech:
		return false
	if not tech_prereqs_met(tech):
		last_error = "前置科技尚未完成研究。"
		return false
	if research == tech:
		research_queue.erase(tech)
		return true
	if research != "":
		tech_spread_progress[research] = maxf(float(tech_spread_progress.get(research, 0.0)), research_progress)
	research = tech
	research_queue.erase(tech)
	research_progress = minf(float(tech_spread_progress.get(tech, 0.0)), tech_effective_cost(tech) * 0.99)
	tech_spread_progress.erase(tech)
	return true


func _collect_missing_chain(tech_id: String, visited: Dictionary, visiting: Dictionary, out: Array[String]) -> void:
	if tech_id == "" or not Data.TECHS.has(tech_id) or tech_id in completed_tech:
		return
	if visited.has(tech_id) or visiting.has(tech_id):
		return
	visiting[tech_id] = true
	for rq in tech_prereqs(tech_id):
		_collect_missing_chain(str(rq), visited, visiting, out)
	visiting.erase(tech_id)
	visited[tech_id] = true
	out.append(tech_id)


func tech_missing_chain(tech_id: String) -> Array[String]:
	var out: Array[String] = []
	var visited: Dictionary = {}
	var visiting: Dictionary = {}
	_collect_missing_chain(tech_id, visited, visiting, out)
	return out


func click_research(tech_id: String) -> bool:
	last_error = ""
	if tech_id == "" or not Data.TECHS.has(tech_id):
		return false
	if tech_id in completed_tech:
		last_error = "该科技已完成研发。"
		return false
	var chain: Array[String] = tech_missing_chain(tech_id)
	if chain.is_empty():
		return false
	var target_active: String = chain[0]
	if research != target_active:
		if research != "":
			tech_spread_progress[research] = maxf(float(tech_spread_progress.get(research, 0.0)), research_progress)
		research = target_active
		research_progress = minf(float(tech_spread_progress.get(target_active, 0.0)), tech_effective_cost(target_active) * 0.99)
		tech_spread_progress.erase(target_active)
	research_queue.clear()
	for i in range(1, chain.size()):
		research_queue.append(chain[i])
	return true


func enqueue_research(tech_id: String) -> bool:
	last_error = ""
	if tech_id == "" or not Data.TECHS.has(tech_id):
		return false
	if tech_id in completed_tech:
		last_error = "该科技已完成研发。"
		return false
	var chain: Array[String] = tech_missing_chain(tech_id)
	if chain.is_empty():
		return false
	if research == "":
		var first_t: String = chain[0]
		research = first_t
		research_queue.erase(first_t)
		research_progress = minf(float(tech_spread_progress.get(first_t, 0.0)), tech_effective_cost(first_t) * 0.99)
		tech_spread_progress.erase(first_t)
		for i in range(1, chain.size()):
			var qt: String = chain[i]
			if qt != research and not (qt in research_queue):
				research_queue.append(qt)
		return true
	if tech_id == research:
		return true
	for qt in chain:
		if qt != research and not (qt in research_queue):
			research_queue.append(qt)
	return true


func remove_from_research_queue(tech_id: String) -> bool:
	last_error = ""
	if not (tech_id in research_queue):
		return false
	# Also remove any queued downstream dependents that require tech_id
	var to_drop: Dictionary = {tech_id: true}
	var grew := true
	while grew:
		grew = false
		for qv in research_queue:
			var qs := str(qv)
			if to_drop.has(qs):
				continue
			for rq in tech_prereqs(qs):
				if to_drop.has(str(rq)):
					to_drop[qs] = true
					grew = true
					break
	var kept: Array = []
	for qv in research_queue:
		var qs := str(qv)
		if not to_drop.has(qs):
			kept.append(qs)
	research_queue = kept
	return true


func clear_research_queue() -> void:
	research_queue.clear()


func law_movement_bonus(law: String) -> float:
	return PoliticsEngine.law_movement_bonus(self, law)


func law_support(law: String) -> float:
	return PoliticsEngine.law_support(self, law)


func law_enactment_chances(law: String) -> Dictionary:
	return PoliticsEngine.law_enactment_chances(self, law)


func start_law(law: String) -> bool:
	return PoliticsEngine.start_law(self, law)


func cancel_law() -> bool:
	return PoliticsEngine.cancel_law(self)


func negotiate_law(amendment: String) -> bool:
	return PoliticsEngine.negotiate_law(self, amendment)


func press_colonial_claim(rid: String) -> bool:
	return DiplomacyEngine.press_colonial_claim(self, rid)


func hold_colonial_congress() -> bool:
	return DiplomacyEngine.colonial_congress(self)


func conciliate_minorities(rid: String) -> bool:
	return NationalitiesEngine.conciliate(self, rid)


func primary_cultures(cid: String = "") -> Array[String]:
	return NationalitiesEngine.primary_cultures(self, cid)


func primary_cultures_text(cid: String = "") -> String:
	return NationalitiesEngine.primary_cultures_text(self, cid)


func state_religion(cid: String = "") -> String:
	return NationalitiesEngine.state_religion(self, cid)


func state_religion_text(cid: String = "") -> String:
	return NationalitiesEngine.state_religion_text(self, cid)


func region_homelands(rid: String) -> Array[String]:
	return NationalitiesEngine.region_homelands(self, rid)


func region_homelands_text(rid: String, max_items: int = 3) -> String:
	return NationalitiesEngine.region_homelands_text(self, rid, max_items)


func is_homeland_of(rid: String, culture_id: String) -> bool:
	return NationalitiesEngine.is_homeland_of(self, rid, culture_id)


func culture_acceptance_score(culture_id: String, cid: String = "", rid: String = "") -> int:
	return NationalitiesEngine.culture_acceptance_score(self, culture_id, cid, rid)


func religion_acceptance_score(religion_id: String, cid: String = "") -> int:
	return NationalitiesEngine.religion_acceptance_score(self, religion_id, cid)


func national_culture_religion_breakdown(cid: String = "") -> Dictionary:
	return NationalitiesEngine.national_culture_religion_breakdown(self, cid)


func world_country_statistics(sort_by: String = "gdp", include_subjects: bool = true, sort_desc: bool = true) -> Dictionary:
	return DiplomacyEngine.world_country_statistics(self, sort_by, include_subjects, sort_desc)


func treaty_workbench_articles() -> Array:
	return DiplomacyEngine.treaty_workbench_articles()


func evaluate_treaty_draft(target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary:
	return DiplomacyEngine.evaluate_treaty_draft(self, target_cid, clauses, options)


func ratify_treaty_draft(target_cid: String, clauses: Array, options: Dictionary = {}) -> Dictionary:
	return DiplomacyEngine.ratify_treaty_draft(self, target_cid, clauses, options)


func movement_support(movement: String) -> float:
	return PoliticsEngine.movement_support(self, movement)


func diplomacy(country: String) -> bool:
	return DiplomacyEngine.toggle_diplomatic_mission(self, country, "improve")


func damage_relations(country: String) -> bool:
	return DiplomacyEngine.toggle_diplomatic_mission(self, country, "damage")


func expel_diplomats(country: String) -> bool:
	return DiplomacyEngine.expel_diplomats(self, country)


func toggle_rival(country: String) -> bool:
	return DiplomacyEngine.toggle_rival(self, country)


func set_play_wargoal(wargoal_id: String) -> bool:
	last_error = ""
	if not Data.WARGOALS.has(wargoal_id):
		last_error = "无效的战争目标。"
		return false
	if not conflict.state.is_empty():
		last_error = "外交博弈已确立首要诉求，开局后不可更换首要战争目标，仅可追加次要目标。"
		return false
	play_wargoal = wargoal_id
	return true


func wargoal_requires_met(wargoal_id: String, target: String, region: String = "") -> Dictionary:
	if not Data.WARGOALS.has(wargoal_id):
		return {"met": false, "reason": "无效的战争目标。"}
	if target == "" or not countries.has(target):
		return {"met": true, "reason": ""}
	var req: String = str(Data.WARGOALS[wargoal_id].get("requires", ""))
	match req:
		"slavery_prohibited":
			var own_banned: bool = ("abolition" in passed_laws) or (not ("slave_trade" in passed_laws or "legacy_slavery" in passed_laws))
			if not own_banned:
				return {"met": false, "reason": "我国自身尚未废除奴隶制，无法要求他国废除奴隶制。"}
			var t_laws: Array = Array(countries.get(target, {}).get("laws", []))
			var target_has_slavery: bool = ("slave_trade" in t_laws) or ("legacy_slavery" in t_laws)
			if not target_has_slavery:
				return {"met": false, "reason": "%s已经废除或未实行奴隶制，无需再次要求废奴。" % country_name(target)}
		"target_has_subject":
			if subject_ids(target).is_empty():
				return {"met": false, "reason": "%s当前没有任何下辖附庸国可供要求。" % country_name(target)}
		"has_claim":
			var check_rid: String = region
			if check_rid == "" and not conflict.state.is_empty():
				check_rid = str(conflict.state.get("goal_region", ""))
			if check_rid == "":
				return {"met": false, "reason": "收复法理声索州必须指定目标州域。"}
			var clms: Array = Array(regions_meta.get(check_rid, {}).get("claims", []))
			if not (player in clms):
				return {"met": false, "reason": "我国对%s没有历史或法理声索权。" % str(regions_meta.get(check_rid, {}).get("name", check_rid))}
			if str(owners.get(check_rid, "")) != target:
				return {"met": false, "reason": "%s当前不属于%s，无法要求其归还。" % [str(regions_meta.get(check_rid, {}).get("name", check_rid)), country_name(target)]}
		"is_subject":
			if suzerain_id(player) != target:
				return {"met": false, "reason": "我国并非%s的附庸属国，无法向其发起提升自治博弈。" % country_name(target)}
		"target_is_subject":
			if suzerain_id(target) != player:
				return {"met": false, "reason": "%s并非我国管辖的附属国，无法对其发起削减自治。" % country_name(target)}
	if wargoal_id == "take_treaty_port":
		var tp_rid: String = region
		if tp_rid == "" and not conflict.state.is_empty():
			tp_rid = str(conflict.state.get("goal_region", ""))
		if tp_rid != "" and regions_meta.has(tp_rid):
			if not bool(regions_meta[tp_rid].get("coastal", false)):
				return {"met": false, "reason": "开辟条约港必须选择对方的沿海州。"}
			if not bool(regions_meta[tp_rid].get("is_treaty_port", false)) and has_treaty_port_in_state(tp_rid):
				return {"met": false, "reason": "该地区已设立条约港，每个地区只能拥有一个条约港。"}
	# 专属特殊目标合理性校验
	if wargoal_id == "cut_down_to_size":
		var has_conquest := false
		for r_k in owners:
			if str(owners[r_k]) == target:
				var orig_c: String = str(initial_owners.get(r_k, ""))
				if orig_c != "" and orig_c != target and orig_c != player:
					has_conquest = true
					break
		if not has_conquest and subject_ids(target).is_empty():
			return {"met": false, "reason": "%s近十年未进行对外领土扩张，无法要求其割吐占领地。" % country_name(target)}
	elif wargoal_id == "liberate_country":
		var has_lib := false
		for r_k in owners:
			if str(owners[r_k]) == target:
				var orig_c: String = str(initial_owners.get(r_k, ""))
				if orig_c != "" and orig_c != target and orig_c != player and countries.has(orig_c):
					has_lib = true
					break
		if not has_lib:
			return {"met": false, "reason": "%s领内不存在被其兼并吞没的失陷主权国家。" % country_name(target)}
	elif wargoal_id == "annex_country":
		if target == player:
			return {"met": false, "reason": "不能吞并自身。"}
		if is_decentralized(target):
			return {"met": false, "reason": "%s属于松散部落，请直接进行殖民开拓而非国家兼并。" % country_name(target)}
	return {"met": true, "reason": ""}


func _wargoal_infamy(wargoal_id: String, target_region: String = "") -> float:
	var base_inf: float = float(Data.WARGOALS.get(wargoal_id, {}).get("infamy", 10.0))
	if target_region != "" and regions_meta.has(target_region):
		var reg_pop: float = float(regions_meta.get(target_region, {}).get("population", 0.0)) * 1000000.0
		if reg_pop <= 0.0 and region_pops.has(target_region):
			reg_pop = float(region_pops[target_region].get("pop_m", 0.4)) * 1000000.0
		var avg_pop: float = 400000.0
		var mult: float = clampf(sqrt(maxf(reg_pop, 50000.0) / avg_pop), 0.70, 2.0)
		return base_inf * mult
	return base_inf


func play_wargoal_label(g: Dictionary) -> String:
	var wid: String = str(g.get("type", "conquer"))
	var nm: String = str(Data.WARGOALS.get(wid, {}).get("name", wid))
	var rid: String = str(g.get("region", ""))
	if rid != "" and wid in ["conquer", "return_state", "take_treaty_port"]:
		return "%s · %s" % [nm, str(regions_meta.get(rid, {}).get("name", rid))]
	return nm


func calc_play_maneuvers(cid: String = "") -> float:
	var c: String = cid if cid != "" else player
	var rk: Dictionary = country_rank_info(c)
	var tier_id: String = str(rk.get("tier", "minor"))
	var base_m: float = 50.0
	match tier_id:
		"great": base_m = 100.0
		"major": base_m = 75.0
		"minor", "unrecognized": base_m = 50.0
		_: base_m = 35.0
	if c == player and ("general_staff" in completed_tech):
		base_m += 25.0
	return base_m


# 找出目标国仍拥有、且尚未列入本场博弈的一个州，供"追加割地"按钮使用。
func next_conquer_candidate() -> String:
	var target: String = str(conflict.state.get("target", ""))
	if target == "":
		return ""
	var listed: Dictionary = {}
	for g in play_wargoals:
		listed[str(g.get("region", ""))] = true
	for rid_v in owners:
		var rid: String = str(rid_v)
		if str(owners.get(rid, "")) == target and not listed.has(rid) and regions_meta.has(rid):
			return rid
	return ""


# 维多利亚3式：博弈谈判期与战争期间都可以追加战争目标，受博弈点数（Maneuvers）与恶名制约。
func add_play_wargoal(wargoal_id: String, region: String = "") -> bool:
	last_error = ""
	if not Data.WARGOALS.has(wargoal_id):
		last_error = "无效的战争目标。"
		return false
	if conflict.state.is_empty():
		last_error = "请先发起外交博弈，再追加战争目标。"
		return false
	if bool(conflict.state.get("goal_enforced", false)):
		last_error = "战争目标已执行，不能再追加诉求。"
		return false
	if str(conflict.state.get("phase", "")) not in ["negotiation", "war"]:
		last_error = "停战谈判阶段不能再追加战争目标。"
		return false
	if str(conflict.state.get("escalation_phase", "")) == "countdown":
		last_error = "博弈已进入终局倒计时（Countdown），交战准备已锁定，无法再追加战争目标。"
		return false
	if play_wargoals.size() >= MAX_PLAY_WARGOALS:
		last_error = "一场博弈最多容纳 %d 个战争目标。" % MAX_PLAY_WARGOALS
		return false
	var m_cost: float = float(Data.WARGOALS[wargoal_id].get("maneuvers", 15))
	var cur_m: float = float(conflict.state.get("maneuvers", 100.0))
	if conflict.state.has("maneuvers") and cur_m < m_cost:
		last_error = "博弈点数（Maneuvers）不足：追加%s需 %.0f 点，当前剩余 %.0f 点。" % [Data.WARGOALS[wargoal_id].get("name", wargoal_id), m_cost, cur_m]
		return false
	# 旧存档可能只有 conflict.state 而没有目标清单：先补回首要目标，保证列表结构完整。
	if play_wargoals.is_empty():
		play_wargoals.append({"type": play_wargoal, "region": str(conflict.state.get("goal_region", "")), "primary": true})
	var target: String = str(conflict.state.get("target", ""))
	var req_chk: Dictionary = wargoal_requires_met(wargoal_id, target, region)
	if not bool(req_chk.get("met", true)):
		last_error = str(req_chk.get("reason", "未满足战争目标前置条件。"))
		return false
	var rid: String = region
	if wargoal_id in ["conquer", "return_state", "take_treaty_port"]:
		if rid == "":
			rid = next_conquer_candidate()
		if rid == "" or not owners.has(rid) or str(owners.get(rid, "")) != target:
			last_error = "割地或条约港诉求必须指向目标国当前仍拥有的州。"
			return false
		for g in play_wargoals:
			if str(g.get("type", "")) == wargoal_id and str(g.get("region", "")) == rid:
				last_error = "该州已列入本次博弈的该项战争目标。"
				return false
		# 同一州不允许并挂多种领土诉求（conquer/return_state/treaty_port 叠加会
		# 在和约执行时对同一地区重复处理）。
		for g in play_wargoals:
			if str(g.get("type", "")) in ["conquer", "return_state", "take_treaty_port"] and str(g.get("region", "")) == rid:
				last_error = "该州已列入本次博弈的另一项领土诉求。"
				return false
	else:
		rid = ""
		for g in play_wargoals:
			if str(g.get("type", "")) == wargoal_id:
				last_error = "该战争目标已在清单中。"
				return false
	play_wargoals.append({"type": wargoal_id, "region": rid, "primary": false})
	if conflict.state.has("maneuvers"):
		conflict.state["maneuvers"] = maxf(0.0, cur_m - m_cost)
	var inf_add: float = _wargoal_infamy(wargoal_id, rid) * 0.45
	infamy = minf(120.0, infamy + inf_add)
	_on_infamy_gain(inf_add, rid, target)
	var phase_lbl: String = "谈判期" if str(conflict.state.get("phase", "")) == "negotiation" else "战争期间"
	log_entry("外交博弈", "%s追加战争目标「%s」，消耗博弈点数%.0f，恶名+%.1f。" % [phase_lbl, play_wargoal_label(play_wargoals[play_wargoals.size() - 1]), m_cost, inf_add])
	return true


func remove_play_wargoal(index: int) -> bool:
	last_error = ""
	if conflict.state.is_empty():
		last_error = "当前没有进行中的外交博弈。"
		return false
	if bool(conflict.state.get("goal_enforced", false)):
		last_error = "已执行的战争目标不能撤销。"
		return false
	if index <= 0 or index >= play_wargoals.size():
		last_error = "首要战争目标不可撤销，且索引必须有效。"
		return false
	var g: Dictionary = play_wargoals[index]
	var wid: String = str(g.get("type", ""))
	var refund_m: float = float(Data.WARGOALS.get(wid, {}).get("maneuvers", 15)) * 0.6
	play_wargoals.remove_at(index)
	if conflict.state.has("maneuvers"):
		conflict.state["maneuvers"] = minf(200.0, float(conflict.state.get("maneuvers", 100.0)) + refund_m)
	infamy = maxf(0.0, infamy - _wargoal_infamy(wid) * 0.30)
	log_entry("外交博弈", "撤回附加战争目标「%s」，返还博弈点数%.0f，恶名略有回落。" % [play_wargoal_label(g), refund_m])
	return true


# 把目标清单落成实际效果（割地 / 附庸 / 赔款 / 开放市场 / 外交承认 / 废奴 / 吞并等）。
# 首要割地目标由 conflict.enforce_goal 负责，skip_primary_conquer 防止重复转让。
func apply_play_wargoals(target: String, skip_primary_conquer: bool = true, only_primary: bool = false) -> Array:
	var parts: Array = []
	for g_v in play_wargoals:
		var g: Dictionary = g_v
		if only_primary and not bool(g.get("primary", false)):
			continue
		var wid: String = str(g.get("type", "conquer"))
		var rid: String = str(g.get("region", ""))
		if wid in ["conquer", "return_state", "take_treaty_port"]:
			if bool(g.get("primary", false)) and skip_primary_conquer and wid == "conquer":
				continue
			var reg_to_assign: String = rid
			if reg_to_assign == "":
				reg_to_assign = str(conflict.state.get("goal_region", ""))
			if wid == "take_treaty_port":
				if not DiplomacyEngine.apply_wargoal_outcome(self, target, wid, reg_to_assign):
					last_error = "无法割让条约港。"
					continue
				var tp_label: String = str(regions_meta.get(reg_to_assign, {}).get("name", reg_to_assign))
				for sp_v in region_splits.values():
					var sp_d: Dictionary = sp_v
					if str(sp_d.get("parent", "")) == reg_to_assign and str(sp_d.get("mode", "")) == "treaty_port" and str(sp_d.get("owner", "")) == player:
						tp_label = str(sp_d.get("label", tp_label))
				parts.append("割让通商口岸%s" % tp_label)
			elif reg_to_assign != "" and str(owners.get(reg_to_assign, "")) == target:
				_assign_region_owner(reg_to_assign, player)
				parts.append("割让%s" % str(regions_meta.get(reg_to_assign, {}).get("name", reg_to_assign)))
		else:
			DiplomacyEngine.apply_wargoal_outcome(self, target, wid, rid)
			parts.append(str(Data.WARGOALS.get(wid, {}).get("name", wid)))
	return parts


# 和约草案只包含当前战况获准的目标；旧存档的单一诉求也须经过同样筛选。
func build_play_treaty() -> Dictionary:
	var t: Dictionary = conflict.build_treaty()
	if t.is_empty():
		return t
	var requested: Array = play_wargoals
	if requested.is_empty():
		requested = [{"type": play_wargoal, "region": str(t.get("goal_region", "")), "primary": true}]
	var approved: Array = []
	for g_v in requested:
		var g: Dictionary = g_v
		var wid: String = str(g.get("type", "conquer"))
		if wid in ["conquer", "return_state"]:
			if bool(t.get("cede_goal", false)):
				approved.append(g.duplicate(true))
		elif wid == "take_treaty_port":
			if bool(t.get("cede_goal", false)) and not bool(conflict.state.get("goal_enforced", false)):
				approved.append(g.duplicate(true))
		elif bool(t.get("winning", false)) and not bool(conflict.state.get("goal_enforced", false)):
			approved.append(g.duplicate(true))
	t["wargoals"] = approved
	# 赔款预览与签约实际执行一致：若目标已有生效中的赔款流（前次战争 wargoal 落实），
	# 签约会跳过新赔款——预览同样按"延续执行"展示财政基数金额，而非凭空的 war_score×60。
	var rep_target: String = str(t.get("target", ""))
	if float(t.get("reparations", 0.0)) > 0.0 and rep_target != "" and war_reparations.has(rep_target):
		t["reparations_continues"] = true
		t["reparations"] = float(war_reparations[rep_target].get("amount", 0.0))
	# ui_v2 原生条约弹窗只渲染 summary：与画布弹窗共用同一份条款行，杜绝盲签。
	var sum_lines: Array[String] = []
	if not approved.is_empty():
		for ag_v in approved:
			sum_lines.append("· 战争目标：%s" % play_wargoal_label(ag_v))
	elif bool(t.get("cede_goal", false)):
		var gr: String = str(t.get("goal_region", ""))
		sum_lines.append("· 割让领土：%s 并入我国版图" % str(regions_meta.get(gr, {}).get("name", gr)))
	else:
		sum_lines.append("· 领土：维持现有边界不变")
	var rep_v: float = float(t.get("reparations", 0.0))
	if rep_v > 0.0:
		var rep_note: String = "延续执行中（不重复计）" if bool(t.get("reparations_continues", false)) else "对方每周支付，持续260周"
		sum_lines.append("· 战争赔款：%s £%.0f/周" % [rep_note, rep_v])
	var ind_v: float = float(t.get("indemnity", 0.0))
	if ind_v > 0.0:
		sum_lines.append("· 我方赔款：一次性支付 £%.0f" % ind_v)
	sum_lines.append("· 停战协定：双方停战 %d 周" % int(t.get("truce_weeks", 26)))
	t["summary"] = "\n".join(sum_lines)
	return t


func start_play(target: String, goal_region: String, wargoal_id: String = "") -> bool:
	last_error = ""
	# 博弈进行中再点别国州域：若对手相同，直接当作"追加一个割地战争目标"，
	# 而不是冷冰冰地拒绝——这是维多利亚3式外交博弈的核心体验。
	if not conflict.state.is_empty() and str(conflict.state.get("target", "")) == target:
		return add_play_wargoal("conquer", goal_region)
	if is_country_extinct(target):
		last_error = "%s政权已消亡，无法对其发起外交博弈。" % country_name(target)
		return false
	if is_decentralized(target):
		last_error = "%s属于松散部落（未建制政体），请通过【外交→殖民开拓】推进而非外交博弈。" % country_name(target)
		return false
	if int(truces.get(target, 0)) > 0:
		last_error = "与%s尚处于停战协定期间（剩余 %d 周）。" % [country_name(target), int(truces[target])]
		return false
	if influence < 30:
		last_error = "发起外交博弈需要30影响力。"
		return false
	if wargoal_id != "" and Data.WARGOALS.has(wargoal_id):
		play_wargoal = wargoal_id
	var start_req: Dictionary = wargoal_requires_met(play_wargoal, target, goal_region)
	if not bool(start_req.get("met", true)):
		last_error = str(start_req.get("reason", "未满足首要战争目标前置条件。"))
		return false
	if not conflict.start_play(player, target, goal_region, owners, countries, relations, regions_meta):
		last_error = conflict.last_error
		return false
	influence -= 30
	conflict.state["maneuvers"] = calc_play_maneuvers(player)
	play_allies = []
	play_def_allies = []
	# 首要战争目标（争端州 + 预设诉求）；之后可在博弈/战争期间追加或撤销附加目标。
	play_wargoals = [{"type": play_wargoal, "region": goal_region, "primary": true}]
	# M4 宗主介入：若目标为附庸国，宗主国自动加入防守阵营（并从我方盟友中移除）
	var suz: String = suzerain_id(target)
	if suz != "" and suz != player and countries.has(suz) and not is_country_extinct(suz):
		play_def_allies.append(suz)
		log_entry("宗主介入", "由于%s是%s的附属领，%s作为宗主国毅然介入博弈站在防守方一边！" % [country_name(target), country_name(suz), country_name(suz)])
	# 目标国的防御协定 / 军事同盟 / 独立保障国评估介入
	for def_p in DiplomacyEngine._pact_partners(self, target, ["defensive_pact", "alliance", "guarantee_independence"]):
		var dp: String = str(def_p)
		if dp == player or dp == target or (dp in play_def_allies) or is_country_extinct(dp):
			continue
		if not (dp in alliances) and DiplomacyEngine.ai_relation(self, dp, player) < 25 and play_def_allies.size() < 3:
			play_def_allies.append(dp)
	# V1 恶名遏制机制：恶名达到 50+ 恶名昭彰时已有区域/强国主动介入协防；达到 75+ Pariah 触发多国围剿
	var inf_lvl: int = int(infamy_tier().get("tier", 0))
	if inf_lvl >= 2:
		var intervene_cap: int = 2 if inf_lvl >= 3 else 1
		var intervened := 0
		var tgt_cont: String = str(countries.get(target, {}).get("continent", ""))
		for g_cid in countries:
			if intervened >= intervene_cap or play_def_allies.size() >= 3:
				break
			var gs: String = str(g_cid)
			if gs == player or gs == target or (gs in play_def_allies) or (gs in alliances) or is_country_extinct(gs) or is_decentralized(gs):
				continue
			var g_tier: String = str(country_rank_info(gs).get("tier", ""))
			var g_cont: String = str(countries[gs].get("continent", ""))
			var rel_p: int = int(relations.get(gs, 0))
			if (g_tier == "great" and rel_p < (15 if inf_lvl >= 3 else -5)) or (inf_lvl >= 2 and g_tier in ["great", "major"] and g_cont == tgt_cont and rel_p < -10):
				play_def_allies.append(gs)
				intervened += 1
				var tier_lbl: String = "国际公敌 (Pariah)" if inf_lvl >= 3 else "恶名昭彰"
				log_entry("国际遏制介入", "因我国恶名已达「%s」（%.0f），%s宣布介入防守方协防以遏制过度扩张！" % [tier_lbl, infamy, country_name(gs)])
	for a_cid in alliances:
		var as_id := str(a_cid)
		if as_id != target and not (as_id in play_def_allies) and play_allies.size() < 2 and not (as_id in play_allies) and not is_country_extinct(as_id):
			play_allies.append(as_id)
	var inf_add: float = _wargoal_infamy(play_wargoal, goal_region) * 0.45
	infamy = minf(120.0, infamy + inf_add)
	_on_infamy_gain(inf_add, goal_region, target)
	log_entry("外交博弈", "%s（战争目标：%s · 博弈点数：%.0f · 恶名+%.1f）" % [conflict.state.last_message, play_wargoal_label(play_wargoals[0]), float(conflict.state.get("maneuvers", 100.0)), inf_add])
	return true


func sway_play_ally(ally_cid: String) -> bool:
	return DiplomacyEngine.sway_play_ally(self, ally_cid)


func intimidate_play() -> Dictionary:
	return DiplomacyEngine.intimidate_play(self)


func annex_subject(sub_cid: String) -> bool:
	return DiplomacyEngine.annex_subject(self, sub_cid)


func mobilize() -> bool:
	return conflict.mobilize()


func set_stance(stance: String) -> bool:
	return conflict.set_stance(stance)


func set_blockade(enabled: bool) -> bool:
	return conflict.set_blockade(enabled)


func concede() -> Dictionary:
	var prev_target: String = str(conflict.state.get("target", ""))
	var result = conflict.concede(owners)
	if result.get("resolved", false):
		world_state_rev += 1
		prestige_bonus += float(result.prestige)
		if prev_target != "":
			truces[prev_target] = maxi(int(truces.get(prev_target, 0)), 26)
		pending_treaty = {}
		battles = []
		naval_battles = []
		play_allies = []
		play_def_allies = []
		play_wargoals = []
		recalculate()
		log_entry("外交博弈", result.message)
	return result


# 维多利亚3式：谈判期主动妥协退让（Back Down），避免爆发战争。
func back_down() -> Dictionary:
	last_error = ""
	if conflict.state.is_empty():
		last_error = "当前没有进行中的外交博弈。"
		return {"success": false, "message": last_error}
	if str(conflict.state.get("phase", "")) != "negotiation":
		last_error = "只能在开战前的外交谈判阶段主动退让（Back Down）。"
		return {"success": false, "message": last_error}
	var target: String = str(conflict.state.get("target", ""))
	var goal_reg: String = str(conflict.state.get("goal_region", ""))
	var rname: String = str(regions_meta.get(goal_reg, {}).get("name", goal_reg))
	truces[target] = 52
	prestige_bonus -= 10.0
	recalculate()
	var msg: String = "我国选择在外交博弈中妥协退让（Back Down），撤回对%s的要求以避免全面战争爆发。威望-10，双方签署为期一年的停战协定。" % rname
	conflict.reset()
	play_allies = []
	play_def_allies = []
	play_wargoals = []
	pending_treaty = {}
	log_entry("外交退让", msg)
	return {"success": true, "message": msg}


# 对手在外交重压下主动让步（Give In / Back Down），只兑现我方首要战争目标
func target_back_down() -> Dictionary:
	if conflict.state.is_empty() or str(conflict.state.get("phase", "")) != "negotiation":
		return {"success": false, "message": "无法执行对手退让。"}
	var target: String = str(conflict.state.get("target", ""))
	var executed: Array = apply_play_wargoals(target, false, true)
	prestige_bonus += 10.0
	if countries.has(target):
		countries[target]["prestige"] = maxf(0.0, float(countries[target].get("prestige", 10.0)) - 10.0)
	truces[target] = 52
	recalculate()
	var msg: String = "%s在我国强大的外交压力下权衡利弊，决定主动退让（Back Down）并兑现我方首要诉求「%s」，成功避免了战争！" % [country_name(target), "、".join(executed)]
	conflict.reset()
	play_allies = []
	play_def_allies = []
	play_wargoals = []
	pending_treaty = {}
	log_entry("对手退让", msg)
	return {"success": true, "message": msg}


func set_army_mobilization_option(army_id: String, option_id: String, enabled: bool) -> bool:
	return MilitaryEngine.set_army_mobilization_option(self, army_id, option_id, enabled)


func enforce_goal() -> Dictionary:
	if not conflict.can_enforce():
		return {"success": false, "message": "战争目标尚未满足执行条件，或已经执行。", "prestige": 0}
	var t: Dictionary = build_play_treaty()
	var primary_type: String = play_wargoal
	for g_v in play_wargoals:
		if bool(g_v.get("primary", false)):
			primary_type = str(g_v.get("type", "conquer"))
			break
	if primary_type not in ["conquer", "return_state"]:
		if not bool(t.get("winning", false)):
			return {"success": false, "message": "当前战况尚不足以兑现首要战争目标。", "prestige": 0}
		# 非全州割地诉求（含单省条约港）通过受验证的和约结算，不调用直接转让整个目标州的接口。
		return sign_war_treaty()
	if not bool(t.get("cede_goal", false)):
		return {"success": false, "message": "当前战况尚不足以要求割地。", "prestige": 0}
	var target: String = str(conflict.state.get("target", ""))
	var goal_rid: String = str(conflict.state.get("goal_region", ""))
	var result = conflict.enforce_goal(owners)
	if result.get("success", false):
		world_state_rev += 1
		# 目标已实际转让（白色和平 stale-goal 分支不会转让）才落实附加诉求，
		# 否则"白色和平"日志下会静默割走其它州。
		var goal_transferred: bool = goal_rid != "" and str(owners.get(goal_rid, "")) == player
		var territory_changed := false
		if goal_transferred:
			_assign_region_owner(goal_rid, player)
			territory_changed = true
		prestige_bonus += float(result.get("prestige", 0))
		# 只兑现执行前获准的附加目标，避免绕过和约战况筛选。
		var applied: Array = []
		if goal_transferred:
			for g_v in t.get("wargoals", []):
				var g: Dictionary = g_v
				var wid: String = str(g.get("type", "conquer"))
				var rid: String = str(g.get("region", ""))
				if wid in ["conquer", "return_state", "take_treaty_port"]:
					if wid == "take_treaty_port":
						var port_rid: String = rid if rid != "" else goal_rid
						var port_ok := false
						if port_rid != "" and str(owners.get(port_rid, "")) == target:
							port_ok = DiplomacyEngine.apply_wargoal_outcome(self, target, wid, port_rid, true)
						elif target != "" and not (target in treaty_ports):
							port_ok = DiplomacyEngine.apply_wargoal_outcome(self, target, wid, goal_rid, true)
						if port_ok:
							territory_changed = true
							applied.append("割让通商口岸%s" % str(regions_meta.get(port_rid, {}).get("name", port_rid)))
					elif not bool(g.get("primary", false)) and rid != "" and str(owners.get(rid, "")) == target:
						_assign_region_owner(rid, player)
						territory_changed = true
						applied.append("割让%s" % str(regions_meta.get(rid, {}).get("name", rid)))
				else:
					if wid == "annex_country":
						for owner_rid in owners:
							if str(owners[owner_rid]) == target:
								territory_changed = true
								break
					DiplomacyEngine.apply_wargoal_outcome(self, target, wid, rid, true)
					applied.append(str(Data.WARGOALS.get(wid, {}).get("name", wid)))
			if not applied.is_empty():
				result["message"] = str(result.get("message", "")) + " 同时落实：" + "、".join(applied) + "。"
		if territory_changed:
			PopEngine.step_pops(self, false)
		pending_treaty = {}
		play_allies = []
		if conflict.state.is_empty():
			battles = []
			naval_battles = []
			play_def_allies = []
			play_wargoals = []
			if target != "":
				truces[target] = maxi(int(truces.get(target, 0)), 26)
		log_entry("战争目标", str(result.get("message", "")))
		recalculate()
		_cached_clout_key = ""
		_recompute_group_clouts()
	return result


func _merge_region_metadata_only(keep_rid: String, abs_rid: String) -> void:
	TerritoryEngine._merge_region_metadata_only(self, keep_rid, abs_rid)


func _absorb_region_runtime(keep_rid: String, abs_rid: String) -> void:
	TerritoryEngine._absorb_region_runtime(self, keep_rid, abs_rid)


func consolidate_split_states() -> int:
	return TerritoryEngine.consolidate_split_states(self)


func _assign_region_owner(region_id: String, new_owner: String, defer_consolidate: bool = false) -> void:
	TerritoryEngine._assign_region_owner(self, region_id, new_owner, defer_consolidate)


func borders_country(other_cid: String) -> bool:
	return TerritoryEngine.borders_country(self, other_cid)


func transfer_region(region_id: String, new_owner: String) -> bool:
	return TerritoryEngine.transfer_region(self, region_id, new_owner)


func transfer_regions(region_ids: Array, new_owner: String) -> int:
	return TerritoryEngine.transfer_regions(self, region_ids, new_owner)


func has_treaty_port_in_state(rid: String) -> bool:
	return TerritoryEngine.has_treaty_port_in_state(self, rid)


func set_strait_policy(strait_id: String, policy_id: String) -> bool:
	return TerritoryEngine.set_strait_policy(self, strait_id, policy_id)


func set_strait_routing_mode(mode_id: String) -> bool:
	return TerritoryEngine.set_strait_routing_mode(self, mode_id)


func get_strait_detail(strait_id: String) -> Dictionary:
	return TerritoryEngine.get_strait_detail(self, strait_id)


func create_treaty_port(parent_rid: String, new_owner: String, custom_port_name: String = "", preferred_prov_idx: int = -1, defer_population: bool = false) -> String:
	return TerritoryEngine.create_treaty_port(self, parent_rid, new_owner, custom_port_name, preferred_prov_idx, defer_population)


func split_region(region_id: String, new_owner: String, split_label: String = "", axis: String = "ns", ratio: float = 0.5) -> String:
	return TerritoryEngine.split_region(self, region_id, new_owner, split_label, axis, ratio)


func make_peace() -> Dictionary:
	var target: String = str(conflict.state.get("target", ""))
	var result = conflict.peace()
	if result.get("success", false):
		if target != "":
			truces[target] = 26
		battles = []
		naval_battles = []
		play_allies = []
		play_def_allies = []
		play_wargoals = []
		pending_treaty = {}
		MilitaryEngine.evacuate_stranded_armies(self)
		log_entry("和平", result.message)
	return result


func sign_war_treaty() -> Dictionary:
	if conflict.state.is_empty():
		return {"success": false, "message": "没有可以签订和约的冲突。"}
	var phase: String = str(conflict.state.get("phase", ""))
	var can_peace: bool = bool(conflict.state.get("goal_enforced", false)) or (phase == "war" and int(conflict.state.get("week", 0)) >= conflict.WHITE_PEACE_WEEK)
	if phase != "settlement" and not conflict.can_enforce() and not can_peace:
		return {"success": false, "message": "当前冲突尚未满足签订和约的条件。"}
	# pending_treaty 仅是预览，签约时必须重新计算当前获准条款。
	var t: Dictionary = build_play_treaty()
	var target: String = str(t.get("target", ""))
	var parts: Array = []
	var territory_changed := false
	var goals: Array = t.get("wargoals", [])
	for g_v in goals:
		var g_check: Dictionary = g_v
		if str(g_check.get("type", "")) != "take_treaty_port":
			continue
		var port_check: String = str(g_check.get("region", ""))
		if port_check == "":
			port_check = str(conflict.state.get("goal_region", ""))
		if port_check == "" or str(owners.get(port_check, "")) != target or (has_treaty_port_in_state(port_check) and not bool(regions_meta.get(port_check, {}).get("is_treaty_port", false))):
			return {"success": false, "message": "条约港目标州已不存在、不再属于缔约方或已有条约港。"}
	for g_v in goals:
		var g: Dictionary = g_v
		var wid: String = str(g.get("type", "conquer"))
		var rid: String = str(g.get("region", ""))
		if wid in ["conquer", "return_state", "take_treaty_port"]:
			if wid == "take_treaty_port":
				var port_rid: String = rid if rid != "" else str(conflict.state.get("goal_region", ""))
				if port_rid != "" and str(owners.get(port_rid, "")) == target:
					territory_changed = true
				if not DiplomacyEngine.apply_wargoal_outcome(self, target, wid, port_rid, true):
					return {"success": false, "message": str(last_error)}
				var tp_nm: String = str(regions_meta.get(port_rid, {}).get("name", port_rid))
				for sp_v2 in region_splits.values():
					var sp_d2: Dictionary = sp_v2
					if str(sp_d2.get("parent", "")) == port_rid and str(sp_d2.get("mode", "")) == "treaty_port" and str(sp_d2.get("owner", "")) == player:
						tp_nm = str(sp_d2.get("label", tp_nm))
				parts.append("割让通商口岸%s" % tp_nm)
			elif rid != "" and str(owners.get(rid, "")) == target:
				_assign_region_owner(rid, player, true)
				territory_changed = true
				parts.append("割让%s" % str(regions_meta.get(rid, {}).get("name", rid)))
		else:
			if wid == "annex_country":
				for owner_rid in owners:
					if str(owners[owner_rid]) == target:
						territory_changed = true
						break
			DiplomacyEngine.apply_wargoal_outcome(self, target, wid, rid, true)
			parts.append(str(Data.WARGOALS.get(wid, {}).get("name", wid)))
	if territory_changed:
		consolidate_split_states()
		PopEngine.step_pops(self, false)
	var rep: float = float(t.get("reparations", 0.0))
	if rep > 0.0 and target != "":
		if war_reparations.has(target):
			# 该目标的赔款已在前次执行/和约中生效：签约不得重启或膨胀赔付（防刷赔款），
			# 但条款文案需说明赔款仍在继续执行，而不是被静默吞掉。
			var cur_rep: Dictionary = war_reparations[target]
			parts.append("赔款延续执行中（£%.0f/周×剩余%d周，不重复计）" % [float(cur_rep.get("amount", 0.0)), int(cur_rep.get("weeks", 0))])
		else:
			war_reparations[target] = {"weeks": 260, "amount": rep}
			parts.append("赔款£%.0f/周×260周" % rep)
	var ind: float = float(t.get("indemnity", 0.0))
	if ind > 0.0:
		treasury -= ind
		parts.append("我方赔款£%.0f" % ind)
	var truce_w: int = int(t.get("truce_weeks", 26))
	if target != "":
		truces[target] = truce_w
	parts.append("停战%d周" % truce_w)
	log_entry("签订和约", "%s：%s。" % [str(t.get("title", "和约")), "、".join(parts)])
	pending_treaty = {}
	conflict.reset()
	battles = []
	naval_battles = []
	play_allies = []
	play_def_allies = []
	play_wargoals = []
	MilitaryEngine.evacuate_stranded_armies(self)
	world_state_rev += 1
	recalculate()
	return {"success": true, "message": "已签订%s（战分%.0f）。" % [str(t.get("title", "和约")), float(t.get("war_score", 0.0))]}


func expand_army() -> bool:
	last_error = ""
	if treasury < 20000:
		last_error = "扩充陆军需要£20,000。"
		return false
	if manpower_pool < MilitaryEngine.recruitment_manpower_cost("army"):
		last_error = "可征募兵源不足，无法动员新的陆军旅。"
		return false
	if recruitment.size() >= 40:
		last_error = "征募与造船队列已达上限（40 项）。"
		return false
	treasury -= 20000
	# 现实节奏：征募、训练与装备需要时间，4 周后才成军（超期退还拨款）。
	recruitment.append({"kind": "army", "weeks_left": 4, "delays": 0, "cost": 20000.0})
	log_entry("征兵动员", "已拨款 £20,000 征募 4 个旅，预计 4 周后完成编成。")
	recalculate()
	return true


func expand_navy() -> bool:
	last_error = ""
	if "steam_navy" not in completed_tech:
		last_error = "扩充舰队需要蒸汽舰队科技。"
		return false
	if treasury < 30000:
		last_error = "扩充舰队需要£30,000。"
		return false
	if recruitment.size() >= 40:
		last_error = "征募与造船队列已达上限（40 项）。"
		return false
	treasury -= 30000
	# 舰船建造周期更长：6 周后交付入列。
	recruitment.append({"kind": "navy", "weeks_left": 6, "cost": 30000.0})
	log_entry("造舰拨款", "已拨款 £30,000 订造 4 艘主力舰，预计 6 周后交付入列。")
	recalculate()
	return true


func _shift_approval(group_name: String, delta: int) -> void:
	if group_approval.has(group_name):
		group_approval[group_name] = clampi(int(group_approval[group_name]) + delta, -10, 10)


func shift_relation(cid: String, delta: int) -> void:
	if cid == "" or not relations.has(cid):
		return
	relations[cid] = clampi(int(relations[cid]) + delta, -100, 100)


func shift_group_approval(group_name: String, delta: int) -> void:
	PoliticsEngine.shift_approval(self, group_name, delta)


func add_population_m(delta_m: float) -> void:
	PopEngine.grant_population(self, delta_m)


func grant_investment_right(cid: String, weeks: int = 260) -> bool:
	if cid == "" or not countries.has(cid):
		return false
	if not (cid in investment_rights) or investment_right_terms.has(cid):
		if not (cid in investment_rights):
			investment_rights.append(cid)
		investment_right_terms[cid] = maxi(int(investment_right_terms.get(cid, 0)), weeks)
	log_entry("开放投资权", "已授予%s在境内特定行业的投资权。" % country_name(cid))
	return true


func request_investment_right(cid: String) -> bool:
	if cid == "" or not countries.has(cid):
		return false
	# 关系越好越容易谈成；AI 保留一定拒绝概率（真随机：原先 posmod(week*13+hash)
	# 是确定性掷骰，同一周内反复点击结果恒定）。
	var rel: int = int(relations.get(cid, 0))
	var roll: int = int(randf() * 100.0)
	var threshold: int = clampi(35 + rel, 10, 92)
	if roll < threshold:
		if not (cid in investment_rights) or investment_right_terms.has(cid):
			if not (cid in investment_rights):
				investment_rights.append(cid)
			investment_right_terms[cid] = maxi(int(investment_right_terms.get(cid, 0)), 260)
		log_entry("取得海外投资权", "已获得%s境内一处矿脉与铁路的投资权。" % country_name(cid))
		return true
	log_entry("投资请求被拒", "%s婉拒了我方的投资安排。" % country_name(cid))
	return false


func credit_quality() -> float:
	# 违约记忆：每次主权违约永久压低信用评级一档，防止违约核销后立刻满血满信用。
	return clampf(1.0 - float(bond_debt) / maxf(1.0, float(credit_limit)) - 0.08 * float(default_history), 0.0, 1.0)


func _tick_credit_standing() -> void:
	if credit_quality() >= 0.85 and treasury > 0.0:
		credit_top_weeks += 1
	else:
		credit_top_weeks = 0
	for cid in investment_right_terms.keys():
		var rem: int = int(investment_right_terms[cid]) - 1
		if rem <= 0:
			investment_right_terms.erase(cid)
			investment_rights.erase(cid)
		else:
			investment_right_terms[cid] = rem
	if legitimacy_boost != 0.0:
		legitimacy_boost *= 0.92
		if absf(legitimacy_boost) < 0.05:
			legitimacy_boost = 0.0


func choose_event(option: int) -> bool:
	if active_event.is_empty():
		return false
	var has_c: bool = str(active_event.get("c", "")) != ""
	var valid_opts: Array = [0, 1, 2] if has_c else [0, 1]
	if option not in valid_opts:
		return false
	var eid: String = str(active_event.get("id", ""))
	var ev: Dictionary = CommonEvents.get_by_id(eid)
	if ev.is_empty():
		# 未知或旧版事件：安全议决关闭，不施加任何数值影响，避免卡住游戏。
		log_entry(str(active_event.get("title", "事件")), "此事已议决，未有额外举措。")
		active_event = {}
		recalculate()
		return true
	ev = ev.duplicate(true)
	for ctx_key in ["partner_cid", "state_id", "region_id", "law_id", "ig_name", "opp_ig_name", "party_id"]:
		if active_event.has(ctx_key):
			ev[ctx_key] = str(active_event.get(ctx_key, ""))
	CommonEvents.apply(self, ev, option)
	event_cooldowns[eid] = week + int(ev.get("cooldown", 39))
	var chosen_key: String = "a" if option == 0 else ("b" if option == 1 else "c")
	log_entry(str(active_event.get("title", "")), str(active_event.get(chosen_key, "")))
	active_event = {}
	recalculate()
	return true


func building_count(building_id: String) -> int:
	var total := 0
	for region in buildings.values():
		total += int(region.get(building_id, 0))
	return total


func effective_group_clout(group_name: String) -> int:
	var key := "%d|%s|%d|%d|%d|%d|%d|%d" % [week, player, completed_tech.size(), passed_laws.size(), queue.size(), agitators.get("active", []).size(), agitators.get("leaders", {}).size(), str(ig_stance).hash()]
	if key != _cached_clout_key or _cached_clouts.is_empty():
		_recompute_group_clouts()
		_cached_clout_key = key
	return int(_cached_clouts.get(group_name, 0))


func _recompute_group_clouts() -> void:
	PoliticsEngine.recompute_group_clouts(self)


func industry_levels() -> int:
	var count := 0
	for region in buildings.values():
		for key in region:
			if Data.BUILDINGS.get(key, {}).get("group", "") == "工业":
				count += region[key]
	return count


func snapshot() -> Dictionary:
	return SaveCodec.snapshot(self)


func save_game(path: String = "user://campaign.json", skip_validation: bool = false) -> bool:
	return SaveCodec.save_game(self, path, skip_validation)


func save_game_async(path: String = "user://autosave.json", skip_validation: bool = true) -> bool:
	return SaveCodec.save_game_async(self, path, skip_validation)


func load_game(path: String = "user://campaign.json") -> bool:
	var ok := SaveCodec.load_game(self, path)
	if ok:
		pending_migration_notices = []
		conflict.set_display_names(countries, regions_meta)
	return ok


func valid_save(saved) -> bool:
	return SaveCodec.valid_save(self, saved)


# ==============================================================================
# World Market, Commerce Charters, Blocs & Historical Chronicles API
# ==============================================================================

func set_subvention(good: String, mode: int) -> bool:
	last_error = ""
	if not Data.GOODS.has(good) or mode not in [-1, 0, 1]:
		last_error = "无效的商品或补贴模式。"
		return false
	subventions[good] = mode
	recalculate()
	return true


func sign_treaty(target_cid: String, kind: String) -> bool:
	return DiplomacyEngine.sign_treaty(self, target_cid, kind)


func grant_company_charter(company_id: String, charter_type: String) -> bool:
	last_error = ""
	if str(company_charters.get(company_id, "")) == charter_type:
		last_error = "该公司已持有此特许状。"
		return false

	if not (company_id in companies) or not Data.COMPANY_CHARTERS.has(charter_type):
		last_error = "需先设立该公司并选择有效宪章类型。"
		return false
	if authority < 10.0:
		last_error = "颁授商业特许状需要10权威。"
		return false
	authority -= 10.0
	company_charters[company_id] = charter_type
	var c_name: String = str(Data.COMPANIES.get(company_id, {}).get("name", company_id))
	var ch_name: String = str(Data.COMPANY_CHARTERS[charter_type].name)
	log_entry("颁授商业宪章", "%s获颁《%s》，繁荣增速与专属加成生效。" % [c_name, ch_name])
	recalculate()
	return true


func active_prestige_goods() -> Array:
	var out: Array = []
	for c_id in companies:
		var spec: Dictionary = Data.COMPANIES.get(c_id, {})
		if spec.is_empty():
			continue
		var prosp: float = float(company_prosperity.get(c_id, 0.0))
		if prosp >= 65.0 or str(company_charters.get(c_id, "")) == "monopoly":
			out.append({
				"company": c_id,
				"good": str(spec.get("prestige_good", "")),
				"name": str(spec.get("bonus_name", spec.name)),
				"prosperity": prosp,
			})
	return out


func create_power_bloc(identity: String, bloc_name: String = "") -> bool:
	return DiplomacyEngine.create_power_bloc(self, identity, bloc_name)


func set_bloc_principle(principle_id: String) -> bool:
	return DiplomacyEngine.set_bloc_principle(self, principle_id)


func build_leverage(target_cid: String) -> bool:
	return DiplomacyEngine.build_leverage(self, target_cid)


func invite_to_bloc(target_cid: String) -> bool:
	return DiplomacyEngine.invite_to_bloc(self, target_cid)


func foreign_invest(target_cid: String, region_id: String, building_id: String) -> bool:
	return DiplomacyEngine.foreign_invest(self, target_cid, region_id, building_id)


func change_subject_autonomy(sub_cid: String, delta: int) -> bool:
	return DiplomacyEngine.change_subject_autonomy(self, sub_cid, delta)


func available_agitators() -> Array:
	return PoliticsEngine.available_agitators(self)


func invite_agitator(ag_id: String) -> bool:
	return PoliticsEngine.invite_agitator(self, ag_id)


func exile_agitator(ag_id: String) -> bool:
	return PoliticsEngine.exile_agitator(self, ag_id)


func grant_agitator_leadership(ag_id: String) -> bool:
	return PoliticsEngine.grant_agitator_leadership(self, ag_id)


func bolster_or_suppress_ig(group_name: String, mode: int) -> bool:
	return PoliticsEngine.bolster_or_suppress_ig(self, group_name, mode)


func is_colonizable_owner(cid: String) -> bool:
	return DiplomacyEngine.is_colonizable_owner(self, cid)


func colonizable_regions() -> Array:
	return DiplomacyEngine.colonizable_regions(self)


func colonizable_regions_needing_interest() -> Array:
	return DiplomacyEngine.colonizable_regions_needing_interest(self)


func colonial_growth_pool() -> Dictionary:
	return DiplomacyEngine.colonial_growth_pool(self)


func start_colonization(region_id: String) -> bool:
	return DiplomacyEngine.start_colonization(self, region_id)


func abandon_colony(region_id: String) -> bool:
	return DiplomacyEngine.abandon_colony(self, region_id)


func native_interests(cid: String = "") -> Dictionary:
	var target: String = cid if cid != "" else player
	var cur_rev: int = topology_rev * 1000003 + world_state_rev
	if cur_rev != _native_interests_cache_rev:
		_native_interests_cache_rev = cur_rev
		_native_interests_cache.clear()
	if _native_interests_cache.has(target):
		return _native_interests_cache[target]
	var out: Dictionary = {}
	for rid_v in owners:
		var own: String = str(owners[rid_v])
		if own != target and str(countries.get(own, {}).get("subject_of", "")) != target:
			continue
		var rmeta: Dictionary = regions_meta.get(rid_v, {})
		if rmeta.is_empty():
			continue
		out[Data.strategic_region_for(rmeta)] = true
	_native_interests_cache[target] = out
	return out


func max_declared_interests() -> int:
	var rk: Dictionary = country_rank_info()
	var tier: String = str(rk.get("tier", "minor"))
	var base: int = 4 if tier == "great" else (2 if tier == "major" else 1)
	var naval_bonus: int = mini(4, int(float(navy) / 15.0))
	var tech_bonus: int = (1 if "international_relations" in completed_tech else 0) + (1 if "colonization" in completed_tech else 0)
	var bloc_bonus: int = 1 if (power_bloc is Dictionary and not power_bloc.is_empty()) else 0
	return base + naval_bonus + tech_bonus + bloc_bonus


func interest_status(sr_id: String, cid: String = "") -> String:
	var target: String = cid if cid != "" else player
	if native_interests(target).has(sr_id):
		return "native"
	if target == player and declared_interests.has(sr_id):
		return "active" if int(declared_interests[sr_id]) <= 0 else "activating"
	return "none"


func has_active_interest(sr_id: String, cid: String = "") -> bool:
	var st: String = interest_status(sr_id, cid)
	return st == "native" or st == "active"


func declare_interest(sr_id: String, immediate: bool = false) -> bool:
	last_error = ""
	if not Data.STRATEGIC_REGIONS.has(sr_id):
		last_error = "未知的战略利益区。"
		return false
	if native_interests().has(sr_id):
		last_error = "该战略区已有本国领土或属国，享有固有利益（不占名额）。"
		return false
	if declared_interests.has(sr_id):
		last_error = "已在该战略区宣告国家利益。"
		return false
	if declared_interests.size() >= max_declared_interests():
		last_error = "外交战略利益名额已满 (%d/%d)，请提升海军/科技或先撤回其它区域。" % [declared_interests.size(), max_declared_interests()]
		return false
	declared_interests[sr_id] = 0 if immediate else 4
	if immediate:
		for crid_v in colony_states.keys():
			if Data.strategic_region_for(regions_meta.get(str(crid_v), {})) == sr_id:
				colony_states[crid_v]["paused_interest"] = false
	world_state_rev += 1
	var sr_nm: String = Data.strategic_region_name(sr_id)
	log_entry("宣告战略利益", "已向【%s】宣告国家战略利益%s。" % [sr_nm, "（立即生效）" if immediate else "（约 4 周激活）"])
	return true


func remove_interest(sr_id: String) -> bool:
	last_error = ""
	if not declared_interests.has(sr_id):
		last_error = "未在该战略区宣告额外利益。"
		return false
	declared_interests.erase(sr_id)
	for crid_v in colony_states.keys():
		if Data.strategic_region_for(regions_meta.get(str(crid_v), {})) == sr_id and not has_active_interest(sr_id):
			colony_states[crid_v]["paused_interest"] = true
	world_state_rev += 1
	log_entry("撤回战略利益", "已从【%s】撤回战略利益宣告，当地未完成殖民据点将暂时停滞。" % Data.strategic_region_name(sr_id))
	return true


func is_decentralized(cid: String = "") -> bool:
	var key := cid if cid != "" else player
	return bool(countries.get(key, {}).get("decentralized", false))


func is_recognized(cid: String = "") -> bool:
	var key := cid if cid != "" else player
	if key == player and recognized_override:
		return true
	return bool(countries.get(key, {}).get("recognized", false))


func has_law(law_id: String) -> bool:
	return law_id in passed_laws


func active_law_in_group(group_id: String) -> String:
	for lid in passed_laws:
		if Data.law_group_id(str(lid)) == group_id:
			return str(lid)
	return ""


func active_colonial_law() -> String:
	var cid_law := active_law_in_group("colonization")
	return cid_law if cid_law in ["frontier_colonization", "colonization", "colonial_exploitation"] else ""


func building_tax_sector(building_id: String) -> String:
	var sec: String = Data.building_sector(building_id)
	return sec if Data.TAX_SECTORS.has(sec) else "civic"


func sector_base_tax(sector: String) -> float:
	var base: float = float(Data.TAX_SECTORS.get(sector, {}).get("base", 0.12))
	if "investment" in passed_laws:
		base -= 0.05
	elif "traditionalism" in passed_laws:
		base += 0.04
	if "agrarianism" in passed_laws and sector == "agriculture":
		base -= 0.04
	return clampf(base, 0.02, 0.40)


func region_sector_tax(region_id: String, sector: String) -> float:
	var rate: float = sector_base_tax(sector)
	for dec in region_decrees.get(region_id, []):
		var dspec: Dictionary = Data.DECREES.get(str(dec), {})
		if str(dspec.get("tax_sector", "")) == sector:
			rate -= float(dspec.get("tax_cut", 0.0))
	return clampf(rate, 0.0, 0.45)


func region_household_tax_mod(region_id: String) -> float:
	var mod: float = 0.0
	for dec in region_decrees.get(region_id, []):
		var dspec: Dictionary = Data.DECREES.get(str(dec), {})
		if str(dspec.get("tax_sector", "")) == "household":
			mod -= float(dspec.get("tax_cut", 0.0))
	return mod


func decree_weekly_cost() -> float:
	var total: float = 0.0
	for rid in region_decrees:
		for dec in region_decrees[rid]:
			total += float(Data.DECREES.get(str(dec), {}).get("weekly_cost", 0.0))
	return total


func reform_law_count() -> int:
	var cnt := 0
	for lid in passed_laws:
		if int(Data.LAWS.get(str(lid), {}).get("tier", 0)) >= 2:
			cnt += 1
	return cnt


func enact_law_immediate(law_id: String) -> void:
	if not Data.LAWS.has(law_id):
		return
	var grp := Data.law_group_id(law_id)
	var kept: Array = []
	for lid in passed_laws:
		if Data.law_group_id(str(lid)) != grp and str(lid) != law_id:
			kept.append(lid)
	kept.append(law_id)
	passed_laws = kept
	topology_rev += 1
	if grp == "governance":
		var old_cname: String = country_name()
		if countries.has(player):
			countries[player]["laws"] = passed_laws.duplicate()
			countries[player]["government"] = str(Data.LAWS[law_id].get("name", ""))
		DiplomacyEngine.sync_dynamic_country_names(self)
		var new_cname: String = country_name()
		if week > 0 and new_cname != "" and new_cname != old_cname:
			log_entry("国号更迭", "随着《%s》颁行天下，我国国号正式变更为「%s」！" % [str(Data.LAWS[law_id].get("name", law_id)), new_cname])
	PoliticsEngine.sync_heir_state(self, false)
	PoliticsEngine.refresh_parties(self)


func country_rank_info(cid: String = "") -> Dictionary:
	return DiplomacyEngine.country_rank_info(self, cid)


func enact_decision(decision_id: String) -> bool:
	return DiplomacyEngine.enact_decision(self, decision_id)


func journal_entry_status(je_id: String) -> Dictionary:
	return DiplomacyEngine.journal_entry_status(self, je_id)


# ── AI 国家简账：让赔款、岁贡有真实的付款方 ──────────────

# 统一的国家财政标尺。各国 gdp 由人口内核写入（单位 M），与玩家同标尺；
# ×95 折算为周财政能力，下限压到 60 以免把小国全部抹平成同一个数。
# 赔款 = 该值，岁贡 = 该值 ×0.4（即原来的 gdp×38），AI 周税收 = 该值 ×1.15。
func country_fiscal_base(cid: String) -> float:
	var g_fb: float = maxf(0.02, float(countries.get(cid, {}).get("gdp", 1.0)))
	return clampf(g_fb * 95.0, 1.0, 18000.0)


func is_country_extinct(cid: String) -> bool:
	if cid == "" or cid == player:
		return false
	if not countries.has(cid):
		return true
	if bool(countries[cid].get("extinct", false)):
		return true
	var s_rid: String = str(_country_sample_region.get(cid, ""))
	if s_rid != "" and str(owners.get(s_rid, "")) == cid:
		return false
	if _alive_owners_rev != world_state_rev or _alive_owners_size != owners.size():
		_country_sample_region = {}
		for rid_k in owners:
			var o: String = str(owners[rid_k])
			if o != "" and not _country_sample_region.has(o):
				_country_sample_region[o] = str(rid_k)
		_alive_owners_rev = world_state_rev
		_alive_owners_size = owners.size()
		return not _country_sample_region.has(cid)
	if s_rid != "":
		for rid_f in owners:
			if str(owners[rid_f]) == cid:
				_country_sample_region[cid] = str(rid_f)
				return false
		_country_sample_region.erase(cid)
	return true


func infamy_tier(val: float = -1.0) -> Dictionary:
	var v: float = infamy if val < 0.0 else val
	if v >= 75.0:
		return {"tier": 3, "id": "pariah", "name": "国际公敌 (Pariah)", "treaty_cost_mult": 2.0, "ld_weekly": 0.35, "rel_penalty": -4}
	if v >= 50.0:
		return {"tier": 2, "id": "notorious", "name": "恶名昭彰", "treaty_cost_mult": 1.55, "ld_weekly": 0.18, "rel_penalty": -2}
	if v >= 25.0:
		return {"tier": 1, "id": "infamous", "name": "声名狼藉", "treaty_cost_mult": 1.25, "ld_weekly": 0.08, "rel_penalty": -1}
	return {"tier": 0, "id": "reputable", "name": "声誉良好", "treaty_cost_mult": 1.0, "ld_weekly": 0.0, "rel_penalty": 0}


func _on_infamy_gain(amount: float, region_id: String = "", target_cid: String = "") -> void:
	if amount <= 0.1:
		return
	var cont: String = str(countries.get(target_cid, {}).get("continent", ""))
	if cont == "" and region_id != "":
		cont = str(regions_meta.get(region_id, {}).get("continent", ""))
	var regional_drop: int = clampi(int(round(amount * 0.35)), 1, 12)
	var global_drop: int = clampi(int(round(amount * 0.12)), 0, 5)
	for cid in countries.keys():
		var cs: String = str(cid)
		if cs == player or cs == target_cid or is_country_extinct(cs) or is_decentralized(cs):
			continue
		if suzerain_id(cs) == player or (cs in alliances):
			continue
		var c_cont: String = str(countries[cs].get("continent", ""))
		var drop: int = 0
		if cont != "" and c_cont == cont:
			drop = regional_drop
		elif str(country_rank_info(cs).get("tier", "")) == "great" and global_drop > 0:
			drop = global_drop
		if drop > 0 and relations.has(cs):
			relations[cs] = maxi(-100, int(relations.get(cs, 0)) - drop)


func ai_ledger(cid: String) -> Dictionary:
	if not ai_ledgers.has(cid):
		if not countries.has(cid) or cid == player or is_country_extinct(cid):
			return {}
		if ai_ledgers.size() >= AI_LEDGER_CAP:
			return {}
		var fiscal0: float = country_fiscal_base(cid)
		ai_ledgers[cid] = {"treasury": fiscal0 * 4.0, "debt": 0.0}
	var led: Dictionary = ai_ledgers[cid]
	if not led.has("treasury"):
		led["treasury"] = country_fiscal_base(cid) * 4.0
	if not led.has("debt"):
		led["debt"] = 0.0
	return led


func ai_pay(cid: String, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var led: Dictionary = ai_ledger(cid)
	if led.is_empty():
		return 0.0
	var avail: float = clampf(float(led.get("treasury", 0.0)) if is_finite(float(led.get("treasury", 0.0))) else 0.0, 0.0, 1e11)
	var paid: float = minf(amount, avail)
	led["treasury"] = clampf(avail - paid, 0.0, 1e11)
	if paid < amount - 0.01:
		var prev_d: float = float(led.get("debt", 0.0))
		led["debt"] = clampf((prev_d if is_finite(prev_d) else 0.0) + (amount - paid), 0.0, 1e11)
	return paid


func _tick_ai_ledgers() -> void:
	# 只结算与我国有财政往来的国家，避免每帧遍历全部 150 国。
	var active: Dictionary = {}
	for c_r in war_reparations.keys():
		active[str(c_r)] = true
	for c_s in subject_ids():
		active[str(c_s)] = true
	for c_t in trade_pacts:
		active[str(c_t)] = true
	var fi_claims: Dictionary = econ_ledger.get("fi_claim_by_cid", {})
	for c_fi in fi_claims.keys():
		active[str(c_fi)] = true
	for rid_fi in foreign_investments:
		var hc_fi: String = str(owners.get(rid_fi, ""))
		if hc_fi != "" and hc_fi != player:
			active[hc_fi] = true
	if not conflict.state.is_empty():
		active[str(conflict.state.get("target", ""))] = true
	for c_a in active.keys():
		var cid_a: String = str(c_a)
		if cid_a == "" or cid_a == player or not countries.has(cid_a):
			continue
		var led: Dictionary = ai_ledger(cid_a)
		var tax_a: float = country_fiscal_base(cid_a) * 1.15
		var mil_a: float = float(countries[cid_a].get("army", 0)) * 8.0 + float(countries[cid_a].get("navy", 0)) * 12.0
		var led_t0: float = float(led.get("treasury", 0.0))
		led["treasury"] = clampf((led_t0 if is_finite(led_t0) else 0.0) + tax_a - mil_a, 0.0, 1e11)
		# AI 短债自然折旧：该债务是死账（无人持有、无追偿、不产生利息），
		# 每周缓核 2% 防止破产 AI 的债务无限膨胀成无意义的巨数。
		var debt_a: float = float(led.get("debt", 0.0))
		if not is_finite(debt_a):
			led["debt"] = 0.0
		elif debt_a > 0.0:
			led["debt"] = clampf(debt_a - maxf(1.0, debt_a * 0.02), 0.0, 1e11)


func _tick_ai_trade() -> void:
	# 逐国国际收支：把每条路线的出口/进口分别记入对方账本，并按净额划转金银。
	# 玩家侧贸易资产由 ForexEngine 统一结算，不在此重复铸造金属准备。
	for p in trade_partners:
		var cid_t: String = str(p.get("cid", ""))
		if cid_t == "" or cid_t == player or not countries.has(cid_t):
			continue
		var led: Dictionary = ai_ledger(cid_t)
		# 贸易量计数按周重置：原先无限累积成无意义的终身总量（存档膨胀）。
		if int(led.get("trade_week", -1)) != week:
			led["exports_to"] = 0.0
			led["imports_from"] = 0.0
			led["trade_week"] = week
		var is_exp: bool = str(p.get("dir", "export")) == "export"
		var has_split: bool = p.has("exports_to") or p.has("imports_from") or p.has("net_balance")
		var val_t: float = absf(float(p.get("net_balance", 0.0))) if has_split else maxf(0.0, float(p.get("value", 0.0)))
		var exp_t: float = float(p.get("exports_to", val_t if is_exp else 0.0))
		var imp_t: float = float(p.get("imports_from", 0.0 if is_exp else val_t))
		if not has_split:
			exp_t = val_t if is_exp else 0.0
			imp_t = 0.0 if is_exp else val_t
		led["exports_to"] = float(led.get("exports_to", 0.0)) + exp_t
		led["imports_from"] = float(led.get("imports_from", 0.0)) + imp_t
		var net_t: float = exp_t - imp_t
		var specie_cap_t: float = clampf(country_fiscal_base(cid_t) * 0.45, 5.0, 800.0)
		var specie_t: float = clampf(net_t * 0.08, -specie_cap_t, specie_cap_t)
		led["specie_net"] = float(led.get("specie_net", 0.0)) + specie_t
		led["treasury"] = maxf(0.0, float(led.get("treasury", 0.0)) - specie_t)


# 把 AI 对我国的战略意图抽象为「态度」，而不是把关系值、军力、杠杆等精确数字摊给玩家。
# tier: 0 敌对 / 1 警惕 / 2 中立 / 3 友好 / 4 亲善 / 5 恭顺
func ai_attitude(cid: String) -> Dictionary:
	if not countries.has(cid) or cid == player:
		return {"label": "本国", "tier": 2, "hint": ""}
	if not conflict.state.is_empty() and str(conflict.state.get("target", "")) == cid:
		var ph: String = str(conflict.state.get("phase", ""))
		if ph == "war":
			return {"label": "交战中", "tier": 0, "hint": "正与我方全面交战，不会接受常规外交"}
		return {"label": "外交对峙", "tier": 0, "hint": "正与我方进行外交博弈，态度强硬"}
	if str(countries[cid].get("subject_of", "")) == player:
		return {"label": "恭顺", "tier": 5, "hint": "我国附庸，外交立场随宗主国"}
	var rel: int = int(relations.get(cid, 0))
	var tier: int = 2
	var label: String = "中立"
	if rel >= 40:
		tier = 4
		label = "亲善"
	elif rel >= 15:
		tier = 3
		label = "友好"
	elif rel > -15:
		tier = 2
		label = "中立"
	elif rel > -40:
		tier = 1
		label = "警惕"
	else:
		tier = 0
		label = "敌视"
	if cid in alliances:
		tier = mini(4, tier + 1)
		label = "盟友"
	elif cid in trade_pacts or cid in power_bloc.get("members", []):
		tier = mini(4, tier + 1)
		if tier >= 3:
			label = "友好"
	var hint: String = "暂无明确倾向，按自身利益行事"
	match tier:
		0:
			hint = "视我国为主要威胁，边境摩擦与断交风险高"
		1:
			hint = "对我方扩张保持戒心，谈判桌上较为强硬"
		3:
			hint = "愿意在贸易与外交上合作，可尝试缔约"
		4:
			hint = "视我国为可信伙伴，愿意在危机中靠拢"
		5:
			hint = "恭顺听命，随宗主国立场"
	return {"label": label, "tier": tier, "hint": hint}


func legitimacy() -> int:
	return PoliticsEngine.legitimacy(self)


func legitimacy_tier() -> String:
	return PoliticsEngine.legitimacy_tier(self)


func toggle_government_ig(group_name: String) -> bool:
	var ok: bool = PoliticsEngine.toggle_government_ig(self, group_name)
	if ok:
		PoliticsEngine.refresh_parties(self)
	return ok


func toggle_party_in_government(party_id: String) -> bool:
	return PoliticsEngine.toggle_party_in_government(self, party_id)


func campaign_boost_party(party_id: String) -> bool:
	return PoliticsEngine.campaign_boost_party(self, party_id)


func replace_ig_leader(group_name: String) -> bool:
	return PoliticsEngine.replace_ig_leader(self, group_name)


func institution_max_level(inst_id: String) -> int:
	return PoliticsEngine.institution_max_level(self, inst_id)


func change_institution_level(inst_id: String, delta: int) -> bool:
	return PoliticsEngine.change_institution_level(self, inst_id, delta)


func build_institution(inst_id: String) -> bool:
	return PoliticsEngine.build_institution(self, inst_id)


func set_consumption_tax(good: String, enabled: bool) -> bool:
	last_error = ""
	if not (good in Data.CONSUMPTION_TAX_GOODS):
		last_error = "该商品不支持征收消费税。"
		return false
	var active_now: bool = good in consumption_taxes
	if enabled == active_now:
		return true
	if enabled:
		if authority < 10.0:
			last_error = "新增消费税项需要至少10点可用权威。"
			return false
		authority -= 10.0
		consumption_taxes.append(good)
		log_entry("消费税调整", "开始对%s征收消费税。" % str(Data.GOODS.get(good, {}).get("name", good)))
	else:
		consumption_taxes.erase(good)
		log_entry("消费税调整", "取消对%s的消费税。" % str(Data.GOODS.get(good, {}).get("name", good)))
	recalculate()
	return true


func region_malaria_tier(region_id: String) -> int:
	return DiplomacyEngine.region_malaria_tier(self, region_id)


func toggle_decree(region_id: String, decree_id: String) -> bool:
	var ok := PoliticsEngine.toggle_decree(self, region_id, decree_id)
	if ok:
		topology_rev += 1
	return ok


func march_army(army_id: String, target_rid: String) -> bool:
	return MilitaryEngine.march_army(self, army_id, target_rid)


func launch_naval_invasion(army_id: String, fleet_id: String, target_rid: String = "") -> bool:
	return MilitaryEngine.launch_naval_invasion(self, army_id, fleet_id, target_rid)


func set_army_posture(army_id: String, posture: String) -> bool:
	return MilitaryEngine.set_army_posture(self, army_id, posture)


func order_fleet(fleet_id: String, target_node: String, mission: String, inv_rid: String = "") -> bool:
	return MilitaryEngine.order_fleet(self, fleet_id, target_node, mission, inv_rid)


func recruit_commander(cmd_id: String) -> bool:
	return MilitaryEngine.recruit_commander(self, cmd_id)


func assign_commander(formation_id: String, cmd_id: String) -> bool:
	return MilitaryEngine.assign_commander(self, formation_id, cmd_id)


func expand_formation_unit(formation_id: String, unit_type: String) -> bool:
	return MilitaryEngine.expand_formation_unit(self, formation_id, unit_type)


func transfer_formation_units(from_id: String, to_id: String, unit_type: String, count: int = 1) -> bool:
	return MilitaryEngine.transfer_formation_units(self, from_id, to_id, unit_type, count)


func upgrade_formation_unit_tier(formation_id: String, unit_type: String) -> bool:
	return MilitaryEngine.upgrade_formation_unit_tier(self, formation_id, unit_type)


func formation_unit_tier_info(formation: Dictionary, unit_type: String) -> Dictionary:
	return MilitaryEngine.formation_unit_tier_info(self, formation, unit_type)


func cycle_mobilization_group(army_id: String, group_id: String) -> bool:
	return MilitaryEngine.cycle_mobilization_group(self, army_id, group_id)


func army_supply_breakdown(a: Dictionary) -> Dictionary:
	return MilitaryEngine.army_supply_breakdown(self, a)


func upgrade_bloc_principle(principle_id: String) -> bool:
	return DiplomacyEngine.upgrade_bloc_principle(self, principle_id)


func bloc_principle_level(principle_id: String) -> int:
	return DiplomacyEngine.bloc_principle_level(self, principle_id)


func bloc_principle_mult(principle_id: String) -> float:
	return DiplomacyEngine.bloc_principle_mult(self, principle_id)


func world_goods_producers_leaderboard() -> Dictionary:
	return DiplomacyEngine.world_goods_producers_leaderboard(self)


func tick_observer_ai() -> void:
	ObserverAIEngine.tick_observer_ai(self)


func _obs_tick_pms() -> void:
	ObserverAIEngine._obs_tick_pms(self)


func region_gdp_value(rid: String) -> float:
	if region_gdp.has(rid) and float(region_gdp[rid]) > 0.0:
		return float(region_gdp[rid])
	var sig := "%d|%d|%s" % [world_state_rev, week, player]
	if sig != _world_region_gdp_sig or _world_region_gdp_cache.is_empty():
		_world_region_gdp_sig = sig
		_world_region_gdp_cache = MarketEngine.build_world_region_gdp_map(self)
	return float(_world_region_gdp_cache.get(rid, 0.0))


func region_migration_info(rid: String) -> Dictionary:
	if region_migration.has(rid) and region_migration[rid] is Dictionary:
		return region_migration[rid]
	var sig := "%d|%d|%s" % [world_state_rev, week, player]
	if sig != _world_migration_sig or _world_migration_cache.is_empty():
		_world_migration_sig = sig
		_world_migration_cache = PopEngine.build_world_migration_map(self)
	return _world_migration_cache.get(rid, {})


func region_pillar_industry(rid: String) -> Dictionary:
	return MarketEngine.region_pillar_industry(self, rid)


func is_region_isolated(rid: String) -> bool:
	return bool(isolated_regions.get(rid, false))


func region_sol_value(rid: String) -> float:
	return MarketEngine.region_sol_value(self, rid)

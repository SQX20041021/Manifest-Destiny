extends SceneTree
## Task #5-#8 economy causality tests: employment/wage conservation, policy channels,
## tariff elasticity, money ledger, dividend closed loop. TDD: written before implementation.

const Simulation = preload("res://scripts/simulation.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const Data = preload("res://scripts/game_data.gd")
const FinanceEngine = preload("res://scripts/sim/finance_engine.gd")

var checks := 0
var failures: Array[String] = []


func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)


func fresh():
	var sim = Simulation.new()
	sim.reset("USA")
	return sim


func _rel_close(a: float, b: float, tol: float = 1e-6) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))


func _initialize() -> void:
	# ── #5(a) native/GD backend equivalence (two-pass wage settlement) ──
	var kernel_backup = PopEngine._native_kernel
	var checked_backup: bool = PopEngine._native_checked
	var sim_n = fresh()
	PopEngine.step_pops(sim_n, false)
	PopEngine._native_checked = true
	PopEngine._native_kernel = null
	var sim_g = fresh()
	PopEngine.step_pops(sim_g, false)
	PopEngine._native_kernel = kernel_backup
	PopEngine._native_checked = checked_backup
	check(_rel_close(sim_n.population, sim_g.population, 1e-7), "native/GD pop equal (%.6f vs %.6f)" % [sim_n.population, sim_g.population])
	check(_rel_close(sim_n.sol, sim_g.sol, 1e-6), "native/GD SoL equal (%.5f vs %.5f)" % [sim_n.sol, sim_g.sol])
	check(_rel_close(sim_n.literacy, sim_g.literacy, 1e-6), "native/GD literacy equal")
	var strata_ok := true
	for pk in sim_n.pop_strata_totals:
		if not _rel_close(float(sim_n.pop_strata_totals[pk]), float(sim_g.pop_strata_totals.get(pk, 0.0)), 1e-6):
			strata_ok = false
	check(strata_ok, "native/GD per-profession strata equal")
	var inc_n: float = float(sim_n.pop_economy_summary.get("lower", {}).get("income_wk", 0.0))
	var inc_g: float = float(sim_g.pop_economy_summary.get("lower", {}).get("income_wk", 0.0))
	check(_rel_close(inc_n, inc_g, 1e-6), "native/GD lower-strata weekly income equal (%.2f vs %.2f)" % [inc_n, inc_g])
	check(_rel_close(float(sim_n.econ_ledger.get("gov_wage_paid", -1.0)), float(sim_g.econ_ledger.get("gov_wage_paid", -2.0)), 1e-6), "native/GD gov wage paid equal")

	# ── #5(a/d) wage bill conservation: actual pay == wage bill, national real denominators ──
	var w_sim = fresh()
	w_sim.institution_levels = {"police": 2, "schools": 1}
	w_sim.institution_built = {"police": true, "schools": true}
	w_sim.army = 30
	w_sim.recalculate()
	var gov_bill: float = float(w_sim.institution_wage_bill)
	var mil_bill: float = float(w_sim.military_wage_bill)
	check(gov_bill > 0.0 and mil_bill > 0.0, "wage bills positive before settlement")
	PopEngine.step_pops(w_sim, false)
	check(_rel_close(float(w_sim.econ_ledger.get("gov_wage_paid", 0.0)), gov_bill, 1e-6), "gov wage paid == institution_wage_bill (%.2f vs %.2f)" % [float(w_sim.econ_ledger.get("gov_wage_paid", 0.0)), gov_bill])
	check(_rel_close(float(w_sim.econ_ledger.get("mil_wage_paid", 0.0)), mil_bill, 1e-6), "military wage paid == military_wage_bill (%.2f vs %.2f)" % [float(w_sim.econ_ledger.get("mil_wage_paid", 0.0)), mil_bill])
	var wbs: Dictionary = w_sim.econ_ledger.get("wage_income_by_strata", {})
	check(float(wbs.get("bureaucrats", 0.0)) > 0.0 and float(wbs.get("soldiers", 0.0)) > 0.0, "wage_income_by_strata records bureaucrats & soldiers")
	# government wages must land in income (inc_wk same caliber as gross_wealth)
	var inc_mid: float = float(w_sim.pop_economy_summary.get("middle", {}).get("income_wk", 0.0))
	check(inc_mid > 0.0, "middle strata income includes gov wages")

	# ── #5(b/c) jobs are worker positions;撤岗停薪 (job removal stops wages) ──
	var j_sim = fresh()
	PopEngine.step_pops(j_sim, false)
	var lab_wage_before: float = float(j_sim.econ_ledger.get("wage_income_by_strata", {}).get("laborers", 0.0))
	check(lab_wage_before > 0.0, "laborers earn market wages when jobs exist")
	for rid in j_sim.buildings:
		for bid in j_sim.buildings[rid]:
			j_sim.buildings[rid][bid] = 0
	PopEngine.step_pops(j_sim, false)
	var lab_wage_after: float = float(j_sim.econ_ledger.get("wage_income_by_strata", {}).get("laborers", 0.0))
	check(lab_wage_after < lab_wage_before * 0.05, "removing all jobs stops laborer wages (%.2f -> %.2f)" % [lab_wage_before, lab_wage_after])
	# workforce participation includes women_wf channel
	var part_base: float = PopEngine.labor_participation(j_sim)
	j_sim.enact_law_immediate("rights_of_women")
	check(PopEngine.labor_participation(j_sim) > part_base, "rights_of_women raises labor participation")

	# ── #6 law_sol_bonus direct-wealth channel removed ──
	var env_sim = fresh()
	var env: Dictionary = PopEngine._scalar_env(env_sim)
	check(not env.has("law_sol_bonus"), "law_sol_bonus removed from pop scalar environment")

	# ── #6 emergency relief = actual paid transfer ──
	var r_sim = fresh()
	var r_cap: String = r_sim.capital_region()
	r_sim.authority = 100.0
	r_sim.treasury = 500.0
	r_sim.region_pops[r_cap]["sol"] = 4.0
	r_sim.toggle_decree(r_cap, "emergency_relief")
	PopEngine.step_pops(r_sim, false)
	var paid: float = float(r_sim.relief_cost)
	# 救济预算 = treasury + 待入账 balance − 已付救济：投影现金上限，仍不产生凭空货币
	#（relief_cost 会作为支出计入本周 balance，结算后国库不因救济透支）。
	check(paid > 0.0 and paid <= 500.0 + float(r_sim.balance) + 1e-6, "relief paid bounded by projected cash (paid=%.2f)" % paid)
	check(float(r_sim.region_pops[r_cap].get("relief_wk", 0.0)) > 0.0, "relief transfer recorded as regional income")
	check(float(r_sim.region_pops[r_cap]["sol"]) < 8.0, "partial payment only partially lifts SoL")
	var r_zero = fresh()
	r_zero.authority = 100.0
	r_zero.treasury = 0.0
	r_zero.region_pops[r_cap]["sol"] = 4.0
	r_zero.toggle_decree(r_cap, "emergency_relief")
	r_zero.balance = 0.0
	PopEngine.step_pops(r_zero, false)
	check(float(r_zero.relief_cost) == 0.0, "no projected cash pays zero relief (no fiat money)")

	# ── #6 household tax cut lowers tax_frac (not direct SoL fiat) ──
	var h_cut = fresh()
	var h_base = fresh()
	h_cut.authority = 100.0
	h_cut.toggle_decree(h_cut.capital_region(), "cut_household_tax")
	PopEngine.step_pops(h_cut, false)
	PopEngine.step_pops(h_base, false)
	var tax_cut_v: float = float(h_cut.pop_economy_summary.get("lower", {}).get("tax_wk", 0.0))
	var tax_base_v: float = float(h_base.pop_economy_summary.get("lower", {}).get("tax_wk", 0.0))
	check(tax_cut_v < tax_base_v, "household tax cut reduces actual lower-strata tax paid (%.1f < %.1f)" % [tax_cut_v, tax_base_v])

	# ── #6 education decree feeds edu_access, literacy converges gradually ──
	var e_dec = fresh()
	var e_ctl = fresh()
	e_dec.authority = 100.0
	var e_cap: String = e_dec.capital_region()
	e_dec.toggle_decree(e_cap, "promote_social_mobility")
	var lit_before: float = float(e_dec.region_pops[e_cap]["lit"])
	PopEngine.step_pops(e_dec, false)
	PopEngine.step_pops(e_ctl, false)
	var lit_jump: float = absf(float(e_dec.region_pops[e_cap]["lit"]) - float(e_ctl.region_pops[e_cap]["lit"]))
	check(lit_jump < 0.01, "education decree does not instantly jump literacy (jump=%.4f)" % lit_jump)
	for _ew in range(14):
		PopEngine.step_pops(e_dec, false)
		PopEngine.step_pops(e_ctl, false)
	check(float(e_dec.region_pops[e_cap]["lit"]) > float(e_ctl.region_pops[e_cap]["lit"]) + 0.002, "education decree literacy converges above control over weeks")
	check(float(e_dec.region_pops[e_cap]["lit"]) > lit_before, "education decree raises literacy over time")

	# ── #7 tariff: landed price elasticity + revenue = actual import value x rate ──
	var t_sim = fresh()
	# 放大糖需求制造明确缺口：到岸价（含关税）决定进口候选的价差/弹性/优先级，
	# 税率升高 → 到岸价升高 → 进口量下降（运力有限时高关税进口直接失去竞争力）。
	t_sim.pop_needs_demand["sugar"] = float(t_sim.pop_needs_demand.get("sugar", 10.0)) * 20.0
	t_sim.tariffs["sugar"] = 1
	t_sim.recalculate()
	var imp_q0: float = float(t_sim.trade_flows.get("sugar", {}).get("import", 0.0))
	check(imp_q0 > 0.5, "sugar imports under deficit (q=%.2f)" % imp_q0)
	t_sim.tariffs["sugar"] = 3
	t_sim.recalculate()
	var imp_q1: float = float(t_sim.trade_flows.get("sugar", {}).get("import", 0.0))
	check(imp_q1 < imp_q0, "higher tariff reduces import volume via landed-price elasticity (%.2f -> %.2f)" % [imp_q0, imp_q1])
	# revenue reconciliation against actual flows
	var fx: float = clampf(float(t_sim.currency_value), 0.55, 1.35)
	var adv_edge: float = clampf((float(t_sim.trade_advantage) - 25.0) * 0.0012, -0.04, 0.12)
	var free_tr: bool = t_sim.has_law("free_trade")
	var expected_rev := 0.0
	for g in t_sim.trade_flows:
		var fl: Dictionary = t_sim.trade_flows[g]
		var wp: float = float(t_sim.world_prices.get(g, 0.0))
		var rate: float = 0.0 if free_tr else float(Data.TARIFF_RATES[int(t_sim.tariffs.get(g, 1))])
		var iq: float = float(fl.get("import", 0.0))
		var eq: float = float(fl.get("export", 0.0))
		if iq > 0.0:
			expected_rev += iq * wp * (1.0 - adv_edge * 0.5) / fx * rate
		if eq > 0.0 and not free_tr:
			expected_rev += eq * wp * (1.0 + adv_edge) * (rate * 0.45)
	check(_rel_close(float(t_sim.tariff_revenue), expected_rev, 0.02), "tariff revenue == actual import/export value x rate (%.1f vs %.1f)" % [float(t_sim.tariff_revenue), expected_rev])

	# ── #7 money ledger: stance only changes issuance rate; no fiat reserve drain/decay ──
	var m_tight = fresh()
	var m_loose = fresh()
	m_tight.set_monetary_stance(-2)
	m_loose.set_monetary_stance(2)
	for _mw in range(16):
		m_tight.tick()
		m_loose.tick()
		if not m_tight.active_event.is_empty():
			m_tight.choose_event(1)
		if not m_loose.active_event.is_empty():
			m_loose.choose_event(1)
	var iss_t: float = float(m_tight.econ_ledger.get("issuance", 0.0))
	var iss_l: float = float(m_loose.econ_ledger.get("issuance", 0.0))
	check(iss_l > iss_t, "loose stance issues more money via ledger (%.1f > %.1f)" % [iss_l, iss_t])
	check(float(m_loose.econ_ledger.get("money_stock", 0.0)) > float(m_tight.econ_ledger.get("money_stock", 0.0)), "money stock tracks issuance ledger")
	check(m_loose.inflation_rate > m_tight.inflation_rate, "issuance-driven money growth raises inflation (new causal chain, replaces stance infl_delta constant)")
	check(m_loose.currency_value < m_tight.currency_value, "issuance-driven inflation depreciates FX (replaces stance fx_bias constant)")
	var d_sim = fresh()
	d_sim.gold_reserve = 100000.0
	d_sim.silver_reserve = 100000.0
	d_sim.trade_balance_val = 0.0
	d_sim.bullion_weekly_gold = 0.0
	d_sim.bullion_weekly_silver = 0.0
	d_sim.treasury = 0.0
	d_sim.set_monetary_stance(0)
	var g_before: float = d_sim.gold_reserve
	d_sim._tick_treasury_and_society()
	check(d_sim.gold_reserve >= g_before - 1e-6, "no unconditional reserve decay or issuance drain (gold %.1f -> %.1f)" % [g_before, d_sim.gold_reserve])
	var ref_sim = fresh()
	ref_sim.tick()
	# 快照落在 econ_ledger：save_codec 白名单禁止 weekly_economic_reference 扩展键，
	# econ_ledger 整体持久化，发行/赈济实付快照在此对账。
	check(ref_sim.econ_ledger.has("issuance") and ref_sim.econ_ledger.has("relief_paid") and ref_sim.econ_ledger.has("gdp_snapshot"), "weekly settlement snapshots issuance & relief_paid into persisted ledger")

	# ── #8 dividend closed loop: after-tax profit = state + private + foreign + retained ──
	var v_sim = fresh()
	v_sim.buildings["STATE_CONNECTICUT"]["iron"] = 6
	v_sim.private_levels["STATE_CONNECTICUT"] = {"iron": 2}
	v_sim.foreign_capital["STATE_CONNECTICUT"] = {"iron": {"GBR": 1}}
	v_sim.recalculate()
	var expected_after_tax := 0.0
	for rid in v_sim.building_profits:
		for bid in v_sim.building_profits[rid]:
			var gp: float = float(v_sim.building_profits[rid][bid])
			if gp > 0.0:
				expected_after_tax += gp * (1.0 - v_sim.region_sector_tax(rid, v_sim.building_tax_sector(bid)))
	var led: Dictionary = v_sim.econ_ledger
	var div_sum: float = float(led.get("dividend_state", 0.0)) + float(led.get("dividend_private", 0.0)) + float(led.get("dividend_foreign", 0.0)) + float(led.get("retained", 0.0))
	check(_rel_close(div_sum, expected_after_tax, 1e-6), "after-tax profit fully split into dividends+retained (%.1f vs %.1f)" % [div_sum, expected_after_tax])
	check(_rel_close(float(v_sim.gov_dividend_income), float(led.get("dividend_state", 0.0)), 1e-9), "state dividend == after-tax x state share (no 0.15 leakage)")
	check(float(led.get("dividend_private", 0.0)) > 0.0 and float(led.get("dividend_foreign", 0.0)) > 0.0, "private & foreign dividends recorded")
	# investment pool fed by private dividends + retained (after-tax), not pre-tax profit
	v_sim.week = 1
	v_sim.investment_pool = 0.0
	v_sim._tick_demographics_and_investment()
	var pool_gain: float = float(v_sim.investment_pool)
	var priv_div: float = float(led.get("dividend_private", 0.0))
	var retained: float = float(led.get("retained", 0.0))
	check(pool_gain > 0.0 and pool_gain <= priv_div + retained + 1e-6, "investment pool from private dividends + retained (%.1f <= %.1f)" % [pool_gain, priv_div + retained])

	# 7) 文化接纳度分层与阶层差异薪资
	var a_sim = fresh()
	var NationalitiesEngine = preload("res://scripts/sim/nationalities_engine.gd")
	var strat := NationalitiesEngine.national_acceptance_stratification(a_sim, "USA")
	check(strat.size() == 5, "acceptance stratification has 5 tiers (I-V)")
	check(
		int(strat[0].get("tier", 0)) == 5 and int(strat[4].get("tier", 0)) == 1
		and float(strat[0].get("wage_mult", 0.0)) > float(strat[1].get("wage_mult", 0.0))
		and float(strat[1].get("wage_mult", 0.0)) > float(strat[2].get("wage_mult", 0.0))
		and float(strat[2].get("wage_mult", 0.0)) > float(strat[3].get("wage_mult", 0.0))
		and float(strat[3].get("wage_mult", 0.0)) > float(strat[4].get("wage_mult", 0.0)),
		"acceptance wage multipliers strictly increase from Tier I to Tier V"
	)
	var test_rid: String = a_sim.capital_region()
	a_sim.region_pops[test_rid]["cultures"] = [["yankee", 0.30], ["afro_american", 0.70]]
	a_sim.passed_laws.erase("racial_segregation")
	a_sim.passed_laws.erase("cultural_exclusion")
	a_sim.passed_laws.erase("citizenship")
	if not ("national_supremacy" in a_sim.passed_laws):
		a_sim.passed_laws.append("national_supremacy")
	var prof_sup := NationalitiesEngine.region_acceptance_profile(a_sim, test_rid, "USA")
	a_sim.passed_laws.erase("national_supremacy")
	a_sim.passed_laws.append("citizenship")
	var prof_cit := NationalitiesEngine.region_acceptance_profile(a_sim, test_rid, "USA")
	check(float(prof_sup.get("wage_mult", 1.0)) < float(prof_cit.get("wage_mult", 0.0)), "national supremacy pays lower acceptance wages than multiculturalism (%.3f < %.3f)" % [float(prof_sup.get("wage_mult", 1.0)), float(prof_cit.get("wage_mult", 0.0))])
	check(float(prof_sup.get("qual_mult", 1.0)) < float(prof_cit.get("qual_mult", 0.0)), "national supremacy limits job qualification compared to multiculturalism")

	# 8) 彻底消除火星商品：零原料厂房/补贴不产空气商品，1836无超时代商品世界供应
	var m_sim = fresh()
	check(float(m_sim.goods.get("automobiles", {}).get("world_supply", -1.0)) == 0.0 and float(m_sim.trade_flows.get("automobiles", {}).get("import", 0.0)) == 0.0, "1836 uninvented automobiles have zero world supply and zero imports")
	check(float(m_sim.goods.get("radios", {}).get("world_supply", -1.0)) == 0.0 and float(m_sim.trade_flows.get("radios", {}).get("import", 0.0)) == 0.0, "1836 uninvented radios have zero world supply and zero imports")
	for rid_m in m_sim.buildings:
		m_sim.buildings[rid_m].erase("coal")
		m_sim.buildings[rid_m].erase("iron")
	m_sim.buildings["STATE_NEW_YORK"]["steel"] = 2
	m_sim.passed_laws.erase("protectionism")
	m_sim.passed_laws.erase("free_trade")
	m_sim.passed_laws.erase("mercantilism")
	if not ("isolationism" in m_sim.passed_laws):
		m_sim.passed_laws.append("isolationism")
	m_sim.recalculate(true, false)
	check(float(m_sim.building_efficiencies.get("STATE_NEW_YORK", {}).get("steel", 1.0)) <= 0.01, "steel mill without coal/iron has zero physical efficiency (no martian output)")
	m_sim.subsidized_buildings["STATE_NEW_YORK"] = {"steel": true}
	m_sim.recalculate(true, false)
	check(float(m_sim.building_efficiencies.get("STATE_NEW_YORK", {}).get("steel", 1.0)) <= 0.01, "subsidizing zero-input steel mill still produces zero physical output (no martian floor)")

	# 9) 1836 证券交易所、公司数量上限、IPO 与主权股票分红
	var f_sim = fresh()
	check(f_sim.stock_exchanges.size() == 6, "1836 seeds 6 historical stock exchanges (got %d)" % f_sim.stock_exchanges.size())
	check(f_sim.max_companies() == 3, "1836 USA base max companies == 3")
	var pa_chk0: Dictionary = f_sim.can_found_exchange("STATE_PENNSYLVANIA")
	check(not bool(pa_chk0.get("ok", true)), "cannot found new stock exchange in 1836 Pennsylvania without strict prerequisites")
	check(not f_sim.found_exchange("STATE_PENNSYLVANIA"), "found_exchange rejects unqualified state")

	f_sim.buildings["STATE_NEW_YORK"]["textile"] = 4
	f_sim.buildings["STATE_NEW_YORK"]["coal"] = 4
	f_sim.buildings["STATE_NEW_YORK"]["copper"] = 4
	f_sim.buildings["STATE_NEW_YORK"]["trade_center"] = 4
	f_sim.treasury = 1200000.0
	f_sim.authority = 120.0
	check(f_sim.establish_company("textiles") and f_sim.establish_company("mining") and f_sim.establish_company("metals"), "can establish up to 3 companies")
	check(not f_sim.establish_company("east_india_co"), "4th company blocked by max_companies cap == 3")
	f_sim.passed_laws.erase("traditional_credit")
	f_sim.passed_laws.append("banking_law")
	check(f_sim.max_companies() == 4 and f_sim.establish_company("east_india_co"), "banking_law raises cap to 4 and unlocks 4th company")

	for req_t in ["stock_exchange", "banking", "central_banking", "mutual_funds"]:
		if not (req_t in f_sim.completed_tech):
			f_sim.completed_tech.append(req_t)
	f_sim.buildings["STATE_PENNSYLVANIA"]["financial_district"] = 2
	f_sim.gdp = 150000000.0
	f_sim.literacy = 0.55
	check(bool(f_sim.can_found_exchange("STATE_PENNSYLVANIA").get("ok", false)), "strict exchange prerequisites satisfied once tech, law, GDP>=120M and financial_district>=2")
	check(f_sim.found_exchange("STATE_PENNSYLVANIA") and f_sim.stock_exchanges.size() == 7, "found_exchange creates 2nd US exchange and brings global count to 7")

	f_sim.company_holdings["east_india_co"]["owned_levels"] = 4
	f_sim.company_prosperity["east_india_co"] = 68.0
	var pool_before_ipo: float = float(f_sim.investment_pool)
	check(f_sim.ipo_company("east_india_co", "nyse"), "company can IPO on NYSE")
	check(float(f_sim.investment_pool) > pool_before_ipo and f_sim.stock_listings.has("ipo_east_india_co"), "IPO injects capital into investment_pool and adds stock listing")
	check(not f_sim.buy_stock("lst_vie_lloyd", 100), "closed-foreign Wiener Boerse blocks foreign stock purchase")
	check(f_sim.buy_stock("lst_lse_gwr", 200) and f_sim.stock_portfolio.has("lst_lse_gwr"), "open-foreign LSE allows sovereign stock purchase")
	for _d in range(14):
		f_sim.tick()
	check(float(f_sim.stock_dividend_income) > 0.0, "sovereign stock holdings pay positive weekly stock_dividend_income (%.2f)" % float(f_sim.stock_dividend_income))

	# 10) 前瞻性股票预期估值（增长管道、特许权与市场共识驱动远期 P/E）
	var ipo_lst: Dictionary = f_sim.stock_listings.get("ipo_east_india_co", {})
	check(ipo_lst.has("expected_growth_ann") and ipo_lst.has("forward_pe") and str(ipo_lst.get("outlook_rating", "")) != "" and str(ipo_lst.get("outlook_reason", "")) != "", "listed company populates forward-looking expected_growth_ann, forward_pe, outlook_rating and outlook_reason")
	var base_ol: Dictionary = FinanceEngine.compute_listing_outlook(f_sim, "ipo_east_india_co", ipo_lst, {}, false)
	var base_g: float = float(base_ol.get("expected_growth_ann", 0.0))
	var base_pe: float = float(base_ol.get("forward_pe", 10.0))
	var comp_bid: String = str(ipo_lst.get("building_id", "trade_center"))
	f_sim.queue.append({"region": "STATE_NEW_YORK", "building": comp_bid, "remaining": 20.0})
	f_sim.queue.append({"region": "STATE_PENNSYLVANIA", "building": comp_bid, "remaining": 20.0})
	f_sim.company_holdings["east_india_co"]["charters"] = ["industrial", "monopoly"]
	f_sim.company_prosperity["east_india_co"] = 92.0
	var bull_ol: Dictionary = FinanceEngine.compute_listing_outlook(f_sim, "ipo_east_india_co", ipo_lst, {}, false)
	check(float(bull_ol.get("expected_growth_ann", 0.0)) > base_g + 0.05, "queued sector expansion + royal charters raise forward expected growth (%.3f -> %.3f)" % [base_g, float(bull_ol.get("expected_growth_ann", 0.0))])
	check(float(bull_ol.get("forward_pe", 0.0)) > base_pe + 1.5, "stronger forward growth outlook expands dynamic forward P/E (%.2fx -> %.2fx)" % [base_pe, float(bull_ol.get("forward_pe", 0.0))])

	# 11) 农业与种植园气候/地域适宜性校验（高纬禁热带作物与丝绸/果园，历史既有建筑兼容保留）
	var c_sim = fresh()
	var ny_meta: Dictionary = c_sim.regions_meta.get("STATE_NEW_YORK", {})
	check(not Data.is_crop_suitable(ny_meta, "banana_plantation", 0) and not Data.is_crop_suitable(ny_meta, "coffee_plantation", 0) and not Data.is_crop_suitable(ny_meta, "silk_plantation", 0), "temperate New York blocks tropical banana/coffee and silk plantations")
	check(Data.is_crop_suitable(ny_meta, "orchard", 0) and Data.is_crop_suitable(ny_meta, "farm", 0), "temperate New York permits orchards and wheat farms")
	check(not c_sim.enqueue("STATE_NEW_YORK", "banana_plantation") and c_sim.last_error != "", "enqueue rejects climatically unsuitable banana_plantation in New York")
	var cold_rid := ""
	var silk_rid := ""
	for crid in c_sim.regions_meta:
		var rm_c: Dictionary = c_sim.regions_meta[crid]
		var clat: float = absf(Data.approx_true_latitude(rm_c))
		if cold_rid == "" and clat >= 59.0 and int(rm_c.get("arable_land", 0)) > 0:
			cold_rid = str(crid)
		if silk_rid == "" and Data.strategic_region_for(rm_c) in ["east_asia", "western_europe"] and clat >= 22.0 and clat <= 43.0 and int(rm_c.get("arable_land", 0)) >= 20:
			silk_rid = str(crid)
	check(cold_rid != "" and not Data.is_crop_suitable(c_sim.regions_meta[cold_rid], "orchard", 0) and not Data.is_crop_suitable(c_sim.regions_meta[cold_rid], "silk_plantation", 0) and Data.is_crop_suitable(c_sim.regions_meta[cold_rid], "ranch", 0), "subarctic region (%s) blocks orchard/silk while permitting ranch" % cold_rid)
	check(silk_rid != "" and Data.is_crop_suitable(c_sim.regions_meta[silk_rid], "silk_plantation", 0), "historical silk-belt region (%s) permits silk_plantation" % silk_rid)
	check(Data.is_crop_suitable(c_sim.regions_meta[cold_rid], "orchard", 1), "existing built level (>0) remains expandable/compatible")

	print("ECON LEDGER TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
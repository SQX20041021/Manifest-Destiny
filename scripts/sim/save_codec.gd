extends RefCounted
## Atomic campaign snapshot, JSON persistence, and strict save-state validation.

const Data = preload("res://scripts/game_data.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")
const FinanceEngine = preload("res://scripts/sim/finance_engine.gd")
const ProvinceAtlas = preload("res://scripts/data/province_atlas.gd")
const SAVE_VERSION := 4
const COUNTRY_STATE_FIELDS := ["population", "gdp", "sol", "literacy", "army", "navy", "treasury", "blds", "tech_tier"]
# 派生市场/财政状态：新存档整体持久化以消除读档续算漂移；旧存档缺失时回退重算。
const _DERIVED_OPTIONAL := ["gdp", "income", "expenses", "balance", "jobs", "goods", "market_access", "isolated_regions", "market_connection_mode", "capital_override", "market_capital_id", "capital_move_cooldown", "market_capital_move_cooldown", "building_profits", "building_efficiencies", "building_shortage_penalties", "region_profits", "region_after_tax_profit", "region_roi", "region_labor_factor", "trade_flows", "trade_flows_prev", "world_prices", "trade_capacity", "trade_used", "tariff_revenue", "subvention_cost", "mapi_score", "tax_waste_ratio", "tax_waste_amount", "consumption_tax_revenue", "debt_interest", "credit_limit", "construction_points", "construction_gov_cp", "construction_priv_cp", "construction_efficiency", "gov_dividend_income", "foreign_investment_income", "foreign_invest_income", "subject_tribute_income", "subject_tribute_received", "reparation_income", "reparation_received", "prestige_trade_income", "canal_income", "welfare_transfer", "institution_jobs", "institution_wage_bill", "military_wage_bill", "relief_cost", "enterprise_tax_revenue", "bullion_weekly_gold", "bullion_weekly_silver", "trade_balance_val", "reserve_target", "innovation_cap", "tech_spread", "econ_ledger", "manpower_pool", "state_labor", "fronts", "resource_discoveries", "resource_depletion", "upper_house", "labor_migration_log", "colonial_states", "colonial_pressure", "colony_states", "declared_interests", "sol_pressures", "ethnic_tension", "separatist_movements", "ethnic_assimilation", "ethnic_tension_avg", "pop_week_delta_m", "pop_natural_delta_m", "event_cooldowns", "credit_top_weeks", "legitimacy_boost", "investment_right_terms", "bond_interest_domestic_paid", "trade_partners", "shortage_warnings", "authority_sources", "gov_demand_injected", "country_laws_overrides", "play_def_allies", "movement_activism", "forex_reserves", "forex_rates", "forex_flows", "currency_zones", "zone_seigniorage_income", "gov_wage_level", "mil_wage_level", "subsidized_buildings", "subsidy_cost", "parties", "election", "civil_war_crisis", "heir", "dynamic_countries", "company_holdings", "default_history", "reform_enactment_bonus", "construction_gov_cp_used", "trade_adv_bonus", "credit_limit_mult", "good_fulfillment", "stock_exchanges", "stock_listings", "stock_portfolio", "ai_companies", "stock_dividend_income", "market_shocks", "population_history", "sol_history", "building_loss_weeks", "treaty_payments", "treaty_payment_expense", "granted_investment_rights", "opium_crisis", "merged_regions", "strait_policies", "colonized_regions"]

static var _schema_types: Dictionary = {}
static var _valid_event_ids: Dictionary = {}
static var _valid_agitator_ids: Dictionary = {}
static var _valid_decision_ids: Dictionary = {}
static var _valid_journal_ids: Dictionary = {}
static var _valid_group_names: Dictionary = {}
static var last_validation_error: String = ""
static var _async_save_in_flight: bool = false
static var _async_task_id: int = -1
static var _async_last_error: String = ""
static var _async_result_box: Array = [OK]


static func _get_schema_types(sim) -> Dictionary:
	if _schema_types.is_empty():
		var ref := snapshot(sim)
		for k in ref:
			_schema_types[k] = typeof(ref[k])
	return _schema_types


static func _get_valid_event_ids() -> Dictionary:
	if _valid_event_ids.is_empty():
		for ev in CommonEvents.EVENTS:
			_valid_event_ids[str(ev.get("id", ""))] = true
	return _valid_event_ids


static func _ensure_lookup_sets() -> void:
	if _valid_agitator_ids.is_empty():
		for ag in Data.AGITATORS:
			_valid_agitator_ids[ag.id] = true
		for d in Data.DECISIONS:
			_valid_decision_ids[d.id] = true
		for j in Data.JOURNAL_ENTRIES:
			_valid_journal_ids[j.id] = true
		for g in Data.GROUPS:
			_valid_group_names[g.name] = true


static func snapshot(sim) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"player": sim.player,
		"week": sim.week,
		"day": sim.day,
		"gov_construction_paused": sim.gov_construction_paused,
		"treasury": sim.treasury,
		"population": sim.population,
		"sol": sim.sol,
		"literacy": sim.literacy,
		"radicals": sim.radicals,
		"prestige": sim.prestige,
		"influence": sim.influence,
		"authority": sim.authority,
		"bureaucracy": sim.bureaucracy,
		"bureaucracy_upkeep": sim.bureaucracy_upkeep,
		"innovation": sim.innovation,
		"convoys": sim.convoys,
		"convoys_used": sim.convoys_used,
		"trade_advantage": sim.trade_advantage,
		"trade_adv_bonus": sim.trade_adv_bonus,
		"tax_level": sim.tax_level,
		"gov_wage_level": sim.gov_wage_level,
		"mil_wage_level": sim.mil_wage_level,
		"subsidized_buildings": sim.subsidized_buildings.duplicate(true),
		"subsidy_cost": sim.subsidy_cost,
		"parties": sim.parties.duplicate(true),
		"election": sim.election.duplicate(true),
		"civil_war_crisis": sim.civil_war_crisis.duplicate(true),
		"heir": sim.heir.duplicate(true),
		"dynamic_countries": sim.dynamic_countries.duplicate(true),
		"army": sim.army,
		"navy": sim.navy,
		"loyalists": sim.loyalists,
		"government_igs": sim.government_igs,
		"institution_levels": sim.institution_levels,
		"institution_built": sim.institution_built,
		"institution_build_queue": sim.institution_build_queue,
		"reform_stage": sim.reform_stage,
		"reform_stalls": sim.reform_stalls,
		"reform_enactment_bonus": sim.reform_enactment_bonus,
		"consumption_taxes": sim.consumption_taxes,
		"infamy": sim.infamy,
		"subject_liberty_desire": sim.subject_liberty_desire,
		"war_reparations": sim.war_reparations,
		"open_market_targets": sim.open_market_targets,
		"play_wargoal": sim.play_wargoal,
		"play_wargoals": sim.play_wargoals,
		"play_allies": sim.play_allies,
		"play_def_allies": sim.play_def_allies,
		"movement_activism": sim.movement_activism,
		"recruitment": sim.recruitment,
		"bond_debt": sim.bond_debt,
		"bond_holders": sim.bond_holders,
		"ai_ledgers": _bounded_ai_ledgers(sim),
		"bankruptcy_weeks": sim.bankruptcy_weeks,
		"default_history": sim.default_history,
		"rivals": sim.rivals.duplicate(),
		"subject_overrides": _build_subject_overrides(sim),
		"subject_type_overrides": _build_subject_type_overrides(sim),
		"country_laws_overrides": _build_country_laws_overrides(sim),
		"buildings": sim.buildings,
		"private_levels": sim.private_levels,
		"foreign_capital": sim.foreign_capital.duplicate(true),
		"production_methods": sim.production_methods,
		"owners": sim.owners,
		"initial_owners": sim.initial_owners.duplicate(),
		"region_splits": sim.region_splits,
		"merged_regions": sim.merged_regions,
		"region_pops": sim.region_pops,
		"region_va": sim.region_va,
		"region_gdp": sim.region_gdp,
		"gdp_breakdown": sim.gdp_breakdown,
		"pop_strata_totals": sim.pop_strata_totals,
		"ig_pop_power": sim.ig_pop_power,
		"workforce_pop": sim.workforce_pop,
		"dependents_pop": sim.dependents_pop,
		"qualifications_avg": sim.qualifications_avg,
		"sol_upper": sim.sol_upper,
		"sol_middle": sim.sol_middle,
		"sol_lower": sim.sol_lower,
		"tariffs": sim.tariffs,
		"subventions": sim.subventions,
		"trade_pacts": sim.trade_pacts,
		"embargoes": sim.embargoes,
		"treaty_ports": sim.treaty_ports,
		"investment_rights": sim.investment_rights,
		"granted_investment_rights": sim.granted_investment_rights,
		"treaty_payments": sim.treaty_payments.duplicate(true),
		"treaty_payment_expense": sim.treaty_payment_expense,
		"company_charters": sim.company_charters,
		"company_prosperity": sim.company_prosperity,
		"company_holdings": sim.company_holdings.duplicate(true),
		"power_bloc": sim.power_bloc,
		"country_leverage": sim.country_leverage,
		"foreign_investments": sim.foreign_investments,
		"subject_autonomy": sim.subject_autonomy,
		"agitators": sim.agitators,
		"ig_stance": sim.ig_stance,
		"colonies": sim.colonies,
		"colony_states": sim.colony_states.duplicate(true),
		"colonized_regions": sim.colonized_regions.duplicate(true),
		"declared_interests": sim.declared_interests.duplicate(true),
		"colonial_tension": sim.colonial_tension,
		"colonial_states": sim.colonial_states,
		"colonial_pressure": sim.colonial_pressure,
		"recognized_override": sim.recognized_override,
		"completed_decisions": sim.completed_decisions,
		"completed_journals": sim.completed_journals,
		"investment_pool": sim.investment_pool,
		"queue": sim.queue,
		"completed_tech": sim.completed_tech,
		"passed_laws": sim.passed_laws,
		"companies": sim.companies,
		"research": sim.research,
		"research_progress": sim.research_progress,
		"research_queue": sim.research_queue,
		"reform": sim.reform,
		"reform_progress": sim.reform_progress,
		"reform_amendment": sim.reform_amendment,
		"relations": sim.relations,
		"active_event": sim.active_event,
		"opium_crisis": sim.opium_crisis.duplicate(true),
		"event_index": sim.event_index,
		"journal": sim.journal,
		"history": sim.history,
		"population_history": sim.population_history,
		"sol_history": sim.sol_history,
		"currency_history": sim.currency_history,
		"forex_history": sim.forex_history.duplicate(true),
		"building_loss_weeks": sim.building_loss_weeks.duplicate(true),
		"objective_claimed": sim.objective_claimed,
		"group_approval": sim.group_approval,
		"claimed_milestones": sim._claimed_milestones.duplicate(),
		"region_decrees": sim.region_decrees,
		"mass_migrations": sim.mass_migrations,
		"region_migration": sim.region_migration,
		"defensive_pacts": sim.defensive_pacts,
		"alliances": sim.alliances,
		"guarantees": sim.guarantees,
		"bankrolls": sim.bankrolls,
		"obligations": sim.obligations,
		"truces": sim.truces,
		"ruler": sim.ruler,
		"commanders": sim.commanders,
		"ig_leaders": sim.ig_leaders,
		"armies": sim.armies,
		"fleets": sim.fleets,
		"battles": sim.battles,
		"fronts": sim.fronts,
		"resource_discoveries": sim.resource_discoveries,
		"resource_depletion": sim.resource_depletion,
		"upper_house": sim.upper_house,
		"upper_house_concession": sim.upper_house_concession,
		"labor_migration_log": sim.labor_migration_log,
		"sol_pressures": sim.sol_pressures,
		"ethnic_tension": sim.ethnic_tension,
		"separatist_movements": sim.separatist_movements,
		"ethnic_assimilation": sim.ethnic_assimilation,
		"naval_battles": sim.naval_battles,
		"region_devastation": sim.region_devastation,
		"tax_breakdown": sim.tax_breakdown.duplicate(),
		"prestige_bonus": sim.prestige_bonus,
		"prestige_breakdown": sim.prestige_breakdown.duplicate(true),
		"minting_income": sim.minting_income,
		"ongoing_diplomacy": sim.ongoing_diplomacy.duplicate(true),
		"expulsions": sim.expulsions.duplicate(),
		"influence_capacity": sim.influence_capacity,
		"influence_upkeep": sim.influence_upkeep,
		"influence_net": sim.influence_net,
		"strait_income": sim.strait_income,
		"strait_breakdown": sim.strait_breakdown,
		"strait_policies": sim.strait_policies.duplicate(),
		"tech_spread_progress": sim.tech_spread_progress.duplicate(true),
		"monetary_standard": sim.monetary_standard,
		"monetary_stance": sim.monetary_stance,
		"gold_reserve": sim.gold_reserve,
		"silver_reserve": sim.silver_reserve,
		"reserve_ratio": sim.reserve_ratio,
		"currency_value": sim.currency_value,
		"inflation_rate": sim.inflation_rate,
		"forex_reserves": sim.forex_reserves.duplicate(),
		"forex_rates": sim.forex_rates.duplicate(),
		"forex_flows": sim.forex_flows.duplicate(),
		"currency_zones": sim.currency_zones.duplicate(true),
		"zone_seigniorage_income": sim.zone_seigniorage_income,
		"good_fulfillment": sim.good_fulfillment.duplicate(true),
		"stock_exchanges": sim.stock_exchanges.duplicate(true),
		"stock_listings": sim.stock_listings.duplicate(true),
		"stock_portfolio": sim.stock_portfolio.duplicate(true),
		"ai_companies": sim.ai_companies.duplicate(true),
		"stock_dividend_income": sim.stock_dividend_income,
		"market_shocks": sim.market_shocks.duplicate(true),
		"good_shortages": sim.good_shortages.duplicate(),
		"gdp": sim.gdp,
		"income": sim.income,
		"expenses": sim.expenses,
		"balance": sim.balance,
		"jobs": sim.jobs,
		"goods": sim.goods.duplicate(true),
		"market_access": sim.market_access.duplicate(),
		"isolated_regions": sim.isolated_regions.duplicate(),
		"market_connection_mode": sim.market_connection_mode.duplicate(),
		"capital_override": sim.capital_override,
		"market_capital_id": sim.market_capital_id,
		"capital_move_cooldown": sim.capital_move_cooldown,
		"market_capital_move_cooldown": sim.market_capital_move_cooldown,
		"building_profits": sim.building_profits.duplicate(true),
		"building_efficiencies": sim.building_efficiencies.duplicate(true),
		"building_shortage_penalties": sim.building_shortage_penalties.duplicate(true),
		"region_profits": sim.region_profits.duplicate(),
		"region_after_tax_profit": sim.region_after_tax_profit.duplicate(),
		"region_roi": sim.region_roi.duplicate(),
		"region_labor_factor": sim.region_labor_factor.duplicate(),
		"trade_flows": sim.trade_flows.duplicate(true),
		"trade_flows_prev": sim.trade_flows_prev.duplicate(true),
		"world_prices": sim.world_prices.duplicate(),
		"trade_capacity": sim.trade_capacity,
		"trade_used": sim.trade_used,
		"tariff_revenue": sim.tariff_revenue,
		"subvention_cost": sim.subvention_cost,
		"mapi_score": sim.mapi_score,
		"tax_waste_ratio": sim.tax_waste_ratio,
		"tax_waste_amount": sim.tax_waste_amount,
		"consumption_tax_revenue": sim.consumption_tax_revenue,
		"debt_interest": sim.debt_interest,
		"credit_limit": sim.credit_limit,
		"credit_limit_mult": sim.credit_limit_mult,
		"construction_points": sim.construction_points,
		"construction_gov_cp": sim.construction_gov_cp,
		"construction_gov_cp_used": sim.construction_gov_cp_used,
		"construction_priv_cp": sim.construction_priv_cp,
		"construction_efficiency": sim.construction_efficiency,
		"gov_dividend_income": sim.gov_dividend_income,
		"foreign_investment_income": sim.foreign_investment_income,
		"foreign_invest_income": sim.foreign_invest_income,
		"subject_tribute_income": sim.subject_tribute_income,
		"subject_tribute_received": sim.subject_tribute_received,
		"reparation_income": sim.reparation_income,
		"reparation_received": sim.reparation_received,
		"prestige_trade_income": sim.prestige_trade_income,
		"canal_income": sim.canal_income,
		"welfare_transfer": sim.welfare_transfer,
		"institution_jobs": sim.institution_jobs,
		"institution_wage_bill": sim.institution_wage_bill,
		"military_wage_bill": sim.military_wage_bill,
		"relief_cost": sim.relief_cost,
		"enterprise_tax_revenue": sim.enterprise_tax_revenue,
		"bullion_weekly_gold": sim.bullion_weekly_gold,
		"bullion_weekly_silver": sim.bullion_weekly_silver,
		"trade_balance_val": sim.trade_balance_val,
		"reserve_target": sim.reserve_target,
		"innovation_cap": sim.innovation_cap,
		"tech_spread": sim.tech_spread,
		"econ_ledger": sim.econ_ledger.duplicate(true),
		"manpower_pool": sim.manpower_pool,
		"conflict_state": sim.conflict.state,
		"military_accumulator": sim._mil_accum,
		"country_state": _build_country_state(sim),
		"weekly_economic_reference": sim.weekly_economic_reference,
		"pop_needs_demand": sim.pop_needs_demand,
		"pop_economy_summary": sim.pop_economy_summary,
		"event_cooldowns": sim.event_cooldowns,
		"credit_top_weeks": sim.credit_top_weeks,
		"legitimacy_boost": sim.legitimacy_boost,
		"investment_right_terms": sim.investment_right_terms,
		"bond_interest_domestic_paid": sim.bond_interest_domestic_paid,
		"trade_partners": sim.trade_partners,
		"shortage_warnings": sim.shortage_warnings,
		"authority_sources": sim.authority_sources,
		"gov_demand_injected": sim.gov_demand_injected,
		"state_labor": sim.state_labor,
		"pop_week_delta_m": sim.pop_week_delta_m,
		"pop_natural_delta_m": sim.pop_natural_delta_m,
		"ethnic_tension_avg": sim.ethnic_tension_avg,
	}.duplicate(true)


static func save_game(sim, path: String = "user://campaign.json", skip_validation: bool = false) -> bool:
	var snap: Dictionary = snapshot(sim)
	_sanitize_non_finite(snap, 0)
	# 与读档一致的迁移：科技前置闭包补齐（运行中可直接研究跳级科技，
	# 快照在迁移前会因前置缺失被校验拒绝）。
	close_tech_prereqs(snap)
	_sanitize_runtime_snapshot(sim, snap)
	if not skip_validation and not valid_save(sim, snap):
		# 写前校验：坏快照拒绝落盘，保留上一份可用存档不被 tmp 覆盖。
		var detail: String = (" [%s]" % last_validation_error) if last_validation_error != "" else ""
		sim.last_error = "存档快照未通过完整性校验%s，已放弃写入（原存档保留）。" % detail
		return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		sim.last_error = "存档文件无法写入。"
		return false
	file.store_string(JSON.stringify(snap))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(path + ".tmp")
		sim.last_error = "存档写入失败（%d）。" % write_error
		return false
	var error := DirAccess.rename_absolute(path + ".tmp", path)
	if error != OK:
		sim.last_error = "存档写入失败（%d）。" % error
	return error == OK


static func _complete_async_save(sim = null) -> String:
	_async_task_id = -1
	_async_save_in_flight = false
	var code: int = int(_async_result_box[0])
	if code == OK:
		_async_last_error = ""
		return ""
	_async_last_error = "存档写入失败（%d）。" % code
	if sim != null:
		sim.last_error = _async_last_error
	return _async_last_error


static func poll_async_save(sim = null) -> String:
	if _async_task_id < 0 or not WorkerThreadPool.is_task_completed(_async_task_id):
		return ""
	WorkerThreadPool.wait_for_task_completion(_async_task_id)
	return _complete_async_save(sim)


static func flush_async_save() -> void:
	if _async_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_async_task_id)
		_complete_async_save()


static func save_game_async(sim, path: String = "user://autosave.json", _skip_validation: bool = true) -> bool:
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):
		_async_last_error = "存档目录不存在。"
		sim.last_error = _async_last_error
		return false
	if _async_save_in_flight:
		return true
	if _async_task_id >= 0:
		var pending_error: String = poll_async_save(sim)
		if pending_error != "":
			return false
	_async_last_error = ""
	_async_result_box = [OK]
	var snap: Dictionary = snapshot(sim)
	close_tech_prereqs(snap)
	_sanitize_non_finite(snap, 0)
	_sanitize_runtime_snapshot(sim, snap)
	_async_save_in_flight = true
	_async_task_id = WorkerThreadPool.add_task(func() -> void:
		var json_str: String = JSON.stringify(snap)
		var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
		if f == null:
			_async_result_box[0] = ERR_CANT_OPEN
			return
		f.store_string(json_str)
		f.flush()
		var write_error: Error = f.get_error()
		f.close()
		if write_error != OK:
			DirAccess.remove_absolute(path + ".tmp")
			_async_result_box[0] = write_error
			return
		var rename_error: Error = DirAccess.rename_absolute(path + ".tmp", path)
		if rename_error != OK:
			DirAccess.remove_absolute(path + ".tmp")
		_async_result_box[0] = rename_error
	)
	return true


# 写前轻度清洗：消除运行态浮点边界漂移与已吞并/已失效的陈旧引用，
# 绝不放宽读档 valid_save 对外部损坏/篡改文件的严格防御。
static func _sanitize_runtime_snapshot(sim, snap: Dictionary) -> void:
	if not (snap is Dictionary):
		return
	var pl: String = str(snap.get("player", ""))
	var owners: Dictionary = snap.get("owners", {}) if snap.get("owners", {}) is Dictionary else {}
	var blds: Dictionary = snap.get("buildings", {}) if snap.get("buildings", {}) is Dictionary else {}
	# 1) 标量浮点边界轻度夹紧（防止单周未结算瞬时越界）
	snap["authority"] = clampf(float(snap.get("authority", 0.0)), 0.0, 100.0)
	snap["influence"] = clampf(float(snap.get("influence", 0.0)), 0.0, 100.0)
	snap["literacy"] = clampf(float(snap.get("literacy", 0.0)), 0.0, 100.0)
	snap["sol"] = clampf(float(snap.get("sol", 10.0)), 1.0, 35.0)
	snap["infamy"] = clampf(float(snap.get("infamy", 0.0)), 0.0, 200.0)
	snap["investment_pool"] = maxf(0.0, float(snap.get("investment_pool", 0.0)))
	snap["bureaucracy"] = maxf(0.0, float(snap.get("bureaucracy", 0.0)))
	snap["bureaucracy_upkeep"] = maxf(0.0, float(snap.get("bureaucracy_upkeep", 0.0)))
	snap["convoys"] = maxf(0.0, float(snap.get("convoys", 0.0)))
	snap["convoys_used"] = maxf(0.0, float(snap.get("convoys_used", 0.0)))
	snap["currency_value"] = clampf(float(snap.get("currency_value", 1.0)), 0.3, 2.0)
	snap["inflation_rate"] = clampf(float(snap.get("inflation_rate", 0.0)), -0.2, 1.0)
	snap["reform_enactment_bonus"] = clampf(float(snap.get("reform_enactment_bonus", 0.0)), -50.0, 50.0)
	snap["stock_dividend_income"] = maxf(0.0, float(snap.get("stock_dividend_income", 0.0)))
	snap["subsidy_cost"] = maxf(0.0, float(snap.get("subsidy_cost", 0.0)))
	if str(snap.get("reform", "")) == "":
		snap["reform_progress"] = 0.0
		snap["reform_stage"] = 0
		snap["reform_stalls"] = 0
	else:
		var r_id: String = str(snap.get("reform", ""))
		var r_max: float = maxf(PoliticsEngine.law_stage_weeks(r_id) + 9.0, float(Data.LAWS.get(r_id, {}).get("weeks", 18)) * 1.55)
		snap["reform_progress"] = clampf(float(snap.get("reform_progress", 0.0)), 0.0, r_max - 0.01)
	if str(snap.get("research", "")) == "":
		snap["research_progress"] = 0.0
	else:
		var t_id: String = str(snap.get("research", ""))
		var t_max: float = sim.tech_effective_cost(t_id) * 1.14 if (sim != null and sim.has_method("tech_effective_cost")) else 1e7
		snap["research_progress"] = clampf(float(snap.get("research_progress", 0.0)), 0.0, maxf(1.0, t_max - 0.01))
	# 2) 清理已吞并州的外资记录、失效殖民地与陈旧区域索引
	if snap.get("foreign_investments", {}) is Dictionary:
		var fi: Dictionary = snap.foreign_investments
		for fi_rid in fi.keys():
			if str(owners.get(fi_rid, "")) == pl:
				fi.erase(fi_rid)
	if snap.get("colonies", {}) is Dictionary and sim != null:
		var cols: Dictionary = snap.colonies
		for c_rid in cols.keys():
			if not sim.is_colonizable_owner(str(owners.get(c_rid, ""))):
				cols.erase(c_rid)
			else:
				cols[c_rid] = clampf(float(cols[c_rid]), 0.0, 100.0)
	for reg_dict_k in ["private_levels", "foreign_capital", "subsidized_buildings", "building_loss_weeks", "region_pops", "production_methods", "region_decrees"]:
		if snap.get(reg_dict_k, {}) is Dictionary:
			var rd: Dictionary = snap[reg_dict_k]
			for r_k in rd.keys():
				if not blds.has(r_k):
					rd.erase(r_k)
	# 夹紧私营/外资持股上限不超过总建筑等级
	if snap.get("private_levels", {}) is Dictionary:
		for p_rid in snap.private_levels:
			if snap.private_levels[p_rid] is Dictionary and blds.get(p_rid) is Dictionary:
				for p_bid in snap.private_levels[p_rid].keys():
					var cap_lv: int = int(blds[p_rid].get(p_bid, 0))
					snap.private_levels[p_rid][p_bid] = clampi(int(snap.private_levels[p_rid][p_bid]), 0, maxi(0, cap_lv))
	if snap.get("foreign_capital", {}) is Dictionary:
		for f_rid in snap.foreign_capital:
			if snap.foreign_capital[f_rid] is Dictionary and blds.get(f_rid) is Dictionary:
				for f_bid in snap.foreign_capital[f_rid].keys():
					if not (snap.foreign_capital[f_rid][f_bid] is Dictionary):
						continue
					var cap_f: int = maxi(0, int(blds[f_rid].get(f_bid, 0)) - int(snap.get("private_levels", {}).get(f_rid, {}).get(f_bid, 0)))
					var rem_f: int = cap_f
					for f_cid in snap.foreign_capital[f_rid][f_bid].keys():
						var want_f: int = clampi(int(snap.foreign_capital[f_rid][f_bid][f_cid]), 0, rem_f)
						snap.foreign_capital[f_rid][f_bid][f_cid] = want_f
						rem_f -= want_f
	# 3) 夹紧关系/满意度/繁荣度/杠杆/激进运动/短缺/队列/历史与 AI 账本边界
	if snap.get("relations", {}) is Dictionary:
		for rk in snap.relations:
			snap.relations[rk] = clampf(float(snap.relations[rk]), -100.0, 100.0)
	if snap.get("group_approval", {}) is Dictionary:
		for gk in snap.group_approval:
			snap.group_approval[gk] = clampf(float(snap.group_approval[gk]), -100.0, 100.0)
	for pct_dk in ["company_prosperity", "country_leverage", "subject_liberty_desire", "movement_activism", "colonial_tension"]:
		if snap.get(pct_dk, {}) is Dictionary:
			for pk in snap[pct_dk]:
				snap[pct_dk][pk] = clampf(float(snap[pct_dk][pk]), 0.0, 100.0)
	if snap.get("good_shortages", {}) is Dictionary:
		for sk in snap.good_shortages:
			snap.good_shortages[sk] = clampf(float(snap.good_shortages[sk]), 0.0, 1.0)
	if snap.get("queue", []) is Array:
		var clean_q: Array = []
		for q_it in snap.queue:
			if not (q_it is Dictionary) or not blds.has(str(q_it.get("region", ""))):
				continue
			var qbid: String = str(q_it.get("building", ""))
			if not Data.BUILDINGS.has(qbid):
				continue
			var bw: float = float(Data.BUILDINGS[qbid].weeks)
			q_it["weeks"] = bw
			q_it["progress"] = clampf(float(q_it.get("progress", 0.0)), 0.0, maxf(0.0, bw - 0.001))
			if q_it.has("cp_cost") or q_it.has("cp_done"):
				var cc: float = maxf(0.0, float(q_it.get("cp_cost", 0.0)))
				q_it["cp_cost"] = cc
				q_it["cp_done"] = clampf(float(q_it.get("cp_done", 0.0)), 0.0, cc)
			clean_q.append(q_it)
			if clean_q.size() >= 64:
				break
		snap["queue"] = clean_q
	if snap.get("history", []) is Array and snap.history.size() > 5200:
		snap["history"] = snap.history.slice(snap.history.size() - 5200)
	if snap.get("population_history", []) is Array and snap.population_history.size() > 5200:
		snap["population_history"] = snap.population_history.slice(snap.population_history.size() - 5200)
	if snap.get("sol_history", []) is Array and snap.sol_history.size() > 5200:
		snap["sol_history"] = snap.sol_history.slice(snap.sol_history.size() - 5200)
	if snap.get("currency_history", []) is Array and snap.currency_history.size() > 5200:
		snap["currency_history"] = snap.currency_history.slice(snap.currency_history.size() - 5200)
	if snap.get("forex_history", {}) is Dictionary:
		for fcode_s in snap.forex_history.keys():
			if snap.forex_history[fcode_s] is Array and snap.forex_history[fcode_s].size() > 5200:
				snap.forex_history[fcode_s] = snap.forex_history[fcode_s].slice(snap.forex_history[fcode_s].size() - 5200)
	if snap.get("journal", []) is Array and snap.journal.size() > 60:
		snap["journal"] = snap.journal.slice(snap.journal.size() - 60)
	if snap.get("ai_ledgers", {}) is Dictionary:
		for alc in snap.ai_ledgers:
			if snap.ai_ledgers[alc] is Dictionary:
				for lk in ["treasury", "debt"]:
					if snap.ai_ledgers[alc].has(lk):
						snap.ai_ledgers[alc][lk] = clampf(float(snap.ai_ledgers[alc][lk]), 0.0, 1e12)


# 递归清洗快照中的非有限浮点（NaN/inf→0.0）：任何经济/军事除零污染一旦进入快照，
# 若不清洗会让存档永久无法通过读档校验（旧档还会被原子覆盖一并报废）。
static func _sanitize_non_finite(node, depth: int) -> void:
	if depth > 8:
		return
	if node is Dictionary:
		for k in node.keys():
			var v = node[k]
			if v is float and not is_finite(v):
				node[k] = 0.0
			elif v is Dictionary or v is Array:
				_sanitize_non_finite(v, depth + 1)
	elif node is Array:
		for i in range(node.size()):
			var v2 = node[i]
			if v2 is float and not is_finite(v2):
				node[i] = 0.0
			elif v2 is Dictionary or v2 is Array:
				_sanitize_non_finite(v2, depth + 1)


# 存档迁移：旧存档的科技集合可能缺少本版新增的前置链，按依赖闭包补齐；
# 若在研课题的前置不满足则退回待选状态。保证 valid_save 的依赖不变式仍成立。
static func close_tech_prereqs(saved) -> void:
	if not saved is Dictionary or not (saved.get("completed_tech", null) is Array):
		return
	var have: Dictionary = {}
	for t in saved.completed_tech:
		have[str(t)] = true
	var guard: int = 0
	var changed: bool = true
	while changed and guard < 64:
		guard += 1
		changed = false
		for t2 in saved.completed_tech.duplicate():
			var spec_t: Dictionary = Data.TECHS.get(str(t2), {})
			if spec_t.is_empty():
				continue
			var reqs_t: Array = spec_t.get("reqs", [])
			if not (reqs_t is Array):
				reqs_t = []
			if reqs_t.is_empty() and str(spec_t.get("requires", "")) != "":
				reqs_t = [str(spec_t.requires)]
			for p in reqs_t:
				var ps: String = str(p)
				if ps != "" and not have.has(ps) and Data.TECHS.has(ps):
					saved.completed_tech.append(ps)
					have[ps] = true
					changed = true
	var active: String = str(saved.get("research", ""))
	if active != "":
		var aspec: Dictionary = Data.TECHS.get(active, {})
		var areqs: Array = aspec.get("reqs", [])
		for p2 in areqs:
			if str(p2) != "" and not have.has(str(p2)):
				saved["research"] = ""
				saved["research_progress"] = 0.0
				break
	if saved.has("research_queue") and saved.research_queue is Array:
		var clean_q: Array = []
		var seen_q: Dictionary = {}
		for qv in saved.research_queue:
			var qs: String = str(qv)
			if qs != "" and Data.TECHS.has(qs) and not have.has(qs) and qs != str(saved.get("research", "")) and not seen_q.has(qs):
				seen_q[qs] = true
				clean_q.append(qs)
		saved["research_queue"] = clean_q


static func load_game(sim, path: String = "user://campaign.json") -> bool:
	sim.last_error = "没有找到有效存档。"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4000000:
		return false
	var saved = JSON.parse_string(file.get_as_text())
	file.close()
	if saved is Dictionary:
		close_tech_prereqs(saved)
	if saved is Dictionary and sim.countries.is_empty():
		var init_cid: String = str(saved.get("player", "USA"))
		sim.reset(init_cid if Data.get_world_meta().countries.has(init_cid) else "USA")
	if not valid_save(sim, saved):
		# 版本不匹配与数据损坏分别提示：旧档报版本号，畸形档报损坏，
		# 不再统一显示"没有找到有效存档"让玩家误以为文件丢了。
		if saved is Dictionary and saved.has("version") and int(saved.version) != SAVE_VERSION:
			sim.last_error = "存档版本不匹配（存档 v%d，当前 v%d），无法读取。" % [int(saved.version), SAVE_VERSION]
		elif saved is Dictionary:
			sim.last_error = "存档数据校验失败：文件存在但内容损坏或不完整。"
		return false
	_normalize_loaded_ints(saved)
	sim.reset(str(saved.player))
	var base_meta: Dictionary = Data.get_world_meta()
	sim.initial_owners = {}
	for r_item in base_meta.regions:
		sim.initial_owners[r_item.id] = r_item.owner
		if sim.regions_meta.has(r_item.id):
			sim.regions_meta[r_item.id]["population"] = r_item.population
			sim.regions_meta[r_item.id]["arable_land"] = int(r_item.get("arable_land", 25))
			sim.regions_meta[r_item.id]["grain_crop"] = str(r_item.get("grain_crop", "farm"))
			sim.regions_meta[r_item.id]["resources"] = r_item.get("resources", {}).duplicate(true)
			sim.regions_meta[r_item.id]["center"] = r_item.center.duplicate()
			sim.regions_meta[r_item.id]["neighbors"] = r_item.get("neighbors", []).duplicate()
	for prev_split_id in sim.region_splits:
		sim.regions_meta.erase(prev_split_id)
	sim._claimed_milestones = {}
	for key in snapshot(sim):
		if key not in ["version", "conflict_state", "claimed_milestones", "subject_overrides", "subject_type_overrides", "country_laws_overrides", "country_state", "military_accumulator"] and saved.has(key):
			sim.set(key, saved[key])
	if not saved.has("construction_gov_cp_used"):
		sim.construction_gov_cp_used = 0.0
	sim.capital_move_cooldown = maxi(0, int(sim.capital_move_cooldown))
	sim.market_capital_move_cooldown = maxi(0, int(sim.market_capital_move_cooldown))
	if not (sim.market_connection_mode is Dictionary):
		sim.market_connection_mode = {}
	if sim.capital_override != "" and sim.countries.has(sim.player) and sim.countries[sim.player] is Dictionary:
		sim.countries[sim.player]["default_region"] = sim.capital_region()
	if not (sim.election is Dictionary):
		sim.election = {}
	if not (sim.strait_policies is Dictionary):
		sim.strait_policies = {}
	for ek_def in [["active", false], ["weeks_left", 0], ["next_week", 208], ["momentum", {}], ["last_winner", ""], ["last_votes", {}], ["mandate_party", ""], ["mandate_weeks", 0]]:
		if not sim.election.has(ek_def[0]):
			sim.election[ek_def[0]] = ek_def[1]
	# Resolve nested region_splits in dependency order until convergence
	var pending_splits: Array = sim.region_splits.keys()
	for _pass in range(maxi(1, pending_splits.size())):
		var next_pending: Array = []
		var progressed := false
		for sp_id in pending_splits:
			var sp: Dictionary = sim.region_splits[sp_id]
			var pid: String = str(sp.get("parent", ""))
			if not sim.regions_meta.has(pid):
				next_pending.append(sp_id)
				continue
			progressed = true
			var pm: Dictionary = sim.regions_meta[pid]
			var is_tp_split: bool = (str(sp.get("mode", "")) == "treaty_port" or str(sp.get("axis", "")) == "tp")
			var ch_share: float = clampf(float(sp.get("ratio", 0.05 if is_tp_split else 0.5)), 0.005, 0.8)
			var pa_share: float = 1.0 - ch_share
			var orig_p: float = maxf(0.02, float(pm.get("population", 0.1)))
			var orig_a: int = maxi(2, int(pm.get("arable_land", 25)))
			var cm: Dictionary = pm.duplicate(true)
			cm["id"] = sp_id
			cm["name"] = str(sp.get("label", sp_id))
			cm["parent_state"] = str(pm.get("parent_state", pid))
			cm["population"] = maxf(0.01, orig_p * ch_share)
			cm["arable_land"] = maxi(1, int(round(float(orig_a) * ch_share)))
			if is_tp_split:
				cm["is_treaty_port"] = true
				cm["treaty_port_name"] = str(sp.get("port_name", cm["name"]))
				cm["treaty_port_host"] = str(sp.get("host_cid", ""))
				cm["base_name"] = cm["treaty_port_name"]
				cm["coastal"] = true
				cm["resource"] = "港口"
				var sc_tp: Array = pm.get("center", [0.0, 0.0])
				var atlas_pid_tp: String = str(sp.get("atlas_pid", pid))
				var pidx_tp: int = int(sp.get("prov_idx", -1))
				if pidx_tp >= 0 and ProvinceAtlas.has_region(atlas_pid_tp):
					var tp_pick: Dictionary = ProvinceAtlas.pick_treaty_port_province(atlas_pid_tp, [], pidx_tp)
					if not tp_pick.is_empty():
						var cgeo_tp: Vector2 = tp_pick.get("center_geo", Vector2.ZERO)
						cm["center"] = [cgeo_tp.x, cgeo_tp.y]
					else:
						cm["center"] = [float(sc_tp[0]), float(sc_tp[1])]
				else:
					cm["center"] = [float(sc_tp[0]), float(sc_tp[1])]
			else:
				var sc: Array = pm.get("center", [0.0, 0.0])
				var cx: float = float(sc[0]) if sc.size() >= 1 else 0.0
				var cy: float = float(sc[1]) if sc.size() >= 2 else 0.0
				var dx: float = 0.65 if str(sp.get("axis", "ns")) == "ew" else 0.0
				var dy: float = 0.45 if str(sp.get("axis", "ns")) == "ns" else 0.0
				cm["center"] = [cx + dx, cy - dy]
				pm["center"] = [cx - dx, cy + dy]
			pm["population"] = maxf(0.01, orig_p * pa_share)
			pm["arable_land"] = maxi(1, orig_a - int(cm["arable_land"]))
			var pn: Array = pm.get("neighbors", [])
			if not (sp_id in pn):
				pn.append(sp_id)
			var cn: Array = cm.get("neighbors", [])
			if not (pid in cn):
				cn.append(pid)
			cm["neighbors"] = cn
			sim.regions_meta[sp_id] = cm
		if next_pending.is_empty() or not progressed:
			break
		pending_splits = next_pending
	if sim.merged_regions is Dictionary and not sim.merged_regions.is_empty():
		for abs_rid_raw in sim.merged_regions:
			var abs_rid: String = str(abs_rid_raw)
			var keep_rid: String = str(sim.merged_regions[abs_rid_raw])
			if abs_rid != "" and keep_rid != "" and abs_rid != keep_rid and sim.regions_meta.has(abs_rid) and sim.regions_meta.has(keep_rid):
				sim._merge_region_metadata_only(keep_rid, abs_rid)
	# M1：以 region_pops.pop_m 为人口权威，恢复后回写 regions_meta.population（消除读档后季度移民漂移）
	for rid_pop in sim.region_pops:
		if sim.regions_meta.has(rid_pop) and sim.region_pops[rid_pop] is Dictionary and sim.region_pops[rid_pop].has("pop_m"):
			sim.regions_meta[rid_pop]["population"] = maxf(0.001, float(sim.region_pops[rid_pop]["pop_m"]))
	sim._mil_accum = saved.get("military_accumulator", sim._mil_accum).duplicate()
	# 恢复 AI 历史大势带来的国号与列强承认状态（存储于 ai_ledgers.diplo.hist_done，不破坏既有 schema）
	var pru_hd: Dictionary = sim.ai_ledgers.get("PRU", {}).get("diplo", {}).get("hist_done", {})
	if sim.countries.has("PRU"):
		if bool(pru_hd.get("german_empire", false)):
			sim.countries["PRU"]["name"] = "德意志帝国"
		elif bool(pru_hd.get("north_german_fed", false)):
			sim.countries["PRU"]["name"] = "北德意志邦联"
	var sar_hd: Dictionary = sim.ai_ledgers.get("SAR", {}).get("diplo", {}).get("hist_done", {})
	if sim.countries.has("SAR") and bool(sar_hd.get("kingdom_of_italy", false)):
		sim.countries["SAR"]["name"] = "意大利王国"
	var jap_hd: Dictionary = sim.ai_ledgers.get("JAP", {}).get("diplo", {}).get("hist_done", {})
	if sim.countries.has("JAP") and bool(jap_hd.get("meiji_restoration", false)):
		sim.countries["JAP"]["name"] = "大日本帝国"
		sim.countries["JAP"]["recognized"] = true
	for dcid_raw in sim.dynamic_countries:
		var dcid: String = str(dcid_raw)
		var dmeta = sim.dynamic_countries[dcid_raw]
		if dcid != "" and dmeta is Dictionary:
			sim.countries[dcid] = dmeta.duplicate(true)
	for cid in saved.get("country_state", {}):
		if sim.countries.has(cid):
			for field in saved.country_state[cid]:
				var value = saved.country_state[cid][field]
				sim.countries[cid][field] = int(value) if field in ["army", "navy", "tech_tier"] else float(value)
	sim.conflict.state = saved.conflict_state
	sim.conflict.set_display_names(sim.countries, sim.regions_meta)
	var base_countries: Dictionary = base_meta.countries
	var active_owner_set: Dictionary = {}
	for r_own in sim.owners.values():
		active_owner_set[str(r_own)] = true
	for cid in base_countries:
		if sim.countries.has(cid):
			sim.countries[cid]["subject_of"] = str(base_countries[cid].get("subject_of", ""))
			sim.countries[cid]["subject_type"] = str(base_countries[cid].get("subject_type", ""))
			sim.countries[cid]["laws"] = Array(base_countries[cid].get("laws", [])).duplicate()
			sim.countries[cid]["government"] = str(base_countries[cid].get("government", ""))
			sim.countries[cid].erase("slavery_banned")
			sim.countries[cid]["extinct"] = (cid != sim.player and not active_owner_set.has(cid))
	for dcid2 in sim.dynamic_countries:
		var dc_s: String = str(dcid2)
		if sim.countries.has(dc_s):
			sim.countries[dc_s]["extinct"] = (dc_s != sim.player and not active_owner_set.has(dc_s))
	var laws_ov: Dictionary = saved.get("country_laws_overrides", {})
	for cid in laws_ov:
		if sim.countries.has(cid) and laws_ov[cid] is Dictionary:
			var ov_rec: Dictionary = laws_ov[cid]
			if ov_rec.has("laws"):
				sim.countries[cid]["laws"] = Array(ov_rec["laws"]).duplicate()
			if ov_rec.has("government"):
				sim.countries[cid]["government"] = str(ov_rec["government"])
			if bool(ov_rec.get("slavery_banned", false)):
				sim.countries[cid]["slavery_banned"] = true
	var sub_ov: Dictionary = saved.get("subject_overrides", {})
	for cid in sub_ov:
		if sim.countries.has(cid):
			sim.countries[cid]["subject_of"] = str(sub_ov[cid])
	var stype_ov: Dictionary = saved.get("subject_type_overrides", {})
	for cid in stype_ov:
		if sim.countries.has(cid):
			sim.countries[cid]["subject_type"] = str(stype_ov[cid])
	for sub_cid in sim.subject_autonomy:
		if sim.countries.has(sub_cid):
			sim.countries[sub_cid]["subject_type"] = DiplomacyEngine.subject_type_for_tier(int(sim.subject_autonomy[sub_cid]))
	DiplomacyEngine.sync_dynamic_country_names(sim)
	for mk in saved.get("claimed_milestones", {}):
		if bool(saved["claimed_milestones"][mk]):
			sim._claimed_milestones[str(mk)] = true
	for cid in sim.treaty_ports:
		sim._claimed_milestones["tp_" + str(cid)] = true
	for cid_comp in sim.companies:
		if float(sim.company_prosperity.get(cid_comp, 0.0)) >= 75.0:
			sim._claimed_milestones["pg_" + str(cid_comp)] = true
	if sim.recognized_override and sim.countries.has(sim.player):
		sim.countries[sim.player]["recognized"] = true
	var keep_loy: float = sim.loyalists
	var keep_rad: float = sim.radicals
	var keep_lit: float = sim.literacy
	sim.world_state_rev += 1
	sim.topology_rev += 1
	# Clear stale reset() caches so loaded state takes effect immediately
	sim._cached_clout_key = ""
	sim._tech_mod_cache = {}
	sim._tech_mod_cache_n = -1
	sim._cached_date_day = -1
	sim._cached_cold_day = -1
	if not saved.has("pop_needs_demand"):
		sim.pop_needs_demand = {}
		PopEngine.step_pops(sim, true)
		sim.loyalists = keep_loy
		sim.radicals = keep_rad
		sim.literacy = keep_lit
	if not saved.has("manpower_pool"):
		sim.manpower_pool = sim.population * 20000.0
	if saved.has("goods"):
		# 新存档已含全部派生市场状态：直接恢复，避免重算引入漂移；仅刷新排名/影响力与集团势力。
		DiplomacyEngine.refresh_world_prestige_and_ranks(sim)
		DiplomacyEngine.refresh_influence(sim)
		sim._recompute_group_clouts()
		sim._recalc_clean_sig = sim._current_recalc_sig()
	else:
		sim.recalculate(false, true)
		sim._recompute_group_clouts()
	if str(sim.conflict.state.get("phase", "")) == "settlement":
		sim.pending_treaty = sim.build_play_treaty()
	PoliticsEngine.sync_heir_state(sim, false)
	PoliticsEngine.refresh_parties(sim)
	# 机构等级与当前法律集同步（clamp 到法定上限）：旧存档/畸形存档可能带着
	# 超过现行法律允许的机构等级，读档不修正会每周空烧机构经费。
	PoliticsEngine.sync_institutions_to_laws(sim, false)
	if sim.stock_exchanges.is_empty():
		FinanceEngine.init_exchanges_and_markets(sim)
	sim.sync_player_country_mirror()
	sim.last_error = ""
	return true


static func _normalize_loaded_ints(saved: Dictionary) -> void:
	for region in saved.buildings.values():
		for building in region:
			region[building] = int(region[building])
	for region in saved.private_levels.values():
		for building in region:
			region[building] = int(region[building])
	for fc_region in saved.get("foreign_capital", {}).values():
		for fc_owners in fc_region.values():
			for fc_cid in fc_owners:
				fc_owners[fc_cid] = int(fc_owners[fc_cid])
	for key in saved.relations:
		saved.relations[key] = int(saved.relations[key])
	for key in saved.group_approval:
		saved.group_approval[key] = int(saved.group_approval[key])
	for key in saved.tariffs:
		saved.tariffs[key] = int(saved.tariffs[key])
	for key in saved.subventions:
		saved.subventions[key] = int(saved.subventions[key])
	for key in saved.subject_autonomy:
		saved.subject_autonomy[key] = int(saved.subject_autonomy[key])
	for key in saved.ig_stance:
		saved.ig_stance[key] = int(saved.ig_stance[key])
	for key in saved.institution_levels:
		saved.institution_levels[key] = int(saved.institution_levels[key])
	if saved.has("monetary_stance"):
		saved["monetary_stance"] = int(saved["monetary_stance"])
	for key in saved.war_reparations:
		saved.war_reparations[key]["weeks"] = int(saved.war_reparations[key].get("weeks", 0))
	for tp_key in saved.get("treaty_payments", {}):
		if saved.treaty_payments[tp_key] is Dictionary:
			saved.treaty_payments[tp_key]["weeks_left"] = int(saved.treaty_payments[tp_key].get("weeks_left", 0))
	for region in saved.foreign_investments.values():
		for building in region:
			region[building] = int(region[building])
	for project in saved.queue:
		project.progress = float(project.progress)
		project.weeks = int(project.weeks)
		if project.has("cp_cost"):
			project["cp_cost"] = float(project["cp_cost"])
		if project.has("cp_done"):
			project["cp_done"] = float(project["cp_done"])
		if project.has("cost"):
			project["cost"] = float(project["cost"])
	for key in saved.get("expulsions", {}):
		saved.expulsions[key] = int(saved.expulsions[key])
	for key in saved.get("event_cooldowns", {}):
		saved.event_cooldowns[key] = int(saved.event_cooldowns[key])
	for key in saved.get("investment_right_terms", {}):
		saved.investment_right_terms[key] = int(saved.investment_right_terms[key])
	if saved.has("credit_top_weeks"):
		saved["credit_top_weeks"] = int(saved["credit_top_weeks"])
	for key in saved.get("obligations", {}):
		saved.obligations[key] = int(saved.obligations[key])
	for key in saved.get("truces", {}):
		saved.truces[key] = int(saved.truces[key])
	for cmd_id in saved.get("commanders", {}):
		var cmd: Dictionary = saved.commanders[cmd_id]
		if cmd.has("rank"):
			cmd["rank"] = int(cmd["rank"])
	for a in saved.get("armies", []):
		if a is Dictionary and a.get("units") is Dictionary:
			for u in a.units:
				a.units[u] = int(a.units[u])
	for f in saved.get("fleets", []):
		if f is Dictionary and f.get("units") is Dictionary:
			for u in f.units:
				f.units[u] = int(f.units[u])
	for b in saved.get("battles", []):
		if b is Dictionary:
			for bk in ["att_cas", "def_cas", "weeks", "width"]:
				if b.has(bk):
					b[bk] = int(b[bk])
	for wk_k in ["gov_wage_level", "mil_wage_level"]:
		if saved.has(wk_k):
			saved[wk_k] = int(saved[wk_k])
	for di_k in saved.get("declared_interests", {}):
		saved.declared_interests[di_k] = int(saved.declared_interests[di_k])
	for cs_rid in saved.get("colony_states", {}):
		if saved.colony_states[cs_rid] is Dictionary:
			for csk in ["total_provinces", "claimed_provinces"]:
				if saved.colony_states[cs_rid].has(csk):
					saved.colony_states[cs_rid][csk] = int(saved.colony_states[cs_rid][csk])
	for sb_rid in saved.get("subsidized_buildings", {}):
		if saved.subsidized_buildings[sb_rid] is Dictionary:
			for sb_bid in saved.subsidized_buildings[sb_rid]:
				saved.subsidized_buildings[sb_rid][sb_bid] = bool(saved.subsidized_buildings[sb_rid][sb_bid])
	for ex_id in saved.get("stock_exchanges", {}):
		if saved.stock_exchanges[ex_id] is Dictionary:
			for ex_k in ["founded_year", "founded_week", "tier", "prestige", "volume_wk"]:
				if saved.stock_exchanges[ex_id].has(ex_k):
					saved.stock_exchanges[ex_id][ex_k] = int(saved.stock_exchanges[ex_id][ex_k])
	for tid_s in saved.get("stock_listings", {}):
		if saved.stock_listings[tid_s] is Dictionary:
			for lk in ["total_shares", "public_float", "state_shares", "ipo_week"]:
				if saved.stock_listings[tid_s].has(lk):
					saved.stock_listings[tid_s][lk] = int(saved.stock_listings[tid_s][lk])
	for tid_p in saved.get("stock_portfolio", {}):
		if saved.stock_portfolio[tid_p] is Dictionary and saved.stock_portfolio[tid_p].has("shares"):
			saved.stock_portfolio[tid_p]["shares"] = int(saved.stock_portfolio[tid_p]["shares"])
	if saved.get("election") is Dictionary:
		for ek in ["weeks_left", "next_week", "mandate_weeks"]:
			if saved.election.has(ek):
				saved.election[ek] = int(saved.election[ek])
	if saved.get("parties") is Array:
		for pt in saved.parties:
			if pt is Dictionary and pt.has("clout"):
				pt["clout"] = int(pt["clout"])
	if saved.get("ruler") is Dictionary:
		for rk_i in ["age", "leg_mod"]:
			if saved.ruler.has(rk_i):
				saved.ruler[rk_i] = int(saved.ruler[rk_i])
	if saved.get("heir") is Dictionary:
		for hk_i in ["age", "leg_mod"]:
			if saved.heir.has(hk_i):
				saved.heir[hk_i] = int(saved.heir[hk_i])
	for igk in saved.get("ig_leaders", {}):
		if saved.ig_leaders[igk] is Dictionary and saved.ig_leaders[igk].has("age"):
			saved.ig_leaders[igk]["age"] = int(saved.ig_leaders[igk]["age"])
	for cmd_id2 in saved.get("commanders", {}):
		if saved.commanders[cmd_id2] is Dictionary and saved.commanders[cmd_id2].has("age"):
			saved.commanders[cmd_id2]["age"] = int(saved.commanders[cmd_id2]["age"])


static func _migrate_optional_fields(saved: Dictionary) -> void:
	if not saved.has("bond_debt"):
		saved["bond_debt"] = 0.0
	if not saved.has("bond_holders"):
		saved["bond_holders"] = {}
	if not saved.has("initial_owners"):
		var initial: Dictionary = {}
		for region in Data.get_world_meta().regions:
			initial[str(region.id)] = str(region.owner)
		saved["initial_owners"] = initial
	var initial: Dictionary = saved.initial_owners
	var splits: Dictionary = saved.get("region_splits", {})
	for _pass in range(maxi(1, splits.size())):
		var changed := false
		for split_id in splits:
			if initial.has(str(split_id)):
				continue
			var split: Dictionary = splits[split_id]
			var parent: String = str(split.get("parent", ""))
			var original: String = str(split.get("host_cid", initial.get(parent, "")))
			if original != "":
				initial[str(split_id)] = original
				changed = true
		if not changed:
			break


static func valid_save(sim, saved) -> bool:
	last_validation_error = ""
	if not saved is Dictionary or saved.get("version") != SAVE_VERSION:
		last_validation_error = "version"
		return false
	_migrate_optional_fields(saved)
	var schema := _get_schema_types(sim)
	for key in schema:
		if not saved.has(key):
			# play_wargoals 为后加字段：旧版本存档缺少时保持空清单即可，无需迁移版本号。
			if key in _DERIVED_OPTIONAL or key == "pop_needs_demand" or key == "pop_economy_summary" or key == "weekly_economic_reference" or key == "country_state" or key == "military_accumulator" or key == "good_shortages" or key == "foreign_capital" or key == "play_wargoals" or key == "recruitment" or key == "currency_history" or key == "forex_history" or key == "canal_breakdown" or key == "bond_debt" or key == "bond_holders" or key == "ai_ledgers" or key == "institution_built" or key == "institution_build_queue" or key == "construction_gov_cp_used":
				continue
			last_validation_error = "missing:" + str(key)
			return false
		var expected: int = schema[key]
		if expected in [TYPE_INT, TYPE_FLOAT]:
			if typeof(saved[key]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(saved[key])) or absf(saved[key]) > 1e100:
				last_validation_error = "num:" + str(key)
				return false
			if expected == TYPE_INT and (absf(saved[key]) > 1e12 or saved[key] != int(saved[key])):
				last_validation_error = "int:" + str(key)
				return false
		elif typeof(saved[key]) != expected:
			last_validation_error = "type:" + str(key)
			return false
	if not _valid_dynamic_countries(saved):
		last_validation_error = "dynamic_countries"
		return false
	if not _valid_scalars(sim, saved):
		last_validation_error = "scalars"
		return false
	if not _valid_derived_market(sim, saved):
		last_validation_error = "derived_market"
		return false
	if not _valid_country_and_military_state(sim, saved):
		last_validation_error = "country_and_military_state"
		return false
	if not _valid_regions(sim, saved):
		last_validation_error = "regions"
		return false
	if not _valid_queue(saved):
		last_validation_error = "queue"
		return false
	if not _valid_progressions(sim, saved):
		last_validation_error = "progressions"
		return false
	if not _valid_diplomacy_and_logs(sim, saved):
		last_validation_error = "diplomacy_and_logs"
		return false
	if not _valid_trade_and_charters(sim, saved):
		last_validation_error = "trade_and_charters"
		return false
	return true


static func _has_country(_sim, saved: Dictionary, cid: String) -> bool:
	if Data.get_world_meta().countries.has(cid):
		return true
	var dcs = saved.get("dynamic_countries", {})
	return dcs is Dictionary and dcs.has(cid)


static func _valid_dynamic_countries(saved: Dictionary) -> bool:
	var dcs = saved.get("dynamic_countries", {})
	if not (dcs is Dictionary) or dcs.size() > 32:
		return false
	for k in dcs:
		if not (k is String) or str(k) == "" or not (dcs[k] is Dictionary):
			return false
		var d: Dictionary = dcs[k]
		if not (d.get("id", "") is String) or not (d.get("name", "") is String) or not (d.get("color", "") is String):
			return false
		if not (d.get("primary_cultures", []) is Array):
			return false
		for nf in ["population", "gdp", "army", "navy"]:
			if d.has(nf):
				var v = d[nf]
				if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or float(v) < 0.0:
					return false
	return true


static func _valid_scalars(sim, saved: Dictionary) -> bool:
	if not sim.countries.has(saved.player) or saved.week < 0 or saved.week > 52000 or saved.day < 0 or saved.day > 52000 * 7 or saved.tax_level < 0 or saved.tax_level > 4 or saved.population <= 0:
		return false
	if saved.has("gov_wage_level") and (int(saved.gov_wage_level) < 0 or int(saved.gov_wage_level) > 4):
		return false
	if saved.has("mil_wage_level") and (int(saved.mil_wage_level) < 0 or int(saved.mil_wage_level) > 4):
		return false
	if saved.has("subsidy_cost") and float(saved.subsidy_cost) < 0.0:
		return false
	if saved.sol < 1 or saved.sol > 35 or saved.queue.size() > 64 or saved.army < 0 or saved.navy < 0:
		return false
	if saved.event_index < 0 or saved.prestige < 0 or saved.influence < 0 or saved.influence > 100 or saved.literacy < 0 or saved.literacy > 100 or saved.radicals < 0 or saved.investment_pool < 0:
		return false
	if saved.authority < 0 or saved.authority > 100 or saved.bureaucracy < 0 or saved.bureaucracy_upkeep < 0 or saved.innovation < 0:
		return false
	if saved.convoys < 0 or saved.convoys_used < 0 or saved.trade_advantage < 0:
		return false
	if saved.has("construction_gov_cp_used"):
		var used_cp = saved["construction_gov_cp_used"]
		if typeof(used_cp) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(used_cp)) or float(used_cp) < 0.0 or float(used_cp) > 1000000.0:
			return false
	if saved.loyalists < 0 or saved.infamy < 0 or saved.infamy > 200 or saved.bankruptcy_weeks < 0 or saved.bankruptcy_weeks > 520:
		return false
	if saved.default_history < 0 or saved.default_history > 20:
		return false
	# 财政核心数值上限：正常游戏过程远达不到 1e12（债务违约/读档续算都在此之下），
	# 超限或非有限值的存档会在一周内经铸币/税收/债务路径炸穿财政，直接拒绝。
	for mkey in ["treasury", "income", "expenses", "balance", "investment_pool", "debt_interest"]:
		if saved.has(mkey):
			var mv = saved[mkey]
			if typeof(mv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(mv)) or absf(float(mv)) > 1e12:
				return false
	if typeof(saved.bond_debt) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(saved.bond_debt)) or float(saved.bond_debt) < 0.0 or float(saved.bond_debt) > 1e12:
		return false
	if saved.reform_stage < 0 or saved.reform_stage > 3 or saved.reform_stalls < 0 or saved.reform_stalls > 3:
		return false
	if saved.reform == "" and (saved.reform_stage != 0 or saved.reform_stalls != 0):
		return false
	if saved.has("reform_enactment_bonus"):
		var reb = saved["reform_enactment_bonus"]
		if typeof(reb) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(reb)) or float(reb) < -50.0 or float(reb) > 50.0:
			return false
	if not Data.WARGOALS.has(saved.play_wargoal):
		return false
	if saved.has("monetary_standard") and not Data.MONETARY_STANDARDS.has(saved.monetary_standard):
		return false
	if saved.has("monetary_stance") and (typeof(saved.monetary_stance) not in [TYPE_INT, TYPE_FLOAT] or int(saved.monetary_stance) < -2 or int(saved.monetary_stance) > 2):
		return false
	if saved.has("gold_reserve") and float(saved.gold_reserve) < 0.0:
		return false
	if saved.has("silver_reserve") and float(saved.silver_reserve) < 0.0:
		return false
	if saved.has("currency_value") and (float(saved.currency_value) < 0.3 or float(saved.currency_value) > 2.0):
		return false
	if saved.has("inflation_rate") and (float(saved.inflation_rate) < -0.2 or float(saved.inflation_rate) > 1.0):
		return false
	if saved.has("forex_reserves"):
		if not (saved.forex_reserves is Dictionary):
			return false
		for fc in saved.forex_reserves:
			var fv = saved.forex_reserves[fc]
			if typeof(fv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(fv)) or float(fv) < 0.0:
				return false
	if saved.has("forex_rates"):
		if not (saved.forex_rates is Dictionary):
			return false
		for fc in saved.forex_rates:
			var fr = saved.forex_rates[fc]
			if typeof(fr) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(fr)) or float(fr) <= 0.0 or float(fr) > 5.0:
				return false
	if saved.has("forex_flows"):
		if not (saved.forex_flows is Dictionary):
			return false
		for fc in saved.forex_flows:
			var ff = saved.forex_flows[fc]
			if typeof(ff) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(ff)):
				return false
	if saved.has("zone_seigniorage_income"):
		var zsi = saved.zone_seigniorage_income
		if typeof(zsi) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(zsi)) or float(zsi) < 0.0:
			return false
	if saved.has("currency_zones"):
		if not (saved.currency_zones is Dictionary):
			return false
		for zid in saved.currency_zones:
			var zv = saved.currency_zones[zid]
			if not (zv is Dictionary) or not (zv.get("members", []) is Array):
				return false
			if not (zv.get("leader", "") is String) or not (zv.get("currency", "") is String):
				return false
			for mc in zv.get("members", []):
				if not (mc is String):
					return false
	if saved.has("good_shortages"):
		if not (saved.good_shortages is Dictionary):
			return false
		for gk_s in saved.good_shortages:
			if not Data.GOODS.has(gk_s) or typeof(saved.good_shortages[gk_s]) not in [TYPE_INT, TYPE_FLOAT]:
				return false
			var sv := float(saved.good_shortages[gk_s])
			if not is_finite(sv) or sv < 0.0 or sv > 1.0:
				return false
	return true


static var _base_region_ids: Dictionary = {}


static func _get_base_region_ids() -> Dictionary:
	if _base_region_ids.is_empty():
		var wmeta: Dictionary = Data.get_world_meta()
		for r_v in wmeta.get("regions", []):
			_base_region_ids[str(r_v.get("id", ""))] = true
	return _base_region_ids


static func _valid_regions(sim, saved: Dictionary) -> bool:
	var initial_owners: Dictionary = saved.get("initial_owners", {})
	for region_id in initial_owners:
		if not region_id is String or not initial_owners[region_id] is String:
			return false
	var base_ids: Dictionary = _get_base_region_ids()
	var splits: Dictionary = saved.get("region_splits", {})
	for sp_id in splits:
		var sp = splits[sp_id]
		if not sp_id is String or not sp is Dictionary:
			return false
		var pid: String = str(sp.get("parent", ""))
		var ocid: String = str(sp.get("owner", ""))
		var ax: String = str(sp.get("axis", ""))
		var rt = sp.get("ratio", -1.0)
		if pid == "" or sp_id == pid or (not sim.regions_meta.has(pid) and not splits.has(pid) and not base_ids.has(pid)) or not _has_country(sim, saved, ocid) or ax not in ["ns", "ew", "tp"]:
			return false
		if typeof(rt) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(rt)) or float(rt) < 0.005 or float(rt) > 0.8:
			return false
	for key in saved.owners:
		if (not sim.regions_meta.has(key) and not splits.has(key) and not base_ids.has(key)) or not _has_country(sim, saved, saved.owners[key]):
			return false
	for key in saved.buildings:
		if saved.owners.get(key) != saved.player or not saved.buildings[key] is Dictionary:
			return false
		for building in saved.buildings[key]:
			var count = saved.buildings[key][building]
			if not Data.BUILDINGS.has(building) or typeof(count) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(count) or count < 0 or count > 10000 or count != int(count):
				return false
	for key in saved.private_levels:
		if not saved.buildings.has(key) or not saved.private_levels[key] is Dictionary:
			return false
		for building in saved.private_levels[key]:
			var count = saved.private_levels[key][building]
			if typeof(count) not in [TYPE_FLOAT, TYPE_INT] or count < 0 or count > saved.buildings[key].get(building, 0):
				return false
	for fc_rid in saved.get("foreign_capital", {}):
		if not saved.buildings.has(fc_rid) or not saved.foreign_capital[fc_rid] is Dictionary:
			return false
		for fc_bid in saved.foreign_capital[fc_rid]:
			if not Data.BUILDINGS.has(fc_bid) or not saved.foreign_capital[fc_rid][fc_bid] is Dictionary:
				return false
			var fc_tot: int = 0
			for fc_cid in saved.foreign_capital[fc_rid][fc_bid]:
				if not _has_country(sim, saved, fc_cid):
					return false
				var fc_lvl = saved.foreign_capital[fc_rid][fc_bid][fc_cid]
				if typeof(fc_lvl) not in [TYPE_FLOAT, TYPE_INT] or fc_lvl != int(fc_lvl) or int(fc_lvl) < 0 or int(fc_lvl) > 10000:
					return false
				fc_tot += int(fc_lvl)
			if fc_tot + float(saved.private_levels.get(fc_rid, {}).get(fc_bid, 0)) > float(saved.buildings[fc_rid].get(fc_bid, 0)):
				return false
	var subs_ck = saved.get("subsidized_buildings", {})
	if not (subs_ck is Dictionary):
		return false
	for s_rid in subs_ck:
		if not saved.buildings.has(s_rid) or not (subs_ck[s_rid] is Dictionary):
			return false
		for s_bid in subs_ck[s_rid]:
			if not Data.BUILDINGS.has(s_bid) or typeof(subs_ck[s_rid][s_bid]) != TYPE_BOOL:
				return false
	for key in saved.tariffs:
		if not Data.GOODS.has(key) or typeof(saved.tariffs[key]) not in [TYPE_INT, TYPE_FLOAT] or saved.tariffs[key] < 0 or saved.tariffs[key] >= Data.TARIFF_RATES.size():
			return false
	for rp_rid in saved.get("region_pops", {}):
		if not saved.buildings.has(rp_rid) or not saved.region_pops[rp_rid] is Dictionary:
			return false
	return true


static func _valid_queue(saved: Dictionary) -> bool:
	for item in saved.queue:
		if not item is Dictionary:
			return false
		for key in ["region", "region_name", "building", "weeks", "progress"]:
			if not item.has(key):
				return false
		if not saved.buildings.has(item.region) or not Data.BUILDINGS.has(item.building) or not item.region_name is String:
			return false
		if typeof(item.progress) not in [TYPE_INT, TYPE_FLOAT] or typeof(item.weeks) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		var is_refit: bool = str(item.get("kind", "build")) == "refit"
		if is_refit:
			var tpm = item.get("target_pm", "")
			if not (tpm is String) or not Data.PRODUCTION_METHODS.has(str(tpm)):
				return false
			if not is_finite(item.progress) or not is_finite(item.weeks) or item.progress < 0 or float(item.weeks) < 1.0 or float(item.weeks) > 200.0 or item.progress >= item.weeks:
				return false
			if item.has("cost"):
				var rc = item.get("cost", 0.0)
				if typeof(rc) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(rc)) or float(rc) < 0.0 or float(rc) > 1e9:
					return false
		else:
			if not is_finite(item.progress) or item.progress < 0 or item.weeks != Data.BUILDINGS[item.building].weeks or item.progress >= item.weeks:
				return false
		# 建造点数校验：cp_done >= cp_cost 的畸形存档会在读档后立即免费完工。
		if item.has("cp_cost") or item.has("cp_done"):
			var cc = item.get("cp_cost", 0.0)
			var cd = item.get("cp_done", 0.0)
			if typeof(cc) not in [TYPE_INT, TYPE_FLOAT] or typeof(cd) not in [TYPE_INT, TYPE_FLOAT]:
				return false
			if not is_finite(float(cc)) or not is_finite(float(cd)) or float(cc) < 0.0 or float(cd) < 0.0 or float(cd) > float(cc):
				return false
	return true


static func _valid_progressions(sim, saved: Dictionary) -> bool:
	for pair in [["completed_tech", Data.TECHS], ["passed_laws", Data.LAWS], ["companies", Data.COMPANIES]]:
		var seen: Array = []
		for key in saved[pair[0]]:
			if not key is String or not pair[1].has(key) or key in seen:
				return false
			seen.append(key)
	for pair in [["research", Data.TECHS, "research_progress", "completed_tech"], ["reform", Data.LAWS, "reform_progress", "passed_laws"]]:
		var active: String = saved[pair[0]]
		if active != "" and (not pair[1].has(active) or active in saved[pair[3]]):
			return false
		if saved[pair[2]] < 0 or (active == "" and saved[pair[2]] != 0):
			return false
		if active != "":
			var spec_p: Dictionary = pair[1][active]
			var max_lim: float = 0.0
			if pair[0] == "research":
				# 与 simulation.tech_effective_cost 对齐：时代倍率最高 9.8x 再叠超前惩罚（最多 +200%），
				# 旧上限 2.6x 会误杀几乎所有中后期在研科技。
				const _ERA_SCALES := [3.0, 3.0, 3.2, 5.6, 7.6, 9.8]
				var era_i: int = clampi(int(spec_p.get("era", 1)), 1, 5)
				var base_c: float = float(spec_p.get("cost", float(spec_p.get("weeks", 80)) * 90.0)) * float(_ERA_SCALES[era_i])
				var eff_c: float = sim.tech_effective_cost(active) if (sim != null and sim.has_method("tech_effective_cost")) else base_c * 3.0
				max_lim = maxf(eff_c * 1.15, base_c * 3.2)
			else:
				# 二阶以上法案每轮审议周期为 weeks * 1.05，叠加明治五条御誓文等事件加成可略超基础周数。
				max_lim = maxf(PoliticsEngine.law_stage_weeks(active) + 10.0, float(spec_p.get("weeks", 18)) * 1.6)
			if saved[pair[2]] >= max_lim:
				return false
	if saved.has("tech_spread_progress"):
		if not saved.tech_spread_progress is Dictionary:
			return false
		for tk in saved.tech_spread_progress:
			var pv = saved.tech_spread_progress[tk]
			if not Data.TECHS.has(tk) or typeof(pv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(pv)) or float(pv) < 0.0:
				return false
	if saved.has("research_queue"):
		if not saved.research_queue is Array:
			return false
		var seen_rq: Dictionary = {}
		for qv in saved.research_queue:
			if not (qv is String) or not Data.TECHS.has(qv) or qv in saved.completed_tech or seen_rq.has(qv):
				return false
			seen_rq[qv] = true
	if saved.reform_amendment != "" and saved.reform_amendment not in ["gradual", "funded", "compromise"]:
		return false
	var technologies: Array = saved.completed_tech.duplicate()
	if saved.research != "":
		technologies.append(saved.research)
	for tech in technologies:
		var tspec: Dictionary = Data.TECHS[tech]
		var req_list: Array = tspec["reqs"] if (tspec.has("reqs") and tspec["reqs"] is Array) else ([str(tspec.requires)] if str(tspec.get("requires", "")) != "" else [])
		for prerequisite in req_list:
			if str(prerequisite) != "" and str(prerequisite) not in saved.completed_tech:
				return false
	return true


static func _valid_diplomacy_and_logs(sim, saved: Dictionary) -> bool:
	for relation_country in saved.relations:
		if not _has_country(sim, saved, str(relation_country)):
			return false
		var relation_value = saved.relations[relation_country]
		if typeof(relation_value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(relation_value)) or absf(float(relation_value)) > 100:
			return false
	var required_countries: Dictionary = {}
	for country in Data.get_world_meta().countries:
		required_countries[str(country)] = true
	for country in saved.get("dynamic_countries", {}):
		required_countries[str(country)] = true
	for country in required_countries:
		if country == saved.player:
			continue
		if not saved.relations.has(country) or typeof(saved.relations[country]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		if not is_finite(saved.relations[country]) or absf(saved.relations[country]) > 100:
			return false
	for group in Data.GROUPS:
		if not saved.group_approval.has(group.name) or typeof(saved.group_approval[group.name]) not in [TYPE_FLOAT, TYPE_INT]:
			return false
		var approval = saved.group_approval[group.name]
		if not is_finite(approval) or absf(approval) > 100:
			return false
	if not saved.active_event.is_empty():
		var valid_ids := _get_valid_event_ids()
		if not valid_ids.has(saved.active_event.get("id", "")):
			return false
		for key in ["title", "tag", "body", "a", "a_effect", "b", "b_effect"]:
			if not saved.active_event.get(key) is String:
				return false
		if saved.active_event.has("c") and (not saved.active_event.get("c") is String or not saved.active_event.get("c_effect", "") is String):
			return false
		for opt_k in ["flavor", "category", "state_id", "law_id", "ig_name", "opp_ig_name", "party_id", "partner_cid", "partner_name", "region_id"]:
			if saved.active_event.has(opt_k) and not saved.active_event.get(opt_k) is String:
				return false
	for entry in saved.journal:
		if not entry is Dictionary:
			return false
		for key in ["title", "body", "date"]:
			if not entry.get(key) is String:
				return false
	for value in saved.history:
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value):
			return false
	var fx_hist: Array = saved.get("currency_history", [])
	if fx_hist.size() > 5200:
		return false
	for fx_v in fx_hist:
		if typeof(fx_v) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(fx_v) or float(fx_v) < 0.2 or float(fx_v) > 2.0:
			return false
	if saved.has("forex_history"):
		if not (saved.forex_history is Dictionary):
			return false
		for fc_k in saved.forex_history:
			var arr_v = saved.forex_history[fc_k]
			if not (arr_v is Array) or arr_v.size() > 5200:
				return false
			for fv_i in arr_v:
				if typeof(fv_i) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(fv_i) or float(fv_i) < 0.2 or float(fv_i) > 2.0:
					return false
	if saved.has("building_loss_weeks"):
		if not (saved.building_loss_weeks is Dictionary):
			return false
		for bl_rid in saved.building_loss_weeks:
			if not (saved.building_loss_weeks[bl_rid] is Dictionary):
				return false
	for cap_k in ["capital_override", "market_capital_id"]:
		if saved.has(cap_k) and typeof(saved[cap_k]) != TYPE_STRING:
			return false
	for cd_k in ["capital_move_cooldown", "market_capital_move_cooldown"]:
		if saved.has(cd_k):
			if typeof(saved[cd_k]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(saved[cd_k])) or int(saved[cd_k]) < 0 or int(saved[cd_k]) > 520:
				return false
	if saved.has("market_connection_mode") and not (saved.market_connection_mode is Dictionary):
		return false
	if saved.conflict_state is Dictionary and not saved.conflict_state.is_empty():
		if not saved.conflict_state.has("escalation_phase"):
			saved.conflict_state["escalation_phase"] = "war" if str(saved.conflict_state.get("phase", "")) == "war" else ("settlement" if str(saved.conflict_state.get("phase", "")) == "settlement" else "opening")
		if not saved.conflict_state.has("maneuvers"):
			saved.conflict_state["maneuvers"] = 100.0
		if not saved.conflict_state.has("mobilizing_days"):
			saved.conflict_state["mobilizing_days"] = 0.0
	var eff_countries: Dictionary = sim.countries
	var dyn_c = saved.get("dynamic_countries", {})
	if dyn_c is Dictionary and not dyn_c.is_empty():
		eff_countries = sim.countries.duplicate()
		for dk in dyn_c:
			eff_countries[str(dk)] = dyn_c[dk]
	if not sim.conflict.valid_state(saved.conflict_state, saved.owners, eff_countries):
		return false
	return saved.history.size() <= 5200 and saved.journal.size() <= 60


static func _valid_trade_and_charters(sim, saved: Dictionary) -> bool:
	_ensure_lookup_sets()
	for rid in saved.production_methods:
		if not saved.buildings.has(rid) or not saved.production_methods[rid] is Dictionary:
			return false
		for bid in saved.production_methods[rid]:
			var pm_val = saved.production_methods[rid][bid]
			if not Data.BUILDINGS.has(bid) or not pm_val is String or not Data.PRODUCTION_METHODS.has(pm_val):
				return false
	for good_k in saved.subventions:
		var sv = saved.subventions[good_k]
		if not Data.GOODS.has(good_k) or typeof(sv) not in [TYPE_INT, TYPE_FLOAT] or sv != int(sv) or int(sv) not in [-1, 0, 1]:
			return false
	for arr_name in ["trade_pacts", "embargoes", "treaty_ports", "investment_rights", "granted_investment_rights", "defensive_pacts", "alliances", "guarantees", "bankrolls", "rivals"]:
		var seen: Array = []
		for cid in saved.get(arr_name, []):
			if not cid is String or not _has_country(sim, saved, cid) or cid == saved.player or cid in seen:
				return false
			seen.append(cid)
	for dec_rid in saved.region_decrees:
		if not saved.buildings.has(dec_rid) or not saved.region_decrees[dec_rid] is Array:
			return false
		for dec_id in saved.region_decrees[dec_rid]:
			if not dec_id is String or not Data.DECREES.has(dec_id):
				return false
	for ob_cid in saved.obligations:
		var ob_v = saved.obligations[ob_cid]
		if not _has_country(sim, saved, ob_cid) or typeof(ob_v) not in [TYPE_INT, TYPE_FLOAT] or int(ob_v) < 0 or int(ob_v) > 20:
			return false
	for tr_cid in saved.truces:
		var tr_v = saved.truces[tr_cid]
		if not _has_country(sim, saved, tr_cid) or typeof(tr_v) not in [TYPE_INT, TYPE_FLOAT] or int(tr_v) < 0 or int(tr_v) > 520:
			return false
	for comp_id in saved.company_charters:
		var ch_val = saved.company_charters[comp_id]
		if not (comp_id in saved.companies) or not ch_val is String or not Data.COMPANY_CHARTERS.has(ch_val):
			return false
	for comp_id in saved.company_prosperity:
		var pv = saved.company_prosperity[comp_id]
		if not Data.COMPANIES.has(comp_id) or typeof(pv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(pv)) or float(pv) < 0.0 or float(pv) > 100.0:
			return false
	if not saved.power_bloc.is_empty():
		var pb: Dictionary = saved.power_bloc
		if not pb.get("identity") is String or not Data.BLOC_IDENTITIES.has(pb.get("identity")):
			return false
		if not pb.get("name") is String or not pb.get("leader") is String or str(pb.get("leader", "")) != saved.player:
			return false
		var coh = pb.get("cohesion", -1.0)
		if typeof(coh) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(coh)) or float(coh) < 0.0 or float(coh) > 100.0:
			return false
		if not pb.get("principles") is Array or pb.get("principles").size() > 3:
			return false
		var seen_pr: Array = []
		for pr in pb.get("principles"):
			if not pr is String or not Data.BLOC_PRINCIPLES.has(pr) or pr in seen_pr:
				return false
			seen_pr.append(pr)
		if not pb.get("members") is Array:
			return false
		var seen_mem: Array = []
		for mem in pb.get("members"):
			if not mem is String or not _has_country(sim, saved, mem) or mem == saved.player or mem in seen_mem:
				return false
			seen_mem.append(mem)
	for cid in saved.country_leverage:
		var lv = saved.country_leverage[cid]
		if not _has_country(sim, saved, cid) or cid == saved.player or typeof(lv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(lv)) or float(lv) < 0.0 or float(lv) > 100.0:
			return false
	var splits_ref: Dictionary = saved.get("region_splits", {})
	for rid in saved.foreign_investments:
		if (not sim.regions_meta.has(rid) and not splits_ref.has(rid)) or saved.owners.get(rid, "") == saved.player or not saved.foreign_investments[rid] is Dictionary:
			return false
		for bid in saved.foreign_investments[rid]:
			var lvl = saved.foreign_investments[rid][bid]
			if not Data.BUILDINGS.has(bid) or typeof(lvl) not in [TYPE_INT, TYPE_FLOAT] or lvl != int(lvl) or int(lvl) < 1 or int(lvl) > 1000:
				return false
	var stype_ov = saved.get("subject_type_overrides", {})
	if not (stype_ov is Dictionary):
		return false
	for scid_ov in stype_ov:
		var st_val = stype_ov[scid_ov]
		if not _has_country(sim, saved, scid_ov) or typeof(st_val) != TYPE_STRING:
			return false
		if str(st_val) != "" and not Data.SUBJECT_TYPES.has(str(st_val)):
			return false
	var base_countries_ref: Dictionary = Data.get_world_meta().countries
	var dyn_ref: Dictionary = saved.get("dynamic_countries", {}) if saved.get("dynamic_countries", {}) is Dictionary else {}
	for sub_cid in saved.subject_autonomy:
		var tier = saved.subject_autonomy[sub_cid]
		var fallback_sub_c: Dictionary = dyn_ref.get(sub_cid, sim.countries.get(sub_cid, {}))
		var base_suz: String = str(base_countries_ref.get(sub_cid, fallback_sub_c).get("subject_of", ""))
		var eff_suz: String = str(saved.subject_overrides.get(sub_cid, base_suz))
		if not _has_country(sim, saved, sub_cid) or eff_suz != saved.player:
			return false
		if typeof(tier) not in [TYPE_INT, TYPE_FLOAT] or tier != int(tier) or int(tier) not in [0, 1, 2, 3]:
			return false
	for cid_ov in saved.subject_overrides:
		var val_ov = saved.subject_overrides[cid_ov]
		if not _has_country(sim, saved, cid_ov) or not val_ov is String or (val_ov != "" and not _has_country(sim, saved, val_ov)):
			return false
	var laws_ov_ck = saved.get("country_laws_overrides", {})
	if not (laws_ov_ck is Dictionary):
		return false
	for cid_lov in laws_ov_ck:
		if not _has_country(sim, saved, cid_lov) or not (laws_ov_ck[cid_lov] is Dictionary):
			return false
		var lov_rec: Dictionary = laws_ov_ck[cid_lov]
		if lov_rec.has("laws"):
			if not (lov_rec["laws"] is Array):
				return false
			for lid_v in lov_rec["laws"]:
				if not (lid_v is String):
					return false
		if lov_rec.has("government") and not (lov_rec["government"] is String):
			return false
	for d_ally in saved.get("play_def_allies", []):
		if not (d_ally is String) or not _has_country(sim, saved, str(d_ally)):
			return false
	var mv_act = saved.get("movement_activism", {})
	if not (mv_act is Dictionary):
		return false
	for mv_k in mv_act:
		var av = mv_act[mv_k]
		if typeof(av) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(av)) or float(av) < 0.0 or float(av) > 100.0:
			return false
	var seen_gov: Array = []
	for gname_gov in saved.government_igs:
		if not gname_gov is String or not _valid_group_names.has(gname_gov) or gname_gov in seen_gov:
			return false
		seen_gov.append(gname_gov)
	for inst_id in saved.institution_levels:
		var lv = saved.institution_levels[inst_id]
		if not Data.INSTITUTIONS.has(inst_id) or typeof(lv) not in [TYPE_INT, TYPE_FLOAT] or lv != int(lv) or int(lv) < 0 or int(lv) > 5:
			return false
	for f_ck in saved.get("fronts", []):
		if not f_ck is Dictionary:
			return false
	for rk in ["resource_discoveries", "resource_depletion", "upper_house"]:
		if not saved.get(rk, {}) is Dictionary:
			return false
	var ai_led: Dictionary = saved.get("ai_ledgers", {})
	# 与 simulation.AI_LEDGER_CAP(190) 一致：账本上限两侧必须同值，
	# 否则引擎裁剪后的存档会在读档时被校验器拒绝。
	if ai_led.size() > 190:
		return false
	for cid_l in ai_led:
		if not _has_country(sim, saved, str(cid_l)) or not ai_led[cid_l] is Dictionary:
			return false
		# JSON 可解析出 1e400 → inf：is_finite + 上限双重防护，防畸形存档令 AI 财政爆表。
		for lk in ["treasury", "debt"]:
			var lv = ai_led[cid_l].get(lk, 0.0)
			if typeof(lv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(lv)) or float(lv) < 0.0 or float(lv) > 1e12:
				return false
	var bh: Dictionary = saved.get("bond_holders", {})
	for k_bh in bh:
		if str(k_bh) not in ["domestic", "foreign"] or typeof(bh[k_bh]) not in [TYPE_INT, TYPE_FLOAT] or float(bh[k_bh]) < 0.0:
			return false
	var built_map: Dictionary = saved.get("institution_built", {})
	for inst_id_b in built_map:
		if not Data.INSTITUTIONS.has(str(inst_id_b)):
			return false
	var inst_q: Array = saved.get("institution_build_queue", [])
	if inst_q.size() > 12:
		return false
	for q_it in inst_q:
		if not q_it is Dictionary or not Data.INSTITUTIONS.has(str(q_it.get("inst_id", ""))):
			return false
		if typeof(q_it.get("weeks_left", 0)) not in [TYPE_INT, TYPE_FLOAT] or int(q_it.get("weeks_left", 0)) < 0:
			return false
	var seen_ct: Array = []
	for cg in saved.consumption_taxes:
		if not cg is String or not (cg in Data.CONSUMPTION_TAX_GOODS) or cg in seen_ct:
			return false
		seen_ct.append(cg)
	for sub_cid in saved.subject_liberty_desire:
		var ld_v = saved.subject_liberty_desire[sub_cid]
		if not _has_country(sim, saved, sub_cid) or typeof(ld_v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(ld_v)) or float(ld_v) < 0.0 or float(ld_v) > 100.0:
			return false
	for rep_cid in saved.war_reparations:
		var rep_entry = saved.war_reparations[rep_cid]
		if not _has_country(sim, saved, rep_cid) or not rep_entry is Dictionary:
			return false
		var r_wks = rep_entry.get("weeks", -1)
		var r_amt = rep_entry.get("amount", -1.0)
		if typeof(r_wks) not in [TYPE_INT, TYPE_FLOAT] or int(r_wks) < 0 or int(r_wks) > 520:
			return false
		if typeof(r_amt) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(r_amt)) or float(r_amt) < 0.0 or float(r_amt) > 1e8:
			return false
	var seen_om: Array = []
	for om_cid in saved.open_market_targets:
		if not om_cid is String or not _has_country(sim, saved, om_cid) or om_cid == saved.player or om_cid in seen_om:
			return false
		seen_om.append(om_cid)
	var seen_pa: Array = []
	for pa_cid in saved.play_allies:
		if not pa_cid is String or not _has_country(sim, saved, pa_cid) or pa_cid == saved.player or pa_cid in seen_pa:
			return false
		seen_pa.append(pa_cid)
	var recs: Array = saved.get("recruitment", [])
	if recs.size() > 40:
		return false
	for rec_v in recs:
		if not rec_v is Dictionary or str(rec_v.get("kind", "")) not in ["army", "navy"]:
			return false
		if typeof(rec_v.get("weeks_left", 0)) not in [TYPE_INT, TYPE_FLOAT] or int(rec_v.get("weeks_left", 0)) < 0:
			return false
	var goals: Array = saved.get("play_wargoals", [])
	if goals.size() > 6:
		return false
	for g_v in goals:
		if not g_v is Dictionary or not Data.WARGOALS.has(str(g_v.get("type", ""))):
			return false
		var g_region: String = str(g_v.get("region", ""))
		if g_region != "" and not sim.regions_meta.has(g_region) and not saved.get("region_splits", {}).has(g_region):
			return false
		if typeof(g_v.get("primary", false)) != TYPE_BOOL:
			return false
	var ag: Dictionary = saved.agitators
	if not ag.get("active") is Array or not ag.get("exiled") is Array or not ag.get("leaders") is Dictionary:
		return false
	if ag.get("active").size() > 3:
		return false
	var seen_act: Array = []
	for aid in ag.get("active"):
		if not aid is String or not _valid_agitator_ids.has(aid) or aid in seen_act:
			return false
		seen_act.append(aid)
	var seen_ex: Array = []
	for aid in ag.get("exiled"):
		if not aid is String or not _valid_agitator_ids.has(aid) or (aid in ag.get("active")) or aid in seen_ex:
			return false
		seen_ex.append(aid)
	for aid in ag.get("leaders"):
		if not aid is String or not (aid in ag.get("active")):
			return false
	for gname in saved.ig_stance:
		var sm = saved.ig_stance[gname]
		if not _valid_group_names.has(gname) or typeof(sm) not in [TYPE_INT, TYPE_FLOAT] or sm != int(sm) or int(sm) not in [-1, 0, 1]:
			return false
	if saved.colonies.size() > 200:
		return false
	var di_ck = saved.get("declared_interests", {})
	if not (di_ck is Dictionary):
		return false
	for di_k in di_ck:
		if not Data.STRATEGIC_REGIONS.has(di_k) or typeof(di_ck[di_k]) not in [TYPE_INT, TYPE_FLOAT] or int(di_ck[di_k]) < 0 or int(di_ck[di_k]) > 12:
			return false
	var cs_ck = saved.get("colony_states", {})
	if not (cs_ck is Dictionary):
		return false
	for rid in saved.colonies:
		var prog = saved.colonies[rid]
		if (not sim.regions_meta.has(rid) and not saved.get("region_splits", {}).has(rid)) or not sim.is_colonizable_owner(str(saved.owners.get(rid, ""))):
			return false
		if typeof(prog) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(prog)) or float(prog) < 0.0 or float(prog) > 100.0:
			return false
	for rid_t in saved.colonial_tension:
		var tv = saved.colonial_tension[rid_t]
		if (not sim.regions_meta.has(rid_t) and not saved.get("region_splits", {}).has(rid_t)) or typeof(tv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(tv)) or float(tv) < 0.0 or float(tv) > 100.0:
			return false
	var seen_dec: Array = []
	for did in saved.completed_decisions:
		if not did is String or not _valid_decision_ids.has(did) or did in seen_dec:
			return false
		seen_dec.append(did)
	var seen_je: Array = []
	for jid in saved.completed_journals:
		if not jid is String or not _valid_journal_ids.has(jid) or jid in seen_je:
			return false
		seen_je.append(jid)
	for mk in saved.claimed_milestones:
		if not mk is String or mk.length() == 0 or mk.length() > 64 or typeof(saved.claimed_milestones[mk]) != TYPE_BOOL:
			return false
	for cid_od in saved.ongoing_diplomacy:
		var od_e = saved.ongoing_diplomacy[cid_od]
		if not _has_country(sim, saved, cid_od) or cid_od == saved.player or not od_e is Dictionary:
			return false
		var od_k: String = str(od_e.get("kind", ""))
		if od_k not in ["improve", "damage"]:
			return false
		var rf = od_e.get("rel_float", 0.0)
		if typeof(rf) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(rf)) or absf(float(rf)) > 100.0:
			return false
	for cid_ex in saved.expulsions:
		var ex_w = saved.expulsions[cid_ex]
		if not _has_country(sim, saved, cid_ex) or typeof(ex_w) not in [TYPE_INT, TYPE_FLOAT] or int(ex_w) < 0 or int(ex_w) > 520:
			return false
	if saved.has("parties"):
		if not (saved.parties is Array):
			return false
		for pt_v in saved.parties:
			if not (pt_v is Dictionary):
				return false
	for d_k in ["election", "civil_war_crisis", "heir"]:
		if saved.has(d_k) and not (saved[d_k] is Dictionary):
			return false
	for fd_k in ["good_fulfillment", "stock_exchanges", "stock_listings", "stock_portfolio", "ai_companies", "market_shocks"]:
		if saved.has(fd_k) and not (saved[fd_k] is Dictionary):
			return false
	if saved.has("stock_dividend_income"):
		var sdv = saved.get("stock_dividend_income", 0.0)
		if typeof(sdv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(sdv)) or float(sdv) < 0.0:
			return false
	return true


static func _build_country_state(sim) -> Dictionary:
	var result: Dictionary = {}
	for cid in sim.countries:
		if cid == sim.player:
			continue
		var state: Dictionary = {}
		for field in COUNTRY_STATE_FIELDS:
			if sim.countries[cid].has(field):
				state[field] = sim.countries[cid][field]
		result[cid] = state
	return result


static func _valid_derived_market(sim, saved: Dictionary) -> bool:
	if not saved.has("goods"):
		return true
	if float(saved.get("gdp", 0.0)) < 0.0 or float(saved.get("manpower_pool", 0.0)) < 0.0:
		return false
	for gk in saved.goods:
		var g = saved.goods[gk]
		if not Data.GOODS.has(gk) or not g is Dictionary:
			return false
		for fk in ["price", "supply", "demand", "base"]:
			var fv = g.get(fk, 0.0)
			# 价格/数量上限：正常游戏远达不到，防止天文数字经消费税/市场求解放大。
			if typeof(fv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(fv)) or float(fv) < 0.0 or float(fv) > 1e9:
				return false
	for rid in saved.get("market_access", {}):
		var av = saved.market_access[rid]
		if typeof(av) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(av)) or float(av) < 0.0 or float(av) > 2.0:
			return false
	for rid in saved.get("region_labor_factor", {}):
		var lv = saved.region_labor_factor[rid]
		if typeof(lv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(lv)) or float(lv) <= 0.0:
			return false
	for ledger_key in saved.get("econ_ledger", {}):
		var entry = saved.econ_ledger[ledger_key]
		if typeof(entry) == TYPE_DICTIONARY:
			for v in entry.values():
				# money_stock 等条目直接喂给铸币/税基，必须加上限：畸形大数会经
				# issuance→income 路径在一周内炸穿国库。
				if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or absf(float(v)) > 1e12:
					return false
		elif typeof(entry) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(entry)) or absf(float(entry)) > 1e12:
			return false
	return true


static func _valid_country_and_military_state(sim, saved: Dictionary) -> bool:
	for commander in saved.get("commanders", {}).values():
		if not commander is Dictionary:
			return false
		for stat in ["offense", "defense", "speed", "convoy_raid"]:
			if commander.has(stat):
				var value = commander[stat]
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 5.0:
					return false
		if commander.has("age") and (typeof(commander.age) not in [TYPE_INT, TYPE_FLOAT] or float(commander.age) < 0.0 or float(commander.age) > 120.0):
			return false
		if commander.has("rank") and (typeof(commander.rank) not in [TYPE_INT, TYPE_FLOAT] or float(commander.rank) < 1.0 or float(commander.rank) > 5.0):
			return false
	for good in saved.get("pop_needs_demand", {}):
		var value = saved.pop_needs_demand[good]
		if not Data.GOODS.has(good) or typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1e12:
			return false
	for section in saved.get("pop_economy_summary", {}):
		var values = saved.pop_economy_summary[section]
		if section not in ["lower", "middle", "upper", "demo"] or not values is Dictionary:
			return false
		for value in values.values():
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > 1e12:
				return false
	var reference: Dictionary = saved.get("weekly_economic_reference", {})
	if not reference.is_empty():
		for required_field in ["region_profits", "region_va", "wage_bill", "minting_income"]:
			if not reference.has(required_field):
				return false
	for field in reference:
		if field in ["region_profits", "region_va"]:
			if not reference[field] is Dictionary:
				return false
			for rid in reference[field]:
				var value = reference[field][rid]
				if not saved.owners.has(rid) or typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > 1e12:
					return false
		elif field in ["wage_bill", "minting_income"]:
			var value = reference[field]
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > 1e12:
				return false
			if field == "wage_bill" and float(value) < 0.0:
				return false
		else:
			return false
	for cid in saved.get("country_state", {}):
		var state = saved.country_state[cid]
		if not _has_country(sim, saved, cid) or cid == saved.player or not state is Dictionary:
			return false
		for field in state:
			var value = state[field]
			if field not in COUNTRY_STATE_FIELDS or typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
				return false
			if not is_finite(float(value)) or absf(float(value)) > 1e12 or (field != "treasury" and float(value) < 0.0):
				return false
			if field in ["army", "navy", "tech_tier"] and float(value) != floorf(float(value)):
				return false
	for field in saved.get("military_accumulator", {}):
		var value = saved.military_accumulator[field]
		if field not in ["battle_warscore_delta", "raid_bonus", "blockade_bonus", "escort_power"] or typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		if not is_finite(float(value)) or absf(float(value)) > 1e6:
			return false
	return true


static func _build_subject_overrides(sim) -> Dictionary:
	var out: Dictionary = {}
	var base_countries: Dictionary = Data.get_world_meta().countries
	for cid in sim.countries:
		var base_c: Dictionary = base_countries.get(cid, sim.dynamic_countries.get(cid, {}))
		var cur_suz: String = str(sim.countries[cid].get("subject_of", ""))
		var base_suz: String = str(base_c.get("subject_of", ""))
		if cur_suz != base_suz:
			out[cid] = cur_suz
	return out


static func _build_subject_type_overrides(sim) -> Dictionary:
	var out: Dictionary = {}
	var base_countries: Dictionary = Data.get_world_meta().countries
	for cid in sim.countries:
		var base_c: Dictionary = base_countries.get(cid, sim.dynamic_countries.get(cid, {}))
		var cur_type: String = str(sim.countries[cid].get("subject_type", ""))
		var base_type: String = str(base_c.get("subject_type", ""))
		if cur_type != base_type:
			out[cid] = cur_type
	return out


static func _build_country_laws_overrides(sim) -> Dictionary:
	var out: Dictionary = {}
	var base_countries: Dictionary = Data.get_world_meta().countries
	for cid in sim.countries:
		if cid == sim.player:
			continue
		var cur_c: Dictionary = sim.countries[cid]
		var base_c: Dictionary = base_countries.get(cid, sim.dynamic_countries.get(cid, {}))
		var cur_laws: Array = Array(cur_c.get("laws", []))
		var base_laws: Array = Array(base_c.get("laws", []))
		var cur_gov: String = str(cur_c.get("government", ""))
		var base_gov: String = str(base_c.get("government", ""))
		var cur_ban: bool = bool(cur_c.get("slavery_banned", false))
		if cur_laws != base_laws or cur_gov != base_gov or cur_ban:
			out[cid] = {
				"laws": cur_laws.duplicate(),
				"government": cur_gov,
				"slavery_banned": cur_ban,
			}
	return out


static func _bounded_ai_ledgers(sim) -> Dictionary:
	if sim.ai_ledgers.size() <= sim.AI_LEDGER_CAP:
		return sim.ai_ledgers
	var trimmed: Dictionary = {}
	for cid in sim.ai_ledgers:
		if trimmed.size() >= sim.AI_LEDGER_CAP:
			break
		if not sim.is_country_extinct(str(cid)):
			trimmed[cid] = sim.ai_ledgers[cid]
	return trimmed

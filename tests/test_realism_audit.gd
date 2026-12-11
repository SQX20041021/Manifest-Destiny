extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")

var failures: Array[String] = []
var checks := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh():
	var sim = Simulation.new()
	sim.reset("USA")
	return sim

func _initialize() -> void:
	var south = fresh()
	south.regions_meta[south.capital_region()]["center"] = [0.0, -40.0]
	south._cached_cold_day = -1
	var january_cold: float = south.cold_level()
	south.day = 182
	south.week = 26
	check(south.cold_level() > january_cold, "Southern winter occurs in July, not January")

	var restart = fresh()
	restart.currency_history = [0.8, 0.9]
	restart.pending_treaty = {"target": "MEX", "indemnity": 5000.0}
	restart.reset("USA")
	check(restart.currency_history.is_empty(), "New campaign clears previous exchange-rate history")
	check(restart.pending_treaty.is_empty(), "New campaign clears previous pending peace treaty")

	var original = fresh()
	var detached: Dictionary = original.snapshot()
	var original_farms: int = int(original.buildings[original.capital_region()].get("farm", 0))
	detached.buildings[original.capital_region()]["farm"] = original_farms + 100
	check(int(original.buildings[original.capital_region()].get("farm", 0)) == original_farms, "Snapshot owns independent nested state")

	var campaign = fresh()
	campaign.day = 3
	campaign._mil_accum = {"battle_warscore_delta": 2.5, "raid_bonus": 0.4, "blockade_bonus": 0.3, "escort_power": 1.2}
	campaign.countries["GBR"]["gdp"] = 321.0
	campaign.countries["GBR"]["population"] = 42.0
	campaign.countries["GBR"]["army"] = 123
	campaign.countries["GBR"]["literacy"] = 0.82
	check(campaign.save_game("user://audit-state-roundtrip.json"), "Audit campaign saves")
	var restored = fresh()
	check(restored.load_game("user://audit-state-roundtrip.json"), "Audit campaign reloads")
	check(restored._mil_accum == campaign._mil_accum, "Midweek military totals survive reload")
	check(is_equal_approx(float(restored.countries.GBR.gdp), 321.0), "AI GDP survives reload")
	check(is_equal_approx(float(restored.countries.GBR.population), 42.0), "AI population survives reload")
	check(int(restored.countries.GBR.army) == 123, "AI military strength survives reload")
	check(is_equal_approx(float(restored.countries.GBR.literacy), 0.82), "AI literacy survives reload")

	var legacy: Dictionary = campaign.snapshot()
	for field in ["country_state", "military_accumulator"]:
		legacy.erase(field)
	var file := FileAccess.open("user://audit-legacy.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	restored._mil_accum["raid_bonus"] = 99.0
	check(restored.load_game("user://audit-legacy.json"), "Legacy campaign without added state reloads")
	check(is_zero_approx(float(restored._mil_accum.raid_bonus)), "Legacy reload cannot inherit another campaign's combat totals")

	var economic_save = fresh()
	economic_save.tick()
	check(economic_save.save_game("user://audit-weekly-reference.json"), "Settled economic reference saves")
	var economic_load = fresh()
	check(economic_load.load_game("user://audit-weekly-reference.json"), "Settled economic reference reloads")
	check(economic_load.weekly_economic_reference.has("wage_bill"), "Reload restores the settled wage and government-demand reference")

	var market_engine = load("res://scripts/sim/market_engine.gd")
	var labor = fresh()
	var labor_rid: String = labor.capital_region()
	labor.region_pops[labor_rid]["pop_m"] = 20.0
	labor.recalculate()
	var abundant_wage: float = float(labor.region_labor_factor[labor_rid])
	labor.region_pops[labor_rid]["pop_m"] = 0.02
	labor.recalculate()
	check(float(labor.region_labor_factor[labor_rid]) > abundant_wage, "Labor supply changes refresh wages without changing buildings")

	var frozen = fresh()
	var frozen_rid: String = frozen.capital_region()
	frozen.buildings[frozen_rid]["textile"] = 10
	frozen.region_pops[frozen_rid]["pop_m"] = 0.1
	frozen.region_profits[frozen_rid] = 1e9
	market_engine._topo_cache = {}
	frozen.recalculate()
	var reference_wage: float = float(frozen.region_labor_factor[frozen_rid])
	frozen.region_profits[frozen_rid] = -1e9
	market_engine._topo_cache = {}
	frozen.recalculate()
	check(is_equal_approx(float(frozen.region_labor_factor[frozen_rid]), reference_wage), "Wages use settled weekly profit, not a UI-triggered recalculation")

	var preview = fresh()
	preview.monetary_stance = 2
	preview.recalculate()
	var preview_demand: float = float(preview.goods.grain.demand)
	var preview_balance: float = preview.balance
	preview.recalculate()
	check(is_equal_approx(float(preview.goods.grain.demand), preview_demand), "Repeated previews cannot advance wage and minting demand")
	check(is_equal_approx(preview.balance, preview_balance), "Repeated previews cannot alter the fiscal result")

	var reserves = fresh()
	reserves.monetary_standard = "bimetallism"
	reserves.gold_reserve = reserves.reserve_target * 0.4
	reserves.silver_reserve = reserves.reserve_target * 0.4
	reserves._tick_treasury_and_society()
	var weights: Dictionary = reserves.Data.MONETARY_STANDARDS[reserves.monetary_standard]
	var expected_cover: float = clampf((reserves.gold_reserve * float(weights.gold_weight) + reserves.silver_reserve * float(weights.silver_weight)) / reserves.reserve_target, 0.0, 2.5)
	check(is_equal_approx(reserves.reserve_ratio, expected_cover), "Weekly reserve coverage uses the same weighted total as the budget")

	var guarantees = fresh()
	guarantees.relations["MEX"] = 20
	guarantees.influence = 100.0
	check(guarantees.sign_treaty("MEX", "guarantee_independence"), "Initial independence guarantee succeeds")
	check(guarantees.sign_treaty("MEX", "guarantee_independence"), "Initial guarantee can be withdrawn")
	var first_prestige: float = guarantees.prestige_bonus
	var first_leverage: float = float(guarantees.country_leverage.MEX)
	var first_relation: int = int(guarantees.relations.MEX)
	check(guarantees.sign_treaty("MEX", "guarantee_independence"), "Withdrawn guarantee can be renewed")
	check(guarantees.sign_treaty("MEX", "guarantee_independence"), "Renewed guarantee can be withdrawn")
	check(guarantees.prestige_bonus <= first_prestige, "Repeating guarantees cannot farm permanent prestige")
	check(float(guarantees.country_leverage.MEX) <= first_leverage, "Repeating guarantees cannot farm permanent leverage")
	check(int(guarantees.relations.MEX) <= first_relation, "Repeating guarantees cannot farm bilateral trust")

	var uninterrupted = fresh()
	var with_preview = fresh()
	uninterrupted.tick()
	with_preview.tick()
	with_preview.recalculate()
	uninterrupted.tick()
	with_preview.tick()
	check(is_equal_approx(uninterrupted.treasury, with_preview.treasury), "Opening a preview cannot change the next weekly treasury settlement")
	check(is_equal_approx(float(uninterrupted.region_labor_factor.STATE_NEW_YORK), float(with_preview.region_labor_factor.STATE_NEW_YORK)), "Opening a preview cannot change next week's wage factor")

	check(uninterrupted.save_game("user://audit-continuation.json"), "Continuation fixture saves")
	var continued = fresh()
	check(continued.load_game("user://audit-continuation.json"), "Continuation fixture loads")
	check(continued.region_pops.size() == uninterrupted.region_pops.size(), "Loading restores every regional population record")
	uninterrupted.tick()
	continued.tick()
	check(continued.week == uninterrupted.week, "Save and reload continue from the same week")
	check(absf(continued.treasury - uninterrupted.treasury) < 0.01, "Save and reload reproduce the next treasury settlement to rounding precision")
	check(is_equal_approx(continued.population, uninterrupted.population) and is_equal_approx(continued.sol, uninterrupted.sol), "Save and reload keep population and living standards continuous")

	var post_enforcement = fresh()
	post_enforcement.influence = 100.0
	check(post_enforcement.start_play("MEX", post_enforcement.countries.MEX.default_region), "Enforcement fixture opens a conquest play")
	check(post_enforcement.add_play_wargoal("reparations"), "Enforcement fixture includes reparations")
	post_enforcement.conflict.state.merge({"phase": "war", "week": 12, "occupation": 100.0, "held_weeks": 3, "own_support": 100.0, "enemy_support": 10.0}, true)
	check(bool(post_enforcement.enforce_goal().get("success", false)), "Conquest and its approved additional goals can be enforced")
	var enforced_infamy: float = post_enforcement.infamy
	check(not post_enforcement.add_play_wargoal("recognize"), "Executed goal list cannot charge for an unfulfillable additional demand")
	check(is_equal_approx(post_enforcement.infamy, enforced_infamy), "Rejected post-enforcement demand cannot charge infamy")
	check(not post_enforcement.remove_play_wargoal(1), "Executed goal list cannot refund infamy by removing a fulfilled demand")
	post_enforcement.war_reparations.MEX.weeks = 259
	var executed_reparations: Dictionary = post_enforcement.war_reparations.MEX.duplicate()
	check(bool(post_enforcement.sign_war_treaty().get("success", false)), "Already-enforced war can conclude by treaty")
	check(post_enforcement.war_reparations.MEX == executed_reparations, "Treaty cannot restart or inflate reparations already being paid")

	var dip_engine = load("res://scripts/sim/diplomacy_engine.gd")
	for restricted_bid in ["coal", "farm"]:
		var foreign_build = fresh()
		var rid := "STATE_NEW_YORK"
		foreign_build.buildings = {rid: {}}
		foreign_build.private_levels = {rid: {}}
		foreign_build.region_roi = {rid: 0.1}
		foreign_build.regions_meta[rid].resources = {}
		foreign_build.regions_meta[rid].arable_land = 0
		foreign_build.investment_rights = ["GBR"]
		foreign_build.countries.GBR.treasury = 100000.0
		for good in foreign_build.goods:
			foreign_build.goods[good].change = -10.0
		for good in foreign_build.Data.BUILDINGS[restricted_bid].out:
			foreign_build.goods[good].change = 1000.0
		dip_engine.tick_foreign_capital_inflow(foreign_build)
		check(foreign_build.queued_building_count(rid, restricted_bid) == 0, "Foreign construction also respects %s capacity" % restricted_bid)

	print("REALISM AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const FinanceEngine = preload("res://scripts/sim/finance_engine.gd")
const MarketEngine = preload("res://scripts/sim/market_engine.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const Data = preload("res://scripts/game_data.gd")
const GOAL := "STATE_CALIFORNIA"
const EXTRA_GOAL := "STATE_SONORA"
const INFAMY_RID := "STATE_NEW_YORK"
const PORT_GOALS := ["STATE_SONORA", "STATE_BAJA_CALIFORNIA"]

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh() -> Simulation:
	var sim := Simulation.new()
	sim.reset("USA")
	return sim

func set_war(sim: Simulation, occupation: float) -> void:
	sim.conflict.state.merge({"phase": "war", "week": 12, "occupation": occupation,
		"own_support": 100.0, "enemy_support": 0.0, "held_weeks": 2 if occupation >= 75.0 else 0}, true)

func pop_sum(sim: Simulation) -> float:
	var total := 0.0
	for rid in sim.region_pops:
		total += float(sim.region_pops[rid].get("pop_m", 0.0))
	return total

func _initialize() -> void:
	var literacy_sim := fresh()
	literacy_sim.literacy = 42.0
	check(is_equal_approx(FinanceEngine._country_literacy(literacy_sim, "USA"), 0.42), "Player literacy is normalized from percent to fraction")

	var event_sim := fresh()
	event_sim.parties = [
		{"id": "ruling", "name": "执政党", "in_gov": true, "momentum": 10.0, "clout": 40.0},
		{"id": "opposition", "name": "在野党", "in_gov": false, "momentum": 5.0, "clout": 20.0},
	]
	check(str(CommonEvents._pick_election_party(event_sim).get("party_id", "")) == "opposition", "Election event excludes the ruling party")

	var pop_sim := fresh()
	PopEngine.grant_population(pop_sim, 1.0)
	var mirror_ok := true
	for rid in pop_sim.region_pops:
		if not is_equal_approx(float(pop_sim.region_pops[rid].get("pop_m", 0.0)), float(pop_sim.regions_meta[rid].get("population", 0.0))):
			mirror_ok = false
			break
	check(mirror_ok, "Population rewards mirror live pop_m into regions_meta")

	var treaty_sim := fresh()
	check(treaty_sim.start_play("MEX", GOAL, "conquer"), "Logic audit starts conquest play")
	treaty_sim.play_wargoals.append({"type": "conquer", "region": EXTRA_GOAL, "primary": false})
	set_war(treaty_sim, 60.0)
	check(treaty_sim.sign_war_treaty().get("success", false), "Logic audit signs multi-state cession")
	check(absf(pop_sum(treaty_sim) - float(treaty_sim.population)) < 0.001, "Signed territorial treaty rebuilds national population once")

	var enforce_sim := fresh()
	check(enforce_sim.start_play("MEX", GOAL, "conquer"), "Logic audit starts enforcement play")
	enforce_sim.play_wargoals.append({"type": "conquer", "region": EXTRA_GOAL, "primary": false})
	set_war(enforce_sim, 100.0)
	check(enforce_sim.enforce_goal().get("success", false), "Logic audit enforces primary and additional goals")
	check(absf(pop_sum(enforce_sim) - float(enforce_sim.population)) < 0.001, "Enforced additional cessions rebuild national population once")

	var port_sim := fresh()
	check(port_sim.start_play("MEX", GOAL, "conquer"), "Logic audit starts treaty-port play")
	for port_rid in PORT_GOALS:
		port_sim.play_wargoals.append({"type": "take_treaty_port", "region": port_rid, "primary": false})
	set_war(port_sim, 100.0)
	check(port_sim.sign_war_treaty().get("success", false), "Logic audit signs multiple treaty ports")
	check(absf(pop_sum(port_sim) - float(port_sim.population)) < 0.001, "Multiple treaty ports share one demographic settlement")

	var annex_sim := fresh()
	check(annex_sim.start_play("MEX", GOAL, "conquer"), "Logic audit starts annexation play")
	annex_sim.play_wargoals.append({"type": "annex_country", "primary": false})
	set_war(annex_sim, 100.0)
	check(annex_sim.sign_war_treaty().get("success", false), "Logic audit signs conquest with annexation")
	var annex_control := fresh()
	for rid in annex_control.owners:
		if str(annex_control.owners[rid]) == "MEX":
			annex_control._assign_region_owner(str(rid), "USA")
	PopEngine.step_pops(annex_control, false)
	check(is_equal_approx(float(annex_sim.population), float(annex_control.population)) and is_equal_approx(float(annex_sim.literacy), float(annex_control.literacy)), "Conquest plus annexation shares one demographic settlement")

	var fallback_port_sim := fresh()
	check(fallback_port_sim.start_play("MEX", GOAL, "open_market"), "Logic audit starts fallback treaty-port play")
	fallback_port_sim.play_wargoals.append({"type": "take_treaty_port", "region": "", "primary": false})
	set_war(fallback_port_sim, 100.0)
	check(fallback_port_sim.sign_war_treaty().get("success", false), "Logic audit signs fallback treaty port")
	check(absf(pop_sum(fallback_port_sim) - float(fallback_port_sim.population)) < 0.001 and fallback_port_sim.region_splits.size() >= 1, "Fallback treaty-port carve-out still rebuilds population")

	var market_sim := fresh()
	var market_before: Dictionary = MarketEngine._world_physical_market(market_sim)
	var supply_before: int = market_before.get("supply", {}).hash()
	market_sim.owners[GOAL] = "USA"
	market_sim.world_state_rev += 1
	var market_after: Dictionary = MarketEngine._world_physical_market(market_sim)
	check(market_after.get("supply", {}).hash() != supply_before, "World market cache invalidates after ownership changes")

	var relation_sim := fresh()
	relation_sim.relations["MEX"] = 0
	DiplomacyEngine.apply_wargoal_outcome(relation_sim, "MEX", "regime_change")
	check(int(relation_sim.relations.get("MEX", 0)) == 30, "Regime change applies relation bonus exactly once")
	relation_sim.relations["GBR"] = 0
	DiplomacyEngine._start_ai_play(relation_sim, "GBR", "USA", GOAL)
	check(int(relation_sim.relations.get("GBR", 0)) == -15, "AI play applies player relation penalty exactly once")

	var reset_sim := fresh()
	reset_sim.default_history = 3
	reset_sim.reset("USA")
	check(reset_sim.default_history == 0, "New campaign clears prior default history")

	var continuity_sim := fresh()
	continuity_sim.construction_gov_cp_used = 123.45
	continuity_sim.trade_adv_bonus = 0.2
	continuity_sim.credit_limit_mult = 1.1
	check(continuity_sim.save_game("user://logic-continuity.json"), "Midweek economic state saves")
	var continuity_loaded := fresh()
	check(continuity_loaded.load_game("user://logic-continuity.json"), "Midweek economic state loads")
	check(is_equal_approx(float(continuity_loaded.construction_gov_cp_used), 123.45) and is_equal_approx(float(continuity_loaded.trade_adv_bonus), 0.2) and is_equal_approx(float(continuity_loaded.credit_limit_mult), 1.1), "Midweek construction, trade and credit state roundtrips")
	var invalid_cp: Dictionary = continuity_sim.snapshot()
	invalid_cp["construction_gov_cp_used"] = -1.0
	check(not continuity_sim.valid_save(invalid_cp), "Negative used construction CP is rejected")
	invalid_cp = continuity_sim.snapshot()
	invalid_cp["construction_gov_cp_used"] = 1000000000.0
	check(not continuity_sim.valid_save(invalid_cp), "Extreme used construction CP is rejected")
	var legacy_cp: Dictionary = continuity_sim.snapshot()
	legacy_cp.erase("construction_gov_cp_used")
	check(continuity_sim.valid_save(legacy_cp), "Legacy save without used construction CP remains valid")
	var legacy_file := FileAccess.open("user://logic-legacy-cp.json", FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy_cp))
	legacy_file.close()
	continuity_sim.construction_gov_cp_used = 99.0
	check(continuity_sim.load_game("user://logic-legacy-cp.json") and is_equal_approx(float(continuity_sim.construction_gov_cp_used), 0.0), "Legacy load clears stale used construction CP")

	var dirty_sim := fresh()
	var dirty_control := fresh()
	dirty_sim.unlock_tech_with_prereqs("mechanization")
	dirty_control.unlock_tech_with_prereqs("mechanization")
	check(dirty_sim.save_game("user://logic-dirty.json"), "Dirty midweek economic state saves")
	var dirty_loaded := fresh()
	check(dirty_loaded.load_game("user://logic-dirty.json"), "Dirty midweek economic state loads")
	dirty_sim.tick()
	dirty_loaded.tick()
	check(absf(float(dirty_sim.treasury) - float(dirty_loaded.treasury)) < 0.01 and is_equal_approx(float(dirty_sim.population), float(dirty_loaded.population)), "Dirty save preserves next-week economic continuity")

	var legacy_derived := fresh()
	legacy_derived.tick()
	var legacy_snap: Dictionary = legacy_derived.snapshot()
	legacy_snap.erase("building_profits")
	var legacy_derived_file := FileAccess.open("user://logic-legacy-derived.json", FileAccess.WRITE)
	legacy_derived_file.store_string(JSON.stringify(legacy_snap))
	legacy_derived_file.close()
	var legacy_loaded := fresh()
	check(legacy_loaded.load_game("user://logic-legacy-derived.json") and not legacy_loaded.building_profits.is_empty(), "Legacy save missing derived profits is recalculated on load")

	var bad_reference: Dictionary = legacy_derived.snapshot()
	bad_reference["weekly_economic_reference"] = {"region_profits": {}}
	check(not legacy_derived.valid_save(bad_reference), "Incomplete weekly economic reference is rejected")
	bad_reference = legacy_derived.snapshot()
	bad_reference["weekly_economic_reference"] = {"region_profits": {}, "region_va": {}, "wage_bill": -1.0, "minting_income": 0.0}
	check(not legacy_derived.valid_save(bad_reference), "Negative weekly wage reference is rejected")

	var infamy_sim := fresh()
	var base_inf: float = float(Data.WARGOALS.get("conquer", {}).get("infamy", 10.0))
	var pop_m: float = float(infamy_sim.regions_meta[INFAMY_RID].get("population", 0.0))
	var expected_inf: float = base_inf * clampf(sqrt(maxf(pop_m * 1000000.0, 50000.0) / 400000.0), 0.70, 2.0)
	check(is_equal_approx(infamy_sim._wargoal_infamy("conquer", INFAMY_RID), expected_inf), "War-goal infamy uses population in people, not millions")

	print("LOGIC AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

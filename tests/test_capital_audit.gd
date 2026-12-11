extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const Data = preload("res://scripts/game_data.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")
const REGION_ID := "STATE_NEW_YORK"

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

func favor(sim, bid: String) -> void:
	for good in sim.goods:
		sim.goods[good]["change"] = -10.0
	for good in Data.BUILDINGS[bid].out:
		sim.goods[good]["change"] = 1000.0

func test_foreign_refund() -> void:
	for legacy in [false, true]:
		var sim = fresh()
		sim.investment_rights = ["GBR"]
		sim.region_roi.clear()
		sim.region_roi[REGION_ID] = 0.1
		sim.countries.GBR.treasury = 100000.0
		favor(sim, "textile")
		var initial_foreign_cash: float = sim.countries.GBR.treasury
		var pool_before: float = sim.investment_pool
		var treasury_before: float = sim.treasury
		DiplomacyEngine.tick_foreign_capital_inflow(sim)
		check(sim.queue.size() == 1, "Real foreign inflow creates one project")
		if sim.queue.size() != 1:
			continue
		var project: Dictionary = sim.queue[0]
		check(project.get("foreign", "") == "GBR" and bool(project.private), "Real inflow records foreign funding on private track")
		var cost: float = Data.BUILDINGS[project.building].cost
		check(is_equal_approx(sim.countries.GBR.treasury, initial_foreign_cash - cost), "Foreign treasury pays full construction cost")
		if legacy:
			project.erase("cp_cost")
			project.erase("cp_done")
			project.progress = float(project.weeks) * 0.25
		else:
			project.cp_done = float(project.cp_cost) * 0.25
			project.progress = 0.0
		check(sim.cancel_project(0), "Foreign project cancellation succeeds (legacy=%s)" % legacy)
		check(is_equal_approx(sim.countries.GBR.treasury, initial_foreign_cash - cost + cost * 0.75 * 0.8), "Foreign refund returns 80%% of unfinished cost to original treasury (legacy=%s)" % legacy)
		check(is_equal_approx(sim.investment_pool, pool_before), "Foreign cancellation cannot credit domestic pool (legacy=%s)" % legacy)
		check(is_equal_approx(sim.treasury, treasury_before), "Foreign cancellation cannot credit domestic treasury")
		check(sim.queue.is_empty(), "Cancelled foreign project leaves queue")

func test_domestic_refunds() -> void:
	for is_private in [false, true]:
		var sim = fresh()
		var pool_before: float = sim.investment_pool
		var treasury_before: float = sim.treasury
		if is_private:
			favor(sim, "textile")
			sim._auto_invest()
		else:
			check(sim.enqueue(REGION_ID, "textile"), "Government construction starts")
		check(sim.queue.size() == 1, "Domestic construction creates one project")
		if sim.queue.size() != 1:
			continue
		var cost: float = Data.BUILDINGS[sim.queue[0].building].cost
		sim.queue[0].cp_done = float(sim.queue[0].cp_cost) * 0.5
		check(sim.cancel_project(0), "Domestic cancellation succeeds")
		check(is_equal_approx(sim.investment_pool, pool_before - cost * 0.6 if is_private else pool_before), "Domestic cancellation preserves correct pool accounting")
		check(is_equal_approx(sim.treasury, treasury_before if is_private else treasury_before - cost * 0.6), "Domestic cancellation preserves correct treasury accounting")

func mixed_ownership():
	var sim = fresh()
	sim.buildings[REGION_ID]["textile"] = 4
	sim.private_levels[REGION_ID]["textile"] = 1
	# Reverse insertion order verifies deterministic foreign-owner removal.
	sim.foreign_capital[REGION_ID] = {"textile": {"GBR": 1, "FRA": 1}}
	return sim

func test_privatization() -> void:
	var sim = mixed_ownership()
	var pool_before: float = sim.investment_pool
	var treasury_before: float = sim.treasury
	var sale_price: float = Data.BUILDINGS.textile.cost * 0.5
	check(sim.privatize(REGION_ID, "textile"), "One unheld state level can be sold")
	check(int(sim.private_levels[REGION_ID].textile) == 2, "Sale adds exactly one domestic private level")
	check(not sim.privatize(REGION_ID, "textile"), "Foreign-owned levels cannot be privatized")
	check(is_equal_approx(sim.investment_pool, pool_before - sale_price), "Rejected foreign asset sale does not charge domestic pool")
	check(is_equal_approx(sim.treasury, treasury_before + sale_price), "Rejected foreign asset sale does not credit treasury")
	check(sim.foreign_capital[REGION_ID].textile == {"GBR": 1, "FRA": 1}, "Privatization leaves foreign ownership unchanged")

func test_demolition() -> void:
	var sim = mixed_ownership()
	var pool_before: float = sim.investment_pool
	var treasury_before: float = sim.treasury
	var gbr_before: float = sim.countries.GBR.treasury
	var fra_before: float = sim.countries.FRA.treasury
	for step in range(4):
		check(sim.demolish_building(REGION_ID, "textile"), "Mixed demolition step %d succeeds" % step)
		var remaining: int = int(sim.buildings[REGION_ID].get("textile", 0))
		var domestic: int = int(sim.private_levels[REGION_ID].get("textile", 0))
		var foreign: Dictionary = sim.foreign_capital.get(REGION_ID, {}).get("textile", {})
		var foreign_total := 0
		for levels in foreign.values():
			foreign_total += int(levels)
		check(remaining == 3 - step, "Demolition removes exactly one building level")
		check(domestic + foreign_total <= remaining, "Mixed demolition keeps ownership within building total at step %d" % step)
		check(domestic == (1 if step == 0 else 0), "Demolition removes state first, then domestic private at step %d" % step)
		check(foreign == ({"GBR": 1, "FRA": 1} if step < 2 else ({"GBR": 1} if step == 2 else {})), "Foreign demolition follows sorted country IDs at step %d" % step)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(sim.snapshot()))
		check(SaveCodec.valid_save(sim, saved), "Demolished mixed ownership remains a valid JSON save at step %d" % step)
	check(is_equal_approx(sim.investment_pool, pool_before) and is_equal_approx(sim.treasury, treasury_before), "Demolition gives no domestic compensation")
	check(is_equal_approx(sim.countries.GBR.treasury, gbr_before) and is_equal_approx(sim.countries.FRA.treasury, fra_before), "Demolition gives no foreign compensation")

func test_save_ownership() -> void:
	var sim = mixed_ownership()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(sim.snapshot()))
	check(SaveCodec.valid_save(sim, saved), "Valid mixed ownership save accepted")
	saved.buildings[REGION_ID].textile = 3
	check(SaveCodec.valid_save(sim, saved), "Fully held building accepted at exact ownership boundary")
	saved.buildings[REGION_ID].textile = 2
	check(not SaveCodec.valid_save(sim, saved), "Save rejects domestic plus foreign double ownership")
	saved.erase("foreign_capital")
	check(SaveCodec.valid_save(sim, saved), "Legacy save without foreign capital remains accepted")

func investment_fixture():
	var sim = fresh()
	sim.buildings = {REGION_ID: {}}
	sim.private_levels = {REGION_ID: {}}
	sim.region_roi = {REGION_ID: 0.1}
	sim.regions_meta[REGION_ID]["resources"] = {}
	sim.regions_meta[REGION_ID]["arable_land"] = 1
	sim.investment_pool = 100000.0
	return sim

func test_auto_invest_capacity() -> void:
	for case_name in ["no_deposit", "full_arable", "queued_deposit", "queued_arable"]:
		var sim = investment_fixture()
		var bid: String = "coal" if case_name in ["no_deposit", "queued_deposit"] else "farm"
		if case_name == "full_arable":
			sim.buildings[REGION_ID]["farm"] = 1
		elif case_name == "queued_deposit":
			sim.regions_meta[REGION_ID].resources["coal"] = 1
			check(sim.enqueue(REGION_ID, "coal"), "Queue occupies last deposit level")
		elif case_name == "queued_arable":
			check(sim.enqueue(REGION_ID, "farm"), "Queue occupies last arable level")
		check(not sim.enqueue(REGION_ID, bid), "Manual construction rejects %s" % case_name)
		var manual_error: String = sim.last_error
		var queue_before: int = sim.queue.size()
		var blocked_before: int = sim.queued_building_count(REGION_ID, bid)
		favor(sim, bid)
		sim._auto_invest()
		check(sim.queued_building_count(REGION_ID, bid) == blocked_before, "Automatic investment rejects %s despite highest price signal" % case_name)
		check(sim.queue.size() == queue_before + 1, "Automatic investment selects a legal alternative for %s" % case_name)
		check(sim.last_error == manual_error, "Automatic eligibility probing leaves manual error unchanged")

func test_auto_invest_eligible_and_exhausted() -> void:
	var eligible = investment_fixture()
	eligible.regions_meta[REGION_ID].resources["coal"] = 1
	favor(eligible, "coal")
	var pool_before: float = eligible.investment_pool
	eligible._auto_invest()
	check(eligible.queued_building_count(REGION_ID, "coal") == 1, "Automatic investment accepts available deposit")
	check(is_equal_approx(eligible.investment_pool, pool_before - float(Data.BUILDINGS.coal.cost)), "Legal automatic investment charges domestic pool once")
	check(not eligible.enqueue(REGION_ID, "coal"), "Automatic queue reserves capacity against manual construction")
	var exhausted = investment_fixture()
	exhausted.regions_meta[REGION_ID].arable_land = 0
	exhausted.investment_pool = float(Data.BUILDINGS.farm.cost)
	favor(exhausted, "farm")
	exhausted._auto_invest()
	check(exhausted.queue.is_empty(), "No eligible affordable site creates no automatic project")
	check(is_equal_approx(exhausted.investment_pool, float(Data.BUILDINGS.farm.cost)), "No eligible site leaves pool untouched")

func _initialize() -> void:
	test_foreign_refund()
	test_domestic_refunds()
	test_privatization()
	test_demolition()
	test_save_ownership()
	test_auto_invest_capacity()
	test_auto_invest_eligible_and_exhausted()
	print("CAPITAL AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

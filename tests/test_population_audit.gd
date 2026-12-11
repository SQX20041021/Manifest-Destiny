extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const EPS := 1e-10

var failures: Array[String] = []
var checks := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func check_close(actual: float, expected: float, description: String) -> void:
	check(absf(actual - expected) < EPS, "%s (actual=%.12f expected=%.12f)" % [description, actual, expected])

# Real simulation state with only migration inputs: no births, deaths or AI growth.
func migration_sim(populations: Array, living_standards: Array):
	var sim = Simulation.new()
	sim.week = 1 # Avoid generating an unrelated wave in isolated transfer tests.
	sim.passed_laws = ["migration", "national_supremacy"]
	sim.countries = {"USA": {"population": 20.0}, "GBR": {"population": 2.0}, "SAR": {"population": 3.0}}
	for i in populations.size():
		var rid := "audit_%d" % i
		sim.region_pops[rid] = {"pop_m": float(populations[i]), "sol": float(living_standards[i]), "cultures": [["yankee", 1.0]]}
		sim.regions_meta[rid] = {"arable_land": 10000.0, "continent": "europe"}
		sim.owners[rid] = sim.player
	return sim

func pop_total(sim) -> float:
	var total := 0.0
	for rp in sim.region_pops.values():
		total += float(rp.pop_m)
	return total

func wave(origin: String = "GBR", weekly_m: float = 0.004) -> Dictionary:
	return {"origin_cid": origin, "target_region": "audit_0", "weekly_m": weekly_m, "remaining_weeks": 4, "absorbed_k": 0.0, "culture": "irish"}

func test_domestic_balancing() -> void:
	# Scores 18/39 give a per-capita flow of 10.5 * .00018 * 1.15.
	var unit_flow := 0.0021735
	for populations in [[10.0, 1.0], [1.0, 10.0]]:
		var sim = migration_sim(populations, [5.0, 15.0])
		var before := pop_total(sim)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check_close(pop_total(sim), before, "Unequal-population domestic migration conserves total %s" % str(populations))
		check_close(float(sim.region_pops.audit_0.pop_m), float(populations[0]) - unit_flow, "Domestic outflow uses smaller side %s" % str(populations))
		check_close(float(sim.region_pops.audit_1.pop_m), float(populations[1]) + unit_flow, "Domestic inflow matches outflow %s" % str(populations))
		check_close(float(sim.region_migration.audit_0.net_k), -2.2, "Domestic outflow display reports actual transfer")
		check_close(float(sim.region_migration.audit_1.net_k), 2.2, "Domestic inflow display reports actual transfer")

	for greener in [false, true]:
		var sim = migration_sim([2.0, 4.0, 1.0, 3.0], [5.0, 5.0, 15.0, 15.0])
		if greener:
			sim.region_decrees["audit_2"] = ["greener_grass"]
		var before := pop_total(sim)
		var subsidized_weight := 1.5 if greener else 1.0
		var moved := unit_flow * (subsidized_weight + 3.0)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check_close(pop_total(sim), before, "Multi-state transfer conserves population, greener=%s" % greener)
		check_close(float(sim.region_pops.audit_0.pop_m), 2.0 - moved / 3.0, "First donor keeps proportional outflow, greener=%s" % greener)
		check_close(float(sim.region_pops.audit_1.pop_m), 4.0 - moved * 2.0 / 3.0, "Second donor keeps proportional outflow, greener=%s" % greener)
		check_close(float(sim.region_pops.audit_2.pop_m), 1.0 + unit_flow * subsidized_weight, "Subsidy changes requested inflow, not attraction, greener=%s" % greener)
		check_close(float(sim.region_pops.audit_3.pop_m), 3.0 + unit_flow * 3.0, "Other destination retains proportional demand, greener=%s" % greener)
		check_close(float(sim.region_migration.audit_2.score), 39.0, "Greener grass does not directly raise attraction")

	for source_pop in [0.01, 0.010001]:
		var sim = migration_sim([source_pop, 1.0], [5.0, 15.0])
		sim.region_decrees["audit_1"] = ["greener_grass"]
		var before := pop_total(sim)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check_close(pop_total(sim), before, "Source floor is applied before pairing, source=%.6f" % source_pop)
		check(float(sim.region_pops.audit_0.pop_m) >= 0.01, "Domestic donor stays at or above 0.01M")
		check_close(float(sim.region_pops.audit_1.pop_m), 1.0 + source_pop - 0.01, "Subsidized destination cannot exceed available source population")

	for populations in [[1.0], [1.0, 1.0]]:
		var standards: Array = []
		standards.resize(populations.size())
		standards.fill(10.0)
		var sim = migration_sim(populations, standards)
		var before: Dictionary = sim.region_pops.duplicate(true)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check(sim.region_pops == before, "Single/equal-score states do not migrate")
	var empty = migration_sim([], [])
	PopEngine._step_migration(empty, [])
	check(empty.region_pops.is_empty(), "Empty domestic region list is a no-op")

	var closed = migration_sim([1.0, 1.0], [5.0, 15.0])
	closed.passed_laws = ["closed_borders", "national_supremacy"]
	PopEngine._step_migration(closed, closed.region_pops.keys())
	check_close(float(closed.region_pops.audit_1.pop_m), 1.0 + 10.5 * 0.00018 * 0.20, "Closed borders retains reduced domestic migration")

func test_external_transfers() -> void:
	for source_pop in [2.0, 0.013, 0.003, 0.0]:
		var sim = migration_sim([1.0], [15.0])
		sim.countries.GBR.population = source_pop
		sim.mass_migrations = [wave()]
		var moved := minf(maxf(0.0, source_pop - 0.01), 0.005)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check_close(float(sim.countries.GBR.population), source_pop - moved, "External wave debits source, available=%.3fM" % source_pop)
		check_close(pop_total(sim), 1.0 + moved, "External wave credits only actual transfer, available=%.3fM" % source_pop)
		check_close(pop_total(sim) + float(sim.countries.GBR.population), 1.0 + source_pop, "Cross-country population is conserved")
		check_close(float(sim.region_migration.audit_0.net_k), moved * 1000.0, "External migration display reports actual transfer")
		if moved > 0.0:
			check(sim.mass_migrations.size() == 1, "Partially completed external wave remains active")
			if sim.mass_migrations.size() == 1:
				check_close(float(sim.mass_migrations[0].absorbed_k), moved * 1000.0, "absorbed_k counts actual migrants")
				check(int(sim.mass_migrations[0].remaining_weeks) == 3, "Active wave advances by one week")
		else:
			check(sim.region_pops.audit_0.cultures == [["yankee", 1.0]], "Empty origin does not change destination culture")

	for origin in ["USA", "UNKNOWN", ""]:
		var sim = migration_sim([1.0], [15.0])
		sim.mass_migrations = [wave(origin)]
		var before: Dictionary = sim.countries.duplicate(true)
		PopEngine._step_migration(sim, sim.region_pops.keys())
		check_close(pop_total(sim), 1.0, "Self/unknown origin cannot manufacture migrants: '%s'" % origin)
		check(sim.countries == before, "Invalid origin never debits any country")
		check_close(float(sim.region_migration.audit_0.net_k), 0.0, "Invalid origin reports no migration")
		check(sim.region_pops.audit_0.cultures == [["yankee", 1.0]], "Invalid origin leaves culture unchanged")

	var missing = migration_sim([1.0], [15.0])
	missing.countries.GBR.erase("population")
	missing.mass_migrations = [wave()]
	PopEngine._step_migration(missing, missing.region_pops.keys())
	check_close(pop_total(missing), 1.0, "Missing source population is not a population budget")

	var negative = migration_sim([1.0], [15.0])
	negative.mass_migrations = [wave("GBR", -0.004)]
	PopEngine._step_migration(negative, negative.region_pops.keys())
	check_close(pop_total(negative), 1.0, "Negative wave demand cannot remove destination population")
	check_close(float(negative.countries.GBR.population), 2.0, "Negative wave demand cannot credit the origin")

	var shared = migration_sim([1.0], [15.0])
	shared.countries.GBR.population = 0.017
	shared.mass_migrations = [wave(), wave()]
	PopEngine._step_migration(shared, shared.region_pops.keys())
	check_close(float(shared.countries.GBR.population), 0.01, "Multiple waves preserve the AI population floor without creating people next quarter")
	check_close(pop_total(shared), 1.007, "Multiple waves cannot overdraw their common origin")
	check(shared.mass_migrations.size() == 2, "Both partially completed waves remain active")
	if shared.mass_migrations.size() == 2:
		check_close(float(shared.mass_migrations[0].absorbed_k), 5.0, "First wave absorbs its actual transfer")
		check_close(float(shared.mass_migrations[1].absorbed_k), 2.0, "Second wave absorbs only remaining migrants")

	var closed = migration_sim([1.0], [15.0])
	closed.passed_laws = ["closed_borders"]
	closed.mass_migrations = [wave()]
	PopEngine._step_migration(closed, closed.region_pops.keys())
	check_close(pop_total(closed), 1.0, "Closed borders accepts no external migrants")
	check_close(float(closed.countries.GBR.population), 2.0, "Closed borders debits no external source")
	check(closed.mass_migrations.is_empty(), "Closed borders clears external waves")

	var generated = migration_sim([1.0], [15.0])
	generated.week = 3
	PopEngine._step_migration(generated, generated.region_pops.keys())
	check(generated.mass_migrations.size() == 1, "High attraction generates a historical migration wave")
	if generated.mass_migrations.size() == 1:
		var origin: String = str(generated.mass_migrations[0].origin_cid)
		check(origin != generated.player and generated.countries.has(origin), "Generated wave has a real foreign origin")
		var source_before: float = float(generated.countries[origin].population)
		var expected: float = float(generated.mass_migrations[0].weekly_m) * 1.25
		generated.week = 4
		PopEngine._step_migration(generated, generated.region_pops.keys())
		check_close(float(generated.countries[origin].population), source_before - expected, "Generated wave also debits its origin")
		check_close(pop_total(generated), 1.0 + expected, "Generated wave credits equal population")

func test_citizenship_law() -> void:
	var sim = migration_sim([1.0], [10.0])
	sim.passed_laws = ["migration_controls", "cultural_exclusion"]
	var cultural_factor: float = float(PopEngine._migration_law_factor(sim).external)
	var cultural_score: float = float(PopEngine.region_migration_attraction(sim, "audit_0").score)
	sim.passed_laws = ["migration_controls", "citizenship"]
	var equal_factor: float = float(PopEngine._migration_law_factor(sim).external)
	var equal_attraction: Dictionary = PopEngine.region_migration_attraction(sim, "audit_0")
	check(equal_factor >= cultural_factor, "Citizenship is no less open than cultural exclusion under migration controls")
	check_close(equal_factor, 0.65, "Actual citizenship law selects open-citizenship flow factor")
	check(float(equal_attraction.score) >= cultural_score, "Citizenship attraction is no lower than cultural exclusion")
	check_close(float(equal_attraction.cit_bonus), 4.0, "Actual citizenship ID gets full equality attraction bonus")
	sim.mass_migrations = [wave()]
	PopEngine._step_migration(sim, sim.region_pops.keys())
	check_close(pop_total(sim), 1.0026, "Citizenship-controlled migration applies the intended actual flow")
	check_close(float(sim.countries.GBR.population), 1.9974, "Controlled migration debits exactly its actual flow")

func test_ai_direct_boundaries() -> void:
	# 1. Upcoming-week boundary with an arms-race rival whose forces exceed GBR's.
	for current_week in [0, 12, 90, 102, 103, 104, 116, 206, 207, 208]:
		var sim = Simulation.new()
		sim.week = current_week
		sim.countries = {
			"GBR": {"population": 100.0, "blds": 3000.0, "treasury": 500000.0, "sol": 10.0, "recognized": true, "army": 10, "navy": 10, "flags": 4},
			"FRA": {"population": 90.0, "blds": 2800.0, "treasury": 500000.0, "sol": 10.0, "recognized": true, "army": 80, "navy": 50, "flags": 4},
		}
		sim.ai_ledgers = {
			"GBR": {"debt": 0.0, "diplo": {"rivals": ["FRA"], "rel": {"FRA": -75}}},
			"FRA": {"debt": 0.0, "diplo": {"rivals": ["GBR"], "rel": {"GBR": -75}}},
		}
		PopEngine.step_world_ai(sim)
		var expands: bool = current_week in [103, 207]
		check((int(sim.countries.GBR.army) > 10) == expands and (expands or int(sim.countries.GBR.army) == 10), "Arms-race AI army expansion respects upcoming week, current=%d" % current_week)
		check(float(sim.countries.GBR.gdp) > 12.0, "Navy boundary fixture qualifies on GDP")
		check((int(sim.countries.GBR.navy) > 10) == expands and (expands or int(sim.countries.GBR.navy) == 10), "Arms-race AI navy expansion respects upcoming week, current=%d" % current_week)

	# 2. Peaceful country with no rivals and no hostile neighbors does not blindly step-expand.
	var peaceful = Simulation.new()
	peaceful.week = 103
	peaceful.countries = {
		"BEL": {"population": 40.0, "blds": 1200.0, "treasury": 500000.0, "sol": 11.0, "recognized": true, "army": 12, "navy": 8, "flags": 4},
		"HOL": {"population": 35.0, "blds": 1000.0, "treasury": 400000.0, "sol": 11.0, "recognized": true, "army": 40, "navy": 30, "flags": 4},
	}
	peaceful.regions_meta = {"R1": {"neighbors": ["R2"]}, "R2": {"neighbors": ["R1"]}}
	peaceful.owners = {"R1": "BEL", "R2": "HOL"}
	peaceful.ai_ledgers = {
		"BEL": {"debt": 0.0, "diplo": {"rivals": [], "rel": {"HOL": 40}}},
		"HOL": {"debt": 0.0, "diplo": {"rivals": [], "rel": {"BEL": 40}}},
	}
	PopEngine.step_world_ai(peaceful)
	check(int(peaceful.countries.BEL.army) == 12 and int(peaceful.countries.BEL.navy) == 8, "Peaceful AI with friendly neighbors does not blindly expand")

	# 3. Hostile land neighbor military buildup triggers synchronized arms-race expansion when affordable.
	var arms_sync = Simulation.new()
	arms_sync.week = 103
	arms_sync.countries = {
		"PRU": {"population": 40.0, "blds": 1400.0, "treasury": 500000.0, "sol": 10.0, "recognized": true, "army": 20, "navy": 5, "flags": 4},
		"AUS": {"population": 45.0, "blds": 1400.0, "treasury": 500000.0, "sol": 9.5, "recognized": true, "army": 24, "navy": 5, "flags": 4},
	}
	arms_sync.regions_meta = {"RA": {"neighbors": ["RB"]}, "RB": {"neighbors": ["RA"]}}
	arms_sync.owners = {"RA": "PRU", "RB": "AUS"}
	arms_sync.ai_ledgers = {
		"PRU": {"debt": 0.0, "diplo": {"rel": {"AUS": -55}, "arms_obs": {"AUS": {"a": 18, "n": 4}}}},
		"AUS": {"debt": 0.0, "diplo": {"rel": {"PRU": -55}}},
	}
	PopEngine.step_world_ai(arms_sync)
	check(int(arms_sync.countries.PRU.army) >= 26, "Poor-relation neighbor buildup triggers synchronized arms-race expansion (%d)" % int(arms_sync.countries.PRU.army))

	# 4. Unaffordable giant rival causes AI near its own ceiling to abandon the arms race.
	var abandon = Simulation.new()
	abandon.week = 103
	abandon.countries = {
		"SAR": {"population": 4.0, "blds": 30.0, "treasury": 100000.0, "sol": 9.0, "recognized": true, "army": 11, "navy": 4, "flags": 4},
		"GIANT": {"population": 250.0, "blds": 4000.0, "treasury": 800000.0, "sol": 10.0, "recognized": true, "army": 180, "navy": 90, "flags": 4},
	}
	abandon.ai_ledgers = {
		"SAR": {"debt": 0.0, "diplo": {"rivals": ["GIANT"], "rel": {"GIANT": -80}}},
		"GIANT": {"debt": 0.0, "diplo": {"rivals": ["SAR"], "rel": {"SAR": -80}}},
	}
	PopEngine.step_world_ai(abandon)
	check(int(abandon.countries.SAR.army) == 11, "Unreachable superpower threat causes smaller AI to abandon arms race (got %d)" % int(abandon.countries.SAR.army))

	# 5. Bad economy triggers AI downsizing of oversized army & navy; caps & unrecognized rules still hold.
	var capped = Simulation.new()
	capped.week = 103
	capped.countries = {
		"GBR": {"population": 100.0, "blds": 3000.0, "treasury": 500000.0, "sol": 10.0, "recognized": true, "army": 260, "navy": 180, "flags": 4},
		"SMALL": {"population": 0.1, "blds": 1.0, "treasury": 20000.0, "sol": 8.0, "recognized": true, "army": 5, "navy": 2},
		"UNREC": {"population": 100.0, "blds": 3000.0, "treasury": 500000.0, "sol": 9.0, "recognized": false, "army": 10, "navy": 10},
		"BROKE": {"population": 10.0, "blds": 120.0, "treasury": -25000.0, "sol": 4.8, "recognized": true, "army": 60, "navy": 35, "flags": 4},
	}
	capped.ai_ledgers = {
		"GBR": {"debt": 0.0, "diplo": {"rivals": ["BROKE"]}},
		"BROKE": {"debt": 9.0e8, "diplo": {"rivals": ["GBR"]}},
	}
	PopEngine.step_world_ai(capped)
	check(int(capped.countries.GBR.army) == 260 and int(capped.countries.GBR.navy) == 180, "AI force caps remain unchanged")
	check(float(capped.countries.SMALL.gdp) <= 60.0 and int(capped.countries.SMALL.navy) == 2, "Low-GDP AI does not grow its navy")
	check(int(capped.countries.SMALL.army) == 5, "Recognized low-GDP peaceful AI keeps baseline garrison unchanged")
	check(int(capped.countries.UNREC.army) == 10 and int(capped.countries.UNREC.navy) == 10, "Unrecognized AI does not gain scheduled forces")
	check(int(capped.countries.BROKE.army) < 60 and int(capped.countries.BROKE.navy) < 35, "Bad-economy AI actively downsizes forces (%d/%d)" % [int(capped.countries.BROKE.army), int(capped.countries.BROKE.navy)])

func test_ai_tick_day_week_104() -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	# Make the existing GDP > 12M navy gate deterministic without changing time.
	sim.countries.GBR.blds = 3000.0
	sim.countries.GBR.treasury = 800000.0
	sim.countries.GBR.sol = 10.5
	sim.countries.GBR.flags = 4
	sim.countries.GBR.army = 10
	sim.countries.GBR.navy = 10
	var initial_army: int = int(sim.countries.GBR.army)
	var initial_navy: int = int(sim.countries.GBR.navy)
	var initial_buildings: float = float(sim.countries.GBR.blds)
	var first_army_growth_day := -1
	var first_navy_growth_day := -1
	var army_growth_events := 0
	var navy_growth_events := 0
	var prev_army := initial_army
	var prev_navy := initial_navy
	# Start at day 0; never assign day/week or call step_world_ai directly here.
	for _i in range(104 * 7):
		sim.tick_day()
		var cur_army := int(sim.countries.GBR.army)
		var cur_navy := int(sim.countries.GBR.navy)
		if cur_army > prev_army:
			army_growth_events += 1
			if first_army_growth_day < 0:
				first_army_growth_day = sim.day
		if cur_navy > prev_navy:
			navy_growth_events += 1
			if first_navy_growth_day < 0:
				first_navy_growth_day = sim.day
		prev_army = cur_army
		prev_navy = cur_navy
		if not sim.active_event.is_empty():
			sim.choose_event(1)
	check(sim.week == 104 and sim.day == 728, "tick_day normally reaches week 104")
	check(float(sim.countries.GBR.gdp) > 12.0, "Normal-time navy fixture qualifies on GDP (actual=%.3fM)" % float(sim.countries.GBR.gdp))
	check(first_army_growth_day == 103 * 7 + 3, "Army first expands on day 3 of upcoming week 104 (actual day=%d)" % first_army_growth_day)
	check(first_navy_growth_day == 103 * 7 + 3, "Navy first expands on day 3 of upcoming week 104 (actual day=%d)" % first_navy_growth_day)
	check(army_growth_events == 1 and int(sim.countries.GBR.army) > initial_army, "Normal 104-week arms-race schedule expands GBR army against rivals")
	check(navy_growth_events == 1 and int(sim.countries.GBR.navy) > initial_navy, "Normal 104-week arms-race schedule expands GBR navy against rivals")
	check(float(sim.countries.GBR.blds) > initial_buildings, "Quarterly AI industrial growth still runs")

func test_vic3_mass_migration_acceptance_and_notices() -> void:
	# Under national_supremacy, han culture (<30 acceptance in USA) is gated out while European heritage (>=30) is accepted
	var nat_sim = migration_sim([1.0], [18.0])
	nat_sim.countries = {"USA": {"population": 20.0}, "CHI": {"population": 40.0, "sol": 6.0}, "PRU": {"population": 12.0, "sol": 8.0}}
	nat_sim.week = 52 + 3
	PopEngine._step_migration(nat_sim, nat_sim.region_pops.keys())
	check(nat_sim.mass_migrations.size() == 1, "New wave spawns when eligible accepted origin exists")
	if nat_sim.mass_migrations.size() == 1:
		var w0: Dictionary = nat_sim.mass_migrations[0]
		check(str(w0.get("origin_cid", "")) != "CHI", "National supremacy blocks low-acceptance non-heritage CHI mass migration (<30)")
		check(int(w0.get("acceptance", 0)) >= 30 and str(w0.get("origin_name", "")) != "" and int(w0.get("total_weeks", 0)) > 0, "Wave includes Vic3 metadata (acceptance, origin_name, total_weeks)")
		check(nat_sim.pending_migration_notices.size() == 1, "Spawning mass migration wave emits UI notice payload")

	# Under citizenship (multiculturalism), han acceptance is >=30 and CHI is eligible
	var cit_sim = migration_sim([1.0], [18.0])
	cit_sim.passed_laws = ["migration", "citizenship"]
	cit_sim.countries = {"USA": {"population": 20.0}, "CHI": {"population": 40.0, "sol": 6.0}}
	cit_sim.week = 52 + 3
	PopEngine._step_migration(cit_sim, cit_sim.region_pops.keys())
	check(cit_sim.mass_migrations.size() == 1 and str(cit_sim.mass_migrations[0].get("origin_cid", "")) == "CHI", "Citizenship law unlocks cross-heritage CHI mass migration wave")


func _initialize() -> void:
	test_domestic_balancing()
	test_external_transfers()
	test_citizenship_law()
	test_ai_direct_boundaries()
	test_ai_tick_day_week_104()
	test_vic3_mass_migration_acceptance_and_notices()
	print("POPULATION AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

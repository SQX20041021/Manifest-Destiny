extends SceneTree
## Task #10 military unification: manpower conservation, front-line strength, battle casualty accounting.

var Simulation
var Military
var failures: Array[String] = []
var checks: int = 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh():
	var sim = Simulation.new()
	sim.reset("USA")
	return sim

func approx(a: float, b: float, eps: float = 1e-9) -> bool:
	return is_finite(a) and is_finite(b) and absf(a - b) <= eps

# Synthetic front: T_HOME/T_BORDER(USA) -- T_TARGET(MEX); T_FAR is deep rear.
func front_sim():
	var sim = fresh()
	sim.owners = {"T_HOME": "USA", "T_BORDER": "USA", "T_TARGET": "MEX", "T_FAR": "USA"}
	sim.regions_meta = {
		"T_HOME": {"name": "本土", "center": [0.0, 0.0], "neighbors": ["T_BORDER"], "terrain": "平原", "population": 1.0},
		"T_BORDER": {"name": "边境", "center": [1.0, 0.0], "neighbors": ["T_HOME", "T_TARGET"], "terrain": "平原", "population": 1.0},
		"T_TARGET": {"name": "目标", "center": [2.0, 0.0], "neighbors": ["T_BORDER"], "terrain": "平原", "population": 1.0},
		"T_FAR": {"name": "远方", "center": [-6.0, 0.0], "neighbors": ["T_HOME"], "terrain": "平原", "population": 1.0},
	}
	sim.region_pops = {"T_HOME": {"pop_m": 2.0}, "T_BORDER": {"pop_m": 2.0}}
	sim.armies = [{
		"id": "army_1", "name": "前线军团", "state": "T_BORDER", "target_state": "",
		"path": [], "progress": 0.0, "commander_id": "", "posture": "advance",
		"units": {"infantry": 6}, "strength": 6000.0, "max_strength": 6000.0,
		"morale": 1.0, "organization": 1.0, "supplies": 1.0,
	}]
	sim.fleets = []
	sim.battles = []
	sim.naval_battles = []
	sim.region_devastation = {}
	sim.alliances = []
	sim.defensive_pacts = []
	return sim

func test_reinforcement_requires_manpower() -> void:
	var sim = fresh()
	var a0: Dictionary = sim.armies[0]
	a0["state"] = sim.capital_region()
	a0["path"] = []
	a0["strength"] = 500.0
	a0["max_strength"] = 1000.0
	a0["supplies"] = 1.0
	sim.manpower_pool = 0.0
	Military.tick_military(sim, 1.0)
	check(approx(float(sim.armies[0].strength), 500.0), "Empty manpower pool blocks reinforcement (no phantom soldiers)")
	sim.manpower_pool = 10.0
	Military.tick_military(sim, 1.0)
	check(approx(float(sim.armies[0].strength), 500.0) and approx(sim.manpower_pool, 10.0), "Insufficient partial pool cannot reinforce")
	sim.manpower_pool = 100000.0
	var strength_before: float = float(sim.armies[0].strength)
	Military.tick_military(sim, 1.0)
	var reinforced: float = float(sim.armies[0].strength) - strength_before
	check(reinforced > 0.0 and reinforced <= 60.0, "Sufficient pool reinforces at the configured rate")
	check(approx(sim.manpower_pool, 100000.0 - reinforced), "Reinforcement consumes exactly the added manpower")

func test_battle_casualties_drain_population() -> void:
	var sim = front_sim()
	sim.conflict.state = {"phase": "war", "target": "MEX"}
	var pop0: float = sim.population
	var pool0: float = sim.manpower_pool
	var pm0: float = float(sim.region_pops["T_BORDER"].pop_m)
	Military.tick_military(sim, 1.0)
	check(not sim.battles.is_empty(), "Frontline battle resolves at the actual front")
	var cas: float = float(sim.battles[0].get("att_cas", 0))
	check(cas > 0.0, "Battle records attacker casualties")
	check(sim.population < pop0, "Battle deaths permanently reduce national population")
	check(sim.manpower_pool < pool0, "Battle deaths permanently reduce the manpower pool")
	check(approx(pop0 - sim.population, cas / 1e6, 1e-9), "Population loss equals battle casualties in millions")
	check(approx(pool0 - sim.manpower_pool, cas, 1e-6), "Manpower pool loss equals battle casualties (full-strength army, no reinforcement)")
	check(approx(pm0 - float(sim.region_pops["T_BORDER"].pop_m), cas / 1e6, 1e-9), "Deaths drain the stationed region pop_m")
	check(approx(float(sim.conflict.state.get("casualties", 0.0)), cas, 1e-6), "Conflict casualty ledger accumulates battle deaths")
	check(float(sim.conflict.state.get("enemy_casualties", 0.0)) > 0.0, "Conflict ledger accumulates enemy deaths")

func test_starvation_drains_population() -> void:
	var sim = front_sim()
	sim.conflict.state = {}
	var a: Dictionary = sim.armies[0]
	a["state"] = "T_TARGET"
	a["supplies"] = 0.0
	var pop0: float = sim.population
	var pool0: float = sim.manpower_pool
	Military.tick_military(sim, 1.0)
	var lost: float = 6000.0 - float(sim.armies[0].strength)
	check(lost > 0.0, "Starvation attrition still applies")
	check(approx(pop0 - sim.population, lost / 1e6, 1e-9), "Starvation deaths reduce population")
	check(approx(pool0 - sim.manpower_pool, lost, 1e-6), "Starvation deaths reduce the manpower pool")

func test_expand_requires_manpower() -> void:
	var sim = fresh()
	sim.treasury = 100000.0
	sim.manpower_pool = 500.0
	var a0: String = str(sim.armies[0].id)
	var inf0: int = int(sim.armies[0].units.get("infantry", 0))
	var ok: bool = Military.expand_formation_unit(sim, a0, "infantry")
	check(not ok, "Battalion expansion rejected without manpower")
	check(approx(sim.treasury, 100000.0) and int(sim.armies[0].units.get("infantry", 0)) == inf0 and approx(sim.manpower_pool, 500.0), "Rejected expansion has no side effects")
	sim.manpower_pool = 100000.0
	check(Military.expand_formation_unit(sim, a0, "infantry"), "Battalion expansion works with manpower")
	check(approx(sim.manpower_pool, 99000.0), "Battalion expansion consumes 1000 persons")

func test_consume_manpower() -> void:
	var sim = fresh()
	var p0: float = sim.manpower_pool
	check(p0 > 0.0, "Reset seeds a positive manpower pool")
	check(Military.consume_manpower(sim, p0 * 0.5), "Consume half the pool succeeds")
	check(approx(sim.manpower_pool, p0 * 0.5, 1e-6), "Pool decreases by exactly the consumed persons")
	var left: float = sim.manpower_pool
	check(not Military.consume_manpower(sim, left + 1.0), "Overdraw is rejected")
	check(approx(sim.manpower_pool, left, 1e-9), "Rejected overdraw leaves the pool untouched")
	check(Military.consume_manpower(sim, 0.0), "Zero consumption is a no-op success")
	check(not Military.consume_manpower(sim, -5.0) and not Military.consume_manpower(sim, NAN), "Negative/NaN consumption rejected")
	check(approx(sim.manpower_pool, left, 1e-9), "Invalid consumption has no side effects")

func test_return_casualties_proportional() -> void:
	var sim = fresh()
	sim.manpower_pool = 1000000.0
	sim.region_pops = {"T_A": {"pop_m": 2.0}, "T_B": {"pop_m": 2.0}}
	sim.armies = [
		{"state": "T_A", "strength": 3000.0},
		{"state": "T_B", "strength": 1000.0},
	]
	sim.fleets = []
	var pop0: float = sim.population
	var pool0: float = sim.manpower_pool
	Military.return_casualties(sim, 400000.0)
	check(approx(float(sim.region_pops["T_A"].pop_m), 2.0 - 0.3, 1e-9), "Deaths split 75% to the 3000-strength garrison region")
	check(approx(float(sim.region_pops["T_B"].pop_m), 2.0 - 0.1, 1e-9), "Deaths split 25% to the 1000-strength garrison region")
	check(approx(pop0 - sim.population, 0.4, 1e-9), "National population drops by the same total (millions)")
	check(approx(pool0 - sim.manpower_pool, 400000.0, 1e-6), "Manpower pool permanently loses the dead")
	# Unregistered station: remainder spreads across registered regions by pop share.
	var sim2 = fresh()
	sim2.region_pops = {"T_A": {"pop_m": 3.0}, "T_B": {"pop_m": 1.0}}
	sim2.armies = [{"state": "T_GHOST", "strength": 5000.0}]
	sim2.fleets = []
	var pop2: float = sim2.population
	Military.return_casualties(sim2, 200000.0)
	check(approx(float(sim2.region_pops["T_A"].pop_m), 3.0 - 0.15, 1e-9) and approx(float(sim2.region_pops["T_B"].pop_m), 1.0 - 0.05, 1e-9), "Unregistered station deaths spread by population share")
	check(approx(pop2 - sim2.population, 0.2, 1e-9), "Fallback still conserves national population")
	# Overdraw: pool floors at zero, population still pays the full price.
	var sim3 = fresh()
	sim3.manpower_pool = 100.0
	sim3.armies = []
	sim3.fleets = []
	var pop3: float = sim3.population
	Military.return_casualties(sim3, 500000.0)
	check(approx(sim3.manpower_pool, 0.0) and approx(pop3 - sim3.population, 0.5, 1e-9), "Pool floors at zero while population loss is conserved")
	var before: float = sim3.population
	Military.return_casualties(sim3, -10.0)
	Military.return_casualties(sim3, NAN)
	check(approx(sim3.population, before), "Invalid casualty reports are ignored")

func test_front_line_strength() -> void:
	var sim = front_sim()
	sim.armies.append({"id": "a_deep", "state": "T_TARGET", "path": [], "posture": "advance",
		"units": {"infantry": 2}, "strength": 2000.0, "max_strength": 2000.0, "morale": 0.6, "supplies": 0.5, "commander_id": ""})
	sim.armies.append({"id": "a_far", "state": "T_FAR", "path": ["T_HOME"], "posture": "advance",
		"units": {"infantry": 9}, "strength": 9000.0, "max_strength": 9000.0, "morale": 1.0, "supplies": 1.0, "commander_id": ""})
	sim.armies.append({"id": "a_gar", "state": "T_BORDER", "path": [], "posture": "garrison",
		"units": {"infantry": 5}, "strength": 5000.0, "max_strength": 5000.0, "morale": 1.0, "supplies": 1.0, "commander_id": ""})
	var fl: Dictionary = Military.front_line_strength(sim, "MEX")
	check(approx(float(fl.strength), 7000.0, 1e-6), "Front strength = border 6000 + deep 2000*0.5 supply discount")
	check(approx(float(fl.battalions), 7.0, 1e-6), "Battalions expose effective strength/1000 for conflict.tick wiring")
	check(int(fl.armies) == 2, "Rear marching army and garrison posture are excluded")
	check(approx(float(fl.morale), (1.0 * 6000.0 + 0.6 * 2000.0) / 8000.0, 1e-6), "Morale is raw-strength weighted")
	check(float(fl.offense) > 0.0 and float(fl.defense) > 0.0, "Offense/defense include supply discount")
	var empty: Dictionary = Military.front_line_strength(sim, "")
	check(approx(float(empty.strength), 0.0) and int(empty.armies) == 0, "No target yields zero front strength")
	var none: Dictionary = Military.front_line_strength(sim, "GBR")
	check(approx(float(none.strength), 0.0), "Target without owned regions yields zero")
	# Allied staging region adjacent to the target also counts.
	sim.alliances = ["GBR"]
	sim.owners["T_ALLY"] = "GBR"
	sim.regions_meta["T_ALLY"] = {"name": "盟友", "center": [3.0, 0.0], "neighbors": ["T_TARGET"], "terrain": "平原", "population": 1.0}
	sim.armies.append({"id": "a_ally", "state": "T_ALLY", "path": [], "posture": "advance",
		"units": {"infantry": 3}, "strength": 3000.0, "max_strength": 3000.0, "morale": 1.0, "supplies": 1.0, "commander_id": ""})
	var fl2: Dictionary = Military.front_line_strength(sim, "MEX")
	check(approx(float(fl2.strength), 10000.0, 1e-6) and int(fl2.armies) == 3, "Allied adjacent staging army joins the front")
	# A lone rear army never projects power onto the front.
	var sim2 = front_sim()
	sim2.armies[0]["state"] = "T_FAR"
	var fl3: Dictionary = Military.front_line_strength(sim2, "MEX")
	check(approx(float(fl3.strength), 0.0), "Army in the deep rear contributes nothing to the front")

func test_recruitment_helper() -> void:
	check(approx(Military.recruitment_manpower_cost("army"), 4000.0), "Army recruitment batch costs 4000 persons")
	check(approx(Military.recruitment_manpower_cost("navy"), 0.0), "Navy batch is materiel-only by default")
	check(approx(Military.recruitment_manpower_cost("unknown"), 0.0), "Unknown kind costs nothing")
	var sim = fresh()
	sim.manpower_pool = 3999.0
	check(not Military.consume_manpower(sim, Military.recruitment_manpower_cost("army")), "Recruitment batch rejected when pool is short")
	sim.manpower_pool = 4000.0
	check(Military.consume_manpower(sim, Military.recruitment_manpower_cost("army")) and approx(sim.manpower_pool, 0.0), "Recruitment batch drains the pool exactly")

func _initialize() -> void:
	Simulation = load("res://scripts/simulation.gd")
	Military = load("res://scripts/sim/military_engine.gd")
	test_reinforcement_requires_manpower()
	test_battle_casualties_drain_population()
	test_starvation_drains_population()
	test_expand_requires_manpower()
	test_consume_manpower()
	test_return_casualties_proportional()
	test_front_line_strength()
	test_recruitment_helper()
	finish()

func finish() -> void:
	print("MILITARY MANPOWER TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
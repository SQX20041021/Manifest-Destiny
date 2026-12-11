extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const ForexEngine = preload("res://scripts/sim/forex_engine.gd")
const Data = preload("res://scripts/game_data.gd")

var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func approx(a: float, b: float, epsilon: float = 0.0001) -> bool:
	return absf(a - b) <= epsilon


func population_sum(sim: Simulation) -> float:
	var total := 0.0
	for value in sim.region_pops.values():
		total += float(value.get("pop_m", 0.0))
	return total


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var trade_sim := Simulation.new()
	trade_sim.reset("USA")
	trade_sim.week = 1
	trade_sim.ai_ledgers = {}
	trade_sim.trade_partners = [{"cid": "GBR", "dir": "export", "value": 100.0, "exports_to": 80.0, "imports_from": 20.0, "net_balance": 60.0}]
	trade_sim._tick_ai_trade()
	var trade_ledger: Dictionary = trade_sim.ai_ledgers.get("GBR", {})
	check(approx(float(trade_ledger.get("exports_to", 0.0)), 80.0), "AI trade ledger records exports separately")
	check(approx(float(trade_ledger.get("imports_from", 0.0)), 20.0), "AI trade ledger records imports separately")
	check(approx(float(trade_ledger.get("specie_net", 0.0)), 4.8), "AI trade settlement uses the net balance instead of gross turnover")
	var fx_before: float = float(trade_sim.forex_reserves.get("GBP", 0.0))
	ForexEngine.tick_forex(trade_sim)
	check(approx(float(trade_sim.forex_reserves.get("GBP", 0.0)) - fx_before, 8.4), "FX trade inflow uses the net balance instead of gross turnover (got %.3f)" % (float(trade_sim.forex_reserves.get("GBP", 0.0)) - fx_before))
	trade_sim.forex_reserves["GBP"] = 0.0
	trade_sim.treasury = 10000.0
	var treasury_before_shortfall: float = trade_sim.treasury
	trade_sim.trade_partners = [{"cid": "GBR", "dir": "import", "value": 100.0, "exports_to": 0.0, "imports_from": 100.0, "net_balance": -100.0}]
	ForexEngine.tick_forex(trade_sim)
	check(trade_sim.treasury < treasury_before_shortfall, "An FX import shortfall is paid by the treasury instead of being forgiven")

	var reserve_sim := Simulation.new()
	reserve_sim.reset("USA")
	reserve_sim.week = 1
	reserve_sim.gold_reserve = 100000.0
	reserve_sim.silver_reserve = 100000.0
	reserve_sim.reserve_target = 1000.0
	reserve_sim.bullion_weekly_gold = 0.0
	reserve_sim.bullion_weekly_silver = 0.0
	reserve_sim.bond_debt = 0.0
	reserve_sim.bond_holders = {}
	reserve_sim.trade_balance_val = 100.0
	reserve_sim.trade_partners = [{"cid": "GBR", "dir": "export", "value": 100.0, "exports_to": 100.0, "imports_from": 0.0, "net_balance": 100.0}]
	reserve_sim.forex_reserves = {}
	reserve_sim._tick_treasury_and_society()
	check(approx(reserve_sim.gold_reserve, 100000.0) and approx(reserve_sim.silver_reserve, 100000.0), "Trade settlement does not mint metal reserves on top of FX receipts")
	check(float(reserve_sim.forex_reserves.get("GBP", 0.0)) > 0.0, "Trade surplus still creates foreign-currency reserves")

	var migration_sim := Simulation.new()
	migration_sim.reset("USA")
	var owned: Array = migration_sim.owned_region_ids()
	var donor: String = str(owned[0])
	var receiver: String = str(owned[1])
	migration_sim.region_pops[donor] = {"pop_m": 0.001}
	migration_sim.regions_meta[donor]["population"] = 0.001
	migration_sim.region_pops[receiver] = {"pop_m": 1.0}
	migration_sim.regions_meta[receiver]["population"] = 1.0
	migration_sim.buildings[donor] = {}
	migration_sim.buildings[receiver] = {"construction": 1000}
	migration_sim.week = 13
	var before_migration: float = population_sum(migration_sim)
	migration_sim._tick_labor_market()
	check(approx(population_sum(migration_sim), before_migration), "Quarterly migration conserves population when a donor hits its floor")

	var nationalize_sim := Simulation.new()
	nationalize_sim.reset("USA")
	var nationalize_rid: String = str(nationalize_sim.owned_region_ids()[0])
	nationalize_sim.treasury = 1000000000.0
	nationalize_sim.buildings[nationalize_rid] = {"textile": 1}
	nationalize_sim.private_levels[nationalize_rid] = {}
	nationalize_sim.foreign_capital[nationalize_rid] = {"textile": {"GBR": 1}}
	nationalize_sim.ai_ledgers = {}
	var foreign_ledger: Dictionary = nationalize_sim.ai_ledger("GBR")
	var ledger_before: float = float(foreign_ledger.get("treasury", 0.0))
	var country_before: float = float(nationalize_sim.countries["GBR"].get("treasury", 0.0))
	var buyout: float = float(Data.BUILDINGS["textile"].cost) * 0.65
	check(nationalize_sim.nationalize(nationalize_rid, "textile", true), "Foreign-owned building can be nationalized with compensation")
	check(approx(float(nationalize_sim.ai_ledger("GBR").get("treasury", 0.0)) - ledger_before, buyout), "Compensation is credited once to the spendable AI ledger")
	check(approx(float(nationalize_sim.countries["GBR"].get("treasury", 0.0)), country_before), "Compensation is not duplicated in the macro country treasury")

	var capped_sim := Simulation.new()
	capped_sim.reset("USA")
	var capped_rid: String = str(capped_sim.owned_region_ids()[0])
	capped_sim.treasury = 1000000000.0
	capped_sim.buildings[capped_rid] = {"textile": 1}
	capped_sim.private_levels[capped_rid] = {}
	capped_sim.foreign_capital[capped_rid] = {"textile": {"GBR": 1}}
	capped_sim.ai_ledgers = {}
	for i in range(capped_sim.AI_LEDGER_CAP):
		capped_sim.ai_ledgers["DUMMY_%d" % i] = {}
	var capped_result: bool = capped_sim.nationalize(capped_rid, "textile", true)
	check(not capped_result, "Compensated nationalization fails safely when the AI ledger is unavailable (ledger_size=%d result=%s error=%s)" % [capped_sim.ai_ledgers.size(), capped_result, capped_sim.last_error])
	check(int(capped_sim.foreign_capital[capped_rid].textile.get("GBR", 0)) == 1, "Failed compensated nationalization leaves foreign ownership intact")

	var reparations_sim := Simulation.new()
	reparations_sim.reset("USA")
	reparations_sim.war_reparations["MEX"] = {"weeks": 17, "amount": 1234.0}
	DiplomacyEngine.apply_wargoal_outcome(reparations_sim, "MEX", "reparations")
	check(int(reparations_sim.war_reparations["MEX"].weeks) == 17 and approx(float(reparations_sim.war_reparations["MEX"].amount), 1234.0), "A second reparations demand cannot reset an existing schedule")

	print("Economy regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

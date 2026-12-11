extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")

var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var war_sim := Simulation.new()
	war_sim.reset("USA")
	war_sim.ai_ledgers["MEX"] = {"diplo": {"play": {"target": "USA", "phase": "war", "week": 8}}}
	war_sim.relations["MEX"] = 80
	war_sim.influence = 100.0
	check(not war_sim.sign_treaty("MEX", "trade_pact"), "AI-initiated war blocks friendly treaties through the legacy entry point")
	var draft: Dictionary = DiplomacyEngine.evaluate_treaty_draft(war_sim, "MEX", ["trade_pact"], {"roll": 0.0})
	check(not bool(draft.get("can_ratify", false)), "AI-initiated war blocks friendly treaty drafts")

	var port_sim := Simulation.new()
	port_sim.reset("USA")
	port_sim.owners["STATE_CALIFORNIA"] = "USA"
	var prestige_before: float = port_sim.prestige_bonus
	DiplomacyEngine.apply_wargoal_outcome(port_sim, "MEX", "take_treaty_port", "STATE_CALIFORNIA")
	check(not ("MEX" in port_sim.treaty_ports), "A failed treaty-port cession does not register the treaty port")
	check(is_equal_approx(port_sim.prestige_bonus, prestige_before), "A failed treaty-port cession grants no prestige")
	var repeated_port_sim := Simulation.new()
	repeated_port_sim.reset("USA")
	repeated_port_sim.create_treaty_port("STATE_SONORA", "USA")
	var repeated_prestige: float = repeated_port_sim.prestige_bonus
	var repeated_children: int = repeated_port_sim.region_splits.size()
	DiplomacyEngine.apply_wargoal_outcome(repeated_port_sim, "MEX", "take_treaty_port", "STATE_SONORA")
	check(repeated_port_sim.region_splits.size() == repeated_children and is_equal_approx(repeated_port_sim.prestige_bonus, repeated_prestige), "A state that already has a treaty port cannot grant a second one")
	for rid in port_sim.owners.keys():
		if str(port_sim.owners[rid]) == "MEX":
			port_sim.owners[rid] = "USA"
	var no_port_draft: Dictionary = DiplomacyEngine.evaluate_treaty_draft(port_sim, "MEX", ["treaty_port"], {"roll": 0.0})
	check(not ("treaty_port" in no_port_draft.get("valid_clauses", [])), "Treaty draft rejects a port clause when the target owns no candidate region")

	var naval_sim := Simulation.new()
	naval_sim.reset("USA")
	naval_sim.regions_meta["T_INLAND"] = {"name": "内陆测试州", "center": [0.0, 0.0], "neighbors": [], "coastal": false, "population": 1.0}
	naval_sim.owners["T_INLAND"] = "MEX"
	naval_sim.fleets = [{"id": "f_test", "node": "channel", "units": {"frigates": 1}, "strength": 100.0, "max_strength": 100.0}]
	check(not MilitaryEngine.order_fleet(naval_sim, "f_test", "channel", "naval_invasion", "T_INLAND"), "Fleets cannot order a naval invasion against an inland region")

	print("Diplomacy and military regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

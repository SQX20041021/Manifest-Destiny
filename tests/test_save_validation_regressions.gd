extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")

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
	var sim := Simulation.new()
	sim.reset("USA")

	var missing_bond: Dictionary = sim.snapshot()
	missing_bond.erase("bond_debt")
	check(sim.valid_save(missing_bond), "A save missing the optional bond_debt field is migrated instead of rejected")
	check(is_equal_approx(float(missing_bond.get("bond_debt", -1.0)), 0.0), "Missing bond_debt migrates to zero")

	var bad_commanders: Dictionary = sim.snapshot()
	bad_commanders.commanders["BAD_COMMANDER"] = "not a dictionary"
	check(not sim.valid_save(bad_commanders), "Malformed commander entries are rejected during validation")
	var bad_commander_stat: Dictionary = sim.snapshot()
	bad_commander_stat.commanders["BAD_COMMANDER"] = {"offense": "not-a-number"}
	check(not sim.valid_save(bad_commander_stat), "Malformed commander combat stats are rejected during validation")

	var bad_relations: Dictionary = sim.snapshot()
	bad_relations.relations["BAD_RELATION"] = {"nested": true}
	check(not sim.valid_save(bad_relations), "Malformed extra relation entries are rejected during validation")

	var clean_snapshot: Dictionary = sim.snapshot()
	sim.dynamic_countries["REV_TEST"] = {"id": "REV_TEST", "name": "测试革命国", "color": "ffffff", "primary_cultures": []}
	sim.countries["REV_TEST"] = sim.dynamic_countries["REV_TEST"].duplicate(true)
	check(sim.valid_save(clean_snapshot), "A valid save is not rejected because the current session has extra dynamic countries")
	var stale_dynamic_owner: Dictionary = clean_snapshot.duplicate(true)
	stale_dynamic_owner.owners["STATE_NEW_YORK"] = "REV_TEST"
	check(not sim.valid_save(stale_dynamic_owner), "A save cannot reference a dynamic country that exists only in the current session")

	var split_sim := Simulation.new()
	split_sim.reset("USA")
	var split_child: String = split_sim.split_region("STATE_NEW_YORK", "GBR")
	var split_snapshot: Dictionary = split_sim.snapshot()
	check(str(split_snapshot.initial_owners.get(split_child, "")) == "USA", "Ordinary split regions preserve their original owner in snapshots")

	var port_sim := Simulation.new()
	port_sim.reset("USA")
	var port_child: String = port_sim.create_treaty_port("STATE_SONORA", "USA")
	check(port_child != "", "Treaty port child region is created")
	var port_snapshot: Dictionary = port_sim.snapshot()
	check(port_snapshot.has("initial_owners") and str(port_snapshot.initial_owners.get(port_child, "")) == "MEX", "Snapshot preserves the original owner of a runtime treaty-port child")
	var save_path: String = "user://manifest-bugfix-initial-owners.json"
	check(port_sim.save_game(save_path), "Campaign with a runtime treaty port saves")
	var loaded := Simulation.new()
	loaded.reset("USA")
	check(loaded.load_game(save_path), "Campaign with a runtime treaty port loads")
	check(str(loaded.initial_owners.get(port_child, "")) == "MEX", "Runtime treaty-port original owner survives load")
	DirAccess.remove_absolute(save_path)

	print("Save validation regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

var failures: Array[String] = []
var checks := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh():
	var sim = load("res://scripts/simulation.gd").new()
	sim.reset("USA")
	return sim

func _initialize() -> void:
	var sim = fresh()
	check(sim.player == "USA" and sim.owners.get("STATE_NEW_YORK", "") == "USA", "USA owns New York")
	check(sim.goods.has("copper") and sim.goods.has("arms"), "New goods exist")
	for i in range(6):
		check(sim.enqueue("STATE_NEW_YORK", "farm"), "Queue accepts project %d" % i)
	check(sim.enqueue("STATE_NEW_YORK", "copper"), "Queue supports deep backlog beyond 6 items")
	check(sim.queue.size() == 7, "Queue stores all 7 projects")
	check(sim.move_build(6, -1) and sim.queue[5].building == "copper", "move_build reorders government queue priority")
	check(sim.toggle_gov_construction() and sim.gov_construction_paused, "toggle_gov_construction pauses government queue")
	check(not sim.toggle_gov_construction() and not sim.gov_construction_paused, "toggle_gov_construction resumes government queue")
	check(sim.construction_efficiency >= 0.4 and sim.construction_efficiency <= 1.0, "construction_efficiency tracks materials supply")
	var cash: float = sim.treasury
	sim.cancel_project(0)
	check(sim.treasury > cash, "Cancel refunds treasury")
	check(not sim.enqueue("STATE_CALIFORNIA", "farm"), "Foreign region rejected")
	# 场景数据重生后 USA 初始已研究 mechanization（engines 的前置科技）：
	# 先摘除再断言锁定，保持对科技门本身的验证。
	sim.completed_tech.erase("mechanization")
	check(not sim.enqueue("STATE_NEW_YORK", "engines"), "Tech-locked building rejected")
	var sim2 = fresh()
	sim2.enqueue("STATE_NEW_YORK", "copper")
	for _i in range(4):
		sim2.tick()
		if not sim2.active_event.is_empty():
			sim2.choose_event(1)
	check(sim2.buildings["STATE_NEW_YORK"].get("copper", 0) == 0, "400 CP copper mine does not complete unrealistically in 4 weeks")
	for _i in range(48):
		sim2.tick()
		if not sim2.active_event.is_empty():
			sim2.choose_event(1)
	check(sim2.buildings["STATE_NEW_YORK"].get("copper", 0) > 0, "Copper mine completes realistically by 52 weeks under CP cap")
	var rev0: float = sim2.tariff_revenue
	sim2.set_tariff("grain", 3)
	check(sim2.tariffs.grain == 3, "Tariff set")
	check(not sim2.set_tariff("grain", 9), "Invalid tariff rejected")
	var sim3 = fresh()
	var before: int = sim3.private_levels["STATE_NEW_YORK"].get("textile", 0)
	check(sim3.privatize("STATE_NEW_YORK", "textile"), "Privatize succeeds")
	check(sim3.private_levels["STATE_NEW_YORK"].textile == before + 1, "Private level increases")
	# 同上：USA 初始已含 mechanization，先摘除验证 PM 科技门，再放回（避免重复项
	# 触发存档校验的 completed_tech 去重拒绝）。
	sim3.completed_tech.erase("mechanization")
	check(not sim3.set_production_method("STATE_NEW_YORK", "textile", "steam"), "Steam locked before tech")
	sim3.completed_tech.append("mechanization")
	var ny_tex_lv0: int = int(sim3.buildings["STATE_NEW_YORK"].get("textile", 0))
	check(sim3.set_production_method("STATE_NEW_YORK", "textile", "steam"), "Steam unlocked after tech and queued as refit")
	check(sim3.queued_refit_index("STATE_NEW_YORK", "textile") >= 0, "Active building PM switch enters construction queue as refit")
	check(sim3.queued_building_count("STATE_NEW_YORK", "textile") == 0, "Refit project does not inflate queued_building_count")
	check(sim3.save_game("user://sim-core.json"), "Core save with queued refit succeeds")
	var loaded = fresh()
	check(loaded.load_game("user://sim-core.json"), "Core load with queued refit succeeds")
	check(loaded.private_levels == sim3.private_levels, "Ownership roundtrips")
	check(loaded.production_methods == sim3.production_methods, "Methods roundtrip")
	check(loaded.queued_refit_index("STATE_NEW_YORK", "textile") >= 0, "Queued refit survives JSON roundtrip")
	check(loaded.tariffs == sim3.tariffs, "Tariffs roundtrip")
	for _rw in range(20):
		if str(loaded.production_methods.get("STATE_NEW_YORK", {}).get("textile", "basic")) == "steam":
			break
		loaded.tick()
		if not loaded.active_event.is_empty():
			loaded.choose_event(0)
	check(str(loaded.production_methods.get("STATE_NEW_YORK", {}).get("textile", "basic")) == "steam", "Refit completes within short weeks and switches PM")
	check(int(loaded.buildings["STATE_NEW_YORK"].get("textile", 0)) == ny_tex_lv0, "Completed refit does not add extra building levels")
	print("SIMULATION TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

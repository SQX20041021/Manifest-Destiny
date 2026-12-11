extends SceneTree

const CommonEvents = preload("res://scripts/data/common_events.gd")

var checks := 0
var failures: Array[String] = []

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
	for good in ["coffee", "tea", "sugar", "silk", "porcelain", "paper", "electricity", "automobiles", "rubber", "oil", "ammunition", "artillery"]:
		check(sim.goods.has(good), "New good %s exists" % good)
	for building in ["university", "government_admin", "barracks", "naval_base", "power_plant", "auto_factory", "tea_plantation", "paper_mill"]:
		check(load("res://scripts/game_data.gd").BUILDINGS.has(building), "New building %s exists" % building)
	var admin_before: float = sim.bureaucracy
	sim.buildings["STATE_NEW_YORK"]["government_admin"] = int(sim.buildings["STATE_NEW_YORK"].get("government_admin", 0)) + 2
	sim.recalculate()
	check(sim.bureaucracy > admin_before, "Administrative buildings raise bureaucracy")
	sim.completed_tech.append("education")
	sim.buildings["STATE_NEW_YORK"]["university"] = 2
	sim.recalculate()
	check(sim.innovation >= 5.0, "Universities raise innovation")
	var auth_before: float = sim.authority
	check(sim.start_law("police"), "New law can be proposed")
	check(sim.authority == auth_before - 20.0, "Proposing a law costs authority")
	sim.authority = 5.0
	check(not sim.start_law("welfare"), "Low authority blocks a new law")
	var ev_sim = fresh()
	ev_sim.relations["FRA"] = 40
	ev_sim.active_event = {"id": "credit_investment_invited", "title": "资本叩门", "tag": "经济",
		"body": "test", "a": "授予", "a_effect": "", "b": "婉拒", "b_effect": "", "partner_cid": "FRA", "partner_name": "法国"}
	var rights_before: int = ev_sim.investment_rights.size()
	check(ev_sim.choose_event(0), "Common event option resolves")
	check(ev_sim.investment_rights.size() == rights_before + 1, "Granting an investment right takes effect")
	var ev_sim2 = fresh()
	ev_sim2.relations["FRA"] = 40
	ev_sim2.active_event = {"id": "credit_investment_invited", "title": "资本叩门", "tag": "经济",
		"body": "test", "a": "授予", "a_effect": "", "b": "婉拒", "b_effect": "", "partner_cid": "FRA", "partner_name": "法国"}
	var rel_b: int = int(ev_sim2.relations["FRA"])
	ev_sim2.choose_event(1)
	check(int(ev_sim2.relations["FRA"]) < rel_b, "Declining an investment offer costs relations")
	var save_sim = fresh()
	save_sim.authority = 42.0
	save_sim.buildings["STATE_NEW_YORK"]["government_admin"] = 1
	save_sim.recalculate()
	check(save_sim.save_game("user://campaign-content.json"), "Content campaign saves")
	var loaded = fresh()
	check(loaded.load_game("user://campaign-content.json"), "Content campaign loads")
	check(loaded.authority == 42.0, "Authority survives save")
	check(loaded.bureaucracy == save_sim.bureaucracy, "Bureaucracy survives save")
	check(loaded.innovation == save_sim.innovation, "Innovation survives save")
	var bad = save_sim.snapshot()
	bad.authority = 500.0
	check(not save_sim.valid_save(bad), "Out-of-range authority rejected")
	var data_script = load("res://scripts/game_data.gd")
	var gbr = load("res://scripts/simulation.gd").new()
	gbr.reset("GBR")
	check(gbr.capital_region() == "STATE_HOME_COUNTIES", "Britain capital focuses London")
	check("mechanization" in gbr.completed_tech and "protectionism" in gbr.passed_laws, "Britain starts industrialized")
	check("BIC" in gbr.subject_ids() and int(gbr.relations.get("BIC", 0)) >= 55, "Britain recognizes subjects and high relations")
	check(gbr.valid_save(gbr.snapshot()), "Asymmetric Britain start passes save validation")
	check(gbr.save_game("user://campaign-gbr.json"), "Britain scenario saves")
	var gbr_loaded = fresh()
	check(gbr_loaded.load_game("user://campaign-gbr.json") and gbr_loaded.player == "GBR" and gbr_loaded.capital_region() == "STATE_HOME_COUNTIES", "Britain save reloads")
	var chi = load("res://scripts/simulation.gd").new()
	chi.reset("CHI")
	check(chi.capital_region() == "STATE_BEIJING", "Qing capital focuses Zhili/Beijing")
	check(chi.buildings.get("STATE_JIANGXI", {}).get("porcelain_kiln", 0) >= 3, "Qing starts with Jingdezhen porcelain kilns")
	check("TIB" in chi.subject_ids(), "Qing suzerain tracks Tibet")
	check(gbr.effective_group_clout("工业家") > chi.effective_group_clout("工业家"), "Dynamic clout distinguishes industrial vs agrarian empires")
	check(chi.effective_group_clout("地主") > gbr.effective_group_clout("地主"), "Qing landowners hold higher political clout than Britain")
	var aff_coal = load("res://scripts/simulation.gd").new()
	aff_coal.reset("USA")
	aff_coal.buildings = {"STATE_PENNSYLVANIA": {"steel": 1, "rail": 1}}
	aff_coal.private_levels = {"STATE_PENNSYLVANIA": {}}
	aff_coal.production_methods = {"STATE_PENNSYLVANIA": {}}
	aff_coal.recalculate()
	var steel_coal_supply: float = aff_coal.goods.steel.supply
	aff_coal.buildings = {"STATE_MAINE": {"steel": 1, "rail": 1}}
	aff_coal.private_levels = {"STATE_MAINE": {}}
	aff_coal.production_methods = {"STATE_MAINE": {}}
	aff_coal.recalculate()
	var steel_wood_supply: float = aff_coal.goods.steel.supply
	check(data_script.has_resource_affinity("煤炭", "steel") and steel_coal_supply > steel_wood_supply, "Regional coal resource boosts steel output by +25%")
	var ev_chi = load("res://scripts/simulation.gd").new()
	ev_chi.reset("CHI")
	for _w in range(8):
		ev_chi.tick()
	# 开局不强制触发历史风味事件；若触发，则必须是 CommonEvents 中的周期性普遍事件。
	var fired_id: String = str(ev_chi.active_event.get("id", ""))
	var fired_spec: Dictionary = CommonEvents.get_by_id(fired_id)
	check(fired_id == "" or (not fired_spec.is_empty() and str(fired_spec.get("trigger_mode", "")) == "periodic"), "Early Qing event is a registered periodic common event (%s)" % fired_id)
	var ms_sim = load("res://scripts/simulation.gd").new()
	ms_sim.reset("PRU")
	ms_sim.completed_tech.append("railways")
	ms_sim.buildings["STATE_BRANDENBURG"]["rail"] = 4
	ms_sim.tick()
	check(ms_sim.milestone_status("iron_arteries").get("done", false), "Secondary era milestone iron_arteries triggers and completes")
	ms_sim.prestige = 120
	ms_sim.tick()
	check(not ms_sim.milestone_status("great_power_zenith").get("done", false), "Great power zenith waits until GDP actually exceeds £450M")
	print("CONTENT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

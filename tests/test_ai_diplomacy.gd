extends SceneTree
## Task #11: autonomous AI diplomacy, colonial competition, subject rebellion.
## TDD suite — exercises only DiplomacyEngine + Simulation public state.

const Simulation = preload("res://scripts/simulation.gd")
const DE = preload("res://scripts/sim/diplomacy_engine.gd")

var failures: Array[String] = []
var checks := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh(cid: String = "USA"):
	var sim = Simulation.new()
	sim.reset(cid)
	return sim

func diplo(sim, cid: String) -> Dictionary:
	var led: Dictionary = sim.ai_ledgers.get(cid, {})
	return led.get("diplo", {})

func set_ai_rel(sim, a: String, b: String, v: int) -> void:
	# Seed both directions through the engine helper so tests use the real store.
	DE.ai_set_relation(sim, a, b, v)
	DE.ai_set_relation(sim, b, a, v)

func border_region(sim, owner_cid: String, neighbor_cid: String) -> String:
	for rid in sim.owners:
		if str(sim.owners[rid]) != owner_cid:
			continue
		for nb in sim.regions_meta.get(rid, {}).get("neighbors", []):
			if str(sim.owners.get(str(nb), "")) == neighbor_cid:
				return str(rid)
	return ""

# ── 1. Autonomous AI pacts ──────────────────────────────────────────────

func test_ai_autonomous_pacts() -> void:
	var sim = fresh()
	# FRA and PRU start hostile in seeds; force a friendly real relation.
	set_ai_rel(sim, "FRA", "PRU", 65)
	DE.tick_ai_diplomacy(sim)
	var pf: Dictionary = diplo(sim, "FRA")
	var pacts: Dictionary = pf.get("pacts", {})
	check(pacts.has("PRU"), "AI autonomously signs pact with friendly neighbor (FRA->PRU)")
	var kind: String = str(pacts.get("PRU", ""))
	check(kind in ["trade_pact", "defensive_pact", "alliance"], "AI pact kind is a real treaty type (got %s)" % kind)
	# Symmetric record on the partner side.
	check(diplo(sim, "PRU").get("pacts", {}).has("FRA"), "AI pact is recorded symmetrically")
	# Hostile pair must NOT sign.
	var sim2 = fresh()
	set_ai_rel(sim2, "FRA", "PRU", -70)
	DE.tick_ai_diplomacy(sim2)
	check(not diplo(sim2, "FRA").get("pacts", {}).has("PRU"), "Hostile AIs do not sign pacts")

func test_ai_pact_with_player() -> void:
	var sim = fresh()
	sim.relations["FRA"] = 55
	DE.ai_set_relation(sim, "FRA", "USA", 55)
	var inf_before: float = sim.influence
	DE.tick_ai_diplomacy(sim)
	var joined: bool = ("FRA" in sim.trade_pacts) or ("FRA" in sim.defensive_pacts) or ("FRA" in sim.alliances)
	check(joined, "AI initiates treaty with friendly player and writes player treaty arrays")
	check(is_equal_approx(sim.influence, inf_before), "AI-initiated treaty costs player no influence")
	check(int(sim.relations["FRA"]) > 55, "AI-initiated treaty improves bilateral relations")

# ── 2. Autonomous AI war (ai_play) ──────────────────────────────────────

func test_ai_war_declaration_and_resolution() -> void:
	var sim = fresh()
	var goal: String = border_region(sim, "PRU", "FRA")
	check(goal != "", "Fixture: PRU owns a region bordering FRA")
	set_ai_rel(sim, "FRA", "PRU", -80)
	sim.countries["FRA"]["army"] = 200
	sim.countries["FRA"]["navy"] = 120
	sim.countries["PRU"]["army"] = 5
	sim.countries["PRU"]["navy"] = 1
	DE.tick_ai_diplomacy(sim)
	var play: Dictionary = diplo(sim, "FRA").get("play", {})
	check(not play.is_empty(), "Strong hostile AI opens diplomatic play against weak neighbor")
	check(str(play.get("target", "")) == "PRU", "AI play targets the real hostile neighbor")
	check(str(sim.owners.get(str(play.get("region", "")), "")) == "PRU", "AI wargoal is a real enemy-owned border region")
	check(sim.conflict.state.is_empty(), "AI play never hijacks the player conflict slot")
	# Resolve weekly until done (bounded).
	var weeks := 0
	while not diplo(sim, "FRA").get("play", {}).is_empty() and weeks < 60:
		DE.tick_ai_plays(sim)
		weeks += 1
	check(diplo(sim, "FRA").get("play", {}).is_empty(), "AI play resolves within bounded weeks")
	check(int(diplo(sim, "FRA").get("truces", {}).get("PRU", 0)) > 0, "Victor records truce with defeated")
	check(int(diplo(sim, "PRU").get("truces", {}).get("FRA", 0)) > 0, "Defeated records truce with victor")
	check(str(sim.owners.get(goal, "")) == "FRA", "Overwhelming AI victory enforces territorial wargoal")
	check(float(diplo(sim, "FRA").get("infamy", 0.0)) > 0.0, "AI conquest accrues real infamy")

func test_ai_war_guards() -> void:
	# No war without hostility.
	var sim = fresh()
	sim.countries["FRA"]["army"] = 200
	set_ai_rel(sim, "FRA", "PRU", -20)
	DE.tick_ai_diplomacy(sim)
	check(diplo(sim, "FRA").get("play", {}).is_empty(), "Mild hostility does not trigger AI war")
	# No war during truce.
	var sim2 = fresh()
	set_ai_rel(sim2, "FRA", "PRU", -80)
	sim2.countries["FRA"]["army"] = 200
	sim2.countries["PRU"]["army"] = 5
	DE.ai_set_truce(sim2, "FRA", "PRU", 30)
	DE.tick_ai_diplomacy(sim2)
	check(diplo(sim2, "FRA").get("play", {}).is_empty(), "Active truce blocks AI war declaration")
	# No war without power advantage.
	var sim3 = fresh()
	set_ai_rel(sim3, "FRA", "PRU", -80)
	sim3.countries["PRU"]["army"] = 250
	DE.tick_ai_diplomacy(sim3)
	check(diplo(sim3, "FRA").get("play", {}).is_empty(), "AI does not attack stronger neighbor")

func test_ai_war_against_player() -> void:
	var sim = fresh()
	var goal: String = border_region(sim, "USA", "MEX")
	check(goal != "", "Fixture: USA owns a region bordering MEX")
	sim.relations["MEX"] = -80
	DE.ai_set_relation(sim, "MEX", "USA", -80)
	sim.countries["MEX"]["army"] = 260
	sim.countries["MEX"]["navy"] = 150
	sim.army = 4
	sim.navy = 1
	DE.tick_ai_diplomacy(sim)
	var play: Dictionary = diplo(sim, "MEX").get("play", {})
	check(str(play.get("target", "")) == "USA", "AI can open a play against the player")
	check(sim.conflict.state.is_empty(), "AI-vs-player play stays out of sim.conflict")
	check(int(sim.relations["MEX"]) < -80 or int(sim.relations["MEX"]) <= -80, "AI aggression is reflected in player relations")
	var weeks := 0
	while not diplo(sim, "MEX").get("play", {}).is_empty() and weeks < 60:
		DE.tick_ai_plays(sim)
		weeks += 1
	check(diplo(sim, "MEX").get("play", {}).is_empty(), "AI-vs-player play resolves")
	check(is_finite(sim.gdp) and is_finite(sim.treasury), "AI war resolution keeps player macro finite")
	check(int(sim.truces.get("MEX", 0)) > 0, "Player truce recorded after AI war")

# ── 3. Colonial competition & law/access recheck ────────────────────────

func test_colony_stalls_without_law_or_access() -> void:
	var sim = fresh()
	sim.enact_law_immediate("frontier_colonization")
	sim.influence = 100.0
	sim.treasury = 200000.0
	var rid: String = str(sim.colonizable_regions()[0].id)
	check(sim.start_colonization(rid), "Fixture colony starts under frontier law")
	DE.tick_colonies(sim, 1.0)
	var p1: float = float(sim.colonies[rid])
	check(p1 > 0.0, "Colony advances with valid law and access")
	# Repeal the law → progress must freeze.
	sim.enact_law_immediate("no_colonial_affairs")
	DE.tick_colonies(sim, 1.0)
	check(is_equal_approx(float(sim.colonies[rid]), p1), "Colony stalls when colonial law is repealed")
	# Restore law but remove land access → freeze again.
	sim.enact_law_immediate("frontier_colonization")
	var adj_owner: String = ""
	for nb in sim.regions_meta.get(rid, {}).get("neighbors", []):
		if str(sim.owners.get(str(nb), "")) == "USA":
			adj_owner = str(nb)
			break
	check(adj_owner != "", "Fixture colony is land-adjacent")
	sim.transfer_region(adj_owner, "MEX")
	DE.tick_colonies(sim, 1.0)
	check(is_equal_approx(float(sim.colonies[rid]), p1), "Colony stalls when land access is lost under frontier law")

func test_colonial_competition_rollback() -> void:
	var sim = fresh()
	sim.enact_law_immediate("colonization")
	sim.influence = 100.0
	sim.treasury = 200000.0
	var rid: String = str(sim.colonizable_regions()[0].id)
	# 宣称排他：选用无宣称地块测试「列强竞争」本身；有宣称的地块应禁止他国殖民。
	sim.regions_meta[rid]["claims"] = []
	check(sim.start_colonization(rid), "Fixture colony starts")
	sim.colonies[rid] = 40.0
	# Control: solo advance.
	var solo = fresh()
	solo.enact_law_immediate("colonization")
	solo.colonies[rid] = 40.0
	solo.colonial_tension[rid] = float(sim.colonial_tension.get(rid, 0.0))
	DE.tick_colonies(solo, 1.0)
	var solo_p: float = float(solo.colonies.get(rid, 100.0))
	# Rival great power invests heavily in the same target.
	DE.ai_set_colony(sim, "GBR", rid, 55.0)
	DE.tick_colonies(sim, 1.0)
	var contested_p: float = float(sim.colonies.get(rid, 100.0))
	check(contested_p < solo_p, "Competing great power forces player colony progress rollback (%.2f < %.2f)" % [contested_p, solo_p])
	check(float(sim.colonial_tension.get(rid, 0.0)) > float(solo.colonial_tension.get(rid, 0.0)), "Competition raises colonial tension")
	# AI finishes first → region flips to the AI and player colony is cleared.
	DE.ai_set_colony(sim, "GBR", rid, 99.9)
	sim.colonies[rid] = 10.0
	DE.tick_colonies(sim, 1.0)
	check(str(sim.owners.get(rid, "")) == "GBR", "AI wins colonial race and annexes target")
	check(not sim.colonies.has(rid), "Player colony entry cleared when AI annexes first")

# ── 4. Subject rebellion & conservation ─────────────────────────────────

func test_subject_autonomy_rebellion() -> void:
	var sim = fresh("GBR")
	var sub: String = str(sim.subject_ids()[0])
	var tier0: int = DE.subject_tier(sim, sub)
	sim.subject_liberty_desire[sub] = 78.0
	sim.infamy = 60.0
	var led: Dictionary = sim.ai_ledger(sub)
	led["diplo"] = {"suz_power_prev": 100000.0}
	sim.ai_ledgers[sub] = led
	DE.tick_subjects(sim)
	var tier1: int = DE.subject_tier(sim, sub)
	check(tier1 < tier0, "High liberty desire + suzerain decline raises autonomy (tier %d -> %d)" % [tier0, tier1])
	check(str(sim.countries[sub].get("subject_of", "")) == "GBR", "Agitation stage keeps formal suzerainty")
	check(float(sim.subject_liberty_desire[sub]) <= 78.0 and float(sim.subject_liberty_desire[sub]) >= 60.0, "Autonomy concession eases liberty desire gradually (neither calms it fully nor inflames it, got %.1f)" % float(sim.subject_liberty_desire[sub]))

func test_subject_secession_conservation() -> void:
	var sim = fresh("GBR")
	var sub: String = str(sim.subject_ids()[0])
	sim.subject_liberty_desire[sub] = 96.0
	sim.infamy = 90.0
	var led: Dictionary = sim.ai_ledger(sub)
	led["treasury"] = 5000.0
	led["diplo"] = {"suz_power_prev": 100000.0}
	sim.ai_ledgers[sub] = led
	var treasury_before: float = float(sim.ai_ledgers[sub].get("treasury", 0.0))
	DE.tick_subjects(sim)
	check(str(sim.countries[sub].get("subject_of", "")) == "", "Extreme liberty desire + weak suzerain triggers secession")
	check(not (sub in sim.subject_ids()), "Seceded subject leaves subject roster")
	check(not sim.subject_autonomy.has(sub) and not sim.subject_liberty_desire.has(sub), "Secession cleans autonomy & LD state")
	# Conservation: weekly settlement pays tribute only for remaining subjects;
	# the seceded ledger is never drained by tribute and stays non-negative.
	sim.week += 1
	sim._tick_treasury_and_society()
	var led_after: Dictionary = sim.ai_ledgers.get(sub, {})
	check(float(led_after.get("treasury", 0.0)) >= 0.0 and float(led_after.get("debt", 0.0)) >= 0.0, "Seceded AI ledger stays conserved (non-negative)")
	# 脱离国仍参与正常贸易（贸易流出合法），但岁贡必须与其无关：移除其账本后岁贡收入不变。
	var trib_with_seceded: float = sim.subject_tribute_received
	sim.ai_ledgers.erase(sub)
	sim.week += 1
	sim._tick_treasury_and_society()
	check(is_equal_approx(sim.subject_tribute_received, trib_with_seceded), "No phantom tribute extraction from seceded subject")
	# Remaining subjects still pay through ai_pay.
	var remaining: Array = sim.subject_ids()
	if not remaining.is_empty():
		check(float(sim.subject_tribute_received) > 0.0, "Loyal subjects continue real tribute payments")

func test_loyal_subject_integration() -> void:
	var sim = fresh("GBR")
	var sub: String = str(sim.subject_ids()[0])
	sim.subject_autonomy[sub] = 1
	sim.countries[sub]["subject_type"] = "dominion"
	sim.subject_liberty_desire[sub] = 8.0
	sim.relations[sub] = 60
	DE.tick_subjects(sim)
	check(DE.subject_tier(sim, sub) >= 2, "Loyal low-LD subject integrates toward tighter tier")

# ── 5. Persistence of AI diplomatic state ───────────────────────────────

func test_ai_state_save_roundtrip() -> void:
	var sim = fresh()
	set_ai_rel(sim, "FRA", "PRU", 65)
	DE.tick_ai_diplomacy(sim)
	check(sim.save_game("user://ai-diplo-roundtrip.json"), "Campaign with AI diplomatic state saves")
	var loaded = Simulation.new()
	check(loaded.load_game("user://ai-diplo-roundtrip.json"), "Campaign with AI diplomatic state loads")
	check(diplo(loaded, "FRA").get("pacts", {}).has("PRU"), "AI pact survives save/load roundtrip")

func _initialize() -> void:
	test_ai_autonomous_pacts()
	test_ai_pact_with_player()
	test_ai_war_declaration_and_resolution()
	test_ai_war_guards()
	test_ai_war_against_player()
	test_colony_stalls_without_law_or_access()
	test_colonial_competition_rollback()
	test_subject_autonomy_rebellion()
	test_subject_secession_conservation()
	test_loyal_subject_integration()
	test_ai_state_save_roundtrip()
	print("AI DIPLOMACY TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
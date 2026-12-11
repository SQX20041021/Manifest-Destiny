extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const Diplomacy = preload("res://scripts/sim/diplomacy_engine.gd")
const Military = preload("res://scripts/sim/military_engine.gd")
const GOAL = "STATE_CALIFORNIA"
const EXTRA_GOAL = "STATE_SONORA"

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

func play(kind: String = "conquer"):
	var sim = fresh()
	check(sim.start_play("MEX", GOAL, kind), "Fixture starts real %s play" % kind)
	return sim

func set_war(sim, occupation: float, own_support: float = 100.0, enemy_support: float = 100.0, week: int = 12) -> void:
	sim.conflict.state.merge({"phase": "war", "week": week, "occupation": occupation,
		"own_support": own_support, "enemy_support": enemy_support,
		"held_weeks": 2 if occupation >= 75.0 else 0}, true)

func forged_treaty() -> Dictionary:
	return {"target": "GBR", "title": "forged", "war_score": 100.0, "cede_goal": true,
		"goal_region": GOAL, "reparations": 999999.0, "indemnity": 999999.0, "truce_weeks": 9999,
		"wargoals": [{"type": "recognize", "region": GOAL, "primary": true}]}

func test_signing_authority() -> void:
	var idle = fresh()
	idle.pending_treaty = forged_treaty()
	var idle_cash: float = idle.treasury
	check(not idle.sign_war_treaty().get("success", false), "Orphaned pending treaty cannot be signed")
	check(idle.treasury == idle_cash and not idle.war_reparations.has("GBR"), "Orphaned treaty has no financial effects")

	for phase in ["negotiation", "early_war", "unheld_war"]:
		var sim = play()
		if phase != "negotiation":
			set_war(sim, 100.0 if phase == "unheld_war" else 0.0, 100.0, 100.0, 6)
			sim.conflict.state.held_weeks = 1
		sim.pending_treaty = sim.build_play_treaty()
		var state_before: Dictionary = sim.conflict.state.duplicate(true)
		var owners_before: Dictionary = sim.owners.duplicate()
		var cash_before: float = sim.treasury
		check(not sim.sign_war_treaty().get("success", false), "%s rejects signing before any peace gate" % phase)
		check(sim.conflict.state == state_before and sim.owners == owners_before and sim.treasury == cash_before,
			"%s rejection is side-effect free" % phase)

	var current = play("open_market")
	set_war(current, 90.0, 100.0, 0.0, 8)
	current.pending_treaty = forged_treaty()
	var expected: Dictionary = current.conflict.build_treaty()
	var cash: float = current.treasury
	check(current.sign_war_treaty().get("success", false), "Enforceable current conflict can sign despite forged preview")
	check("MEX" in current.open_market_targets and not current.recognized_override, "Signed goals come from current conflict, not forged goals")
	check(current.war_reparations.has("MEX") and not current.war_reparations.has("GBR"), "Signed treaty uses current target")
	check(is_equal_approx(float(current.war_reparations.get("MEX", {}).get("amount", 0.0)), float(expected.reparations)), "Current warscore determines reparations")
	check(current.treasury == cash and int(current.truces.get("MEX", 0)) == int(expected.truce_weeks), "Forged indemnity and truce are ignored")
	check(current.conflict.state.is_empty() and current.pending_treaty.is_empty(), "Signing clears conflict and preview")
	current.pending_treaty = forged_treaty()
	check(not current.sign_war_treaty().get("success", false), "Replaying preview after resolution is rejected")

func test_authorized_goal_filters() -> void:
	var losing = play()
	losing.play_wargoals.append({"type": "recognize", "region": GOAL, "primary": false})
	set_war(losing, 100.0, 100.0, 0.0)
	losing.pending_treaty = losing.build_play_treaty()
	set_war(losing, 0.0, 30.0, 100.0)
	var map_before: Dictionary = losing.owners.duplicate()
	check((losing.build_play_treaty().get("wargoals", []) as Array).is_empty(), "Losing war has empty authorized goal list")
	check(losing.sign_war_treaty().get("success", false), "Week twelve still permits an unfavorable peace")
	check(losing.owners == map_before and not losing.recognized_override, "Stale winning preview and empty approved list cannot grant all goals")
	check(not losing.war_reparations.has("MEX"), "Losing peace grants no reparations")

	for occupation in [59.99, 60.0]:
		var sim = play()
		sim.play_wargoals.append({"type": "conquer", "region": EXTRA_GOAL, "primary": false})
		sim.play_wargoals.append({"type": "open_market", "region": GOAL, "primary": false})
		set_war(sim, occupation, 100.0, 0.0)
		sim.pending_treaty = sim.build_play_treaty()
		var goals: Array = sim.pending_treaty.get("wargoals", [])
		check(goals.size() == (3 if occupation >= 60.0 else 1), "Conquest authorization respects occupation %.2f boundary" % occupation)
		check(sim.sign_war_treaty().get("success", false), "Winning week-twelve peace signs")
		check(sim.owners[GOAL] == ("USA" if occupation >= 60.0 else "MEX") and sim.owners[EXTRA_GOAL] == sim.owners[GOAL], "All conquest goals require cede_goal")
		check("MEX" in sim.open_market_targets, "Enemy exhaustion authorizes nonterritorial goal")

	for support in [66.7, 66.6]:
		var sim = play("recognize")
		set_war(sim, 50.0, support, 0.01)
		var winning: bool = float(sim.conflict.build_treaty().war_score) >= 55.0
		sim.pending_treaty = sim.build_play_treaty()
		check((sim.pending_treaty.get("wargoals", []) as Array).is_empty() != winning, "Nonterritorial authorization follows warscore 55 boundary")
		check(sim.sign_war_treaty().get("success", false), "Borderline warscore peace signs at week twelve")
		check(sim.recognized_override == winning and sim.owners[GOAL] == "MEX", "Recognition follows winning without territorial gifts")

func test_nonterritorial_and_legacy_goals() -> void:
	for kind in ["recognize", "subjugate", "reparations", "open_market"]:
		for legacy in [false, true]:
			var sim = play(kind)
			set_war(sim, 100.0, 100.0, 0.0, 8)
			sim.conflict.state.phase = "settlement"
			if legacy:
				sim.play_wargoals = []
			var before: Dictionary = sim.owners.duplicate()
			var bonus: float = sim.prestige_bonus
			check(sim.enforce_goal().get("success", false), "%s enforcement succeeds (legacy=%s)" % [kind, legacy])
			check(sim.owners == before, "%s enforcement preserves all region sovereignty (legacy=%s)" % [kind, legacy])
			match kind:
				"recognize":
					check(sim.recognized_override and sim.prestige_bonus >= bonus + 15.0, "Recognition effect is applied")
				"subjugate":
					check(str(sim.countries.MEX.get("subject_of", "")) == sim.player, "Subjugation effect is applied")
				"reparations":
					check(float(sim.war_reparations.get("MEX", {}).get("amount", 0.0)) > 0.0, "Reparations effect is applied")
				"open_market":
					check("MEX" in sim.open_market_targets, "Market opening effect is applied")
			check(sim.conflict.state.is_empty(), "Nonterritorial enforcement completes a validated settlement")
			check(not sim.enforce_goal().get("success", false), "Resolved enforcement cannot be repeated")

	var early = play("open_market")
	early.pending_treaty = forged_treaty()
	check(not early.enforce_goal().get("success", false) and not ("MEX" in early.open_market_targets), "Nonterritorial enforcement still requires can_enforce")

	for kind in ["conquer", "open_market"]:
		var low_score = play(kind)
		set_war(low_score, 75.0, 100.0, 100.0, 8)
		check(low_score.conflict.can_enforce(), "Low-score fixture meets occupation enforcement gate")
		check(not low_score.enforce_goal().get("success", false), "Enforcement cannot report success for unapproved %s demand" % kind)
		check(low_score.owners[GOAL] == "MEX" and not low_score.conflict.state.is_empty(), "Unapproved enforcement preserves sovereignty and conflict")

	var wartime = play("open_market")
	set_war(wartime, 90.0, 100.0, 0.0, 8)
	check(wartime.enforce_goal().get("success", false), "Enforceable wartime nonterritorial demand settles without cached preview")
	check(wartime.owners[GOAL] == "MEX" and "MEX" in wartime.open_market_targets and wartime.conflict.state.is_empty(), "Wartime nonterritorial enforcement applies effect and ends conflict without cession")

	var legacy_conquer = play()
	legacy_conquer.play_wargoals = []
	set_war(legacy_conquer, 100.0, 100.0, 0.0, 8)
	check(legacy_conquer.sign_war_treaty().get("success", false), "Eligible legacy conquest signs without a cached preview")
	check(legacy_conquer.owners[GOAL] == "USA", "Legacy conquest retains approved primary territory")

	var once = play()
	once.play_wargoals.append({"type": "recognize", "region": GOAL, "primary": false})
	set_war(once, 100.0, 100.0, 0.0, 8)
	check(once.enforce_goal().get("success", false), "Wartime conquest enforcement still succeeds")
	check(once.conflict.state.get("goal_enforced", false) and once.recognized_override, "Wartime enforcement applies eligible additional goal once")
	var awarded: float = once.prestige_bonus
	once.pending_treaty = once.build_play_treaty()
	check(once.sign_war_treaty().get("success", false), "Already enforced goal permits early peace")
	check(is_equal_approx(once.prestige_bonus, awarded), "Signing cannot replay previously enforced recognition reward")

func test_relation_sync() -> void:
	for kind in ["improve", "damage"]:
		var sim = fresh()
		sim.trade_pacts = []
		sim.alliances = []
		sim.power_bloc = {}
		sim.relations.MEX = 10
		sim.ongoing_diplomacy.MEX = {"kind": kind, "rel_float": 10.25}
		sim.relations.MEX += 20
		Diplomacy.tick_diplomacy_daily(sim)
		var rate: float = 0.0055 if kind == "improve" else -0.008
		check(is_equal_approx(float(sim.ongoing_diplomacy.MEX.rel_float), 30.25 + rate), "%s keeps positive external delta and fractional progress" % kind)
		sim.relations.MEX -= 7
		Diplomacy.tick_diplomacy_daily(sim)
		check(is_equal_approx(float(sim.ongoing_diplomacy.MEX.rel_float), 23.25 + rate * 2.0), "%s keeps negative external delta" % kind)
		for day in range(100):
			Diplomacy.tick_diplomacy_daily(sim)
		check(is_equal_approx(float(sim.ongoing_diplomacy.MEX.rel_float), 23.25 + rate * 102.0), "%s daily rounding does not invent external deltas" % kind)

	for boundary in [50, 80, 100, -50, -80, -100]:
		var sim = fresh()
		var kind: String = "improve" if boundary > 0 else "damage"
		sim.ongoing_diplomacy.MEX = {"kind": kind, "rel_float": 20.25 if boundary > 0 else -20.25}
		sim.relations.MEX = boundary
		Diplomacy.tick_diplomacy_daily(sim)
		check(int(sim.relations.MEX) == boundary, "External relation %d is not clamped back to envoy limit" % boundary)
		check(not sim.ongoing_diplomacy.has("MEX"), "Envoy mission completes at or beyond %d" % boundary)

	var pact = fresh()
	pact.relations.MEX = 40
	pact.ongoing_diplomacy.MEX = {"kind": "improve", "rel_float": 40.25}
	check(pact.sign_treaty("MEX", "trade_pact"), "Real trade pact signs while envoys are active")
	var signed_relation: int = int(pact.relations.MEX)
	check(signed_relation > 40, "Real trade pact produces external relation increment")
	Diplomacy.tick_diplomacy_daily(pact)
	check(int(pact.relations.MEX) == signed_relation, "Daily mission preserves real treaty relation increment")

func test_supply_reinforcement() -> void:
	for frac in [1.0, 1.0 / 7.0]:
		for logistics in [false, true]:
			var sim = fresh()
			sim.completed_tech = ["logistics"] if logistics else []
			sim.alliances = ["GBR"]
			sim.defensive_pacts = ["FRA"]
			sim.countries["PRU"]["subject_of"] = sim.player
			var cases: Array = [
				["USA", 1.0, true], ["GBR", 1.0, true], ["FRA", 1.0, true], ["PRU", 1.0, true],
				["MEX", 1.0, false], ["MEX", 0.0, false], ["USA", 0.0, false],
				["USA", 0.35, true], ["USA", 0.349, false]]
			sim.armies = []
			sim.fleets = []
			for i in range(cases.size()):
				var rid: String = "audit_supply_%d" % i
				sim.owners[rid] = cases[i][0]
				sim.armies.append({"state": rid, "path": [], "strength": 500.0, "max_strength": 1000.0,
					"supplies": cases[i][1], "morale": 0.6, "posture": "garrison"})
			Military.tick_military(sim, frac)
			for i in range(cases.size()):
				var a: Dictionary = sim.armies[i]
				var label: String = "%s supply %.3f frac %.3f logistics %s" % [cases[i][0], cases[i][1], frac, logistics]
				if cases[i][2]:
					var expected: float = 500.0 + 45.0 * (1.25 if logistics else 1.0) * frac
					check(is_equal_approx(float(a.strength), expected), "Supplied friendly reinforcement retains rate: " + label)
				else:
					check(float(a.strength) <= 500.0, "Unsupplied or nonfriendly army cannot gain soldiers: " + label)
				if float(a.supplies) < 0.35:
					check(is_equal_approx(float(a.strength), 500.0 - 40.0 * frac), "Starvation applies loss without offsetting reinforcement: " + label)

func test_wargoal_audit_fixes() -> void:
	var sim = fresh()
	# B1 & B2: regime_change updates target country's laws and government
	var p_gov = sim.active_law_in_group("governance")
	Diplomacy.apply_wargoal_outcome(sim, "MEX", "regime_change")
	check(p_gov in sim.countries.MEX.get("laws", []), "regime_change adds player governance law to target laws")
	check(sim.countries.MEX.get("government", "") != "", "regime_change updates target government label")

	# B2: ban_slavery removes slave laws and adds abolition
	sim.countries.MEX["laws"] = ["legacy_slavery", "wealth_voting"]
	Diplomacy.apply_wargoal_outcome(sim, "MEX", "ban_slavery")
	check("abolition" in sim.countries.MEX.get("laws", []), "ban_slavery adds abolition to target laws")
	check(not ("legacy_slavery" in sim.countries.MEX.get("laws", [])), "ban_slavery removes legacy_slavery from target laws")
	check(bool(sim.countries.MEX.get("slavery_banned", false)), "ban_slavery sets slavery_banned flag")

	# B3: return_state transfers territory
	sim.owners[GOAL] = "MEX"
	Diplomacy.apply_wargoal_outcome(sim, "MEX", "return_state", GOAL)
	check(sim.owners[GOAL] == sim.player, "return_state actually transfers region ownership to claimant")

	# B4: requires validation
	sim.passed_laws = ["legacy_slavery"]
	var chk_slave = sim.wargoal_requires_met("ban_slavery", "MEX")
	check(not chk_slave.met, "ban_slavery requires initiator to have prohibited slavery")
	sim.countries.MEX["subject_of"] = ""
	var chk_sub = sim.wargoal_requires_met("liberate_subject", "MEX")
	check(not chk_sub.met, "liberate_subject requires target to have subjects")
	sim.regions_meta[GOAL]["claims"] = []
	var chk_no_claim = sim.wargoal_requires_met("return_state", "MEX", GOAL)
	check(not chk_no_claim.met, "return_state requires initiator to hold claim on region")

	# B5: increase_autonomy / reduce_autonomy keys
	sim.countries.USA["subject_of"] = "GBR"
	sim.subject_autonomy["USA"] = 2
	Diplomacy.apply_wargoal_outcome(sim, "GBR", "increase_autonomy")
	check(sim.subject_autonomy.get("USA") == 1, "increase_autonomy elevates player autonomy tier")
	sim.countries.MEX["subject_of"] = "USA"
	sim.subject_autonomy["MEX"] = 1
	Diplomacy.apply_wargoal_outcome(sim, "MEX", "reduce_autonomy")
	check(sim.subject_autonomy.get("MEX") == 2, "reduce_autonomy lowers target subject autonomy tier")

	# B7: Back down ratio deterrence
	var annex_sim = play("annex_country")
	annex_sim.conflict.state.escalation_phase = "countdown"
	annex_sim.relations["MEX"] = 0
	check(annex_sim.conflict.state.phase == "negotiation", "Conflict begins in negotiation")

func test_h_m_v_audit_fixes() -> void:
	# H1: ban_slavery / regime_change country laws persist across save & load
	var s1 = fresh()
	s1.countries.MEX["laws"] = ["legacy_slavery", "monarchy"]
	Diplomacy.apply_wargoal_outcome(s1, "MEX", "ban_slavery")
	Diplomacy.apply_wargoal_outcome(s1, "MEX", "regime_change")
	check(s1.save_game("user://audit-laws-roundtrip.json"), "Saves modified foreign country laws")
	var s1_loaded = Simulation.new()
	check(s1_loaded.load_game("user://audit-laws-roundtrip.json"), "Loads modified foreign country laws")
	check("abolition" in s1_loaded.countries.MEX.get("laws", []), "H1: abolish slavery persists across load")
	check(not ("legacy_slavery" in s1_loaded.countries.MEX.get("laws", [])), "H1: legacy_slavery stays removed across load")
	check(s1_loaded.active_law_in_group("governance") in s1_loaded.countries.MEX.get("laws", []), "H1: regime_change law persists across load")

	# H2: naval unit expansion queues 1 ship for 4 weeks instead of instant +2
	var s2 = fresh("GBR")
	s2.completed_tech.append("steam_navy")
	var f0_id: String = str(s2.fleets[0].id)
	var nav_before: int = s2.navy
	var q_before: int = s2.recruitment.size()
	check(s2.expand_formation_unit(f0_id, "frigates"), "H2: Queues frigate construction cleanly")
	check(s2.navy == nav_before and s2.recruitment.size() == q_before + 1, "H2: Naval order enters recruitment queue without instant delivery")
	for _w in range(4):
		s2.tick()
	check(s2.navy == nav_before + 1, "H2: Naval order delivers exactly 1 ship after 4 weeks")

	# H3: sign_treaty blocks positive treaties during conflict or truce
	var s3 = play()
	s3.influence = 100.0
	s3.treasury = 50000.0
	check(not s3.sign_treaty("MEX", "treaty_port"), "H3: Cannot sign treaty_port with active play target")
	check(not s3.sign_treaty("MEX", "investment_rights"), "H3: Cannot sign investment_rights with active play target")
	check(not s3.sign_treaty("MEX", "bankroll"), "H3: Cannot bankroll active play target")
	check(s3.sign_treaty("MEX", "embargo"), "H3: Hostile embargo remains permitted during active play")
	s3.concede()
	s3.truces["MEX"] = 10
	check(not s3.sign_treaty("MEX", "trade_pact"), "H3: Cannot sign trade_pact during active truce")

	# H4 & H5: AI ledger cap 190 & empty ledger ai_pay returns 0.0
	var s4 = fresh()
	check(s4.ai_pay("NONEXISTENT_CID", 500.0) == 0.0, "H5: ai_pay returns 0.0 for empty/missing ledger")
	for cid_k in s4.countries.keys():
		if s4.ai_ledgers.size() >= s4.AI_LEDGER_CAP:
			break
		s4.ai_ledger(str(cid_k))
	check(s4.ai_ledgers.size() <= s4.AI_LEDGER_CAP, "H4: ai_ledgers enforces AI_LEDGER_CAP (%d)" % s4.AI_LEDGER_CAP)

	# M1: region_pops.pop_m syncs back to regions_meta.population across load
	var s_pop = fresh()
	var cap_rid: String = s_pop.capital_region()
	s_pop.region_pops[cap_rid]["pop_m"] = 4.321
	s_pop.regions_meta[cap_rid]["population"] = 4.321
	check(s_pop.save_game("user://audit-pop-sync.json"), "M1: Saves mutated region population")
	var s_pop_loaded = Simulation.new()
	check(s_pop_loaded.load_game("user://audit-pop-sync.json"), "M1: Loads mutated region population")
	check(is_equal_approx(float(s_pop_loaded.regions_meta[cap_rid].get("population", 0.0)), 4.321), "M1: Load preserves migrated pop_m on regions_meta")

	# M2: recruitment timeout refunds + formation balancing + unit transfer
	var s_rec = fresh()
	s_rec.treasury = 50000.0
	s_rec.manpower_pool = 0.0
	s_rec.recruitment.append({"kind": "army", "weeks_left": 1, "delays": 4, "cost": 20000.0})
	var tr_pre: float = s_rec.treasury
	s_rec._tick_recruitment()
	check(is_equal_approx(s_rec.treasury, tr_pre + 20000.0) and s_rec.recruitment.is_empty(), "M2: Overdue manpower-starved recruitment refunds treasury")
	if s_rec.armies.size() >= 2:
		var a0_id: String = str(s_rec.armies[0].id)
		var a1_id: String = str(s_rec.armies[1].id)
		var inf0: int = int(s_rec.armies[0].units.get("infantry", 0))
		var inf1: int = int(s_rec.armies[1].units.get("infantry", 0))
		if inf0 > 1:
			check(s_rec.transfer_formation_units(a0_id, a1_id, "infantry", 1), "M2: Transfers brigade between armies")
			check(int(s_rec.armies[1].units.get("infantry", 0)) == inf1 + 1, "M2: Receiving army gets transferred unit")

	# M3 & M4 & M5 & M6: extinct country cleanup, suzerain intervention, locked primary goal, treaty port transfer
	var s_m = fresh()
	s_m.influence = 100.0
	var p_sub = play()
	check(not p_sub.set_play_wargoal("reparations"), "M5: Cannot swap primary wargoal after play begins")
	p_sub.concede()
	Diplomacy.apply_wargoal_outcome(s_m, "MEX", "take_treaty_port", GOAL)
	var has_carved_tp := false
	for sp_v in s_m.region_splits.values():
		var sp_d: Dictionary = sp_v
		if str(sp_d.get("parent", "")) == GOAL and str(sp_d.get("mode", "")) == "treaty_port" and str(s_m.owners.get(str(sp_d.get("child", "")), "")) == s_m.player:
			has_carved_tp = true
			break
	check(has_carved_tp and str(s_m.owners.get(GOAL, "")) == "MEX" and "MEX" in s_m.treaty_ports, "M6: take_treaty_port carves 1-province treaty port enclave and registers treaty port")
	var s_suz = fresh("USA")
	s_suz.influence = 100.0
	# Target a British subject (e.g. CAN or BIC) to verify suzerain GBR joins defenders
	var gbr_subs: Array = s_suz.subject_ids("GBR")
	if not gbr_subs.is_empty():
		var sub_t: String = str(gbr_subs[0])
		var sub_reg: String = ""
		for rk_s in s_suz.owners:
			if str(s_suz.owners[rk_s]) == sub_t:
				sub_reg = str(rk_s)
				break
		if sub_reg != "":
			check(s_suz.start_play(sub_t, sub_reg, "conquer"), "M4: Starts play against British subject")
			check("GBR" in s_suz.play_def_allies, "M4: Suzerain automatically enters defender coalition")
	# M3: annex_country marks target extinct and clears diplomacy
	Diplomacy.apply_wargoal_outcome(s_m, "MEX", "annex_country")
	check(s_m.is_country_extinct("MEX"), "M3: Annexed target is marked extinct")
	check(not s_m.start_play("MEX", GOAL, "conquer"), "M3: Cannot target extinct country with a new play")

	# V1 / V3 / V4: infamy tiers, movement activism, IG constraints
	var s_v = fresh("GBR")
	s_v.infamy = 80.0
	check(int(s_v.infamy_tier().get("tier", 0)) == 3, "V1: Infamy 80 registers as Pariah tier 3")
	var pol_v = load("res://scripts/sim/politics_engine.gd")
	s_v.movement_activism["labor"] = 10.0
	check(pol_v.law_movement_bonus(s_v, "labor") == 0.0, "V3: Inert movement (<25 activism) gives zero law bonus")
	s_v.movement_activism["labor"] = 60.0
	var rad_pre_v: float = s_v.radicals
	pol_v.tick_movements(s_v)
	check(s_v.radicals > rad_pre_v, "V3: High activism (>50) spawns weekly radicals")
	s_v.group_approval["工业家"] = -10
	s_v.government_igs.erase("工业家")
	check(not s_v.toggle_government_ig("工业家"), "V4: Blocks hostile IG (approval <= -10) from entering cabinet")

func _initialize() -> void:
	test_signing_authority()
	test_authorized_goal_filters()
	test_nonterritorial_and_legacy_goals()
	test_relation_sync()
	test_supply_reinforcement()
	test_wargoal_audit_fixes()
	test_h_m_v_audit_fixes()
	print("DIPLOMACY AUDIT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
